# RTCの通信と時刻契約の資料照合

2026-12-23、tque 3565。ROM01のC033停止からRTCを実装するための資料対応。実行結果は [ROM_DIAGNOSTIC.md](ROM_DIAGNOSTIC.md) に記録する。

## 資料と扱い

1. Apple IIgs Hardware Reference第2版、印刷169〜170、図7-11・表7-16。既存の画像`tmp/rom-rtc-193.png`、`tmp/rom-rtc-194.png`で本文と表を確認した。
2. [Apple IIgs Firmware Reference Manual、Cortland公開資料](https://mirrors.apple2.org.za/Apple%20II%20Documentation%20Project/Computers/Apple%20II/Apple%20IIGS/Manuals/Cortland%20Documentation/Volume%202/v2_01_AppleIIGSFirmwareReferenceManual.pdf)、**Beta Draft 10/24/1986**、Appendix E、印刷E-7、PDF169ページ。CLOCKCTLのbit説明を画像で確認。版を確定版と取り違えない。
3. [Apple Macintosh 128K/512K Computer Technical Information](https://mirrors.apple2.org.za/ftp.apple.asimov.net/documentation/macintosh/Mac%20Hardware%20Info%20-%20Mac%20128K.pdf)、**2/11/85**、印刷29、PDF30ページ。基本RTC command表・write protect・test・bit順を画像で確認。20byte PRAM時代の資料であり、256byte拡張をこの表だけから導かない。
4. [Guide to the Macintosh Family Hardware、Second Edition 1990](https://vintageapple.org/inside_o/pdf/Guide_to_Macintosh_Family_Hardware_2nd_Edition_1990.pdf)、印刷144〜145。32bit秒カウンターと256byte PRAM、VIAの3線serialについて本文を確認した。MacのVIA割り込み配線をIIgsへそのまま移植しない。
5. MAME `tmp/3164-mame-apple2gs.cpp`、および[macrtc.cpp](https://github.com/mamedev/mame/blob/master/src/mame/apple/macrtc.cpp)。BSD-3-Clause、R. Belmontの表示を読んだ。今回取得した`tmp/rtc-mame.cpp`のSHA256は下表。仕様照合用に読み、コードは移植しない。
6. [Apple TN30、1990年9月改訂](https://apple2.gs/technotes/tn-iigs-030/)を確認した。この版に表7-16のRTC bit5を訂正する説明は掲載されていない。

| 保存ファイル | SHA256 |
| --- | --- |
| `tmp/pdfs/iigs-firmware-cortland.pdf` | `8727F7296D2ADDEF2960F3F149FF4010F15AF8AEEC6E40468E122DA371A0CC40` |
| `tmp/pdfs/mac128-hardware.pdf` | `24794862B6B07CFB2B9D9D59D542AE9EDE459F6F595BB922008DB0B0ABA65131` |
| `tmp/pdfs/mac-family-hardware-1990.pdf` | `87F563D405A9D83AABB554AE574706B6DC18BE8591B65C52543DA3FF9820C4EA` |
| `tmp/rtc-mame.cpp` | `5616443F4E4C26E59A7A5E428585F9F4535CA782E90997C72468AB415EEE834D` |

PDFと外部コードはGit除外のtmpへ保存する。ROMや媒体の内容は文書へ転載しない。

## C033/C034とbit5の資料間相違

| 対象 | 確認した動作 |
| --- | --- |
| C033 | 8bitデータlatch。write byteを先に置き、C034のstartで転送する。readはstartと完了確認の後に取り出す |
| C034 bit7 | 1のwriteで転送開始。転送完了により0。単なる常時ready値にしない |
| C034 bit6 | 1=RTCからread、0=RTCへwrite |
| C034 bit5 | **継続時1、終了時0を採用する根拠は以下の対照による** |
| C034 bit4 | Hardware Referenceはreserved/do not modify。Firmware Referenceの定義ではmust be0 |
| C034 bits3..0 | border色。RTC状態と分離して保持し、既存rendererの更新時刻に従う |

Hardware Reference第2版表7-16はbit5を「転送中0、最後のbyteの後1」と説明する。一方、Firmware Reference Appendix EのCLOCKCTL行331は、転送後のchip enableを**0=no、1=yes**と明記する。MAMEのIIgs配線も、start時にCEをassertし、bit5が0なら転送後にCEをdeassertする。

したがって低レベルモデルは **bit5=1でcommand/data間のCEを維持し、bit5=0でbyte完了後にtransactionを終える**。同じApple著の別資料と参照実装が一致する契約を採用し、Hardware Referenceの逆の説明を隠さない。ROM再実行ではC033/C034のwrite列を記録し、この契約でcommand→address→dataが成立することを照合する。起動することだけを正しさの証明にしない。

bit7=0のC034 writeはbyte転送を開始しない。特に65816のemulation-mode RMWは元値をwriteしてから修飾値をwriteするため、元値を追加のbyteとして消費しない。MAMEにもこの境界の修正理由がコメントされている。

## byte protocol

serial byteはMSBから送る。write dataはclock下降前に有効、read dataはclock下降後に読む。C033/C034側のモデルはbyte単位の状態機械で表現できる。command、必要なら拡張address、dataを区別し、終了でcommand待ちへ戻る。

基本commandのbit7はread=1/write=0。以下の基本表は1985年のApple資料による。

| command | 対象 |
| --- | --- |
| `01/05/09/0D`、read時`81/85/89/8D` | 32bit秒カウンターの下位byteから上位byte |
| `31` | test register、write-only。通常動作はdata bits7..6=0 |
| `35` | write protect、write-only。data bit7=1で他のregister/PRAMへのwriteを禁止。WP自身の変更は可能 |
| `z010aa01` | 20byte PRAM側のaddress10..13 |
| `z1aaaa01` | 20byte PRAM側のaddress00..0F |

基本commandの下位2bitは01。seconds read/writeの途中にカウンターが進む場合があるため、readを二度繰り返し値を照合し、writeは下位byteから行う手順をApple資料が示す。全32bitの自動snapshotを根拠なく追加しない。

256byte拡張のcommandはMAME343-0042-Bの参照契約として区別する。

- first byteは`(read ? 80 : 00) | 38 | sector`、sector=0..7。
- second byteはaddress下位5bitをbits6..2へ置く。PRAM addressは`((first & 7) << 5) | ((second & 7C) >> 2)`。
- writeは続くdata byteを格納する。readはaddress受信後のread転送でdataを出す。
- `37`などWP commandの下位bitのaliasはMAMEの343-0042-B側にあるが、1985年基本表の35とは区別する。

基本PRAMと拡張PRAMのalias対応を独立試験で確認する。MAMEの基本PRAM処理のarray indexを、表のaddressと検査せずコピーしない。write protectは「他の全registerへのwrite禁止」という一次資料の契約に従い、拡張writeにも適用する。MAMEのextended-write経路にWP条件が見当たらないことを、保護を省く根拠にはしない。

## 時刻・busy・初期データの切り分け

時刻は1904-01-01 00:00:00をepochとする32bit秒カウンター（MAME参照契約）。RTC secondsと256byte PRAMは別の状態とする。時刻を注入するAPI、テストで固定の秒値を設定する方法、仮想経過tickから秒を進める処理は、UI上の初期時刻方針と分離して実装できる。

時刻換算は既存の [TIMING_REFERENCE_COMPARISON.md](TIMING_REFERENCE_COMPARISON.md) に合わせ、GS-TICKSの2倍をMAME master 28,636,363 Hzで秒へ換算する有理数の互換方針とする。実機RTC水晶の測定値ではない。

Hardware Referenceはbusyの開始と完了を定義するが、今回読んだ範囲に1byte転送の所要tickを数値で指定する表はない。MAMEは8 serial clockをC034 handler内で完了させる参照モデルで、実機の完了待ち期間の計測値ではない。モデルは「転送を受理→データを状態機械へ渡す→完了してbusyを解除」の順序を持ち、選んだ完了遅延を互換方針として明示する。時間を決める前に実機の数値と説明しない。重複startやbusy中のアクセスは、strict診断または明示したqueue契約で扱い、busyを常時0に固定して隠さない。

PRAMの新規生成内容、電池切れ状態、WPの電源投入値は、今回の資料から全byteを決められない。MAMEのゼロ初期化を実機の初期値とせず、新規の空PRAMを明示したモデル方針として作り、ROMによるchecksum検査・既定値設定を追跡する。保存済みPRAMは読み込み対象を明示し、CPU resetやRTC通信resetで消去しない。永続化する場合は新しい保存ファイルを使い、ROM/媒体原本を変更しない。

## 初期日時の決定（2026-12-23）

既存のSPECIFICATION、IMPLEMENTATION_PLAN、PROGRESSにはRTC自体の対象と保存復元の計画はあるが、初期時刻をPCから取るか固定値にするかの選択は記録されていない。

通常起動時の表示時刻には次の選択がある。

1. **PCの現在時刻を起動時に取り込み、以後は仮想時刻で進める（推奨）**。起動直後の日時が分かりやすく、実行中はエミュレータの進行と一致する。ホストの時刻を継続取得する方式ではないため、低速実行や一時停止の間にゲスト日時が突然飛ばない。
2. **固定時刻を注入し、以後は仮想時刻で進める**。診断・再現試験向け。同一の初期状態で比較できるが、通常起動の表示日時はPCの現在時刻と異なる。

レモンが選択1を承認したため、PCのローカル現在日時を起動時に一度注入し、その後は仮想時刻だけで進める方式を通常起動の既定値にする。固定秒注入は再現試験用に維持する。時刻注入APIと論理protocolの実装は、この選択を待たず進められる。初期日時の選択を、未定の実機busy期間の数値やPRAM保存先の選択と混ぜない。
