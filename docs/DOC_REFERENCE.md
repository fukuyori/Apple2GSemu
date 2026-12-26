# DOC／Sound GLU資料対応

2026-12-23、tque3605。ROM01・NTSCのC03C..C03FとES5503を接続する際の根拠。一次仕様、資料間の相違、固定参照実装から採る互換方針を分ける。ROM内容や取得PDFは公開物へ含めない。

## 資料と画像照合

- Apple IIgs Hardware Reference、第2版（1989）。私有cache `tmp/Apple_IIgs_Hardware_Reference_HiRes.pdf`、SHA256 `F78804DF292FC62D33CA779CC8A54D2878141A0686D620BE8DC6C74C1B01368B`。印刷104〜108、110、114を画像で照合。対応PDF128〜132、134、138。`tmp/pdfs/doc-hardware*.png`。既存text cacheは画像PDFのため本文を含まず、仕様の根拠にしない。
- Apple Firmware Reference **Beta Draft 10/24/1986**、Appendix E E-8/E-9。既存`tmp/pdfs/iigs-firmware-cortland.pdf/txt`。C03Cのbit5/6が第2版と逆になっているため、ここは第2版を優先。
- [Ensoniq DOC ERS、Rev.1.0、June 25 1986](https://www.brutaldeluxe.fr/documentation/cortland/v4_13_EnsoniqDOC.pdf)。`tmp/pdfs/ensoniq-doc-ers.pdf`、SHA256 `B4EE347FEB58728BC7182D3E3B4677E8DD3649D725A49FA86CA7C4B50A2D5F3C`。12pages、印刷8/9（PDF9/10）のbit表とE0/E1本文を画像確認。OCRだけでbit幅を決めない。
- [Apple Technical Note 11、Ensoniq DOC Swap-Mode Anomaly](https://apple2.gs/technotes/tn-iigs-011/)、November 1988改訂。[Technical Note 23、Toolbox Use of DOC RAM](https://apple2.gs/technotes/tn-iigs-023/)、November 1988改訂。[Technical Note 30、Hardware Reference Updates](https://apple2.gs/technotes/tn-iigs-030/)、September 1990改訂を再読。今回TN30本文にC03Cの5/6逆転やE1 off-by-oneの訂正文は見つからなかった。
- [MAME固定revision](https://github.com/mamedev/mame/tree/8d21d5fd131a4382efb0144ca76be77fc57e3c14)、`src/mame/apple/apple2gs.cpp`、`src/devices/sound/es5503.cpp/.h`。BSD-3-Clause、R. Belmont。私有cache `tmp/3164-mame-apple2gs.cpp`、`tmp/doc-es5503.cpp/.h`。ソースの転用ではなく契約照合に使用した。

## C03C..F：第2版で確定する契約

| address | 内容 |
| --- | --- |
| C03C | bit7 busy（read-only）、bit6=1 Sound RAM／0 DOC、bit5 auto increment、bit4 reserved、low4 volume |
| C03D | data。RAM readは1回遅れるため先頭のdummy readを捨てる |
| C03E/F | 16bit pointerのlow/high。DOC内部register選択ではhighを無視 |

busy=1の間は待ち、0でaccessする。C03CのRMW、C03Dのindexed accessは資料が警告する。auto incrementはdata accessに結び付け、pointerを書いた時点で先回りさせない。RAMは専用64KiBでmain RAMと別、DOCのbank bitを使って128KiBの実在メモリを生成しない。

C03C volume読値、reserved読値、pointer carry/16bit wrap、busyの全clock phaseは上の説明だけでは確定しない。固定MAMEはC03C読値low5を1にし、pointerを16bit incrementする。これらは機体互換方針として記録し、volumeをreadbackできるとの一次保証にしない。

## ES5503：原本の基礎契約

32oscillator、各7register群。baseはfrequency low00、高20、volume40、sample60、table pointer80、controlA0、table size/resolutionC0。各群にoscillator0..31を加える。sampleはread-only。control bit0 halt、2..1 mode（free-run／one-shot／sync-AM／swap）、bit3 IE、high4 channel。table register bit6 bank、5..3 size、2..0 resolution。sizeは256から32768まで2倍刻み、pointerの下位page bitsはsizeに応じ無視する。

ERS印刷5は24bit accumulator、16bit frequency、scan rate=`CLK/(8*(N+2))`を説明する。slotはoscillatorごとに8clock、全N個のあと2slotのrefresh。IIgs固定参照のDOCclockはmaster/4なので、既存GS tick（master/2）では**1DOCclock=2ticks、1slot=16ticks**。CPU命令数やhost wall clockで音源時間を進めない。volume0でもscan/end/IRQは進む。

E0はbit7がactive-low pending、bits5..1がoscillator番号。ERS印刷9はreadでその要求をclearし次要求へ進むこと、bits6/0の読値1を明記する。E1の最小有効数1はreset default。ただし次節のencoding相違を残す。E2はA/D結果。ERSはreadで次変換開始、26cyclesと説明する。外部analogを与えない機体の入力値は別途モデル方針が必要。

## 原本と固定MAMEの相違・採用する契約

| 対象 | 原本・注意 | 固定MAMEの機体互換契約 |
| --- | --- | --- |
| E1 count | ERS印刷9とHardware108はN*2、32→64と説明するが、bitfieldは5bitsで矛盾 | `N=((value>>1)&31)+1`、read=`((N-1)<<1)|C1`。32個は3E。幅と最大数に整合するため採用 |
| sample順序 | ERSの図は加算後にaddressを生成する説明 | 現在accumulatorからfetch後に加算。halt中もfetch、zeroはsample registerへ入れない |
| IE off中の完了 | ERS印刷6はstatus保持し、IEを1にするとOIRへ送る | controlへの任意writeが該当pendingをclear。CPU halt自体はIRQやswapを発生させない |
| IRQの提示 | ERSは複数要求をFIFOと説明 | scan中に見つけたpendingを一つ提示、E0readまで保持。提示slotと同slotのreadはclearしない |
| AM | ERSの隣接pair説明 | odd oscillatorのsampleを次のhigher even oscillatorのvolumeへ渡す。odd自身の出力を加えない |
| reset | 原本から全registerの定数初期値は導けない | count1、scanは最初のE1writeまで停止。reset後のregister保持と長時間driftも持つ |
| ADC | 外部信号とconversion時間の契約 | IIgs callbackは80。無入力環境の注入方針であり実機電気値の保証ではない |

上表の採用は固定MAMEとの機能互換を狙う技術判断であり、一次原本を無条件に満たすとの主張ではない。実装が簡略化する範囲は実装文書に列挙する。未対応のモードを成功no-opにしたり、走査の代わりにIRQを即時固定生成したりしない。

MAMEのES5503 v3.0冒頭はscan・swap・sync・one-shot・IRQ・sampleの動作を**DOCGRADEで測ったIIgs挙動へ合わせた**と記す。apple2gs.cppのSound GLU節にも同じ試験由来の記述がある。一方、今回照合できた根拠はこの作者コメントとコードであり、DOCGRADE suiteの原本・測定生dataの公開先は検索範囲では特定できない。別製品の通過報告を独立した実測証拠の代わりに使わない。本作業で現物DOCの測定を行ったとは説明しない。

## GLUの細かい位相と実装範囲

固定MAMEは8clock slot内のread/writeを状態機械で処理する。busy中readのdrop、開始前writeの置換、遅いwriteのdrop、完了phaseの1write queue、mode/pointerの途中変更、直後の同register競合を区別する。通常busy待ちprotocolだけを実装する場合、これらを再現したことにしない。read latchとwrite dataは別、register readもGLU read latchを経由する。

電源投入RAM/registerの決定値、ADC入力、clock開始phase、競合の簡略方針は模型の選択であり、原本にない実機初期値として断定しない。event callback内でhost GS-TICKを再帰的に実行しない。外部DOC IRQは機体の他sourceとOR集約し、E0ackで他device IRQを消さない。

## 無音timerとswapの受入境界

TN23はvolume0のoscillatorがDOC RAM先頭pageをscanしてtimer IRQを作ると説明する。波形内zeroは早期完了を起こすため、PCM出力を捨ててもscanやIRQを停止してはいけない。TN11はodd→even swap時に最大1sample期間のzero-crossing出力が挿入されると説明する。状態engineを先行する場合も、後続PCM hookがこの期間を保持できる形にする。通常のeven→odd swapと混同しない。

可聴PCM、アナログvolume曲線、最高有効oscillatorの出力重み、filter、外部ADC入力などを、registerとtimerの機能試験だけで受入済みとはしない。動作・波形・IRQ・時間の検査結果は別々に記録する。

## 音源の細部の調査(2026-12-26、tque3886)

| 項目 | 資料から分かること | 今の実装 |
|---|---|---|
| swap時の余分な標本 | Technical Note 11: 奇数番から偶数番へ切り替わる時だけ、1標本以下の間、出力が中央値になる。逆向きでは起きない。固定MAMEの説明も同じ | 再現済み。偶数番は次の自分の番で起き、音はその次の番から出る。`tests/doc-mix.fs`の5番が、手で導いた期待値と照合する |
| 出力のフィルター | Technical Note 11: 出力のフィルターのため、約26 kHzの標本化で得られる忠実度を超えない。遮断周波数、次数、回路定数の記載はない | 専用のフィルターはない。合成と出力が毎秒26,320標本なので、約13.2 kHzより上の成分は出力に含まれない |
| registerの減衰 | 固定MAMEだけが、約1.5秒の間走査されなかった声のregisterを全bit 1にする。ERSの「dynamic」と「refresh」は外付けRAMの説明で、registerの保持時間の記載は見つからなかった | registerは失われない |

フィルターについて、[DOCの解説](https://git.applefritter.com/Apple-2-SW/ksherlock-iigs/wiki/Ensoniq-DOC)には「26 kHzのlow pass filter」とあるが、根拠は示されていない。[Csa2のFAQ](https://vincenzoscarpa.it/biblioteca/retrofaq/AppleIIFAQ/Csa2SOUND.html)の17.7 kHzは、本体ではなく自作ステレオカードの値。実機の周波数特性の測定は見つからなかった。

音の拡張端子のピン3(アナログ出力)のインピーダンスは、個体により4.5〜9 kΩの幅がある([Technical Note 9](https://apple2.gs/technotes/tn-iigs-009))。
