# ROM初期実行の停止診断

2026-12-18、2026-12-23追記。tque 3175／3182。Monitor/BASIC起動完了とは別の、上限付きheadless実行である。

```powershell
pwsh -NoProfile -File scripts/trace-rom.ps1 -Rom roms/ROM -Video -MaxInstructions 1000000 -TraceEntries 32
```

選定したROM01のサイズ・SHA256を検査し、読み取り専用でロードする。SCCは機体の明示接続APIで初期化し、IRQをsourceごとにOR集約する。RTCはPCローカル日時を起動時に一度注入して接続し、その後は仮想tickだけで進める。再現試験は`-RtcSeconds <uint32>`で固定秒を指定できる。`-Video` はlegacy走査・floating busを接続し、windowは作成しない。省略時はvideo未接続。ROM・生成コード・ログ・結果JSONはGit登録しない。元ROM、Sigma、src、診断fixtureとrunner、生成コードの実行前後の指紋を照合する。

出力は `build/rom-diagnostic/report.json` と `stdout.log`。停止理由は有限の境界処理回数の上限、guest/core例外、STP、WAIを区別する。guest例外は診断結果として保存し、runner自体の失敗とは区別する。上限到達やWAIを起動成功とは扱わない。

2026-12-24、3600：host resetは命令境界で本体latchを適用し、保持中もMCU等のeventを進め、解除後にCPU resetを実行する。`MaxInstructions`は境界処理機会の上限で、reset/hold区間は`state.instructions`に含めない。`boundaryOpportunities`と`mcu.hostReset`に別集計する。採用集合とsequence内部の再assertの扱いは[HOST_RESET_DESIGN.md](HOST_RESET_DESIGN.md)。合成136866検査、通常GLUの実resetSys25検査、診断器104検査が成功した。10000機会の実ROM診断は10000 CPU steps・reason0/error0・入力指紋一致で、resetの発生回数は0だった。この短い診断をOS起動試験へ読み替えない。

## 仮想slot7の診断

`-StorageImage <2mgまたはZIP>`で独自仮想block機器を明示接続する。新規作業場所へcopyしてから読み込み、guestの変更はRAM COWだけへ保存する。実媒体を扱う場合は既存Sigmaを`-m128M`で起動する。標準の媒体なし診断は従来の構成を維持する。

`-Pram <256byteの設定image>`は起動前の電池RAMを指定する。slot7のYour Card設定はROM自身が読み込む。有効な設定を正規Tool呼出で作る経路は[VIRTUAL_BLOCK_REFERENCE.md](VIRTUAL_BLOCK_REFERENCE.md)に記録している。slot bitだけの先行変更を設定保存とみなさない。

`-ExportStorage`を付けると、終了時のCOWを作業場所の新規2mgへ出力する。原本、base copy、既存exportへは書き戻さない。入力image、PRAM、元ROM、Sigmaとsourceの前後指紋を確認してから新規exportを公開する。途中のhost失敗では専用`.part`だけが残る。

reportの`storage.state`はstatus/error/completions/reads/writes/dirtyBlocks/c800Ownerを記録する。`bootTrace`はROMのC02D write回数/最後の値、block読込み後の最初の0801到達tick、外部slot firmware実行命令数/最小Sを記録する。`storage.lastCommands`と`stdout.log`の`ROM-STORAGE`には直近64commandのport/command/unit/LBA/cycle/tick/PC/Sを残す。0801到達はboot sectorへの制御移譲を示し、OS起動完了の証拠とは分ける。

`-CaptureFrame -Video`は時刻付きのSHR/legacy active RGBとC034 borderを704×232可視cropへ合成し、新規PNGへ保存する。縦方向を2倍にした704×464で、native windowは開かない。描画の対応範囲外では`frame.error`を記録し、画像を取得できた扱いにしない。可視cropは選択した表示モデルで、analog出力や同期信号全域の再現とは区別する。長い診断の上限は最大100M命令/900秒、既定は従来どおり1M命令/30秒である。

