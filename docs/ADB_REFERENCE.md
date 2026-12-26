# ROM01のADB初期化・応答・IRQの資料対応

2026-12-23、tque 3581。CPU→ADB microcontrollerの契約と、ADB bus上のdevice commandは別に扱う。ROM43376命令後のE1:C026 read停止を調べるための資料整理であり、Monitor/BASIC起動完了の記録ではない。

## 参照資料

- Apple IIgs Hardware Reference第2版、印刷125〜133。既存の`tmp/rom-adb-149.png`〜`157.png`を使い、C026表6-3、C000表6-4、C025表6-5、mouse表6-6、C027表6-7を画像で確認した。
- [Apple IIgs Toolbox Reference Volume 1](https://mirrors.apple2.org.za/ftp.apple.asimov.net/documentation/programming/65816_gs/Apple%20IIGS%20Toolbox%20Reference%20Volume%201.pdf)、印刷3-17〜21、表3-3/3-4、および3-28〜29。PDF77/80ページの表を画像で確認。保存先`tmp/pdfs/iigs-toolbox-volume1.pdf`、SHA256 `0EA007DBD4EADD99E818ADA94D022EED063D5C5D3EE4C5FCD7925E43331283F6`。
- [Apple Technical Note #106、ADB Addendum](https://mirrors.apple2.org.za/Apple%20II%20Documentation%20Project/Computers/Apple%20II/Apple%20IIGS/Documentation/Apple%20IIGS%20Technical%20Notes%2092-108.pdf)、1992年5月、Dave Lyons。setModes/clearModesのうち40=Shift+Caps lowercase、10=keyboard buffering、08=dual-speed keys、04=fast space/deleteを確認した。
- [MAME mame0240 apple2gs.cpp](https://github.com/mamedev/mame/blob/mame0240/src/mame/drivers/apple2gs.cpp)。先頭のBSD-3-Clause/R. Belmontを確認後、旧HLEのcommand長・応答・初期化を読んだ。保存先`tmp/adb-mame0240.cpp`、SHA256 `0E4C6A7F8DB1209BD5518B068F64F5294D620B5B7DFBA867B477B66AFC7859E1`。
- 既存の`tmp/3164-mame-apple2gs.cpp`はMCU firmware実行側のGLU handshakeを参照する。旧HLEと同じ実装ではない。新しい外部ソースの移植は行わない。
- [Neil Parker, Inside the Apple IIGS ADB Controller](https://llx.com/Neil/a2/adb.html)はMitsubishi資料と著者の逆アセンブル・読者情報による二次資料。ROM0/1のM50740、96byte RAM、1400..1FFFの3KiB ROM、MCU側GLU mapの整理に使用する。著者が正確性を保証しない旨を明記しており、一次資料と区別する。

## CPU側のlatchとIRQ

3646で実媒体loaderがnative 16bit accessの後半としてC001をreadし、接続不足で停止した。Hardware Reference印刷128〜129のC000 latch/strobeを基礎とし、read aliasは固定参照MAME `tmp/3164-mame-apple2gs.cpp` の`c000_r`（C000..C00Fすべて同じkeyboard latch）に合わせる。固定source SHA256は118095CAD5E8FE5EAC2664E8B1869B53489C3ECE08869A0BA586F950A0856017。[現行sourceの同じdecode](https://github.com/mamedev/mame/blob/master/src/mame/apple/apple2gs.cpp)も照合した。一次資料が全aliasを明記したという説明にはせず、既存のMAME互換方針と区別する。readで80STORE等のwrite側softswitchは変えない。HLE側のkey-full ackと実MCU/GLU側の保持という既存差もそのまま維持する。

| ポート | 契約と副作用 |
| --- | --- |
| C000 read | 最後のASCII下位7bit＋新しいkeyのstrobe bit7。通常readだけでstrobeを消さない |
| C010 read/write | strobe解除。ASCII下位7bitを保持。readのany-key-downとstrobeを混同しない |
| C024 read | 相対mouse data＋bit7 button-up。bit6をsignとする7bit signed delta。データの組と読み出し位置を状態として保持する |
| C025 read | bit7 Command、6 Option、5 modifier更新のみ、4 keypad、3 key-held/repeat、2 Caps、1 Control、0 Shift |
| C026 write | CPU→MCU command latch。command受付、残parameter数、完了を区別する |
| C026 read | MCU→CPU data latch。responseを読む。CPU write側と同じ配列・同じfull flagにはしない |
| C027 read/write | 下表。writeできるIEは54のみ。fullやmouse-selectをCPU write値で消さない |

| C027 bit | 意味 |
| --- | --- |
| 7/6 | mouse full / mouse IE |
| 5/4 | data full / data IE |
| 3/2 | keyboard full / keyboard IE |
| 1 | 1=X available、0=Y available（Hardware Reference表6-7） |
| 0 | command full。CPUがcommandを書いた後、MCUが読み取ると解除 |

三つのfullとIEの組からADB IRQを合成し、機体側のIRQ集約へ通知する。一つのcauseを解除しただけで他causeやSCC/RTCのIRQを消さない。IEを切っても保留データそのものを捨てない。再enable時は残るfullを再評価する。

MAME現行GLUでは、C027を読んだ後にC026を読むとMCU→CPU data-fullを解除する二段階のackがある。C026を何度読んでも無条件にqueueを進めるモデルとは異なる。単独試験ではstatus readの有無、空latch read、連続した複数byte応答を別々に確認する。応答のない状態のreadはlatchの保持値であり、未実装commandを常に0の成功応答へ置き換える根拠ではない。

### 資料間の差を隠さない箇所

- Hardware Reference印刷130はmouse readをY→Xの二回と明記する。一方MAME現行GLUはX→Yの実装で、旧HLEもその順。順序を決める際はROMのC024/C027アクセスと独立fixtureを照合し、採用した互換方針を明記する。mouse実操作を行う段階までに解決する。今回のC026初期化の成功条件へmouse応答を偽造して追加しない。
- Hardware Reference表6-7はC000またはC027 readでkeyboard-full bit3解除と記す。一方現行MAMEはC027 readでdata-read ackをarmし、keyboard strobeはC010で解除する構造。keyboard-full、strobe、IRQ latchを同一状態に押し込まず、それぞれの解除条件を試験する。一次表と参照モデルの差はAPI注記と検証記録へ残す。

## CPU→MCU command

値は16進、parameter数はcommand byteを含まない。Toolbox APIのdataLengthとwire上のbyte数は、可変長commandでは別に確かめる。

| command | parameter数 | 処理・応答 |
| --- | ---: | --- |
| 01 abort | 0 | 中断。追加の成功byteを返す仕様にはしない |
| 02 resetKbd | 0 | keyboard MCUのreset。CPU resetとADB bus resetと区別 |
| 03 flushKbd | 0 | keyboard bufferをflush |
| 04 setModes | 1 | 指定maskを現在modeへOR |
| 05 clearModes | 1 | 指定maskだけ現在modeから解除 |
| 06 setConfig | 3 | **address/layout/repeat**の順に保持 |
| 07 synch | 4（ROM01） | **mode/address/layout/repeat**。ROM03の8byte拡張を混ぜない |
| 08 writeMicroMem | 2 | direct-page address、data。RAMとMCU I/O領域を区別 |
| 09 readMicroMem | 2（旧HLE契約） | address low/high。RAMまたはMCU ROMの1byte応答 |
| 0A readModes | 0 | 現在modeの1byte応答 |
| 0B readConfig | 0 | **repeat/layout/address**の順に3byte応答。setConfigの逆順 |
| 0C readADBError | 0 | 保持するerror byteを返す。無条件0成功にしない |
| 0D readVersionNum | 0 | 1byte version。ROM01で05は旧MAMEの互換候補 |
| 0E readAvailCharSet | 0 | API表3-3のdataLengthは1。旧MAMEの01,00応答とwire framingを区別する |
| 0F readAvailLayout | 0 | 同上 |
| 10 resetSys | 0 | reset lineを4ms low（Toolbox表3-4） |
| 11 keyCode | 1 | ADB keycodeを処理。ASCIIを無変換で代入する命令ではない |
| 40 resetADB | 0 | bus deviceのpending key-upも失われる。MCU resetとは別 |
| 4y transmitADBBytes | n+1 | y=7+n、n=2..8。device commandとpayloadの境界を確認する |
| 5x / 6x / 7x | commandにdevice指定 | SRQ enable / device flush / SRQ disable。未対応deviceの成功を偽造しない |

C026でdeviceからのresponse/statusを読む場合、表6-3のbit7=response、6=abort/error/strobe-flush、5=reset key、4=buffer flush、3=SRQ valid、2..0=返却byte数を扱う。このstatus形式をすべてのreadModes/readVersion等のraw MCU response byteへ一律にORしない。command種別ごとのresponse framingを分ける。

Toolbox表3-4は、複数byte commandは応答なしで10ms、synchは20msでtimeoutと記す。これはAPI/commandのtimeoutであり、MCUが各byteを受理する実機latencyをその値に固定する根拠ではない。有限の受付遅延、command-full解除、response配置時刻を仮想時計のeventとして表現し、選択値を互換モデル方針として記録する。

## 旧HLEの応答をコピーしてはいけない理由

mame0240のHLEには、setConfigを無視しreadConfigを000000にする処理、未収録memoryを0で返す処理、reset/flushをno-opにする処理、read commandのstateにHACKと記した箇所がある。起動実績があっても、これらをhardware契約にはしない。readModesやconfigは保持状態から返し、versionやcharset/layoutは検証できるmodel identityとして根拠を記す。対応できないcommand/memoryは値を埋めずstrict診断する。

## MCU ROMと診断の進め方

`roms/`を再帰検索した結果は131072byteのROM01、262144byteの別system ROMと256byteファイル2件であり、3072/4096byteの独立MCU ROMはなかった。system ROM内にMCU内容が含まれると推測して切り出さない。

最初にGLUのcommand/data latch・full/IRQ・traceを実装し、C026 read/write、C027前後値、command、parameter残数、response位置、tickを記録する。起動時に使用したcommandだけで必要なresponseとassetを特定する。readMicroMemがMCU ROM領域へ到達した場合、対応するM50740 ROMをレモンに指定してもらうか、HLEモデルの限界を承認してもらう判断へ進む。ゼロでchecksumを通す処理は入れない。

MCU命令を実行する方式と、GLUとcommandをHLEする方式は精度と必要assetが異なる。GLUと明確なcommandの実装には利用者の好みを尋ねる必要はない。ROMによるMCU ROM検査や特定firmware依存に到達した時点で、必要asset・実装範囲・推奨案を揃えてレモンに判断を求める。

## C061〜C063のbuttonとmodifier（2026-12-23追記）

GLU接続後、ROMは109793命令を完了し、FF:8538からE1:C061のreadで停止した。初期synchの07とparameter 00,32,00,24は通過している。これは追加の入力ポート契約が必要な停止であり、入力が来ていないこと自体を例外にする必要はない。

Hardware Reference第2版の印刷165〜168をPDF189〜192ページから画像化して確認した（`tmp/pdfs/gameport-189.png`〜`192.png`）。表7-15でC061=SW0、C062=SW1、C063=SW2。**印刷166のSwitch inputs本文は、bit7だけが有効で、残りのbyteはundefinedと明記する。** C011〜C01Fのstatusに用いた下位7bit=0の契約を流用しない。

Firmware Reference Beta Draft Appendix E、印刷E-12（PDF174ページ、`tmp/pdfs/adb-button-firmware.png`で画像確認）のC061/C062/C063定義（行547〜549）は、それぞれOpen Apple、Closed Apple、switch2と記す。現在のMAME IIgs配線は以下の組合せであり、Command/Optionの互換入力を裏付ける。

| read | bit7の状態 | C025との対応 |
| --- | --- | --- |
| C061 | gameport SW0またはCommand/Open Appleが有効なら1 | C025 bit7 Command(値の元は別。下の2026-12-26の追記) |
| C062 | gameport SW1またはOption/Closed Appleが有効なら1 | C025 bit6 Option(同上) |
| C063 | gameport SW2。MAMEはShiftとの合成を行わない | ShiftはC025 bit0として独立 |

SW0/SW1とmodifierをORすること、C063へShiftを合成しないことは、MAMEの参照配線として明記する。IIeのShift-key modificationをIIgs標準入力へ推測で追加しない。gameport状態とmodifier状態を別々に保持する。

**2026-12-26の追記(値の元の訂正)**: 当初はC061/C062をC025と同じmodifier状態から作っていた。本物のMCU firmwareで調べると、他のキーを押している間はC025のCommand/Optionが変わらない。一方、MCUのport 3はすぐに変わる(bit5=Command、bit4=Option)。参照のMAMEもC061/C062をport 3の最後の出力から作っている。そこで`GS-ADB-PINS`にport 3の出力を保持し、C061/C062はこれとgameport SWのORとした。C025はfirmwareが書いた値のまま返す。Super Mario Bros.で、6(右)を押したまま左Alt(Command)でジャンプできないことから見つかった。

下位7bitにMAMEがfloating busの下位7bitを合成していることを確認した。これは一次資料のundefinedを具体化する互換モデル方針であり、全実機phaseで同値になるという測定保証ではない。既存の走査floating busへ接続する場合、bit7は入力状態から、下位7bitは現在のfloating値から合成する。floating経路を有効にしていない場合の扱いは診断の設定として明記し、実機仕様として0と断定しない。

入力のない初期状態ではCommand/Optionとgame SW0..2をinactiveとして注入し、bit7=0を計算する。これは未実装機器をready固定値で通す処理とは異なる。独立試験には各modifier単独、各SW単独、OR、release、C025との一致、浮動下位bitがbit7へ漏れないことを含める。C061..63のwriteはread-only定義を尊重し、入力状態を書き換える操作にはしない。

## 5x/7xによるSRQ許可状態（2026-12-23追記）

board IRQ接続後、ROMは109813命令を完了し、command73（address3のdisableSRQ）でstrict停止した。これは既知のcommandであり、unknown commandを一律no-opにする対象ではない。

Toolbox Reference Volume1の表3-4続き、印刷3-21、PDF81ページを画像で確認した（`tmp/pdfs/adb-srq-table.png`）。一次資料が明示する内容は次のとおり。

| command | parameter数 | 作用・注意 |
| --- | ---: | --- |
| `50..5F` | 0 | 低nibbleのADB address xについてSRQを有効にする。呼出し前にSRQPollでfirmwareのSRQ listへ登録するよう注意がある |
| `70..7F` | 0 | 同addressのSRQを無効にする。pending dataやkeyboard key-upが失われる場合がある |

同印刷3-6の例ではaddress7へ`enableSRQ+7`をSendInfoへ渡し、dataLength0、data pointer未使用とする。SRQ listのポーリングは、bus上のSRQを受けて登録されたdeviceを調べるfirmwareの機構（同印刷3-3）。SRQPollの「deviceが存在すれば登録する」という契約と、5x/7xのMCU commandの許可状態を同じデータ構造とみなさない。

一次表はMCU内部のmask形式、device不在時の内部処理、実際にbusへ送るtransactionの有無、pending消失の全条件までは指定しない。「実機では必ずbus転送なし」と断定する根拠にはしない。旧MAME HLEの5x/7x無処理は機能仕様の根拠にしない。

ROM起動用HLEでは、以下を**明示的な論理モデル方針**として採用できる。

- 16address分のSRQ許可maskを保持し、5xで当該bitをset、7xでclearする。別addressの許可状態やmode/configを変えない。
- parameter byteを待たずcommandを消費し、command-fullの解除を既存GLUのMCU受理時刻に従って進める。ReadKeyMicroData系でないこのcommandに、独自の成功response byteを追加しない。
- device存在表とSRQ許可maskを分ける。存在しないdeviceの許可bitをsetしても、架空のdevice・SRQ・応答dataを生成しない。
- SRQの保留・配送と許可を分ける。addressがdisableなら、そのaddressの新しいSRQをCPU向けstatus/IRQへ配送しない。すでに配送した別addressのresponseやGLU keyboard/data-fullを一括消去しない。
- この段階のモデルにbus deviceのpending queueがないなら、disable時の実機の全pending消失を再現したと説明しない。入力やbus応答を追加する時点で、device pendingと配送pendingの解除範囲を試験へ追加する。
- reset時maskの値は一次表にない。決定的な初期化値をモデル方針として記録し、ROMの7x/5x列から状態を更新する。実機reset値と断定しない。

受入試験はaddress0..15のset/clear、他address保持、command73がaddress3だけを変えること、再enable、parameter/responseを追加しないこと、mode/config/既存GLU応答へ副作用がないことを含める。6xのdevice flushと40のbus resetは独立のcommandとして留保し、7xへまとめて実装しない。

## readMicroMem $0051での停止（2026-12-23追記）

SRQ許可状態を追加した後、ROMは109909命令を完了し、command09、parameter51,00で停止した。要求対象は**MCU RAM $0051**であり、MCU ROM領域ではない。当初の例外名`GS-ADB-MCU-ROM-REQUIRED`だけで「ROMファイルを読み込めば応答できる」と説明してはいけない。現在は`GS-ADB-STATE-REQUIRED`を正式名とし、旧名はaliasで保持する。

確認結果は次のとおり。

- Neil Parkerのmemory mapでは0000..005Fは96byteのRAM。$0051はこの範囲内にある。ただし、このbyteの用途、firmwareが設定する初期値、どのeventで更新するかの説明はない。
- Toolbox Reference印刷3-18のReadKeyMicroMemoryは、MCUのROMまたはRAMから1byteを読むAPI。$0051の意味やreset時の値を定義しない。
- mame0240の旧HLEは256byteの`m_adb_memory`を0初期化し、command09では配列から読む。$0051専用の初期化・更新契約は実装されていない。ここから$0051の実機値が0と結論しない。
- 追加比較として[GSplusのadb.c](https://github.com/digarok/gsplus/blob/main/gsplus/src/adb.c)を読んだ。先にrepo LICENSEのGPLv3、ソース先頭のKent Dickey/GSplus著作者表示を確認した。コード移植は行わずtmp保存だけにした。このHLEもRAM配列を読み、$0051の特別な説明・更新処理はない。別addressのmodifier合成やROM checksumを通す固定応答が存在するため、実機の内部RAM値を保証する資料として使わない。

既存資料と今回の公開資料検索では、$0051の意味・初期値・更新条件を裏付ける一次仕様を得られなかった。名前や用途を推測して値を返さず、停止を維持する。

### 再開に必要な判断

1. **対象M50740 firmwareを使う実行モデルへ進む（推奨）**。レモンが利用できる適切なMCU firmwareを指定し、M50740の命令・I/O・timer・GLUを実装して、初期化と入力eventからRAMを生成する。ROM01 system ROMだけでは代用しない。firmwareファイルの取得だけでこのRAM readが解決するわけではなく、実行モデルと検証が必要。
2. **HLEを維持し、内部RAM仕様の追加調査を先に行う**。対象firmwareの解析や実機traceで、$0051を含む要求addressの用途・初期化・更新条件を特定し、その仕様に基づくモデルを実装する。単発のRAM dumpや他エミュレータの0返却だけを動的契約の代わりにしない。

どちらも実施範囲と必要assetが変わるため、レモンへ概要と選択肢を示して判断を求める。別のdevice実装など独立作業は進められるが、$0051を仮の成功値で返してROM起動の達成範囲を広げない。


## 採用firmwareと実行方式（2026-12-23 11:07追記）

レモンが方式1を選び、`roms/341s0345.bin`が追加された。3072byte、SHA1 `97E421F5247C00A0CA34CD08B6209DF573101480`でROM01用参照定義と一致した。採用はM50740の命令・timer・I/O・GLUを実行する方式。内部RAMをHLEの固定応答で代用しない。指紋とROM03用との区別は [ASSET_VALIDATION.md](ASSET_VALIDATION.md)。作業は3592資料、3593CPU、3594機体/GLU、3595独立検証とROM再診断に分割した。
