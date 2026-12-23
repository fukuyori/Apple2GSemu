# 実MCUを使うhost入力transport

2026-12-23、3668。対象はROM01、実M50740 firmwareを動かしたままのmouse/keyboard入力。GUI→Command、Alt→Optionは3664でレモンが選択1を承認済み。今回の所有範囲は設計と私有probeであり、device backendの実装完了を示す文書ではない。

## 採用する境界

`Sigma host入力 → 仮想ADB mouse/keyboard → open-collector bus → M50740 → GLU → 65816`

`GS-MCU-ADB-INPUT!`へ仮想deviceのrelease状態を入れ、P3.3のhost出力とAND合成する。mouse/keyboardは通信protocolを独立実装する仮想周辺機器であり、周辺機器内CPUや追加ROMは要求しない。IIgs側の既存実MCU ROMは変更しない。選定計画のMonitor/BASIC操作、System 6.0.1のdesktopとSynth Lab操作に必要な入力経路を先行する。複数同型device、hotplug、未対応handlerの全般対応を今回の完了条件へ広げない。

GLUへの直接論理注入では、MCUが同じselector2/3へwriteした時にmouse pair/read位置/fullを上書きし、modifier・keyboard latch・C026応答を実firmwareと別々に更新する危険がある。GLUのfullだけを見ても、MCUがこれから書く状態やkeyboard repeat処理まで排他できない。実MCU動作中の標準host経路は物理busとし、論理GLU注入は独立fixtureのみに残す。hostがC026へ割り込んでkeyboard commandを送る方法も、guestのcommand ownershipと競合するため標準transportにはしない。

## 資料と確認箇所

