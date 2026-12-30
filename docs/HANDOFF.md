# 引き継ぎ

2026-12-31時点。担当はクロ、利用者はレモン。作業場所は`D:\home\source\forth\apple2gs`、PowerShell。文書の全体は[一覧](README.md)、過去の引き継ぎは[HANDOFF_HISTORY.md](HANDOFF_HISTORY.md)にある。

## 次に始めること

1. `git status -sb`、`git log --oneline -3`、`tque ls -r 3078 --tree`で状態を確かめる。
2. **残っているタスクは、レモンが始める指示を出してから始める。** 始める時期をこちらから尋ねたり、ほかの話に混ぜたりしない。
3. 指示を受けたら、番号、名前、終了予定時刻を示して始める。

## 今の状態

- 実機の速度で動き、音も出る。窓で操作でき、System 6の起動、Finderの操作、Teachでのコピー・保存・読み直しまで確認済み。
- 最新の変更は`git log`で確かめる。
- 速度は#3855で大きく改善した。主因はCPU、音源、画面の細かい単位の処理だった。Super Mario Bros.のゲーム画面が実機より遅い問題も、画面への書込みを速くして直した(#3915)。速度の測定は、レモンの合図を待って始める。手法と効果のまとめは[PERFORMANCE.md](PERFORMANCE.md)、現在の速度は[PLAYER_SPEED.md](PLAYER_SPEED.md)。過去の記録にある「約0.18倍」「調査は途中」は改善前の話。
- 時刻の修正(#3877)による速度の低下は見られなかった(2026-12-27、仮の値)。実行ファイルと同じ部品で測ったSuper Mario Bros.のゲーム画面は、修正前1.26〜1.29倍、修正後1.31〜1.34倍。[PLAYER_SPEED.md](PLAYER_SPEED.md)
- **`run-player.ps1`で起動すると、#3915の高速化が働かない。** バスの記録を付けて動かすため。`apple2gs.exe`には影響しない。
- 他のキーを押したままCommandやOptionを押すと、C061/C062を直接読むソフトに伝わらない問題を直した(Super Mario Bros.で歩きながらジャンプできなかった)。内容は[ADB_REFERENCE.md](ADB_REFERENCE.md)。このゲームは数字の1で始まり、4と6で左右、左Altでジャンプ、右Altで走る。2026-12-26にレモンが窓で遊び、受け入れた(#3128)。
- 窓でAltと文字キーを同時に押すと警告音が鳴る問題は、Sigma 0.15.8で直った([ForthSigma #14](https://github.com/fukuyori/ForthSigma/issues/14))。実行ファイルはSigmaの窓の処理を含むので、0.15.8以降で作る。レモンが感じた動作の遅さも、0.15.8で作った版では問題なしとの回答だった。遅さの理由は測っていない。操作中の速度は、2026-12-29に測り、問題はなかった(#4170)。
- Tetrisは、System 6.0.1のハードディスクから起動して、レモンが窓で遊び、受け入れた(2026-12-26、#3128)。J・K・Lで左・回転・右、スペースで落とす。タイトルでは、下に文字が流れ始めてからクリックする。
- **Tetrisのディスクから直接起動すると、ゲームが始まらない。** 音の割込みから呼ばれるゲームの処理(`02/C049`)がデータバンクを02に変えたまま戻り、ROMの割込みの出口(`FF/B928`)の`STA $C03E`などがバンク02のゲームの命令(`02/C03C`〜`C03F`)を書き換える。その命令を実行して`02/154D`の`BRK`でMonitorに落ちる。命令の記録では、エミュレーターの誤りは見つかっていない。実機がないため、実機でも起きるかは確認できない。
- Lemmingsは、ディスクから直接起動して、レモンが窓で遊び、ゲームは問題ないと確認した(2026-12-26、#3128)。選択画面では、PLAYの札の文字のあたりをクリックする。ロゴで止まる不具合は、`1be508d`で直した([STORAGE.md](STORAGE.md))。
- **Lemmingsでは、F8を押すまでWindows側のカーソルも表示される。** F8での取り込み(#3128)はレモンが窓で確かめ、問題なし。[INPUT_MOUSE.md](INPUT_MOUSE.md)。実装前の調べは[HANDOFF_HISTORY.md](HANDOFF_HISTORY.md)。
- **ゲームパッドは、`SDL3.dll`が`apple2gs.exe`と同じフォルダーにないと使えない。** 2026-12-28、レモンがThexderで反応しないと報告し、原因はこれだった(ないと`GAMEPAD-POLL`が-1)。`build-release.ps1`が隣へ写し、配布物の一覧にも`SDL3.dll`とライセンス文を加えた。SilpheedとThexderは「ジョイスティックとして使う」を勧める。レモンが窓で比べ、キーへの割当ては操作性が悪く、ジョイスティックの方が良いと確認した(2026-12-28)。(Silpheedのキーは矢印ではなくテンキー)。
- **配布物:** 0.1.0は、2026-12-31にレモンが署名付きで作った。WindowsのインストーラーとZIP、macOSの公証付きpkg。Linuxのdebは、`v<版>`のタグのプッシュでCIが作り、リリースの下書きに載せる。できる場所は、どの機種でも`dist`。`src`などを変えたら、配布の前に作り直す。作り方は[APP.md](APP.md#リリース用の作成)。
- **スクリプトの分担:** ビルドは`build-release`だけが行い、ほかはできているものを包む。Pythonは使わない(レモンの指示)。
- GitHubのリリースとタグの状態は、`gh release list`と`git ls-remote --tags origin`で確かめる。
- 単体で動く実行ファイル(#3130)は完成し、レモンが窓で受け入れた。内容は[APP.md](APP.md)。リリース用とインストーラー用のスクリプト(#3131、#3132)もでき、署名付きで作成した。インストールとアンインストールも確認した(2026-12-28、#3134)。文書(#3133)も整理した。IIgsのControl Panelは、Ctrl+F2で開く(#3883)。

## 起動方法

普段は単体の実行ファイルを使う([利用の手引き](USER_GUIDE.md))。開発では次を使う。

```powershell
pwsh -NoProfile -File tests/run-player.ps1 -RunWindow `
  -StorageImage 'disks/System Software 6.0.1 Harddisk (1989)(Apple).zip' `
  -Pram 'build/pram-probe-3635/PRAM-ROM01-tool-verified-20261223.bin'
```

- F9: 早送りの切替え。Ctrl+F11: Control-Reset。F12: 終了。左Alt: Command。右Alt: Option。割当ての全体は[INPUT_KEYBOARD.md](INPUT_KEYBOARD.md)。
- 1回の実行は最長900秒(runnerの上限)。
- 正常に終了すると、設定とディスクの変更が`data/player-state/`に保存され、次回に引き継がれる。試験では`-NoPersistence`を付け、ここへ試験の状態を入れない。

## 12月25日に入れたもの

| 内容 | コミット | 参照 |
|---|---|---|
| 高速なCPUコアとMCUコア。元のコアは比較用に残す(レモンの決定) | `74d9c02` | [FAST_CPU.md](FAST_CPU.md) |
| 窓を実機の速度と音で動かす | `4b330d7` | `src/player-native.fs` |
| BASIC・Monitorの試験 | `aa426b0` | `tests/monitor-basic.fs` |
| Reset・終了のキー、左AltをCommandにする | `2196e1a` | [INPUT_KEYBOARD.md](INPUT_KEYBOARD.md) |
| IIgsのカーソルをPCのカーソルに合わせる | `f5c39a4` | [INPUT_MOUSE.md](INPUT_MOUSE.md) |
| C02Cの読出し(Finderのコピーが止まる原因) | `cf881c0` | [C02C_READ.md](C02C_READ.md) |
| F9の早送り。起動約84秒分が46.5秒(約1.8倍) | `65cd16d` | [INPUT_KEYBOARD.md](INPUT_KEYBOARD.md) |
| ファイル操作の試験とProDOSの検査 | `bfef7dc` | [OS_FILE_OPERATIONS.md](OS_FILE_OPERATIONS.md) |
| Finderのメニューの試験の案内を改善 | `6f1ba48` | [GUI_OS_NATIVE.md](GUI_OS_NATIVE.md) |

## 試験の状態

- 窓を使う試験(キーボード、フォーカス、マウス座標、ボタン、保存、ファイル操作、Finderのメニュー)は、レモンの操作で合格。
- 保存の試験は、レモンの承認で条件を1つ変えて合格とした。詳細は[OS_FILE_OPERATIONS.md](OS_FILE_OPERATIONS.md)。
- ディスクのコピー中の早送り(F9)は、約1.7倍(2026-12-29、#4170)。[PLAYER_SPEED.md](PLAYER_SPEED.md)

- 2026-12-27: 自動試験95本は、時刻の修正(`8b6ac9a`)と同じソースと試験の内容で合格(窓を開く`video-host`と`video-integration`を含む)。その後の`src`の変更はない。[VALIDATION.md](VALIDATION.md)
- 95本とは別に、CPUの全命令の比較`tests/test.py cpu-vectors`も10,240例すべて一致。データは`build/cpu-vectors/`に取得し、登録しない。[CPU_CYCLE_VALIDATION.md](CPU_CYCLE_VALIDATION.md)
- 5.25インチでのディスクの入替えは窓なしで(#4154)、#3989を直した版は窓で(#4172)確かめた(2026-12-29)。

## 12月28日に入れたもの

- 起動スクリプト`--script`(#4056)。[START_SCRIPT.md](START_SCRIPT.md)
- 設定の整理(#4129)とCtrl+F2(#3883)。[SETTINGS.md](SETTINGS.md)。データの引継ぎと実行ファイルの置換えも済み、レモンが窓で確認した。macOSのOption+F2は#3881。窓でのゲームパッドの割当ての保存も確かめた(2026-12-29、#4157)。コード領域の空きは、使わないSigma付属の語を外して3,690 opに増やした([APP.md](APP.md))。
- 途中の状態の保存と復元(#4146)。F1で保存、F2とF3でスロット1〜5の切替え、F4で復元。[USER_GUIDE.md](USER_GUIDE.md#途中の状態を保存して戻る)。2026-12-28、レモンが窓で確認した。
- 起動スクリプトの一覧(#4144)。引数なしで起動した時に開く。[START_SCRIPT.md](START_SCRIPT.md#一覧から選ぶ)。2026-12-28、レモンが一覧から起動し、窓で確認した。
- ゲームパッドをキーに割り当てる機能(#4057)。[GAMEPAD.md](GAMEPAD.md)
- 部品の作成(`scripts/app-source.ps1`)を約69秒から約4秒に短縮。出力は同じ。
- ゲームパッドの入力と`--script`での起動は、レモンが窓で使い、反応の遅れ、動きと音にも問題なしと確認した(2026-12-28、#4077)。窓でのSilpheedの読込みは、測定した範囲では実時間どおりに動く([VALIDATION.md](VALIDATION.md))。
- 起動スクリプトの例は`examples/`。ゲーム用の7本は、Git対象外の`disks/boot/`にあり、IIgsの設定は[設定ファイル](SETTINGS.md)を使う。
- 3.5インチのゲームは、`RESET`の後に`PR#5`で直接起動できる。TetrisはFinderから起動し、Tool025を含むハードディスクを使う。
- Silpheedは、タイトルの後に黒い画面が60秒ほど続き、その後オープニングが始まる。黒い間にReturnを押すと、1枚目、約2分後に2枚目を求め、AREA 01が始まる。`disks/boot/silpheed.boot`はここまでを自動で行う(窓なしと、2026-12-29に窓で確認。窓では、起動から約170秒でAREA 01)。
- `--interleave3`(スクリプトは`INTERLEAVE3`): 3.5インチのセクターの並びを3:1にする。標準は2:1。SilpheedとThexderのスクリプトで使う。理由と比較は[GCR35_REFERENCE.md](GCR35_REFERENCE.md)。レモンが窓で「黒い画面で止まる」と報告した件は、読込みの途中で終了していた(保存した状態の写しから続けると、次のディスク交換まで進んだ)。2026-12-29に、窓でゲームが始まることを確かめた(#4159)。
- 未搭載のバンク80〜DFは、読むとバンク番号、書込みは無視とした。Silpheedのタイトルより前にReturnを押すと-4502で止まっていた件の対応。根拠は[UNPOPULATED_RAM_REFERENCE.md](UNPOPULATED_RAM_REFERENCE.md)。E2〜EFは従来どおり停止する。
- **スクリプトを窓なしで撮る道具:** Git対象外の`build/boot-shot/`。`build.py`で部品を作り、`shot.py <最後の画面> <間隔> <スクリプト…>`で、スクリプトごとに1枚の画像を作る。保存はしない。

## 12月27日に入れたもの

| 内容 | コミット | 参照 |
|---|---|---|
| 終了時の状態から続ける`--resume`(#3129) | `6a41574` | [APP.md](APP.md) |
| F8でのマウスの取り込み(#3128) | `c147494` | [INPUT_MOUSE.md](INPUT_MOUSE.md) |
| `--pram`の省略 | `9ceb0d0` | [APP.md](APP.md) |
| 起動中のディスクの入替え(#3980) | `46da376` | [APP.md](APP.md) |
| ディスクの交換に気付かない不具合(#3989) | `82b6a97` | [APP.md](APP.md) |
| 命令途中のABORTは実装しないと決定(#3165) | `9438643` | [CPU_CYCLE_PLACEMENT.md](CPU_CYCLE_PLACEMENT.md) |
| 画面に関わる読み書きの時刻(#3877) | `8b6ac9a` | [TIMING_MODEL.md](TIMING_MODEL.md) |

枠の色に残る1周期の違い(#3877): ゲーム画面の周りには、色の付いた枠があり、ソフトがこの色を変えた時、別のエミュレーター(MAME)より100万分の1秒ほど遅れて変わる。ROM01実機の位相は、実機の測定が得られたら改めて始める。

## 12月26日に直した表示

- 画面の本体も、外枠と同じApple IIgsの固定色を使う(`4b890de`)。[VIDEO_RENDERER.md](VIDEO_RENDERER.md)
- 3915: 起動からの速度を測り直した。平均は実機の1.4〜2.0倍。Super Mario Bros.のゲーム画面は、同じ条件で約0.69倍から約1.3倍になった。[PLAYER_SPEED.md](PLAYER_SPEED.md)
- 3902: プレイヤーは`roms/344s0047.bin`があれば、実機の字形で文字を表示する(`4249e08`)。[PLAYER.md](PLAYER.md)

## 残っているタスク

2026-12-28に、文書に残っていた結果の出ていない記述を整理した(#4150)。文書の修正と削除、タスクへの振り分けは終わっている。2026-12-30に、その時の残りのタスクもすべて終わった。

今残っているのは、0.1.0の配布物の動作の確認だけ。

| tque | 内容 |
|---|---|
| 4431 | macOSのpkgのインストールと、窓、音、キーの動作 |
| 4432 | Windowsにインストールしたものの窓の動作 |

詳しい内容は`tque show 番号`。

**クロが試験、調査したもの(2026-12-29)**

どれも窓なしで行い、`src`は変えていない。

| tque | 結果 |
|---|---|
| 4152 | 初期値を変えてもROM 01の起動は左右されない。差は、動く絵の時間のずれと、残る旗や控えの値だけ。[MMU_REFERENCE.md](MMU_REFERENCE.md) |
| 4153 | 3:1の並びでの書込み、保存、読み直しは正しい。[GCR35_REFERENCE.md](GCR35_REFERENCE.md) |
| 4154 | 5.25インチの入替えは、ProDOS 2.4で正しく認識される。[FLOPPY525.md](FLOPPY525.md) |
| 4155 | Silpheedの誤り。ハンドルを1ワードずれた所から読む。[UNPOPULATED_RAM_REFERENCE.md](UNPOPULATED_RAM_REFERENCE.md) |
| 4163 | 320モードのDark Castleで、マウスの位置は6か所とも一致。[INPUT_MOUSE.md](INPUT_MOUSE.md) |
| 4164 | Dark CastleとShanghai IIは、交換して先へ進む。[DISK_SWAP_PLAN.md](DISK_SWAP_PLAN.md) |
| 4165 | C02E、浮いたバス、SHRの時刻は、MAMEの式とすべて一致。[TIMING_MODEL.md](TIMING_MODEL.md) |
| 4166 | 公開の試験データ40,000例がすべて一致。`tests/test.py cpu-decimal`を加えた。[CPU検証の範囲](../tests/cpu/README.md) |
| 4167 | 特殊な形式の5.25インチディスクが手元になく、確認できない。[FLOPPY525.md](FLOPPY525.md) |
| 4168 | MAMEのCPUはABORTの入力を受けても何もしない。使う機器は見つからなかった。[CPU_CYCLE_PLACEMENT.md](CPU_CYCLE_PLACEMENT.md) |
| 4169 | 音量の測定者が分かった。残りは資料になく、確認できない。[SPECIFICATION.md](SPECIFICATION.md)、[SCC_BOOT_REFERENCE.md](SCC_BOOT_REFERENCE.md) |

途中の状態から操作を分岐させる道具は、Git対象外の`build/open-items/branch.py`にある。マウス、キー、ディスクの交換を画面の番号で指定できる。

窓で確かめたもの(2026-12-29): 起動直後の題名(#4158)、`silpheed.boot`でAREA 01まで(#4159)、System 6から開いたSilpheedのディスク2への交換(#4172)、ゲームパッドの割当ての保存(#4157)。結果は[VALIDATION.md](VALIDATION.md)。窓の画像と題名を記録する道具は、Git対象外の`build/open-items/watch.ps1`。

速度の測定(2026-12-29): 操作中、窓の表示、コピー中とも実機と同じ速さを保つ(#4170)。PCの速さが変わる主な条件は、同じコアの共用とWindowsの省電力の扱い(#4171)。[PLAYER_SPEED.md](PLAYER_SPEED.md)

**MacとLinuxでの確認(2026-12-30に終了)**

レモンがMac(#4280)とLinux(#4281)の窓で操作し、どちらも11項目すべてに合格した。i7(Linux)は、実機の速度に追いついていない。2026-12-30に高速化し、残りの方法は効果が小さいので#4292は終えた。結果は[VALIDATION.md](VALIDATION.md)と[PLAYER_SPEED.md](PLAYER_SPEED.md)。

どちらもクローンしたリポジトリで動かす。手順、ROM、ディスク、結果は`D:\syncthing\apple2gs-test\`にある。LinuxではPowerShellを使わず(レモンの指示)、`scripts/build-release.sh`で作る。窓を開かない自動試験は`python3 tests/test.py`で、3機種とも同じものを使う(#4296)。

音の途切れは、WindowsとMacでは0回(#4344)。i7では残る。ここまでの作業は、2026-12-30にすべて終わった。

Windows 11以外のWindowsでの確認は省略。4160の備考に、変更しないと決めた行の場所がある。

`--resume`の時計は、続けた直後にFinderで新しいフォルダーを作り、左Alt+Iで作成日時を見ると確かめられる。

Super Hi-Resの画面の行の設定(SCB)への書込みが、その行の設定を読む時刻とちょうど重なった時、行によって使う値が変わる。影響が出たソフトは見つかっていないので、直さずに記録だけ残す(2026-12-30、レモンの決定。[PLAYER_SPEED.md](PLAYER_SPEED.md))。

対応していないI/O番地の一覧は[SPECIFICATION.md](SPECIFICATION.md)にある。使うソフトが見つかった時に対応する。ジョイスティックは1本で、ゲームパッドをつなぐ([GAMEPAD.md](GAMEPAD.md))。

音源とPCM(P5、3096)は完了した。出力のフィルターとregisterの減衰は、レモンの決定で入れていない([DOC_REFERENCE.md](DOC_REFERENCE.md))。

IWMの8MHz、TEST、MZ-resetは未対応のまま、使われたら-4650で止める(3629、レモンの承認で完了)。必要なソフトが見つかった時に対応する。

## レモンの判断が必要なこと

今はない。次のことは、2026-12-28にレモンが決めた。

- 21:05の配布物は、インストールしない。文書からも、インストールに関する記述を除いた。
- 実機がないと分からないことは、「確認できない」と書く。
- 似た意味の別の言葉で書かれた73行は、文を変えずに残す。
- Tetrisの直接起動を、MAMEやKEGSと比べる作業は登録しない。

## 守ること

- Sigmaは変更しない。PATHの`sigma`を使い、版を固定しない(2026-12-27の確認時は0.15.10。F8の取り込みに0.15.9以降が必要)。音と画像は、共通の仕組みとしての拡張なら検討できる。変更が必要な時は別途相談する。
- `D:\home\source\zig\forthz`と`D:\home\source\forth\FM7emu`は読み取り専用。
- ROM、ゲーム、私有の媒体はGitHubへ登録せず、原本も変更しない。
- GPLなどの参照コードは移植しない。
- 結果の出ていないことを文書に残したままにしない。まだ行っていないのか、実機などがなくて確認できないのかを書き分け、対応方法を示してレモンの判断を受け、タスクに登録する。
- 質問にはまず答え、修正は指示を受けてから行う。タグ、リリース、配布物の作成も同じで、配布物はレモンが`-Sign`付きで作る。

## 作業上の注意

- **コード領域:** 上限は65,535 opで、空きは2,993 op(2026-12-28、単体の実行ファイルの全部品で測定。起動スクリプトとゲームパッドを含む)。下限までは約990 op。大きな機能を足す時は、先に空きを増やす。部品だけで測ると実際より多く出る。2,000を下回りそうなら止めて相談する。`REQUIRE-EXTENSION`は約1,400 opを使うので避ける。例外は単体の実行ファイルで、ZIPの展開とCRC32に使う。上の空きは拡張を含む。実行ファイルの下限は2,000 opとする(2026-12-27、レモンの了承で4,500 opから下げた。[APP.md](APP.md))。
- **途中の状態のファイル:** `state.bin`と`slot-1.bin`〜`slot-5.bin`は、作った実行ファイルでしか使えない。実行ファイルを作り直したら、Silpheedの開始状態も作り直す。`python build/boot-shot/keep.py`(約3分)で`disks/boot/new-k`と`new-j`ができる。レモンが使っていないかを更新時刻で確かめてから、`silpheed-state`、`silpheed-joy-state`と、それぞれの`-start`を入れ替える。`res.py`と`sheet.py rk rj`で画面を確かめる。
- **大きいファイルの比較:** `sha256sum`を使う。`diff -rq`は、86 MBの状態ファイルで約137 GBのメモリーを使い、PCのメモリーを使い切った。
- **tque:** `tque edit -n`は備考を追記せず**置き換える**。`tque show`で元の備考を読み、追記した全文を`--note-file`で渡す。
- **改行:** CRLFとLFが混在しているので、編集時は元の改行を保つ。
- **Git Bash:** 出力の先頭が欠けることがある。ファイルへ書いてから読む。
- **窓の試験:** 開く前にレモンへ手順を伝え、合図を受けてから開く。Finderのメニューの試験は、別の窓が前面に出ると止まる。止まった時は、前面に出たプログラム名がエラーに残る。
- **作業用の道具:** Git対象外の`build/proto-65816/fix/`にある。消すと失われる。
  - `tree.sh <新しい名前> 7 - "<試験名の一覧>"`: ステージした内容だけを取り出して試験する。
  - `s9-tests.txt`: 自動試験89本の一覧。全95本は、これに`doc-mix gcr525 floppy525-drive floppy525 player-floppy525 app-cli`を足す。`video-host`と`video-integration`は小さな窓を開くので、始める前にレモンへ知らせる。全部合格しても`tree.sh`の終了コードは1になるので、`tree-<名前>/summary.txt`で数える。
  - `s6win.ps1 -Slices <数> -Timeout <900以下> -Out <名前>`: 確認用の窓を開く。
  - `s1size.fs`: コード領域の空きを測る。`sigma -m256M`で実行する。
- **速度を前後で比べる道具:** Git対象外の`build/speed-3877/`にある。使い方と注意は[PLAYER_SPEED.md](PLAYER_SPEED.md)。測定はレモンの合図を待ち、始める前に`Get-Process sigma`などで他の処理がないかを見る。
- **ソフトを窓なしで調べる道具:** Git対象外の`build/smb-key/`にある。
  - `run2.py <名前> <最後の画面> <画像の間隔> <フロッピー|-> <ディスク> <計画…>`: 計画は`画面:HID[+HID]`、`h:画面:HID:長さ`、`m:画面:DX:DY:ボタン`。画像は`build/repro/<名前>/`に出る。
  - `runbig.py`: 指定した画面から命令を記録する。`dis4.py`と`dis8.py`: ROMの逆アセンブル。
- **Codexのレビュー:** 依頼文と回答は、Git対象外の`build/codex-cursor/`の`BRIEF.md`と`answer.md`にある。
