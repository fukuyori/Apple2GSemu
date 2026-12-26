# ADB GLUとCPUコマンドの論理モデル

2026-12-23、tque 3581／3582／3583。一次資料・参照モデルの相違は [ADB_REFERENCE.md](ADB_REFERENCE.md)。MCU命令そのものを実行するモデルではない。

## ラッチ・受付・IRQ

core loaderは`src/adb.fs`をロードする。機体の`GS-MACHINE-DEVICES-RESET`がSCCに続きADBを初期化し、MMU device chainへ接続する。RTC、videoはその上へ順に接続する。ロードだけではdeviceを自動接続しない。

CPU command latchとMCU data latchを分離し、C026 writeでcommand-fullを立てる。受理は1 GS tick後の共通イベントで行う。複数byteコマンドは必要parameterが揃うまで処理せず、configは入力address/layout/repeatに対して応答repeat/layout/addressを返す。synchはROM01の4parameterでmode/address/layout/repeatを設定する。

C027 readでdata ackをarmし、続くC026 readでfullを解除する。C026だけの連続readはlatchを保持する。複数byte応答の次byteは1 GS tick後に配置する。CPUがポートをpollしなくてもイベントにより応答とIRQを発生させる。この1 GS tickは互換方針であり、MCUの実測latencyではない。RESETや応答中断で予約イベントを取り消し、他deviceが再利用したslotを消さない。

C027のCPU書込みはIEの54だけを変更する。keyboard/data/mouseの各fullとIEから要求を合成し、`GS-ADB-IRQ-XT ( flag -- )`で機体へ通知する。機体のsource bit `GS-IRQ-ADB`は2。SCCのsource bit1とOR集約し、一方の解除で他方を消さない。

## 入力と設定

`GS-ADB-ASCII! ( ascii modifiers held -- )`は論理ASCII入力の注入口。物理キーをASCIIへ変換する処理ではない。C000のASCII/strobe、C010のstrobe解除、C025のmodifier、C027のkeyboard-fullを別状態にする。一次表に従いC000/C027 readでkeyboard-fullを解除し、strobeはC010で解除する。旧MAMEのstrobe連動IRQとは区別している。

C000..C00F readはkeyboard latchのMAME互換mirrorとして同じ値・副作用を持つ。実MCUを接続したGLUも同じaddress mirrorを持つが、C000既存仕様どおりstrobe/fullを保持し、C010で解除する。write側のMMU softswitchは変更しない。alias全16address・全256入力値、bank00/01/E0/E1、native16bit LDAの後半C001を検査した。

flushはbufferの通知とstrobeを消し、最後のASCII・modifier・heldを保持する。keyboard MCU resetはこれらも初期化する。初回の空latch・mode0はHLEの決定的な初期方針であり、実機の全reset byteを保証しない。初期configは無効とし、setConfig/synch前のreadConfigで00固定応答を返さない。

C061は外部SW0とCommand、C062はSW1とOption、C063は外部SW2からbit7を合成する。CommandとOptionは、C025ではなくMCUのport 3の出力(`GS-ADB-PINS`)から取る。他のキーを押している間、firmwareはC025を更新しないため(2026-12-26に訂正、[ADB_REFERENCE.md](ADB_REFERENCE.md))。`GS-ADB-SWITCHES`はSW0..2のbitmaskで、新規時は0とする。keyboard MCU resetでは外部switchを消さず保持する。無入力は入力状態から非assertを計算し、C063へShiftを接続しない。下位7bitは一次資料ではundefinedのため、MAME互換方針でfloating値を合成する。C015等のstatus下位0ルールを流用しない。

## 対応範囲とstrict境界

対応するCPU commandは01 abort、02 resetKbd、03 flushKbd、04 setModes、05 clearModes、06 setConfig、07 synch、0A readModes、0B readConfig、0C readADBError、5x enableSRQ、7x disableSRQ。設定・応答・中断はいずれも保持状態から処理する。

read/writeMicroMem、version、設定前configは`GS-ADB-STATE-REQUIRED (-4601)`で停止し、command、parameter数・内容、要求addressを保持する。以前の名前`GS-ADB-MCU-ROM-REQUIRED`も同じ値のaliasとして保持する。必要なのはcontroller状態の生成規則であり、ROMファイルのbyteを直接読めばよいとは限らない。実際に要求された範囲を調べて必要データと実装方法を決める。未知のmemoryやversionを0／05で返さない。

mouse C024、keyCode commandのキーマップ変換、charset/layoutのwire framing、system reset pulse、ADB物理bus機器コマンドは`GS-ADB-UNSUPPORTED (-4600)`とする。busy中のcommand writeは`GS-ADB-BUSY (-4602)`。mouse fullを直接注入するIRQ試験を、mouseの実操作や転送の検証とは扱わない。

## 試験とROM実行

```powershell
pwsh -NoProfile -File scripts/test-adb.ps1
pwsh -NoProfile -File scripts/trace-rom.ps1 -Video -MaxInstructions 1000000 -TraceEntries 64
```

**8066 checks PASS**。全256mode、configの設定順・逆順応答、data ack、非I/O時のイベント・IRQ、全64full/IE組合せ、keyboard/strobe/modifier、reset/flush/abort境界、イベント取消し、switch/floating、strict command、MMU chainとSCC要求保持を独立に検証した。abortは応答列の破棄処理であり、任意の未完parameterを値01と区別せず横取りする機能にはしていない。

ROMは初期synch `07 → 00,32,00,24`を通過した。C061を入力状態と結び付けた後、**109799命令**で`FF:8552`から`E1:C046`のreadが未接続board IRQレジスターにより停止した。303443 cycles、3205652 ticks、IRQ/NMI/ABORT=0。MCU memory/versionの要求にはこの実行では到達していない。Monitor/BASIC・OS起動には至っていない。

reportにはADB command、parameter、full/IE、要求address、IRQと直近64件のC026/C027転送を残す。ROM、取得資料、MCUデータ、生成traceはGitへ登録しない。Sigma SHA256は既存の`46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。


## SRQ許可とcontroller状態の要求

5x/7xは対象addressの低nibbleを16bit SRQ maskへ反映する。disableで当該addressの保留要求を破棄し、他address・mode/configを保持する。初期mask0とpending破棄はHLE方針。busで実際に送信が行われないとの保証にはせず、独自の成功応答byteも生成しない。全16addressのset/clearを独立試験した。物理bus上のSRQ配送自体はこの追加範囲へ含めない。

board IRQ接続とSRQ disable通過後、ROMは109909命令でcommand09、parameter51,00の**MCU RAM $0051**要求に到達し、-4601で停止した。この番地は0000..005Fの96byte RAM内であり、ROMではない。資料から用途・初期値・更新条件を確立できず、旧HLEの一括0初期化を根拠には採用しない。

再開方法は、対象M50740 firmwareの指定とMCUの初期化・event実行モデルを追加する方法、またはfirmware解析・実機traceから$51のHLE仕様を確立する方法をレモンと決める。単発のbyte値やROMファイルの読込みだけでRAMの動的状態が生成されたとは扱わない。詳細は [ADB_REFERENCE.md](ADB_REFERENCE.md)。


## ROM01実MCU backend

通常ROM診断は選定済みM50740 firmwareを実行し、GLUを介して通信する。旧HLEのメモリ状態応答は使用しない。接続・試験・strict境界は[M50740.md](M50740.md)、命令と配線の根拠は[M50740_REFERENCE.md](M50740_REFERENCE.md)を参照。
