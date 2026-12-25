## 2026-12-24 20:45 訂正・引き継ぎ

速度調査は途中であり、「十分に調査したが原因不明」ではない。入力・描画・待機の測定後、残余約666秒の処理別内訳をまだ調べていない。現状約0.18倍であることから実機速度まで改善できないと判断したのは早計だった。改善可能性を判断する材料が不足している。コピー時のC02C例外とは別問題として扱う。

今回の依頼は引き継ぎ作成のみで、性能調査・修正・GUIは再開しない。3847へ処理別計測を保留登録した。最新状態・証跡・途中変更・再開条件は[HANDOFF.md](HANDOFF.md)の先頭を優先する。以下の中止理由や調査完了を思わせる記述は各時点の履歴であり、この訂正で置き換える。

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

# OSファイル操作時の応答遅延（3810）

**19:04時点**：イベント検索を同等動作の索引方式へ変更した。3200万命令で444.155→389.724秒、状態・出力一致、独立5118797検査と19本回帰が成功。[採用内容と証跡](EVENT_TIMING_PERFORMANCE.md)。DOC試作は状態比較を通過したが速度効果を示せず、本体へ取り込まない。手動操作は再開していない。次は[マウス移動集約の方針](MOUSE_RESPONSE_PLAN.md)についてレモンの判断を受ける。現在の非集約契約を黙って変えない。

## 待機0の実画面結果と継続調査（3820〜3825）

18:16:38開始の再試験でも、レモンから「まだ遅すぎて、操作できない」と報告された。18:24:53の取得でdesktop/HARDDISK/SystemTools2を観測し、その後Teach一覧と選択を確認したが、操作試験を中断した。窓は正常close、34,975,000命令、主/追加/cleanup/detachおよび3.5保存関連errorはすべて0、指紋一致。TeachはHDDに存在せずCopyTeachは失敗。文書保存・再起動の段階へ進めない。

証跡は `build/os-file-acceptance-f95e91a9ed924a78bff1b02528c93f4a/project/build/player-5941d905b9b64ef7a230fa68cb545e18/` の `result.json`、`diagnostic/stdout.log` と `latency-summary.json`。controllerの `copyteach-failure-97920838638d46588c469b1e71544e00.json` はGuardFailuresが空。正常終了の保存世代 `generation-66c4a217e1f14c5fa21a59380ccd551f` は公開されたが、コピー成功の世代ではない。原本と全guardを再照合し、専用PID54788の終了を確認した。

350観測の最初から最後まで実時間693.964032秒、ゲスト時間83.809598秒、倍率0.120769。INPUT差分0.987716秒、PRESENT32.037204秒、WAIT0.025671秒、残余660.913441秒。残余はCPU・MCU・バス・event・診断・loop・ログやhost descheduleを含み、CPU単体の実行時間とは呼ばない。

mouse FIFOの累積観測最大128件、最終94件。host pointer FIFOの累積観測最大24件、観測行そのものの最大18件、最終0件。送信763件のまま最終36.264968秒は増えず、その間もCPUは975000命令、MCUとIWMも進行した。最後のbus/IWMはC0EC読取りだった。この区間はOSのディスク読取りと整合するが、全期間のIRQやbusy理由をこのログだけでは特定できない。ADB ringはC024を収録しないので、C024アクセスが無かったとは扱わない。

3821では隣接motion集約も調査したが、軌跡・加速・packet時刻が変わり、送信済snapshotとheadの整合性にも注意が必要。今回のTX停止の解決を保証する方法ではないため採用していない。まずゲスト全体の処理速度を測定し、同じ動作を保つ最適化を私有コピーで検証する。実画面の操作試験は中断したままとする。

3823の起動初期100万命令による診断専用比較は、最初の100000命令後から終了までの区間でbaseline7.950040秒、全bus診断traceを外した版7.323729秒。4MiB fast RAM＋slow RAM＋MCU RAM/port/timer等の連結出力、CPU/MCU状態、PRAM、最終画像、event slot/deadlineが一致。正規playerのtraceや保護条件は変更しない。出力先は `build/perf-3823-8cf1dce1d3d44a45be7e84fd9021d57b/results.json`。

count-only版ではNEXT3,039,792回、callback1,685,557回（MCU572216回）、AT1,751,458回、CANCEL65898回。NEXTの64枠固定走査だけで194,546,688枠を調べていた。これは回数の測定で、時間寄与や改善率ではない。3824/3825で公開slot・同時刻順・例外後の状態等を保つactive slot索引の試作と独立比較を行う。以下の待機0の再開案は、この再試験より前の記録。

2026-12-24。3799の初回は17:26:24に起動し、17:37:43前の画面取得でデスクトップとHARDDISK/SystemTools2を観測した。この時刻は最早到達時刻ではない。その後Teachの一覧を表示したが、レモンから「反応が遅すぎて操作が難しい」と報告された。17:41:24に900秒期限で終了し、コピー成功には数えない。

初回の証跡は `build/os-file-acceptance-25e9549521ed4e4e83ad163d8fade10f/copyteach-failure-09bd1c20ed0e4a42a9c06e2b9951bc4d.json`。失敗時のGuardFailuresは空で、保存世代のcurrentは公開されていない。専用PID28440の終了を確認した。強制終了のためRAM内のゲスト変更を回収できず、PCやキューの最終状態も取得できなかった。これらの値を推測で補わない。

## 測定

既存Sigma（SHA256 `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`）で、原本コードを私有コピーして測定した。ROMもウィンドウも使わない部品測定は `build/latency-probe-3810-c4d7/bench.fs` と `run.ps1`。起動処理を除外し、UTIMEのdouble値で経過時間を取得、後退はエラーとした。最初の1試行を除外し、5試行の中央値を使う。全試行でwindow/host-ready/pending/スタック深さは0、入力指紋一致、専用process終了。

