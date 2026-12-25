# 実ROM GUIのnative入力fixture

3715。`tests/gui-os.fs`は定義のみを追加し、ロードでwindowを開かない。main所有の`scripts/test-gui-os.ps1`が私有snapshotへコピーし、`@@WORK@@`を専用work directoryへ置換して実行する。PATH上の`sigma`を使い、ROM/MCU/媒体原本は変更しない。

## 実行方法と現在の結果

2026-12-25：新しいCPUコアを組み込んだ`bfef7dc`のソースで、`-RunWindow -PhysicalMouse`に成功した。証跡`build/gui-os-d368a0b16f11473ab6614f2b485d051f/result.json`。Fileの押下・保持・解放を窓が前面の状態で記録し、menuの9画素検査、正常close、全入力とcontrollerの指紋一致を確認した。それまでの4回は、別の窓が前面に出た(2回)、タイトルのクリックがなかった、案内の前にカーソルがタイトルから外れた、の理由で中断した。このため、クリックの受付後にタイトルの案内を変え、別の窓が前面に出た時はそのプロセス名・PID・ウィンドウクラスをエラーへ残すようにした(窓のタイトルは記録しない)。

2026-12-24：3745の`-RunWindow -PhysicalMouse`に成功した。証跡`build/gui-os-5e3824d402164d21865d5683a198c382/result.json`、`GUI-RESULT 0 0 31464000 1464 9 0 0`。File実down、release cue発行中の保持、実upをforeground=trueで記録し、menuの9画素検査・正常closeを確認。CPU/storage error0、MCU reset pending/asserted0、全入力/controller指紋一致、base/export hash一致、専用process終了を確認した。3715・3666・3113を完了。以下の準備記録は12月23日時点の履歴。

3743のPS接続も準備した。`-PhysicalMouse`をprivate fixtureのpresence flagへ結び、definition compileでGO-PHYSICAL?の一致も検査する。既定/実押下両modeのPrepareOnly、資産指定付き実押下PrepareOnly、C#helper、合成runner構文、入力指紋比較、Get-Helpのparameter表示に成功した。独立reviewのtitlebar up-armとE cue区間の監視を補正した。ROM/OS起動と画面操作は開始していない。

```powershell
# Forth定義とC# helperだけをコンパイルする。
pwsh -NoProfile -File scripts/test-gui-os.ps1
# 定義に加え、合成したPowerShell runnerの構文を検査する。windowやROM実行は開始しない。
pwsh -NoProfile -File scripts/test-gui-os.ps1 -PrepareOnly
# 実押下modeも画面無しで検査する。
pwsh -NoProfile -File scripts/test-gui-os.ps1 -PrepareOnly -PhysicalMouse
# 3713/3714の受入後、クリック可能な時にmainが直列実行する。
pwsh -NoProfile -File scripts/test-gui-os.ps1 -RunWindow -PhysicalMouse `
  -StorageImage 'disks/System Software 6.0.1 Harddisk (1989)(Apple).zip' `
  -Pram 'build/pram-probe-3635/PRAM-ROM01-tool-verified-20261223.bin'
```

2026-12-23：初期3715の定義コンパイル、合成runner構文検査、前後指紋比較に成功。その後、擬似button入力の保持が通常native入力との併用で崩れることから、3743ではD/Eに実押下を使うoptional modeを準備する。座標3734や実button保持/focusの3730〜3732の結果を、実OS menu経路全体の成功へ読み替えない。3743の受入結果はmainの実行後に記録する。

固定System 6.0.1 ZIP、PRAM、Sigmaの既知SHA256を照合してからnative実行する。coreはGit HEADの`src/`を私有snapshotへ展開する。fixture/helper/controllerのSHA256は`controller-inputs.json`に保存し、終了時にも照合する。原本は読取りだけで、媒体は既存traceと同じ新規私有コピーとRAM COWを使用する。排他名は他のnative試験と共通の`Local\Apple2gsGuiAcceptance`。

composerは先にcore、実MCU、RD diagnosticを読み、fixtureを追加する。MCU POWER-ON後、headless boot前に`GS-ADB-BUS-ATTACH`で仮想deviceを接続する。既存clock/video/IRQ/slot guardを保ち、30M命令まで成功した後に`GO-POST-BOOT ( -- )`を呼ぶ。post-bootでは稼働中deviceをcold resetしない。host FIFO/poller/bridgeだけを初期化する。

## IPCと実行

ready/controlはASCII1byte。view.binはWINDOW-IMAGE-RECTのx/y/w/hを4cellsで保存する。現在の64bit Sigmaではlittle-endian signed64を4個、計32bytes。各stageのframeは704×232、4byte B/G/R/0のcropをstage-A.raw〜stage-E.rawへ保存する。

