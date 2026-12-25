# 仮想ADB mouse

3684、2026-12-23。ROM01実MCUの前段へ接続する一button mouse。独立実装で、第三者device codeやROMは含めない。根拠と資料差は[INPUT_TRANSPORT_DESIGN.md](INPUT_TRANSPORT_DESIGN.md)、axisは[INPUT_REFERENCE.md](INPUT_REFERENCE.md)を参照する。

`src/apple2gs.fs`を読みGS vocabulary内で`src/mcu.fs`、`src/adb-mouse.fs`の順に追加する。既存core loaderには含めない。MCU POWER-ON後にATTACHする。host入力はGLU registerやMCU ROMへ直接書き込まない。

| API | 契約 |
|---|---|
| GS-ADB-MOUSE-RESET | `( tick -- )`。protocol/queue/観測counterを初期化。tickは非負 |
| GS-ADB-MOUSE-ATTACH | `( -- )`。MCU現在時刻でreset後、OUTPUT/NEXT/RUN hookを登録。同じbackendへの再attachは状態を保持。他backendとの重複は-4785 |
| GS-ADB-MOUSE-ENQUEUE | `( dx dy buttons -- )`。一buttonの0/1。signed cellの相対差分。host時刻を進めない |
| GS-ADB-MOUSE-OUTPUT | `( released tick -- )`。host出力を独立保持。passed時刻まで先に期限を処理する |
| GS-ADB-MOUSE-NEXT | `( -- tick \| GS-NEVER )`。次のdevice期限 |
| GS-ADB-MOUSE-RUN-TO | `( tick -- )`。期限と同tick groupを処理。後退はGS-BAD-TIME |

観測用変数は`GS-ADB-MOUSE-TIME`、`STATE`、`RELEASED`、`QUEUE-COUNT`、`ADDRESS`、`HANDLER`、`SRQ-ENABLE`、`BUTTONS`、`TX-COUNT`、`RX-COUNT`、`ABORTS`、`RESETS`、`REJECTED-HANDLERS`（各名前にGS-ADB-MOUSE-を付ける）。RELEASEDはdeviceだけのrelease状態で、hostとの合成bus値ではない。内部`GS-AM-*`は公開契約ではない。

`GS-ADB-MOUSE-GENERATION`はreset障壁用の単調増加する変数。公開RESET、初回ATTACHによるreset、protocol SendReset、global resetの各処理で1増加する。公開RESETでも0へ戻さず、同じbackendへの再ATTACHでは増加しない。host bridgeは世代差で旧pending入力を破棄し、現在のphysical buttonを再同期できる。TX/RXなどの観測counterとは別である。

## queueと転送

queueは128entry、motionをcoalesceしない。dx=dy=0かつbuttonsが直前host状態と同じ場合だけno-op。満杯は`GS-ADB-MOUSE-FULL (-4784)`、buttonsが0/1以外は`GS-ADB-MOUSE-BAD-ARG (-4785)`で、失敗した入力を部分的に追加しない。host adapterは満杯なら元の入力を保持して後で再試行する。releaseを捨てて押しっぱなしにしない。

Talk0はheadのdx/dyを-64〜63へ分割し、Y=`(dy&127)|(buttonUp?128:0)`、X=`(dx&127)|128`の2byteを送る。X側bit7は一button protocolの常時1。queueが空なら無応答。送信開始時のsnapshotを使い、その後のENQUEUEで送信中packetを変えない。正常stopのlow70usからreleaseした瞬間にsnapshot分を消費する。残るdx/dyは同じheadに残し、次のTalk0で送る。abort/collision/reset以外の途中動作で先回りして消費しない。abort/collisionは再送用pendingを保持する。bus reset/SendResetはqueueをclearする。

例えば(130,-130,down)→releaseの入力は、`40/BF`、`40/BF`、`7E/84`、`80/80`の順に送る。last-button状態は各送信完了で更新する。Flushはqueueだけをclearし、その時点のhost button状態を保持するdevice方針。bus resetと公開RESETはbutton up、default address3、handler1、SRQenable=trueへ戻る。

## command、register、SRQ

Talk0/3、Listen3、Flush、SendReset、連続low2800usのglobal resetを扱う。reg1/2と未知commandは架空のreplyを返さない。Listen3は2byteだけを受け、途中timeoutやattentionで中断した内容を適用しない。

register3のhigh byteはbit6=exceptional、bit5=SRQ enable、low nibble=random、low byteはhandler。初期exceptional=1を返すのは固定MAMEと合わせた仮想device方針。randomはseed3から`(n*5+1)&15`、Talk3ごとに0,1,6,…と進む再現可能modelであり実機乱数品質ではない。handlerは1のみ。00でaddressとSRQenable、FEでcollision無しのaddress、FDで現在host button押下時のaddressを更新する。FFはqueue範囲とhandlerの内部整合をself-testし、失敗時はTalk3 handler欄0を返す。未知handler変更は拒否し、1を維持する。reserved handler自体を現在handlerへ保存しない。

IIgsはmouse SRQを無効にするが、initial/resetのenable中もbitを返すだけの空実装にしない。pendingがあり、別addressへのcommandのstopが始まった時はdeviceもlowを駆動し、stop開始から240usで解放する。100usの通常stop cellより140us延長する明示modelである。自分宛のTalk/ListenではSRQを重ねない。Listen3でdisableされた後はSRQを出さず、MCUのTalk0 pollingにだけ応答する。

