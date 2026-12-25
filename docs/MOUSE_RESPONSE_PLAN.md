## 2026-12-24 20:27 更新：集約版も操作困難、コピー中に例外停止

レモンの開始指示で20:10:30に3799を起動した。レモンは「早くなったが、まだ操作可能とは言えない」と報告。コピーを中断する案内後、レモンから「コピー途中で終了した」と報告があった。終了は20:22:18、15分期限より前の`GS-UNMAPPED (-4502)`であり、通常closeではない。58,535,231命令後、命令開始`03:4104`から`E0:C02C`を読取り停止した。cleanup/secondary/detachは0、専用PID19944は終了した。

最終画像はFinderの「Reading: Teach」「Items remaining to be copied: 1」。診断HDD exportの全ファイルシステム検査は成功したが`/HARDDISK/TEACH`は存在しない。CopyTeach受入は失敗、通常保存世代の公開なし。copy-storeにはlock記録だけがあり、異常終了時の診断exportを次の受入seedへ昇格させない。原本・backup等20guardと実行source指紋は一致。元媒体は保持されている。

586件の定期観測では集約有効、1,549入力を集約し、最大mouse queue17・最終0、pointer最大0、Talk0開始5,769/準備720/commit720/abort0。最終約21秒もTalk0開始は459回増え、queueは空だった。旧試験の最大128/最終94という滞留は今回繰り返していない。ただし入力操作と期間が異なり、制御された速度比較ではない。実時間705.968秒に対しゲスト126.631秒（0.179372倍）、入力0.923秒、描画38.856秒、待機0.030秒、残余666.159秒。残余はCPU/MCU/bus/events/trace/loop/logging/schedulingを含み、CPU単体の費用ではない。集約だけで操作可能とは判定しない。

証跡は`build/os-file-acceptance-1d458a21ff9a4c1d87114e308656ea36/project/build/player-2ea1bd474ee642219bbd003ea60ef963/diagnostic/report.json`、同`stdout.log`・最終PNG、`build/os-file-acceptance-1d458a21ff9a4c1d87114e308656ea36/project/build/player-2ea1bd474ee642219bbd003ea60ef963/latency-summary.json`、`build/os-file-acceptance-1d458a21ff9a4c1d87114e308656ea36/project/build/player-2ea1bd474ee642219bbd003ea60ef963/latency-observations.json`、`build/os-file-acceptance-1d458a21ff9a4c1d87114e308656ea36/project/build/player-2ea1bd474ee642219bbd003ea60ef963/copy-interruption-inspection.json`。controller失敗記録は`build/os-file-acceptance-1d458a21ff9a4c1d87114e308656ea36/copyteach-failure-db7a1c729f094757872b70f701f7e9d5.json`。

3841へ分析結果を記録した。3842でC02CのI/O接続と仕様根拠を調査する。現行MMUとdevice chainにはC02Cの応答処理がない。ローカル参照MAME（BSD-3-Clause）は既定floating bus、KEGS（GPLv3）は通常0、test mode40ではvideo dataとし、参照間で応答値が違う。これだけで実機の応答値を断定せず、修正前に一次資料と採用範囲を確定する。参照コードは移植しない。今回コード修正・追加GUI起動・Sigma再build・Git操作は行っていない。3799/3119は継続、SaveText/ReadBackへは進めない。旧「窓はまだ開いていない」「新contextで開始」の記述はこの結果で置き換える。

# 2026-12-24 選択1を承認・実装済み

レモンの選択1により、native入力の未送信移動集約とTalk0受動観測を実装した。既存ENQUEUEは非集約のまま、native既定は集約、`-ExactMouseMotion`で従来方式を選べる。wire独立96,235検査、方式切替・復元237検査、関連17本回帰が成功。合成1,000移動＋押下・解放はpacket 1,002→19、最大queue 128→4、button別移動合計とedge順序一致。実画面の操作感の改善率には転用しない。

