# SCC制御・IRQの初期互換モデル

現時点ではcore loaderへ登録せず、ROM診断にも未接続の参照モデルである。独立試験の準備は完了したが、Zilog公式原本のreset/variant照合は外部アクセス許可待ち。SCC作業全体の完了とは扱わない。

`src/scc.fs` はROM起動に必要なZ8530基本registerのcontrol処理を担当する。外部serial、AppleTalk、RX/TX data転送は未対応で、data accessは `GS-SCC-UNSUPPORTED` (-4580)をthrowする。空byteや送信成功を返して起動を迂回しない。設定registerへ書けることは、設定した通信方式が動作することを意味しない。

根拠と候補の区別は [SCC_BOOT_REFERENCE.md](SCC_BOOT_REFERENCE.md) を参照。Apple Hardware Reference第2版p159〜164とApple TN18は資料担当が実読した。共有pointer・細かなbit・priority等は指定revisionのMAME内のZilog manual引用を確認した参照互換契約であり、Zilog公式原本の直接確認や実機測定とは区別する。MAMEコードを移植していない。

## 接続と状態

| word / variable | 契約 |
| --- | --- |
| `GS-SCC-ATTACH` | 現在のMMU DEVICE read/writeを保存してchain。C038=B control、C039=A control、C03A=B data、C03B=A data。非該当は元の24bit address/byteで下流へ委譲 |
| `GS-SCC-RESET` | pointer、pending、REQUESTS、IUSと初期controlをreset。設定済baud定数/有効性、WR2、注入した端子状態、IRQ callbackは保持する |
| `GS-SCC-POWER-ON` | 端子status、baud定数の有効性と初期vectorを0へ初期化してRESET。0はこの初期モデルの入力policyであり、実機の無接続pin値の主張ではない |
| `GS-SCC-IRQ` | 0/非0。MIEとpriority/IUSを反映したSCC自身の要求線 |
| `GS-SCC-IRQ-XT` | 0またはcallback `( flag -- )`。IRQ値が変わったとき呼ぶ。CPU `GS-IRQ` は直接書き換えない |
| `GS-SCC-SET-PINS ( rr0-status channel -- )` | B=0/A=1。論理status DCD08/SYNC10/CTS20/BREAK80を注入し、enabled変化をexternal latch/IRQへ反映する。CTS/DCDの1はactive-low pinのassertedを意味する |
| `GS-SCC-INITIAL-PINS ( rr0-status channel -- )` | 初期環境のsnapshotを設定。edgeを起こさずexternal latch/pendingを解除。Apple固有の初期端子policyを明示的に選ぶ入口 |
| `GS-SCC-CONTROL! ( byte channel -- )` / `GS-SCC-CONTROL@ ( channel -- byte )` | control portと同じpointer操作。MMU経由と違ってCPU/bus時刻は進めない |
| `GS-SCC-ACK ( -- vector )` | 診断用の明示ack入口。CPUへの自動IACK接続は行わない。MIE=1の最高eligible REQUESTをIUSへ置換し、RR3のcause pendingは保持する。MIE=0ではIUS/REQUESTSを変更しない。戻り値は診断用status vectorであり、physical IACK busの出力値保証ではない |

ATTACHは同じhookが最上位にある間は再実行可能。MMU-RESETがDEVICE hookを初期化するため、MMU reset後は必要なdeviceを再attachする。別deviceが上位へchainした後にSCCだけを再attachして循環させる使い方はしない。

## register契約

pointerはchipで共有する参照互換方針。WR0のlow3bitと08 point-highでregister0..15を選び、次のcontrol read/write1回で消費し0へ戻る。直接data port操作はpointerを消費しない。例: C039へ0B、次に50を書けばA WR11=50であり、0Bを十進11以外のcommandとして読み替えない。

WR2 vectorとWR9 interrupt/resetはchannelで共有。WR9の40/80/C0はB/A/全体のresetで、同時にlow6bitのcontrolを書き込む。片channel resetは相手の設定・pendingを消さない。MIE=0はIRQ出力をgateし、RR3 pendingを消さない。