| ready | main/controllerの操作 | fixtureの処理 |
|---|---|---|
| 0 | UI mutex/gate取得後control0 | window無しで待機。CPU/inputを進めない |
| R | 専用windowの実foregroundを確認しcontrolR | OPEN/SHOW/paint/view保存後に待機。controlRまでCPU/inputを進めない |
| A | WM_MOUSEMOVE client外(-1,-1)、controlA | native poll/実CPUを回し、追加25k step後に記録 |
| B | canvas60/64 anchor、controlB | 同じ経路で追加25k step後に記録 |
| C | canvas90/46 File target、controlC | 追加100k step後に記録 |
| D | 同座標leftdown、controlD | 追加100k step後にmenuを検査 |
| E | leftup、controlE | 追加100k step後にmenuが閉じた状態を検査 |
| F | WM_CLOSEとcontrolF | WINDOW-CLOSESでrequestを確認後、正常RGB CLOSE |

上表は既定のsynthetic mode。PSの`-PhysicalMouse`がfixture include前へ`TRUE CONSTANT GO-PHYSICAL-MOUSE`を定義し、D/Eを後述の実押下modeへ切り替える。flag無しのA〜F経路、GUI-RESULTの既存7数値、成功時9pixel検査は変えない。実行結果ではGUI-MODEとPS選択の一致も照合する。

R後の初回KEY/HOST pollを行い、foreground取得のclickはPOINTER-DISCARDで破棄する。これはfixture境界であり、通常guest入力の配送結果に数えない。初回pollは最大8回で終え、背圧等で完了しなければ明示errorにする。初回以外の各live待機と追加stepはGO-CYCLEを使い、native close/open→pointer DELIVER→KEY poll→HOST poll(NEWVIDEOに応じheight192/200)→DELIVER→1000 RD-RUNの順で進める。

controlR後もForth側のFOCUSED?/SCAN-INPUT?を確認し、非同期focus通知を最大2000回×1MS待つ。この待機ではCPU/inputを進めず、早期closeは中断する。実foreground確認だけでForth側の状態を無条件に成功扱いしない。

wait0/Rは180000回、live stageは10000回を上限とし、各反復に1MSを入れる。外側controllerのprocess deadlineも必要。UI操作を待つ間のlive phaseはCPUが進むため、追加step数は最小待ち分の目安であり、各stageの実totalをGUI-STAGEへ記録する。25sliceごととcheckpointで有限paint待機し、毎sliceの全画面描画は行わない。

## 実押下mode（3743）

A/B/Cは従来どおりsynthetic moveだけを使う。最初はtitlebarでup→FG/title上down→upの新しいgestureを待ち、実cursorはその位置に置く。title表示直前または待機中にupを一度観測してarmするため、開始前から押されたlevelだけでは通過しない。Cのguest File targetへのprepositionが完了するまで実cursorを動かさない。Dではtitleの「Fileを押したまま」という指示に従い、File付近を実際に押す。**menuが見えただけでは離さず、titleが「ボタンを離してください」に変わるまで保持する。10秒以内にrelease cueが出なければ離してよく、そのgestureは中断として扱う。** 押下後は動かさず、release後も止める。

controllerはmarker確認前にも実foreground/保持を照合する。E ready時もまだdownであることを確認し、title更新の前後で保持/FGを再確認してcue発行を記録してからhold監視を解除する。cue更新中のupも中断する保守的判定で、単にEを待っている間のupを成功扱いしない。A/B/C中に実cursorがclientへ入った場合も中断する。

title更新は所有PID/classを照合し、[SendMessageTimeoutW](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-sendmessagetimeoutw)のWM_SETTEXT/ABORTIFHUNG/1000msを使う。cursorのread-only変換時だけhelper自身のthreadをwindowのDPI contextに合わせ、[SetThreadDpiAwarenessContext](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setthreaddpiawarenesscontext)の戻り値をfinallyで復元する。Sigmaやsystem全体の設定を変更しない。Windows10.0.26300で必要なAPI exportの存在も確認した。

`controller-process.json`をSigma起動直後に保存し、boot中でも所有PIDを特定して停止できる。`native-interactions.json`はtitle click、physical File down、cue発行、upの時刻/実FG/physical button/cursorを記録する。ROM/MCU/元ZIP/PRAMもcontroller指紋へ加え、成功時と例外時に前後比較する。資産パスをPrepareOnlyへ渡すと、選定ROM/MCU/ZIP/PRAM/Sigmaの照合だけを行い、ROM実行もCOW作成も開始しない。

