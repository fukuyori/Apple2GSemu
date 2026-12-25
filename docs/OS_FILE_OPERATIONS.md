## 2026-12-25：3799〜3801の画面操作に成功

C02Cの対応(cf881c0)と実機相当の速度で、レモンが窓を操作した。準備先は`build/os-file-acceptance-b2f8ae1fb558488a9e2b8ff7b300af1f/`。4回とも操作は正常終了し、CPU・保存のerrorは0、原本と旧世代は変わっていない。

- **3799 コピー**：`/HARDDISK/TEACH`の種類・両フォークのSHA256が元と一致した。controllerの受入に成功した。
- **3800 保存**：Text OnlyはTeach 1.1の「Save as...」にはなく「Save Copy as...」にある。DISCQUESTにはTeach形式(種類50、補助5445)、HARDDISKにはText Only(種類04、補助0)で`LEMON.TEST`が保存され、どちらも22バイトの`LEMON3119-SAVE-RESTART`だった。DISCQUESTへのText Onlyという当初の条件はcontrollerでは不合格のままで、上の2つの結果をもって合格とすることをレモンが承認した。
- **3801 読み直し**：保存世代を指定して再起動し、両方の文書をTeachで開いて読めた。最終画像に2つの本文が写り、文書のバイトも前後で一致した。controllerのReadBackは3800の受入を前提とするため使わず、同じ私有runnerで実行した。

以下の記述は当時の履歴。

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

# OSファイル保存・再起動後の読取り（3119）

2026-12-24。ゲスト操作の受入は3799〜3801で行う。原本は上書きせず、ゲストの変更を新しい保存世代へ出力する。通常の `data/player-state/` は使わない。

## 依存関係

直接依存は3108、3113、3116、3117、3118、3604。主ループ、入力、3.5媒体、block機器、世代保存、DOCの論理転送・timer/IRQを前提とする。対話Monitor3109とPCM・アナログ精度3120/3121全体は、この受入の前提にしない。それぞれの課題は継続する。

根拠は `IMPLEMENTATION_PLAN.md` の段階順を固定しない方針と、既存の実OS操作証跡 `build/gui-os-5e3824d402164d21865d5683a198c382/diagnostic/report.json`。後者は31,464,000命令、CPU error0、DOC転送187482、32発振器有効の状態でデスクトップとFileメニューを検証している。PCM出力は接続していない。

新しい操作で厳密エラーが生じた場合はPC、I/O、tick、エラーを記録し、必要な機能を切り出す。DOC ADC E2やbusy時のエラーを便宜的に成功へ変えない。

## 媒体とエディター

私有媒体と証跡は `build/player35-assets-7788562c2dd444da8446605aeded8103/`。原本、完全バックアップ、展開画像のSHA256と、全ブロックの所有・空きビットマップを読取り専用で検査した。

| 役割 | 私有画像 | ボリューム・結果 |
|---|---|---|
| 起動HDD | `asset-1/private.2mg` | HARDDISK、65534ブロック、空き59438、Teachなし |
| Teach入手元 | `asset-3/private.2mg` | SYSTEMTOOLS2、1600ブロック、空き30、書込み保護 |
| 文書保存先 | `extra-discquest/floppy35-input.2mg` | DISCQUEST、1600ブロック、空き1265、ゲスト書込み可能 |

Teachは `/SYSTEMTOOLS2/TEACH`、タイプB3、補助タイプDB07。データ41628バイトのSHA256は `F45DABF7CE345BAC3A6CCCB2356ED1AC0F9B043B36421FD72AC37BBE3C9CE807`、リソース7333バイトは `259BF1AF12982D65881B48D33F9ACC584DA99CBE55E79ACAF88B601C0B087924`。コピー後に両方とタイプを比較する。

HDDとTools2のZIPは7-Zipが余剰4バイトで終了値2となる。一方、Pythonによる全entryのCRC、宣言長、展開内容のSHA256、deflate終端を照合し、画像の一致を確認した。ZIPを修復せず、検証済みraw画像を入力にする。DISCQUESTのZIP検査は終了値0。