通常の設定WRを保持し、RR12/13は書き込んだbaud定数を読み返す。reset表の未確認bitを0として観測させないため、POWER-ONでWR12/13 readbackを未確認にし、software設定前のreadはstrict errorとする。設定済baud定数とWR2は、参照実装のresetで書き換えない事実に沿ってRESET/channel-reset/WR9全体-resetでも保持する。内部格納領域の0初期化はhardware reset値の保証ではない。

RR0は空TXの04、underrun/EOMの40と注入端子・external latchを組み合わせる。RR1の初期07は空送信系のall-sent01とresidue06を選んだ互換policyであり、all-sentのhardware reset確定値とはしない。WR15初期F8は参照モデルの値である。

RR3AはB external/TX/RX=01/02/04、A external/TX/RX=08/10/20。RR3Bは0。RR3 readでackやIUS設定を行わない。基本aliasは4→RR0、5→RR1、6→RR2、7→RR3、9→RR13、11→RR15、14→RR10。RR15はWR15&FA。RR2Aは元WR2、RR2Bは未ackのREQUESTSの最高priorityを選んでstatusを合成し、VIS=0でもstatusを含める。status-high/lowのbit順も区別する。

WR0 commandはexternal reset、TX pending reset、error reset、highest-IUS resetを処理する。SDLC abort、next-receive rearm、RX/TX CRC resetは未対応でthrow。TX underrun/EOM resetはRR0 bit6を解除する。dataとRR8、SDLC RR10/alias14、WR3 Enter-Hunt、WR14上位DPLL command、WR15 bit0/2の拡張、WR9 software-IACK modeのRR2B readはstrict error。基本registerモデルへESCC機能を混ぜない。

## external IRQと限界

WR15で有効な端子statusをlatchし、WR1 external IEでpendingをgateする。IEを無効にすると当該pendingを解除し、latchが残った再enableではpendingを再評価する。latch中の別変化が残る場合、最初のreset-externalはsnapshotを現行状態へ更新してpendingを保持し、次回resetで差がなくなれば解除する。MIEの変更とは独立する。

TX IEを立てるだけでは初回TX pendingを生成しない。初期モデルはTX/RX data accessをstrictにするため、実通信のbuffer遷移や受信条件によるRX/TX IRQは未実装である。priority試験ではpending配列へ診断値を直接入れ、IRQ/IUS/vectorの論理を試す。これを通信IRQのend-to-end検証と扱わない。

公称priorityはA RX>A TX>A external>B RX>B TX>B external。RR3のcause pending、未ackのREQUESTS、IUSを別に保持する。明示ACKで選択したREQUESTだけを解除しIUSを設定する。RR3 readではこの変更を行わない。IUSは同priority以下のIRQを抑止し、高priorityは通す。RR2BはIUSによるIRQ抑止と独立に未ackのREQUESTSを選択する。CPUのIRQ集約は別担当であり、SCCからCPU pinへの接続をこのモジュール単独では行わない。

## 保留と検証記録

Zilog公式manualの直接照合、variantごとの正確なreset mask、software-IACK、RX/TX/SDLC/CRC、BRG/zero-countの時刻進行、SYNC/HUNT遷移、実機端子、実serial時刻は未実装／未検証。設定WRを保持するだけでこれらのengine動作を実装済みとは扱わない。RR2BとACKのREQUEST/IUS分離はMAMEの該当箇所を実読して照合した参照互換契約であり、Zilog原本や電気的IACKの検証ではない。

試験は `./scripts/test-scc.ps1`。pointer消費・共有、WR2/WR9、256個のbaud定数readback、RRalias、MIE/IE、external latch、priority/IUS、vector low/high、channel reset、strict操作、MMU chain/実bus入口を手製transactionで検査する。IRQ priorityはpending64通り×IUS64通りを、実装と異なる整数除算のoracleで確認する。vectorは実装のcode tableを期待値に使わず、手製のlow/high表を使う。2026-12-18に12924 checks PASS（Sigma SHA256 `3DB5BC44453C595850889D1D4B12E721B92787A10CE032785CDD4DAD743779EA`）。ROM起動の再実行、送受信、Zilog原本照合をこの結果へ含めない。

メインも最適化済みSigma SHA256 `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82` で12924 checks PASSを確認した。参照モデルの独立検証済み範囲と原本未照合の限界を分けて共有し、原本確認前にROMへ自動接続しない。