開始説明には画面表示までの待機を含める。画面無しで固定30M命令を実行してから窓を開くため、OSが先に起動していても窓は出ない。この待ち時間はOS自体の起動時間ではない。2026-12-24の実行ではSigma起動12:25:40からview.bin保存12:32:03まで約6分23秒だった。窓が出たらtitle文字付近を一度clickして待つ。titleのFile cueでFileを押し、release cueまで保持し、離したら動かさず待つ。全体はSigma起動から最大900秒。UIの各gesture待機は60秒。終了時に閉じmainが結果を報告し、「停止」なら記録された所有PIDと実行ファイルを照合して中断する。

D ready後はCPU sliceとKEY poll、native close/focus監視だけを継続し、HOST pointer pollとmouse DELIVERを止める。public MOUSEのcanvas x70〜115/y32〜60でleft1、かつcontrolDを観測した時だけ押下を受け付ける。mainも実foreground/physical cursor/leftdownをgateし、D admissionからE readyまで保持を継続監視する。この範囲とbaseline再設定はfixtureの境界であり、physical座標の全mappingを保証する試験ではない。

受け付け後はpublic POINTER-DISCARDで移動baselineを無効にし、通常のHOST-POLLを一回実行してmouse DELIVERでpressを渡す。MOUSE/EVENT callbackを差し替えず、snapshotやevent-emptyを偽らない。取得直前/最初のpoll中に早いupが来た場合もraw MOUSE left1を再確認し、成功扱いしない。HOST button1と配送数をログへ残す。device背圧時はpointer pollを増やさず、CPUを進めながらDELIVERだけを有限再試行する。

続く100k CPU期間はHOST pointer poll/DELIVERを止め、各sliceの前後とD checkpointの前後でnative left1を監視する。focusを失った場合も中断する。これはCPU/仮想tickの停止ではなく、guestへ渡すpointer入力を区切るstagingである。Dでmenuopenを検査・保存した後にE readyを出し、mainがtitleをrelease cueへ変更する。Eから通常poll/DELIVERへ戻して実upを配送し、menucloseを検査する。

押下取得は10000反復、HOSTへの反映と配送は2000反復が上限。早期upは-4830、押下取得の上限は-4831、通常poll未完了/press未反映/配送上限は-4832。early-upログはstage、raw x/y/buttons、sample数、総step、tickを記録する。`GUI-MODE`と`GUI-MANUAL-*`はmode/phase/実押下snapshot/HOST sample/配送数の観測ログであり、未成立gestureを成功と表すものではない。

## 成功と停止

B/C/Eはcrop上の(69,40)/(69,100)が非zero、Dは両点zeroかつ(75,40)=FFFFFFを検査する。固定媒体/OSの旧menu-stage観測に基づくfixture判定であり、汎用OS/menuの仕様ではない。対応するbitmap704×464ではyが2倍になる。rawとstage logを残してmainが画面も確認する。

GUI-STAGEはstage、total step、cycle/tick、pointer x/y/buttons、host FIFO count、mouse queue/TX、keyboard count/TX、ADB status、modifier latch(C025相当)、layout token、active-heightを記録する。C024 readなどのack副作用を起こす診断readはせず、観測変数を読む。GUI-PIXELSは上記3pixelを記録する。

RD errorは伝播、STPは-4824、WAIは-4825、slice全体のcycle/tick無進行は-4826。GS-TICKや未知clockを追加しない。早期closeは-4822、window消失は-4823、待機上限は-4821、pixel不一致は-4827、focus不足は-4828、初回poll未完了は-4829、boot/接続条件違反は-4820。詳細の待機境界は[GUI_INTEGRATION_DESIGN.md](GUI_INTEGRATION_DESIGN.md)を参照する。

GO-POST-BOOTは全体をCATCHし、RGB CLOSEも別CATCHでcleanupする。主errorをcleanup errorで上書きせず両方をGUI-RESULTへ残し、total stepをRD-COUNTへ戻す。外側はそのままROM-DIAGNOSTIC-END/reportへ継続する。成功ログは実行後にだけ出し、windowを開かないdefinition compileをnative受入とは扱わない。

既定modeはPostMessageによるnative合成入力→既存host poll→device→実MCU→実OSの受入、実押下modeはD/Eの実button gestureを同じ経路へ通す受入である。どちらも全GUI操作、等速性能、汎用WAI runtimeの完成は含めない。helperは所有PIDのwindowだけへ投稿し、view.binのviewportからclient座標を算出する。GLU/MCU/ROMやOS cursor memoryへの直接注入、device cold resetは行わない。