storage接続時は、外部C800命令のfetch前にslot ownerを検査し、選択が外れていたら-4750で止める。不正なfloating opcodeを実行し続けた後の停止と区別する。CFFF直近64accessのPC/S/P/E/DP/DBR/MMU/shadow/owner/INTC8/MSLOT/tickも保存し、IRQ復帰時の選択を追跡できる。内部ROM選択やRAMとしてのC800実行はこのguardの対象にしない。

stateには失敗命令の開始PC、停止時PCとregister、IRQ/NMI/ABORT、cycle/tick、最後に試みたbus addressと方向を記録する。直近最大256件の成功転送にはaddress、byte、read/write、cycle/tick、その時点のPBR/PC、最後にdecodeしたopcodeを残す。失敗転送は成功列へ追加しない。例外時の途中状態やI/O副作用は巻き戻さない。

## 初回結果

ROMの指紋は [ASSET_VALIDATION.md](ASSET_VALIDATION.md) のROM01と一致。22命令を完了し、`FF:9F88` からの命令が `00:C015` のreadで `GS-UNMAPPED (-4502)` となった。CPUはnativeへ移行済み。89 logical cycles、1150 ticksの時点で停止し、IRQ/NMI/ABORTはすべて0だった。

この時点ではC015の下位7bitをIIe由来のfloating busから得ていた。その後、Hardware Reference第2版p74でIIgs statusの下位7bitは0と確認し、このMMU処理と独立期待値を訂正した。初回停止を「実機仕様としてfloating bus接続が必要」と説明した点も訂正する。

## status訂正後の再実行

最新コードと `-Video` で再実行し、42命令を完了後、`FF:B697` から `00:C039` へのwriteが未接続SCCで `GS-UNMAPPED (-4502)` となった。156 logical cycles、1530 ticks。Aは十進11（0B）、IRQ/NMI/ABORTは0。C015は通過している。

これは2026-12-18時点の結果。SCC接続後の現在の停止点は次節に記録する。

## SCC接続後の再実行（2026-12-23）

Zilogマニュアル複製との照合に基づき、SCCのreset mask、ACKでのIP保持、software-IACK A/B strictを修正した。core loaderへ登録し、MMU reset後の`GS-MACHINE-DEVICES-RESET`と、CPU power-on後の`GS-MACHINE-IRQ-SYNC`でROMへ明示接続した。

上のコマンドで**159命令完了**。失敗命令開始は`FF:B66A`、`E1:C033`へのwriteで`GS-UNMAPPED (-4502)`。A=十進184（B8）、570 logical cycles、4392 ticks、IRQ/NMI/ABORT=0。C033はRTCデータレジスターで、SCCのC038/C039 control初期化を通過した。RTCは次の実装対象であり、Monitor/BASIC・OS起動には至っていない。