新準備先は`build/os-file-acceptance-1d458a21ff9a4c1d87114e308656ea36/`。Prepare/CopyTeachコンパイル・先行コピーなしSaveText拒否を確認した。窓はまだ開いていない。次は目的・操作・時間を説明して開始指示を受け、反応をレモンが判断する。操作できる場合だけTeachコピーへ進む。各段階上限15分、操作が難しければ中断してログを調べる。過去contextは証跡として保持し、再起動に使わない。コミット・プッシュは行っていない。

以下は承認前の判断資料。

# マウス応答改善の判断案（3830）

現状の操作試験は中断している。実時間693.964秒に対してゲスト時間83.810秒、mouse FIFOは128件まで滞留し、終了時94件が残った。最後の36秒は送信件数も進まず、CPU/MCU/IWMは進行していた。[測定根拠](PLAYER_LATENCY.md)を参照。

速度の不足と、未送信移動の蓄積を分けて対応する。イベント走査の同等動作最適化は私有コピーで検証中。一方、現行の[ADB_MOUSE.md](ADB_MOUSE.md)は「queueは128entry、motionをcoalesceしない」と定めており、移動集約は入力契約の変更になる。採用前にレモンの判断が必要となる。

| 選択 | 内容 | 影響 |
|---|---|---|
| 1・推奨 | native操作で未送信の連続移動をまとめる方式を試す | 移動の蓄積を減らす。押下・解放は順に保持する。途中の軌跡やOS側の加速感は変わり得る |
| 2 | 全移動を保持し、同等動作の速度改善だけを続ける | 現在の入力契約を維持する。実用的な応答に達する効果は、追加の測定で判断する |

1を推奨する理由は、入力取得そのものの費用が小さい一方で移動がキューに積み上がっているため。既存の非集約方式も残し、比較できる形にする。ディスク処理中にOSがmouseを消費しない時間は、この変更だけで解消できるとは限らない。

全移動を保持する選択2でも、処理速度を上げるだけでproducer/consumerの頻度差や滞留が解消するとは限らない。いずれも実画面の操作感は別に判定する。

## 選択1で実装する範囲

- native操作用の集約方式と、既存の全移動保持方式を分ける。既存APIの既定契約を黙って変更しない。
- 同じbutton状態で方向が整合する未送信motionだけを、隣接する末尾行へ加算する。
- 送信headは変更しない。送信中snapshot・分割残量を含め、packetのcommit先をすり替えない。
- press/releaseを含む行は独立して保持し、そこへ後続motionを加算しない。button状態の境界を越えて集約しない。
- 方向反転、加算overflowなど安全にまとめられない入力は通常の追加・背圧へ戻す。満杯でもreleaseを捨てない。
- ADBのwire期限、実MCU、GLU、guest clock、IRQ、normal stop後のcommit、abort/collisionの再送、reset障壁は維持する。

これは計画であり、集約処理はまだ実装していない。軌跡やpacket時刻まで従来と同一になるとは扱わない。

## 検証条件

既存の非集約試験を維持し、集約modeではbutton別の合計dx/dyとpress/release順序を独立に比較する。短い連続移動、方向反転、drag、満杯、wrap、加算overflow、送信中追加、部分送信、abort/collision、reset、focus喪失時のreleaseを対象とする。

実画面を再開する前に、windowなしの合成producer/consumer試験で、キュー件数とbutton配送までのpacket数が減ることを測る。実画面は別途説明と開始指示を受け、最初に応答だけを確認する。操作できるというレモンの判断を得てからTeachコピーへ進める。

既存ログからTalk0停止の全理由を取り出すことはできないため、3831で次の試験前に受動観測を追加する。Talk0開始、command/address、送信phaseとcommit/abort/reset、SRQ、GLU mousefullとCPU割込みmaskを同時に記録し、要求されていない場合・通信失敗・OS側が未消費の場合を区別する。実施時期はレモンの方針選択後、新しいPrepareを作る前とする。
