# 参照資料と確認範囲

## 取り込んだものと許諾(2026-12-26)

| 元 | 使った所 | 許諾の表示 |
|---|---|---|
| Apple2e(同じ作者) | `src/video.fs`、`src/video-scanner.fs` | `licenses/apple2e-MIT.txt` |
| a2rs | `src/font.fs`の字形、`src/video.fs`、`src/video-scanner.fs` | `licenses/a2rs-MIT.txt` |
| MAME `es5503.cpp` | `src/doc.fs`の音量の表 | `licenses/mame-es5503-BSD-3-Clause.txt` |
| MAME `flopimg.cpp` | GCRの64 byteの表 | `licenses/mame-gcr-BSD-3-Clause.txt` |
| Forth Sigma | 実行ファイルに含まれる実行部分 | 配布物の`licenses/FORTH-Sigma-*` |
| SDL 3(zlib License) | 配布物の`SDL3.dll`。変更していない。ゲームパッドの読取り | 配布物の`licenses/SDL3-LICENSE.txt` |

MAMEのそのほかの部分は、動作の照合に使っただけで移植していない。KEGS(GPLv3)も動作の照合だけに使い、コードは取り込んでいない。

以下は開発中に確認した資料の記録。

確認日：2026-12-18（SCCは2026-12-23追記）。計画書の `[L番号]` と `[W番号]` は本書に対応する。

## ローカル実装

### L1：Forth Sigmaのグラフィックスとサウンド

- 対象：`D:\home\source\zig\forthz`、`VERSION` は0.15.3。
- `docs/GRAPHICS_AND_SOUND.md`：英語版を正として、SHOW、GFX-INDEXED、GFX-RGB、PCM streamsを確認。
- `docs/GRAPHICS_AND_SOUND.ja.md`、`docs/GRAPHICS_MODES.ja.md`、`README.ja.md`も参照。
- `src/core/words_graphics.zig`、`src/graphics/game.fs`で関連語の登録・呼出しを確認。
- 重要：GFX-RGBはRGB32バッファを受け取る。SHOWは非同期。PCMは部分書き込み・期限付き待機を持つ。APIの存在確認であり、IIgs負荷での性能測定ではない。

### L2：Forth Sigmaのタスク

- `docs/EXTENSION.md` 第7節を公開契約の基準とする。
- `src/core/task_permissions.zig`、`src/core/task_transfer.zig`、`tests/task/task-map-worker.fs`を参照。
- `docs/TASK_CONTROL_USAGE_CONDITIONS.md`は過去の利用条件・提案資料であり、現在の公開APIと受け入れ結果の代用にしない。
- 確認：隔離VM、コピー受渡し、ワーカー数・プロファイル上限、許可語、TASK-WAIT-MANYの対象とPCMの別扱い。
- 具体的な利用候補が許可検査を通るか、転送込みで有利かは未実行。

### L3：既存Apple IIe

- 対象：`D:\home\source\forth\apple2e`。
- `src/cpu/{cpu,bus}.fs`、`src/{memory,machine,video,audio,files,player,apple2e}.fs`。
- `README.md`、`docs/{SPECIFICATION,VALIDATION,PROGRESS,SOURCES}.md`、`scripts/build-release.ps1`。
- 検証記録は過去の記録として読んだ。今回テストを再実行していない。

## Web資料

### W1：Apple IIgs Hardware Reference

