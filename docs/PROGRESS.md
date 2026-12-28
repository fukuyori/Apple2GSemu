> **過去の記録です。** 2026-12-25までの経過で、「この項目を優先」や速度の記述も当時のものです。今の状態は[HANDOFF.md](HANDOFF.md)と[VALIDATION.md](VALIDATION.md)を見てください。

## 2026-12-24 20:45 訂正・引き継ぎ

速度調査は途中であり、「十分に調査したが原因不明」ではない。入力・描画・待機の測定後、残余約666秒の処理別内訳をまだ調べていない。現状約0.18倍であることから実機速度まで改善できないと判断したのは早計だった。改善可能性を判断する材料が不足している。コピー時のC02C例外とは別問題として扱う。

今回の依頼は引き継ぎ作成のみで、性能調査・修正・GUIは再開しない。3847へ処理別計測を保留登録した。最新状態・証跡・途中変更・再開条件は[HANDOFF.md](HANDOFF.md)の先頭を優先する。以下の中止理由や調査完了を思わせる記述は各時点の履歴であり、この訂正で置き換える。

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

# 進捗と対象構成の判断項目

更新日：2026-12-24。担当：ロク。

## 現在の状態

イベント検索を同等のactive索引方式へ変更し、32M比較444.155→389.724秒・状態と出力一致、独立5118797検査と19本回帰を通過した。[詳細](EVENT_TIMING_PERFORMANCE.md)。DOC試作は速度効果が小さく採用しない。手動操作は中断したまま、次は[移動集約の方針](MOUSE_RESPONSE_PLAN.md)についてレモンの判断を受ける。既存の非集約契約を変更するコードはまだない。

Wait0の3799再試験でも操作困難の報告があり、実画面を中断した。正常closeで保存した世代にTeachはなく、CopyTeachは失敗。全体の仮想時間倍率0.120769とmouse FIFO滞留を定期ログで確認した。3820〜3825で実行時間の分離と同等動作のevent走査短縮を検証する。再度の手動試験は止めたままとする。[証跡と限定事項](PLAYER_LATENCY.md)。

3799初回はデスクトップへ到達したが、操作遅延の報告と900秒期限によりコピー成功なし。3810で待機1の実測約15.6msと、同一実ROM100万命令の待機1/0比較・終了状態一致を確認し、試験controllerを待機0へ変更した。新contextの準備は通過、実画面の応答とコピーを再度受け入れる。[測定・証跡](PLAYER_LATENCY.md)。

3119のOSファイル操作は、媒体選定・読取り検証54検査・私有controllerの準備と段階gate検査まで成功した。次は3799の実画面でTeachをHDDへコピーする。[手順と証跡](OS_FILE_OPERATIONS.md)。保存先は整合性を検査したDISCQUESTとし、以前のCopy II Plusはディレクトリ参照異常があるため文書保存先から外した。実画面のコピー・文書保存・再起動読取りは開始指示後に3799〜3801で行う。

15:53、3.5付きnative2回も正常終了し、3payloadの同一世代保存と再開を受入した。3795/3116を完了する。元媒体・旧世代・入力指紋を保持し、専用processは終了、通常保存先は使っていない。証跡`build/player-persistence-native-59716a3a34bf4b45bbc15a886eead6ea/result.json`。下記の3795開始指示待ちは受入前の経緯。OSファイル操作3119や5.25固有の受入へ読み替えない。

レモンの選択1により3.5インチ3116を先行。drive/GCR/媒体/IWM実媒体の4試験が成功し、通常playerの`-Floppy35Image`と3payloadの自動保存/再開を追加した。headless2回の世代引継ぎ、100万stepsの実ROM実行に成功。3795のnative2回正常close受入は、説明と開始指示を受けてから行う。[PLAYER.md](PLAYER.md)参照。5.25固有の実媒体受入やOSファイル操作の成功へ読み替えない。

3628は、レモンの選択1により合成媒体の実装を先行した。3778〜3781のIWM flux/write gate、循環トラック/COW保存、GCR codec、明示adapterが4試験464063検査と既存回帰に成功。通常起動のドライブ構成は維持。実媒体形式と機械的動作の受入は3782で、対象媒体pathの指定後に進める。[合成媒体の契約と証跡](SYNTHETIC_FLOPPY.md)を参照。

2026-12-24：3745の実押下による実ROM/MCU/OS統合受入に成功した。File menuの開閉9画素検査、正常window close、CPU/storage error0、入力とcontroller指紋一致、base/export hash一致、専用process終了を確認。証跡は`build/gui-os-5e3824d402164d21865d5683a198c382/result.json`。3715・3666・3113を完了した。汎用player、ファイル作成/保存、総合等速性能の完了ではない。

