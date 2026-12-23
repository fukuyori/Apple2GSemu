# ROM起動用割り込み状態レジスターの資料対応

2026-12-23、tque 3585。最初の対象はROM109799命令完了後のFF:8552→E1:C046 read停止。C046を0で返す迂回ではなく、経過時刻・保留flag・現在のIRQ・AN3から値を作る。

## 読んだ資料

- Apple IIgs Hardware Reference第2版、印刷58〜61、図4-2〜4-4、表4-1/4-2。`tmp/Apple_IIgs_Hardware_Reference_HiRes.pdf`のPDF82〜85ページを画像化して確認。画像は`tmp/pdfs/irq-vgc-lead-082.png`、`irq-vgc-083.png`〜`085.png`。
- Apple IIgs Firmware Reference、Beta Draft 10/24/1986、Appendix E、印刷E-10/E-11、PDF172/173ページ。C041、C046、C047/C048の説明を画像で確認した。画像は`tmp/pdfs/irq-megaii-172.png`、`173.png`。資料の取得元・指紋は [RTC_REFERENCE.md](RTC_REFERENCE.md) に記録済み。
- 既存の`tmp/3164-mame-apple2gs.cpp`（BSD-3-Clause、R. Belmont）で、source別IRQ map、raise/lower、VBL/quarter event、RTC→VGC、C023/C032/C041/C046/C047処理を比較した。コードは移植しない。
- 既存`src/machine.fs`と`src/video-timing.fs`を読んだ。SCC/ADBは機体側source別OR、videoは238944 ticks/frame、C02E/F readからscanline ack callbackを呼ぶ構造。

Firmware Reference Betaは古い版の定義であり、Hardware Reference第2版のreserved記述を上書きする根拠にはしない。以下では一次資料の記述と、MAME由来の時刻・reset方針を分ける。

## C046を返すための最低状態

| bit | Firmware Reference E-11での意味 | 実装側の由来 |
| --- | --- | --- |
| 0 | system IRQ line asserted | SCC/ADB/DOC/VGC/VBL/quarter/slotの有効sourceを機体側でORした結果 |
| 1 | Mega II mouse movement interrupt | ADB mouse fullとは別の状態 |
| 2 | Mega II mouse switch interrupt | 同上 |
| 3 | VBL interrupt status | VBL eventでset、C047でclear |
| 4 | quarter-second interrupt status | quarter eventでset、C047でclear |
| 5 | AN3 status | C05E/Fで設定するannunciator状態。既存DHIRESとの反転関係を確認して統一 |
| 6 | Mega II mouse button on last read | ADB mouse buttonへ根拠なくaliasしない |
| 7 | Mega II mouse button now / DIAGTYPE | firmware用途ではself/burn-in診断選択として同じbitを読む |

C046は全bitが定義された状態値で、floating busで下位bitを埋めるレジスターではない。bit0はCPUの割り込み禁止flag Iとは独立であり、CPUがIRQを受理しなくても要求線がassertされていれば1。

MAMEはVBL/quarterのstatusをIEに関係なくsetする。IRQが0でも、既にVBLを経過していればC046 bit3が1となり得る。ROM停止時のtick3205652は既存NTSCモデルの約13frameなので、resetからのeventを進めてからreadする必要がある。実行時刻を無視して「enable前なのでstatusも0」としない。

最初の実装では、Mega II mouse操作を有効にしていない状態を明示し、move/switch/buttonの未注入状態を保持する。ADB側mouse状態で代用しない。Mega II mouseのenableやdelta処理をまだ提供しないなら、その操作へ到達した時点でstrict診断を行う。常時成功のno-opにはしない。

## レジスター契約

### C041 INTEN、C047 CLRVBLINT

Firmware E-10ではC041 bit4=quarter IE、3=VBL IE、2=Mega II mouse switch IE、1=move IE、0=Mega II mouse operation enable。上位3bitはmust be0。MAMEはwriteを1Fでmaskし、IEを落としたsourceのIRQを落とすがstatusを消さない。

C047はFirmware E-11でVBL/3.75Hz flagのclear。MAMEではread/writeとも共通I/O処理でVBLとquarterのstatus・要求を同時解除する。値のbitmaskによる選択clearではない。C046のread自体でVBL/quarterをclearしない。C047の読み出し値はこの副作用の契約とは別に決め、根拠なくstatus byteを返さない。

VBL/quarterのpending latchとsource IEを独立に保持する。IE変更時に既存pendingから即時再要求するか、新しいeventで要求するかについて、MAMEのC041 handlerはdisable時のlowerだけを行い、enable時の明示的なraiseはない。今回採用する論理モデルの再評価方針を明記して、IE切替・pending残存・clearの順序を独立試験する。C023の明確なstatus-and-enable規則と、C041の参照実装の挙動を無説明に同一視しない。

### C023 VGCINT

Hardware Reference第2版p59〜60：

| bit | 意味 |
| --- | --- |
| 7 | VGC IRQ。secondまたはscanlineのstatusと対応IEがともに1なら1 |
| 6 | one-second pending |
| 5 | scanline pending |
| 4〜3 | reserved |
| 2 | one-second IE |
| 1 | scanline IE |
| 0 | reserved |

CPU writeはIEだけを変更し、statusを書き換えない。enable解除でIRQが落ちてもpendingは保持する。pendingを保持した再enableの評価も含め、statusとIEのANDからVGC IRQを求める。

Beta Firmware Eのexternal bit4/IE bit0は実IIgsではforced low/cannot cause IRQと説明され、第2版ではreserved扱い。外部VGC interruptを新規device sourceとして推測実装しない。

