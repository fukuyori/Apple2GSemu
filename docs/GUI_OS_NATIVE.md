# 実ROM GUIのnative合成入力fixture

3715。`tests/gui-os.fs`は定義のみを追加し、ロードでwindowを開かない。main所有の`scripts/test-gui-os.ps1`が私有snapshotへコピーし、`@@WORK@@`を専用work directoryへ置換して実行する。固定Sigmaを再buildせず、ROM/MCU/媒体原本は変更しない。

## 実行方法と現在の結果

```powershell
# Forth定義とC# helperだけをコンパイルする。
pwsh -NoProfile -File scripts/test-gui-os.ps1
# 定義に加え、合成したPowerShell runnerの構文を検査する。windowやROM実行は開始しない。
pwsh -NoProfile -File scripts/test-gui-os.ps1 -PrepareOnly
# 3713/3714の受入後、クリック可能な時にmainが直列実行する。
pwsh -NoProfile -File scripts/test-gui-os.ps1 -RunWindow `
  -StorageImage 'disks/System Software 6.0.1 Harddisk (1989)(Apple).zip' `
  -Pram 'build/pram-probe-3635/PRAM-ROM01-tool-verified-20261223.bin'
```

2026-12-23：定義コンパイル、合成runner構文検査、前後指紋比較に成功。実windowからOSまでの段階試験は、3713/3714で実foregroundを取得して受入を終えた後に開始する。既存のheadless実OSメニュー検証を、このnative経路の成功として扱わない。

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

R後の初回KEY/HOST pollを行い、foreground取得のclickはPOINTER-DISCARDで破棄する。これはfixture境界であり、通常guest入力の配送結果に数えない。初回pollは最大8回で終え、背圧等で完了しなければ明示errorにする。初回以外の各live待機と追加stepはGO-CYCLEを使い、native close/open→pointer DELIVER→KEY poll→HOST poll(NEWVIDEOに応じheight192/200)→DELIVER→1000 RD-RUNの順で進める。

controlR後もForth側のFOCUSED?/SCAN-INPUT?を確認し、非同期focus通知を最大2000回×1MS待つ。この待機ではCPU/inputを進めず、早期closeは中断する。実foreground確認だけでForth側の状態を無条件に成功扱いしない。

wait0/Rは180000回、live stageは10000回を上限とし、各反復に1MSを入れる。外側controllerのprocess deadlineも必要。UI操作を待つ間のlive phaseはCPUが進むため、追加step数は最小待ち分の目安であり、各stageの実totalをGUI-STAGEへ記録する。25sliceごととcheckpointで有限paint待機し、毎sliceの全画面描画は行わない。

## 成功と停止

B/C/Eはcrop上の(69,40)/(69,100)が非zero、Dは両点zeroかつ(75,40)=FFFFFFを検査する。固定媒体/OSの旧menu-stage観測に基づくfixture判定であり、汎用OS/menuの仕様ではない。対応するbitmap704×464ではyが2倍になる。rawとstage logを残してmainが画面も確認する。

GUI-STAGEはstage、total step、cycle/tick、pointer x/y/buttons、host FIFO count、mouse queue/TX、keyboard count/TX、ADB status、modifier latch(C025相当)、layout token、active-heightを記録する。C024 readなどのack副作用を起こす診断readはせず、観測変数を読む。GUI-PIXELSは上記3pixelを記録する。

RD errorは伝播、STPは-4824、WAIは-4825、slice全体のcycle/tick無進行は-4826。GS-TICKや未知clockを追加しない。早期closeは-4822、window消失は-4823、待機上限は-4821、pixel不一致は-4827、focus不足は-4828、初回poll未完了は-4829、boot/接続条件違反は-4820。詳細の待機境界は[GUI_INTEGRATION_DESIGN.md](GUI_INTEGRATION_DESIGN.md)を参照する。

GO-POST-BOOTは全体をCATCHし、RGB CLOSEも別CATCHでcleanupする。主errorをcleanup errorで上書きせず両方をGUI-RESULTへ残し、total stepをRD-COUNTへ戻す。外側はそのままROM-DIAGNOSTIC-END/reportへ継続する。成功ログは実行後にだけ出し、windowを開かないdefinition compileをnative受入とは扱わない。

これはPostMessageによるnative合成入力→既存host poll→device→実MCU→実OSの受入である。人の物理mouse操作、全GUI操作、等速性能、汎用WAI runtimeの完成は含めない。helperは所有PIDのwindowだけへ投稿し、view.binのviewportからclient座標を算出する。GLU/MCU/ROMやOS cursor memoryへの直接注入は行わない。