画面表示前の待機は、固定30M命令を実行する試験手順による。OS起動完了を検出する方式ではなく、この待ち時間をOS自体の起動時間と表さない。

3600（MCUからのhost reset）はレモンの進行指示を受けて限定互換モデルを実装した。合成136866検査、実resetSys25検査、診断器104検査とMMU/機体/MCU/storage回帰が成功。RAM/PRAM/COWとdevice chainを保持し、reset保持中もeventを進める。採用集合とreset sequence中の再assertの扱いは[接続設計](HOST_RESET_DESIGN.md)を参照。6896042をpushしremote一致を確認、3600と3106を完了した。

3108の主ループは3765〜3767で有限slice、WAI/event、close/input/paint接続、停止snapshotと私有snapshot runnerを実装。合成1195検査、選定媒体付き100万CPU steps、通常RTCの短い実ROM実行が成功した。0ecf692をpushしremote一致を確認。

13:03に3768の実画面受入も成功した。開始記録から約0.262秒でwindowを観測、約5.927秒の最小化後に同じwindowへ復帰し、利用者のcloseで正常終了した。1812000 CPU steps、主/secondary/cleanup/detach error0、原本/入力/snapshot/base/exportの指紋一致、専用process終了を確認。[PLAYER.md](PLAYER.md)に起動方法と証跡を記載。3108はこの範囲で完了した。Monitor/BASIC操作3109とファイル操作3119はそれぞれのタスクで扱う。

3118はレモンの推奨案選択により自動保存・自動引継ぎを実装した。3769〜3771で世代store・排他・manifest検証・私有PRAM・正常終了時公開を接続し、store102検査・転送完了4207検査・実ROMのheadless再起動21検査が成功した。cab7705をpushしremote一致を確認。

13:52に3772のnative受入も成功。1回目の正常closeで保存した世代Aを2回目が実入力として読み込み、正常closeで新しい世代Bを保存した。両runのerror/cleanupは0、旧A・元入力・指紋を保持、専用Sigmaの終了を確認。試験はbuild内の専用storeを使い、通常data保存先は変更していない。[PERSISTENCE.md](PERSISTENCE.md)参照。3772と3118はこの範囲で完了する。ゲストOSのファイル操作と設定変更の実操作受入は3119で扱う。

以下の12月23日の「次」等は当時の履歴。

3743の実OS実押下modeはForthとPS接続を準備し、両modeのheadless定義/合成runner構文、選定資産指紋、helper/helpと独立reviewを通過した。実ROM/OSを起動する3715のactualは、起動待ちとtitle cueの操作説明後、レモンの開始指示を受けて実行する。

20:17の3735もnative実操作で成功し、3713の座標/倍率・通常click・held領域外解放を完了した。全入力指紋一致・専用child終了。次は3715実OS統合へ進み、3743の実押下modeをmainが実行スクリプトへ接続する。

19:20に3734のnative座標/表示倍率が21stage/132検査すべて成功した。全指紋一致・専用child終了、fit-only rebaseも実windowで検証。3735の通常click/held領域外解放を実操作の色cue付きfixtureとして準備し、説明とレモンの開始指示後に実行する。3715の実OS統合は3713の受入完了後に進める。

3734の座標専用modeを準備した。button合成を省いた21段階でresize/fit/half-pixel/letterbox/height切替を検査する。Forth/C#compile、期待FIFOのheadless再現、Get-Helpの新parameter表示、読み取り専用レビューは成功。実cursorをタイトルバー上に置く操作を説明し、レモンの開始指示後にnative実行する。通常click/held領域外解放は3735へ分ける。

18:48の3732も成功し、3714のfocus喪失/復帰受入を完了した。復帰click後のbutton0/modifier0/FIFO空とbaseline、短A tapの順序を確認、全指紋一致・専用child終了。mouse座標/倍率と通常click配送は3713で続行する。

18:42の3731は最小化時のキー/マウス解放と古い短tapの破棄に成功した。全指紋一致・専用child終了。3732は同じSigmaへ戻した後のbaselineとキー再入力の試験を準備し、headless compileに成功した。native復帰試験は二回の操作説明とレモンの開始指示後に実行する。

18:34の3730は実mouse left1とGUI/Alt保持の比較に成功し、全指紋一致・専用child終了を確認した。3714の次段階3731は最小化時の解放を検査する準備ができ、headless定義compileも成功。画面実行は手順説明とレモンの開始指示後。復帰/rebaseの受入全体は継続する。

