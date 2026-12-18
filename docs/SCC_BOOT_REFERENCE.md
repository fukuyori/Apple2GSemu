# ROM起動用SCC制御・IRQの資料照合

確認日：2026-12-18。対象：ROM 01、外部物理serial・AppleTalkを接続しない初期構成。資料照合のみで、SCC実装・通信・実機測定の完了記録ではない。

## 根拠とアクセス範囲

1. **一次資料を画像で確認**：Apple IIgs Hardware Reference第2版、印刷p159〜164、表7-9〜7-12。ローカル `tmp/Apple_IIgs_Hardware_Reference_HiRes.pdf`、PDFページは印刷ページ+24。SCCの配置、2channel、command/dataのアドレス、RR/WRの役割を確認した。細かなreset maskはこの範囲には載っていない。
2. **Apple一次資料の公開保存版**：[Apple IIgs Technical Note #18](https://apple2.gs/technotes/tn-iigs-018/)、1990年7月改訂。2段階registerアクセス、共有register、WR9とIRQ、発振器、初期化例を確認した。
3. **参照実装**：[MAME z80scc.cpp](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/devices/machine/z80scc.cpp)、[header](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/devices/machine/z80scc.h)。先頭のBSD-3-Clause、Joakim Larsson Edstromの著作者表示を閲覧前に確認した。コードを移植せず、機能説明とZilog manual引用箇所を読む。**MAME内の引用を読んだことと、Zilog原本を直接確認したことを区別する。**
4. **IIgs側の参照配線**：`tmp/3164-mame-apple2gs.cpp`。BSD-3-Clause、R. Belmont。マップ、clock設定、SCC IRQの接続とApple用初期端子設定を確認した。

Zilog公式 `https://www.zilog.com/docs/serial/scc_escc_um.pdf` はGitHubのQEMU資料参照から存在を確認したが、本文は**未取得・未閲覧**。新しい外部domainへのアクセス許可が必要なので取得していない。GitHubからリンクされていることだけで、そのdomainまで許可済みとは扱わない。Zilogの1986年版と後年のSCC/ESCC統合manualの版・variant差も未照合。

閲覧した参照ファイルのSHA256：

| ファイル | SHA256 |
| --- | --- |
| Apple Hardware第2版PDF | `F78804DF292FC62D33CA779CC8A54D2878141A0686D620BE8DC6C74C1B01368B` |
| MAME SCC cpp | `F8625BA6DB665B1C61F90AEDFD2CB8801D6A223AADDC2AB950E2E80CD797944A` |
| MAME SCC header | `95ECAC2497D46383B1560B68C36F4360861789E0A25F6281CE643B4A39D8256D` |
| MAME IIgs cpp | `118095CAD5E8FE5EAC2664E8B1869B53489C3ECE08869A0BA586F950A0856017` |

## IIgs上の入口：一次資料確認済み

| アドレス | 機能 |
| --- | --- |
| C038 | channel B command/control |
| C039 | channel A command/control |
| C03A | channel B receive/transmit data |
| C03B | channel A receive/transmit data |

channel Aはport 1/printer、Bはport 2/modem。Apple TN18は、RR0を一度readしてpointer状態を同期し、目的register番号をcommandへwrite、その後のcommand read/writeで目的registerへアクセスする手順を示す。二段階の間の他channel割り込みに注意が必要であり、全control writeを単なるWR0データとして受ける実装にはできない。

MAMEにあるZilog manualの引用では、Z85X30のpointerはchipで1組。controlへの次の1accessで消費し0へ戻り、dataポートへの直接accessはpointerに影響しない。pointer共有はこの**参照実装内manual引用を根拠とした互換候補**で、Zilog原本での再確認対象とする。

pointerのlow3bitはWR0のD2..D0、上位側へのpoint-highはcommand 08。したがってcontrolへ08〜0Fを書くと次のaccessはregister 8〜15へ向く。WR0のcommand部とpointer部は同時に意味を持つ。例として**値が16進11なら**external/status resetとpointer1を同時に指定する。値が十進11（16進0B）ならpoint-high付きpointer3で次はregister11になり、意味が異なる。ROMログの基数と実byteを確認してから解釈する。

## WR0 command：MAME内manual説明から確認

| command部 | 機能と必要状態 |
| --- | --- |
| 00 | null command。pointer指定は別に有効 |
| 08 | point high。次のcontrol accessだけ8〜15側 |
| 10 | external/status latchを再評価・解除する。RR0を常時固定値へ戻す意味ではない |
| 18 | SDLC送信abort。初期serial非接続モデルで未対応なら明示エラー |
| 20 | 次受信文字のfirst-character interruptを再armする |
| 28 | transmit interrupt pendingを解除。次の文字をbufferへ入れるまで再要求を抑止する |
| 30 | RR1のparity/overrun/framing等errorを解除。特殊受信条件によりFIFOをholdするモードもある |
| 38 | 最も高いpriorityのIUSを解除し、下位割り込みを再び許可する |

WR0 D7..D6には別にCRC初期化・TX underrun/EOM resetの指定がある。D0..D2のregister選択、D3..D5のcommand、D6..D7の処理を一つの数値比較で混ぜない。MAMEにもCRC/SDLC動作の未実装注記があるため、参照コードに処理がないことを「hardwareでは何もしない」の根拠にはしない。

## 読出しregisterと状態

Appleの表7-11がRR0/1/2/3/8/10/12/13/15の役割を確認できる根拠。以下のbitの詳細はMAMEと、その中のmanual引用を確認した範囲である。

| RR | 内容と初期モデル上の注意 |
| --- | --- |
| 0 | RX文字あり01、zero-count02、TX buffer empty04、DCD08、SYNC/HUNT10、CTS20、TX underrun/EOM40、BREAK/ABORT80。FIFO・端子・latchから構成する |
| 1 | all-sent01、residue code0E、parity10、overrun20、framing/CRC40、EOF80。buffer emptyとall-sentは同じ意味ではない |
| 2 A | WR2で設定した共有vectorの元の値 |
| 2 B | 現在のpending sourceに応じたstatus付きvector。VISに無関係にstatusを合成するというmanual引用がある |
| 3 A | B external/TX/RXが01/02/04、A external/TX/RXが08/10/20。上位2bitは0 |
| 3 B | 0。Aにだけ両channelのpending情報がある（TN18で一次確認） |
| 8 | RX FIFO data。dataポート直接readと同じデータ操作 |
| 10 | SDLC関連status。未実装modeを一律0として隠さない |
| 12/13 | WR12/WR13のbaud time constantを読める |
| 15 | WR15のexternal/status interrupt maskを読み返し、未使用bitを除く。基本SCC候補maskはFA |

**RX empty**：非接続で受信文字を注入していなければRX available=0となる。これは「RR0を0へ固定」する根拠ではない。空FIFOのdata readの返値は今回一次確認していない。初期モデルがdata操作非対応ならstrict errorとし、未知のbyteを返して起動を迂回しない。

**TX empty**：reset後にTX buffer empty=1となる説明を参照manual引用で確認した。TX interrupt enableを立てるだけでは初回TX pendingを生成しない。NMOS/CMOSのTX pendingにはbufferを一度満たしてから空へ戻る遷移が必要という説明がある。TX/RX data動作非対応の初期モデルでは、実送信完了を偽造せずdata accessを明示エラーにする。

### read aliasとvariant境界

NMOS、またはWR15 bit2のstatus FIFO拡張を使わない基本register集合について、MAMEは4→RR0、5→RR1、6→RR2、7→RR3、9→RR13、11→RR15、14→RR10として扱う。無効registerの一律0返却にしない。

CMOS/ESCCではstatus FIFOやextended-readの設定により、WRの読返しやframe byte countが現れる組合せがある。Apple Hardware本文はZ8530と記し、参照MAME driverはSCC85C30を使う。**これらのvariant差は原本で未照合**。ROM 01初期モデルへESCC機能を推測で混ぜず、採用variantと未対応bitを明記する。

## WR9、pending、IRQ、ack

WR9はchannel共有であることをTN18で一次確認した。D7..D6は00=resetなし、40=B channel reset、80=A channel reset、C0=hardware reset相当の指定。下位にはVIS01、No-vector02、DLC04、MIE08、Status-high/low10、software-IACK20がある（詳細bitは参照manual引用）。

TN18はchannel resetと同時にinterrupt control bitも書かれることを注意し、MIEを一時的に0へする例として02、再enableを0Aとする。片channelのresetで相手channelの全registerを消す仕様にはしない。WR2のinterrupt vectorもchip共有という説明を参照manual引用で確認した。

- source IEとglobal MIEを分ける。WR1 source IEが無効ならそのsourceのIPは立たない。MAMEではWR1 disableで対応IPを解除し、外部latch/RX条件が残っていれば再enableで再評価する。
- **MIE=0でもIPはpollできる。** MIEは/INT出力をgateする。RR3を常時0へする操作ではない。
- 通常のRR3 readはinterrupt acknowledgeではない。IUSとIPを別に保持する。
- 公称priorityはA RX→A TX→A external→B RX→B TX→B external。IUSは同priority以下を抑止し、より高いpriorityを許す。MAMEのRR2 source選択はこの順を明示する。
- CMOS等でWR9 software-IACKとMIEが有効なRR2 B readはIUSを設定し得る。実65816にはZ80 daisyの自動IACKをそのまま仮定しない。未対応のack modeは明示する。
- WR0 reset-highest-IUSはIUSの解除で、全channelの全pendingを一括消去する操作ではない。

RR2 Bのstatus codeはB TX=0、B external=1、B RX=2、B special=3、A TX=4、A external=5、A RX=6、A special=7。status-lowではvectorのbits1..3、status-highではbit順を反転してbits4..6へ入る。**pendingなしはB special相当code3**という参照説明があり、low06/high60となる。WR2の元vectorの非status部分と合成するので、RR2 Bを常時06へ固定する仕様ではない。

### external/status latch

WR15で有効にしたstatus条件の変化を、WR1 external IEが許可していればpendingに反映する。RR0の有効status bitはlatchされ、他の端子の変化をそのまま上書きするとは限らない。参照manual説明は、latch中の別変化が持続していればreset-ext後にも要求が残り得ることを記す。

MAMEの参照候補は、現在端子と保存したstatusが異なればreset-extでsnapshotを現行値へ更新してpendingを維持し、次のreset-extで差がなくなれば解除する。latch中に二度変化して元に戻った短い変化は追加要求にしない。これは今回の実機観測ではない。reset-extを全端子0への固定や全IRQ強制解除で置き換えない。

## reset値：確定と互換候補を分ける

Apple TN18はsystem startupでhardware resetを行うことを説明するが、全WR/RRのreset mask表は載せない。以下は**MAMEの現在のreset動作を読んだ候補**で、Zilog原本の表を独立照合した値ではない。

| 項目 | 参照候補と限界 |
| --- | --- |
| pointer/FIFO/IP/IUS | pointerを0、FIFOを空、当該channelのpending/IUSを解除する |
| RR0 | RX available/zero-countを解除し、TX emptyとunderrun/EOMを設定。他のstatusは外部入力・mode・latchと分ける |
| RR1 | residue06がreset値という注記。all-sent01はmanualではdon't-careとの注記なのにMAMEはdriver互換で1にする。空buffer/shift状態由来の初期モデル値と、hardware reset確定値を混同しない |
| WR1 | IEを解除。全byteを一律0へするmaskではない |
| WR3 | MAMEに既存値へ01をANDする処理があり、RX enableを含むbitのreset値は原本未照合。これを正しいhardware reset表として転記しない |
| WR4/WR5/WR15 | 参照候補は04/00/F8 |
| hardware追加 | WR10=00、WR11=08。WR14は保持するbitと20を設定するbitを区別する。WR9のMIE/SHSL/DLCはreset commandに同時指定した値を反映する |

初回生成時の全0初期化、channel reset、hardware resetは別の操作である。書かれていないbitまでresetで一律ゼロになると断定しない。未確定bitがROM起動で観測されるなら、出力を埋めずログを残して原本照合へ戻る。

## clockと非接続の端子モデル

TN18はchannel Aの/RTxCと/SYNC間の単一3.6864 MHz crystalで両channelの送受信clockを作ることを示す。WR11 bit7はA=1、B=0とする。参照MAMEはPCLKをApple 7M系、外部Rx/Tx clockを両channelとも3,686,400 Hzとして設定する。PCLK値はここでは参照機種モデルの値で、実機clockを今回測った結果ではない。

TN18の1200 baud例はx16、WR12=5E、WR13=00。time constant=94であり、3,686,400÷(2×(94+2)×16)=1200と独立に確認できる。WR11のclock source、WR14のBRG enable/source、WR4のclock倍率を状態として保持する。baud定数の読返しができることと、送受信が実時間で進むことは別である。

CTS/DCDはSCC pinではactive-lowで、RR0ではasserted状態が対応bit1になる。SYNCやBREAKも入力状態とlatchを区別する。**非接続=全bit常時0、または常時readyとは定義しない。** 物理端子level、SCC論理status、初期化済みsnapshotを別の注入可能な状態にする。

MAME IIgsはreset時にchannel AのCTS/DCD pinをlowへ明示設定する。このApple-specific互換初期化と、一般的な「ケーブル非接続」の端子値が同じという一次証拠は今回確認していない。初期モデルへ採用するなら互換policyと記録し、RR0そのものを定数6C等へ固定せず、端子値とTX/RX/latchから合成する。

## 初期実装と検証の境界

今回の実装候補はcontrol/pointer、設定WR、状態由来のRR、reset、IE/MIE/IP/IUS、IRQ線の制御まで。外部通信、AppleTalk、DMA、SDLC/CRC、RX/TX data操作は未対応としてstrict errorを返す方針である。設定WR3/5を書けるだけで実通信を実装済みとは扱わない。

独立検証には、pointerの1access消費とdata独立、A/B共有pointer/WR2/WR9、RR alias、RR2 Bの全status code、MIE0でもRR3 pending維持、IE disable/re-enable、IUS優先抑止と解除、WR9のA/B片channel reset、端子の1変化/持続する二つ目の変化、RR0 TX emptyとTX pendingの区別を含める。ROMの次の停止地点は実行ログで決め、SCCを越えるためだけのconstant-readyを置かない。

**未実施**：Zilog公式manual原本のreset/variant/ack表の直接照合、SCC実機の波形・通信、外部port接続、今回のSCCモデルによるROM再実行。資料を照合した事実を、これらの検証済みと混ぜない。
