# 2026-12-25 引き継ぎ(ここだけを優先)

担当はクロ、利用者はレモン。作業場所は`D:\home\source\forth\apple2gs`、PowerShell。確認時点は2026-12-25 22時ごろ。この節と以下の古い節が食い違う時は、この節を正とする。`PLAYER.md`と`PROGRESS.md`の先頭にある12月24日の「この項目を優先」も当時の記録である。

## 今の状態

- 実機の速度で動き、音も出る。窓で操作でき、System 6の起動、Finderの操作、Teachでのコピー・保存・読み直しまで確認済み。
- 最新の変更は`git log`で確かめる。
- 速度は#3855で大きく改善した。主因はCPU、音源、画面の細かい単位の処理だった。ただし、Super Mario Bros.のゲーム画面は約0.75倍(仮の値)で、原因を#3915で調べる。測定はレモンの合図を待って始める。手法と効果のまとめは[PERFORMANCE.md](PERFORMANCE.md)、現在の速度は[PLAYER_SPEED.md](PLAYER_SPEED.md)。12月24日の節の「約0.18倍」「調査は途中」は改善前の話。
- 単体で動く実行ファイル(#3130)は完成し、レモンが窓で受け入れた。内容は[APP.md](APP.md)。リリース用とインストーラー用のスクリプト(#3131、#3132)もでき、署名付きで作成した。インストールの確認は、レモンの判断で行っていない(#3134で扱う)。次は文書(#3133)。F10(#3883)は、レモンの指示で一旦中止。コードは変更していない。

## 起動方法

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

- 自動試験89本と`player-persistence`は`65cd16d`の内容で合格。その後の変更は試験用スクリプトと文書だけ。
- 窓を使う試験(キーボード、フォーカス、マウス座標、ボタン、保存、ファイル操作、Finderのメニュー)は、レモンの操作で合格。
- 保存の試験は、レモンの承認で条件を1つ変えて合格とした。詳細は[OS_FILE_OPERATIONS.md](OS_FILE_OPERATIONS.md)。
- まだ測っていないもの: ディスクのコピー中の早送りの倍率。F9を使ってコピーし、IIgsの時間と実時間を比べれば測れる。

- 2026-12-26: 自動試験94本と`player-persistence`は`4249e08`の内容で合格。

## 12月26日に直した表示

- 画面の本体も、外枠と同じApple IIgsの固定色を使う(`4b890de`)。[VIDEO_RENDERER.md](VIDEO_RENDERER.md)
- 3908: 起動からの速度を測った。仮の値で、平均は実機の1.1〜1.9倍。ただしSuper Mario Bros.のゲーム画面は約0.75倍(3915、原因は未調査)。他の処理を止めて測り直す。測定はレモンの合図を待つ。[PLAYER_SPEED.md](PLAYER_SPEED.md)
- 3902: プレイヤーは`roms/344s0047.bin`があれば、実機の字形で文字を表示する(`4249e08`)。[PLAYER.md](PLAYER.md)

## 残っているタスク

| tque | 内容と状態 |
|---|---|
| 3883 | F10でControl Panelを開く。**一旦中止。レモンの指示があるまで再開しない** |
| 3881 | キー割当ての詳細。MacとLinuxの確認には、それぞれの実機が必要 |
| 3877 | 時刻精度の残り。ROM01実機の位相は、一次資料か実機の測定がないと確認できない |
| 3165 | 命令途中のABORT。着手の時期はレモンが決める |
| 3629 | IWMの残り。8MHz、TEST、MZ-resetの動作は未対応で、使われると停止する。IIgsのHardware Referenceでは、どれも0を指定する範囲。System 6、3.5インチ、ProDOS 2.4の実行では、ここで停止していない。続けるかはレモンの判断待ち |
| 3782、3628(完了) | 5.25インチ。レモンが2026-12-26に`disks/ProDOS_2_4.dsk`を指定した。140KB、DOS順、ボリューム名`PRODOS.2.4`。3782は3891〜3895に分け、3891(イメージとトラックの変換)と3892(ドライブの機械モデル)、3893(IWMへの接続と3.5との切替)、3894(プレイヤーでの指定と別保存)、3895(起動、書込み、保存、再開を窓で確認)がすべて完了。詳細は[FLOPPY525.md](FLOPPY525.md) |
| 3120〜3124 | 音源とPCM。発音と実時間の再生は組み込み済み。2026-12-26に照合し、残りを子タスク3884〜3890へ分けた。3884(振幅変調の修正)、3888(待ち行列の記録と閉じる処理の再試行)、3889(合成標本の試験)、3890(synthLABの実聴と継続)は同日に完了。3885(3倍出力と音量曲線)も同日に完了し、聴き比べて標準にした。以前の音は`-StraightSound`で選べる。3887(転送中の重複アクセス)も完了し、停止せずに固定参照と同じ扱いにした。残りは3886と、ミュート中のタイマーの確認(3124) |
| 3125〜3134 | タスク化、性能評価、状態の保存、配布。3127なども速度改善の結果と照合してから始める |

## レモンの判断が必要なこと

次に進める作業。

## 守ること

- Sigmaは変更しない。PATHの`sigma`を使い、版を固定しない(確認時は0.15.7)。音と画像は、共通の仕組みとしての拡張なら検討できる。変更が必要な時は別途相談する。
- `D:\home\source\zig\forthz`は読み取り専用。
- ROM、ゲーム、私有の媒体はGitHubへ登録せず、原本も変更しない。
- GPLなどの参照コードは移植しない。
- 質問にはまず答え、修正は指示を受けてから行う。タグ、リリース、配布物の作成も同じで、配布物はレモンが`-Sign`付きで作る。

## 作業上の注意

- **コード領域:** 上限は65,535 opで、空きは5,983 op(2026-12-26、3.5インチと5.25インチを両方指定した実際の起動プログラムで測定。3905の後)。部品だけで測ると実際より多く出る。5,000を下回りそうなら止めて相談する。`REQUIRE-EXTENSION`は約1,400 opを使うので避ける。例外は単体の実行ファイルで、ZIPの展開とCRC32に使う。診断部品がないため、拡張を含めた空きは4,879 op。実行ファイルの下限は4,500 opとする(2026-12-26、レモンの了承。[APP.md](APP.md))。
- **tque:** `tque edit -n`は備考を追記せず**置き換える**。`tque show`で元の備考を読み、追記した全文を`--note-file`で渡す。
- **改行:** CRLFとLFが混在しているので、編集時は元の改行を保つ。
- **Git Bash:** 出力の先頭が欠けることがある。ファイルへ書いてから読む。
- **窓の試験:** 開く前にレモンへ手順を伝え、合図を受けてから開く。Finderのメニューの試験は、別の窓が前面に出ると止まる。止まった時は、前面に出たプログラム名がエラーに残る。
- **作業用の道具:** Git対象外の`build/proto-65816/fix/`にある。消すと失われる。
  - `tree.sh <新しい名前> 7 - "<試験名の一覧>"`: ステージした内容だけを取り出して試験する。
  - `s9-tests.txt`: 自動試験89本の一覧。
  - `s6win.ps1 -Slices <数> -Timeout <900以下> -Out <名前>`: 確認用の窓を開く。
  - `s1size.fs`: コード領域の空きを測る。`sigma -m256M`で実行する。

---

以下は過去の時点の記録。

# 2026-12-24 20:45 引き継ぎ（最優先）

担当はロク、利用者はレモン。作業場所は`D:\home\source\forth\apple2gs`、PowerShell。今回の依頼は引き継ぎ作成のみ。ここで止め、コード修正・性能調査・GUI試験を自動再開しない。

## 最も重要な訂正：速度調査は途中

レモンの指摘は速度低下の原因についてであり、コピー途中の例外とは別の話である。ロクは両者を取り違えたうえ、速度の主因を絞り込む前に中止を判断した。この判断は早計だった。

**「十分に調査したが原因不明」ではない。入力・描画・待機の時間とマウス滞留を測ったところで止まっており、残る約666秒の処理別内訳をまだ調べていない。** CPU命令処理、MCU、bus、event dispatch、trace/log、loopのどれが最大の費用かを判定する計測は行っていない。

現在が約0.18倍という事実はあるが、実機相当まで改善可能か・不可能かを判断する材料は不足している。「実機並みを達成できない」「速度の原因を調査済み」と説明してはならない。「約5.6倍必要」は今回の測定値を等速へ換算した値で、改善不能の根拠ではない。以前の「実用速度を前提に続ける根拠がない」という記述は、この訂正を優先して読む。

レモンの直近の確認に対し、ロクは「調査して不明ではなく、必要な調査をまだ行っていない」と回答済み。その後の依頼は引き継ぎ作成であり、性能調査の再開許可には読み替えない。

## 測った事実と証跡

最新実画面の基点：`build/os-file-acceptance-1d458a21ff9a4c1d87114e308656ea36/`。
実行work：同基点の`project/build/player-2ea1bd474ee642219bbd003ea60ef963/`。以下はこのwork内。

| 観測 | 値・意味 |
|---|---|
| 記録数 | PLAYER-OBSERVEとPLAYER-MOUSE-OBSERVE各586件 |
| 観測区間の実時間 | 705.967727秒 |
| 同区間のゲスト時間 | 126.630644秒、実時間比0.179372 |
| 入力処理 | 0.922719秒 |
| 描画処理 | 38.855925秒 |
| 待機処理 | 0.030340秒 |
| 残余 | 666.158743秒。CPU単体時間ではなく、上記以外の処理とscheduling等を含む |
| mouse queue | 最大17・終了0、旧非集約試験は最大128・終了94 |
| 集約・Talk0 | 集約1,549件、開始5,769・応答準備720・commit720・abort0 |
| 最後の約21秒 | queueは空、Talk0開始は459回増加。送信件数が増えないことだけで停止と判定しない |
| 利用者の判定 | 「早くなったが、まだ操作可能とは言えない」 |

`latency-summary.json`が集計、`latency-observations.json`が全観測、`diagnostic/stdout.log`が元ログ、`diagnostic/report.json`が機器状態と入力指紋。入力操作と区間が違うため、旧試験との比を制御された高速化率として扱わない。新ログのschema30値は[PLAYER_LATENCY.md](PLAYER_LATENCY.md)を参照。

## 保持している実装と検証

- イベント検索索引を`src/timing.fs`へ採用。固定32M命令headlessの単発比較444.155→389.724秒、機器状態・RAM・画像・媒体・PRAM・event予定一致。独立5,118,797検査と19本回帰成功。[EVENT_TIMING_PERFORMANCE.md](EVENT_TIMING_PERFORMANCE.md)。DOC私有試作は効果が小さく、本体へ採用していない。
- マウス移動集約を`src/adb-mouse.fs`、bridge、native、runnerへ実装。native既定は集約、`-ExactMouseMotion`で従来方式。直接の従来ENQUEUEとheadless既定は非集約。独立wire96,235検査、方式切替・終了復元237検査、関連17本回帰成功。合成packet1,002→19は実OSの速度測定ではない。[MOUSE_RESPONSE_PLAN.md](MOUSE_RESPONSE_PLAN.md)。
- 関連証跡は`build/mouse-regression-5b98926cebbd41b7805d6a1b5b5cb77c/summary.json`、`build/adb-mouse-coalescing-34b76e17370341e789c3aecb35da57cb/result.json`、`build/player-mouse-policy-c92cb18b554d450499c2c9afcd63b309/result.json`。
- 原本ROM・媒体は変更せず、RAM COWと私有コピーだけを使う。保護対象20件を引き継ぎ作成時にも再照合し一致。

## コピー中の例外停止（速度調査とは分ける）

20:10:30起動、20:22:18に58,535,231命令後、命令開始03:4104からE0:C02C readでGS-UNMAPPED (-4502)。15分期限や通常closeではない。最終PNGは「Reading: Teach」「Items remaining to be copied: 1」。診断HDD exportはFS整合性検査成功だが`/HARDDISK/TEACH`なし、通常の保存世代を公開していない。`copy-interruption-inspection.json`に記録。診断exportを成功世代へ昇格させない。

レモンの「必要です」を受け、C02C readだけ既存FLOAT hookへ渡す1行を`src/mmu.fs`に加えた。一次FW Beta E-5では文字ROMのtest read口だが通常値の規定はなく、MAME互換の浮動値を選ぶ限定方針。KEGSは通常0と異なる。実機値とは断定しない。書込み、未知IO、test mode範囲は広げない。[C02C_READ.md](C02C_READ.md)。

この修正は中止時点の途中状態で保持している。既存12本回帰は成功（`build/c02c-regression-d3801b56fb1f4cf184c07f568f1cd47f/summary.json`）だが、専用fixture`tests/c02c-read.fs`は作成されていない。`scripts/test-c02c-read.ps1`だけがあるため、現状そのwrapperを実行しても専用検証はできない。C02C専用検証や実コピー成功へ読み替えない。レビューagentの読取り確認は終了、fixture担当はinterrupt済み。

## タスク状態と、再開指示があった場合の順序

| tque | 状態 |
|---|---|
| 3119、3799 | 実操作の受入は成功しておらず、停止したまま保持 |
| 3800 / 3801 | SaveText / ReadBack。前段コピー成功がないため進めない |
| 3831〜3835 | 診断拡充と集約の実装・自動検証を記録済み |
| 3841 | 定期観測の集計だけを完了。速度主因の特定を完了したタスクではない |
| 3842 / 3843 | 中止で管理上閉鎖。C02C修正・専用試験の完了を意味しない |
| 3844 | C02C差分の読取りレビューのみ終了 |
| 3847 | 【保留】速度低下の主因を処理別計測で調査。再開指示を受けるまで開始しない |
| 3846 | 今回の引き継ぎ作成 |

再開を依頼された場合、最初に依頼が「速度の原因調査」なのか、別の作業なのかを確認する。速度調査なら3847を対象とし、既存ログと実行経路を読んだ後、残余の処理別費用を測る。計測追加が必要なら私有headless比較で観測費用を測り、guest clock・入力・実行内容を変えていないことと最終状態一致を検証する。まず原因と改善余地を示し、C02C修正やGUIコピーを速度調査の代替にしない。調査が30分以上になる見込みなら、開始前に子タスクへ分割する。

## Git・資産・実行状態

20:42時点のHEADとローカルorigin/mainはいずれも`c72e4c8da3a36052321ec8511738ac24f13af52b`。リモートサーバーへの照会は今回行っていないため、これを最新リモート一致と説明しない。最新AGENTSに従いコミット・プッシュ・タグ・リリースは行わない。作業ツリーには上記変更と前段のOSファイル受入準備が残る。引き継ぎ作成時の`git status --short`を`build/handoff-3846/git-status.txt`へ保存した。

`roms/`、`disks/`、`build/`、`tmp/`、`data/`は既存のGit除外。ROM・ゲーム・私有媒体を公開しない。保護manifestは`build/player35-assets-7788562c2dd444da8446605aeded8103/os-file-input-guards.json`。媒体選定と読取り検証は[OS_FILE_OPERATIONS.md](OS_FILE_OPERATIONS.md)、[PRODOS_READ.md](PRODOS_READ.md)を参照。

SigmaはPATH上の`sigma`を使い、版を固定しない(2026-12-24、レモンの指示)。以前の記録にある`build/sigma-release/bin/sigma.exe`(0.15.3、SHA256 `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`)は過去の測定に使った版で、今後の指定には使わない。引き継ぎ時点でSigma processは稼働していない。通常の`data/player-state/`へ試験状態を持ち込まない。

---

以下は過去の時点の記録。判断や再開の案内が食い違う場合は、この引き継ぎを優先する。

## 2026-12-24 20:40：実用速度を前提とする作業を中止

レモンから「実機レベルの速度が出ないのであれば、対応は中止するので早めに言って」と指示があった。現状の実画面測定は実時間705.968秒でゲスト126.631秒、約0.179倍。等速には約5.6倍の高速化が必要だが、達成を裏付ける測定や見通しはない。実現不可能と証明したわけではないものの、実用速度を前提に作業を続ける根拠がないため中止する。

3842のC02C対応と3843独立fixture作成を停止し、追加GUI・性能試験・修正を行わない。C02Cの1行変更と説明文書・試験wrapperは途中の状態で保持する。独立fixtureは停止時点では作成されていない。停止前に12本の既存回帰は成功したが、C02C専用検証や実コピーの成功を意味しない。専用Sigmaの稼働なし。原本媒体と既存証跡は保持し、コミット・プッシュは行わない。以下の「続行」「終了予定」「次試験」は中止前の経緯であり、自動再開しない。

## 2026-12-24 20:27 更新：集約版も操作困難、コピー中に例外停止

レモンの開始指示で20:10:30に3799を起動した。レモンは「早くなったが、まだ操作可能とは言えない」と報告。コピーを中断する案内後、レモンから「コピー途中で終了した」と報告があった。終了は20:22:18、15分期限より前の`GS-UNMAPPED (-4502)`であり、通常closeではない。58,535,231命令後、命令開始`03:4104`から`E0:C02C`を読取り停止した。cleanup/secondary/detachは0、専用PID19944は終了した。

最終画像はFinderの「Reading: Teach」「Items remaining to be copied: 1」。診断HDD exportの全ファイルシステム検査は成功したが`/HARDDISK/TEACH`は存在しない。CopyTeach受入は失敗、通常保存世代の公開なし。copy-storeにはlock記録だけがあり、異常終了時の診断exportを次の受入seedへ昇格させない。原本・backup等20guardと実行source指紋は一致。元媒体は保持されている。

586件の定期観測では集約有効、1,549入力を集約し、最大mouse queue17・最終0、pointer最大0、Talk0開始5,769/準備720/commit720/abort0。最終約21秒もTalk0開始は459回増え、queueは空だった。旧試験の最大128/最終94という滞留は今回繰り返していない。ただし入力操作と期間が異なり、制御された速度比較ではない。実時間705.968秒に対しゲスト126.631秒（0.179372倍）、入力0.923秒、描画38.856秒、待機0.030秒、残余666.159秒。残余はCPU/MCU/bus/events/trace/loop/logging/schedulingを含み、CPU単体の費用ではない。集約だけで操作可能とは判定しない。

証跡は`build/os-file-acceptance-1d458a21ff9a4c1d87114e308656ea36/project/build/player-2ea1bd474ee642219bbd003ea60ef963/diagnostic/report.json`、同`stdout.log`・最終PNG、`build/os-file-acceptance-1d458a21ff9a4c1d87114e308656ea36/project/build/player-2ea1bd474ee642219bbd003ea60ef963/latency-summary.json`、`build/os-file-acceptance-1d458a21ff9a4c1d87114e308656ea36/project/build/player-2ea1bd474ee642219bbd003ea60ef963/latency-observations.json`、`build/os-file-acceptance-1d458a21ff9a4c1d87114e308656ea36/project/build/player-2ea1bd474ee642219bbd003ea60ef963/copy-interruption-inspection.json`。controller失敗記録は`build/os-file-acceptance-1d458a21ff9a4c1d87114e308656ea36/copyteach-failure-db7a1c729f094757872b70f701f7e9d5.json`。

3841へ分析結果を記録した。3842でC02CのI/O接続と仕様根拠を調査する。現行MMUとdevice chainにはC02Cの応答処理がない。ローカル参照MAME（BSD-3-Clause）は既定floating bus、KEGS（GPLv3）は通常0、test mode40ではvideo dataとし、参照間で応答値が違う。これだけで実機の応答値を断定せず、修正前に一次資料と採用範囲を確定する。参照コードは移植しない。今回コード修正・追加GUI起動・Sigma再build・Git操作は行っていない。3799/3119は継続、SaveText/ReadBackへは進めない。旧「窓はまだ開いていない」「新contextで開始」の記述はこの結果で置き換える。

## 2026-12-24 19:27 更新（この項目を優先）

レモンの選択1により、native入力の未送信移動集約とTalk0受動観測を実装した。既存ENQUEUEは非集約のまま、native既定は集約、`-ExactMouseMotion`で従来方式を選べる。wire独立96,235検査、方式切替・復元237検査、関連17本回帰が成功。合成1,000移動＋押下・解放はpacket 1,002→19、最大queue 128→4、button別移動合計とedge順序一致。実画面の操作感の改善率には転用しない。

新準備先は`build/os-file-acceptance-1d458a21ff9a4c1d87114e308656ea36/`。Prepare/CopyTeachコンパイル・先行コピーなしSaveText拒否を確認した。窓はまだ開いていない。次は目的・操作・時間を説明して開始指示を受け、反応をレモンが判断する。操作できる場合だけTeachコピーへ進む。各段階上限15分、操作が難しければ中断してログを調べる。過去contextは証跡として保持し、再起動に使わない。コミット・プッシュは行っていない。

以下は各時点の記録。選択待ち・旧contextの案内はこの更新で置き換える。

# 最新の状況：2026-12-24

次の入力試験前の受動観測拡充は3831へ登録済み。レモンの入力方針選択後、新Prepare前にTalk0開始/command/address/TXphase/commit/abort/reset/SRQ/GLU mousefull/CPU IRQ maskを追加し、過去ログでは区別できない報告停止理由を切り分ける。過去のcontext・保存世代を修復や置換で再利用しない。

**19:04の優先事項：入力方針の判断が必要。** rootはイベント検索のactive索引＋24枠以上の全走査fallbackを本体`src/timing.fs`へ採用した。32M headlessは444.155→389.724秒、CPU/MCU/機器状態・RAM・HDD/3.5/PRAM/画像・event予定一致。新`test-timing-index.ps1`の5118797検査、19本回帰も成功。DOC試作はprivate oracle185808ケース成功だが効果が小さく不採用。詳細[EVENT_TIMING_PERFORMANCE.md](EVENT_TIMING_PERFORMANCE.md)。**GUIは開かない。** [MOUSE_RESPONSE_PLAN.md](MOUSE_RESPONSE_PLAN.md)の1=未送信連続motion集約（推奨、button/head保護、軌跡・加速が変わり得る）と2=非集約を維持して速度調査継続について、レモンの選択を受ける。集約コードは実装していない。source採用により過去contextのroot source指紋とは変わっているため、旧contextを次の起動に使わず、判断と実装後に新Prepareを作る。タグ・リリース・Sigma再build・コミット・プッシュは行っていない。

**18:28以降：実画面を再開しない。** 3799のWait0再試験でもレモンが操作困難と報告し、中断した。正常close/error全0で世代66c4a217e1f14c5fa21a59380ccd551fを保存したが、TeachはHDDに存在せずCopyTeach失敗。350定期観測を解析し、実時間693.964秒でゲスト83.810秒、入力0.988秒/描画32.037秒/待機0.026秒/残余660.913秒、mouse FIFO最大128/最終94・最終36秒TX763固定を確認。source/input guards一致、owned PID54788終了。詳細[PLAYER_LATENCY.md](PLAYER_LATENCY.md)。3820〜3823で解析・実ROM診断比較を継続し、3824/3825でevent NEXTの全64枠走査をactive索引へ置換する私有試作/独立差分fixtureを準備している。原本srcは採用前に変更しない。動作と効果を検証するまで次の手動試験へ進めない。下記の「開始指示後に再開」は再試験前の記録。

再試験用の最新contextは **`build/os-file-acceptance-f95e91a9ed924a78bff1b02528c93f4a/context.json`**。待機0に加え、INPUT/PRESENT/WAIT計時とFIFOの定期観測、timeout時のstdout/stderr保存を追加済み。計時付き100万命令はerror0・計時なしとCPU/MCU/画像/PRAM/3.5出力一致。意図的な3秒timeoutでも4観測を保存した。Prepare/CopyTeachcompile/先行段階gateも通過。次の実画面は開始指示後に、このcontextでポインターとclickの反応を確認してからTeachコピーを行う。まだ操作困難なら停止し、保存した定期ログを解析する。追加後の実画面はまだ開いていない。

3799の初回実画面は17:26:24開始、17:37:43前にdesktop/HARDDISK/SystemTools2表示を観測。その後レモンが応答遅延で操作困難と報告し、17:41:24に900秒期限で終了。GuardFailures=[]、コピー成功なし、current公開なし、owned PID28440終了。3810で1MSの実測中央値15.569msと、同じ実ROM100万命令の待機1/0比較21.142秒/10.639秒・終了状態一致を確認した。試験controllerの待機だけ0へ変更し、新context `build/os-file-acceptance-f95e91a9ed924a78bff1b02528c93f4a/context.json` のPrepare/CopyTeachcompile/段階gateを検証済み。旧contextは証跡として保持。次は再度説明・開始指示後に、まず実画面の応答を確認してからTeachコピーへ進む。操作感改善やコピー成功はまだ判定していない。[PLAYER_LATENCY.md](PLAYER_LATENCY.md)と[手順](OS_FILE_OPERATIONS.md)参照。以下の「まだ開始していない」は初回前の記録。

3119を継続し、依存見直し・媒体調査・読取り検証器・私有受入controllerを準備した。詳細と次のコマンドは[OS_FILE_OPERATIONS.md](OS_FILE_OPERATIONS.md)。合成54検査、全3媒体の整合性、Prepare/CopyTeachコンパイル、先行コピーなしのSaveText拒否を確認。現行contextは`build/os-file-acceptance-25e9549521ed4e4e83ad163d8fade10f/context.json`。6M/12Mのheadlessはerror0だが最終画面はWelcomeで、今回の3.5構成のデスクトップ到達とは数えない。3799の実画面はまだ開始しておらず、操作説明と開始指示が必要。次はSYSTEMTOOLS2のTEACHをHARDDISKルートへコピーし、完了後に窓を閉じる。各段階の上限15分。前の短い試験の「約5秒でclose」は適用しない。最新AGENTSのGit条件に従い、この作業の変更はコミット・プッシュせず保持する。

15:53、3795の3.5付きnative2回受入も成功した。2回とも正常close/error全0、3payload saveA→loadA/saveB、元/旧A/入力/backup保持、専用Sigma終了。証跡`build/player-persistence-native-59716a3a34bf4b45bbc15a886eead6ea/result.json`。3116はこの範囲で完了する。初回は手動close前に60秒期限で終了したため成功へ数えず、原本保持と公開pointer0を確認して120秒で再開した。controller既定も120秒に揃える。[PLAYER.md](PLAYER.md)に詳細。Git反映・remote一致は3795/3116へ記録する。以下の3795開始指示待ちは経緯であり、受入済み。

15:48時点：レモンは3.5対応への選択1を承認。3783〜3786/3790でdrive/GCR/媒体/IWM接続と実媒体受入を完了し、各commitをpush/remote確認済み（最終b11e498）。IWM実媒体10897、drive276/GCR642306/media1675646と既存回帰が成功。3791〜3794では通常playerのoptional Floppy35Image、3payload同一世代schema2、backup/CRC/privatecopy/終了とraw退避を実装・headless検証した。従来schema1/keyは維持。保存A→再開A→保存Bと100万stepsの実ROMが全error0。根拠・証跡は[PLAYER.md](PLAYER.md)と[FLOPPY35.md](FLOPPY35.md)。次は3795の3.5付きnative2回受入で、説明と開始指示が必要。窓はこの追加試験では開いていない。通常data/player-stateも作っていない。3116は3795まで継続し、5.25固有3115/3628/3782は保留のまま。以下の15:14の選択待ちは経緯であり、判断済み。

15:14、レモン指定の`disks/`を再帰・ZIP内header調査した。ZIP1175件中1173entryを読取り、5.25候補なし。主な画像はblocks1600（800KB）。2ZIPは破損し7-Zipでもerror。正常headerの800KB候補を使う3.5インチ3116への移行を推奨するが、5.25からの対象変更なので判断を求める。3782/3628/3115は完了にせず、別の5.25媒体を指定する選択肢も保持する。形式調査の限界・証跡は[MEDIA_DIRECTORY_3782.md](MEDIA_DIRECTORY_3782.md)。

3628の合成媒体先行分3778〜3781を実装・検証した。optional IWM flux入力/write gate、循環timestamp trackとCOW/独自別保存、16-sector GCR codec、明示接続する合成adapter。4試験464063検査と既存回帰が成功し、入力指紋・専用process終了を確認。通常playerのドライブ構成は変更していない。根拠・MAMEとの差・各証跡は[SYNTHETIC_FLOPPY.md](SYNTHETIC_FLOPPY.md)。Git反映とremote確認の結果は各子タスクに記録する。親3628と3782は継続する。次はレモンに5.25インチ媒体のpathを指定してもらい、形式・機械モデル・別保存を実装して実媒体受入を行う。合成試験の成功を実ディスク読書きの成功へ読み替えない。

3745の実押下による実ROM/MCU/OS File menu開閉・native正常終了に成功した。証跡は`build/gui-os-5e3824d402164d21865d5683a198c382/result.json`。9画素検査、CPU/storage error0、全入力/controller指紋一致、base/export hash一致、専用process終了を確認。3715・3666・3113は完了としてtqueへ記録した。ソース変更・Sigma再build・コミット・プッシュなし。最初の実行はレモンの「やり直し」で所有processを確認して中断し、上記は再試験の結果。

**待機時間の説明を訂正**：fixtureはOS起動完了を検出するのではなく、画面なしで固定30M命令を実行してから窓を開く。今回のSigma起動からview.bin保存までは約6分23秒。OS自体の起動時間・最早desktop到達時点・総合等速性能を測定した結果ではない。

3600「MCU P2 host resetとboard全体resetの接続」は、レモンの進行指示を受けて限定互換モデルを実装した。合成136866検査と通常GLU経由の実resetSys25検査、診断器104検査、MMU/機体/MCU/storage回帰が成功。6896042をpushしremote一致を確認、3600と3106を完了した。採用集合・証跡・reset sequence中の再assertの扱いは[HOST_RESET_DESIGN.md](HOST_RESET_DESIGN.md)を参照。

主ループ3108は3765〜3767でcore/native接続/私有runnerを実装し、合成1195検査・選定媒体付き100万steps・通常RTCの短い実ROM実行が成功した。0ecf692をpushしremote一致を確認。固定30Mの事前実行はなく、native起動時に最初のSHOWを行う。

13:03に3768の実画面受入も成功。専用Sigmaの開始記録から約0.262秒でwindowを観測、約5.927秒の最小化後に同じhandleへ復帰し、利用者のcloseで終了した。1812000 CPU steps、主/secondary/cleanup/detach error0。原本/入力/snapshot/base/export指紋一致・stderr空・専用process終了。証跡は`build/player-5dfbed064cf44970bf24d02a92e29098/native-acceptance.json`、同workの`result.json`と`native-observations.json`。最終PNGはWelcome/System6.0.1の進捗表示。[PLAYER.md](PLAYER.md)参照。3768と3108をこの範囲で完了する。Monitor/BASIC3109は3121にも依存し、設定・媒体の継続保存3118とファイル操作3119は後続。

3118はレモンが自動保存・自動引継ぎを承認した。保存先は既存Git除外の`data/player-state/`、元ROM/MCU/媒体/seedPRAMのpath+length+hashごとに世代を対応付ける。新しい媒体とPRAMが揃ってからcurrentを置換し、旧世代を保持。状態破損時にseedへ黙って戻さない。StateDirectoryとNoPersistenceを追加し、PrepareOnlyはstoreを作らない。3769〜3771の実装・headless検証は[PERSISTENCE.md](PERSISTENCE.md)を参照。cab7705をpushしremote一致を確認。

13:52に3772も成功。実際に窓を2回開き、利用者の正常close→saveA→2回目loadA→正常close/saveBを検証した。証跡`build/player-persistence-native-12735e71dc3848a3842c0e04189b203a/result.json`。A=205c239d98ed4d55b5438a304bcef63c、B=dfea2e8baac149db8de64b4228f76cfc。CPUsteps725000/986000、主/追加/cleanup/detach error0、両payload実入力hash一致、元入力と旧世代保持・専用Sigma終了。試験のStateDirectoryはbuild下に隔離し、通常data保存先は作っていない。3772/3118をこの範囲で完了する。ゲストOSで設定やファイルを変更する操作受入は3119で扱う。

以下の12月23日の開始指示待ち・Git状態は、その時点の履歴。現在のタスクとGitを再読すること。3600のGit反映結果はtqueに記録する。

# 2026-12-23の引き継ぎ

担当：ロク、利用者：レモン。以下の追記を優先し、後半の12月18日記録は過去の状態として読む。

## 21:52時点の引き継ぎ（ここを優先）

今回の依頼は引き継ぎ作成。ここで作業を止め、新しい試験は開始しない。直前に次の3745の操作と時間を説明して開始可否を尋ねたところ、レモンから引き継ぎ作成の依頼があった。**3745の開始指示はまだ受けていない。** 再開時も画面試験の目的・窓の変化・操作・所要時間・終了と中断方法を説明し、開始指示を受けてから実行する。

作業場所は`D:\home\source\forth\apple2gs`、PowerShell。引き継ぎ作成前の`main`と`origin/main`はともに`0fa22c4350d95691c460a481dcb9dd53acd03646`、作業ツリーはcleanだった。これは実装・試験準備の基準commit。今回の文書更新commitとremote確認結果はtque3755へ記録する。

### 完了した範囲

| tque | 結果 | 証跡 |
|---|---|---|
| 3714 / 3730〜3732 | 実押下保持、最小化時のキー/ボタン解放、復帰時の余計な移動無し、短A入力の再開に成功 | `build/input-focus-native-1848/result.json` |
| 3713 / 3734 | 座標専用21段階・132検査成功。半pixel、resize、fit-only境界、letterbox、height192/200を照合 | `build/input-mouse-native-1920/result.json` |
| 3713 / 3735 | 通常click、実押下のまま領域外へ移動した際の解放、実upで二重release無しに成功 | `build/input-button-native-2017/result.json` |
| 3743 | 実OS統合の実押下modeを準備。既定/実押下の定義compile、合成runner構文、資産指紋、C#、help、独立reviewを通過 | `docs/GUI_OS_NATIVE.md` |

上記native試験は全入力指紋一致・専用子process終了を確認した。今回も3つのresult.jsonの成功markerと指紋一致を読み直し、専用Sigmaのexecutable/試験引数を照合して稼働中の試験processが無いことを確認した。3713/3714はhost inputと純粋device状態までの受入であり、実ROM/MCU/OSを通る次の試験の成功とは別。以前のheadless実OS起動・File menu検証は既存記録にあるが、新しい3745の実押下経路へ読み替えない。

### 次の実行項目：3745

親3715「実windowからguest OSまでの統合受入」、さらに親3666/3113は継続中。依存する3713/3714と準備3743は完了。3745は準備済みでtque上の開始時刻なし。

既存Sigmaで30M命令まで画面無しのROM/OS起動を進め、その後native windowで実押下をADB→実M50740→OSへ配送する。File menuのopen/closeを9pixel検査し、正常close、CPU/MCU/storage状態、原本と入力指紋、私有COW exportを確認する。**起動に数分〜10分程度の見込み、全体上限15分**。起動中は操作不要。

レモンへ説明する操作は次のとおり。

1. 窓が出たらタイトル文字付近を一度clickして離し、cursorをその位置に置いて待つ。
2. titleが「Fileを押したまま」に変わったら、画面内のFileを左buttonで押し続ける。
3. **menuが開いただけでは離さず**、title「ボタンを離してください」で離し、動かさず待つ。

Fileを押して10秒で合図が変わらなければ離してよい。終了時に窓を閉じて結果を報告する。「停止」で中断。過去に概要説明なしの試験開始で対応できないと指摘されているため、説明と開始指示を省かない。

開始指示後だけ、repo rootから実行する。

```powershell
pwsh -NoProfile -File scripts/test-gui-os.ps1 -RunWindow -PhysicalMouse `
  -StorageImage 'disks/System Software 6.0.1 Harddisk (1989)(Apple).zip' `
  -Pram 'build/pram-probe-3635/PRAM-ROM01-tool-verified-20261223.bin' `
  -TimeoutSeconds 900
```

ROMは既定`roms/ROM`、MCUは`roms/341s0345.bin`。scriptが選定済みの指紋を照合し、媒体を新規私有copy＋RAM COWへ載せる。媒体実行には128MiB heapが必要で、runnerが`-m128M`を指定する。SigmaはPATH上の`sigma`を使う。当時の使用binaryのSHA256は`46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。

sourceはGit HEADの`src/`を専用`build/gui-os-<id>/`へsnapshotする。fixture/controllerも指紋を保存して比較する。`controller-process.json`に起動直後の所有PID/executableがある。停止時はこれと実processの実行ファイルを照合して専用子だけを終了させる。`native-interactions.json`、`stage-A.raw`〜`stage-E.raw`、`diagnostic/report.json`、`result.json`またはfailure類を確認する。原本ROM/ZIP/PRAM、既存exportは変更しない。

### 再開時の注意

- 準備だけを再検査するなら`-PrepareOnly -PhysicalMouse`。windowもROM実行も開始しない。定義compileの成功を3745の成功と表さない。
- A/B/Cは実cursorをtitlebar外へ置いた状態でmoveだけを合成。D/Eは実押下で、早いupや実foregroundの逸脱は中断扱い。snapshot/event-emptyを偽るcallbackは使わない。D検査中はpointer pollを保留し、CPU/KEY/close/保持の監視を続ける。
- native window試験は直列。共有mutexは`Local\Apple2gsGuiAcceptance`。他appの操作、global pointer/キー注入、fakefocus、AttachThreadInputは使わない。承認済みの方法はPowerShell＋利用者の手動操作。
- `roms/`、`disks/`、`build/`のROM・媒体・PNG・ログはGitへ入れない。tque進捗はauto、更新/完了/Git操作はmainだけ。タグ/リリースは別途明示時のみ。
- 詳細は[GUI_OS_NATIVE.md](GUI_OS_NATIVE.md)、[INPUT_MOUSE_NATIVE.md](INPUT_MOUSE_NATIVE.md)、[INPUT_BUTTON_NATIVE.md](INPUT_BUTTON_NATIVE.md)、[INPUT_FOCUS_NATIVE.md](INPUT_FOCUS_NATIVE.md)。3755は今回の引き継ぎ作成タスク。

## 以下は作業履歴

以下の「準備中」「次の試験」や当時の予定時刻は履歴であり、上の現在状態と開始指示の境界を優先する。

- **3743 実OS統合の実押下mode接続を準備**：`test-gui-os.ps1 -PhysicalMouse`とGUI controllerを接続し、private flag/mode一致、既定/実押下PrepareOnly、選定ROM/MCU/ZIP/PRAM/Sigma照合、C#helper、合成runner構文/指紋/help、2名の読み取りreviewを確認。source/fixtureのみでROM/GUI actualはまだ開始していない。次の実行は`-RunWindow -PhysicalMouse -StorageImage 'disks/System Software 6.0.1 Harddisk (1989)(Apple).zip' -Pram 'build/pram-probe-3635/PRAM-ROM01-tool-verified-20261223.bin' -TimeoutSeconds 900`。起動は数分〜10分の見込み、その間操作不要。表示後titlebarを一度clickして待ち、title「Fileを押したまま」でFileを押し、title「ボタンを離してください」で離す(10秒で変わらなければ離してよい)。全体上限15分。A/B/Cは実cursor client外で合成move、D/Eは実押下と通常poll、早期up/FG逸脱は中断。bootから専用PIDを記録し停止可能。説明とレモンの開始指示後に実行。

- **20:17 実click/held領域外解放に成功（3735/3713）**：native実click press/upをFIFOに保持し、dragのraw28/212/left1/focus=trueの間にhostbutton0/baselinefalse/FIFOreleaseを確認。黄cue後の実upで二重release無し。INPUT-BUTTON-NATIVE-PASS、全指紋一致・own child終了、入力注入無し、証跡build/input-button-native-2017。3734の21stage/132検査と合わせ3713を完了する。次は3715実ROM/MCU/OS統合、3743のForth実押下modeはfreeze済みでmainがPS composer/controllerを接続中。新しい画面試験は概要説明とレモンの開始指示後。

- **3735 実click/held領域外解放のfixtureを準備**：新規tests/input-button-native.fs/scripts/test-input-button-native.ps1/docs/INPUT_BUTTON_NATIVE.md。緑を一度clickして離す→青を押したまま左赤帯へdrag→黄で離す。初回focus clickを捨てず通常press/upとして検査し、outside rawleft1とhostbutton0/baselinefalse/FIFO releaseを揃えて黄cueを出す。実upで二重release無しを検査。公開MOUSE-EVENT observerは一回・同値返却、native WM hook/入力注入無し。headless20検査・hash比較・C#compile/help成功。実画面は操作説明とレモンの開始指示後にRunWindowで実行。3743の実OS物理button modeは並行準備中、source/frameのみでactual起動はしない。

- **19:20 native座標/表示倍率に成功（3734）**：タイトルバーclickで実cursorをclient外172/-13に置き、座標専用21stage/132検査すべて成功。実resize1100×800→1000×700、aspect/integer/stretch矩形、half-pixel/letterbox/height192・200を照合。raw changes1→2に対しhost layout1→4となりfit-only geometry補正も実windowで検証。全入力指紋一致・専用child終了、証跡build/input-mouse-native-1920。次の3735は実click/held領域外解放を緑→青→黄の色cueで準備中。概要説明とレモンの開始指示まで新しいUIを開かない。旧失敗の個別WM原因は断定せず、座標専用/実buttonの試験へ分離して進める。

- **3734 座標専用のnative受入を準備**：`scripts/test-input-mouse-native.ps1 -RunWindow -CoordinatesOnly -TimeoutSeconds 120`を追加。button合成5段階を省き、Qをbutton0のletterbox座標検査へ変えた21段階でhalf-pixel/resize/fit/heightを検査する。初期1100×800→1000×700に縮小。実cursorをclient外へ置き、message前後のread-only検査で混在を中断する。Forth/C#compile・固定差分G99/49とQ/Sの境界はheadless検証成功。次の操作は「タイトル文字付近を一度clickして離し、その位置で待つ」。窓は自動resize/fit後に閉じる。約10秒見込み、全体120秒。説明とレモンの開始指示後に実行する。通常click/held領域外解放は3735へ分離。

- **18:48 復帰後baseline/キー再入力も成功（3732/3714）**：実押下保持→最小化時解放→同じSigma復帰→中央click/release後、button0/mod0/REG2FFFF/FIFO空、有効baseline280/211とjump無し、短A tap0/80の配送を検査してINPUT-FOCUS-RESTORE-NATIVE-PASS。全指紋一致・own child終了、証跡build/input-focus-native-1848。3730/3731/3732により3714のfocus解放/復帰を完了する。mouse移動量・通常click配送は3713で続行し、旧全合成M/Tを通過したとは扱わない。次はタイトルバーでfocusを取り実cursorを描画領域外に置く座標専用試験を準備する。画面試験は説明とレモンの開始指示後。

- **18:42 最小化時の解放に成功（3731）**：GUI/Altと実mouse保持から所有Sigmaを最小化し、native focus/capture喪失、keyboard/button解放、REG2FFFF/modifier0、baseline無効、短tap破棄、window存在を検査してINPUT-FOCUS-LOSS-NATIVE-PASS。physical左buttonの補助観測は最小化前後ともdown=true。全指紋一致・own child終了、証跡build/input-focus-native-1842。次の3732は最小化後に同じSigmaを戻し、中央の新たなclick/release後にbaselineと短キー再入力を検査するmodeを準備、headless compile成功。操作は「最初は押したまま→窓が消えたら離す→戻った中央をclickして離す」。新しい画面試験は説明とレモンの開始指示後。mouse移動量・通常click配送のnative受入は3713と区別する。

- **18:34 実押下の保持比較に成功（3730/3714）**：native実mouse left1、GUI/Alt true、REG2FCFF、capture=trueでINPUT-HELD-NATIVE-PASS。全入力指紋一致・専用child終了。証跡build/input-focus-native-1834。3730は保持部分の受入で、3714全体は継続。次の3731は所有Sigmaを正常に最小化しfocus喪失時のkeyboard/button解放を検査するmodeを準備。定義compile成功、RELEASE-ALL期待順BA/B7は公開APIでheadless再現して補正。レモンが中央を押したまま待ち、最小化で窓が消えたら離す。5秒で消えなければ離してよい。120秒上限、開始指示後に実行。復帰/rebaseは別の受入として残す。

- **18:31の限定採取で保持の不成立を分離（3714）**：GUI/Alt held=true/REG2 FCFF、mouseのhost/raw buttonは全11sampleで0。keyboard保持は正常で、mouse保持待ちのtimeoutだった。実foregroundはSigmaを観測、全入力指紋一致、子process終了、証跡build/input-focus-native-1831。通常messageによる上書きは可能性に留め、受信WM列がないため解除原因を断定しない。次の比較用に`-Run -HeldOnly -PhysicalMouse`を用意、headless compile成功。利用者が中央を左押ししたまま待ち、閉じたら離す（5秒で閉じなければ離してよい）。pointer合成/窓切替は無く、keyboardだけ合成。レモンに操作変更を説明し、開始指示後に120秒上限で実行する。詳細INPUT_FOCUS_NATIVE.md。

- **18:19のfocus試験と次の診断**：概要説明とレモンの開始指示後に3714を実行。初回clickの解放・stage Aは通過し、stage HのGUI/Alt+left保持条件が揃わず-4822で停止。別窓への切替Lには進んでいない。全入力指紋一致、own child終了。既存ログではどの保持値が違ったかを分離できないため、次回用にHELD-STATEと待機中foreground/capture記録を追加し、headless compile・期待REG2・診断stackを検証した。native再試験はまだ開始しない。レモンへ目的、窓の変化、操作、所要時間、終了/中断方法を先に説明し、開始指示を受ける。初回はSigmaだけを表示し、sinkは保持検査後に生成する。INPUT_FOCUS_NATIVE.mdを参照。
- **18:11/18:12のmouse試験（3713/3726）**：実foreground取得後、等倍の指定座標とMOUSE値が異なり停止。座標計算/lParamは整合し、別messageによる上書きは仮説に留める。次回用に実cursor位置と変化ログを追加、compile成功。背景窓への入力を避けるため各送信前に実foregroundを照合する。3715実OS統合は3713/3714の受入後に開始する。

- **17:33 GUI受入の準備と停止位置（3666/3713/3714/3715）**：倍率変更時のgeometry境界はe3fd71dで補正し、単体38/既存1188検査成功。native mouseは17:23、focus境界は17:29に専用windowを開いたが、実foregroundを取得できず60秒待機後、入力送信前に終了した。子processと試験sinkは終了済み。focus試験は全入力指紋一致。両試験の実入力結果は得られておらず、表示直後にクリックできるタイミングで再開する。試験の再表示は連発しない。
- **3715の統合fixture/runnerを追加**：固定Git core snapshotと既存Sigmaを使い、headless boot後にnative host poll→ADB→実MCU→OSのFile menu開閉を検査する。定義コンパイル・合成runner構文・指紋比較は成功。`scripts/test-gui-os.ps1 -PrepareOnly`はwindowやROM実行を開始しない。実統合試験は3713/3714の受入後、同じクリック調整をして直列実行する。固定媒体/PRAM/SigmaをSHA256で制限し、私有媒体コピー＋RAM COWを使用。詳細はINPUT_MOUSE_NATIVE.md / INPUT_FOCUS_NATIVE.md / GUI_OS_NATIVE.md。3666の終了予定17:59はクリック可能時刻に依存するため、再開時に更新する。

- **17:07 nativeキー受入完了（3701/3706）**：専用windowの実foregroundとWINDOW-FOCUSED?を確認し、22件のnative edge、98検査すべて成功。左右Ctrl/GUI/Altの集約、Shift edge、Caps保持/解除、Aのpress/releaseを照合。全入力指紋一致、既存Sigma46F3…、正常close後に専用子process終了を確認。result.json/stdout/stderrはprivate buildへ保存。人の物理キー押下やOS全体のshortcutとは別のmessage経路の受入である。下の3706確認待ち・focus失敗は過去の記録なので、方法選択や表示質問を繰り返さない。GUI全体のresize/fit/mouse受入は3666に保持する。

- **16:36 native再試験（3706）**：レモンがPowerShell＋手動1clickを承認済み。改訂runnerで専用windowを検出したが60秒以内にforeground一致せず、key送信前に停止し専用子を終了。failure/stdout/stderrをprivate buildへ保存。実行desktop/input desktopは同じDefault、対話mode=true、foreground存在をread-onlyで照合。次は「小さなSigma windowが見えたか」の返答から表示位置/focusを切り分ける。手動方式の承認は引継ぎ、再度方法選択を求めない。Sigmaの再build、ComputerUse、他app操作は行っていない。

- **最新：File menuとkeyboardの実OS配送を検証**。3699は修正版mouse+host FIFOでFile dropdownを開き、releaseで閉じる段階PNGを確認。34M+1命令error0。3702は両device自然boot後、GUI→Command、Alt→OptionをMCU生成C025 A0/E0/20で照合、Caps保持/解除24/20、a/AのASCII61/41とstrobe解除を確認。37M+1命令error0、最終keyboard TX10/queue0。原本・全入力指紋を保持し、exportは従来と同じE9A99758…。詳細はROM_DIAGNOSTIC.md。
- host入力、mouse配送、keyboard状態と共通wireはcommit/push済み。主な検証はmouse73/10837、keyboard3131/1601、共通64/6525、host mouse1188/配送47、host key2597。native RGB提出/paint/close14も成功。native key受入は3701の初回でpaint後のforeground不一致となり、key送信前停止・専用子を終了。3705のprepared harnessはPS/C#/Forth定義compile成功だがnative入力成功とは扱わない。
- **次のレモン確認は3706**：推奨は既存PowerShell試験を起動して専用windowを一度クリックしてもらう手動focus方式。取得後はownPID/classへの固定messageで続行する。ComputerUseを使う場合は別の専用fixtureへ分け、PowerShell UI操作と同一turnに混在させない。今回はスキル文書だけを読み、sky/CUA操作は呼んでいない。現在、試験windowとSigma子processは終了している。

- **mouseが実MCU経由でOSへ到達（3688）**。自然bootでListen3×8/address3/SRQoff、desktop後の非対称移動/press/releaseでTX1/2/3・queue0、GLU X/Y=91/89→80/00→80/80、mouse-full clear/位置0を確認した。段階PNGでカーソルの右下移動を確認。33M+1命令error0。通常波形の旧固定snapshotでの結果であり、境界修正版+host FIFOを使うFile menu検証3699を実行中。修正版単体は73/10837PASS、host配送47PASS。keyboard状態は3694、共通wire3696/独立3697、物理key取込み3698を進行中。

- **最新：System 6.0.1デスクトップ表示に到達（3671）**。3663後の固定core snapshotを30M命令まで実ROM実行し、reason0/error0、READ1904/WRITE3/COW2。PNGでメニューバー・HARD DISK・Trashを確認した。115584049cycles/1088136970ticks、PC FE:00DC。原本ZIP/baseを保持し、export hashは20M時と同じE9A99758…。GUI操作とファイル操作は3119で続行する。入力はGUI→Command/Alt→Option承認済み、純粋状態とpoller/MCU時刻hookは完成、仮想mouseのwire実装と独立試験3684/3685を進めている。

- **15:02 入力割当決定**：レモンが3664の選択1を承認し、左右Windows/GUI→Command、左右Alt→Optionで確定。3665を3668接続設計、3669純粋host状態、3670独立試験へ分割し、実MCUと二重応答しないtransportを設計中。入力のnative受入は3666へ保持する。
- 3669/3670の純粋host入力状態は独立5181検査成功。`src/input-host-state.fs`を明示ロードし、canvas704×464から相対dx/縦半pixel残量・左buttonを256件FIFOへ保持する。左右modifierは承認済み割当で個別保持しORする。満杯時は再試行可能で、window/guestへの自動注入はしない。接続は3668設計と3676 MCU時刻hookの後に進める。
- 3668の物理ADB設計と3676のMCU時刻hookを追加。独立193/device12600/firmware3102成功、実ROM受信routineへ36edgeを送りY131/X133を取り込んだ。command/初期化を省いた部分試験であり、自然なdevice発見・OS入力は3684/3685で続行する。ホスト出力は命令開始localtick、device期限ごとに旧levelのtimer期間を進める。hookはPOWER-ONで解除し、backendは明示接続する。
- 3683の明示Sigma入力pollerは独立1188検査成功。mouse edge順序、geometry/focus境界、64event上限と65件の空き予約、左右modifier取得を検査。native KEY-EVENT/INKEYは消費せず、mouse/keyboardのADB配送層とは分ける。host FIFO不足時はnative入力を消費せず再試行する。

- **14:37時点の最新起動結果**：3663で空きslot C0nXを浮動read/ignoredwriteへ接続し、C0B0停止を通過。独立263696/機体82成功。実ROM20M命令上限でreason0/error0、READ1533/WRITE3、COW2blocks。新exportとbaseの全byte比較はpayload block2/27だけが差分、header/trailerと元ZIP/base指紋を保持。画面はWelcome/System6.0.1と起動iconで、デスクトップは3119で続行。RGB adapterのnative受入は3666、マウス実装は3665。Command/Optionのhost割当は3664でレモンに確認し、決定後に入力を接続する。推奨はWindowsキー→Command、Alt→Option。

- **最新：SHR・border・高速block転送**。SHR320/640、palette/fill、SCB割込み、legacy切替と共通RGB、時刻付きborderを接続し、実ROMから`Welcome to IIgs / System 6.0.1`を表示した。SHR作者1192/独立34814/接続48、border34204/接続22、RTC2987成功。実OSのMSLOT=C5残留でC800 ownerを失う不具合は公開入口でC7を設定する修正9ad5590により解消し、独立IRQ8585と実ROM30M命令error0で検証した。
- **最新転送FW**は09d8515、拡張ROM2036byte。通常READ58247→6531命令、WRITE49503→6492命令、全stack位置とwrap fallbackを作者869668/独立421276/IRQ8585で検査。実起動は8106351命令、READ552/command591、COW0で00:C0B0read strict停止。OSデスクトップにはまだ到達しておらず、空きslot I/Oの3663を対応中。以前のREAD39/SHR停止は過去の到達点。
- 診断器はCFFF/MSLOT ringと不正な外部C800 fetch guardを追加し、RGB+border crop704×232を縦2倍のPNG704×464へ保存する。診断器95検査と私有PNGで確認。RGB host adapterのデータ試験1306662も成功したが、実window提出・paint・入力の受入は3113で続ける。資料の入力axis差と実MCU probeは[INPUT_REFERENCE.md](INPUT_REFERENCE.md)、表示契約は[VIDEO_RGB_HOST.md](VIDEO_RGB_HOST.md)。固定Sigmaを使用し、再ビルドしていない。

- **最新：仮想blockからloaderのSHR切替まで**。guestFW4fb07ae、inline16bitwrap修正/独立試験d1e5aacをpushしremote一致。作者70436/slot6175/独立417996成功、FW2045byte、stack最大READ35/WRITE33byte。正規BRAM ToolとROM01既定の訂正110f3f5、keyboard read mirror0de67f0もpush済み。実媒体copy＋正規Tool保存PRAMの最終診断は3052991命令、9899884cycles/110652792ticks、block0→0801(tick23948037)、READ39/STATUS1、COW0。0074A4→E007F7writeの表示同期でSHR strict -4520。captureも同errorを明示しPNG取得扱いにしていない。OS画面/driver列挙はSHR停止のため3110/3111後に3119で行う。媒体なし3Mは9106385cycles/82413792ticksを維持、PNGでCheck startup device!を目視。次は3647でP3 SHRの資料/設計を整理中。

- **媒体/controller段階の記録**：方式資料e0743c0、媒体/COW 395f32bとloader4c13ad8、slot/mailbox 86727cbをpushしremote一致確認。実workcopyを含むmedia21676、固定32MiB heapのallocation失敗1049、copy/export helper16、mailbox作者1602/独立19676、slot2335、MMU566/機体82成功。元ZIP/2mgは変更せず、version0 headerも保持。媒体交換中のpending writeは世代差を検出して2F、queuefullはstate不変。FWをまだ含まないindex構成でも1602/2335成功。後続FW/BRAM/boot結果は最新項を参照。

- **方式決定**：レモンが「推奨で」と回答し3627案1を承認。独自SmartPort互換virtualblock＋guestfirmwareで進める。CFFA実cardは今回採用しない。systemROMの実slot検出/bootを実行し、直接OSへjumpしない。slot7/1unit/Harddisk候補65534blocksの設計を3630資料・3631media/COW・3632slot/FW・3633control/boot検証に分けて進行中。元ZIPはR/O、作業copy/COWのguest writeを原本へ戻さない。


- **最新：ROMの起動媒体待ち表示**。無drive IWMと長cycle込みQ3clockを接続。資料46ce715、実装/試験0f108d4をpushしremote一致確認。IWM375/Q3clock20873/機体82/診断器72成功。固定秒3M命令を2回実行し全device/state一致、reason0/error0上限。9106385cycles/82413792ticks、最終FFA5A5→FFA5A8/C019read。private framebufferで`Check startup device!`を目視。nativewindow/可聴PCM/GSOS起動を確認したという意味ではない。
- **3627比較時点の記録（方式は上記のとおり決定済み）**。block先行は承認済みだが、独自SmartPort互換virtualblock＋guestdriverか、提供C02ROMを使うCFFA2.0実card互換かは方式未決定。前者推奨は既存scope、後者はcard一種類をscope追加。[BLOCK_DEVICE_OPTIONS.md](BLOCK_DEVICE_OPTIONS.md)に比較・両CFFA ROM指紋・Harddisk候補再照合を記録。案1の実装を進める。元ROM/媒体へ書かず作業copy/overlayを使う。
- IWM TESTbit5は追加Rev19が認める保持・mode再設定/statusだけ対応。TEST/8MHz engineとMZreset/reservedはstrict。原本と固定MAMEのasync初load・timer/Q3差、no-flux readのlazy更新を[IWM.md](IWM.md)へ明記。floppy媒体/実drive/flux入力は既存3115/3116に保持し、controller通過を媒体read/write成功と扱わない。
- 以下の642820命令等はIWM接続前の段階別履歴。最終Git/tqueとこの冒頭を優先する。


- **最新停止**：3615/3616で既定logical4MiBを維持し40..7F未搭載RAMとROM01 F0..FD空ROMをbankbyte/ignoredwriteへ接続。RAM4525247、空ROM4523199、MMU566、shadow395149成功。固定秒2回全device/state一致、PC日時run同停止・空trace上限試験成功。現在642820命令、FF68DB→E1C0E0read -4502、2101978cycles/20809300ticks。実RAM/ROM増量・カードghostalias追加なし。以降の各停止点は段階別の履歴として読む。
- 次はIWM。既定block機器先行のままfloppy未接続controllerのstate/timing/inputを先行する（drive種類/台数を追加する判断ではない）。3617資料、3618chip、3619独立検証は完了。最新結果は冒頭を参照。可聴PCM・実IWM媒体・OS起動を受入済みと扱わない。


- **DOC接続**：3605資料ed94d20、3606engine/機体/独立試験a12fa0eをpushしremote一致確認。DOC270、機体59、診断器62、MCUdevice232/firmware3102、ADB8066、RTC2987、IRQ98、video-order181成功。固定秒2回でCPU/RTC/ADB/MCU/IRQ/DOC/LANGSEL一致。DOC engineは無音timerとIRQを進めるが可聴PCMは別P5。資料差・strict・初期policyは[DOC_REFERENCE.md](DOC_REFERENCE.md)、[DOC.md](DOC.md)。
- DOC接続後、AN接続前のROMは267942命令、00:C058 read -4502。DOCアクセスは制御read/writeの2件だけでengine全体のROM実績とは扱わない。3612でAN0..2の状態・出力hookとfloating readを接続、独立138検査成功。現在300043命令でE1:C030 read -4502、3613でspeaker状態と時刻付き出力を接続。speaker1659/機体68成功。C030 edge1/code5を確認し、同じ16bit LDA後半のE1:C031 readで-4502。3614でC031 reset00/readlow6=0/上位2bit保持と全write通知を接続、独立2847成功。現在ROM436581命令、7F0000write -4502。C031保持0/write0、speakeredge93。固定秒2回の全device/state一致。3615/3616の接続後の最新結果は冒頭を参照。後半のC03C停止は過去の結果として読む。


- **MCU実行接続後**：3592資料・3593CPU・3594機体/GLU・3596独立CPU・3597独立deviceを検証。資料commit7f6bfd8、CPU/試験efa8035、機体/試験6c5b5ac、診断接続64764dfをpushしremote一致確認。CPU2076235、device187、firmware3099、診断器52検査成功。coreは実MCUを自動ロードせず、診断runnerがsrc/mcu.fsを明示ロードする。
- runnerは`roms/341s0345.bin`を既定に実MCU/GLUを接続し、HLE command処理を使わない。C02B接続前に257202命令、E1:C02B read -4502。実MCU PC15AFからRAM0051へA5を1回書込み。固定秒2回のCPU/RTC/ADB/MCU/IRQ一致、PC日時runと短い空trace試験も成功。host reset assert0回。詳細は[M50740.md](M50740.md)、[ROM_DIAGNOSTIC.md](ROM_DIAGNOSTIC.md)。
- MCU R-port D0..DFはreadVersion0Dから実際に読まれる。未接続入力のMAME互換00と実機保証は別。3599はレモンの選択1によりMAME互換00を採用。各accessへ16GS ticks追加、write保持なし。device232、firmware3102検査成功。実firmwareのreadVersion応答05を2回確認。host resetはCPUだけでは足りず、3600にboard-wide接続を保持。現在はassertを記録し次host命令境界-4623で止める。Timer X pulse-output期限・event-count edgeもstrict。外部keyboard/mouse応答は未搭載。
- 3601でLANGSEL08を固定MAMEと同じ文字bank0として既存互換fontで描画可能にした。LANGSEL107799検査成功。現在257224命令、E1:C03C read -4502。音源制御が次の接続対象。08を00へ書き換えず保持する。実機glyph完全一致・Dvorak入力試験とは別。
- 3598のC02B保持・描画/timing guardを検証。LANGSEL278、機体46、renderer323076、表示更新順181成功。当時は257213命令、LANGSEL08（US/Dvorak secondary）でE1:C029 write前表示同期のstrict -4630停止。UK/USという途中報告は誤りで訂正済み。固定秒2回のCPU/RTC/GLU/MCU/IRQ/LANGSEL一致。字形相違や設定由来は別途資料で照合する。以下の109909命令停止は旧HLE履歴として読む。


- SCCの資料照合（3181／3559）を完了。公式URLはHTTP 403、WinSystems公開のZilog UM010901-0601複製を画像・本文で照合。公式ファイルとのbyte同一性を判定する材料は取得できなかった。記録は [SCC_MANUAL_REVIEW.md](SCC_MANUAL_REVIEW.md)。資料commit `058d7b2` はmainへpushしremote一致を確認した。
- SCC実装commit `8ca3565`、RTC資料commit `051d42b`、RTC実装commit `5e4181b` はmainへpushしremote一致を確認。
- SCCのreset mask、ACK時のIP保持、WR9 reset時D5、software-IACKのA/B strictを修正。core loaderにSCCと機体接続を登録したが自動attachはしない。MMU reset後に `GS-MACHINE-DEVICES-RESET`、CPU power-on後に `GS-MACHINE-IRQ-SYNC`。source IRQはOR集約し、SCCが他の要求を消さない。
- 端子の初期値はMAME IIgs参照モデルに合わせA CTS/DCD asserted・B unasserted。物理ケーブルの測定値とは扱わない。下流deviceだけ再attachしてchainを循環させない。
- SCC15765、RTC2987、ADB8066、IRQ98、日時変換18、機体43、MMU566、ROM診断器48、表示更新順181検査成功。bus trace28とCPU独立400ケース・不一致0は先行SCC段階の結果。使用Sigmaは既存 `build/sigma-release/bin/sigma.exe`、SHA256 `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。Sigmaの再ビルドは行っていない。
- board/VGC IRQとSRQ接続後、ROMは109909命令完了、ADB command09 params51,00でMCU RAM0051を要求し、状態生成仕様不足の-4601停止。303836 cycles、3207995 ticks、IRQ/NMI/ABORT=0。CPU命令開始/lastAddressはFF:83E1（command受理event中の例外）。要求addressはreport.adbで判定する。Monitor/BASIC・OS起動には至っていない。実行前後の入力指紋は一致。詳細 [ROM_DIAGNOSTIC.md](ROM_DIAGNOSTIC.md)。
- RTCの資料・通信・通常ROM接続まで完了。3573でレモンが選択1を承認し、PCローカル現在日時を起動時に一度注入、その後は仮想tickだけで進める。coreはclockをロードするが自動attachしない。SCC reset後に秒値を`GS-MACHINE-RTC-POWER-ON`へ渡し、最後にvideoをattachする。RTC2987・日時変換18・機体43・診断器39検査成功。固定秒2回はCPU/RTC/ADB/IRQ記録一致。`-RtcSeconds 0`も受理し、空traceでも終了する。資料は [RTC_REFERENCE.md](RTC_REFERENCE.md)、APIと再現手順は [RTC.md](RTC.md)。PRAM永続保存はP4の計画どおり。
- RTC CLOCKCTL bit5はHardware Reference表7-16とFirmware Reference Beta E-7の説明が逆。Firmwareと参照実装に沿い1=CE継続・0=終了を採用した。1GS tick後の転送完了と2×GS-TICKS/28,636,363Hz換算は互換モデル方針。RTC転送8704件を通過し、直近256件と総数をreportへ記録した。ADBの3581資料・3582GLU/command・3583試験を完了。初期synch07→00,32,00,24を通過、ADB8066・機体43・診断器48成功。未知のfirmware/memory/versionはstrict、物理keyCodeやmouseは親3106に保持。外部SWはkeyboardresetで消さず、C061/62/63とmodifierを合成する。3585/3586/3587のboard/VGC IRQと仮想VBL/quarter/1Hzも完了、IRQ98・ADB8066検査成功。C046のboard pending08をIEoffでも再現し、C047/C032で別sourceを保持する。詳細 [INTERRUPTS.md](INTERRUPTS.md)。
- 3589はレモンが方式1を選択し、ROM01用`roms/341s0345.bin`（3072byte/SHA1 97E421F5247C00A0CA34CD08B6209DF573101480）を追加したことで決定済み。MCU命令・I/O・timer/GLUを実行して内部RAMを生成する。RAM0051はROM領域ではなく、固定値で代用しない。ROM03用341s0632-2.binは今回使わない。3592資料・3593CPU・3594機体/GLU・3595独立検証とROM再診断を進める。
- レモンの12月23日指示で、タスクごとの検証後commit/pushは許可済み。結果とremote一致をtqueへ記録する。タグ・リリースは別依頼。最新SHAとtask状態はGit/tqueを再読する。
- 外部アクセスはこのセッションで許可済み。進捗はauto、tque更新はメインのみ。各task開始時に番号・名前・終了予定を示す。30分以上は子taskへ分割し、並行taskは[P]として分担。Queued follow-up inputsは禁止。
- `roms/`・媒体・取得PDF・生成物はGitへ入れない。元ROMと媒体へ書かない。

---

## 以下は2026-12-18時点の記録

# Apple IIgs 開発引き継ぎ

更新：2026-12-18 19:53 JST／ロク → 次の担当。tque 3184。

## 最初に読むこと

**MMU・互換表示まで実装・検証済み。エミュレータ全体は未完成で、Monitor/BASIC・OS起動は未達。** ROMは42命令後、SCC初期化のC039 writeで停止する。

次の確認は、Zilog公式SCC仕様書の新規外部アクセス許可。レモンには取得して原本照合する案を推奨して確認したが、回答はまだない。直近の「引き継ぎを作成して」はアクセス許可の回答ではない。

以前の「1」は、**命令途中ABORTを後続に回し、初期外部ABORT生成をinactiveとしてROM起動を先行する**という選択。Zilogへのアクセス許可や、途中ABORT実装の完了へ読み替えない。

## 確認時点の環境・Git

| 項目 | 確認内容 |
| --- | --- |
| 作業場所 | `D:\home\source\forth\apple2gs`、PowerShell、時刻はJST |
| branch | `main` |
| HEAD | `bc81221aa280784d30d0dd8d9cf748003f887019` |
| origin | `https://github.com/fukuyori/Apple2GSemu.git` |
| remote | 19:53の`git ls-remote origin refs/heads/main`でHEAD一致 |
| 作成前の作業ツリー | clean |
| この依頼の変更 | `docs/HANDOFF.md`新規、READMEへの案内追加。未コミット・未プッシュ |

直近の実装コミットは、`8a0bd7b`（命令内cycle配置）、`535559d`（MMU・shadow・ROM診断）、`bc81221`（互換表示・走査・SCC参照モデル準備）。いずれも前タスクでpushとremote一致を確認済み。この文書作成ではGit公開操作を行っていない。

再開時は必ずGitとtqueを読み直す。番号は振り直される可能性があるため、タイトル・親子関係・依存も確認する。

```powershell
git status --short
git log -3 --oneline
git ls-remote origin refs/heads/main
tque show 3078
tque ls -r 3078 --tree
tque show 3181
tque show 3182
```

## 決定済みの対象

- ROM 01、NTSC、高速RAM合計4 MiBの論理モデル（00〜3F）。E0/E1のslow RAM 128 KiBとDOC RAM 64 KiBは独立する。
- 目標はSystem 6.0.1候補の実行時版確認、デスクトップ・ファイル操作・Synth Lab。OS用ブロック機器を先行、内蔵相当mono、最終目標は等速10分継続。
- 物理serial、AppleTalk、外部MIDI、拡張カード全般等は初期対象外。ただしROM起動に必要な内蔵SCCの制御・IRQまで省略してよいという意味ではない。
- 途中ABORTはtque 3165でROM起動後へ延期。既存の境界ABORT APIを削除しない。一律のregister snapshot復元はlate例外に対応できないため採用していない。

正本は [SPECIFICATION.md](SPECIFICATION.md)、計画は [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md)。

## 実装済みと未達

| 範囲 | 現在 |
| --- | --- |
| CPU | 全256 handler、E/M/X、算術、stack、割込み入口等を実装。独立400ケースで状態・指定RAM・総cycle・有効転送位置を照合 |
| バス・時計 | 24bit read/write別map、診断hook、event、refresh/slow同期の互換時計。ROM01実機の全電気位相を確認したものではない |
| MMU | RAMRD/RAMWRT、ALTZP、80STORE、LC、State、slot latch、shadow、NEWVIDEOのaux変換、速度/motor、vector pullを実装 |
| 互換表示 | 40/80桁文字、LoRes/DLoRes、HGR/DHGR、MIXED、PAGE2、色、走査、floating bus、cache/static処理省略 |
| Sigma出力 | opt-in window adapter。送信とpaint待機を分離。合成画像のnative window出力とframebuffer目視済み |
| SCC | `src/scc.fs`の制御・IRQ参照モデルと独立試験を準備。**core loader・ROM診断には未接続**。原本reset/variant照合待ち |
| 未実装・未検証 | ADB、RTC/battery RAM、DOC/音声IRQ、媒体・OS、主ループ、実操作、継続動作、保存復元、配布 |

MouseText実字形、Mega II文字ROMとの一致、SHR、PAL、composite精密再現、特定RAMカードのghost aliasは実装済み範囲へ含めない。SHR経路はlegacyの値で迂回せず明示未対応となる。

P1の親タスクは未完了。子タスク完了によりauto表示が満杯でも、全精度の達成とは扱わない。レモンの選択により残課題を保持したままP2へ進んでいる。

## ROMの停止点と訂正事項

```powershell
pwsh -NoProfile -File scripts/trace-rom.ps1 -Rom roms/ROM -Video -MaxInstructions 100000 -TraceEntries 32
```

19:46の最新実行：42命令完了、失敗命令開始`FF:B697`、`00:C039`へwrite、A=十進11（0B）。156 logical cycles、1530 ticks、IRQ/NMI/ABORT=0、例外`GS-UNMAPPED (-4502)`。ログは`build/rom-diagnostic/report.json`と`stdout.log`。`-Video`はheadless走査接続でありwindowを作成しない。runner終了0でもguest例外の診断結果になり得るため、`state.reason/error`を読む。

初回はC015で停止したが、下位7bitへIIe由来のfloating値を加える誤りがあった。Hardware Reference第2版p74に従いIIgs statusを0/80へ訂正し、現在は通過する。「C015にはfloating bus接続が必要」という旧説明を再利用しない。詳細 [ROM_DIAGNOSTIC.md](ROM_DIAGNOSTIC.md)。

## 次の作業

1. Zilog公式 `https://www.zilog.com/docs/serial/scc_escc_um.pdf` の取得可否を確認する。新規domainのため未取得・未閲覧。GitHubからリンクされていることだけで許可済みとは解釈していない。
2. 許可されたら、原本の版とSCC/ESCC variant、reset mask、RR/WR・ACK/IP/REQUESTS/IUSの契約を [SCC_BOOT_REFERENCE.md](SCC_BOOT_REFERENCE.md)、[SCC.md](SCC.md)、`src/scc.fs`と照合する。未確定値を推測で埋めない。
3. SCC単独試験後、loaderと診断への明示接続を実装する。現`tests/scc.fs`は`src/scc.fs`を自分でINCLUDEするため、core loaderに追加する場合は二重ロードを避ける。
4. `GS-SCC-ATTACH`のdevice chain、初期端子policy、CPU IRQ集約を確認し、ROM診断を再実行する。SCCはCPU IRQを直接上書きしない。設定registerの保持と、未実装の通信・BRG時刻進行を混同しない。
5. 次の停止をPC/IO/IRQ/時刻で特定し、ADB・RTC・DOC IRQ・主ループを依存に沿って進める。ゼロ値や常時readyで起動停止を隠さない。

取得しない方針をレモンが選んだ場合は、参照モデルの制限を残すことを明記して実施範囲を決める。現時点ではその選択も未回答。

### 主なtque

| ID | 状態・意味 |
| --- | --- |
| 3078 | Apple2GS、親121 ForthSigma |
| 3092 / 3140 / 3145 / 3150 | P1全精度の残課題。未完了を保持 |
| 3093 | P2 ROM起動。未完了、現依存は検証・速度測定済み3103 |
| 3104 / 3105 | MMU／互換表示。今回の範囲を検証・push・記録して完了 |
| 3181 / 3182 | SCC資料照合／実装。参照モデル準備済み、原本照合と接続は未完了 |
| 3106 / 3107 / 3108 | ADB／RTC／主ループ。未完了 |
| 3109 | Monitor・BASIC起動。ADB/RTC/主ループ/3121等に依存 |
| 3120 / 3121 | DOC／Sound GLU・IRQ。未完了、ROM起動の依存に含む |
| 3165 | 途中ABORT。ROM起動3109の後 |
| 3184 | この引き継ぎ文書。Git公開を含めない |

## 実行環境と再検証

今後の実行はPATH上の`sigma`を使い、版を固定しない。過去の性能比較には`build/sigma-release/bin/sigma.exe`を使用した。Sigma 0.15.3、元ソース`77fd3a7`、Zig 0.17.1の`-Doptimize=fast`。SHA256は`46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。通常PATH上の`sigma`と同一とは限らない。

```powershell
# 以下はrepo rootのPowerShellで実行する。
$sigmaExe = 'sigma'
pwsh -NoProfile -File scripts/test-scc.ps1 -Sigma $sigmaExe
pwsh -NoProfile -File scripts/test-mmu.ps1 -Sigma $sigmaExe
pwsh -NoProfile -File scripts/test-video-order.ps1 -Sigma $sigmaExe
pwsh -NoProfile -File scripts/test-video-static.ps1 -Sigma $sigmaExe
pwsh -NoProfile -File scripts/test-cpu-cycles.ps1 -Sigma $sigmaExe
```

最終実装時のメイン再実行結果。引き継ぎ文書作成のために全試験を再実行したわけではない。

| 検査 | 成功数 |
| --- | ---: |
| CPU semantics／算術／最適化回帰 | 4211／1168576／1310767 |
| 外部命令・有効転送位置 | 400 cases、不一致0 |
| MMU／shadow／バス拡張／診断器 | 566／395149／99／26 |
| 互換時計／時計最適化／位相 | 52／262965／34 |
| renderer／走査／更新順 | 323076／50958／181 |
| 画像cache／static frame | 7311592／2915044 |
| window adapter／実renderer結合 | 26／10 |
| SCC参照モデル | 12924 |

各runnerは`scripts/test-*.ps1`。windowの2試験は有限表示後に閉じる。`build/video-demo.png`は合成画像でありROM画面ではない。

### 性能の解釈

同一最適化Sigma、warmup除外後5試行、source指紋を検査。算術負荷の結果：

| 条件 | 中央値 / 最小 logical cycles/s |
| --- | --- |
| P1基礎バス、MMUなし | 3.246M / 3.241M |
| MMUあり、video未接続 | 2.963M / 2.928M |
| MMU＋headless走査、静止画主体 | 2.862M / 2.831M |

最後のモデル仮想時間比は中央値1.098、最小1.087。全5試行で固定280万を通過したが、window送信・音声・OS・動画負荷を含む総合等速ではない。static処理省略が効く測定である。

```powershell
pwsh -NoProfile -File scripts/measure-compat-cpu.ps1 -Program tests/perf/video-cpu.fs -ReportName video-cpu-after-static
```

性能測定中は他の試験を止め、src・fixture・runnerを編集しない。資料は [VIDEO.md](VIDEO.md)。ローカルreportは`build/video-cpu-after-static.json`、`video-disabled-mmu-performance.json`、`video-bus-disabled-performance.json`。

## 実装を触るときの注意

- `src/apple2gs.fs`はGS vocabularyのcore loader。MMU・走査をロードしても自動で有効化せず、window adapterとSCCはロードしない。
- MMUは`GS-MMU-RESET`、時計は`GS-MMU-COMPAT-CLOCK`、videoは`GS-VIDEO-TIMING-RESET GS-VIDEO-ATTACH`で接続する。`GS-BUS-RESET`はROMをFFで埋めるため、ROMロード後には呼ばない。
- 同一tickはfetch確定→RAM/設定変更。shadowは1論理cycleのままraw slow RAMへ反映し、再帰的なbus writeで二重tickしない。
- raw RAM/fontの診断書換え後は`GS-VIDEO-INVALIDATE`。MMU状態やmapの直接変更後は`GS-MMU-UPDATE`。PEEK/POKEに時刻や表示副作用を持たせない。
- 各deviceのATTACHはchainを作る。別deviceが上位に接続された後、下位deviceだけを再attachして循環させない。MMU reset後の再配線はmachine側の責務。
- 互換時計・latch・resetの参照モデルと一次資料確定事項を区別する。未接続・未対応のstrict errorを成功応答へ置換しない。

## 運用・データ保護

担当名はロク、利用者はレモン。自然な日本語で簡潔に説明する。開始時はtque番号・名前・終了予定、長時間作業は子タスクへ分割し、並行名を`[P]`にする。tque更新・完了はメインのみ、progressはauto。Queued follow-up inputsは使用しない。

最新のAGENTS指示に従い、Git操作はその依頼内の明示指示を確認する。この引き継ぎ依頼は文書作成のみとして未コミットで渡す。タグ・リリースは別途明示依頼が必要。ビルド・リリースを進言する前にも現在状態を確認する。

ROMは`roms/ROM`、131072 bytes、SHA256 `34CD454C6201BFD26839D6ACE2FF6B1231E09D6279E49B4890311756DC3825FB`。ROM/OS/ゲームをGitへ入れない。`roms/`、`disks/`、`demos/`、`build/`、`tmp/`は除外済み。媒体原本へ書かず別保存。媒体名だけでOS版や起動可否を断定しない。

指定済み参照先は`D:\home\source\forth\apple2e`、`D:\home\source\zig\forthz`、既確認のApple/WDC資料。参照repoは読み取りのみ。GitHub、AppData、`.config`はアクセス可能。その他のrepo外ファイル・新規外部参照は最新の許可範囲を確認する。Zilog原本は未許可のまま。

font/rendererに取り込んだMIT表示は`licenses/apple2e-MIT.txt`、`licenses/a2rs-MIT.txt`へ保持済み。私有データ共有が必要なら指定の`C:\Users\n_fuk\Dropbox\.agent`を使用する。配布用2種script、`-Sign`＋`CODESIGN_CERT`署名、版更新対象一覧は後続タスクと [version-update-checklist.md](version-update-checklist.md) で管理する。
