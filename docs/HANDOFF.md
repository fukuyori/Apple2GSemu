# 引き継ぎ

2026-12-26時点。担当はクロ、利用者はレモン。作業場所は`D:\home\source\forth\apple2gs`、PowerShell。文書の全体は[一覧](README.md)、過去の引き継ぎは[HANDOFF_HISTORY.md](HANDOFF_HISTORY.md)にある。

## 今の状態

- 実機の速度で動き、音も出る。窓で操作でき、System 6の起動、Finderの操作、Teachでのコピー・保存・読み直しまで確認済み。
- 最新の変更は`git log`で確かめる。
- 速度は#3855で大きく改善した。主因はCPU、音源、画面の細かい単位の処理だった。Super Mario Bros.のゲーム画面が実機より遅い問題も、画面への書込みを速くして直した(#3915)。速度の測定は、レモンの合図を待って始める。手法と効果のまとめは[PERFORMANCE.md](PERFORMANCE.md)、現在の速度は[PLAYER_SPEED.md](PLAYER_SPEED.md)。過去の記録にある「約0.18倍」「調査は途中」は改善前の話。
- 他のキーを押したままCommandやOptionを押すと、C061/C062を直接読むソフトに伝わらない問題を直した(Super Mario Bros.で歩きながらジャンプできなかった)。内容は[ADB_REFERENCE.md](ADB_REFERENCE.md)。このゲームは数字の1で始まり、4と6で左右、左Altでジャンプ、右Altで走る。2026-12-26にレモンが窓で遊び、受け入れた(#3128)。
- 窓でAltと文字キーを同時に押すと警告音が鳴る問題は、Sigma 0.15.8で直った([ForthSigma #14](https://github.com/fukuyori/ForthSigma/issues/14))。実行ファイルはSigmaの窓の処理を含むので、0.15.8以降で作る。レモンが感じた動作の遅さも、0.15.8で作った版では問題なしとの回答だった。遅さの理由は測っていない。操作中の速度も未測定。
- 単体で動く実行ファイル(#3130)は完成し、レモンが窓で受け入れた。内容は[APP.md](APP.md)。リリース用とインストーラー用のスクリプト(#3131、#3132)もでき、署名付きで作成した。インストールの確認は、レモンの判断で行っていない(#3134で扱う)。文書(#3133)も整理した。F10(#3883)は、レモンの指示で一旦中止。コードは変更していない。

## 起動方法

普段は単体の実行ファイルを使う([利用の手引き](USER_GUIDE.md))。開発では次を使う。

```powershell
pwsh -NoProfile -File scripts/run-player.ps1 -RunWindow `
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
- まだ測っていないもの: ディスクのコピー中の早送りの倍率。F9を使ってコピーし、IIgsの時間と実時間を比べれば測れる。

- 2026-12-26: 自動試験95本は、ジョイスティックの応答(3927)を入れた内容で合格。[VALIDATION.md](VALIDATION.md)

## 12月26日に直した表示

- 画面の本体も、外枠と同じApple IIgsの固定色を使う(`4b890de`)。[VIDEO_RENDERER.md](VIDEO_RENDERER.md)
- 3915: 起動からの速度を測り直した。平均は実機の1.4〜2.0倍。Super Mario Bros.のゲーム画面は、同じ条件で約0.69倍から約1.3倍になった。[PLAYER_SPEED.md](PLAYER_SPEED.md)
- 3902: プレイヤーは`roms/344s0047.bin`があれば、実機の字形で文字を表示する(`4249e08`)。[PLAYER.md](PLAYER.md)

## 残っているタスク

| tque | 内容と状態 |
|---|---|
| 3128 | 選んだソフトの継続動作の受入れ |
| 3129 | 実行途中の状態の保存。コード領域の空きが少ないので、始める前にレモンと相談する |
| 3134 | 配布物の最終確認。インストールとアンインストールは、レモンの指示を待つ |
| 3883 | F10でControl Panelを開く。**一旦中止。レモンの指示があるまで再開しない** |
| 3881 | キー割当ての詳細。MacとLinuxの確認には、それぞれの実機が必要 |
| 3877 | 時刻精度の残り。ROM01実機の位相は、一次資料か実機の測定がないと確認できない |
| 3165 | 命令途中のABORT。着手の時期はレモンが決める |

対応していないI/O番地の一覧は[SPECIFICATION.md](SPECIFICATION.md)にある。使うソフトが見つかった時に対応する。ジョイスティックは、何もつないでいない状態として応答する(3927)。

音源とPCM(P5、3096)は完了した。出力のフィルターとregisterの減衰は、レモンの決定で入れていない([DOC_REFERENCE.md](DOC_REFERENCE.md))。

IWMの8MHz、TEST、MZ-resetは未対応のまま、使われたら-4650で止める(3629、レモンの承認で完了)。必要なソフトが見つかった時に対応する。

## レモンの判断が必要なこと

- 次に進める作業。
- `--pram`を省略できるようにするか。空の256 byteでもSystem 6が起動することは確認した。
- PCのゲームパッドなどを、ジョイスティックとして使えるようにするか。
- 起動中のディスクの入替え、ディスクを選ぶ画面を作るか。

## 守ること

- Sigmaは変更しない。PATHの`sigma`を使い、版を固定しない(確認時は0.15.8)。音と画像は、共通の仕組みとしての拡張なら検討できる。変更が必要な時は別途相談する。
- `D:\home\source\zig\forthz`は読み取り専用。
- ROM、ゲーム、私有の媒体はGitHubへ登録せず、原本も変更しない。
- GPLなどの参照コードは移植しない。
- 質問にはまず答え、修正は指示を受けてから行う。タグ、リリース、配布物の作成も同じで、配布物はレモンが`-Sign`付きで作る。

## 作業上の注意

- **コード領域:** 上限は65,535 opで、空きは4,674 op(2026-12-26、単体の実行ファイルの全部品で測定。3915、二重起動、同時押しの修正の後)。部品だけで測ると実際より多く出る。4,500を下回りそうなら止めて相談する。`REQUIRE-EXTENSION`は約1,400 opを使うので避ける。例外は単体の実行ファイルで、ZIPの展開とCRC32に使う。診断部品がないため、拡張を含めた空きは4,674 op。実行ファイルの下限は4,500 opとする(2026-12-26、レモンの了承。[APP.md](APP.md))。
- **tque:** `tque edit -n`は備考を追記せず**置き換える**。`tque show`で元の備考を読み、追記した全文を`--note-file`で渡す。
- **改行:** CRLFとLFが混在しているので、編集時は元の改行を保つ。
- **Git Bash:** 出力の先頭が欠けることがある。ファイルへ書いてから読む。
- **窓の試験:** 開く前にレモンへ手順を伝え、合図を受けてから開く。Finderのメニューの試験は、別の窓が前面に出ると止まる。止まった時は、前面に出たプログラム名がエラーに残る。
- **作業用の道具:** Git対象外の`build/proto-65816/fix/`にある。消すと失われる。
  - `tree.sh <新しい名前> 7 - "<試験名の一覧>"`: ステージした内容だけを取り出して試験する。
  - `s9-tests.txt`: 自動試験89本の一覧。
  - `s6win.ps1 -Slices <数> -Timeout <900以下> -Out <名前>`: 確認用の窓を開く。
  - `s1size.fs`: コード領域の空きを測る。`sigma -m256M`で実行する。
