# C02B・Rポート・MCUからのホストreset照合

2026-12-23、#3592追加調査。実装変更なし。本文の数値はROMデータの転載ではない。

## C02B LANGSEL

一次資料は Apple IIgs Firmware Reference Manual、**Beta Draft 10/24/1986**、Appendix E **E-5 / PDF167**。`tmp/pdfs/c02b-firmware.png` を画像で確認した。確定版またはROM01固有の保証と取り違えない。

| bit | 意味 |
| --- | --- |
| 7..5 | character-generator language select。0=US/Dvorak、1=UK/US、2=French/US、3=Danish/US、4=Spanish/US、5=Italian/US、6=German/US、7=Swedish/US。斜線の前後はprimary/secondary |
| 4 | NTSC=0、PAL=1 |
| 3 | primary language=0、secondary=1 |
| 2..0 | 書込みは0とする |

これは言語・映像設定を保持するレジスターであり、busy/readyではない。資料中の`DFB 0`はレジスターアドレスを組み立てるlistingであり、実機reset値0の証明には使わない。

参照実装 `tmp/3164-mame-apple2gs.cpp`（BSD-3-Clause、R. Belmont）は、readで保持LANGSELを返し、writeで`data & F8`をvideoへ渡す。`tmp/3105-apple2video.cpp`のsetterも値を保持し、E8部分の変更を表示更新へ反映する。getterによるreadにはclear/ack副作用がない。C02B write自体によるPAL/NTSC走査タイミング変更の実装保証は、これらのsetterからは得られない。

Hardware Reference第2版 p78..80 / PDF102..104 のtext表示節を画像で照合したが、この節はSETALTCHAR等を扱い、LANGSELのreset全byte表ではない。今回の資料からC02B電源時/ホストreset時の実機値を確定できていない。US/NTSC/primaryを選んだ機体モデルなら初期値00は各フィールドから導出できるが、これは**機体設定方針**として採用する値。ROM01で必ず00になるとの断定はしない。write後は保持値をreadし、hostresetで無根拠に0へ戻さない。

## Rポート D0..DF

一次 Mitsubishi M50740-XXXSP、1984 data book **p3-12 / PDF49** の(5)〜(8)とFig9/10を`tmp/pdfs/m50740-rport49.png`で画像確認。OCRのCE対象`00..0F`は誤読で、原本は**D0..DF**。

- Rは4bitのI/O expander用多重化bus。phi=highでアドレス、lowでデータ。CE=low時だけ有効。
- write時はR/W=low、外部expanderにデータを出力する。内部RAMとして書き込んだ値を保存する根拠はない。
- 通常phiはoscillator/4、CE=low時はoscillator/8。p3-14 / PDF51もexpander転送のための余裕時間と説明する。
- よって該当bus accessを通常の1 MCU cycleから2 cyclesへ延長する契約なら、追加は4 oscillator clocks。既存機体のoscillator1clock=4 GS ticksでは、**accessごとに+16 GS ticks**。RMW等の複数accessは回数を区別する。命令全体を一律2倍にはしない。

