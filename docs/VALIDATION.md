# 検証記録

## 現在の状態(2026-12-26)

### 窓で、レモンの操作で確認したこと

| 内容 | 版 | 参照 |
|---|---|---|
| System 6の起動、Finderの操作、Teachでのコピー、保存、読み直し | `run-player.ps1` | [OS_FILE_OPERATIONS.md](OS_FILE_OPERATIONS.md) |
| synthLABの音と10分の継続 | `run-player.ps1` | [PLAYER_SPEED.md](PLAYER_SPEED.md) |
| 5.25インチのProDOS 2.4の起動、書込み、保存、再開 | `run-player.ps1` | [FLOPPY525.md](FLOPPY525.md) |
| 単体の実行ファイル: System 6、音、保存と引継ぎ、二重起動の拒否 | 署名なし | [APP.md](APP.md) |
| 単体の実行ファイル: 3.5インチのArkanoid II | 署名なし | [C02C_READ.md](C02C_READ.md) |
| 単体の実行ファイル: F8でのマウスの取り込み(Lemmings)と、使わない時の操作(System 6) | 署名なし、2026-12-27 | [INPUT_MOUSE.md](INPUT_MOUSE.md) |
| 単体の実行ファイル: `--resume`での再開、時計 | 署名なし、2026-12-27 | [APP.md](APP.md) |

### 自動試験

