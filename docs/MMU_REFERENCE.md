# MMU実装前の未確定事項の照合

確認日：2026-12-18。対象：ROM 01。実装・ROM実行・実機観測は行っていない。

基礎の領域表は [ROM_BOOT_REGISTERS.md](ROM_BOOT_REGISTERS.md)。本書は特に誤実装しやすい読書きの順序と、参照実装の上位マップを含む照合結果を追記する。

## 根拠の強さ

- **一次資料確認**：Apple IIgs Hardware Reference第2版（ローカルPDF画像）の本文・表、[Apple Technical Note #30](https://apple2.gs/technotes/tn-iigs-030/)。pは印刷ページ、PDFはp+24。
- **参照実装候補**：[MAME apple2gs.cpp](https://github.com/mamedev/mame/blob/master/src/mame/apple/apple2gs.cpp)。BSD-3-Clause、R. Belmontの表示を確認済み。`lc_update`、`lcrom_update`、`c000_w`、`apple2gs_map`、`megaii_map`、`c300_int_r/w`、`c800_r/w`、`machine_reset`を読む。ソースは移植しない。ここで確認できた挙動を実機の電気的証明とは扱わない。
- **確認できない**：一次資料・参照実装の片方しか確認できない細部、資料間に相違があるreset値。実装で採用するときは採用根拠を記し、未対応をゼロ固定で隠さない。

読んだファイルのSHA256：第2版PDF `F78804DF292FC62D33CA779CC8A54D2878141A0686D620BE8DC6C74C1B01368B`、2026-12-18に取得したMAME cpp `118095CAD5E8FE5EAC2664E8B1869B53489C3ECE08869A0BA586F950A0856017`。後者のGitHubリンクは更新され得るため、再照合時は同一内容かを確認する。

## State C068の直接writeとLCラッチ

一次資料p39〜40、TN30により、StateはALTZP/PAGE2/RAMRD/RAMWRT/RDROM/LCBNK2/ROMBANK/INTCXROMを保持する。TN30訂正後はbit7=1がaux、bit2=1がLC bank2。bit3 RDROM=1はROM読出し、0はLC RAM読出し。

**State内にLC write-enable/prewrite bitは存在しない。** 一次資料p39はwrite-enableを知る手段として実際のRAM書込みを挙げる。State保存・復元だけでLCの読書き全状態を保存できるとは判断しない。

参照実装候補ではC068へのwriteは上記8bitに対応する状態だけを更新し、**LC write-enableとprewriteを維持**する。読先・bank・ALTZP・slot可視化を再計算するが、LC soft-switchへのアクセスと同じ手順を通らない。State writeをC080〜C08Fアクセスに変換すると、write-enableやprewriteを余計に変更する恐れがある。

この保持挙動はMAMEで確認した候補であり、一次資料の表からprewriteまで完全に規定できたものではない。採用時は「prewriteあり→C068write→odd read」「write-enabled→C068write→RAMwrite」を独立試験に残す。

## C080〜C08F：全16アドレス

一次資料p36〜38、表3-1は代表8アドレスと重複アドレスの存在、二度readによる書込み許可を説明する。以下の全16行の読先・bankと、次節のR/W差は参照実装候補も照合した。

| アドレス | LC読先 | Dxxxのbank | read時のラッチ操作 | write時のラッチ操作 |
| --- | --- | --- | --- | --- |
| C080 | RAM | 2 | even | even |
| C081 | ROM | 2 | odd-read | odd-write |
| C082 | ROM | 2 | even | even |
| C083 | RAM | 2 | odd-read | odd-write |
| C084 | RAM | 2 | even | even |
| C085 | ROM | 2 | odd-read | odd-write |
| C086 | ROM | 2 | even | even |
| C087 | RAM | 2 | odd-read | odd-write |
| C088 | RAM | 1 | even | even |
| C089 | ROM | 1 | odd-read | odd-write |
| C08A | ROM | 1 | even | even |
| C08B | RAM | 1 | odd-read | odd-write |
| C08C | RAM | 1 | even | even |
| C08D | ROM | 1 | odd-read | odd-write |
| C08E | ROM | 1 | even | even |
| C08F | RAM | 1 | odd-read | odd-write |

全アクセスで読先とbankを更新する。bit2はこの選択に影響しない。E000〜FFFFの8 KiBは選択bank間で共有し、D000〜DFFFの4 KiBを切り替える。bank1の実RAM部分はCxxxの裏ではなくDxxx、bank2はCxxx相当の別4 KiBをDxxxへ見せる（p36の図3-4とp37の表を対応付ける）。

### prewriteとwrite-enableの候補遷移

| 操作 | prewrite | write-enable |
| --- | --- | --- |
| evenアドレスのread/write | 解除 | 解除 |
| oddアドレスのwrite | 解除 | 変更しない |
| odd read、prewrite解除済み | 設定 | 変更しない |
| odd read、prewrite設定済み | 維持 | 設定 |

参照実装はodd readのアドレスが同じかを検査しない。二度のodd readの間に通常のRAMアクセスがあっても、このLC処理自身はprewriteを解除しない。割り込みやC068 writeで自動的に解除する処理も、この経路にはない。これらは一次資料の「同じ位置を二度read」という説明より詳細な**候補**である。

独立試験には少なくとも、even→odd read→odd read、odd read→odd write→odd read、write-enabled→odd write、write-enabled→even、および異なるoddアドレスの連続readを含める。RMWは最終write一回だけで処理せず、CPUが発行したread/write列に従って副作用を適用する。

## bank00/01/E0/E1とALTZP

一次資料p20、35〜46で、00/01のI/O・LCの有効化、ALTZPによる互換main/aux、E0/E1の常時有効なLCが確認できる。直接01/E1を指定する場合の以下の細部は、参照実装の**view選択とRAM handler両方**を読んで得た候補である。

| CPUの経路 | LCのROM/RAM選択 | RAM読書き時のmain/aux | write-enable |
| --- | --- | --- | --- |
| 00、I/O・LC有効 | RDROMを適用 | ALTZPでfast00/01を選ぶ | 適用 |
| 01、I/O・LC有効 | RDROMを適用 | fast01固定、ALTZPで00へ戻さない | 適用 |
| E0 | RDROMを適用 | ALTZPでslow E0/E1を選ぶ | 適用 |
| E1、NewVideo29 bit0=1 | RDROMを適用 | slow E1固定 | 適用 |

**01/E1のRAM handlerだけを見て「常にRAM読出し」としてはいけない。** 上位のLC viewがRDROMに従ってROMまたはRAM handlerへ振り分ける。ROM読出し中でもRAM write handlerが別に存在し、write-enableが有効なら裏RAMへ書ける。

00/01でShadow35 bit6=1の場合はLC変換を外し、C000〜FFFFを通常の連続RAMへ見せる。E0/E1はこのbitでLCを外さない。ALTZPとRAMRD/RAMWRTをこの連続RAM経路へどこまで適用するかは、採用する00/01ページ表と参照実装のread/write選択を個別に試験する。

この無効化時の参照実装候補は、00のread側をRAMRD、write側をRAMWRTでfast00/01から選び、直接01はfast01固定とする。ALTZPはこのC000〜FFFF経路の選択には使わない。ホスト配列上の対応はCxxx→Cxxx、Dxxx→Dxxx、Exxx→Fxxx、Fxxx→Exxxとなる。これは参照実装が保持するRAM配列内の**対応候補**であり、p20の「連続RAM」という文言だけからE/Fの配列順まで確定したものではない。LC有効時・無効時を往復して同じRAM内容がどこへ現れるかを試験する。

NewVideo29 bit0はMega II側へbank番号の最下位bitを渡すかに関係する（一次資料p16）。参照実装候補のE1アクセスはbanklatchを経由するので、bit0=0ではE0側の経路へ入る。E1をあらゆる設定で無条件にE1配列へ直接結線すると、この挙動を表現できない。ROM 01のNewVideo reset値は、実機がないため確認できない。

## reset switch

| 項目 | 一次資料で確認したこと | 参照実装候補・相違 |
| --- | --- | --- |
| LC | p38：power/resetでROM読出し、RAM書込み有効、bank2 | MAMEも同じ組合せ、prewrite=false |
| Shadow35 | p22：resetでclear | MAMEも00 |
| Speed36 | p22：reset/powerでclear。p23のbit6 power-on例外は1 MB基板のみ | MAME machine_resetは80でfastを強制。ROM 01の物理reset値と同じとは断定しない |
| State68 | bit定義はp39〜40＋TN30 | MAMEはALTZP/PAGE2/RAMRD/RAMWRT/ROMBANK/INTCXROM=false、LC readROM/bank2なのでState相当0C。**一次資料で全byte初期値を確認したものではない** |
| SLOTC3ROM/INTC8ROM/80STORE | この調査の一次資料にはreset全表がなく、実機がないため確認できない | MAMEはfalseへ初期化する |
| Slot2D | p181〜183のbit意味を確認。reset値は実機がないため確認できない | MAMEでは生成時0、machine_resetでの再設定は見当たらない。電源初期化とsoft resetの保持を分ける |

LCWRITE=falseを設定する既存IIeのMMU-RESETは、IIgs resetへ流用しない。RAM内容のゼロ化をテスト用初期化として行う場合でも、実機resetでRAM内容がゼロになる証拠にはしない。

### P2で採用可能なreset方針

資料不足を理由に全実装を止めず、次の区分を保って互換方針を採用できる。

- LCのROMread/RAMwrite/bank2、Shadow35=0は一次資料を根拠にする。
- ROM 01のSpeed36=0は一次資料のreset説明を採用し、firmwareがfastへ切り替える前と後を分ける。MAMEの80初期化へ無条件に置き換えない。
- ALTZP/RAMRD/RAMWRT/PAGE2/INTCXROM/ROMBANK/80STORE/SLOTC3ROM/INTC8ROM=false、prewrite=falseは、**MAMEを根拠にした互換初期化候補**として採用する。これによるState相当0Cを「実機reset全byte確認済み」とは書かない。独立試験は採用した方針の回帰確認であることを明示する。
- Slot2Dは参照実装の生成時0とsoft reset時保持を区別する。ROM側がparameter設定を反映する前後の状態を混ぜない。

候補採用は根拠のないゼロ固定とは異なる。一方、参照実装に初期化があるだけで一次資料の不確定が解消するわけでもない。ROM起動時に異なる要求が出たらI/Oログで照合する。

## slotとC800 latch

一次資料p181〜183：Slot2Dのbit1/2/4/5/6/7は1で外付け、0で内蔵。slot3のROMはSLOTC3ROM/INTCXROMで別に選ぶ。p185〜186：Cnxxアクセスがカードの共有C800窓を有効化し、**CFFFへのアクセスが共有ROMのenable latchを解除**する。解除はデータwriteだけに限定しない。

以下は参照実装候補の詳細である。

- C100〜C7FF（C300除く）はINTCXROMまたは該当Slot2D bitで内蔵／外付けを選ぶ。
- C300はINTCXROM=1またはSLOTC3ROM=0で内蔵。SLOTC3ROM=0のとき内蔵C300をread/writeするとINTC8ROM latchが設定される。
- C800〜CFFFはINTCXROMまたはINTC8ROMが設定されていれば内蔵。外付け側にはどのslotが共有窓を取得したかの状態が必要。
- CFFFのreadは解除前の選択を使ってbyteを返し、そのアクセスでINTC8ROMを解除する。外付け所有slotの解除はINTCXROMの状態も考慮される。writeも参照実装では転送後に解除する。

「CFFF readで先に解除してから、新しい選択先からbyteを読む」実装は、最後のbyteの読先が異なる可能性がある。外付けカード非対応でも内蔵C300→C800→CFFFの遷移を失わない。未搭載slotの戻り値は別のopen-bus仕様であり、latch処理の省略やゼロ固定と混ぜない。

## ROMBANK

一次資料p40のState bit1は0維持を要求する。しかし「bit1へ1を書いてもハードウェアで0へ戻る」とは記していない。

参照実装候補ではROM 01に対して、C028へのread/writeがROMBANKを反転し、C068へのwriteでもbit1を設定する。互換ROM窓のアドレスA14を落とす側へ切り替えるため、例としてFF:Dxxx相当の互換ROM読先はFF:9xxx側になる。FE/FFへの直接ROM読出しマップとは別経路であり、direct ROM全体を機械的に同じmaskで変換するものではない。

この非推奨機能の実機の動作は、実機がないため確認できない。初期ROM起動で0を使う方針と、未知のアクセスを握り潰す実装は別である。C028やState bit1へのアクセスを検出・記録できるようにし、非対応ならその範囲を明示する。ROM 03について参照実装が行う扱いは、今回のROM 01契約へ混ぜない。

## 実装と独立試験への引継ぎ

### interrupt ROM C071〜C07Fとvector pull

一次資料第2版p25は **C071〜C07Fのinterrupt ROM読出しがfast** であると記す。参照実装もこのbyte範囲を内蔵ROMのFF:C071〜C07F相当から返す。C070はこの範囲に含めない。C071〜C07Fへのwriteは同じROM読出し処理へ変換せず、device/soft-switch側の意味を別に扱う。

vectorの取得先だけを修正しても、その後の割込handlerがC07xを命令fetchした際に未実装deviceとして失敗しては動かない。P2ではMMUのC071〜C07F readを明示し、値と速度classを独立に試験する。

CPUのvector pullは通常のデータreadと区別する。一次資料p194は、割込handlerがメモリ構成を保存・復元し、INTCXROM/SLOTCXROMがinterrupt ROMアクセスに影響しないことを記す。ただし同頁のIOLC bit setという説明はp20のinhibitの説明との整合に注意が必要で、これだけから全vector取得条件を確定しない。

参照実装の `apple2gs_read_vector` は、Shadow35 bit6=0（I/O・LC有効）で**RDROMに関係なくFF:FFE0〜FFFFのROM**、bit6=1で00:FFE0〜FFFFの通常mapを読む。/INHカードの例外も持つが、拡張カードの全対応は初期対象外。P2では前者を**参照実装由来の互換候補**として採用する。LCがRAM読出し中のIRQ等を、RAMに未初期化のvectorがあるものとして処理しない。

実装上は `GS-BUS-V@` と `GS-VECTOR-READ-XT` でCPU reset/interruptのvector取得だけを接続し、`GS-MMU-VECTOR@` が上記条件で取得先を選ぶ。通常のLDA等で00:FFFEを読む場合のLC可視性は変えない。traceはCPUが発行したvectorアドレスを記録し、ROMの裏側の格納番地と混ぜない。tickと成功／失敗の観測順も通常readとの契約に合わせる。

独立試験は、emulation/native、RDROM=RAM/ROM、Shadow bit6両値、ALTZP、IRQ/NMI/BRK/COP/resetで取得先を確認する。初期外部ABORT inactiveの方針と命令途中ABORT再試行の未実装は維持する。この試験を実機の全VPB電気動作の検証とは呼ばない。

確定した一次資料の期待値と、参照実装から採用する候補を試験名・根拠で区別する。LCラッチ全遷移、StateのP/W維持、4経路のLC、Shadow IOLC解除、C300/C800/CFFFの読先と副作用順序を切り分ける。値だけでなく、read/write別の時刻・速度classも検証する。

reset値・open bus・NewVideo bit0初期状態・ROMBANKの実機挙動は、実機がないため確認できない。

### 初期値を変えた時のROM 01の起動

2026-12-29(#4152)。媒体なしで900画面動かし、初期値を1つずつ変えた11通りを、標準の結果と比べた。どれもエラーなく、同じ所まで進んだ。比べたのは高速側の先頭128 KiB、低速側の128 KiB、画面、主なMMUの状態。

| 変えた初期値 | 結果 |
|---|---|
| NewVideo=00、SLOTC3ROM、INTC8ROM、HIRES+MIXED、GRAPHICS、ALTCHAR、DHIRES | 標準と同じ |
| 80STORE | メモリーと画面は同じ。80STOREがonのまま残る |
| PAGE2 | 画面は同じ。ROMがE1:012Dに控えるStateの値だけが、0Cから4Cに変わる |
| 80COL | 起動画面の動く絵が1画面分遅れる(300画面目が、標準の299画面目と一致) |
| Speed=80 | 起動画面の動く絵が11画面分進む(300画面目が、標準の311画面目と一致)。ROMが控えるE1:012EとE1:0140の値も変わる |

この範囲では、採用した初期値がROM 01の起動を左右しない。
