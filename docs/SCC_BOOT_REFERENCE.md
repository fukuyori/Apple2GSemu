# ROM起動用SCC制御・IRQの資料照合

確認日：2026-12-18、2026-12-23追記。対象：ROM 01、外部物理serial・AppleTalkを接続しない初期構成。資料照合のみで、SCC実装・通信・実機測定の完了記録ではない。

## 根拠とアクセス範囲

1. **一次資料を画像で確認**：Apple IIgs Hardware Reference第2版、印刷p159〜164、表7-9〜7-12。ローカル `tmp/Apple_IIgs_Hardware_Reference_HiRes.pdf`、PDFページは印刷ページ+24。SCCの配置、2channel、command/dataのアドレス、RR/WRの役割を確認した。細かなreset maskはこの範囲には載っていない。
2. **Apple一次資料の公開保存版**：[Apple IIgs Technical Note #18](https://apple2.gs/technotes/tn-iigs-018/)、1990年7月改訂。2段階registerアクセス、共有register、WR9とIRQ、発振器、初期化例を確認した。
3. **参照実装**：[MAME z80scc.cpp](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/devices/machine/z80scc.cpp)、[header](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/devices/machine/z80scc.h)。先頭のBSD-3-Clause、Joakim Larsson Edstromの著作者表示を閲覧前に確認した。コードを移植せず、機能説明とZilog manual引用箇所を読む。**MAME内の引用を読んだことと、Zilog原本を直接確認したことを区別する。**
4. **IIgs側の参照配線**：`tmp/3164-mame-apple2gs.cpp`。BSD-3-Clause、R. Belmont。マップ、clock設定、SCC IRQの接続とApple用初期端子設定を確認した。

2026-12-23、レモンから外部アクセスの許可を受け、Zilog公式 `https://www.zilog.com/docs/serial/scc_escc_um.pdf` の取得を試したが、直接取得はHTTP 403となった。代わりに [WinSystems公開のZilogマニュアル複製](https://resources.winsystems.com/software/scc_escc_um.pdf)、**UM010901-0601**を取得し、本文と表2-7の画像を照合した。公式配布ファイルとのバイト同一性を判定できる材料は得られていない。版・reset全mask・IRQ・variantの照合記録は [SCC_MANUAL_REVIEW.md](SCC_MANUAL_REVIEW.md) にまとめる。1986年版や後年の改訂版との同一性は前提にしない。

閲覧した参照ファイルのSHA256：

| ファイル | SHA256 |
| --- | --- |
| Apple Hardware第2版PDF | `F78804DF292FC62D33CA779CC8A54D2878141A0686D620BE8DC6C74C1B01368B` |
| MAME SCC cpp | `F8625BA6DB665B1C61F90AEDFD2CB8801D6A223AADDC2AB950E2E80CD797944A` |
| MAME SCC header | `95ECAC2497D46383B1560B68C36F4360861789E0A25F6281CE643B4A39D8256D` |
| Zilog UM010901-0601（WinSystems複製） | `70A4102BB562472510E0AE2B7FC8A126FF330ACA67B2ED282055FE4B40434A78` |
| MAME IIgs cpp | `118095CAD5E8FE5EAC2664E8B1869B53489C3ECE08869A0BA586F950A0856017` |

## IIgs上の入口：一次資料確認済み

| アドレス | 機能 |
| --- | --- |
| C038 | channel B command/control |
| C039 | channel A command/control |
| C03A | channel B receive/transmit data |
| C03B | channel A receive/transmit data |

channel Aはport 1/printer、Bはport 2/modem。Apple TN18は、RR0を一度readしてpointer状態を同期し、目的register番号をcommandへwrite、その後のcommand read/writeで目的registerへアクセスする手順を示す。二段階の間の他channel割り込みに注意が必要であり、全control writeを単なるWR0データとして受ける実装にはできない。

UM010901-0601印刷2-12、§2.3.4で、Z85X30のpointerはchipで1組と確認した。controlへの次の1accessで消費し0へ戻り、dataポートへの直接accessはpointerに影響しない。従来のMAME内引用から得た契約を、今回マニュアル複製の本文でも確認した。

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

Appleの表7-11がRR0/1/2/3/8/10/12/13/15の役割を確認できる根拠。bit詳細の当初の根拠はMAME内manual引用。2026-12-23の直接照合箇所と頁は [SCC_MANUAL_REVIEW.md](SCC_MANUAL_REVIEW.md) を参照する。

| RR | 内容と初期モデル上の注意 |
| --- | --- |
| 0 | RX文字あり01、zero-count02、TX buffer empty04、DCD08、SYNC/HUNT10、CTS20、TX underrun/EOM40、BREAK/ABORT80。FIFO・端子・latchから構成する |
| 1 | all-sent01、residue code0E、parity10、overrun20、framing/CRC40、EOF80。buffer emptyとall-sentは同じ意味ではない |
| 2 A | WR2で設定した共有vectorの元の値 |
| 2 B | 現在のpending sourceに応じたstatus付きvector。VISに無関係にstatusを合成する（UM010901-0601印刷5-24、§5.3.3） |
| 3 A | B external/TX/RXが01/02/04、A external/TX/RXが08/10/20。上位2bitは0 |
| 3 B | 0。Aにだけ両channelのpending情報がある（TN18で一次確認） |
| 8 | RX FIFO data。dataポート直接readと同じデータ操作 |
| 10 | SDLC関連status。未実装modeを一律0として隠さない |
| 12/13 | WR12/WR13のbaud time constantを読める |
| 15 | WR15のexternal/status interrupt maskを読み返し、未使用bitを除く。基本SCC候補maskはFA |

**RX empty**：非接続で受信文字を注入していなければRX available=0となる。これは「RR0を0へ固定」する根拠ではない。空FIFOのdata readの返値は、一次資料で確認できない(2026-12-29、#4169)。MAMEの`z80scc.cpp`は0を返す。Zilogの資料が「最後の文字が返る」と説明しているという検索結果もあるが、原文は読めていない。両者は異なる。初期モデルがdata操作非対応ならstrict errorとし、未知のbyteを返して起動を迂回しない。

**TX empty**：reset後のTX buffer empty=1をUM010901-0601表2-7で確認した。TX interrupt enableを立てるだけでは初回TX pendingを生成しない。NMOS/CMOSのTX pendingにはbufferを一度満たしてから空へ戻る遷移が必要（同印刷2-17）。TX/RX data動作非対応の初期モデルでは、実送信完了を偽造せずdata accessを明示エラーにする。

### read aliasとvariant境界

NMOS、またはWR15 bit2のstatus FIFO拡張を使わない基本register集合について、UM010901-0601表2-5（印刷2-13）で4→RR0、5→RR1、6→RR2、7→RR3、9→RR13、11→RR15、14→RR10を確認した。無効registerの一律0返却にしない。

CMOS/ESCCではstatus FIFOやextended-readの設定により、WRの読返しやframe byte countが現れる組合せがある。Apple Hardware本文はZ8530と記し、参照MAME driverはSCC85C30を使う。UM010901-0601印刷2-13〜14で基本SCCと85C30/ESCCの拡張選択による差を照合した。ただし、この資料だけでROM01実機の搭載chip revisionを特定したことにはならない。ROM 01初期モデルへESCC機能を推測で混ぜず、採用variantと未対応bitを明記する。

## WR9、pending、IRQ、ack

WR9はchannel共有であることをTN18で一次確認した。D7..D6は00=resetなし、40=B channel reset、80=A channel reset、C0=hardware reset相当の指定。下位にはVIS01、No-vector02、DLC04、MIE08、Status-high/low10、software-IACK20がある（UM010901-0601印刷5-14、§5.2.12で直接照合）。

TN18はchannel resetと同時にinterrupt control bitも書かれることを注意し、MIEを一時的に0へする例として02、再enableを0Aとする。片channelのresetで相手channelの全registerを消す仕様にはしない。WR2のinterrupt vectorもchip共有（UM010901-0601印刷5-8）。

- source IEとglobal MIEを分ける。WR1 source IEが無効ならそのsourceのIPは立たない。MAMEではWR1 disableで対応IPを解除し、外部latch/RX条件が残っていれば再enableで再評価する。
- **MIE=0でもIPはpollできる。** MIEは/INT出力をgateする。RR3を常時0へする操作ではない。
- 通常のRR3 readはinterrupt acknowledgeではない。IUSとIPを別に保持する。
- 公称priorityはA RX→A TX→A external→B RX→B TX→B external。IUSは同priority以下を抑止し、より高いpriorityを許す。UM010901-0601表2-8もこの順を明示する。
- CMOS/ESCCでWR9 software-IACKが有効なRR2 readはIUSを設定し得る。A/B双方が対象で、Aは未修飾vector、Bはstatus付きvectorを返す（同印刷2-21）。実65816にはZ80 daisyの自動IACKをそのまま仮定しない。未対応のack modeは明示する。
- WR0 reset-highest-IUSはIUSの解除で、全channelの全pendingを一括消去する操作ではない。
- ACK自体はIPを消さない（同印刷6-36）。以前のACKでREQUESTSだけを消す処理は、原因が残るIPをRR2Bや次の要求から除外してしまうため修正する。原因解除でIPを消し、IUS解除だけなら残存IPを再評価する。

RR2 Bのstatus codeはB TX=0、B external=1、B RX=2、B special=3、A TX=4、A external=5、A RX=6、A special=7。status-lowではvectorのbits1..3、status-highではbit順を反転してbits4..6へ入る。**pendingなしはB special相当code3**（同印刷5-24、§5.3.3）で、low06/high60となる。WR2の元vectorの非status部分と合成するので、RR2 Bを常時06へ固定する仕様ではない。

### external/status latch

WR15で有効にしたstatus条件の変化を、WR1 external IEが許可していればpendingに反映する。RR0の有効status bitはlatchされ、他の端子の変化をそのまま上書きするとは限らない。参照manual説明は、latch中の別変化が持続していればreset-ext後にも要求が残り得ることを記す。

MAMEの参照候補は、現在端子と保存したstatusが異なればreset-extでsnapshotを現行値へ更新してpendingを維持し、次のreset-extで差がなくなれば解除する。latch中に二度変化して元に戻った短い変化は追加要求にしない。これは今回の実機観測ではない。reset-extを全端子0への固定や全IRQ強制解除で置き換えない。

## reset値：確定と互換候補を分ける

UM010901-0601表2-7（印刷2-15、PDF34ページ）を画像で照合した。全bitパターンは [SCC_MANUAL_REVIEW.md](SCC_MANUAL_REVIEW.md) を正本とする。主な確定事項は次のとおり。

| 項目 | 確認結果 |
| --- | --- |
| WR3 | RX enableのbit0は0。残るbitはX |
| WR4 | bit2は1。残るbitはX |
| WR10 | hardware resetは00、channel resetは0XX00000 |
| WR11 | hardware resetは08、channel resetは全bit X |
| WR14 | hardware resetはXX110000、channel resetはXX1000XX |
| WR15 | 両resetともF8 |
| RR0 | X1XXX100。入力状態とは分ける |
| RR1 | 0000011X。all-sent bit0を1とするのは空送信系モデルの方針 |
| WR2/12/13 | 全bit X。設定値の保持を保証する表ではない |

初回0や設定済値の保持をXに選ぶ場合は、決定的なモデル方針として記録する。実機での保持保証と説明しない。software設定前のbaud定数readbackをstrict errorにする境界を維持する。

WR9のForce Hardware Resetでは、MIE/SHSL/DLCに同時指定値を反映する例外がある（同印刷5-14）。D5は表2-7でhardware/channel双方0であり、同時指定例外には含まれない。初回生成、channel reset、hardware resetを別の操作として扱う。

## clockと非接続の端子モデル

TN18はchannel Aの/RTxCと/SYNC間の単一3.6864 MHz crystalで両channelの送受信clockを作ることを示す。WR11 bit7はA=1、B=0とする。参照MAMEはPCLKをApple 7M系、外部Rx/Tx clockを両channelとも3,686,400 Hzとして設定する。PCLK値はここでは参照機種モデルの値で、実機clockを今回測った結果ではない。

TN18の1200 baud例はx16、WR12=5E、WR13=00。time constant=94であり、3,686,400÷(2×(94+2)×16)=1200と独立に確認できる。WR11のclock source、WR14のBRG enable/source、WR4のclock倍率を状態として保持する。baud定数の読返しができることと、送受信が実時間で進むことは別である。

CTS/DCDはSCC pinではactive-lowで、RR0ではasserted状態が対応bit1になる。SYNCやBREAKも入力状態とlatchを区別する。**非接続=全bit常時0、または常時readyとは定義しない。** 物理端子level、SCC論理status、初期化済みsnapshotを別の注入可能な状態にする。

MAME IIgsはreset時にchannel AのCTS/DCD pinをlowへ明示設定する。このApple-specific互換初期化と、一般的な「ケーブル非接続」の端子値が同じという一次証拠は、見つからず確認できない(2026-12-29、#4169)。初期モデルへ採用するなら互換policyと記録し、RR0そのものを定数6C等へ固定せず、端子値とTX/RX/latchから合成する。

## 初期実装と検証の境界

今回の実装候補はcontrol/pointer、設定WR、状態由来のRR、reset、IE/MIE/IP/IUS、IRQ線の制御まで。外部通信、AppleTalk、DMA、SDLC/CRC、RX/TX data操作は未対応としてstrict errorを返す方針である。設定WR3/5を書けるだけで実通信を実装済みとは扱わない。

独立検証には、pointerの1access消費とdata独立、A/B共有pointer/WR2/WR9、RR alias、RR2 Bの全status code、MIE0でもRR3 pending維持、IE disable/re-enable、IUS優先抑止と解除、WR9のA/B片channel reset、端子の1変化/持続する二つ目の変化、RR0 TX emptyとTX pendingの区別を含める。ROMの次の停止地点は実行ログで決め、SCCを越えるためだけのconstant-readyを置かない。

マニュアル複製によるreset/variant/ack照合は今回完了した。ROM再実行と論理モデルの試験結果は [SCC.md](SCC.md)、[ROM_DIAGNOSTIC.md](ROM_DIAGNOSTIC.md) に記録する。実機の波形・通信・外部portの電気的検証を必要とする場合は、対象実機と測定方法をレモンと決めてから別タスクにする。外部通信は初期対象外であり、今回の資料照合・制御モデルの受入範囲に含めない。
