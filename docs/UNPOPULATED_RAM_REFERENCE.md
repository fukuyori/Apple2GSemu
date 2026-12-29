# 未搭載RAM領域と拡張カードghostの資料対応

2026-12-23。ROM初期化が436581命令後、FF:0309から7F:0000へwriteし、GS-UNMAPPEDで停止した時点の追加照合。停止を通すためにRAMを増設したり、bank7Fだけを特例扱いしたりしない。

## 現在の機体仕様

[SPECIFICATION.md](SPECIFICATION.md)は高速RAM **4MiB**、低速E0/E1 RAM128KiBとDOC RAM64KiBは別領域としている。現在の高速配列はlogical00..3F。特定RAMカードのghost aliasは[HANDOFF.md](HANDOFF.md)で従来の対応範囲へ含めていない。

この論理容量の指定だけでは、拡張カードのchip構成・MSIZE・decode方式、未搭載bankのread値は一意に決まらない。『7Fには実RAMがない』と『7Fへのwriteに機体上の効果がない』も、ghostがあり得るので同じ意味ではない。

## 一次資料の根拠

Apple IIgs Hardware Reference第2版（1989）、印刷49〜53（PDF73〜77）、図3-8/3-9を画像照合した。私有cache `tmp/Apple_IIgs_Hardware_Reference_HiRes.pdf`、SHA256 `F78804DF292FC62D33CA779CC8A54D2878141A0686D620BE8DC6C74C1B01368B`。画像は`tmp/pdfs/ram-hardware73.png`、`ram-hardware74.png`、`ram-hardware76.png`、`ram-hardware77.png`。

印刷49はoriginal IIgsの内蔵256KiBと、1MB世代の容量を区別する。印刷52は拡張カードのRAM chip row幅とMSIZE、row select信号の関係を説明する。partially populated cardには穴ができ、カード側でaddress decodeを変更できる場合もある。

図3-9は**1MiB拡張カード**を例示し、搭載RAMの繰返し像をghostとして示す。original機では実拡張RAMが02..11にあり、それより高いbankは対応する低bankを再参照する。印刷52本文は4MiBカードについてもdecode範囲外で低bankを再参照すると説明する。従ってghostはreadだけではなく同じ実RAMへのaddress aliasとして扱う必要がある。

この節は、どの拡張カードでも穴のreadが00/FF/最後のdataになるとは保証していない。カード未搭載時のread byteと、部分搭載カード内部の穴を一つの共通定数で説明しない。RAM検出を進めるときは、aliasの有無を含む機体契約を先に決める。

## 固定MAMEの具体的な処理

