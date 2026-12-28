# ROM01未搭載ROM bankの資料対応

2026-12-23、tque3616。RAM probeの先へ進んだROMが642628命令後、FF:A687からF8:0006をreadしてGS-UNMAPPEDで停止した時点の契約照合。実ROMを増設したり、F8をFE/FFのaliasにしたりしない。

## 一次資料と対象構成

Apple IIgs Hardware Reference第2版（1989）、印刷29/30（PDF53/54、図3-2）と印刷52（PDF76）を画像で確認した。私有cache `tmp/Apple_IIgs_Hardware_Reference_HiRes.pdf`、SHA256 `F78804DF292FC62D33CA779CC8A54D2878141A0686D620BE8DC6C74C1B01368B`。画像`tmp/pdfs/rom-hardware53.png`／`rom-hardware54.png`／`ram-hardware76.png`。

印刷29は最上位16bankをFPI制御のROM領域とし、original機の内蔵ROMは最上位128KiB、1MB世代は256KiBと区別する。図3-2ではoriginal機のFE/FFだけが内蔵ROM、F0..FDは拡張領域を示す破線である。印刷52はoriginal機の追加ROM範囲がF0..FDであり、拡張カードにbank address latch／decoderが必要と説明する。

したがって、選定済みROM01・128KiB ROM・拡張ROMカード非搭載という機体では、F0..FDに読出すROM本体は存在しない。ここを00のROM配列やFE/FFのコピーで埋める根拠はない。一方、このmap図だけでは空bank read byteの確定値や全accessの電気位相までは決まらない。

## 固定MAMEでのROM01とROM03の差

[MAME固定revision](https://github.com/mamedev/mame/tree/8d21d5fd131a4382efb0144ca76be77fc57e3c14)の`src/mame/apple/apple2gs.cpp`（BSD-3-Clause、R. Belmont）、私有cache `tmp/3164-mame-apple2gs.cpp`を読み取り照合した。コードは転用しない。

基本mapは全addressのreadを`floatingbank_r`、writeをignoredとしてから、実在するRAM/ROM/IOを重ねる。ROM01はFE:0000..FF:FFFFが実ROMで、F0..FDには基本mapが残る。`floatingbank_r`は65816 bank registerがbusへ残るという方針で**address bank byte**を返す。F8:0006ならF8であり、videoのfloating bus byteや前回の任意data byteを返す契約ではない。

ROM03ではFC..FFへ256KiB ROMを追加mapし、拡張メモリがある時にF0..FBをFFとして返す経路がある。ROM01へこのnop-read FF経路を一律適用しない。空ROMのreadを常に00/FFにする根拠は今回のROM01固定参照からは得られない。

## 今回の提案契約

既定のROM01／拡張ROMカード非搭載というscopeを維持して、**F0..FDだけ**にbankbyte read／write ignoredを接続する。FE/FFの実ROM配列・内容・read-only mapは変更しない。80..DF、E2..EF等の他の穴は今回まとめて対応せずstrictを維持する(80..DFは2026-12-28に[対応](UNPOPULATED_RAM_REFERENCE.md))。E0/E1の既存low-speed RAM/IOも変更しない。搭載RAM/ROM容量は増やさず、他bankへのaliasも追加しない。

この処理は空ROMの機体bus応答であり、ROM probing結果を定数で書き換えるHLEではない。ROMが実際にread/writeし、その結果を自己判定する。新しい拡張ROMカード製品や追加ファイルを選ぶ必要はないため、既存機体の技術的な接続判断として扱える。物理拡張ROMカードを後から接続する際は、既存の空bank handlerへ実ROM decodeを重ねる別作業となる。

readbankbyte／write ignoredの細部は固定MAMEとの機体互換方針であり、今回original ROM01実機の空slot電気値を測定したとは説明しない。

## clock classと検証

固定MAMEの`fpi_cycle_type`はbank>=F0をCYCLE_FASTへ分類する。図3-2もこの領域をFast ROMと表すため、既存エミュレータでは空F0..FDを**fast-ROM class0**に分類する案が整合する。RAM holeのclass3とは異なり、既存clockモデルのROM側を通す。未搭載addressでもbus accessのcycles/ticks・trace・event処理を省略しない。全体のslow動作設定は既存clock contractに従う。

一次資料のmap表だけで空bankの全refresh／access phaseを保証するわけではなく、class0のphaseは固定参照と既存clockモデルに合わせた互換契約とする。

試験ではF0..FDの全bank、offset境界、write後readが不変、FE/FF実ROM全byte不変、class0のclock進行、既存RAM hole wrapperとの接続順を確認する。F8 read通過だけを拡張ROM・OS起動完了と扱わない。


## 実装APIと検証結果

`src/unpopulated-rom.fs`のGS-EMPTY-ROM-RESET/ATTACHで観測初期化とF0..FD mapを行う。dispatchはbus I/O wrapper、実アクセスはclass0。machineはMMU reset後にUNPOP→EMPTY-ROMで一度chainを構築する。topの同一wrapper再attachだけが安全で、下層を再attachする際はMMU resetから再構築する。任意順再attachを支持したとは扱わない。

独立4523199検査成功。対象全bankとC0xx、搭載全memory不変、FE/FF実ROM保持、他holesのstrict、clock/event/traceとwrapperの両初回順を検証した。ROMは642820命令でE1:C0E0 readへ進む。F8:0006/0007の2readを記録。可変RTC実行と固定秒2回の同じ停止、1命令/空traceの上限終了も確認した。IWMが次の接続対象。