### C032 VGC interrupt clear、C02E/C02F

Hardware Reference p60はC032に0を書いた対応bitを解除すると明記する。bit6=0でsecond、bit5=0でscanline。片方だけ解除するならもう片方へ1を書く。例えば20はsecondのみclear、40はscanlineのみclear、00は両方clear。

同p60本文は1のwriteをno effectと説明するが、p61表4-2は1をundefined resultとする。MAMEは1のbitのstatusを保持する。この保持を互換方針に選ぶ場合は資料内の記述差を残し、1で新しい割り込みを生成しない。ほかのbitのwriteにclearを結び付けない。

既存のC02E/C02F readはscanline ack callbackへ接続されている。新しいIRQ moduleはこの入口とC032を同じscanline pending解除へ接続できる。C032のread値をwrite契約だけから作らない。

## 発生時刻とsourceの接続

| source | 発生条件・時計 | 解除 |
| --- | --- | --- |
| VBL | video走査のVBL境界。blank状態のread値と、VBL pending latchは別 | C047 |
| quarter | MAME互換モデルは16frameごと、NTSCで約3.75Hz。厳密250msのRTC時計とは別 | C047 |
| second | Hardware p58はRTCの1Hz入力がVGC pendingをsetすると記す | C032 bit6=0 |
| scanline | Hardware p58はSHRのみ、SCBのgenerate-interrupt bitがあるlineの開始（右border開始） | C032 bit5=0、既存counter ack |
| SCC | SCC自身のIE/IP/IUS/MIEから求める要求線。CPUへ自動IACKしない | SCC command/原因解除 |
| ADB | keyboard/data/mouse fullと各IEから求める要求線 | GLU handshake |
| DOC | oscillator側条件とIEによるDOC要求。VGC clearで消さない | DOC固有のack |
| slot | 初期対象外。実在しないslot IRQを生成しない | device固有 |

MAMEはVBLをactive video終了境界、quarterを16frame周期の別境界で生成する。これらの細かなphaseは参照モデルであり、実機の全電気位相を測った結果ではない。実装では既存の238944 ticks/frameと走査phaseに揃え、frame skipや一度に多数tick進めた場合にもeventを取り落とさない。static renderer処理の省略とは独立に割り込み時計を進める。

RTCの「secondsレジスターを書き換える操作」と1Hz出力の周期phaseは同じ操作ではない。時刻の初期値やwriteで、VGC IRQをホスト時計に直接同期し直す仕様を勝手に追加しない。既存RTCの仮想tick進行から1Hz eventを機体へ通知する場合、そのphase/reset方針を文書化する。

SHRは現在のvideoモデルがstrict errorにする範囲なので、legacy走査でscanline IRQを偽造しない。secondはvideo送信やwindowの有無に依存しない。headless診断でも仮想時計が進めば発生する。

## reset、実装順と判断事項

### 最小のmodule境界（実装用）

以下は新しい実装APIの責務であり、既に存在するForth word名の宣言ではない。

| 入口 | 入出力・責務 |
| --- | --- |
| reset(now) | IE、VBL/quarter pending、自source出力を0。now以後の次VBL/quarter dueを既存video phaseで初期化。SCC/ADBのsourceを消さない |
| advance(now) | 前回tickからnowまでのdueをすべて処理。statusをsetし、採用したIE/gate契約で自source IRQを更新。時刻逆行は診断 |
| next-due() | 次の有限event tickを返す。画面送信やrendererがskipされても時計基盤へ登録する |
| read(C041) | advance後、保持IEの低5bitを返す。readでpendingをclearしない |
| write(C041, byte) | advance後、許容IEを更新。pendingを保持しgateを再評価。Mega II mouse対応外のenableをstrict診断する場合は既存値を部分変更する前に検査 |
| read(C046) | advance後、pending・AN3・Mega II mouse状態・機体全体のIRQ bit0を合成。VBL/quarter latchはclearしない |
| touch(C047) | advance後、VBL/quarter pendingと対応IRQだけをclear。read時の返却値は別契約 |
| IRQ callback(asserted, source) | 機体ORの当該sourceだけを更新。global GS-IRQをmoduleから直接上書きしない |

C023/C032は別のVGC state入口とし、second-event、scanline-event、scanline-ackを外部から受ける。VBL/quarterのclear入口へsecond/scanのclearを混ぜない。

MAMEのmachine resetはINTEN、INTFLAG、VGCINT、source maskを0にする。これは互換モデルのreset方針として採用できるが、FirmwareのDFB0を電源投入全状態の一次証明として使わない。AN3のreset状態とMega II mouseの初期状態は、既存MMUのswitch reset方針と整合させて明示する。

実装順は、C046状態・C041 IE・C047 clearとVBL/quarter時計を先に追加し、source別ORを保つ。続いてC023/C032、RTC1Hz接続を加える。DOC制御・音声IRQは独立のdevice実装として進める。未知のC0xxは引き続きstrict停止し、次に必要なI/OはROMログで決める。

受入試験は、IE off中のstatus発生、IRQ outputとstatusの分離、source二つ以上の同時保持、一つのclear後に他sourceが残ること、C032の片側clear、C047でVBL/quarter両clear、frameを飛び越える時計更新、SHR未対応境界を含める。

この論理モデルの接続に利用者の新しい選択は必要ない。物理波形の測定や外部拡張カードの対応を受入条件に追加する場合は、対象と機材をレモンと決めて別タスクとする。現状の既定構成へ外部sourceを追加する判断とは分ける。