[MAME固定revision](https://github.com/mamedev/mame/tree/8d21d5fd131a4382efb0144ca76be77fc57e3c14)の`src/mame/apple/apple2gs.cpp`（BSD-3-Clause、R. Belmont）、私有cache `tmp/3164-mame-apple2gs.cpp`を読み取り照合した。

基本mapは全addressのreadを`floatingbank_r`、writeをignoredに置く。`floatingbank_r`はaddressのbank byteを返す。これは65816 bank registerが浮いたdata busへ残るという参照実装の方針であり、videoのfloating bus byteとは別。例えば7F:0000なら7Fを返す。ROM03では拡張カードがある時の未搭載領域にFFを返す経路もあり、ROM01へ一律流用しない。

### ROM01、MAME RAMsize=4MiBの計算

MAMEの4MiB指定（この容量域では低速RAMを含めない）について、ソースの式を評価した結果：

| 項目 | 値 |
| --- | --- |
| motherboard fast RAM | 020000 bytes |
| requested fast RAM end | 3FFFFF |
| expansion amount | 3E0000 bytes |
| expansion ghost mask | 3FFFFF |
| ghost handler開始 | 420000 |
| ghost handler終了 | 7FFFFF |

7F:0000ではhandlerの相対offsetが3D0000。mask後にmotherboard分020000を加え、**3F:0000へalias**する。したがってfixed MAMEのこの構成では、7F:0000へのwriteはignoredではなく実RAM3F:0000を変更し、readも同じRAMから取得する。

40/41bankは搭載容量の外、ghost handlerの開始より前なので、基本mapのbankbyte read／ignored writeが残る。ghost handlerの中で算出した物理offsetが容量外なら、ROM01では元bank byteを返しwriteを無視する。

これは固定MAMEの容量指定を評価した結果であり、全4MiB市販カードの実測結果ではない。特に『高速合計4MiB』と『拡張カードだけ4MiB』は異なる。後者はoriginal機の内蔵高速128KiBを加えて高速合計4.125MiBになり、現在の論理4MiB仕様と一致しない。

## 採用の選択肢

1. **論理4MiBを維持し、未搭載bankはbankbyte read／write ignoredとする。** 特定カードのaliasを作らず、現在のscopeを保つ最小の互換方針。bank7Fだけでなく定義した未搭載領域全体に同じ契約を適用する。readbankbyteの根拠はMAMEの空slot基本mapであり、MAME4MiB構成の完全再現とは呼ばない。
2. **固定MAME4MiB構成のghost decodeも採用する。** 7F→3Fなどのaliasと40/41の穴を追加し、搭載RAM外writeが搭載RAMを変えることを仕様化する。RAM検出のalias試験と、他bank保持・MMU/shadow/timingとの結合試験が必要。従来scope外の拡張カードdecodeへ対象が広がる。
3. **物理的な拡張カード構成を指定して再現する。** 製品・搭載量・decode仕様を選び、original128KiB fastとの合計を再定義する。現在の4MiBという数字だけから特定製品を推測しない。単なる起動停止の解消より広い作業になる。

初期目標のROM/OS実行と既存の論理4MiB仕様を優先するなら、選択肢1を推奨する。ただしこれは機体read/write応答の新しい方針であり、7Fwriteを無条件にignoredとする一次保証が得られたからではない。既存scopeと矛盾しない技術的選択としてrootが判断できるか、利用者が物理カード再現を意図しているかを区別する。容量や特定カード再現の方針を変える場合は、レモンの判断事項として選択肢・影響を提示する。

strict停止を残したままでは、RAM検出で未搭載addressへprobeするROMを先へ進められない。一方、ROMのRAM容量結果だけを定数で置き換えたり、probe先を実RAMへ無根拠にmapしたりする案は採らない。

## 検証案

選択1なら搭載範囲終端、未搭載先頭/終端、bank別read、ignored write後に00..3F/E0/E1/DOC/ROMが不変であること、bus traceとaccess timingを検証する。選択2なら7F→3Fを含むalias表、穴40/41、搭載高速容量の数え方を追加する。いずれもread値・write効果・容量・alias・clock classを別々に試験し、ROMの実RAM検出結果を記録する。


## 今回の採用結果とclock class

rootは既決定のlogical高速4MiB・特定カードalias対象外というscopeを保つ技術判断として、選択肢1を採用した。今回追加する範囲は**40..7F bank**だけ。readはaddress bank byte、writeは保持先へ書き込まず、bus access自体は完了する。搭載00..3Fの実容量や配列を増やさず、7F→3Fなどのghostも追加しない。80..DFや他の未対応領域を一括してこの方針へ変えない。これは厳密なMAME RAMsize4MiB構成の再現ではない。

clock classは既存のfast-RAM class3を適用し、未搭載addressへのaccessにも既存のrefresh競合phaseを通す。write ignoredは無時間の操作ではない。GS-MMUのslow設定とGS-COMPAT-ENDを経由し、guest cycles・ticks・event進行は通常どおり記録する。

根拠として固定MAMEの`fpi_cycle_type`は、通常の非ALLBANKS時、bank02..7Fを**実際のRAM搭載の有無に関係なく**CYCLE_RAMへ分類する。address decodeによるbus read/write効果とFPI側のcycle種別は別の判断である。ただし、今回画像照合したHardware第2版の拡張RAM節は、未搭載40..7Fへ既存class3の全refresh phaseを適用することまで保証していない。したがってこのclock分類・phaseは固定参照と既存clockモデルに合わせる互換契約であり、ROM01未搭載bankの全実機波形と一致したとの主張にはしない。

試験では40..7Fのbankbyte、write後の搭載RAM不変、class3によるrefresh前後のtick進行、slow設定時のcycle、event callback進行を分けて確認する。受入結果はmainの実装・検証記録へ記す。


## 実装APIと検証結果

`src/unpopulated-ram.fs`のRESETは観測counterだけを初期化し、ATTACHで40..7Fをbus I/O wrapperへ登録する。対象addressを先に判定するため、40:C03C等をDOCへ誤decodeしない。class2はbus dispatch用、実アクセスはclass3。通常BUS操作でbank byteを返すが、debug PEEK/POKEは実RAMではないためstrictのまま。

独立4525247検査成功。対象全bank、搭載fast/slow/DOC/ROM全byte不変、範囲外strict、MMU更新、refresh・event・trace・wrapper再構築を含む。MMU566、shadow395149回帰成功。ROMは642628命令でF8:0006 readへ進み、空RAM read128/write128を記録。固定秒2回で全state/device記録一致。RAM容量の検出結果を定数で注入していない。

## 80..DFへの拡張(2026-12-28、レモンの指示)

Silpheedで、タイトルより前にReturnを押すと-4502で止まった。ゲームが`DisposeHandle`へ無効な値`5202:00E0`を渡し、ROMの`FF:0EB8`がそれを調べる途中で`C7:AEB9`を読んだため。

無効な値を渡すのは、ゲームの誤りだった(2026-12-29、#4155)。確保したハンドル(`E0:63C0`)は`02:5987`(下位)と`02:5989`(上位)に入っているが、途中で終わる時の処理(`02:522F`)は、1ワードずれた`02:5989`と`02:598B`を読む。`02:598B`は利用者ID(`5202`)なので、`5202:00E0`になる。エミュレーターの値の誤りではない。

80..DFも、readはbank byte、writeは無視とした。固定MAMEの基本map(`floatingbank_r`と`nopw`)と同じ。上の「今回追加する範囲は40..7Fだけ」は、この節で置き換える。実機の値は、実機がないため確認できない。

アクセス時間はclass0(RAMの更新待ちなし)とした。固定MAMEの`fpi_cycle_type`は、通常時、bank80以上をCYCLE_FASTに分類する。40..7Fのclass3とは異なる。

E2..EFは従来どおりstrictで、PEEK/POKEもstrictのまま。`tests/unpopulated-ram.fs`が全bankの読み書き、搭載RAM・ROMの不変、時間を、`tests/unpopulated-rom.fs`がE2..EFの停止を確かめる。