- Apple著。初版と第2版の区別が必要。
- [本文のテキスト化された写し](https://manualzz.com/doc/20418019/apple-ii-series-hardware-reference-manual)。章構成、メモリ・表示・音源等の調査に使用。
- [Apple2.gsの資料索引](https://apple2.gs/library/)に1989年第2版の書誌情報・配布先がある。
- [AppleLogicのPDF](https://www.applelogic.org/files/GSHARDWAREREF.pdf)は検索で概要を確認したが、今回のWebツールではPDF本文を開けなかった。第2版PDFの配布先も取得に失敗した。
- 従って、レジスター値やタイミングの全表を照合済みとはしない。実装前に判読可能な版と訂正資料で節単位に確認する。OCRの数値を無検査で使わない。

### W2：Apple Technical Note #26 — ROM Revision Summary

- [Apple資料の保存版](https://apple2.gs/technotes/tn-iigs-026/)。本文を確認。
- ROM 01／03で機種構成・ファームウェアの差を扱う根拠。対象ROMの選定と機種別試験に使う。

### W3：Apple Technical Note #30 — Hardware Reference Updates

- [Apple資料の保存版](https://apple2.gs/technotes/tn-iigs-030/)。本文を確認。
- 初版と第2版を区別した訂正。State register、IWM等について、元のマニュアルと併読する。

### W4：Super Hi-Res Graphics

- [CiderPress IIの形式資料](https://ciderpress2.com/formatdoc/SuperHiRes-notes.html)。Hardware Detailsを確認。
- 画面配置、SCB、RGB444、320／640の色選択、fill、走査中のパレット変更の設計に使用する二次資料。回路の全タイミングやバス競合を保証する資料ではない。

### W5：Apple Technical Note #11 — Ensoniq DOC Swap-Mode Anomaly

- [Apple資料の保存版](https://apple2.gs/technotes/tn-iigs-011/)。本文を確認。
- swap modeの特性・注意点を音源検証に含める根拠。

### W6：Apple Technical Note #23 — Toolbox Use of DOC RAM

- [Apple資料の保存版](https://apple2.gs/technotes/tn-iigs-023/)。本文を確認。
- 無音のオシレーターによるタイマーとIRQの利用を確認。可聴PCMだけを再現しても十分とはしない根拠。

### W7：WDC W65C816S Datasheet

- [WDC公式PDF](https://www.westerndesigncenter.com/wdc/documentation/w65c816s.pdf)、2024-03-13版。本文・目次を確認。
- プログラミングモデル、命令・アドレッシング・動作モード・割り込みの参照先。
- 現行W65C816Sの資料である。Apple IIgs搭載品の全電気特性・挙動と無条件に同一とは扱わない。命令の細部・時刻はApple資料や必要な独立検証と照合する。

## P0開始後の追加確認（2026-12-18）

- ROM 01の同定と2IMG/ProDOS媒体調査の根拠・指紋は [ASSET_VALIDATION.md](ASSET_VALIDATION.md) に記録。MAME/CiderPress IIの定義を照合に使い、ソースは移植していない。
- Sigma実行環境、タスク試作の実行結果、採否は [SIGMA_VALIDATION.md](SIGMA_VALIDATION.md) に記録。語の存在確認とGUI・PCM実動作を区別する。
- [Apple2.gs索引から取得したHardware Reference第2版](https://storage.googleapis.com/apple2gs-downloads/library/Apple_IIgs_Hardware_Reference_HiRes.pdf) は画像PDF。ローカルでページを画像化し、印刷ページ14〜16・29〜31を目視した。メモリ区分、ROM配置、同期・refresh・周期延長の記述を確認。周波数とバス時系列の全表を照合済みとはしない。PDF本体はGit除外のtmpに置き、配布しない。
- WDCのCPU命令表と別一次資料によるサイクル照合は [CPU_BUS_CONTRACT.md](CPU_BUS_CONTRACT.md) と [65C816_OPCODES.csv](65C816_OPCODES.csv) に記録。

## 資料とコードの扱い

P2追記：表示・counter・VBLは [Apple TN39](https://apple2.gs/technotes/tn-iigs-039/)、[TN40](https://apple2.gs/technotes/tn-iigs-040/) と第2版p74〜91を照合。SCCは [Apple TN18](https://apple2.gs/technotes/tn-iigs-018/) とp159〜164を確認した。具体的な候補・未確定事項は [VIDEO_TIMING_REFERENCE.md](VIDEO_TIMING_REFERENCE.md)、[SCC_BOOT_REFERENCE.md](SCC_BOOT_REFERENCE.md) に記録する。2026-12-23に外部アクセス許可を受け、Zilog公式SCC manual URLへの直接取得を試したがHTTP 403で失敗した。[WinSystems公開のZilog著マニュアル複製](https://resources.winsystems.com/software/scc_escc_um.pdf)（UM010901-0601）を取得し、pointer、reset表2-7、基本alias、WR9、IRQ/IP/IUS/ACKを照合した。版・指紋・頁・実装との差は [SCC_MANUAL_REVIEW.md](SCC_MANUAL_REVIEW.md) に記録する。公式配布ファイルとのバイト同一性を判定する材料は得られていない。複製PDFはtmpに保存しGitへ登録しない。

資料の閲覧をソース移植の許可と取り違えない。ROM・OS・ゲームの権利と、エミュレータ本体のライセンスは別に確認する。今回の成果物に外部ROM、媒体、外部ソースのコピーは含めていない。


## RTC追加照合（2026-12-23）

C033/C034、Apple Firmware Reference Beta E-7、Macintoshの基本RTC command表、MAME343-0042-Bの256byte PRAM拡張を [RTC_REFERENCE.md](RTC_REFERENCE.md) に記録した。Hardware Reference表7-16のbit5説明とFirmware Referenceの相違を明示し、採用する論理契約と実機測定を区別する。取得資料と外部ソースはtmpだけに置き、Gitへ登録しない。


## ADB追加照合（2026-12-23）

[ADB_REFERENCE.md](ADB_REFERENCE.md) にHardware ReferenceのGLU表、Toolbox Volume1のCPU→MCU command/応答、configの入力・返却順、現行GLUと旧HLEの差をまとめた。表は画像で確認し、外部コードは移植していない。MCU ROMの内容が必要な応答は固定byteで置き換えず、実際のROM要求と必要assetを診断する。


## DOC／Sound GLU追加照合（2026-12-23）

第2版原本画像とES5503 ERSを照合し、古いFirmware BetaとのC03C bit5/6差、ERSと固定MAMEのphase/IRQ相違、DOCGRADE根拠の限界を[DOC_REFERENCE.md](DOC_REFERENCE.md)へ記録した。独立engine試験とROMの制御アクセス実績は[DOC.md](DOC.md)で区別する。


## IWMと起動用block方式（2026-12-23）

第2版とTN30、IWM Rev19を原本で照合した。通常modeとTEST例外、Q3・timer・初load位相の差は[IWM_REFERENCE.md](IWM_REFERENCE.md)、[IWM_TEST_MODE.md](IWM_TEST_MODE.md)。CFFA firmwareとHarddisk候補のidentityは[BLOCK_DEVICE_OPTIONS.md](BLOCK_DEVICE_OPTIONS.md)。方式は利用者判断前で、CFFA実cardやvirtualblockを実装済みとは扱わない。
