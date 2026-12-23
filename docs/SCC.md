# SCC制御・IRQの初期互換モデル

2026-12-23、基本SCCの制御モデルをcore loaderへ登録し、明示的な機体接続を通じてROM診断へ接続した。Zilogマニュアル複製との照合でreset maskとACK時のIP保持を訂正した。SCC接続時はROM159命令後にRTCのE1:C033 writeで停止した。その後RTC・ADB・board IRQも接続し、現在は109909命令後のADB MCU RAM0051要求が停止点である。外部通信は初期対象に含めない。

`src/scc.fs` はROM起動に必要なZ8530基本registerのcontrol処理を担当する。外部serial、AppleTalk、RX/TX data転送は未対応で、data accessは `GS-SCC-UNSUPPORTED` (-4580)をthrowする。空byteや送信成功を返して起動を迂回しない。設定registerへ書けることは、設定した通信方式が動作することを意味しない。

根拠は [SCC_BOOT_REFERENCE.md](SCC_BOOT_REFERENCE.md)、版・reset表・IRQの照合は [SCC_MANUAL_REVIEW.md](SCC_MANUAL_REVIEW.md) を参照。Zilog公式URLはHTTP 403で取得できず、WinSystems公開のUM010901-0601複製で照合した。Apple Hardware Reference第2版p159〜164とApple TN18も根拠に用いる。実機測定やMAMEコードの移植は行っていない。

## 接続と状態

| word / variable | 契約 |
| --- | --- |
| `GS-SCC-ATTACH` | 現在のMMU DEVICE read/writeを保存してchain。C038=B control、C039=A control、C03A=B data、C03B=A data。非該当は元の24bit address/byteで下流へ委譲 |
| `GS-SCC-RESET` | hardware reset表の確定bitを反映し、pointer、pending、IUSをreset。設定済baud定数/有効性、WR2、注入端子、IRQ callbackの保持はモデル方針 |
| `GS-SCC-POWER-ON` | 端子status、baud定数の有効性と初期vectorを0へ初期化してRESET。0はこの初期モデルの入力policyであり、実機の無接続pin値の主張ではない |
| `GS-SCC-IRQ` | 0/非0。MIEとpriority/IUSを反映したSCC自身の要求線 |
| `GS-SCC-IRQ-XT` | 0またはcallback `( flag -- )`。IRQ値が変わったとき呼ぶ。CPU `GS-IRQ` は直接書き換えない |
| `GS-SCC-SET-PINS ( rr0-status channel -- )` | B=0/A=1。論理status DCD08/SYNC10/CTS20/BREAK80を注入し、enabled変化をexternal latch/IRQへ反映する。CTS/DCDの1はactive-low pinのassertedを意味する |
| `GS-SCC-INITIAL-PINS ( rr0-status channel -- )` | 初期環境のsnapshotを設定。edgeを起こさずexternal latch/pendingを解除。Apple固有の初期端子policyを明示的に選ぶ入口 |
| `GS-SCC-CONTROL! ( byte channel -- )` / `GS-SCC-CONTROL@ ( channel -- byte )` | control portと同じpointer操作。MMU経由と違ってCPU/bus時刻は進めない |
| `GS-SCC-ACK ( -- vector )` | 診断用の明示ack入口。CPUへの自動IACK接続は行わない。MIE=1で最高eligible IPのIUSを設定し、IPは保持する。MIE=0ではIUS/IPを変更しない。戻り値は診断用status vectorであり、physical IACK busの出力値保証ではない |

ATTACHは同じhookが最上位にある間は再実行可能。MMU-RESETがDEVICE hookを初期化するため、MMU reset後は必要なdeviceを再attachする。別deviceが上位へchainした後にSCCだけを再attachして循環させる使い方はしない。

## register契約

pointerはchipで共有する。WR0のlow3bitと08 point-highでregister0..15を選び、次のcontrol read/write1回で消費し0へ戻る。直接data port操作はpointerを消費しない。例: C039へ0B、次に50を書けばA WR11=50であり、0Bを十進11以外のcommandとして読み替えない。

WR2 vectorとWR9 interrupt/resetはchannelで共有。WR9の40/80/C0はB/A/全体のreset。reset時はD5を0にし、MIE/SHSL/DLCの同時指定を反映する。VIS/NVのXへの同時指定値反映はモデル方針。片channel resetは相手の設定・pendingを消さない。MIE=0はIRQ出力をgateし、RR3 pendingを消さない。

通常の設定WRを保持し、RR12/13は書き込んだbaud定数を読み返す。POWER-ON後、software設定前のbaud readはstrict errorとする。表2-7のXを保持保証とは解釈せず、Xには既存値保持、初回0のモデル方針を適用する。WR2/12/13もこの方針で保持する。WR4はbit2=1、WR10はhardware時00・channel時0XX00000、WR11はhardware時08、WR14はhardware時XX110000・channel時XX1000XX、WR15はF8とする。

