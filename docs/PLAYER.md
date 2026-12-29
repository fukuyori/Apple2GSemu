> このページは開発用の`run-player.ps1`の説明です。普段の使い方は[利用の手引き](USER_GUIDE.md)、単体の実行ファイルは[APP.md](APP.md)を見てください。先頭の12月24日の節は、当時の記録です。

## 2026-12-24 19:27 更新（この項目を優先）

レモンの選択1により、native入力の未送信移動集約とTalk0受動観測を実装した。既存ENQUEUEは非集約のまま、native既定は集約、`-ExactMouseMotion`で従来方式を選べる。wire独立96,235検査、方式切替・復元237検査、関連17本回帰が成功。合成1,000移動＋押下・解放はpacket 1,002→19、最大queue 128→4、button別移動合計とedge順序一致。実画面の操作感の改善率には転用しない。

新準備先は`build/os-file-acceptance-1d458a21ff9a4c1d87114e308656ea36/`。Prepare/CopyTeachコンパイル・先行コピーなしSaveText拒否を確認した。窓はまだ開いていない。次は目的・操作・時間を説明して開始指示を受け、反応をレモンが判断する。操作できる場合だけTeachコピーへ進む。各段階上限15分、操作が難しければ中断してログを調べる。過去contextは証跡として保持し、再起動に使わない。コミット・プッシュは行っていない。

以下は各時点の記録。選択待ち・旧contextの案内はこの更新で置き換える。

# 有限区間で動かす主ループ

2026-12-24、3108、3765〜3768。CPU実行の間に入力・描画・終了要求を処理する。coreは`src/player.fs`、native接続は`src/player-native.fs`、実行は`scripts/run-player.ps1`。ロードや既定実行だけではROMもwindowも起動しない。

## 実行

PowerShellでrepo rootから実行する。Sigmaは既存の専用binaryを使用する。

```powershell
# 私有snapshotの定義compileと合成PowerShell構文を検査する。
pwsh -NoProfile -File scripts/run-player.ps1 -PrepareOnly

# 実ROMを短い有限区間だけ動かす。window無し。
pwsh -NoProfile -File scripts/run-player.ps1 -Headless `
  -MaxSlices 10 -SliceSize 1000 -WaitMilliseconds 0 -TimeoutSeconds 30

# 起動直後から窓を表示する。窓を閉じると終了する。
pwsh -NoProfile -File scripts/run-player.ps1 -RunWindow `
  -StorageImage 'disks/System Software 6.0.1 Harddisk (1989)(Apple).zip' `
  -Pram 'build/pram-probe-3635/PRAM-ROM01-tool-verified-20261223.bin' `
  -TimeoutSeconds 120
```

`RunWindow`、`Headless`、`PrepareOnly`は併用しない。既定は準備のみ。媒体を使う場合はStorageImageとPramを両方指定する。ROM/MCUは既存の選定済み画像を照合する。媒体は新しい私有copyとRAM COWへ載せ、正常終了時に媒体とPRAMを同じ世代へ自動保存し、次回に引き継ぐ。元ZIP・PRAM・既存exportは上書きしない。既定保存先はGit除外済みの`data/player-state/`、変更は`-StateDirectory`、保存先を使わない診断は`-NoPersistence`。詳細は[PERSISTENCE.md](PERSISTENCE.md)。

3799で操作遅延が報告されたため、OSファイル試験controllerは`WaitMilliseconds=0`で再準備した。通常playerの既定は1のまま。[待機の実測と比較](PLAYER_LATENCY.md)参照。runnerは100000 opportunitiesごととcleanup前に、入力・描画・待機の累計時間とFIFO件数を`PLAYER-OBSERVE`へ記録する。timeoutでも専用process終了後にstdout/stderrを保持する。観測はゲスト時刻や入力を追加しない。

### 文字の形

`roms/344s0047.bin`があれば、その字形で文字を表示する。別の場所にある時は`-CharacterRom`で指定する。既定の場所にない時は、代用のフォントで動く。[描画の説明](VIDEO_RENDERER.md)を参照。

### 5.25インチ媒体の明示接続