以前の低水準試験で用いたCopy II Plusは、今回の全ファイル走査でディレクトリの参照異常が見つかったため、文書保存先には採用しない。別版は2IMG長の不整合、DISC.COMMANDERはextended entryのEOFが0（本検査の契約は512）、PROBE.GSはヘッダー長52のため除外した。元画像の修復は行っていない。過去のflux転送・別保存の検証と、ファイルシステムの整合性は区別する。

## 実操作と判定

`scripts/test-os-file-operations.ps1` は既定の `Prepare` でバックアップ、私有コード、検証記録を固定する。後続段階も `-RunWindow` がなければコンパイルだけを行い、操作成功には数えない。[読取り検証の契約](PRODOS_READ.md)も参照。

1. **3799 / CopyTeach**：FinderでSYSTEMTOOLS2のTEACHをHARDDISKのルートへコピーし、完了後にエミュレーターの窓を閉じる。正常終了、保存世代、ファイルシステム、両フォークを検査する。
2. **3800 / SaveText**：前段のHDDを引き継ぎ、3.5媒体をDISCQUESTへ交換する。Teachで `LEMON3119-SAVE-RESTART` を入力し、Text Onlyで `/DISCQUEST/LEMON.TEST` へ保存する。TXT・補助タイプ0、ASCII22バイト、または末尾にCRを1個加えた23バイトを受入条件に固定する。
3. **3801 / ReadBack**：保存世代を指定して再起動し、Teachで同じ文書を開く。レモンが表示を読み、文書を開いたままエミュレーターを閉じる。担当者も最終PNGを読み、本文・両フォーク・タイプと旧世代保持を検査する。

画面試験は目的・操作・時間を説明し、開始指示を受けてから行う。窓は実行直後から表示し、固定30M命令の事前実行は行わない。各段階の上限は15分。コピーや保存が終わるまで窓を閉じない。「停止」の指示では所有記録のPID・実行ファイル・引数を照合して該当processだけを停止する。強制停止時はRAM内の変更を取り出せないため、直前の保存世代を保持して失敗を記録する。

各段階で原本・全バックアップ・私有入力・実装の指紋、旧世代、実際の入力、正常closeと保存、専用process終了を検査する。先行段階の成功なしでは次段階へ進めない。ホストからTeachや文書を注入するAPIは持たない。

## 準備検証

6Mと12Mの有限headless試験はCPU・終了・3.5保存関連のエラーがすべて0、入力指紋一致。12Mの証跡は `build/player-f450e701ca1c41dcb30c57c927924838/result.json`。最終PNGはWelcome画面であり、この構成のデスクトップ到達の証拠にはしない。過去のFileメニュー受入を、この3.5構成の受入へ読み替えない。

ゲスト上でのコピー、文書保存、再起動後の読取りは3799〜3801の画面操作で順に検証する。

最終版の合成読取り試験は54検査成功。証跡は `build/prodos-read-test-b4787ab989e84bd1a1e3cdf27ca9570c/`。seedling 513バイトとsapling 131073バイトの不正EOF拒否も含む。

最終版の準備先は `build/os-file-acceptance-25e9549521ed4e4e83ad163d8fade10f/`。全3媒体の整合性、原本等の20件のguard、PrepareとCopyTeachの私有コンパイルが成功した。CopyTeach前のSaveTextは期待した理由で拒否したため、contextのLastFailureにはこの負例の記録がある。CopyTeach/SaveText/ReadBackの成功欄は空で、保存世代もまだない。

次の画面試験は開始指示後に実行する。

**初回実画面後の更新**：待機1の初回はデスクトップへ到達したが、レモンが操作困難な遅延を報告し、900秒期限で終了した。コピー成功には数えない。3810で待機1の実所要時間と実ROM比較を測定し、試験controllerの待機を0へ変更した。[遅延測定](PLAYER_LATENCY.md)を参照。新しい準備先は `build/os-file-acceptance-f95e91a9ed924a78bff1b02528c93f4a/`。以下は新contextを使う。

```powershell
$work = 'build/os-file-acceptance-1d458a21ff9a4c1d87114e308656ea36'
& "$work/controller.ps1" -Context "$work/context.json" -Stage CopyTeach -RunWindow
```