- Hardware Reference第2版印刷134〜146、原本PDF158〜170。既存`tmp/rom-adb-158.png`〜`161.png`、追加`tmp/input-hardware-162.png`〜`170.png`で図表を画像確認。表6-8 timing、6-9 command、6-11 mouse、6-12 register3、6-13 reserved handler、6-14 default addressが対象。
- Toolbox Reference Volume1、3-20〜3-22、表3-5。PDF82のkeycode表を`tmp/input-toolbox-keycodes.png`で画像確認。keyboardはASCIIではなくADB keycodeを送る。Hardware141のASCIIという呼称だけでASCII byteをwireへ載せない。
- [Apple Technical Note HW01](https://leopard-adc.pepas.com/technotes/hw/hw_01.html)：stop→startの200us、collision時の解放、handler変更の拒否、keyboardの物理key transitionを補助照合。1998年Macintosh向けの説明をROM01固有動作の保証に拡大しない。
- 固定MAME `8d21d5fd131a4382efb0144ca76be77fc57e3c14` の `src/devices/bus/adb/{adb,adbhle,adbhlemouse,adbhlekeyboard}.cpp`。取得先は[固定revisionのADB directory](https://github.com/mamedev/mame/tree/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/devices/bus/adb)。私有比較copyは`tmp/input-mame-*.cpp`。BSD-3-Clause、R. Belmont / Olivier Galibert。コード移植はしない。
- 現source `src/mcu/machine.fs`、`src/adb-glu.fs`、`src/adb.fs`、`src/machine.fs`。axisとSigma入力APIの照合は[INPUT_REFERENCE.md](INPUT_REFERENCE.md)。

## wireと時間

busはhostRelease AND mouseRelease AND keyboardRelease。1は解放、0はlowを駆動する状態とし、deviceがhighを強制するモデルにしない。仮想busは実際の合成levelが変わった場合だけdecoderへedgeを通知する。host出力通知は合成levelとは別なので、deviceがlow中にhostだけがreleaseしても偽の立上りを作らない。device自身の送信edgeを新しいhost commandとしてdecodeしない。

| 項目 | Hardware136表6-8 |
|---|---|
| bit cell | 70〜130us |
| 0のlow | cellの60〜70% |
| 1のlow | cellの30〜40% |
| attention low | 560〜1040us |
| global reset low | 2.8〜5.2ms |
| sync high | cellの60〜70% |
| SRQ | 140〜260us |
| stopからstart | 140〜260us |

device送信の初期modelは100us cell、1low35us、0low65us、stop low70us、turnaround200usを推奨する。startは1、dataはMSB-first、stopは0。commandはattention/sync＋1byte＋stop、dataはstart＋2〜8byte＋stop。応答がない場合はlineを解放したままにしてMCUのtimeoutを許す。

受信側は固定MAMEの許容modelであるlow20〜90us、判別threshold50us、cell70〜140us、sync high35〜110usを候補とする。これは表6-8の保証範囲を変更する値ではなく、命令境界に丸めたhost出力を受ける互換幅である。attentionは560〜1040us、global resetは連続low2800us以上を検出する案を推奨する。fixed MAMEはattention下限500us/reset3000usであり、その値との差も残す。範囲外の短pulse、途切れたpacketはtimeoutで破棄し、次のattentionを待つ。stop位置は受信したbit数で決め、長い0をattentionと取り違えない。

既存GS tickは28,636,363Hz masterの半分。usからの変換は`us*28636363/2000000`を使い、各edgeを独立に丸めて累積誤差を作らず、transaction起点＋経過usからabsolute tickを求める。計算時のroundingをAPIに固定する。100usは約1431.818tickであり、1cell=1432tick固定で無限に積み上げた値を実機clock精度とは呼ばない。

## 実MCU hookの契約

mainが追加した次のsource APIを使う。backendはPOWER-ON後に接続する。POWER-ONはhookをclearする。

| API | 契約 |
|---|---|
| GS-MCU-ADB-OUTPUT-XT | `( released localtick -- )`。P3.3の実効出力が変わった時だけ通知。DDR変更も含む |
| GS-MCU-ADB-NEXT-XT | `( -- absoluteTick \| GS-NEVER )`。次のdevice期限 |
| GS-MCU-ADB-RUN-XT | `( tick -- )`。その時刻の同tick eventを全て処理 |
| GS-MCU-ADB-INPUT! | `( high -- )`。全deviceの合成release状態を渡す。hostとの最終ANDはMCU側 |
| GS-MCU-ADVANCE-TO | `( target -- )`。timerをdevice期限まで進め、lineを変更し、残りを進める |

MCUのMEM!内で通知するedge時刻は命令開始localtickであり、internal bus phaseの測定値ではない。mainのGS-TICKSではなくMCU localtickを用いる。spent区間をoldlevelのtimer進行→MCU-TIME更新→device callback→新level→残りの順に分割することで、TimerX pulse-width modeの旧区間を新levelで数えない。各命令前と進行境界で期限を処理する。

NEXT/RUNは両方設定する。過去のdeadlineと、RUN後にも現在時刻以下のdeadlineが残る状態は`GS-MCU-ADB-BAD-DEADLINE (-4780)`。同tickの複数driver更新はbackendでまとめて処理し、最終合成levelを一度だけ反映する。callbackからGS-TICKやCPU実行を再入しない。output callbackは状態更新と期限公開に留め、即時再帰を避ける。イベント予約は有限の次期限一つを公開する方式とする。

現MCUのTimerX event-counter modeでlineが変わるとstrictになるが、通常受信にその解除が必須という証拠は得ていない。ROMの受信はP2をpollする。今回の実受信probeでもFF書込はなく、event-counter modeを使わずに2byteを受信できた。将来別command/firmwareでそのmodeを使った時は、原因traceと原本のexternal counter仕様を照合して追加する。未知modeを成功no-opへ置き換えない。

## 最小device共通部

command byteは上位4bitがaddress、下位4bitがoperation/register。Talk=`address<<4 | 0x0C | reg`、Listen=`address<<4 | 0x08 | reg`、Flush=`address<<4 | 1`、SendResetはlow nibble0。予約commandは架空の成功replyを作らない。global reset/SendResetで転送・deadline・pendingをclearし、address/handlerをdefaultへ戻す。Hardware137/138のSendReset説明には全device/個別という表現差があるが、表6-9はaddress ignoredなので全deviceとする。

register3はbit15/12=reserved0、bit14=exceptional event、bit13=SRQ enable、bits11..8=address、bits7..0=handler。Hardware146本文のSRQ bit12という記述は図6-15/表6-12と相違するため、図表とMAMEの一致するbit13を採る。Talk3のaddress欄はcollision検出用random nibbleとする。deterministic seedを使う場合は再現可能な仮想device modelと明記し、実機乱数品質を保証しない。

Listen3の2byteを受けて、handler欄00はaddress/SRQenable更新、FEはcollision無しならaddress更新、FDはactivator押下時だけaddress更新、FFはself-test要求。これらを通常handler IDとして保持しない。認識しないhandler変更は無視して現在handlerを維持する。未実装handlerを返却値だけで受理しない。collision時は即releaseして送信元pendingを保持し、正常送信完了後だけ消費をcommitする。同型deviceを増やさない場合でも、この保持条件はhost resetや途中attentionへの応答中断に必要である。

## mouseを先行する範囲

default address3、handler1、一button、signed7bitのdx/dy。Talk0は先頭byteがYとbutton0-up、後半byteがXでbit7は1固定（Hardware142）。deltaの符号はX右/Y下が正、範囲-64〜+63。host pendingの大deltaは範囲へ分割し、残りを保持する。button edgeはmotionだけのcoalescingで消さず順序を保つ。

Talk0はmotionまたはbutton変化がある時だけ2byteを返し、pendingなしでは無応答。Talk3、Listen3、Flush、resetも実装する。reg1/2はdevice固有なので値を捏造しない。IIgsはmouseのSRQを禁止する（Hardware139）。hostがListen3でSRQenableを落とした後はSRQを送らず、MCUのautopoll Talk0へ応答する。仮想deviceがguest IRQを直接立てず、実MCUとGLUに処理させる。

この範囲は既存mouse操作目標の実装方法であり、新しい利用者構成の判断を要しない。先にmouse deviceを作り、startupのListen3、Talk0、axis/buttonを実ROM traceで受け入れ、keyboardは同じbus coreへ後続接続する。

## keyboardの後続段階

default address2、標準handler1を起点に、hostのphysical scan transitionをADB keycodeへ変換する。releaseはcode|0x80、pressはcode。GUI→Command/Alt→Optionは確定済みで、Command37/Option3A/Control36/Shift38はToolbox表3-5と一致する。標準protocolで左右が同じcodeになるmodifierはhost側で保持数を集約し、一方を離しただけでguestへreleaseしない。文字INKEYのASCIIを同時に注入しない。

Talk0は最大2transition、unused欄FF。MAMEは先に起きたtransitionをwire後半、二つ目またはFFをwire先頭へ入れている。MCUのbuffer逆順処理との整合は、mouseと同様に実受信fixtureで確認してから固定する。無key時は無応答。必要なTalk2 modifier/Listen2設定、SRQ enable/disable、Flush、reserved handlerを実装する。keyboard SRQはcommand stopのlow延長として表し、入力発生時に任意のbus位置でlowへ落としてcommandを破損しない。初期queue overflowは明示的なresyncでguest heldを再構成し、押しっぱなしを残さない。

Hardware141のASCII表記、Toolbox表3-5のCaps Lock=38（Shiftと重複）、MAMEの39という資料差がある。Caps Lockとkeyboard Reg2の全bitはkeyboard実装前にApple keyboard specification/TechNoteの図表で追加照合する。これはmouse backendを止める条件ではなく、keyboard段階の技術確認項目である。reset/power keyは通常文字とは別であり、ROM変更や架空の主CPUreset pulseへ置き換えない。

## 私有probeと次の受入

`tmp/input-adb-host-wave-probe.fs`は実ROM01、実MCU、videoを付けた媒体なし3M命令を走らせ、14776host出力edge、ROMerror0を記録した。先頭250edgeの記録では初回reset low70080tick（約4.894ms）、attention11856tick（約828us）、代表cell1424tick（約99.45us）、1low496tick（約34.64us）、0low928tick（約64.81us）、sync1056tick（約73.75us）を観測した。命令開始timestampに丸めたtraceなのでanalog測定値ではない。FF&44==8のwriteは0回。command候補としてkeyboard Flush21、mouse Listen3=3B、keyboard Talk2=2EとTalk0=2Cを復号できた。未接続deviceのtimeoutを含む記録であり、mouse有りの全poll列を保証しない。

`tmp/input-adb-receive-probe.fs`はROMファイルを変更せず、実ROMのreceive routine$177DへA=1/Y=9とreturn stackを準備し、start/Y131/X133/stopの36edgeを送った。main追加後のNEXT/RUN hookと通常`GS-MCU-RUN-TO(localtick+1)`を使用し、独自timer advanceは使っていない。結果はRAM44=131、RAM43=133、RTS先PC0100、carry1、FFwrite0回。これにより実ROMのP2 pollでpacketが取り込まれることを確認した。routine前提を用意した部分試験であり、device discoveryやOSのacceptを実施した証拠にはしない。

受信probeのsource全量・MCU ROM・固定Sigma・probeのhash before/afterは一致し、exit0。私有結果は`build/input-transport-3668/receive-result.json`。ROM hashは既存`3AFBE899E4B4DE8013BAC5AF45CF5EE7ED7E3513F3D303FE4AD798E318964B7C`、Sigmaは`46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。ROM bytesやprivate packet disassemblyはGitへ登録しない。

次の検証はdecoder境界/timeout/reset、Talk3/Listen3/address/IE、pending無し無応答、full中保持、送信中断後再送、実bootでの自然device初期化、非対称dx/dyとbutton press/releaseのC024/C027/OS座標の同時trace。最後のGUI操作受入まで、serial packetの受信成功をdesktop入力全体の成功へ拡大しない。