18:31の限定採取でGUI/Alt保持は正しく、host/raw mouse buttonだけ0で保持待機が止まることを分離した。全指紋一致・専用child終了。次は中央で左buttonを実際に押したままにする比較modeを使う。headless compileは成功し、native比較は操作説明とレモンの開始指示後に実行する。

18:19の3714は初回click解放と空入力検査を通過し、GUI/Alt+left保持待機で停止した。全指紋一致・専用child終了、別窓切替には到達していない。保持値を個別に記録する診断を追加し、headlessの期待REG2/stack/compileを検証した。原因確定は新しい診断によるnative採取で行う。画面試験は目的・操作・所要時間を先に説明し、レモンの開始指示後に再開する。

3666のGUI受入を3713(mouse倍率/座標)、3714(focus解放)、3715(nativeから実OS)へ分割した。geometryのfit単独変更はe3fd71dで補正し38/1188検査成功。mouse/focusの実window試験は実foregroundを取得できず、入力前で停止・専用processを終了した。統合fixtureは定義コンパイルと合成runner構文・指紋比較が成功。次は表示直後のクリック時刻を合わせ、3713→3714→3715を直列実行する。GUI受入全体は継続中。

最新：実ROM01＋実ADB MCU＋独自slot7 block機器からSystem 6.0.1のデスクトップ表示に到達した（3671）。30M命令上限でreason0/error0、READ1904/WRITE3、COW2blocks。PNGでメニュー・HARD DISK・Trashを確認し、元ZIP/baseの指紋を保持した。GUIの入力操作・ファイル操作は3112/3113/3119で続ける。左右Windows/GUI→Command、左右Alt→Optionは3664でレモンが承認した。

入力はその後3699/3702で実MCU経由のFile menu開閉、Command/Option/Caps、a/Shift-Aまで検証した。host FIFO/再試行、標準US key状態、共通wireを実装し、nativeキーのmessage受入も3706で完了した。ファイル作成や保存の受入は3119に保持する。

3706は17:07の再試験で98検査に成功した。専用native windowの実focus、22件のmessage由来key edge、modifier/Caps/文字のpure状態反映とcleanupを確認し、全入力指紋は一致した。GUI全体のresize/fit/mouse統合は3666で続ける。

SHR/時刻付きborder、MSLOT修正、高速guest転送、純粋host入力状態、MCU local ADB期限hookまで実装・検証済み。native RGBの2回提出・paint・closeも確認した。最新のGit/tqueと[引き継ぎ](HANDOFF.md)、[診断記録](ROM_DIAGNOSTIC.md)を優先する。

### 以下はP1・P2初期段階の履歴

P0を完了し、P1のCPU・24bitバス・抽象時刻と互換時計を実装した。レモンの選択1（高速化先行）に対応した後、命令内の転送位置を改善し、独立400ケースで状態・総cycle・有効転送位置が一致した。改善後の算術中央値は3.528M logical cycles/s、3負荷すべての5試行で固定280万基準を維持した。詳細は [CPU_CYCLE_VALIDATION.md](CPU_CYCLE_VALIDATION.md)。命令途中ABORTは未実装で、P1全体は未完了。Monitor/BASIC・OS起動には至っておらず、エミュレータ本体は完成していない。

続いて、レモンが途中ABORTを後続へ回しROM起動を先行する選択1を承認。P2のMMU・shadow・速度切替とIIe互換表示・走査・Sigma出力を実装した。C015の下位bitをIIe方式で扱っていた誤りを第2版p74に従い訂正し、MMU566検査と既存回帰が成功。走査結合の静止画主体負荷は算術中央値2.862M・最小2.831Mで固定280万を通過した。[VIDEO.md](VIDEO.md) に検証範囲を記録。12月18日はROM42命令後のC039 writeでSCC未接続停止。12月23日にSCC、続いてRTCを接続した。ADBのGLU・初期synch・switch入力も接続し、board/VGC IRQとSRQ許可も接続し、現在は109909命令を完了してADB command09のMCU RAM0051要求で停止する。Monitor/BASIC・OS起動には至っていない。

