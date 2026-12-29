# ROM 01 shadow・速度制御の参照対応

更新日：2026-12-18。P2/3104の資料照合とshadowモジュールの単体検証。資料の根拠と今回の検証結果を分けて記録する。ROM起動は未検証。

## 根拠とモデルの範囲

主資料はApple IIgs Hardware Reference第2版の印刷p16、18〜25、29〜35、49〜52、89〜91。`tmp/Apple_IIgs_Hardware_Reference_HiRes.pdf` を画像として確認した。PDF番号は印刷p+24。[TN30](https://apple2.gs/technotes/tn-iigs-030/)の訂正も併読した。

参照実装は[MAME 8d21d5fのapple2gs.cpp](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/mame/apple/apple2gs.cpp)。先頭のBSD-3-Clause / R. Belmontを確認した。KEGS bc26a96のmoremem.cもGPL v3表示を確認して比較した。コードは移植しない。参照実装の条件を、今回実機で確認した条件とは記さない。

初期の高速RAMは既決定どおり**合計4 MiB、bank00〜3Fの論理容量モデル**。E0/E1の128 KiBとDOC RAMは独立。特定の拡張カードの行構成・穴・ghostへは今回は拡張しない。この区別は後述する。

## 領域別shadow条件

Shadow C035の各bitは1で禁止、0で許可。以下でT1=`!bit0`、H1=`!bit1`、H2=`!bit2`、SHR=`!bit3`、AH=`!bit4`と表す。読み出し先は高速側のままで、条件を満たす**書込みだけ**を低速側へ二重反映する。

| 高速側offset | main側条件 | aux側条件 | 低速側の対応 |
| --- | --- | --- | --- |
| 0000〜03FF | 対象外 | 対象外 | 自動複写しない |
| 0400〜07FF | T1 | T1 | text Page 1の同offset |
| 0800〜0BFF | ROM 01では対象外 | ROM 01では対象外 | text Page 2は1 MB/ROM03世代の機能 |
| 0C00〜1FFF | 対象外 | 対象外 | 自動複写しない |
| 2000〜3FFF | H1 | `(H1 AND AH) OR SHR` | main HGR1とaux HGR/SHRの重なり |
| 4000〜5FFF | H2 | `(H2 AND AH) OR SHR` | main HGR2とaux HGR/SHRの重なり |
| 6000〜9FFF | 対象外 | SHR | aux SHRの残り |
| A000〜BFFF | 対象外 | 対象外 | 自動複写しない |
| C000〜FFFF | 上のvideo条件とは別 | 上のvideo条件とは別 | C035 bit6によるI/O/LC mappingで決まる |

領域と禁止bitは一次資料p18〜21/34〜35による。aux HGRとSHRが重なる領域の上記論理式はMAMEの`update_shadow`および各書込みhandler、KEGSのHGR/SHRページ設定で一致した条件である。原書p21の個別bitの説明だけを読むと、HGR禁止とSHR許可の優先関係が明瞭ではないため、式の採用根拠を参照実装との照合として残す。

境界値の検証例：S35=02ならH1禁止でもSHR許可でaux2000はshadow対象、main2000は対象外。S35=18ならSHRとAHが禁止なのでaux2000は対象外、H1が許可されているmain2000は対象。S35=10ならAH禁止でもSHR許可でaux2000は対象になる。単純な全bit AND条件にしない。

00経由でRAMWRT/80STORE/PAGE2により高速01へ書く場合は、ゲストのbank00という見た目ではなく**解決した高速側のmain/aux**で条件を選ぶ。高速01へのnative直接書込みと、00経由でauxへ選択された書込みを同じ条件表に通す。

## all-bankとNEWVIDEOのbank latch

| 条件 | 対象と注意 |
| --- | --- |
| C036 bit4=0 | 基本の高速00/01だけがshadow候補。02〜3Fへ勝手に拡大しない |
| C036 bit4=1 | 一次p23は00〜7FのRAM banksへ拡大すると説明。初期容量モデルでは搭載した00〜3Fが対象候補 |
| 追加bankの偶奇 | MAMEは偶数へmain、奇数へauxの条件を適用する。odd bank03/05…だけのSHR専用条件へ縮めない |
| C035 bit6 | 00/01のI/O/LCのmappingを切替。all-bank時の追加bank CxxxについてMAMEはI/Oへforwardする。原書の一般的all-bank説明と、この詳細な参照モデルの根拠を区別する |
| C029 bit0=1 | p16の説明とMAMEのモデルではbank latchを有効にし、auxのshadow宛先をE1へ分ける |
| C029 bit0=0 | MAMEのaux shadow書込みはbank latchの宛先がE0側へ変わる。fast auxの物理データをE0へaliasする操作ではなく、書込みの二重反映先が変わる |

KEGSの`fixup_shadow_all_banks`はNinja Force Megademoを想定した部分モデルとコメントし、追加奇数bankの2000〜9FFF、SHR許可の条件だけをE1へ複写する。これは全実機条件の証明ではない。MAMEの偶数/奇数両方を扱うモデルと、KEGSのodd SHR専用近似を混ぜて一つの根拠にしない。

NEWVIDEOの原書には相違がある。p90表4-17のvalue欄とp91表4-18は0をbank-latch有効とする一方、p90の説明文とp16は1で17番目のアドレスbitを使うと説明する。MAMEも表4-18が逆と注記し、1を有効としている。したがって本プロジェクトではp16・p90本文と参照モデルを採用根拠にして、矛盾も記録する。TN30にはこの表の訂正を見つけていない。

bit0を落としたときの**CPUからのE1直接アクセス**は、MAMEではE0側互換空間へのforwardになり、互換soft switchの影響を受け得る。shadowのraw複写先をE0へ選ぶことと、CPUのE1 read/writeのMMU解決を同じ処理にまとめない。bit6/7によるSHRのlinearizationも別の問題であり、P3で画面メモリの物理配置とゲストからの見え方を対応付ける。

### NEWVIDEOのreset値

一次p89〜91にROM 01のNEWVIDEO byteのreset値を明記した箇所は確認できなかった。MAMEのreset値01には「ROM03実機で確認」とコメントがある。KEGSの初期値は41でbit6も異なる。したがって、01または41をROM01実機の確定reset値として記録しない。

初期化値を参照モデルから選んで起動試験を行う場合は、採用値・根拠・確認できない範囲を試験条件に残す。ROMがC029を読む/変更する位置をログに取り、必要なら実機reset観測または別の一次資料で照合する。原書に記載がないことを理由に値0を返し続ける実装にはしない。

## shadowの時刻とbus hook

一次p14〜15/19は対象writeにMega IIへの同期が必要で、readは高速側を使うと説明する。fast側・slow側の実際の物理書込みの瞬間を、同じtickと確定できる完全な波形表は、手元の資料になく、確認できない(2026-12-29、#4169)。

互換モデルでは一つのguest writeをslow accessとして一度だけ進め、転送完了位置で高速側と対応する低速側を更新し、その後にtraceを一回通知する。複写先へ`GS-BUS-C!`を再帰呼出しして、論理cycleを二度進めない。低速メモリへの反映はraw writeを使う。read/write別の分類hookとwrite-through hookが必要になる。

busの元ページ属性がI/Oであることと、当該byteがfastかslowかは分離する。C0ページをfast属性へ変えるだけではI/O handler dispatchが失われる。同じ高速ページでもshadow判定はwriteだけをslowへ変えるので、read/write共有のpage-class一枚では表現できない。

## 個別レジスター・I/Oの速度

以下はC035 bit6などにより**I/Oとして見えている場合**。高速RAMへ切り替えたCxxxを、アドレスだけでI/O費用へ戻さない。CPU全体がslowに強制されている状態では、下表のfastもslow CPU周期になる。

| アドレス/内容 | read | write | 根拠 |
| --- | --- | --- | --- |
| C035 Shadow | fast | fast | 一次p25、MAME |
| C036 Speed | fast | fast | 同上 |
| C037 DMA | fast | fast | 同上。DMA機能そのものの再現は別 |
| C02D Slot ROM select | fast | slow | 一次p25。FPIとMega II双方に存在するレジスター |
| C068 State | fast | slow | 同上 |
| C071〜C07F interrupt ROM | fast | slow | 一次p25はreadがfastと記載。write slowの詳細はMAME照合 |
| C080〜C0FF soft switch/slot I/O | slow | slow | 一次p25、MAME |
| それ以外のC000〜C07F | 原則slow | 原則slow | 個別仕様が確認できたものだけ例外にする |
| C100〜CFFF | internal firmware ROMならfast、外部slot側ならslowという参照分類 | 選択先の互換処理に従う | 一次p25の一般説明だけではinternal/external例外が不明瞭。MAME`io_cycle_type`を条件付き参照として使う |

C035書込みはその書込み自身をfastで完了してから、次のアクセスに新しいshadow/mapping条件を適用する。C036も同様に、アクセスの途中で一つのcycleを二重に再分類しない。

## Speedとmotorによる全CPU減速

一次p22〜24より、bit7=0ではCPUをslow動作へ、bit7=1でfastを要求する。bit0〜3は次のmotor detectorを許可する。

| detector bit | slot | onアクセス | offアクセス |
| --- | ---: | --- | --- |
| 0 | 4 | C0C9 | C0C8 |
| 1 | 5 | C0D9 | C0D8 |
| 2 | 6 | C0E9 | C0E8 |
| 3 | 7 | C0F9 | C0F8 |

MAMEはread/write両方で各slotのon/off latchを更新し、`fast requested AND no enabled active motor`のときfastにする。複数motorを別bitで保持し、一つをoffにして別の有効motorがonなら減速を継続する。C036のdetector許可bitを変更した場合も、既存のon/off状態と合わせて再評価する。

Speed bit7を書き換える方式とmotor検出を一つの値へ破壊的に上書きしない。motor減速のたびにbit7を0へ改変すると、off後に戻るfast要求の状態を失う。ディスク駆動系の機械的なmotor-off遅延と、CPU速度detector latchは別の状態である。

一次p22はSpeedのreset時clearを記し、power-on bit6の例外は1 MB基板限定。MAMEのreset80とは異なるため、ROM01のreset0とfirmware設定後のfast状態を区別する。

## 初期4 MiB容量モデルとalias

一次p51〜52の標準4 MiBカードは本体高速128 KiBへ追加する容量であり、**高速合計4 MiB**という今回の設定とは同じではない。カードはrow/MSIZE/アドレスdecodeに応じたghostと穴を持つ。未搭載bankの一律moduloで本体00/01へaliasさせない。

| 範囲 | 初期論理モデルの扱い |
| --- | --- |
| 00〜3F | 合計4 MiBの搭載高速RAM。00/01は互換MMU/LCでの見え方が変わる |
| 40〜7F | 特定カードのghostは未採用。未搭載として診断可能にし、実カード相当と偽らない |
| 80〜DF | 未搭載。読むとbank byte、書込みは無視(2026-12-28)。[対応](UNPOPULATED_RAM_REFERENCE.md) |
| E2〜EF | 予約/未搭載。追加RAM扱いで埋めない |
| E0/E1 | 独立した低速RAM。高速RAMのmodulo aliasではない |
| FE/FF | 読取り専用の128 KiB ROM |

未搭載readのfloating/open bus値はカードの有無や基板による。MAMEのROM01 floating値は参照モデルであって、今回実機で検証した値ではない。初期モデルで例外にして停止をログへ残す方式と、参照floatingモデルを採用する方式はメインが起動試験の条件として決める。都合よくbankごとに不明な定数を増やして起動を通さない。

実カード相当のghostを後で追加する場合は、内蔵容量と拡張容量、MSIZE、row実装、穴、alias元/先を別々に指定し、RAM検査時の同一性と非同一性を試験する。現在の4 MiB合計を、無断で4 MiB拡張カード付きの4.125 MiBへ変更しない。

## shadow実装の検証記録

`src/mmu-shadow.fs` に、書込み先hostを返すcallbackと `GS-MMU-AUX-OFFSET` を実装した。callbackは実際の `GS-WRITE-PAGES` の高速hostからbank/offsetを判定する。bank00からの書込みがRAMWRT等で高速01へ向く場合もauxの条件になる。MMU resetでcallbackを消さず、P1の試験RAMマップへ無条件に介入もしない。

`scripts/test-mmu-shadow.ps1` を実行し、`MMU-SHADOW-CHECKS 262225`、`MMU-SHADOW-PASS` を確認した。SigmaのSHA256は `3DB5BC44453C595850889D1D4B12E721B92787A10CE032785CDD4DAD743779EA`。

- S35の全256値、bank00〜03、all-bankの2状態、NEWVIDEOの8値、16個の領域境界を走査。期待値は手製の領域表とaux HGRのtruth tableから生成した。
- 手製の境界値で原機種text2非shadow、SHRとaux HGRの優先関係、all-bank偶奇、4 MiBの上端、slow/ROM非対象を確認した。
- RAMWRT後の実際の書込みhost、read/write速度分類の差、一回のguest writeで論理cycleとtrace通知が一回であること、MMU reset後のcallback保持を確認した。
- NEWVIDEO=41/81のE1直接read/writeで2000、2001、9FFE、9FFFの物理位置を確認。40/80のlatch-offでE0のRAMRD/RAMWRT選択へforwardすること、NEWVIDEO=1で線形E1となること、native高速01のデータ自体は線形のまま保つことも確認した。

これは独立した合成ベクトルと網羅的なbit組合せの検証であり、ROM01実機や参照エミュレータを実行して画面・OSまで一致を確認した結果ではない。motorやMMU全体の初期化/slot/LCはメイン担当の別試験と統合する。
