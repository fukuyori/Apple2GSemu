# NTSC走査位置・floating busの資料対応

確認日：2026-12-18。ROM 01のlegacy表示を先行するための読み取り調査。実機の波形観測・ROM実行・今回のMAME起動比較は行っていない。コードは移植していない。

## 根拠と優先順位

- Apple IIgs Hardware Reference第2版のローカルPDF画像。印刷p14〜16、58〜60、72〜75、81〜83、89〜91を確認。PDFページは印刷p+24。
- [Apple Technical Note #39 — Mega II Video Counters](https://apple2.gs/technotes/tn-iigs-039/) と [#40 — VBL Signal](https://apple2.gs/technotes/tn-iigs-040/)、ともに1989-07改訂。MAMEが指す一次資料として照合した。原書p73のC019説明と相違があるため、訂正版のTechnoteを優先する。
- [MAME driver](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/mame/apple/apple2gs.cpp)、[video](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/mame/apple/apple2video.cpp)、[CPU clock header](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/mame/apple/apple2gs_cpu.h)。BSD-3-Clause、R. Belmontの表示を先に確認した。以下の位相・blanking時の値は参照実装候補であり、ROM 01実機で独立に証明した値ではない。

## 14M時計と表示座標

既存IIeの `RASTER-TO` と `SCANNER-ADDRESS` は65 CPU cycles/行、262行、17030 cycles/frameで、描画窓を行内25〜64としている。この整数をIIgsのGS-TICKSへ直接当てない。

一次資料p14〜15はfast/slow同期と65周期ごとの伸長を説明する。採用したMAME互換時計は1行912個の14M tick、slow cycle 64個が14tick、1個が16tick。フレームは912×262=238944tick。原機の厳密な周波数測定値ではないことは [TIMING_REFERENCE_COMPARISON.md](TIMING_REFERENCE_COMPARISON.md) と同じ扱いにする。

参照位相では行内cycle42が長い。cycle42の開始は588tick、cycle43の開始は604tickである。従って、行内時刻588〜603をcycle42、604〜617をcycle43と解釈する。全域を `tick / 14` で求めると伸長後にずれる。

MAMEのraw表示座標はtop borderが16行、left borderが2 slow cycles。1 slow cycleを16表示dotとしているが、これはRGB表示座標であり時計tickではない。rawのcycle0と、legacy scannerのhorizontal clock 0を混同しない。

### 三つの時刻位置を分ける

| 観測 | 参照実装の位置 | 本実装での注意 |
| --- | --- | --- |
| floating bus | 出力より1列先のfetch相当 | raw cycleからのhは `(cycle + 24) mod 65`。counterのhとは1cycle異なる |
| C02E/C02F counter | 出力より2cycles先 | hは `(cycle + 25) mod 65`。verticalはraw cycle40から次のlineを指す |
| 表示RAM変更前のcatch-up | ALIGN_RAM=2、描画端はexclusive | col0はcycle1の書込みまでに旧RAMから確定し、col0〜39のfetch候補はcycle1〜40 |

raw tick0の起点をvisible行へ移す場合は、長いslow cycle、counter、floating bus、表示RAM fetchを同じ量だけ移動する。画面の開始行だけを変え、時計の伸長位置を固定したままにしない。

CPU書込みとfetchが同一整数tickになった場合の順序は実装の契約として明示する。P2の候補は**fetchを旧RAMから確定してからCPU write**。CPU副作用をcycle末尾／次境界のどちらで記録するかも固定し、MAMEのlast-tick表現と本実装の境界表現を黙って混ぜない。2026-12-27から、画面の時刻は転送が終わる`GS-TICKS`の1 tick前(MAMEのlast tick)とする(#3877、[TIMING_MODEL.md](TIMING_MODEL.md))。下の表のraw tickは、この1 tick前の時刻を指す。

## C019・C02E・C02F

TN39/40から確認した仕様を要約する。

| レジスター | 内容 |
| --- | --- |
| C019 bit7 | **VBL中=1**。IIeのVBLBARとは逆。SHRも含めline192からVBLとなり、VBL IRQもここで発生する |
| C02E | 9bit vertical counterの上位8bit |
| C02F bit7 | vertical counterの最下位bit。horizontalのbitではない |
| C02F bits6〜0 | horizontal counter。順序は00、40〜7F。active範囲は58〜7Fの40cycles |
| NTSC vertical | FA〜1FF、100がvisible line0。262行で循環 |

SHRは200行表示なので、最後の8行は表示中でもC019がVBLを示す。192と200を一つの「画面の終わり」へまとめない。

MAME候補ではC019は0または80を返す。原書p74もstatus soft-switchの未使用下位bitsを0と説明する。C019下位bitsへfloating busを無条件に合成しない。C02E/C02F readには、参照実装でSCB scanline status解除という副作用もある。一次資料p59〜60のVGC status/enable/clearの説明だけではこのread副作用まで確定していないため、P3のVGC互換候補として区別する。

### counterの照合用数値

以下はraw tick0をtop-border line0開始とした**参照位相の期待例**。時刻原点が異なる実装では同じ絶対数をそのまま使わない。

| raw tick | raw line / cycle | C02E | C02F | 意味 |
| ---: | --- | --- | --- | --- |
| 14592 | 16 / 0 | 80 | 58 | counterはvisible line0、active先頭 |
| 14606 | 16 / 1 | 80 | 59 | horizontalが1進む |
| 15152 | 16 / 40 | 80 | 80 | vertical最下位bitが1、horizontalは00へ |
| 15166 | 16 / 41 | 80 | C0 | 同じvertical、horizontal40 |
| 15180〜15195 | 16 / 42 | 80 | C1 | 長いslow cycleの全16tick |
| 15196 | 16 / 43 | 80 | C2 | 伸長後の次cycle |

実機でROM 01の初期phaseがこのraw原点と一致するかは、実機がないため確認できない。p14〜15の伸長説明だけから、すべての位相差を証明したとは扱わない。

## legacy floating bus

参照実装はraw cycleからscannerのhを求め、top borderを末尾VBLへ移し、hのwrapに合わせてscannerのlineも更新する。raw line0〜15をそのままvisible line0〜15として扱わない。

重要なIIeとの差はblanking中である。MAMEの説明・候補挙動では、h=0〜4の最初の5HBL cyclesとline200以降はvideo RAMを再走査せず、CPUのPH0で最後に転送したbyte側が残る。現在のMAMEは通常の非制御移行命令に対して、live PCの直前byteを覗く近似を用いる。全命令の全バス波形を再現した方式ではない。

本実装でbus traceから直前値を保持する場合も、**浮いたI/O read自身でラッチを更新してから値を求めない**。一つ前の成功したCPU bus値を使い、失敗した転送やvideo RAM fetchによるラッチ更新をどう扱うかを別に決める。直前opcode byteやoperand byteの例は命令ごとに変わり、固定C0ではない。

legacyの参照scannerはtext/HGRのアドレス生成を使い、floating busの読出し先はMega IIのmain側（本実装ではslow E0相当）となる。rendererの80COL/DHGRがmain/aux両方を使うことと、PH0に見えるfloating byteのバンクを同じものと考えない。このmain側選択は参照実装の挙動であり、全モードの実機ラッチを独立に確認したものではない。

### legacyアドレス生成とswitchの適用範囲

固定MAMEの`scanner_address_GS`はSHR offなら16bitのlegacy scanner結果をそのまま使う。次の条件を区別する。

- 表示page2が有効なのは`PAGE2 && !80STORE`。80STORE onではPAGE2 onでもfloating busのアドレスはpage1になる。CPUから見たPAGE2によるmain/aux選択は別のマップ機能。
- HGRアドレスを使うのはHIRES onかつgraphics時。ただしmixed onで走査垂直状態のbit7とbit5がともに1ならtextアドレスへ切り替える。
- ALTCHAR、80COL、DHIRESはこのアドレス計算やfloating busのmain/aux選択へ参加しない。これらはrendererのglyphやpixelの解釈、複数bankの読出しには作用する。

アドレスのbit生成は既存IIe `SCANNER-ADDRESS`と同型だが、IIgs用に求めたscanner h／lineを入力する。h=0と1は水平状態がともに0、それ以降はh−1。垂直状態は256+lineで、lineが256以上なら262を引く。水平状態をH、垂直状態をVとすると、下位3bitはHの下位3bit。アドレスbit3〜6は`(13 + H[5:3] + 5×V[6] + 10×V[7]) mod 16`、bit7〜9はV[5:3]を使う。HGRではさらにV[2:0]をbit10〜12へ置き、page1=2000／page2=4000を加える。textではpage1=0400／page2=0800を加える。これは固定参照実装の式を数式として整理したもので、ソースを転載したものではない。

原書p44〜45とp72〜75は表示メモリ配置とswitchを裏付けるが、HBLを含む全走査bitのこの式はMAMEがSatherのIIe資料に基づくとしている互換候補である。原書だけで全blanking番地を一次確認済みとはしない。

### floating busアドレスの具体例

text page1、legacy、raw起点は上表と同じ。アドレスはE0側のoffsetで示す。

| raw tick | scanner h / line | 候補の読先 |
| ---: | --- | --- |
| 0 | 24 / 246 | CPU側の保持値。scanner式単独なら0777だが、line200以降なのでRAMは読まない |
| 14592 | 24 / 0 | 047F（active直前のscanner位置） |
| 14606 | 25 / 0 | 0400（最初の表示byte） |
| 14620 | 26 / 0 | 0401 |
| 15152 | 64 / 0 | 0427（表示40byte目） |
| 15166 | 0 / 1 | video RAMではなくCPU側の保持値 |
| 15180〜15195 | 1 / 1 | 同上。16tickの伸長中 |
| 15196 | 2 / 1 | 同上 |

通常の表示アドレス例は、text page1のline0/1 col0=0400、line8 col0=0480、HGR page1のline0 col0=2000、line1 col0=2400、line8 col0=2080。line0 col0のpage2はtext=0800、HGR=4000だが、80STORE onならそれぞれ0400／2000へ戻る。mixed下部のline160 col0はtext page1=0650へ切り替わる（同じ位置のHGR式だけなら2250）。80COL／ALTCHARの変更でこれらのfloatingアドレスやmain側bankは変わらない。

## NEWVIDEO・SHR時の制限

一次資料p89〜91はNew-Video C029のbit7でSHRへ切り替え、bit6とbit7が表示メモリのlinearizationへ関係することを説明する。bit5はDHGR color/black-white、bit0はbank latchに関係する。原書表4-17/4-18のbit0の極性は同書p16やMAMEの説明と相違があるため、既存MMUの採用候補と同じ区分で扱う。

**NEWVIDEO bit7=1のfloating busをlegacy scannerで読むのは誤り。** MAMEのSHR側は、active時のpixelだけでなくHBL中のpalette／SCB fetchを選び、PH0へ見える最後のbyteを返す。SCBの選択は走査lineでラッチした値に依存する。CPUから見えるE1のlinearな番地と、video側のinterleave済み物理配列も区別する。

表示を描かずSHR floating busだけ先行実装することは可能だが、SCBラッチ・palette fetch・interleave・副作用時刻を含む独立試験が必要。P2 legacy実装ではSHRを明示的に未対応とし、P3でVGCとともに対応する方針を推奨する。無音・無描画だから不正なlegacy bus値を返してよいとはしない。

## 表示switchと色

| アドレス | 一次資料で確認した意味 | 制限・reset候補 |
| --- | --- | --- |
| C050/C051 | read/writeでgraphics/text | p74。値を書き込むのではなくアクセスに副作用 |
| C052/C053 | read/writeでmixed off/on | p74〜75。legacyの最後の4文字行はtext |
| C054/C055 | page1/page2。80STORE時はmain/auxの画面ページ選択にも作用 | p74、44〜45 |
| C056/C057 | lores/hires | p74〜75。80COL/AN3等と組み合わせる |
| C05E/C05F | **read/write**でAN3 clear/set | p74の表とp75のmode matrix。C05EはAN3=0でDHGRを許可する側、C05FはAN3=1で解除側。C046 bit5のAN3表示も関連 |
| C021 | bit7=1でcomposite monochrome、0でcomposite color | p82〜83。**RGB出力へ影響しない**。read値は意味を持たず、0や保存byteを仕様上のread値と断定しない |
| C022 | 上位4bit=text、下位4bit=background | p81。MAME reset F2は互換初期化候補、ROM 01の実機resetは、実機がないため確認できない |
| C034 | 下位4bit=border、上位はRTC制御と共有 | p81〜82、169〜170。MAME border reset 02は候補。border writeとRTC制御を互いに破壊しない |
| C029 | bit7 SHR、bit6 linearization、bit5 DHGR色、bit0 bank latch | p89〜91。MAME reset 01をROM 01実機確認済みと扱わない |

MAMEのvideo resetはtext、page1、80COL/alternate/mixed/DHIRES off、MONO=0、NEWVIDEO=01を使い、driver resetはtext color F2とborder02を設定する。これらはP2の互換初期化方針として採用できるが、Control Panelが設定を適用した後の色と電源/reset直後を区別する。

## 試験への引継ぎ

1. 912tick行の588/603/604境界と、238944tickのframe wrapを確認する。
2. counter、floating bus、renderer fetchのALIGN差を別々の期待値で確認する。status C019の極性はTN40を使う。
3. 同じtickのRAM write前後、PAGE2/HIRES/mixed切替前後、80STORE/aux選択を既知の異なるbyteで確認する。
4. HBL h0〜4とline199/200境界で、RAM値とCPU保持値を意図的に変えて読先を確認する。
5. C021がRGB画像を変えないこと、C034がRTC上位bitを壊さないことを確認する。
6. SHR未対応経路がlegacy値へ黙ってfall throughせず、未対応をログに残すことを確認する。

これらの候補を実装の回帰試験で満たしても、実機の全位相・composite信号・全opcodeのbus保持値が一致したことにはならない。