| tque | 作業 | 状態 |
| --- | --- | --- |
| 3082 | P0 対象構成の確定 | 構成を決定。版照合・API試作結果を統合 |
| 3083 | [P] ローカルROM・検証媒体の調査 | 読み取り調査済み。下記に結果を記録 |
| 3084 | [P] 計画の開始準備と判断項目の整理 | 文書を整理。検証・Git反映の結果はtqueへ記録 |
| 3088 | [P] 選定ROM・OSの版と資料の照合 | ROM 01を同定。OS・Synth Lab候補の内容を確認。OS版の実行時照合はP4に残す |
| 3089 | [P] Sigma実行環境とタスク転送の試作 | API存在、コピー受渡し、世代排除、成功・取消し・失敗回収を自動検証 |
| 3100 | [P] 24ビットバスと共通時刻の骨格 | 実装・35 checks。実機の周期値は未実装 |
| 3101 | [P] 65C816の状態と命令実装 | 全256ハンドラ、状態・アドレッシングを実装。検証範囲はVALIDATION参照 |
| 3102 | [P] CPU独立試験ベクトルの整備 | 代表群・算術oracle・外部sampleを整備し再実行 |
| 3135 | [P] P1性能測定用SigmaのReleaseビルド確認 | 最適化済み専用ビルドとP0/バス再実行を確認 |
| 3140 | IIgsクロック・refresh・低速バス同期の照合と実装 | 正確な周期・bus内部配置の資料調査中。未完了 |
| 3141 | [P] CPU論理サイクル速度と費用の測定 | 最適化済みSigma、NOP/RAM各5試行が下限280万論理cycle/秒を通過。実機・統合等速の達成ではない |
| 3148 | 参照観測に基づく互換時計の結合と検証 | 実装・52 checks、既存bus/CPU/外部sample再実行成功 |
| 3149 | [P] 互換時計を有効にしたCPU速度と仮想時間比の測定 | 実測済み。固定280万とRAM待ちを含む仮想時間比の判定対象・進め方を確認 |
| 3151 | 互換時計結合後のCPU費用切り分けと速度改善 | 高速化を実装・旧版比較し固定基準を通過。基準は緩めていない |
| 3150 | 命令内バス配置・副作用順・ABORT精度の照合と改善 | 有効転送位置を改善。途中ABORTはレモンの選択1でROM起動後へ延期 |
| 3162 | [P] 命令内アクセス位置の照合とCPU配置の改善 | 内部idle、RMW、stack、割込み入口等を改善。独立400件・手製期待列15群成功 |
| 3163 | [P] バス時刻の記録と独立cycleベクトル比較 | trace APIと固定revision比較を実装。400件一致、trace28検査成功 |
| 3164 | [P] ROM起動用レジスター・MMU資料の整理 | 資料整理済み。P2コード実装・ROM起動ではない |
| 3104 | [P] IIgs MMU・shadow・速度区分 | 初期4 MiB論理モデルを実装・独立検証。実機reset全値や特定拡張カードghostは、実機がないため確認できない |
| 3173 | MMU有効時のアクセス費用測定と分類処理の改善 | 固定280万を下回る費用を検出し、正しさを検証したキャッシュ化で回復 |
| 3175 | ROM01の初期実行と停止I/Oの記録 | 診断器26検査成功。C015処理の誤りを訂正し、C039のSCC未接続停止まで再実行 |
| 3105 | [P] IIe互換表示とSigma表示接続 | 互換文字・LoRes/HGR系、走査、floating bus、native windowへの送信・描画待機を検証 |
| 3183 | 走査・描画キャッシュの同値検証と結合性能の改善 | exact key/static処理省略を独立検証し、headless結合負荷で基準を通過 |
| 3181 / 3182 | [P] SCC資料照合・制御・IRQ接続 | マニュアル複製を照合しreset/IPを訂正。SCC15765・機体36検査成功。ROM159命令後、RTC E1:C033で停止 |
| 3106 / 3581 / 3582 / 3583 | ADB GLU・CPU command・switch | ADB8066、機体43、診断器48成功。初期synch・SRQ通過。RAM0051再現方法は3589で決定し、MCU依存/keyCode/mouse範囲を親taskに保持 |
| 3585 / 3586 / 3587 | board/VGC IRQ・仮想event | 98検査成功。IEoffでのpending、VBL/16frame/1Hz、source保持、片側clearを再現 |
| 3107 / 3565 / 3569 / 3570 | RTC資料・時刻注入・通信モデル | RTC2987、日時変換18、機体43、診断器39成功。3573の選択1で通常ROMへ接続し43376命令まで到達 |

番号は作成時の値。作業を再開するときはタイトルと親子関係も確認する。

## 今回確認した事実

初回調査ではROMのサイズとSHA256のみを取得した。その後、`roms/ROM` のSHA1をMAME公式定義と照合し、ROM 01と同定した。媒体内容を含む追加調査は [ASSET_VALIDATION.md](ASSET_VALIDATION.md) に記録した。

