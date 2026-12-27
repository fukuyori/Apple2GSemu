# C034 border の色と時刻モデル

2026-12-23、資料タスク3652・実装3658。3110に含まれるborderの資料照合・採用設計とmodule契約。active640×200 RGBの合成面とは別に扱う。Sigma binaryは変更していない。

## 読んだ資料

| 資料 | 確認した箇所 |
|---|---|
| Apple IIGS Hardware Reference 第2版 | 印刷62、81〜83、58、89〜98。Table4-3、4-12、4-13と本文を原本画像で確認。C034、RGB/compositeの違い、SHR/legacy高、scanline開始の説明 |
| [Apple IIGS TN63: Master Color Values](https://apple2.gs/technotes/tn-iigs-063/) | Jim Luther、1989-07、Dave Lyons改訂1991-05。Table1がC022/C034とSHR master colorの対応を明記 |
| [Apple Developer CD March1993 Technical Notes集](https://downloads.reactivemicro.com/Users/Grant_Stockley/Apple%202%20Tech%20Notes%201993%2003.pdf) | PDF326ページのTN63/Table1を画像化してHTML版と照合。PDF SHA256=`997C7D204F025AFFE980F422CAFED8D88BE40DE118472A76ED93656E9B932770` |
| [Apple TN39](https://apple2.gs/technotes/tn-iigs-039/) / [TN40](https://apple2.gs/technotes/tn-iigs-040/) | 1989-07改訂。SHR200lineでもC019/VBL IRQはline192。blank状態、表示域、borderを同じ判定へまとめない |
| [Cortland Custom ICs、Wayne Lowry、1986-02-14](https://www.brutaldeluxe.fr/documentation/cortland/v5/Cortland%20Custom%20ICs%20-%20Wayne%20Lowry%20-%20Preliminary%20notes%20-%2019860214.pdf) | pp38〜39。C034/RTC共有、16色、compositeだけのmono制御、HBL中のVGC fetch。初期草稿であり、reset色などを後年実機の保証にしない |
| [固定MAME apple2gs.cpp](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/mame/apple/apple2gs.cpp) / [apple2video.cpp](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/mame/apple/apple2video.cpp) | palette_init、C034 read/write、border更新、crop、partial rendering。BSD-3-Clause/R. Belmont表示を確認。第三者コードは移植しない |
| [MAME PR15247](https://github.com/mamedev/mame/pull/15247) / [issue16099](https://github.com/mamedev/mame/issues/16099) | source入りvideo試験と実機比較、位相修正の背景。MAMEの全cropやROM01全silicon phaseを一次仕様に格上げしない |

画像はGit除外の`tmp/pdfs/border-colors62.png`、`border-hardware-105.png`〜`107.png`、`border-tn63.png`。Hardware/Custom ICs/固定MAMEの指紋は [SHR_REFERENCE.md](SHR_REFERENCE.md) と同じ。

## C034 の一次契約

Hardware p81〜82はC034のlow4bitをborder色、upper4bitをRTC制御とするread/write registerと説明する。色はSHR palette RAMから選ぶのではなく、16個の固定色番号から選ぶ。RTC操作でlow4bitが変われば、その値は実際のborder更新でもある。border処理はRTCへの同じwriteを消さず、read時もRTC状態との合成を維持する。

Hardware p83のC021 monochromeはcomposite出力だけへ作用し、RGB出力には影響しない。text時のcompositeは色信号を除き、borderも灰階となる。RGB rendererへその灰階変換を入れない。実装対象をRGBとする限り、NTSCのchroma phase、burst、analog encoder/monitorの復調をこの色表だけから再現した扱いにしない。

## 固定色表

TN63 Table1はborder/text/backgroundをSHRと同じ色へ合わせるための12bit値を公開している。RGB32は各nibbleを17倍する既存SHRと同じデジタル表示方針を使う。

| C034 low4 | TN63 master $0RGB | RGB32 |
|---|---|---|
| 0 | 000 | 000000 |
| 1 | D03 | DD0033 |
| 2 | 009 | 000099 |
| 3 | D2D | DD22DD |
| 4 | 072 | 007722 |
| 5 | 555 | 555555 |
| 6 | 22F | 2222FF |
| 7 | 6AF | 66AAFF |
| 8 | 850 | 885500 |
| 9 | F60 | FF6600 |
| A | AAA | AAAAAA |
| B | F98 | FF9988 |
| C | 1D0 | 11DD00 |
| D | FF0 | FFFF00 |
| E | 4F9 | 44FF99 |
| F | FFF | FFFFFF |

2026-12-26、画面の本体も同じ表に揃えた。以下の2段落は、外枠だけに固定表を使っていた時の記録。

固定MAMEはこのmaster表と全16色一致する。既存`GS-VIDEO-PALETTE`はIIe由来のNTSC近似色であり、この固定RGB表ではない。例えば番号2は既存604EBDに対してTN63は000099、5/Aは既存の同じ9C9C9Cに対して555555/AAAAAAと区別される。border専用固定表を新設する方針を推奨する。SHR RAM palette変更や既存legacy近似paletteの変更でborder色を動かさない。

TN63はC022にも同じ対応を定義するが、既存legacyの画素色全体の訂正とborder timelineの実装を一つの変更へ無条件に広げない。両者の違いは検証時に説明できるようにする。

## border・blank・crop の区別

一次資料が保証するのは、borderがtext/graphics表示領域の周囲を囲みC034の固定色で選べること、legacyの192lineとSHRの200line、RGBとcompositeの制御の違いである。Hardware p58はscanline開始を右border開始と呼ぶ。C019のVBLはSHRでもline192から立つため、VBL=1を理由に最後8lineのactive SHRをborderで上書きしない。

固定MAMEは一水平期間をright-border6/blank13/left-border6/active40 cyclesと説明する一方、screen内部ではcropのためleft borderから始まる別raw原点を使い、borderをscreen activeとして数える。sourceにもhardwareのHBL位置と異なるため補正が必要と注記される。hostの`screen().hblank()`やcrop端をそのまま機体のblank信号に使わない。

固定MAME viewportは左右32dot、上16line、下16lineをSHR640×200へ加えた704×232。これはoverscan/cropモデルであって、Appleの固定モニター有効画素数の仕様ではない。既存hostの任意margin16やaspect黒帯とも別である。

RGBのH/V blank全域にborder色が常時出るか、どの瞬間にDACがblankされるか、sync pulse中の電気レベルまでを今回の一次表から確定できる資料は得られていない。二次FAQにはRGBでsync期間にもborderが出るという説明があるが、dot clockや解像度の説明が混在するため実装の一次根拠にはしない。**推奨範囲は選択した可視crop内のデジタルRGB border**。crop外のHSYNC/VSYNC/blank波形はこのmoduleの保証に加えない。これにより追加の実機測定を待たず、3110のborder色と途中変更を実装できる。

## 推奨する独立timeline

新moduleは色番号の時間履歴とborder rasterを所有し、pixel/SCB/palette/IRQのengineを変更しない。既存active RGB640×200は入力の一つとし、frame末尾のC034一色でmarginを塗る処理から分離する。

推奨API（新設する責務であり、現在存在する語の宣言ではない）:

| 操作 | 責務 |
|---|---|
| reset(now,index,mode) | current色、現在のmode、次の有限captureを初期化。初期色2は既存互換方針であり実機power-on保証とはしない |
| to(now) | nowまでのraster sampleを旧色/旧modeで確定。時刻は単調。CPU bus/GS-TICKを追加しない |
| color!(index,now) | to(now)後にlow4bitを更新。RTC writeの配送はcoordinatorに残す |
| mode!(C029,now) | to(now)後にSHR/legacy領域判定を更新。過去のmode区間を書き直さない |
| frame/view accessor | 確定済みborderとmode mask、frame番号・capture時刻を返す。hostのcropや提出時刻と区別する |

storage候補はraw65slot×262lineの色番号17030byteと、同じ粒度のmode/active mask。色を必要になってからRGBへ変換でき、全1040×262 RGBを常時作る必要はない。frame途中mode切替を扱うので、maskを最後のC029から再生成しない。履歴ringを使うなら有限容量と消費済み区間を管理し、頻繁なwriteを無制限に蓄積しない。最初は固定raster面へ逐次確定する案が簡単で再現しやすい。

## sample位相と既存SHRとの対応

時計は既存の912tick/line、262line/frame、raw top16を維持する。borderはpixel RAM fetchとは別の**出力側slot開始**でC034をsampleする。raw行r、出力cycle c=0..64の候補時刻は:

`frame*238944 + r*912 + cycleStart(c)`

既存cycleStartを使う。c42は588、c43は604なので、全域を14*cとしてはならない。1slotはhost側16dotの単位だが、16CPU tickではない。

MAMEのC034更新は`delayed_update(m_delay_bias)`を使い、helperで同biasを引くため追加offsetは0となる。RAM側ALIGN_RAM=2と同じ遅延へまとめない。既存SHR col0の捕捉はraw16/cycle1=14606であり、出力側active先頭cycle2=14620より前にRAMを確定している。borderをそのRAM時刻から逆算して早める必要はない。

同tickは既存の変更前同期と揃え、旧border sampleを確定してからwriteを適用する。例えばraw16/cycle42=15180で右border先頭slotを捕捉する場合、15180までに終わる色変更はそこへ効き、15181以後に終わる変更は次slotから効く(2026-12-27の#3877で、1 tick遅い側へ直した)。これはCPU bus境界を整数tickで表した本実装の規則で、VGCのsubcycle伝搬遅延を実測した値ではない。

viewport704×232ではraw行0..231、cycle0..43を取り出す。SHRはraw行16..215/cycle2..41がactive、外側がborderとなる候補。legacyはraw行16..207のactive40cyclesで、192..199相当の下8lineはborder。raw行208..215はSHRのactiveにもlegacyのborderにもなり得るため、mode履歴で判定する。C019/VBL状態をmaskへ流用しない。

| 具体例 | tick |
|---|---:|
| raw16/cycle0、左crop先頭 | 14592 |
| raw16/cycle1、左crop後半 | 14606 |
| raw16/cycle2、active出力先頭 | 14620 |
| raw16/cycle41、active出力最後のslot | 15166 |
| raw16/cycle42、右crop先頭・長cycle | 15180 |
| raw16/cycle43、右crop後半 | 15196 |

この表は既存互換raw原点上の設計値であり、Hardware Referenceの測定表ではない。

## legacy幅と合成

legacyは40cycleに各14sampleで560、SHRは40cycleに各16sampleで640を扱う。両者のpixel数だけを見て物理走査時間の比率まで変えない。現在のcoordinatorのlegacy x40/y0配置と左右40pixelはhostの人工余白であり、実borderの開始位置の一次根拠にはならない。MAMEにもlegacy幅をSHRへstretchしていないという注記がある。

border moduleのraw時間軸はどちらでも40active cyclesとする。初期のcrop compositorは既存640×200面を中央へ置き、周囲のborderだけtimelineから描くことで既存APIを維持できる。その場合、legacy人工余白を物理borderと説明しない。物理beamに幅を合わせる表示を選ぶなら、legacyの捕捉済み14sampleを各slotで16sampleへ写すhost resampling層を追加する案を推奨する。guest RAMや過去のmodeをpresent時に読み直さず、元の560×192出力は維持する。このgeometryの選択でCPU時計やIRQ phaseを変更しない。

## 接続と検証範囲

C034 write前にborder.to(now)を呼び、旧区間を確定してから色更新し、同じwriteをRTCへ渡す。C029変更前もborderをcatch-upし、変更後hookでmodeを更新する。render skipやwindow無しでも色/mode区間の時刻を保持する。独立moduleはtimerが必要なら有限1slotで次境界だけを登録し、callbackからGS-TICKを呼ばない。単なるto(now)追従方式でも、write前catch-upとframe提出前の最終catch-upを必須にすれば途中変更を保持できる。

受入は固定16色全値、SHR palette非依存、C021非依存、C034 upper RTC保持、同tick前後、cycle42/43、frame wrap、top/bottom/left/right、legacy192/SHR200切替、同一frame内複数色、描画済み区間の不変、headless大skip、repeat reset/attachを含む。既存active RGB面の回帰とRTC試験も実施する。可視cropの画像一致を、analog NTSC波形・全blank期間・全実機VGC revisionの一致へ拡大しない。

この範囲の実装に利用者しか選べない新しい機体構成はない。固定色表、出力slot sample、旧値優先、独立border面を技術判断で採用できる。analog/sync波形の再現を追加する場合は別の仕様・資料・計測が必要になるが、今回の可視border実装をその調査待ちにしない。

## 採用したmodule契約（3658）

`src/video-border.fs`は65×262の色index面とmode bit7面を保持し、`GS-BORDER-TO`で各slotの開始時刻まで順に確定する。eventやcallbackを登録せず、CPU・IRQ・bus last data・guest時計を変更しない。`COLOR!`と`MODE!`は旧値を同tickまで捕捉してから更新する。過去への移動は`GS-BAD-TIME`で拒否する。`RESET (tick index c029)`は両面を初期値で埋め、現在slotより後から捕捉を再開するため、初期面に捕捉前の不定領域を残さない。

`GS-BORDER-COMPOSE`は704×232のRGB32面を作り、activeの40slotには既存640×200の捕捉済みRGBをコピーする。legacy時は下8行をborderへ戻すが、active面内の人工左右余白はそのまま保持する。これは現時点のhost geometryの制約であり、物理legacy幅を再現するresamplingは含まない。固定色はTN63の12bit成分を各8bitへ桁反復して使用する。

作者試験は固定16色、reset面、同tick前後、長cycle42/43、frame境界、modeごとのactive判定、crop四辺、後退拒否、長時間追従時のCPU・IRQ・event・bus状態の不変を検査する。RTC配送やcoordinator接続はこの独立moduleの試験に含めず、接続側の回帰試験で検証する。
