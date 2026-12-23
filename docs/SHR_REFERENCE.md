# Super Hi-Res の一次資料と互換モデル

2026-12-23、タスク3647。SHR実装前の資料照合。表示の意味と、資料に書かれていない細かな位相を区別する。設計案は [SHR_DESIGN.md](SHR_DESIGN.md)。srcは変更していない。

## 資料

| 資料 | 読んだ箇所と扱い |
|---|---|
| Apple IIGS Hardware Reference 第2版 | `tmp/Apple_IIgs_Hardware_Reference_HiRes.pdf`、印刷58〜60、89〜99。PDF82〜84、113〜123を原本画像で確認。SCB、memory map、RGB444、640の色選択、fill、VGC IRQの根拠 |
| [Apple IIGS Toolbox Reference Volume 2](https://storage.googleapis.com/apple2gs-downloads/library/Apple%20IIGS%20Toolbox%20Reference%20Volume%202.pdf) | 印刷16-32〜34。特に16-33/PDF55の640 color tableを原本画像で確認 |
| [Cortland Custom ICs、Wayne Lowry、Preliminary Notes、1986-02-14](https://www.brutaldeluxe.fr/documentation/cortland/v5/Cortland%20Custom%20ICs%20-%20Wayne%20Lowry%20-%20Preliminary%20notes%20-%2019860214.pdf) | pp39、43を原本画像で確認。HBL中に次line用SCB/paletteを読む記述。VGC ERS2.0(1985-10-08)を基礎にした初期資料であり、後年の確定資料と差がある |
| [Apple TN39](https://apple2.gs/technotes/tn-iigs-039/)、[TN40](https://apple2.gs/technotes/tn-iigs-040/) | 1989-07改訂版。SHRでもVBL/C019/IRQはline192、counterの構成 |
| [Apple TN30](https://apple2.gs/technotes/tn-iigs-030/) | Hardware Reference訂正。今回読んだ版に640 group順を訂正する項目はない |
| [CiderPress IIのSHR形式資料](https://ciderpress2.com/formatdoc/SuperHiRes-notes.html) | 二次資料。layoutと640 group順は後年のApple一次資料と一致。ファイルdecoderや回路の全位相を実装する資料とはしない |
| [固定MAME apple2gs.cpp](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/mame/apple/apple2gs.cpp)、[apple2video.cpp](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/mame/apple/apple2video.cpp) | BSD-3-Clause、R. Belmont表示を確認。位相、floating bus、fill先頭色の互換候補。第三者コードの移植は行わない |

Hardware PDFのSHA256は既存資料どおり`F78804DF292FC62D33CA779CC8A54D2878141A0686D620BE8DC6C74C1B01368B`。追加Custom ICsは`C69FC5B61F3042725F7C42E9DCD78B2A53852B14278BA44CAB58591B2F27FE1C`。固定apple2video.cppは`839CF745D45EE664EBF885BE4AAEBFFBA77399E9F59487F89BCCEA6DCA3DA32A`（以前取得のtmp/3105ファイルとも一致）。PDF/外部コードはtmpのみで配布しない。

## メモリと画素

論理aux slow bank E1の2000〜9FFFがSHR buffer。2000〜9CFFは32000byteのpixel、9D00〜9DC7は200個のSCB、9DC8〜9DFFは予約、9E00〜9FFFは16palette×16color×2byte。各lineは160byte、pixel番地は2000+160*y+b。C029 bit7でSHRを選び、320/640の選択は各lineのSCB bit7で行う。

SCB bit6は当該lineのinterrupt生成、bit5は320だけのfill、bit4は予約/write0、bits3〜0はpalette番号。640でbit5が1でもfillは有効にならない。palette wordはlittle endian $0RGB。even byteがG/B各4bit、odd byte下位4bitがR、odd上位4bitは予約。RGB32へのnibble×17展開は表示モデルの選択である。

Hardware p95のpalette段落だけはbank E0と記すが、p91本文・p92図・logical auxiliaryの記述と矛盾する。E1を採用し、単独のE0記述を根拠に別bankへ置かない。

320はbyte上位nibble、下位nibbleの順に2pixel。640はbits7..6、5..4、3..2、1..0の順に4pixel。後年資料のpalette groupは次の通り。

| 左からのpixel位置（0起点） | 640 palette index |
|---|---|
| 0 | 8 + pixel2bit |
| 1 | 12 + pixel2bit |
| 2 | 0 + pixel2bit |
| 3 | 4 + pixel2bit |

Hardware第2版p96 Table4-21、Toolbox16-33図16-21、CiderPressがこの順で一致する。初期Custom ICs p43と固定MAME rendererは0/4/8/12という別順序である。後年のApple二資料一致を優先し、**8/12/0/4を採用する技術方針**。固定MAME画素列を無条件な正解画像にしない。

## fill先頭pixelが0の場合

Hardware p98はfill中の0を直前pixel色の継続とし、line先頭は0にしてはならず、0なら色はundeterminedと明記する。line間で前line最後の色を持ち越す仕様はない。

[MAME commit5656c0e、2020-04-17](https://github.com/mamedev/mame/commit/5656c0ea8a2bcc1db39eae253a605ce27e44de94)はJohn Brooksのhardware testingという帰属と、SCB下位5bitによる初期index表を追加した。予約bit4=0の場合、palette番号0ならindex2、番号1〜15なら同じ番号をseedとする。bit4=1側の表はindex0〜15。現行MAMEはpartial updateをまたぐfillの最後のindexも保持する。

この公開commitには測定機体、VGC revision、試験program、capture dataへのリンクがない。したがって「実測由来とMAMEが記す公開モデル」とは呼べるが、ROM01の全VGCで保証された一次仕様とは呼べない。sourceの著作者表示とこの限界を保った互換選択が可能である。

| 案 | 得られる性質 | 限界 |
|---|---|---|
| MAMEの公開seedモデル | 既存エミュレーターと再現可能に比較でき、実機観測由来という帰属がある | 元の測定条件/dataを公開commitから追えない |
| 毎line index0等の単純seed | 簡単で決定的。原本が定義しない入力へのhost側方針として説明できる | 特定の実機挙動を裏付ける根拠はなく、MAMEとも異なる |

互換を重視し、実装開始時の技術判断で前者を採用した。ただし有効な先頭nonzeroのfillはどちらでも同じになり、先頭0の色をApple保証の期待値にしない。reserved bitを使うsoftwareへ厳密な実機保証を広げない。

## SCB/paletteの時刻

Custom ICs p39は、HBL中に次lineのpointer(SCB)とpaletteを読み、表示中はpixel RAMを読み、line用にloadedした16colorsから選ぶと説明する。全paletteをframe最後のRAMから適用する方式はこれと合わない。この草稿は動作の順序を裏付けるが、各14M tickや16colorの細かなread順までは示さない。

Hardware p58はSHR scanline IRQを「line開始」、さらにその開始を右border開始と定義する。p93のSCB bit6はglobal IEとは独立にpendingをsetする意味。VGC C023のbit5=pending、bit1=IE、statusとIEがともに1でIRQとなる。既存C032/counter-read ackと統合し、rendererのframe省略でeventを止めない。

固定MAMEはSCB latch/IRQをVBL phaseより8 video cycles後のHBLに置き、次visible lineを対象とする。この差にはhardware testingというコメントがあり、[PR15247](https://github.com/mamedev/mame/pull/15247)にはsource入りVidModes/FloatBus試験とROM3実機比較画像が公開される。[issue16099](https://github.com/mamedev/mame/issues/16099)ではCPU変更後のSCB/VBL位相regressionをその試験で再確認している。ROM3観測をROM01の全silicon phaseの証明にはしない。

## floating bus と内部物理配置

現在のMMUは論理E1のSHR領域を内部の偶数/奇数byte面へinterleaveしている。linear offset aのvideo側物理位置は、aがevenなら2000+(a-2000)/2、oddなら6000+(a-2000)/2。これはvideo fetch用の固定変換であり、CPUのbank latch/linearizationを再適用する操作ではない。

固定MAMEのSHR floating modelでは1slow-cycleに4byteを読み、PH0から見えるのは最後のbyte。hは既存scannerと同じ0..64を使う。

| h/line | 見える候補（logical E1表記） |
|---|---|
| h0..4 またはline200以降 | 直前CPU bus保持値。常時FFやpixel0ではない |
| h25..64 | 2000+160*y+4*(h-25)+3（4byte群最後） |
| h9..16 | 9E00+32*latchedPalette+4*(h-9)+3（2color群最後のR byte） |
| その他のh5..24 | 9D00+(y OR 1)、pair中のodd SCB byte |

even lineの実SCBとfloatingで見えるodd SCBを同じ値にしない。palette選択にはHBLでlatchedしたSCBを使う。上表のHBL個別番地・位相は公開MAME/実機試験に由来する互換モデルであり、Hardware Reference本文だけの保証ではない。

## VBL と表示高

TN39/40はSHRが200line表示でもC019/VBL IRQがline192から始まると明記する。したがって最後の8lineはVBL status中にも描く。200をVBLの境界へ変更しない。C02E/F counter、C019 polarity、既存VBL/quarter/second eventは共通時刻基盤を維持する。

912ticks/line、262lines/frame、top16、cycle42の16tick伸長は既存の互換phaseである。SHRを追加しただけで16MHzの表示dot数をCPU時計tickへ置き換えない。PAL/50Hzは現在のLANGSEL対応境界を別に確認し、262line固定モデルを全地域の仕様とは説明しない。