[Neil Parkerの二次資料](https://llx.com/Neil/a2/adb.html#external)はIIgsのR pinsは未接続、4bitからCPU byteへのmappingをMitsubishi資料は示さないとする。今回読んだ一次資料も、未接続IIgsで読める全8bitの電気値を確定していない。

MAME pinned revision `8d21d5fd131a4382efb0144ca76be77fc57e3c14`の`src/devices/cpu/m6502/m5074x.cpp`はD0..DFをmapしない。IIgs側にも当該map overrideはない。追加取得した`src/emu/addrmap.cpp`のaddress_map constructorsは`m_unmapval(0)`。したがって**MAME互換の未接続R入力は00**。writeにも保持先がない。これはMAMEのunmapped input方針であり、実機ピンが00を保証する一次根拠ではない。固定ReadVersion応答とは区別し、R入力の注入方針として利用者の選択対象にできる。レモンが#3599で選択1を承認し、00入力・write保持なし・各access+16GS ticksを実装した。

## P2.5からのホストreset

二次Neilの配線表ではP2.5はIIgs /RESET。MAME `apple2gs_state::adbmicro_p2_out`では、falling edgeで以下を処理する。

- A2 bus reset、main CPUのRESET assert。accelerator搭載時はそのreset。
- NEWVIDEO=41、banklatch=bank1。
- LC=ROM read、bank2、write-enable、prewrite解除。
- INTCXROM、SLOTC3ROM、INTC8ROM、80STORE、ALTZP、RAMRD、RAMWRT解除。
- video `scr_w(0)`、`res_w(0)`、IRQ mask=0、関連bank再構成。

rising edgeはmain CPUのRESET clear。CPUだけresetする参照契約ではない。これはMAMEが選んだboard reset集合であり、全項目が一次資料の明示値という意味ではない。

Hardware Reference第2版 **p38 / PDF62** を画像で確認：IIgs power/resetでLCはROM読み出し・RAM書込み許可・bank2になる。**p22 / PDF46**ではShadow registerはresetでclear、Speedもresetでclear（power bit6の世代差は別途p23）。したがってCPU-RESETのみでは、少なくとも一次で明示されたLC等のreset効果を満たせない。逆にMAME callbackはShadow/Speedの全初期化を行うものではなく、callbackの内容を一次全reset表の代用にできない。

現在の資料ではP2.5の電気ネット全体と各ICの全reset latchを網羅できていない。通常の実装案は安全なhost命令境界でreset assertを反映し、assert中もMCU/video/timerを進め、release時のCPU reset vector fetchの前に根拠のあるboard latch resetを適用すること。RAM全消去やMCU POWER-ON再実行は含めない。追加するswitchは一次確認済み集合とMAME互換集合を分け、原本不足の全レジスター初期化を架空に補完しない。

## 資料指紋・参照先

- Firmware Beta PDF SHA256 `8727F7296D2ADDEF2960F3F149FF4010F15AF8AEEC6E40468E122DA371A0CC40`。[取得元](https://mirrors.apple2.org.za/Apple%20II%20Documentation%20Project/Computers/Apple%20II/Apple%20IIGS/Manuals/Cortland%20Documentation/Volume%202/v2_01_AppleIIGSFirmwareReferenceManual.pdf)
- Hardware Reference第2版 SHA256 `F78804DF292FC62D33CA779CC8A54D2878141A0686D620BE8DC6C74C1B01368B`。画像cacheは`tmp/pdfs/reset-hardware22.png`、`reset-hardware38.png`、`lang-hardware-102..104.png`。
- Mitsubishi 1984 PDF SHA256 `A06AA39388AA5FD2B7902BC83E486DAAE23AFF7FB54386254684EC1184B96304`。[取得元](https://bitsavers.trailing-edge.com/components/mitsubishi/_dataBooks/1984_Mitsubishi_Single_Chip_Microcontroller.pdf)
- MAME参照はBSD-3-Clauseの表示を確認して使用し、コードのコピーはしていない。追加cache `tmp/mame-addrmap.cpp`、`tmp/mame-emumem.cpp`、`tmp/mame-emumem.h`。ROM bytesや私有PDFは公開物に含めない。


## LANGSEL08の互換描画

固定参照`tmp/3105-apple2video.cpp`の`get_text_character`（約633行）は、IIgsでbit3=1なら`(LANGSEL >> 5) * 0x100`を文字codeへ加える。LANGSEL00と08はともにbank0。既存のUS互換fontの範囲では08を同じ字形として描画する。元font自体がMega II ROM一致を保証していないため、この変更も実機字形の完全一致を保証しない。PAL・他language選択のstrictは維持する。Dvorak keyboard入力変換の検証とは別である。

文字codeパターンを含む全画面について00/08の画素一致を試験し、LANGSEL試験107799検査が成功した。選択を00へ書き換える処理は行わず08を保持する。