RR0は空TXの04、underrun/EOMの40と注入端子・external latchを組み合わせる。RR1の初期07は空送信系のall-sent01とresidue06を選んだ互換policyであり、all-sentのhardware reset確定値とはしない。WR15初期F8は参照モデルの値である。

RR3AはB external/TX/RX=01/02/04、A external/TX/RX=08/10/20。RR3Bは0。RR3 readでackやIUS設定を行わない。基本aliasは4→RR0、5→RR1、6→RR2、7→RR3、9→RR13、11→RR15、14→RR10。RR15はWR15&FA。RR2Aは元WR2、RR2Bは原因の残るIPの最高priorityからstatusを合成し、VIS=0でもstatusを含める。status-high/lowのbit順も区別する。

WR0 commandはexternal reset、TX pending reset、error reset、highest-IUS resetを処理する。SDLC abort、next-receive rearm、RX/TX CRC resetは未対応でthrow。TX underrun/EOM resetはRR0 bit6を解除する。dataとRR8、SDLC RR10/alias14、WR3 Enter-Hunt、WR14上位DPLL command、WR15 bit0/2の拡張、WR9 software-IACK modeのRR2A/B readはstrict error。基本registerモデルへESCC機能を混ぜない。

## external IRQと限界

WR15で有効な端子statusをlatchし、WR1 external IEでpendingをgateする。IEを無効にすると当該pendingを解除し、latchが残った再enableではpendingを再評価する。latch中の別変化が残る場合、最初のreset-externalはsnapshotを現行状態へ更新してpendingを保持し、次回resetで差がなくなれば解除する。MIEの変更とは独立する。

TX IEを立てるだけでは初回TX pendingを生成しない。初期モデルはTX/RX data accessをstrictにするため、実通信のbuffer遷移や受信条件によるRX/TX IRQは未実装である。priority試験ではpending配列へ診断値を直接入れ、IRQ/IUS/vectorの論理を試す。これを通信IRQのend-to-end検証と扱わない。

公称priorityはA RX>A TX>A external>B RX>B TX>B external。IPとIUSを別に保持する。ACKでIPを消さずIUSだけを設定し、原因を残してIUSを解除すれば再要求する。RR3 readではこの変更を行わない。IUSは同priority以下のIRQを抑止し、高priorityは通す。RR2BはIUSによるIRQ抑止と独立にIPを選択する。

## 保留と検証記録

基本SCCの表とCMOS/ESCC拡張の境界は今回照合した。software-IACK、RX/TX/SDLC/CRC、BRG/zero-countの時刻進行、SYNC/HUNT遷移は本モデルの機能対象に含めず、該当操作はstrict境界で扱う。設定WRを保持するだけでengine動作を実装済みとは扱わない。BREAKの両遷移捕捉の特例や、実機の端子・電気的IACK・reset期間の再現は今回の受入範囲外である。

試験は `./scripts/test-scc.ps1`。pointer消費・共有、WR2/WR9、256個のbaud定数readback、RRalias、MIE/IE、external latch、priority/IUS、vector low/high、channel reset、strict操作、MMU chain/実bus入口を手製transactionで検査する。IRQ priorityはpending64通り×IUS64通りを、実装と異なる整数除算のoracleで確認する。vectorは実装のcode tableを期待値に使わず、手製のlow/high表を使う。2026-12-18に12924 checks PASS（Sigma SHA256 `3DB5BC44453C595850889D1D4B12E721B92787A10CE032785CDD4DAD743779EA`）。ROM起動の再実行、送受信、Zilog原本照合をこの結果へ含めない。

上記12924検査は2026-12-18時点の旧契約の記録。2026-12-23は同じ最適化済みSigma SHA256 `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82` で**15765 checks PASS**。全256入力値のreset mask、channel/hardware差、WR9 D5、ACK→RR2B→IUS解除の再要求、software-IACK A/B strictを追加した。MMU566、ROM診断器26、CPU400ケース・不一致0も再確認した。

## 機体への明示接続

core loaderはSCCと`src/machine.fs`をロードするが、deviceを自動接続しない。MMU reset後に`GS-MACHINE-DEVICES-RESET`でSCCを初期化し、A CTS/DCD=asserted、B=unassertedを注入してchainへ接続する。この端子値は指定MAME IIgsの互換方針であり、無接続実機の測定値ではない。

`GS-MACHINE-IRQ! ( asserted source-mask -- )`はsourceごとの要求をOR集約する。SCCは`GS-IRQ-SCC`のbitだけを更新し、他sourceの要求を消さない。`GS-MACHINE-ATTACH`はresetせずcallbackとchainを接続する。CPU power-onは入力IRQを消すため、その後に`GS-MACHINE-IRQ-SYNC`を呼ぶ。MMU reset後にchainを組み直し、下流deviceだけの再attachによる循環を避ける。

`scripts/test-machine.ps1`は36検査成功。MMU経由control転送、下流委譲、初期端子、IRQ source保持、masked WAI復帰、unmasked IRQ入口を検証した。ROM初期実行は [ROM_DIAGNOSTIC.md](ROM_DIAGNOSTIC.md) に記録する。