| ローカルファイル | サイズ（bytes） | SHA256 |
| --- | ---: | --- |
| `roms/apple2gs.rom` | 262144 | `01398A51B3AA16C40BB3D5DF43494316CC12EEBB87871712CECC396E1BEB2DF8` |
| `roms/ROM` | 131072 | `34CD454C6201BFD26839D6ACE2FF6B1231E09D6279E49B4890311756DC3825FB` |
| `roms/AppleIIe_DiskII.rom` | 256 | `DE1E3E035878BAB43D0AF8FE38F5839C527E9548647036598EE6FE7EC74D2A7D` |
| `roms/parallel.rom` | 256 | `E1B91E0156CABC879663F4C3936B3866BDA74182FB0506667CD2D01E19D9E471` |

`disks/` 直下の候補ZIPは展開せずに格納一覧・サイズ・先頭ヘッダを確認した。

| 候補 | 確認した格納内容 |
| --- | --- |
| `gs-os.zip` | `SYSTEM6.2MG` 1件、5242944 bytes |
| System 6.0.1名のDisk 1〜7のZIP | 各1件の2mg、各819264 bytes。名称はInstall、System、System Tools 1/2、Fonts、Synth Lab、Apple II Setup |
| System Software 6.0.1 Harddisk名のZIP | 2mg 1件、33553496 bytes |

上記イメージの先頭はすべて `2IMG`。実際のOS版、ファイルシステムの整合性、インストール済み状態、起動可否は未検証。ファイル名を内容の証明には使わない。ROM・媒体の変更、ディスクへの書き込みは行っていない。

`git check-ignore` で `roms/`、`disks/`、`demos/` の除外を確認し、`git ls-files roms disks demos` に追跡ファイルがないことを確認した。ROM・媒体はGitへ登録しない。

## 承認された構成案

以下の推奨案で進行することをレモンが指示した。実装対象として決定した内容と、実行して確認できた内容を混同しない。

| 判断事項 | 選択肢と説明 | 推奨案 |
| --- | --- | --- |
| 機種・映像・RAM | ROM 01を先行するかROM 03を先行するか。NTSCかPAL、RAM容量も初期の試験条件として固定する | 計画どおりROM 01・NTSCを先行し、RAMは4 MiBを提案。別構成は後続とする |
| OSと受け入れソフト | OSデスクトップと標準アプリを先に検証するか、特定のゲーム・デモを優先するか | System 6.0.1候補を内容確認して使い、デスクトップ・ファイル操作・Synth Labの操作と音声を到達点にする |
| ストレージ | 3.5インチ媒体を先行するか、SmartPort／ブロック機器を先行するか | OS用ブロック機器を先行し、3.5インチを続ける。提案理由はOS起動までの経路を絞るため。これにより起動が早く達成できるかは未検証 |
| 音声と速度の合格線 | 内蔵相当のmonoから始めるか、拡張ステレオも初期対象にするか。等速を必須とするか、低速でも機能確認を優先するか | 内蔵相当monoを先行。最終目標は等速で10分継続、入力・映像・音声を維持する。P1でCPU単体が対象速度に届かなければ原因を計測し、レモンと対処を決めてからP2へ進む |

選定OSやアプリの互換性・性能は未検証。CPU単体の判断と継続試験の条件はSPECIFICATIONに記録した。入力遅延とPCM統計はplayer実装時から測定する。

## 次に行うこと

1. レモンが選択1を承認したため、初期構成で外部ABORTを発生させず、ROM起動を先行する。途中ABORTは未実装のままtque 3165で後続管理する。P1の全精度残課題を完了扱いにせず、P2へ進む。
2. SCCの資料照合・接続を完了した。RTC（tque 3107）は選択1の初期日時注入で通常ROMへ接続した。ADB GLUも接続し、board/VGC IRQも接続し、現在の停止点は [ROM_DIAGNOSTIC.md](ROM_DIAGNOSTIC.md) のADB MCU RAM0051要求。3589で対象firmwareを使うMCU実行モデル（推奨）か、解析・実機traceによるHLE仕様確立をレモンと決めてから再開する。音源IRQ・主ループも後続の実装対象。
3. ROM・OS起動、描画・音声を含む統合性能は後続で実測する。

SigmaのタスクAPI試作とCPUの上記試験は実行済み。ROM・OS起動、実画面操作、実聴、配布試験もその後に行った([VALIDATION.md](VALIDATION.md))。