`python3 tests/test.py`で、窓を開かない試験98本を動かす(#4296)。小さな窓を開く3本は`--window`で加わる。Python 3とSigmaだけで動く。65C816を公開の試験データと比べる`cpu-vectors`と`cpu-decimal`は、ネットからデータを取得するので、名前を指定した時だけ動く。実行ファイルを動かす試験(`app-*`の10本と`monitor-basic`)と、MCUのROMを使う`mcu-firmware`と`host-reset-firmware`には、ROMが要る。一部には`wish`も要り、ない時は飛ばす。それまでの`scripts/test-<名前>.ps1`のうち102本は、検査数が同じことを2026-12-29と30に確かめてから削除した。過去の記録にある`test-<名前>`は、`tests/test.py <名前>`にあたる。ただし、`test-app`は`app-load`、`test-app-disks`は`app-disks`と`app-disks-save`、`test-cpu-cycles`は`cpu-vectors`と`bus-trace`である。結果は`build/test/`に残る。次の14本は、PowerShellのスクリプトのまま残す(#4300)。

| 残す試験(`tests/test-<名前>.ps1`) | 理由 |
|---|---|
| `player-state`、`player-state-floppy35`、`player-persistence`、`player-floppy525`、`prodos-read`、`rtc-time`、`storage-media` | 開発用の`run-player.ps1`と付属のスクリプトそのものを確かめる。窓は開かない |
| `gui-os`、`input-button-native`、`input-focus-native`、`input-keyboard-native`、`input-mouse-native`、`os-file-operations`、`player-persistence-native` | Windowsの窓を使う。多くは人の操作が要る。入力や窓の処理を変えた時に、開始の指示を受けてから動かす |


- 2026-12-29、67本(実行ファイルの試験を除く): Linux(i7-8700K)で67本すべて合格(164秒)。macOS(M5)では`cpu-fast`を除く66本が合格(85秒)。
- 2026-12-30、77本(`7a2f482`): Linux(i7-8700K)で76本が合格(248秒)。macOS(M5)では`app-*`の10本だけを動かし、9本が合格(52秒)。どちらも`app-load`が不合格で、`--rom`にフォルダーを指定した時の文がWindowsと違うため。断る動作は正しく、試験の期待値を直した。
- 2026-12-30、98本: Windows 11(Ryzen 7 7700)ですべて合格(276秒)。`cpu-vectors`(10,240例)と`cpu-decimal`(40,000例)にも合格。
- 2026-12-30、`120eec6`: Linux(i7-8700K)で98本すべて合格(383秒)。`cpu-decimal`も合格。macOS(M5)では`cpu-fast`を除く97本がすべて合格(208秒)。`cpu-vectors`は、Linuxで初めてデータを取得した時に、MVNとMVPの取得量が足りず不合格になった。取得量を増やし、WindowsとLinux(`aad6a11`)でデータを取り直して10,240例に合格した。
- 2026-12-30、`83de4d0`: macOS(M5)で、残っていた`cpu-fast`に合格(30,240検査、16秒)。レモンがMacで動かした。
- 2026-12-30、高速化(#4292)の後の`0814e67`(#4424): 窓を開かない100本が、Windows 11(Ryzen 7 7700、241秒)とLinux(i7-8700K、367秒)ですべて合格。macOS(M5)は、上で合格した`cpu-fast`を除く99本がすべて合格(217秒)。`cpu-vectors`(10,240例)と`cpu-decimal`(40,000例)も、3機種とも合格。macOSで公開データと比べたのは初めて。Windowsでは、System 6の媒体を付けた`app-reset`(FinderからのReset)にも合格。
- 2026-12-30、macOSのキーと窓(M5): 単体の実行ファイルでOptionとの組合せが効かなかったので直した(`2b66072`)。ゲームパッドの窓がディスクの画面の後ろに隠れていたので直した(`3c48eae`)。どちらも、レモンがMacで操作して合格。Windowsの98本は`2b66072`の内容で合格(285秒)し、`3c48eae`は関係する`app-pad`、`app-disks`、`app-cli`だけを実行した。
- 2026-12-30、ディスクの読取りと画面への書込みの高速化(#4292): Windowsで窓を開かない100本に合格(265秒)。加えた`disk-read-fast`は、乱数で作ったプログラムでC0ECを読み、近道、装置を順番に呼ぶ道、従来のコアの結果と時刻を比べる(24,492検査)。わざと入れた6つの間違いは、`disk-read-fast`と`shr-batch`がすべて見つけた。System 6の起動から3.5インチのコピーまで(9,200画面)と、Super Mario Bros.(4,060画面)で、終わりのメモリー、画面、CPU、ディスク制御の状態が変更前と一致した。
- 2026-12-30、Finderの表示後のReset(#4291): 直した後、Windowsで窓を開かない99本に合格(287秒)。加えた`app-reset`は、System 6の媒体でも合格(FinderからResetして、同じ画面のFinderへ戻る)。直す前のソースでは、同じ試験の条件で止まることを確かめた。`86ebe25`では、macOS(Apple M5)とLinux(i7-8700K)でも`app-reset`(System 6の媒体付き)、`host-reset`、`host-reset-firmware`に合格。
- 2026-12-30、macOSの窓での動作(#4280、`86d9da8`、Apple M5): レモンが操作して、11項目すべて合格。System 6の画面、マウス、文字入力、動かしたままの3.5インチの挿入と取出し、Option+F11でのReset、閉じるボタンでの保存、`--resume`、マリオの操作、音、ゲームパッド。
- 2026-12-30、Linuxの窓での動作(#4281、`86d9da8`、i7-8700K、GNOMEのWayland): レモンが操作して、macOSと同じ項目のうち、ゲームパッド以外の10項目に合格。音も問題なし。ゲームパッドの一覧では、CommandとOptionが左Altと右Altのことだと分からなかったので、WindowsとLinuxでは「Command（左Alt）」「Option（右Alt）」と表示するようにした。直した後、Windowsで`app-pad`、`app-disks`、`app-cli`に合格。`1196bf8`では、Linuxで`app-pad`に合格し、レモンがボタンにCommandとOptionを割り当ててマリオを操作して合格した。

- 全試験95本: ジョイスティックの応答(#3927)を入れた内容で合格。最初の実行では93本が合格し、`mmu`と`empty-slot-io`の2本は、C064とC070〜C071が装置へ渡るか停止するという以前の動作を期待していたため失敗した。期待値を新しい仕様に直し、この2本を再実行して合格した。`video-host`と`video-integration`は小さな窓を短時間開く。
- `test-app`(109検査)、`test-app-save`(81検査): 同じ内容で合格。`test-app-cli`は95本に含む。
- 2026-12-27、#3129(Sigma 0.15.8): `test-app`(116検査、`run-player.ps1`との比較を含む)、`test-app-save`(82検査)、`test-app-cli`(115検査)、`test-app-state`(57検査、7通りの続行)に合格。変えたのは単体の実行ファイルだけが使う部分なので、全95本は実行していない。
- 2026-12-27、F8でのマウスの取り込み(#3128、Sigma 0.15.9): 窓を開かない自動試験93本に合格。最初の実行では92本が合格し、`player-pace`は試験側の語彙の指定が足りず失敗したので、直して再実行した。小さな窓を開く`video-host`と`video-integration`は実行していない。`test-app`(116検査)、`test-app-save`(82検査)、`test-app-state`(57検査)にも合格。
- 2026-12-27、`--pram`の省略(#3978): `test-app-cli`(126検査)、`test-app-save`(87検査。省略した時と空のファイルで、同じ保存が続く)、`test-app`(119検査。空のPRAMでの`run-player.ps1`との比較を含む)、`test-app-state`(34検査、ディスクは空のものだけ)に合格。変えたのは単体の実行ファイルだけが使う部分なので、ほかの自動試験は実行していない。
- 2026-12-27、起動中のディスクの入替え(#3980): 窓を開かない自動試験93本に合格。`test-app-disks`(System 6での認識と、隠したTkの画面を含む)、`test-app`(119検査。3.5インチを指定した時に`run-player.ps1`と一致。指定しない時は、実行ファイルだけが空のドライブをつなぐので、CPUの状態は一致しない)、`test-app-save`(87検査)、`test-app-state`(57検査)にも合格。試験中に、前のモーター停止の予定が残ったまま新しいディスクを入れると-4930で止まる不具合を見つけ、直して試験に加えた。同じ日に、System 6での交換と、2枚組のゲーム(Silpheed)の途中での交換、画面を閉じた後の音を、レモンが窓で確認した。壊れたZIPを選ぶと「ZIPを読めません」と出て、前のディスクのまま続くことも、隠した画面で確かめた。5.25インチの実ソフトでの交換は、2026-12-29に確かめた(#4154)。System 6からSilpheedを開いた時に、Disk 2への交換に気付かない不具合(#3989)は、同じ日に直した。`floppy35-drive`(282検査)、窓を開かない自動試験93本、`test-app-disks`(System 6付き、30検査)、`test-app-save`(87検査)、`test-app`、`test-app-state`に合格し、窓なしの実行でタイトル画面まで進む。`video-host`と`video-integration`は実行していない。
- 2026-12-28、未搭載バンク80〜DFの読み書き: 窓を開かない自動試験97本に合格(`floppy35-media`は、媒体を指定して別に実行)。実行ファイル側の7本(cli 135、script 159、pad 9、save 87、disks 24、state 46、app 118検査。appは`run-player.ps1`と一致)にも合格。Silpheedのタイトルより前にReturnを押しても止まらず、AREA 01まで進むことを、窓なしの画面で確認した。窓を開く試験と、窓での動作は、2026-12-29に確かめた(#4159)。
- 2026-12-28、配布物(15:41作成、`62bca3d`): ZIPの11ファイルは一覧と一致し、インストーラーから取り出した11ファイルとも一致。実行ファイルとインストーラーの署名は有効で、時刻印あり。`SDL3.dll`は元のまま(署名なし)。実行ファイルにMCUと文字のROMの内容はなく、本体ROMと一致したのはGCRの64 byteの表(BSD-3-Clauseの表示あり)だけ。画面を出さない指定で、PATHの追加を選んでインストールし、14ファイル(アンインストーラーの3ファイルを含む)、アンインストーラーの署名と時刻印、PATHの追加、スタートメニュー、別のフォルダーからの起動(版と使い方の表示)を確認。アンインストール後は、フォルダー、スタートメニュー、登録がなくなり、PATHは元の文字列と一致し、保存データ85ファイルは変わらなかった。
- 2026-12-28、Silpheedの読込みの速さ(`86981ef`のソース、Ryzen 7 7700、3:1の並び): 起動から9,700画面(161.9秒分)を窓なしで動かし、計算だけで113.1秒、画面の作成を加えて118.1秒、音の合成も加えて118.8秒(3通りを同時に実行)。余裕が最も少ないのは1,800〜2,900画面と3,600画面付近で、100画面の平均が1.05〜1.08倍。窓と音を付けた測定は、6,000画面目から3,400画面(56.7秒分)が56.7秒で、音の途切れ、捨てた音、飛ばした画像は0。音の待ち行列の最少は629 frame(約24ミリ秒)。1,800〜3,600画面の窓での測定はしていない。
- 2026-12-28、ジョイスティックと、テンキーの「.」: 窓を開かない自動試験104本のうち102本に合格。残る`app-save`と`app-disks`は、負荷の高い時に時間の条件で不合格になり、単独に近い状態で2回ずつやり直して合格。`c02c-read`は7,559,264検査(位置1〜255の計時、始め直さないこと、未接続)。BASICの`PDL`で、位置30と200が30と199、2本目が255。窓なしで、Thexderの右、上、下、ボタン0と1、Silpheedの右、上、右上、ボタン0の動作を画面で確認。「.」は、直す前に-4622で止まり、直した後はBASICで入力できた。窓では、レモンがキーへの割当てよりジョイスティックの方が良いと確認した。
- 2026-12-28、ゲームパッドのテンキーのパターンと`SDL3.dll`: `app-pad`(10検査。テンキーの斜め、画面のパターンを含む)、`app-cli`、`app-script`、`app-save`、`app-disks`、`app-state`、`app`に合格。`SDL3.dll`がないと`GAMEPAD-POLL`は-1、実行ファイルの隣に置くと1(レモンのUSBゲームパッド)。Silpheedは、テンキーの4、6、8、9の移動とCommandの発射を、窓なしでキーを送って確認した。窓でのゲームパッドの操作は、同日、レモンが使って問題なしと確認した。
- 2026-12-28 21:05の配布物(`a8a8c79`): 実行ファイルとインストーラーの署名と時刻印は有効。ZIPとインストーラーの11ファイルは一致し、起動スクリプトの一覧、F1〜F4、窓の題名を含む。
- 2026-12-28、起動した時からの窓の題名: 実行ファイル側の試験9本に合格。窓での表示は、2026-12-29に確かめた(#4158)。
- 2026-12-29、窓での確認(手元用の`build/app/apple2gs.exe`、`5837263`。保存先は試験用に分けた): 窓の題名は、出た時から「Apple IIgs Emulator」だった(#4158)。`silpheed.boot`は、ディスクの交換を含めて自動で進み、起動から約170秒でAREA 01が始まった(#4159)。System 6のFinderからSilpheedを開き、求められた時にディスク2へ替えると、タイトルとオープニングへ進んだ(#4172)。設定の写しを使い、Ctrl+F1から「ゲームパッド…」を開いて割当てを1つ変え、レモンが「保存して使う」を押すと、`settings.txt`にそのディスクの1行だけが増えた。割り当てた部分、キー、ディスクの識別値は正しく、ほかの行は変わらなかった(#4157)。`video-host`(26検査)と`video-integration`にも合格。
- 2026-12-28、途中の状態の保存と復元(#4146): 窓を開かない自動試験106本に合格。`test-app-slots`は42検査で、F1の後とF4の後のCPU、メモリー、画面、ディスクが、同じ実行、後の実行、ディスクを替えた後、交換の途中、System 6の起動中で一致した。最初の全試験は、別の比較コマンドがPCのメモリーを使い切って4本が不合格になったので採用せず、全部をやり直した。空きは2,993 op。同日、`e74af15`の実行ファイルを一覧の画面から起動し、レモンが窓で確認した。
- 2026-12-28 19:16の配布物(`7f0a28f`): 実行ファイルとインストーラーの署名と時刻印は有効。ZIPとインストーラーの11ファイルは一致し、起動スクリプトの一覧を含む。
- 2026-12-28、起動スクリプトの一覧(#4144): `test-app-pick`(13検査)と、実行ファイル側のほかの7本に合格。`app-disks`は並列の実行で1回不合格になり、単独では2回とも合格。空きは3,362 op。画面は隠したまま試験した。同日、レモンが一覧から起動し、窓で確認した。
- 2026-12-28、使わないSigma付属の語の削除: 実行ファイル側の試験7本に合格(`app`は`run-player.ps1`と一致)。空きは2,050 opから3,690 op。この変更を含む`e74af15`を、同日レモンが窓で確認した。
- 2026-12-28、設定の整理(#4129)とCtrl+F2(#3883): 窓を開かない自動試験104本に合格。その後に、短すぎる設定ファイルの扱いを1行直し、実行ファイル側の7本とキーの試験を再実行して合格。窓なしのSystem 6で、Ctrl+F2からControl Panelを開き、Display のTypeを変えて保存し、`settings.txt`ができることを確認した。BASICでもCtrl+F2で開いた。同日、レモンが窓で確認して問題なしと回答し、変えたIIgsの設定が`settings.txt`に保存されていた。窓でのゲームパッドの割当ての保存は、2026-12-29に確かめた(#4157)。macOSは#3881で確かめる。
- 2026-12-28、3:1の並び(`--interleave3`): 窓を開かない自動試験102本に合格(実行ファイル側の`app-pad`、`app-save`、`app-disks`、`app-state`、`app`と、媒体を指定した`floppy35-media`を含む)。別に`app-cli`(137検査)と`app-script`(160検査)にも合格。Silpheed(AREA 01の開始)、Thexder(デモ)を3:1、Arkanoid II(デモ)を2:1で、窓なしの画面で確認した。3:1のディスクへゲストが書き込んで保存する動作(#4153)と、窓での動作(#4159)は、2026-12-29に確かめた。
- `test-player-persistence`: 全95本の1つ目の項目と同じ内容で合格。
- ジョイスティック: 実ROMのBASICで、何もつないでいない時の`PDL(0)`が255になる(両方のCPUコア)。
- 消音と音源のタイマー(#3124): TetrisとArkanoid IIを窓なしで約133秒分と160秒分、同じ操作で、音の合成あり、なし、約1.6秒ごとの切替えの3通りで動かした。音源の割込みの回数(1,279回と1,235回)、変化した時刻の列、CPUの状態、全メモリーがすべて一致した。`--no-sound`と早送りは、この合成の切替えを使う。
- 実ディスクでの比較: 単体の実行ファイルと`run-player.ps1`で、CPUの状態、画面、PRAM、各ディスクが一致。`$C01E`の修正前の版で行った。

- 2026-12-29、LinuxとmacOS(`1de4ffd`、`scripts/build-app.py`で作成): Ubuntu 26.04.1(i7-8700K、GNOMEのWayland)では、System 6の起動、色と文字、マウス、文字入力、ディスクの入替え、保存、`--resume`、Marioの操作が動いた。キーとマウスは、窓だけに送って試したもの。macOS 27.2.1(M5)では、作成、`--help`、`input-keyboard`(3130検査)、`video-host-smoke`(26検査)、窓でのMarioとコピーの自動の操作が動いた。macOSで作った実行ファイルは`codesign -v`に合格しない。ターミナルからは起動できる。速度は[PLAYER_SPEED.md](PLAYER_SPEED.md)。
- 2026-12-31、0.1.0の配布物。Windowsの2つ、macOSのpkg、Linuxのdebを、GitHubのリリースの下書きに載せた。手で載せたWindowsの2つとpkgは、載せた後の内容が元と一致した。
  - Windows(00:20作成): 実行ファイルとインストーラーの署名と時刻印は有効。ZIPは11ファイルで、実行ファイルは署名したものと同じ。インストールとアンインストールは、レモンが確認した。
  - macOS(00:13作成): pkgの署名と公証は有効で、Gatekeeperの判定は`accepted`。取り出したものが起動し、版は0.1.0。ZIPの中のSigmaの署名も有効。
  - Linux: CI(Ubuntu 26.04)でdebを作り、インストールして、版と使い方の表示を確かめた。
- 2026-12-31、スクリプトの作り直し: 組み立てたソースと、`fast.fs`の生成部分は、以前のものと同じ(違いは、生成元の名前を書いた2行だけ)。Windowsで`tests/test.py`の100本に合格。その後の名前と分担の変更では、関係する試験だけを動かし、合格した。

### 確認していないこと

- 0.1.0のWindowsの配布物を、インストールした後の窓での動作(#4432)
- 0.1.0のmacOSのpkgのインストールと、窓、音、キーの動作(#4431)
- Windows 11以外のWindowsでの動作。確認は省略
- Tetrisのディスクから直接起動した時の停止が、実機でも起きるか(原因は[HANDOFF.md](HANDOFF.md))。確認は省略
- 他の処理を止めた状態での速度([PLAYER_SPEED.md](PLAYER_SPEED.md))。確認は省略
- 実機との直接の比較。確認は省略。資料と、MAMEなどの参照実装との照合で確かめた

以下は段階ごとの記録。「未検証」などの記述は、それぞれの時点のもの。

## P0：2026-12-18

担当ロク。サブ担当の成果物をメインで再実行した。結果はエミュレータの起動確認ではない。

| 対象 | 実行と結果 | 制限 |
| --- | --- | --- |
| 資産調査 | `./tests/inspect-assets.ps1` 成功。ROM 01の指紋、媒体の2IMG範囲とProDOSディレクトリを再取得 | OS版・全ファイル整合性・起動は未検証 |
| 公開API | `python3 tests/test.py p0`、capabilities/tasksとも終了0 | 描画/PCMは語登録のみ。実画面/実再生/実聴は、その後エミュレータで確かめた |
| タスク | コピー受渡し、独立期待値、旧世代排除、成功/取消し/失敗回収に合格 | 全プロファイル・負荷・混合待機は未検証 |
| タスク費用 | 16:31:37 JSTの再実行：20回×64 KiB、同期27443 µs、タスク150689 µs | installed Sigma 0.15.3、最適化方式は当時の版が残っていないため確認できない。CPU性能の根拠にはしない |
| CPU資料表 | 全256 opcodeの重複/連続性、試験ID、BRA/BRL/STA[d]の採用値を確認 | 命令実行試験ではない |

環境とバイナリ指紋は [SIGMA_VALIDATION.md](SIGMA_VALIDATION.md)、ROM・媒体指紋は [ASSET_VALIDATION.md](ASSET_VALIDATION.md) を参照する。ローカルの取得データや資料PDFはGit除外の `tmp/` に置き、ROMや媒体自体は配布しない。

## P1以降

2026-12-18、メインで最適化済みSigmaを使って再実行した。バイナリSHA256は `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。ビルド条件は [SIGMA_RELEASE_VALIDATION.md](SIGMA_RELEASE_VALIDATION.md) に記録。

| 試験 | 結果 | 確認範囲 |
| --- | --- | --- |
| `tests/test.py bus` | 35 checks PASS | RAM/ROM/I/O/alias、境界、抽象時間、イベント。同時刻はslot順 |
| `tests/test.py cpu` semantics | 4211 assertions PASS | 代表状態・境界、RESET保持、IRQ系、全256 opcodeのE/native M/X各組smoke |
| 同 arithmetic | 1168576 assertions PASS | 8bit ADC/SBC全入力、有効BCD全入力を独立整数oracleと照合 |
| `tests/cpu/external.ps1`(今は`tests/test.py cpu-vectors`に含む) | 120 cases PASS | SingleStepTests/65816の固定revision、6ファイル各20件。16bit/無効BCD代表を含むstate・指定メモリ照合 |
| `tests/test.py cpu-decimal` | 40000 cases PASS | 2026-12-29。即値のADC/SBC。8/16bit、二進/十進、無効なBCDの桁を含む。A・P・PCを照合 |
| 命令テーブル | 全256件一致 | 実装の基本cycle値と資料対応CSVを比較 |
| `tests/measure-cpu.ps1` | 各5試行が下限通過 | メイン再実行の中央値NOP3.462M、RAM算術・分岐3.232M論理cycle/秒。詳細はCPU_PERFORMANCE参照 |
| `tests/test.py phase-clock` | 34 checks PASS | 注入値による純粋な位相・占有区間モデル。実機値の検証ではない |
| `tests/test.py compat-clock` | 52 checks PASS | 互換時計、refresh要求/slow境界/伸長、event・写像・データ維持。結合後の既存CPU・bus・外部120件も再実行PASS |
| `tests/measure-compat-cpu.ps1` | 期待状態・指紋検査成功、各5試行 | メイン中央値ROM NOP2.932M、RAM算術2.697M論理cycles/s。モデル仮想時間比1.024/1.035。余裕と判定対象をCOMPAT_CPU_PERFORMANCEに記録 |
| 高速化後の同条件測定 | 全3負荷×5試行が固定280万を通過 | 中央値ROM NOP4.913M、RAM算術3.636M、旧版再測定2.994M/2.738M。native16も3.157M→3.953M |
| CPU/時計最適化回帰 | 1310767 / 262965検査成功 | raw状態、全decode flags、時計境界・custom hook・例外制約を検証 |
| `scripts/test-optimization.ps1`(2026-12-30に削除) | 36592行が旧版と一致 | 別プロセス・別source。16 MiB最終RAM指紋も一致。全中間メモリの完全比較ではない |

旧外部120件は最終状態と指定メモリの照合。後続の `test-cpu-cycles.ps1`(今は`tests/test.py cpu-vectors`に含む)では固定20ファイル400件で状態・指定メモリ・総cycle・有効転送位置を比較し、すべて一致した。trace28検査とWDC由来の手製期待列15群も成功した。既存CPU・bus・時計回帰を再実行し成功。emulationの強制bitは初期状態へCPU-NORMALIZEを適用し、期待値は変えない。比較範囲と限界は [CPU_CYCLE_VALIDATION.md](CPU_CYCLE_VALIDATION.md) に記録。

転送位置改善後の互換時計結合・trace off測定は各5試行。中央値RAM NOP4.796M、ROM NOP4.828M、RAM算術3.528M logical cycles/s、各最小4.779M、4.734M、3.394Mで固定280万を維持した。高速化の旧版比較は `-Candidate tmp/3150-baseline-ec315b3` で再現確認した。新たに修正した転送位置を旧版の誤った時刻へ合わせる比較には使わない。

P1時点では、全命令・全入力・全bus時系列の正しさ、実機相当の詳細タイミング、命令途中ABORT、MMU、ROM/OS起動、映像、DOC音声、実操作、継続動作、状態復元、配布試験が未検証または未実装だった。P1全体の完了とは扱わない。後続の実装範囲は次節に記録する。

## P2 MMUと初期ROM診断：2026-12-18

MMU547、shadow395149、バス拡張99、ROM診断器26検査が成功した。既存bus/CPU/算術/時計試験と外部400ケースも成功。MMU有効時は算術中央値2.395Mから2.980M logical cycles/sへ改善し、最小2.867Mで固定280万を維持。MMUを有効にしない従来経路も再測定し算術中央値3.293M、最小3.045Mで通過した。単体合格をROM/OS統合等速の証明とはしない。[MMU.md](MMU.md) に根拠・未対応・再実行方法を記録。

選定ROM01を読み取り専用でロードし22命令を実行後、FF:9F88の命令から00:C015をreadした際にfloating bus未接続で停止した。診断結果は [ROM_DIAGNOSTIC.md](ROM_DIAGNOSTIC.md)。Monitor/BASIC・OS起動、実画面、入力、実聴、継続動作は未検証。途中ABORTはレモンの選択1によりROM起動後へ延期し、初期外部入力はinactive。

## P2表示・status訂正：2026-12-18

上のC015停止はIIe方式の下位7bit処理を残した誤りによるものと判明し、第2版p74に従い0/80へ訂正した。MMU独立期待値も原書から訂正し566検査成功、floating providerを呼ばないことを確認した。旧説明を実機仕様として維持しない。

renderer323076、走査50958、更新順181、cache7311592、static2915044、Sigma表示26、実renderer→window結合10検査が成功。合成画像のframebufferも目視した。既存CPU/bus/clock/MMU/shadow/外部400件を再実行成功。headless走査結合は算術中央値2.862M・最小2.831M、モデル仮想時間比の最小1.087で固定基準を通過。静止画主体の結果であり、window送信・音声・OSの総合等速ではない。詳細 [VIDEO.md](VIDEO.md)。

ROM再実行は42命令後FF:B697→C039 writeでSCC未接続停止。SCC参照モデルは独立12924検査成功だがloader/ROMへ未接続、Zilog原本のreset/variantは外部アクセス許可待ち。ROM起動、SHR、MouseText実字形、入力・音声・OS操作、継続動作は未検証または未実装。


## P2 SCC制御・IRQ接続：2026-12-23

Zilog UM010901-0601の公開複製とreset表・IP/IUSを照合し、reset mask、ACKでのIP保持、software-IACK A/Bのstrict境界を訂正した。SCC15765、機体接続36、MMU566、ROM診断器26、表示更新順181、bus trace28検査成功。固定revisionのCPU独立400ケースは状態・指定RAM・総cycle・有効転送位置の不一致0。同一の最適化済みSigma SHA256 `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82` を使用した。

ROMは159命令まで進み、FF:B66AからE1:C033へのRTC writeで停止した。570 cycles、4392 ticks、IRQ/NMI/ABORT=0、入力指紋は実行前後一致。Monitor/BASIC・OS起動には至っていない。新しい性能測定はこの機能変更の受入に含めず、以前の速度値をSCC接続後の測定値とは説明しない。詳細は [SCC.md](SCC.md)、[ROM_DIAGNOSTIC.md](ROM_DIAGNOSTIC.md)。


## RTC時刻注入・byte通信：2026-12-23

`src/clock.fs`を明示ロードして`tests/clock.fs`の2987検査が成功。全256byte PRAMの基本/拡張alias、WP、秒byte、有理数秒境界、32bit wrap、転送完了時点のdataと残経過時間、reset時の時刻/PRAM保持、busy/方向/command例外、MMUとvideoのC034 border共存を検証した。通常ROMへの接続は初期日時方針を3573で決定した後に行うため、この試験をRTC接続後のROM起動結果とは扱わない。API・再現手順は [RTC.md](RTC.md)。


## RTC通常ROM接続：2026-12-23

PCローカル日時の一度限りの注入を既定とし、RTCを通常ROM診断へ接続した。日時変換18、RTC2987、機体43、診断器39検査成功。通常実行と固定秒指定2回で、ROM43376命令後のFF:8504→E1:C026 read停止を確認した。固定秒反復ではCPU状態・RTC記録が一致。137068 cycles、873878 ticks、IRQ/NMI/ABORT=0、RTC転送8704件。入力指紋も一致。P4のPRAMファイル永続化はこの機能試験へ含めない。次はADBのprotocolと入力・IRQを実装する。


## ADB GLU・switch入力：2026-12-23

ADB7937、機体43、診断器48検査成功。全mode/config保持、64full/IE条件、status→data ack、非I/O時イベントIRQ、keyboard通知/strobe/held分離、resetと外部SW保持、reserved/未知firmware strict、queueイベント取消し、SCC同時要求を検証。ROMは初期synch07と4parameterを通過し109799命令後のE1:C046 readで停止した。MCU依存commandと実操作の受入をこの結果へ含めない。APIは [ADB.md](ADB.md)。


## board/VGC IRQ・SRQと状態要求診断：2026-12-23

IRQ98、ADB8066、RTC2987、機体43、診断器48、日時変換18、SCC15765、MMU566、表示更新順181検査成功。IRQの時刻境界・full/IE・source保持・片側clear・event取消しを独立fixtureで照合し、SRQの全16address set/clearと他bit保持を検証した。

固定秒での2回はCPU/RTC/ADB/IRQ記録が一致。通常PC日時でも109909命令後にADB command09→MCU RAM0051の生成規則不足で-4601停止した。303836 cycles、3207995 ticks。board pending08はIEoffでも立ち、global IRQは0。空RTC/ADB traceと固定0秒指定も正常終了した。実際のMCU状態を0で埋めず、3589でfirmware実行モデルまたはHLE仕様確立の進め方を決める。性能の再測定やOS起動の実操作は今回の機能試験へ含めない。
