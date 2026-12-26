# IIe互換RGB描画

`src/video.fs` は物理slow RAMから560×192画素を描く。画素は0〜15のpalette indexであり、`GS-VIDEO-PALETTE` は16個のcellに `0xRRGGBB` を格納する。`GS-VIDEO-PICTURE` の先頭は左上、行幅は560 byte。border、raster進行、VBL、floating bus、C0xxのdispatchは別モジュールが担当する。このrenderer自身はCPU/bus cycleを進めない。

## 公開契約

| word / variable | 意味 |
| --- | --- |
| `GS-VIDEO-WIDTH` / `GS-VIDEO-HEIGHT` | 560 / 192 |
| `GS-VIDEO-PICTURE` / `GS-VIDEO-PALETTE` | indexed framebuffer / RGB palette |
| `GS-VIDEO-DRAW-BYTE ( y column -- )` | y=0..191、column=0..39の14画素を更新。範囲外は-4570をthrowし、画素を書き換えない |
| `GS-VIDEO-RENDER ( -- )` | 現在のswitch状態で全画面を更新 |
| `GS-VIDEO-CHAR-ROW ( code y -- bits )` | yの下位3bitの文字行。返値は7bit、bit6が左端 |
| `GS-VIDEO-TEXT-COLOR` | 下位byteはC022のモデル。bit7..4=文字色、bit3..0=背景色。初期値F2は互換表示の既定値で、実機reset値の主張ではない |
| `GS-VIDEO-MONO` | C021書込み値を保持する内部latch。このRGB rendererへは影響しない |
| `GS-VIDEO-FLASH` | 0/非0の点滅位相。時間・frame数の更新はraster担当。rendererでは時刻を進めない |
| `GS-VIDEO-RESET` | framebufferを0、TEXT-COLORをF2、MONO/FLASHを0へ。MMU switchは変更しない |

ローダーはGS vocabulary内、DECIMALで `font.fs`、`video.fs` の順に読み込む。内部wordも `GS-VIDEO-` prefixを付ける。MMU公開状態へraw `!`した値は次のDRAW/RENDERで直ちに使われ、mode cacheは持たない。

## 画面と読出し

| mode | 条件と読先 |
| --- | --- |
| 40桁text | TEXTまたはMIXEDのy>=160。E0 mainの1文字を横2倍 |
| 80桁text | textかつ80COL。E1 auxが左7画素、E0 mainが右7画素 |
| LoRes | 非textかつ非HIRES。1byteの下位nibbleは上4行、上位nibbleは下4行 |
| Double LoRes | LoResかつDHIRES/80COL。auxの7画素、mainの7画素。aux色は1bit回転 |
| HGR | 非textかつHIRES、DHIRES/80COLの双方成立を除く。7bitを横2倍、隣接bitとbit7/列位相でartifact色を選ぶ |
| DHGR | 非textかつHIRES/DHIRES/80COL。aux→mainのserial bit列を4bit色群として描く |

`GS-SLOW + address` がE0、`GS-SLOW + 65536 + address` がE1。CPUのfast bank、RAMRD/RAMWRT、language-card mappingを経由しない。MMU shadowによりslow RAMへ書かれた結果を読む。PAGE2（`GS-MMU-STATE` bit6）が1かつ80STOREが0ならtext/LoResは0800、HGRは4000を基点にする。それ以外は0400/2000。80STORE時のCPU書先選択はMMUが担当する。

textは `((row & 7)*128 + (row/8)*40)`、HGRは `((y & 7)*1024 + ((y>>3)&7)*128 + (y>>6)*40)` を基点へ加える。MIXEDはy=159までgraphics、160からtext。HGR/DHGRの隣接byteは同一40-column行の内側だけを参照し、行端で次のRAM行へ連結しない。

## 根拠と精度

Apple IIgs Hardware Reference第2版p81、Figure4-13/Table4-11を画像で読み、C022の文字／背景nibbleを確認した。p83 Table4-13脚注はC021 bit7がRGB出力へ影響しないと明示するため、MONOによるRGBのHGR/DHGR白黒化は行わない。p83のreadはmeaninglessという注記もあり、この内部latchはCPU readbackの保証を意味しない。C034 borderはframebuffer外のraster/出力側で扱う。

画面のアドレス配置・文字／artifact算法は、指定参照 `D:/home/source/forth/apple2e/src/video.fs` のMIT実装を適応した。これは16色RGBの互換モデルであり、実機composite waveform、実測RGB電圧、filter、全artifactの色再現を証明するものではない。

16色のRGB値は、Apple IIgs TN63 Table 1の固定色を使う(2026-12-26)。文字、文字の背景、LoRes、HGR、DHGR、外枠が同じ`GS-VIDEO-PALETTE`を共用し、同じ色番号は同じ色になる。値の一覧は[BORDER_REFERENCE.md](BORDER_REFERENCE.md)。以前はIIe由来のNTSC近似色を使い、外枠と違う色になっていた。

`GS-VIDEO-CHARSET! ( address -- )`に文字ROMの先頭2,048 byteを渡すと、以後はその字形を使う。プレイヤーは`roms/344s0047.bin`(Mega II、`-CharacterRom`で変更可)があれば読み込み、なければ次の代用fontを使う。ROMでは数字と大文字の最下行が空き、40..5FのMouseTextも実物の字形になる。点滅と反転の規則は固定MAMEの`get_text_character`(BSD-3-Clause)で確認した。点滅の位相は代用fontと同じ。使うのは先頭のUS文字だけで、LANGSELによる切替はしない。ROMは登録しない。

`src/font.fs` は指定参照のa2rs由来ASCII128字fontを使う。字形はMega IIの文字ROMと異なり、大文字も8行すべてを使うため上下の行と接する。ALTCHARの60..7Fは互換小文字だが、40..5FのMouseText図形は未実装でinverse uppercaseへfallbackする。実機MouseTextや各地域ROM glyph、SHRを本rendererの実装済み範囲へ含めない。ROMから抜いたfontは同梱していない。

著作権・許諾は [apple2e-MIT.txt](../licenses/apple2e-MIT.txt) と [a2rs-MIT.txt](../licenses/a2rs-MIT.txt) に保持した。両ファイルは指定参照のLICENSE/noticeを変更せず複写している。

## 検証

PowerShellで `./scripts/test-video-render.ps1` を実行する。renderer自身の出力を期待値として生成せず、手製の文字A/Bの行、inverse/FLASH、小文字行、LoRes色、HGR隣接bit、DHGR4bit群の全16色と奇数列位相を使う。0400/07F7、2000/3FF7とPAGE2のアドレス境界、40/80桁、80STORE、MIXED159/160、最終画素、範囲外throw、C021のRGB非影響、fastRAMがslow表示へ混入しないことを検査する。全画面の単色text、LoRes上下色、白DHGRは画素ごとに期待値を照合する。

2026-12-18、担当のSigma SHA256 `3DB5BC44453C595850889D1D4B12E721B92787A10CE032785CDD4DAD743779EA` とメインの最適化済み `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82` で323076 checks PASS。これは手製fixtureと互換モデルの確認であり、ROM起動や実機画像比較の結果ではない。raster結合と更新順の検証は [VIDEO.md](VIDEO.md) に分けて記録する。