このmoduleは単独mouse backendとしてMCUの三hookを所有する。keyboardを同時接続する時はbus brokerが全deviceのreleaseをANDし、合成edgeとdeadlineを配送する必要がある。hookを二重登録して片方を上書きしない。

## wireと期限

device送信は100us cell、1low35us、0low65us、stop low70us、host stopのreleaseからturnaround200us。transaction起点から各経過usを`floor(us*28636363/2000000)`でabsolute tickにする。hostの経過tickからdecoderが判別する許容幅はlow20〜90us、cell70〜140us、sync35〜110us、bit threshold50us、attention560〜1040us。受信中断は次attentionへ戻り、期限を無限に残さない。時刻の丸めと許容幅は互換modelであり、analog電気波形の精度を保証しない。

各edgeをabsolute floorした差は`floor(width)`または`ceil(width)`になる。このため受理範囲は下限をfloor、上限をceilへ変換し、両端を含める。timeoutは起点＋ceil上限より厳密に1tick後へ置く。これは量子化の帰結であり、usの許容範囲に任意のmarginを足したものではない。Listen3開始のstop release→startも140〜260usを両端含めて受理する。bit判別は幅が`floor(50us)`未満なら1、同値以上なら0という明示model。

data bitの立上り後は直前のfallからcell上限140usの期限を使う。最小low20usと最大cell140usの組ではhighが120usになり得るため、立上りから固定110usのtimeoutを追加して有効なcellを拒否しない。sync待ちの上限110usとは別の期限である。

OUTPUTは渡されたhost levelだけからcommandをdecodeし、device自身のedgeをhost commandに読み直さない。device releaseをMCU入力setterへ渡す。送信中にhostがlowを駆動した時は送信を中断しpendingを保持する。callbackはCPU/GS-TICKを再入せず、次期限だけを公開する。MCU内のinstruction開始timestampという既存phase方針を引き継ぐ。

## 検証

`scripts/test-adb-mouse.ps1`は固定Sigmaで`tests/adb-mouse.fs`を実行し、source・試験・script・binaryの実行前後hashを比較する。作者fixtureは非対称packet、delta分割とclick順序、Reg3/Listen/address/handler、reset、Flush、SRQ、collision再送、full/引数/後退拒否を確認する。独立担当のwire生成と実MCU受信は別fixtureで照合する。

最終作者73、独立10837検査が成功し、入力指紋は前後一致した。独立試験はsync110/low90/cell140の上限、threshold49/50、Listen開始139拒否・140/260受理・261拒否、SRQ240us、pending/snapshot/正常stop後commit、reset世代を含む。実MCU receive routineの明示前提から83/85と0B/F9の2packetを受信し、ROM全3072byteを保持した。自然なOS入力の受入とは分ける。

作者試験は73検査PASS（generationの4検査を含む）。scriptで実行前後hashを照合する。私有`tmp/adb-mouse-mcu-probe.fs`の媒体なし実ROM3M命令はerror0で、Listen3を7回受理しSRQoff/address3になった。この範囲ではTalk0応答は発生せず、続くENQUEUE後のMCU500k ticksでもqueueは保持された。従ってこの結果をOSでのmouse移動成功とは扱わない。OSがmouseを有効にした後の自然Talk0とC024/座標は統合側の受入で確認する。

上限境界の旧source traceはsync110usの差1575tickでRXdueとedgeが同tickになり先行timeout、low90usの差1289tickでも同様、cell140usの差2005tickでは排他的なfloor上限判定が拒否した。`tmp/adb-mouse-first-abort-trace.log`へ原因を保存した。修正後は独立の8構成probeで各36edgeを送信し、上限を含むpacketを受理した。旧sourceの反例を変更せず、正式な独立fixtureでも境界を照合する。

独立fixtureは10837検査PASS、全入力hash一致。各上限、threshold49/50、Listen開始139拒否/140受理/260受理/261拒否、各resetのgeneration増加、held-low継続やreleaseでの二重加算なし、再attach時の世代保持を確認した。実MCUは83/85と0B/F9を受信し、carry1でreturn0100へ戻った。MCU ROMは全byte不変。これはwireと実受信routineの受入であり、OSでのcursor操作とは区別する。

## 任意の移動集約（3832）

`GS-ADB-MOUSE-ENQUEUE-COALESCED ( dx dy buttons -- )`は、head以外の末尾がbutton edgeを含まず、同じbutton・各軸同方向で、安全に加算できる場合だけまとめる。queueが2件以上ある時に限り、head、送信snapshot、部分送信残量は変更しない。方向反転・加算overflow・button境界では通常追加へ戻り、満杯なら入力を保持して再試行する。符号付き加算は加算前に範囲を検査する。従来のENQUEUEは非集約を維持する。

追加観測counterは`GS-ADB-MOUSE-COALESCED`、`GS-ADB-MOUSE-TALK0-STARTS`、`GS-ADB-MOUSE-TALK0-REPLIES`、`GS-ADB-MOUSE-TALK0-COMMITS`。STARTSはmouse宛Talk0復号（空queueを含む）、REPLIESはsnapshot準備、COMMITSは正常stopの消費回数で、keyboard/Talk3を含めない。公開RESETで0へ戻り、protocol reset/Flushでは累計を保持する。

独立wire fixtureは96,235検査成功。証跡`build/adb-mouse-coalescing-34b76e17370341e789c3aecb35da57cb/result.json`。実OSの操作感は別の画面試験で判定する。
