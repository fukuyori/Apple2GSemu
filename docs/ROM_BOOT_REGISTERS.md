# ROM 01起動に向けたMMU・I/Oの資料対応

確認日：2026-12-18。tque 3164の読み取り調査。実装、ROM実行、実機での観測は行っていない。

対象はROM 01、高速RAM 4 MiB、独立した低速E0/E1、FE/FFの128 KiB ROM。ROM・媒体の内容や起動コードは転載しない。本書の「未確定」は実装でゼロを返してよいという意味ではない。

## 資料とページの読み方

- 主資料：`tmp/Apple_IIgs_Hardware_Reference_HiRes.pdf`、Apple IIgs Hardware Reference **第2版**。画像で本文・表を確認した。以下のpは本の印刷ページで、PDFのページ番号は **p+24**。OCR結果だけで数値を決めていない。
- [Apple Technical Note #30](https://apple2.gs/technotes/tn-iigs-030/)：1990-09改訂。第2版と第1版の訂正を区別する。特に第2版p40のState表は本文のまま実装しない。
- 二次照合：[MAME apple2gs.cpp](https://github.com/mamedev/mame/blob/master/src/mame/apple/apple2gs.cpp)。ファイル先頭の **BSD-3-Clause / R. Belmont** を確認した。コード移植はしていない。参照実装の初期化を実機のreset値とは同一視しない。
- 参照先IIe：`D:\home\source\forth\apple2e` のLICENSE、src/memory.fs、src/video.fs、src/font.fs、docs/SOURCES.md、licenses/a2rs-MIT.txtを確認。

## アドレス空間と初期マップ

以下はハードウェア上の対応であり、現在のページ表が実装済みという意味ではない。

| 領域 | 対応と制御 | 初期状態・留意点 | 根拠 |
| --- | --- | --- | --- |
| 高速00/01 | ROM 01世代のFPI側の基本128 KiB。00を互換main、01をauxとして使う経路がある | 本プロジェクトの高速4 MiBの先頭。低速E0/E1と同一配列にしない | p16、29〜32、41〜43 |
| 高速02以降 | 拡張RAM。ROM 01世代の内蔵fastは00/01まで | 本プロジェクトの00〜3F配置を、実在する拡張カードの容量・穴・ghost配置と混同しない。選定カード相当のaliasは追加照合が必要 | p30〜31、49、51〜52 |
| 00:0000〜01FF | direct page / stackの互換経路。ALTZPでmain/auxを選ぶ | 00経由のALTZP切替と、CPUが直接01バンクを指定するアクセスを分ける。ALTZPのreset値は下記の未確定項目 | p32〜33、37、43〜45、TN30 |
| 00:0200〜BFFF | RAMRDとRAMWRTが読先・書先を独立に選択 | 80STOREとHIRES/PAGE2による画面ページの優先切替がある。読書きのページ表を一つにまとめない | p43〜45、表3-3 |
| 01:0000〜BFFF | auxバンクの直接アクセスと画面shadowの対象 | 00経由の互換switch適用と混在させない。表示領域を一般RAMとして使ったときも実際のshadow条件で判定する | p41〜42、p18〜21 |
| 00/01:C000〜CFFF | I/Oとslot ROMの互換領域 | Shadow35 bit6=0で有効。bit6=1は連続RAM側へ切り替える。RAMのCxxxをLCの別4 KiBとして使う関係も変わる | p20、24、35〜40 |
| 00:D000〜DFFF | LCのbank1/bank2選択で、別々の4 KiB RAMまたはROMの読先となる | **reset/power時はROM読出し・RAM書込み有効・bank2**。読ROMでもRAM書込みが可能 | p35〜38、表3-1 |
| 00:E000〜FFFF | LC共通8 KiB RAMまたはROM読出し | LC読先・書込み許可とALTZPの影響を分ける。reset時のROM可視化でCPU vectorを取得できる必要がある | p35〜40 |
| 01:D000〜FFFF | aux LC用領域 | 00経由でALTZPを切り替えたLCアクセスと、直接01を指定したnativeアクセスの適用差は、実装前の追加照合対象 | p35、41〜43 |
| E0/E1 | Mega II側の独立した低速128 KiB、表示・firmware作業領域 | **I/OとLCは常時有効**。Shadow35 bit6で解除しない。表示の読先はここ | p20、45〜47 |
| FE/FF | ROM 01の内蔵128 KiB | 直接ROM読出しはfast。互換Cxxx/Dxxx側への見え方は別のMMU経路。書込みでROM原本を変更しない | p14、29〜31 |
| 未搭載・予約領域 | 空き、拡張、予約、カードのghostを区別する | ゼロ固定、全バンクRAM化、単純な24bit moduloで埋めない | p31、49〜52 |

## MMUに影響するレジスターと副作用

| アドレス | 内容 | 読書き・副作用と注意 | 根拠 |
| --- | --- | --- | --- |
| C000/C001へのwrite | 80STORE off/on | C000へのreadはキーボード。80STORE時、PAGE2が0400〜07FFのmain/auxを選び、HIRES併用時は2000〜3FFFも選ぶ。RAMRD/RAMWRTより優先 | p44〜45 |
| C002/C003 write | RAMRD main/aux | 0200〜BFFFの読先切替。C013 read bit7で状態を読む | p43〜45 |
| C004/C005 write | RAMWRT main/aux | 書先だけを切り替える。C014 read bit7で状態を読む | 同上 |
| C008/C009 write | ALTZP main/aux | stack/direct pageとbank-switched memoryを一緒に選択。C016 read bit7で状態を読む | p37、44〜45、TN30 |
| C054/C055、C056/C057 | PAGE2、HIRES | read/writeで状態変更。80STOREと組み合わせてMMUを変えるため、描画だけのswitchではない | p44〜45 |
| C068 read/write | State | bit7 ALTZP、6 PAGE2、5 RAMRD、4 RAMWRT、3 RDROM、2 LCBNK2、1 ROMBANK、0 INTCXROM。bit7=1は**aux**、bit2=1は**bank2**。RDROM=1はLCのROM読出し。ROMBANKは0を維持する扱いで、1の挙動は未確定 | p39〜40、**TN30訂正優先** |
| C035 read/write | Shadow | bit6=1で00/01のI/O・LCを無効化し連続RAMへ。bit0 text1、1 hires1、2 hires2、3 SHR、4 aux hiresのshadowを禁止する。bit5 text2は**1 MB基板のみ**で、ROM 01へ持ち込まない。bit7は予約 | p18〜22 |
| C036 read/write | Speed | bit7 fast/slow、bit4 all-bank shadow。下位4bitはslot4〜7のmotor-on/off検出による減速許可。bit5予約、bit6 power-on状態は**1 MB基板限定** | p22〜24 |
| C02D read/write | Slot | bit1/2/4/5/6/7でslot1/2/4/5/6/7の内蔵／外付けを選択（1=外付け）。bit0/3は予約。slot3のROM切替は別のSLOTC3ROM/INTCXROM経路 | p181〜183 |
| C080〜C08F read | LC switch群 | 読先ROM/RAM、Dxxxのbank選択、二段階のwrite-enableを変える。通常データ読出しとして副作用なしに処理しない | p36〜38、表3-1 |
| C011/C012 read | LC状態 | bit7でbank2選択／RAM読出し状態を取得。LC write-enableを読めるレジスターとは扱わない | p37、39 |
| C100〜C7FF | slot ROM窓 | 内蔵／外付けの選択とC800共有窓の選択状態に関係する。C800〜CFFF共有窓のlatch解除条件はp185の続きも追加照合する | p181〜185 |

Shadowは常時RAMを同一領域へaliasする仕組みではない。対象への書込みをfast側とE0/E1側へ二重反映し、読出しはfast側から行う。shadow書込みはMega II側の待ちを伴う。01や奇数バンクのaux側解釈にはNew-Video C029 bit0の設定も関係する（p16、18〜21）。

Speed36 bit0〜3が許可する検出先は、slot4:C0C9/C0C8、slot5:C0D9/C0D8、slot6:C0E9/C0E8、slot7:C0F9/C0F8。前者がmotor-on、後者がoff。単なるレジスター値変更だけでなく、その後のアクセス費用に影響する（p23〜24）。State68とSlot2DはFPI側readがfast、writeがslow。Speed/ShadowなどFPI内部レジスターはfastで、C0xxをすべて一律slowにはしない（p25）。

### LC切替の確認用組合せ

表3-1（p37）で確認した代表アドレス：

| アドレス | Dxxx bank | 読先 | RAM書込み |
| --- | --- | --- | --- |
| C080 | 2 | RAM | 禁止 |
| C081を二度read | 2 | ROM | 許可 |
| C082 | 2 | ROM | 禁止 |
| C083を二度read | 2 | RAM | 許可 |
| C088 | 1 | RAM | 禁止 |
| C089を二度read | 1 | ROM | 許可 |
| C08A | 1 | ROM | 禁止 |
| C08Bを二度read | 1 | RAM | 許可 |

アドレスbit2による重複、read/writeの差、prewrite latchの解除条件は、全16アドレスとRMW列で追加照合する。p36のbank番号説明と表3-1を混ぜて逆転させない。State68を直接書いた場合のprewrite/write-enableとの関係も未確定のまま残す。

## reset値：確定した範囲と相違

| 項目 | 確認した根拠 | 実装前の扱い |
| --- | --- | --- |
| LC | 第2版p38はpower/resetでROM読出し、RAM書込み、bank2 | この組合せを試験にする。IIeのreset値を使わない |
| Shadow35 | 第2版p22はresetでclear、全video shadowを既定にする | 0の意味を領域別に検証。text2はROM 01非対応を保持 |
| Speed36 | p22はreset/powerでclear、bit6の例外はp23で1 MB基板限定 | MAMEのmachine_resetは80を設定してfastを強制する。原書のreset直後とfirmware設定後／参照実装の便宜の差を解消するまで、ROM 01のreset値を80と断定しない |
| State68全byte | TN30でbit意味を訂正。表は全byteのreset値を示していない | LC以外のswitch初期状態とwrite-enableを個別に確認。0Cなどを初期値として根拠なく固定しない |
| Slot2D・C800 latch・80STOREなど | この調査の一次資料にはreset全表がなく、実機がないため確認できない | 参照実装との比較は候補を得るために使い、実機仕様の証明としない |
| E0/E1の内容、未搭載領域 | RAMの電源時内容やopen busは未確定 | ゼロ初期化をエミュレータの決定的試験設定にする場合でも、実機reset値と分けて記録 |

## ADB：Monitor/BASIC入力を組むための範囲

RTC接続後のROMは43376命令でC026 readへ到達した。CPU→MCU commandの要求列は次のGLU実装で記録する。一次表のコマンド・応答・解除条件は [ADB_REFERENCE.md](ADB_REFERENCE.md) に追加照合した。以下は必要なインターフェースであり、Monitor/BASIC起動済みの証拠ではない。

| レジスター | 読書き・副作用 | 根拠 |
| --- | --- | --- |
| C000 read | 最後のASCIIとbit7 strobe。MMU用writeと分離 | p125、128〜129 |
| C010 read/write | strobe解除。any-key-down状態と共有。解除後もASCII下位7bitは次の入力まで残る | p125〜126 |
| C024 read | mouseデータ。本文はY→Xの二回連続readを要求し、奇数回だけ読むと順序を壊す。button/sign/deltaを含む | p130〜131 |
| C025 read | Command/Option/Shift/Control/Capsなどmodifierと更新状態 | p130〜131 |
| C026 read/write | command/data、応答/status、転送byte数、service request等。CPU側とMCU側のfull/empty遷移を区別 | p127〜129 |
| C027 read/write | mouse/data/keyboardのfullとIRQ enable、mouse座標選択、command-full。enableはbit6/4/2。fullや読取副作用は同じ扱いにしない | p132〜133 |

少なくとも入力ラッチ、strobe解除、command受理→応答、busy/full/empty、IRQの許可と解除、reset/flushをモデル化する。p133はkeyboard-full bit3のreadによる解除も記すため、C027を単なる不変status値にしない。CPUとMCUのアクセス方向別の解除条件・reset値は追加照合する。

ADBのbus command表6-9（p137）は、Talk=下位nibble C〜F、Listen=8〜B、Flush=1、Send Reset=0。Talk/Listenは上位nibbleのdevice addressと下位2bitのregister番号を使う。Send Resetは全機器へ作用する（p136〜137、TN30の第1版訂正も参照）。これは**ADB bus上の命令形式**であり、CPU→MCUのC026プロトコルと無条件に同一視しない。ROM 01のhost-command応答列、keyboard/mouse機器の初期address・register内容、タイムアウトは別途確認が必要。

## RTC：転送状態とbattery RAM

| アドレス | 内容・副作用 | 根拠 |
| --- | --- | --- |
| C033 read/write | RTCデータbyte。write時は先にC033へ値を置き、C034で転送を開始。read時は制御を設定してからデータを取得 | p169 |
| C034 bit7 | 1で転送開始、完了時に0へ戻る。pollで完了確認できる | p169〜170 |
| C034 bit6 | 1=RTC read、0=RTC write | p170、表7-16 |
| C034 bit5 | Firmware Reference E-7に基づき1=転送後CE継続、0=終了。第2版表7-16の逆の説明と区別する | [RTC_REFERENCE.md](RTC_REFERENCE.md) |
| C034 bit4 / 下位4bit | bit4予約、下位4bitはborder色と共有 | 同上 |

RTCは時刻とbattery-backed parameter RAMを提供する。転送開始・完了・last-byteを表現し、C034をずっと0としてpollだけ通さない。border更新でRTC制御を消さず、RTC書込みでborderを破壊しない。2026-12-23にepoch・command・write-protectと資料間のbit5相違を追加照合し、[RTC_REFERENCE.md](RTC_REFERENCE.md) に根拠とモデル方針をまとめた。実機の転送所要時間やPRAM全初期値をp169〜170から断定しない。外部MIDIやAppleTalkを省略する方針からRTC/ADBの応答まで省略できるとは判断しない。

## 既存IIe資産の再利用条件

| 資産 | 再利用できる部分と差分 | 表示・ライセンス |
| --- | --- | --- |
| src/memory.fs | 読書き別ページ表、RAMRD/RAMWRT、ALTZP、80STORE、LC/prewrite試験の構成。IIgsのbank/shadow/速度/State68/Slot2Dは追加設計 | apple2e本体はMIT（2026 fukuyori）。取り込み時に表示を維持 |
| IIe MMU-RESET | そのまま使わない。現在のIIeはLCWRITE=falseだが、IIgs p38はwrite-enabled | 機種差を試験にする。IIeを修正しない |
| src/font.fs | a2rs由来のfontデータ。IIgsのMega II実機glyphと一致する証拠にはしない | a2rs-MIT.txtの2024-2025 A2RS Project表示を維持。ROMの文字データを無断で代用・同梱しない |
| src/video.fs | text/HGRのアドレス算法・描画の分割。IIgs色・border・E0/E1読先・raster時刻へ適応 | a2rs由来の文字/artifact算法を示すコメントとMIT表示を維持。既存はNTSC paletteモデルでcomposite decoderではない |
| Sigma表示API | ホスト出力の利用方法。Sigma一般フォントをゲスト実機fontの証拠にはしない | Sigma MITと同梱第三者表示、SDL3など配布条件は実際の同梱物で確認 |

本書で未確定とした事項はP2各モジュールの資料照合・独立試験・起動時の観測で詰める。根拠のないレジスター固定値を増やして起動停止を回避しない。