reportには`sccAttached=true`と初期端子policyも記録する。A CTS/DCD asserted・B unassertedは指定MAME IIgs参照モデルに合わせた互換方針であり、実機の無接続pin値の測定結果ではない。実行前後のsource・ROM・Sigma・runner・生成コードの指紋は一致した。Sigma SHA256は`46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。

## 診断器の検証

`scripts/test.py rom-diagnostic` で26検査成功。合成RAMプログラムを使い、命令上限、STP、WAI、bus例外、リングの周回、失敗命令開始PCと未実装I/Oのaddress/方向を独立に確認した。ROM実行結果の再現は上のコマンドで行う。


## RTC接続後の再実行（2026-12-23）

レモンの選択1により、PCローカル日時を起動時に一度取得し、1904 epochの秒値としてRTCへ注入する。coreはRTCをロードし、機体側でSCC→RTC→videoの順に接続する。RTCのC034転送とborder表示を両立する。

**43376命令完了**。失敗命令開始`FF:8504`、`E1:C026`のreadで`GS-UNMAPPED (-4502)`。137068 logical cycles、873878 ticks、IRQ/NMI/ABORT=0。RTC転送8704件を通過し、現在の停止点はADB data registerである。Monitor/BASIC・OS起動には至っていない。

reportのrtc欄に、初期秒・取得元・PCローカル取得日時/timezone・終了秒・RTC転送総数と直近256転送を記録する。`ROM-RTC`のaddress/byte/方向/cycle/tickは全bus ringとは別に保持する。固定秒指定で2回実行し、CPU状態とRTC記録の一致を確認した。PC現在時刻による通常実行も同じADB停止点に到達した。

機体接続43、RTC2987、日時変換18、診断器39検査成功。診断器にはRTC転送の選別・方向・値・tick・ring周回を追加した。入力指紋は実行前後で一致した。生成log/reportはbuildだけに保存する。

`-TraceEntries 0`でbus表示を省略する場合や、RTC転送が0件の場合にも診断を終了できるよう、reportのloopを空範囲対応にした。空reportの回帰試験を追加した。`-RtcSeconds 0 -MaxInstructions 200 -TraceEntries 0`は例外なしで命令上限に到達し、reportの時刻取得元もfixed-secondsとなった。


## ADB GLUとswitch接続後（2026-12-23）

ADB command/data latch、C027→C026 ack、仮想event受付・IRQを接続した。初期synch `07 → 00,32,00,24`を保持状態へ反映し、Command/Option共有のC061/C062と外部SW2のC063を入力状態から返す。下位7bitは一次資料のundefinedに対するfloating互換方針。

**109799命令完了**。失敗命令開始`FF:8552`、`E1:C046` readで`GS-UNMAPPED (-4502)`。303443 cycles、3205652 ticks、IRQ/NMI/ABORT=0。ADB転送17件、command07、parameter4/4、00/32/00/24、status0。この実行ではMCU memory/version要求に到達していない。

reportはADBのcommand/parameter/要求address/full・IE/IRQと直近64転送も記録する。ADB7937、機体43、診断器48検査成功。診断器はADB転送選別とring周回を追加した。次のC046はboard IRQ pendingを経過時間から再現する実装対象であり、0固定で通さない。


## board IRQ・SRQ接続後の停止点（旧HLE経路）（2026-12-23）

C041/C046/C047、C023/C032とVBL/quarter/1Hzの仮想eventを接続した。C046 read時にIE0でもVBL pending08が残る状態を再現し、ADBの5x/7xでaddress別SRQ許可を保持する。

**109909命令完了**。ADB command09、parameter51,00、受理2/2、要求addressは十進81＝**MCU RAM $0051**。その状態を生成する仕様が不足しているため`GS-ADB-STATE-REQUIRED (-4601)`で停止した。ROM領域のbyte読出しではない。

303836 cycles、3207995 ticks、IRQ/NMI/ABORT=0。board IE0・pending08・IRQ0、VGC IE/pending/IRQ0、SRQ mask0。command受理は仮想eventで発生し、例外を受けたCPU命令開始はFF:83E1。`state.lastAddress`も次のopcode fetchのFF:83E1であり、これだけをADBの要求addressと読まない。要求対象はreport.adbのcommand/parameters/requestedAddress/requestedMemoryKindから判定する。

固定秒の2回はCPU・RTC・ADB・IRQ記録が一致し、PCローカル日時の通常実行も同じ停止へ到達した。元ROM・Sigma・source・runner・生成codeの指紋は実行前後一致。RTC2987・ADB8066・IRQ98・機体43・診断器48・日時変換18・SCC15765・MMU566・表示更新順181検査成功。`-RtcSeconds 0 -MaxInstructions 1 -TraceEntries 0`はRTC/ADB転送0件でも正常に上限終了した。

診断の既定上限を100万命令へ変更し、Get-HelpのMaxInstructions/RtcSeconds/Video説明も確認した。上限到達をboot成功と扱わない。

RAM0051の用途・初期値・更新規則は今回の一次資料から確立できず、旧HLEの一括0を応答に採用しない。再開方法はtque3589でレモンと決める。詳細と選択肢は [ADB_REFERENCE.md](ADB_REFERENCE.md)。Monitor/BASIC・OS起動には至っていない。


## 実M50740 firmware接続後（2026-12-23）

診断runnerの既定ADB backendをROM01 MCUの実行に変更した。`-McuRom`の既定値は`roms/341s0345.bin`。3072byteとSHA256をロード前に検査し、実行前後にも照合する。`src/mcu.fs`を明示ロードし、GLU・MCU schedulerをRTC/videoより前に接続する。旧HLEはcommandを実行せず、report.adb.backendに実経路を記録する。旧HLEのcommand/parameter変数を実firmwareの解析状態として表示しない。

C02B接続前の固定秒3880865506による2回で、CPU・RTC・GLU・MCU・IRQの記録が一致した。**257202命令完了**、692984 cycles、6965730 ticks、命令開始FF:B78C、停止時FF:B78F、`E1:C02B` readで-4502。IRQ/NMI/ABORTは0。MCUは435367 cycles、6965760 ticks、RAM0051=A5。MCUの実命令15AFによる当該RAM書込みが1回記録され、host reset assertは0回。従来のRAM要求停止を固定応答で迂回していない。LANGSEL接続後の結果は後続追記を参照する。

実firmware単独試験ではsynchとreadMicroMemを実MMU/GLU経由で実行し、RAM0051と非ゼロROM8byteを実メモリに照合した。その短い単独試験ではRAM0051書込みは0回で初期モデルの0を返す。mainROMとの協調実行でA5が生成された結果とは区別する。CPU独立2076235、機体187、firmware3099、診断器52検査成功。使用Sigmaは既存46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82。

PCローカル日時の通常実行も同じC02B停止へ到達した。`-RtcSeconds 0 -MaxInstructions 1 -TraceEntries 0`も転送0件で正常に上限終了した。入力指紋は実行前後一致。MCUの未規定初期RAM/レジスターは決定的モデル方針、host resetは次host命令境界のstrict停止としてreportへ明記する。R-portとboard resetの後続は3599/3600。接続APIは[M50740.md](M50740.md)。


## LANGSEL接続後の現在の停止点

C02B保持を接続し、LANGSEL278、機体46、renderer323076、表示更新順181検査成功。固定秒3880865506の2回でCPU/RTC/GLU/MCU/IRQ/LANGSELが一致した。**257213命令完了**、693020 cycles、6966024 ticks、命令開始FF:B7A1、停止時FF:B7A4。LANGSEL=$08（US/Dvorakのsecondary選択）を保持した状態でE1:C029 write前の表示同期に入り、現モデルがUS primary以外の描画を支持していないため-4630で停止した。UK/US選択という途中報告は誤りで、この実測値へ訂正する。glyphの相違や選択元をこの停止だけから推定しない。

LANGSELの下位3bitはmask、readは保持値、PAL/他言語もレジスター自体は読戻せる。PAL timing、primary以外の字形を既存US/NTSC表示で代用しない。MCU RAM51=A5、実書込み1回、host reset assert0回は維持。secondaryの字形・設定由来の照合は別task、R-port入力方針は3599で扱う。Monitor/BASIC・OS起動にはまだ至っていない。


3599の選択1承認後、R-port00入力とaccess waitを接続。device232、firmware3102検査成功。readVersion0Dは実MCUが05を2回返した。mainROMの停止は257213命令・LANGSEL08・-4630で維持した。


## LANGSEL08互換描画後

固定MAMEのbank選択に基づき08を00と同じ既存互換文字bankで描画する。LANGSEL107799検査成功。08のレジスターは保持し、primaryへ設定を書き換えない。実機fontやkeyboard入力の完全検証とは別。

固定秒3880865506で257224命令、693058cycles、6966290ticks。命令開始FF:B74E、停止時FF:B751、E1:C03C read -4502。IRQ/NMI/ABORT=0。次は音源制御の接続対象。readVersion実firmware応答05、R-port waitは別の独立fixtureで検証済み。


## DOC機体接続後（2026-12-23）

Sound GLUとES5503状態engineを接続し、DOC270、機体59、診断器62検査成功。既存MCUdevice232/firmware3102、ADB8066、RTC2987、IRQ98、表示更新順181の回帰も成功した。固定秒3880865506の2回でCPU/RTC/ADB/MCU/IRQ/DOC/LANGSEL記録が一致し、入力指紋も前後一致した。

Annunciator接続前の結果は**267942命令完了**、721792cycles、7152816ticks、命令開始FF:B351、停止時FF:B354、00:C058 read -4502。IRQ/NMI/ABORT=0。DOC転送はC03C read $1F／write $15の2件のみで、oscillatorを開始するE1writeには到達していない。このROM結果だけをengine全体の動作証拠にしない。

DOC専用ring256件・総数とcontrol/pointer/readbuffer/access状態/IRQ/有効数/slot/最終処理tickをJSONへ記録した。独立engine試験はsample順序、slot周期、各mode、無音timer、IRQ境界、GLU phase、動的count、strict境界を観測値で確認する。ADC入力hookと可聴PCMは接続していない。仕様差と範囲は[DOC_REFERENCE.md](DOC_REFERENCE.md)、[DOC.md](DOC.md)。使用Sigmaは既存46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82。


## Annunciator接続後

C058..DはAN0..2のlevel保持と出力hookへ接続し、readはfloating busを返す。独立138検査成功。**300043命令完了**、802390cycles、8282208ticks、命令開始FF:A0AF、停止時FF:A0B2、E1:C030 read -4502。IRQ/NMI/ABORT=0。C03CとC058を通過した。次はspeaker toggle。AN3/DHIRESの既存経路は保持した。[ANNUNCIATOR_REFERENCE.md](ANNUNCIATOR_REFERENCE.md)に資料とcallback契約を記録した。


## Speaker状態接続後

speaker1659・機体68検査成功。C030 readを状態toggleと時刻付き出力へ接続した。ROMは同じFF:A0AFの16bit LDAでC030 readを成功し、後半のE1:C031 readで-4502。300043命令完了、802391cycles、8282222ticks。speaker state1、level code5、edge1、最後のedge tick8282208。次addressの例外で副作用を巻き戻さない。[SPEAKER_REFERENCE.md](SPEAKER_REFERENCE.md)にcoldresetと音量適用の互換方針を記録。可聴PCMの確認ではない。


## C031接続後

C031の原本どおりのreset00／読値low6=0、制御上位2bit保持と全write通知を接続した。disk-control2847、speaker1659、ANN138、DOC270、機体68、診断器62検査成功。固定秒3880865506の2回はCPU/RTC/ADB/MCU/IRQ/DOC/speaker/diskControl/ANN/LANGSEL記録が一致、入力指紋も前後一致。

**436581命令完了**、1405268cycles、15964667ticks。命令開始FF:0309、停止時FF:030B、7F:0000 write -4502。選定fastRAM4MiBの範囲外をRAM検出処理がprobeしている。speaker edge93、state1、最後のlevelcode0／tick10739908。C031は0・write0。ドライブや媒体は追加していない。未搭載RAMの応答は3615で別に扱う。


## 未搭載RAM／ROM bank接続後

既定の論理高速4MiB・カード固有alias対象外という範囲を保ち、40..7FのRAM未搭載bankとROM01のF0..FD空ROM領域へ、bank byte read／ignored writeという明示モデルを接続した。MAMEの4MiB構成全体にあるghost aliasは追加しない。実RAM・ROMを増量していない。[RAM対応](UNPOPULATED_RAM_REFERENCE.md)、[ROM対応](UNPOPULATED_ROM_REFERENCE.md)に根拠と相違を記録。

RAM4525247、空ROM4523199、MMU566、shadow395149検査成功。固定秒3880865506の2回で全state/device（speaker/disk/ANN/空bank含む）が一致、PC日時実行も同じ停止、1命令・空traceも正常上限終了。入力指紋前後一致。

RAM接続だけでは642628命令でF8:0006 read停止。空ROMも接続した現在は**642820命令完了**、2101978cycles、20809300ticks、命令開始FF:68DB、停止時FF:68DE、E1:C0E0 read -4502。IRQ/NMI/ABORT=0。空RAM read128/write128、空ROM read2/write0。次はIWM本体であり、drive/mediaは追加していない。Monitor/BASIC・OS起動には至っていない。


## 未接続IWM接続後：起動媒体待ちの表示

IWM375、Q3clock20873、機体82、診断器72検査成功。DOC270、speaker1659、diskcontrol2849、ANN138、空RAM4525247、空ROM4523199、MCUdevice232/firmware3102、ADB8066、RTC2987、IRQ98、MMU566、表示更新順181の回帰が成功した。

mode2B writeで一度strict停止した後、追加Rev19原本が認めるTEST保持・mode再設定/status経路だけを支持した。TEST中の実engineを通常modeへ置換していない。詳細は[IWM_TEST_MODE.md](IWM_TEST_MODE.md)。

`-Video -RtcSeconds 3880865506 -MaxInstructions 3000000 -TimeoutSeconds 90 -TraceEntries 0`の2回はCPUと全device/state/ringが一致し、入力指紋も前後一致した。reason0/error0、**3000000命令上限**、9106385cycles、82413792ticks。最終命令開始FF:A5A5、PC FF:A5A8、VBLのC019read。上限到達をboot完了と呼ばない。100万命令試験も例外なしで上限に到達した。

IWM転送299403件、write224bits/pulse82。reportはIWMを最後にSYNCし、stateはcontrol0/phase1/mode0/status0/data0/handshake3F/active0/rw0、no-drive/sense1/no-fluxを明記する。read shiftは内部更新をlazyに行い、転送やSYNC時に追いつく。同期writeのQ3 clockは長cycleを含む。

peripheral ringをbank00/01/E0/E1の実I/O dispatchだけに限定した。同じC0xx offsetを持つfastRAMや空bankをDOC/RTC/ADB/IWM転送と誤記録しない。全bus ringには通常どおり残す。

同じ300万命令プログラムのprivate追加probeで、現在tickまでheadless framebufferを更新してrawを書き出し、既存paletteで描画した。画面に`Check startup device!`を目視した。画像は`tmp/rom-3m-frame.png`、probeは`tmp/rom-screen-probe.fs`でGit対象外。native window・キー操作・可聴PCMを受入した結果ではなく、媒体未接続のROM表示を確認したもの。GS/OSは起動していない。

この後、tque3627でレモンが独自SmartPort互換block機器を選択した。systemROMを改変せず、実slot検出とboot sectorを通して起動する。

## SHR・MSLOT修正・高速転送後

共通RGBとborder timelineを使い、実ROM起動で`Welcome to IIgs / System 6.0.1`を表示した。captureはcrop704×232のRGB32を縦2倍にしたPNG704×464で、native windowを開かない。診断器95検査によりCFFF/MSLOT ringと外部C800 fetch guardも検査した。

MSLOT修正後の従来転送FWは30000000命令上限、reason0/error0、READ456/command495だった。高速転送後は8106351命令でREAD552/command591、reason1/error-4502、04:239Dの命令から00:C0B0readで停止した。30966256cycles/294172432ticks、write0/COW0、入力指紋は前後一致。PNGにはWelcome表示と進捗barがあり、OSデスクトップへの到達はまだない。異なる命令上限同士を速度比較とはせず、転送性能は[STORAGE.md](STORAGE.md)の同条件測定を参照する。

次は3663の空きスロットI/O接続。原本媒体はR/O、診断ごとに新しい作業copyとRAM COWを使用する。出力画像・ROM・媒体・私有ログはGitへ登録しない。

## 空きスロット接続後（3663）

`-Video -CaptureFrame -StorageImage <選定ZIP> -Pram <正規Tool保存256byte> -RtcSeconds 3880865506 -MaxInstructions 20000000 -TimeoutSeconds 300 -ExportStorage`で、C0B0の停止を通過した。20000000命令上限、reason0/error0、76605891cycles/769715358ticks、PC E0:F4CD。READ1533/WRITE3/command1576、dirty2blocks、export成功。ROM・MCU・Sigma・source・PRAM・媒体の指紋は前後一致した。

元ZIPのSHA256はD6CCE08A10E70AAD3611ADAFB054C38E338F84A0D55D0E2E53ED9707674119A2、作業baseは0987514DF50A66EDA2F9DCB1256FCDC9F49238F3A6CDDA0F1E703D6B85D500AFを維持した。新規exportはE9A9975864DFDA4BFB746F4CD44E2829EDE22C77331E709953BEF720B15C3AA6。全byte比較で差分はpayloadのblock2/27だけで、2IMG headerとtrailerは保持された。これはOSによる書込みをCOWへ保持できた検査であり、GUIからのファイル操作試験とは別である。

PNG704×464はWelcome/System6.0.1と進捗bar、下部の起動iconを表示している。デスクトップへの到達はまだない。3119で継続起動とファイル操作、3112/3113で入力と実windowの受入を続ける。

## デスクトップ表示（3671）

入力実装と並行するため、3663後のcoreを私有build配下へcopyし、include先だけを固定copyへ置き換えた診断器で実行した。ROM/媒体は通常と同じ指紋、30M命令上限、固定秒3880865506、正規Tool保存PRAM、Video/CaptureFrame/ExportStorageを使用した。入力編集を固定copyへ混入させず、診断入力の指紋は前後一致した。

30000000命令、reason0/error0、115584049cycles/1088136970ticks、PC FE:00DC。READ1904/WRITE3/command1951、COW2blocks。PNG704×464でFinderのメニューバー、HARD DISK、Trashを確認した。デスクトップの**表示**へ到達した結果であり、マウスでのmenu選択やファイル操作の受入は3119で続ける。

元ZIP/baseは従来のD6CCE08A…/0987514D…を維持し、新exportのSHA256はE9A9975864DFDA4BFB746F4CD44E2829EDE22C77331E709953BEF720B15C3AA6で20M時点と一致した。元媒体へ書き戻していない。私有snapshot・画像・ログ・媒体はGit対象外。

## 実MCUを通るmouse入力（3688）

仮想ADB mouseをPOWER-ON後に接続して通常起動した。30M命令時点でdesktop、Listen3受理8回/address3/SRQoff。その後、仮想機器へ(17,9,up)、(0,0,down)、(0,0,up)を1M命令間隔で送り、33M+1命令までreason0/error0だった。127941654cycles/1158749535ticks、READ1904/WRITE3/COW2、元媒体と全入力の指紋は前後一致した。

各送信完了数は1/2/3、queueは全て0へ戻った。実MCUが書いたGLUのX/Y byteは91/89、80/00、80/80となり、各checkpointのmouse-fullはclear/read位置0だった。checkpoint画像でもカーソルが右下へ移動した。ROMやGLUへ値を直接注入せず、実firmwareがwireを受信してOSがC024を読む経路である。

この診断は境界修正前SHA41FC857A…の固定snapshotを使用した通常100us波形の結果である。上限修正版43BD813C…は作者73/独立10837で別に検査済み。3699で修正版とhost FIFO/世代障壁を含めてFile menu操作を再診断する。native mouse操作そのものとファイル操作の受入は区別する。

## host FIFO経由のFile menu操作（3699）

commit f2c72ceの固定sourceで、host座標sample→FIFO→device配送→実MCU→OSを通した。30M命令後にbaselineを作り、(17,9)、続いて(13,-18)を送りFileへ移動、press/releaseを送った。段階PNGはpress時のFile dropdownと、release後に閉じた状態を示した。device TXは1/2/3/4、各queue0。GLU X/Yは91/89→8D/EE→80/00→80/80だった。

34000001命令、reason0/error0、131925594cycles/1181879219ticks。READ1904/WRITE3/COW2。全入力指紋が前後一致し、元ZIP/baseを保持、exportはE9A9975864DFDA4BFB746F4CD44E2829EDE22C77331E709953BEF720B15C3AA6。ここではmenu開閉を検証し、項目の選択やファイル作成を実行したとは記録しない。

## keyboardの自然初期化と修飾・文字入力（3702）

commit de70b4fの固定sourceから、共通ADB busへmouse/keyboardを接続して起動した。keyboardはaddress2/SRQenabled、desktopまでに2packetを正常送信した。30M以降にUSB HIDのGUI/Alt、Caps、A/Shift-Aをdeviceへ送り、実firmware生成のGLU modifierとASCIIを観測した。ROMやGLUへの値の直接注入は行わない。

| checkpoint | 入力後の状態 | MCU生成C025 | ASCII |
| --- | --- | --- | --- |
| 31M | 左GUI down | A0 | 00 |
| 32M | 右GUI down、左GUI up、左Alt down | E0 | 00 |
| 33M | 右GUI/左Alt up | 20 | 00 |
| 34M | Caps press/release、latch on | 24 | 00 |
| 35M | Caps再press/release、latch off | 20 | 00 |
| 36M | A press/release | 20 | 61（a） |
| 37M | Shift/A press、A/Shift release | 20 | 41（A） |

C025は全byteを示す。Command80/Option40/Caps04の判定が入力状態と一致した。左右GUIの入替でもCommandを維持し、Capsはhost release後も保持された。全checkpointでdevice queueは0、最終keyboard TX10、ASCIIのstrobeも0へ解除された。固定snapshotはnative windowを開かず、HIDのdevice入力を使用した結果である。

37000001命令、reason0/error0、144286637cycles/1254007506ticks。READ1904/WRITE3/COW2、全入力指紋は前後一致、元ZIP/baseを保持し、exportも上記と同じhashだった。最終PNGでdesktopを維持した。native message入力の最終受入はforeground focusが必要な3706に分ける。

## BASICとMonitorの操作試験

2026-12-25、tque 3109。`python3 scripts/test.py monitor-basic`は、媒体なしで選定ROMを起動し、仮想ADBキーボードの打鍵だけで次を行い、画面の文字を照合する。窓は開かない。

1. `Check startup device!`の画面からControl-ResetでBASICへ入る。
2. `PRINT 6*7`の結果42と、プログラム`10 PRINT 123*1000`の実行結果123000を確認する。
3. `CALL -151`でMonitorへ入り、300番地への書込み、表示、逆アセンブル、実行(Aの表示)を確認する。
4. Control-CでBASICへ戻り、プログラムが残っていることを`LIST`で確認する。

高速コアと従来コアの両方で11項目が合格した。2026-12-30からは、単体の実行ファイルと同じソースで、1回の試験が両方のコアを動かす。これは自動の打鍵による結果で、窓での手操作の結果ではない。Resetは[入力層の割当て](INPUT_KEYBOARD.md)のCtrl+F11で送る。最後にmacOS用のOption+F11でも、MonitorからBASICへ戻ることを確かめる。