| 処理 | 中央値／回 | 測定条件 |
|---|---:|---|
| `1 MS` | 15.569 ms | 各試行100回 |
| `0 MS` | 0.00014 ms | 各試行100回 |
| native入力全体 | 0.00772 ms | 窓なし・非フォーカス、各10000回 |
| 画像合成・転送用複写 | 3.364 ms | 同じ仮想時刻、各100回 |
| ラスタ更新＋合成・複写 | 6.298 ms | 毎回1仮想frame進行、各100回 |

入力の測定値は非フォーカス時の下限側の値であり、実操作時の負荷を表さない。合成は通常表示モードで測定し、SHRのデスクトップ、GFX-RGB/SHOW、実windowのpaint待機を含まない。初期の反復1000回版は90秒上限に達したため、反復100回へ縮小して全項目の完走とログ保存を確認した。

実ROMでも、同じROM/MCU/HDD/Tools2/PRAM・固定RTC、1000命令×1000slice、headless/NoPersistenceで待機1と0を直列に比較した。呼出し全体の単発測定は21.142秒対10.639秒。CPU状態、MCU状態、MMU、割込み、disk-control、speaker、annunciator、langsel、最終raw画像、PRAMと3.5の出力が一致し、両実行のerrorは0、入力・snapshot指紋一致。

証跡は同workの `result.json`、`component-summary.json`、`real-rom-comparison.json`、`real-rom-state-comparison.json`。実ROMは `build/player-a904942773f347c9bfc79a8862534279/` と `build/player-d689fbe1f8c34c7dbe2b89d898410037/`。単発の約1.99倍という差を、実画面の操作感や全OS起動の改善率には転用しない。

## 対応と次の受入

試験用 `test-os-file-operations.ps1` のWaitMillisecondsを1から0へ変更した。各sliceのCPU命令数、入力取得、仮想時間、描画、保存判定は維持する。通常playerの既定引数は変更していない。Windows全体のタイマー分解能も変更しない。

実画面では入力pollの後にCPU実行・描画・待機を同じVMで処理する。またpointer/ADB FIFOは移動とbutton edgeの順序を保持し、大きな移動は複数のADB応答で消化する。このため仮想時間が遅いと後続clickが遅れる経路はある。ただし初回のFIFO値は取れていないため、今回のキュー滞留を断定しない。

待機0と定期ログを含む新contextは `build/os-file-acceptance-f95e91a9ed924a78bff1b02528c93f4a/context.json`。Prepare、CopyTeachコンパイル、先行コピーなしSaveText拒否、全媒体の整合性と原本guardを再検査した。以前のcontextは証跡として保持し、再試験には使わない。

`run-player.ps1` の私有生成Forthに入力・描画・待機hookの計時と、100000 opportunitiesごとの読取り観測を加えた。既存hookを同じ引数で呼び、ゲスト時刻を進めるAPIや入力取得を追加しない。`PLAYER-OBSERVE` の19値は、host epoch us、opportunities、steps、PC、ticks、pointer/mouse/keyboard FIFO件数、mouse/keyboard TX件数、各FIFO最大件数、INPUT/PRESENT/WAIT累計us、各処理の最大usの順。累計と差分はUTIMEのdoubleを維持し、後退を拒否する。終了前の観測はcleanupより前に採る。

PRESENTの計測はpaint待機・合成・転送をまとめた値。実時間からINPUT/PRESENT/WAITを引いた残りにもループやログの費用が含まれ、CPU時間そのものではない。timeout時は専用Sigma終了後にstdout/stderrを保存してから失敗を返す。

計時付きの実ROM100万命令は `build/player-810fe535b75a46f4a5b6057e1bc982d9/result.json`、error全0。計時なしとのCPU/MCU/MMU/割込み等とraw画像の一致を `instrumented-state-comparison.json` へ記録した。意図的な3秒timeoutでは `build/player-6adfd361123f42ad98ebe8f542672bb2/diagnostic/stdout.log` に途中の4観測を保存し、専用process終了を検査した。証跡は同probeの `timeout-log-test.json`。

次は説明・開始指示後に同controllerのCopyTeachをRunWindowで実行する。まずポインターとクリックの反応をレモンが確認し、操作できる場合にTeachをコピーする。まだ操作が難しければコピーを中断し、次の診断では入力取得、FIFO件数、ADB送信、仮想tick、描画、host待機を同時に記録する。応答の改善を確認するまで、SaveText/ReadBackには進めない。

## Talk0受動観測（3831）

既存19値を維持し、`PLAYER-MOUSE-OBSERVE`を追加した。schema1の30値は、schema、host us、opportunities、PC、ticks、command、address、SRQ enabled、TX register、action、state、TX phase、wire owner、collision、queue count、host button、committed button、snapshot dx/dy/button、Talk0 starts/replies prepared/commits、aborts、resets、coalesced inputs、coalescing enabled、GLU status、CPU IRQ、CPU Pの順。変数の受動読取りであり、I/O読取りや時刻の前進を行わない。100,000 opportunitiesごととcleanup前に記録し、結果JSONのmouseObservationへ変換する。nativeでは要求した方式との一致を検査する。

媒体付き100万命令の状態・出力16項目一致は`build/mouse-coalescing-3834/real-rom-state-comparison.json`。意図的3秒期限終了で30値の途中5観測を保存し、専用process終了も確認した結果は同directoryの`timeout-log-test.json`。合成packet削減と実OS応答は別に扱う。