`-Floppy525Image`で140KBのDOS順イメージ(`.dsk`、`.do`)をスロット6のドライブ1へ接続する。`-Pram`が必須で、`-StorageImage`は省略できる。[5.25インチディスク](FLOPPY525.md#プレイヤー)を参照。

### 3.5インチ媒体の明示接続

`-Floppy35Image`で標準800KBのProDOS順2MGまたは1画像入りZIPをunit1へ接続する。StorageImageとPramを併用し、既定のblock起動を維持する。3.5媒体だけからの起動を選ぶ引数ではない。指定しなければ従来の未接続構成と保存キーを使う。

```powershell
pwsh -NoProfile -File scripts/run-player.ps1 -Headless `
  -StorageImage 'disks/System Software 6.0.1 Harddisk (1989)(Apple).zip' `
  -Pram '<256byte PRAMのパス>' `
  -Floppy35Image 'disks/Apple II GS [TOSEC]/Apple IIGS - Applications (TOSEC-v2011-03-25_CM)/DiscQuest v1.2 (1993)(Sequential Systems).zip' `
  -StateDirectory build/my-player35-state -MaxSlices 2 -SliceSize 1000 -WaitMilliseconds 0
```

実行前に全source/helperを私有snapshotへ固定する。3.5媒体は全archive backupとCRC検査を行い、展開copyをread-onlyにする。実行時heapは既存Sigmaの`-m256M`（3.5無しは従来の128M）で、Sigmaは再buildしない。正常終了時はSmartPort転送をdrainし、3.5のgateを同期して閉じてから別保存する。3.5の不正sectorやclose/終了errorも保存世代の公開を止める。

`src/player-floppy35.fs`はファイルの所有とclose、全dirty trackのraw退避、hook所有権付き切断を扱う。取得できたrawは私有workの`floppy35-raw/`に残す。VMを強制終了したtimeoutではRAM内overlayを取り出せないため、前の保存世代の保持までを保証する。正常な変更も、元への復元も、次の保存判定に含める。[媒体とIWMの契約](FLOPPY35.md)を参照。

3791〜3794の検証は、媒体ライフサイクル586、新旧state helper102/51、従来保存統合21検査が成功。`build/player-persistence-native-da65c67820d64c51a1a0770cca3004c0/result.json`は**headless**の2回実行で、generation `a0f27d0878554a4ba473cb496e69bbed`の3payloadを2回目が読み、`90528443c2824bb5ba6265d6d8fb4886`へ保存した。原本/全backup/入力/私有snapshotを保持し、通常のdata保存先は使っていない。

`build/player-b9e21dd5cab8481796411e0047f7eda8/result.json`では、3.5接続付き100万steps、主/secondary/cleanup/detachと3.5save/quiesce/raw/endのerror0、入力指紋一致を確認した。IWM access983、read shift278119bit、SmartPort read16/write0。OS上でファイルを変更する操作の証拠ではない。

3795は`test-player-persistence-native.ps1 -RunWindow -Floppy35Image ...`で2窓を順に開き、各窓を利用者がtitle click・約5秒後closeして、正常終了と3payloadの再開を検証する。既定実行はprepare-only、`-Headless`は上記の短い2回実行。実画面試験は説明と開始指示を受けてから行う。

2026-12-24 15:53、3795も成功した。証跡は`build/player-persistence-native-59716a3a34bf4b45bbc15a886eead6ea/result.json`。2回ともreason1の正常close、420000/452000steps、主/secondary/cleanup/detachと3.5save/quiesce/raw/endのerror0。A=`a881c91af0d34c6faa0b69321671a32e`を2回目が3payloadとも読み、B=`42591bf0e92a472c901a4fba8d87a968`へ保存した。Aと元入力・全backup・私有snapshotを保持し、owned PID53220/44764の終了、通常data/player-state無しを確認した。OS上でのファイル変更は3119で扱う。

最初の試験は手動close前に60秒の期限で終了した。`build/player-persistence-native-1becfbf69f5343ffae509acd47a9cb16/failure.json`を保持し、成功とは区別する。初回も入力hash/3.5source・backup・private一致、owned PID21256終了、公開pointer0、3.5export0byteを確認した。レモンの報告を受けて120秒で再開し上記に成功したため、controllerの既定期限も120秒へ揃えた。これは操作時間を確保する上限であり、固定の起動待機ではない。

通常RTCはPCローカル日時を起動時に一度取得し、以後は仮想tickで進む。`-RtcSeconds`は再現試験用の固定値。起動・進捗表示は診断用のホスト出力であり、ゲストへ文字を注入しない。

`MaxSlices`は1〜1000000、`SliceSize`は1〜10000、`WaitMilliseconds`は0〜1000。slice間にだけ有限待機する。最終sliceや終了時に余分な待機をしない。外側processの期限は最大900秒。これらは処理量・待機時間の上限であり、等速性能の判定値ではない。

## 起動・表示・入力

機体・MCU・RTC・任意媒体・videoを設定し、CPU reset後すぐにnative windowを表示する。旧GUI試験の固定30M命令の事前実行は行わない。表示開始までの待機とOS起動完了は別の観測として扱う。

入力は既存のKEY-EVENT/host poll→FIFO→仮想ADB→実MCU→OSの経路を使う。背圧時には入力を捨てず、CPU区間へ戻って次sliceで再試行する。左右GUIはCommand、左右AltはOption。guest向けのキーを終了用に横取りせず、窓のclose要求で終了する。

画像はguest frame番号が変化したときに提出し、前回提出bufferの再利用前にだけ有限paint待機する。最小化中は画像提出を省き、CPU・入力・close監視を継続する。待機中に最小化/closeへ変わってtimeoutした場合も、pending bufferを保持して次sliceへ返す。通常表示中のtimeoutはerrorとして記録する。最小化は終了扱いにしない。既存のSigma singleton windowがある場合は開始を拒否する。PID/handle所有を公開Forth APIで取得したという意味ではなく、専用processと既存window/READYの拒否による所有範囲である。

## core API

`src/apple2gs.fs`、`src/mcu.fs`の後、GS vocabularyで`src/player.fs`を明示includeする。native接続も一度だけ明示includeする。core loaderには自動追加しない。

| API | 契約 |
| --- | --- |
| `GS-PLAYER-RESET ( -- )` | runtimeのcounter・終了理由・errorを初期化。RAM・時計・MCU・媒体・hookを初期化しない |
| `GS-PLAYER-ATTACH / DETACH` | access classifierへ観測hookを接続/解除し、以前のclassifierへ委譲する。解除時のchain違反は-4870 |
| `GS-PLAYER-SLICE ( opportunities -- reason )` | 最大10000機会の有限処理。入力、CPU/WAI/reset、描画、close確認 |
| `GS-PLAYER-RUN ( slices -- reason )` | 最大1000000slice。SLICE-SIZE/WAIT-MSを副作用前に検査 |
| `GS-PLAYER-STOP! ( -- )` | 終了要求。次のslice境界で処理する |
| `GS-PLAYER-CAPTURE ( -- )` | CPU・I/O試行・IRQ・時刻を16cell snapshotへ記録 |
| `GS-PLAYER-NATIVE-START / END` | 所有windowを開閉し、既存入力/表示hookをbind/復元する |

理由は0=有限予算終了、1=close/停止要求、2=CPU STP、3=例外。terminal状態で再度RUN/SLICEを呼んでも処理は再開せず、同じ理由を返す。再開は明示RESETから行う。実行callbackからの再入は-4870。通常状態でCPUが進まない場合は-4871。

WAIは停止理由にせず、IRQ/NMI/ABORTが来るまで1回の内部clockを進める。masked IRQによるWAI解除はopcode実行と数えない。reset保持・解除もCPU step数へ加算せず、機会数へ別集計する。resetとSTPが重なった場合は、pending resetを先に処理する。[本体reset契約](HOST_RESET_DESIGN.md)も適用する。

保存前の`GS-PLAYER-DRAIN-STORAGE ( -- )`はCPU命令を再開せず仮想時計とeventを進め、受付済み転送の完了を最大64内部clock機会で待つ。完了しない場合やstorage errorは-4890にする。PLAYERのstep/機会counterも増やさない。CPU STPやerror終了では正常世代を更新しない。

INPUT-XT/PRESENT-XTは`( -- )`、CLOSE-XTは`( -- requested? )`、WAIT-XTは`( ms -- )`、BOUNDARY-XTは`( -- runnable? )`。inputはslice冒頭、presentは末尾。callbackは主VM上で実行する。主errorと追加の描画error、native終了error、observer解除errorを別に記録する。

### 速い経路で動かすslice

`GS-PLAYER-FAST-TICKS`(初期値0)に14M tick数を入れると、1 sliceはその時間だけ[高速な65C816コア](FAST_CPU.md)で進む。sliceの機会数の引数は使わない。境界確認、入力、描画、終了要求の順は変わらない。境界確認がFALSEを返し、時刻も進まない時は、そのsliceを終える。runnerでは`-FastTicks`、比較用に従来のコアで同じ区間を動かす時は`-ReferenceCore`を指定する。

runnerの既定は、`-RunWindow`では238944(1画面)、窓なしでは0。窓で従来の動作に戻す時は`-FastTicks 0`を指定する。sliceの終わりは、指定した時間の倍数にそろえる。

### 音声と時間合わせ

2026-12-25。高速経路で窓を開くと、[DOCの合成](DOC.md)とスピーカーの音をSigmaのPCMへ送る。26,320Hz、16bit、mono。約0.1秒の無音を先に入れ、待ち行列が2,800 frameを超える間は次の画面へ進まない。これで実時間に合う。`-NoSound`を付けた時や音声を開けない時は、PCの時計で合わせる。0.1秒を超えて遅れた時は、追いつこうとせずそこから合わせ直す。音声が途中で失敗した時、または待ち行列が250ミリ秒動かない時は、音声だけを止めて時計へ切り替える。

高速経路では、窓が前の画像をまだ描いていなければその画像を飛ばす。従来経路は、これまでどおり最大250ミリ秒待って-4761で止まる。待ち時間が残ったsliceでは`GS-PLAYER-IDLE-XT ( -- )`を1回呼ぶ。runnerはここに3.5インチのtrackの先読みを登録する。

音量は、MAMEが示すApple IIgsの測定値の曲線で扱い、最高有効の声を3倍にする。`-StraightSound`を付けると、2026-12-26より前の直線で1倍の音になる。違いは[DOC.md](DOC.md)を参照。

結果の`sound`は、使った音量の扱い(`levels`、`straight`か`measured`)、error、音切れの回数、捨てたframe数、最大振幅、時計の合わせ直し回数、待ち行列の最小(`queuedMinimum`、書込み直前)と最大(`queuedMaximum`、書込み直後)。単位はframeで、26,320が1秒。一度も送っていなければnull。最小が0に近いほど音切れに近く、最大が大きいほど音が遅れている。F9で音を止めて再開しても、実行全体の値を残す。`display`は、飛ばした画像の数と最長の停止時間。`scripts/test.py player-pace`は、標本値、2種類の時間合わせ、音声が失敗した時の切替え、待ち行列の記録、閉じる処理の再試行を、窓なしで検査する。

Sigmaが一度に受け取らなかったframeは、保持せずに捨てて数える。後から送ると音の遅れが増えるため。音声を閉じる処理は、失敗すると最大3回まで試す。1回の待ちは最大1秒。それでも失敗した時だけerrorに残し、先に別のerrorがあればそちらを残す。

## 診断と保全

私有workは`build/player-<id>/`。元sourceと私有snapshotの前後指紋、controller-process.json、result/failure、diagnostic/report.json、stdout、frame、PLAYER-SNAPSHOTを保持する。中断時は記録PID・実行ファイル・生成program引数を照合して専用子だけを終了する。native試験の排他名は`Local\Apple2gsGuiAcceptance`。

snapshotの順序はcurrent24bitPC、命令開始PC、opcode、最後のaccess試行address、writing、IRQ、NMI、ABORT、cycles、ticks、next-event、WAI、STP、reason、error、opportunities。停止時のI/O診断にはATTACHしたclassifier observerを使い、device readによるackを発生させない。

## 検証

- 合成1195検査：`build/player-e18dc3b267f04a419329cb59bd00a1a4/result.json`。WAIのmasked/unmasked IRQ・NMI、STP、reset優先、close、例外snapshot、hook例外、主error保持、数値境界、chain、RAM/PRAM/COW保持、再入拒否が成功。
- 選定媒体付き1000000 CPU steps：`build/player-fe410afeef0347cdab774c681fa7274a/result.json`。主error/secondary/cleanup/detachは0、元入力・snapshot指紋一致。この試験のRTCは固定3880865506。
- 通常RTCの10000 CPU steps：`build/player-37830d1b2c5a4df7b306c1d5f21369a9/result.json`。同じerror/指紋条件で成功。
- 3768の実画面受入：レモンの開始指示後、0ecf692で実行して成功。専用Sigmaの開始記録から約0.262秒でwindowを観測し、約5.927秒の最小化中にprocess CPU時間が3.719秒増加、同じhandleのwindowへ復帰した。close理由1、主/secondary/cleanup/detach error0、1812000 CPU steps、媒体READ113/WRITE0。入力・私有snapshot・媒体base/exportの指紋一致、stderr空、専用process終了を確認。証跡`build/player-5dfbed064cf44970bf24d02a92e29098/native-acceptance.json`と`native-observations.json`。観測は所有PID/classを照合する読取り専用Win32 APIとprocess CPU時間で、入力注入は使っていない。今回の最終PNGはSystem 6.0.1のWelcome表示であり、desktop到達の判定には使わない。

```powershell
pwsh -NoProfile -File scripts/test-player.ps1
```
