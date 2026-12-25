# 標準ADB keyboardの純粋状態管理

メインで作者3131検査と独立1601検査を再実行し、入力指紋の前後一致を確認した。wire接続と自然OS入力の受入は別タスクで行う。

2026-12-23、3694。`src/adb-keyboard-state.fs` は標準US keyboardの状態とTalk0 payloadだけを扱う。native入力取得、ADB wire、MCU、GLU、guest memory、IRQにはアクセスしない。coreloaderへ自動追加せず、`src/apple2gs.fs` の後で明示includeする。ロード時は内部mapを作り、power-on RESETを行う。基数とsearch orderは呼出元へ戻す。

```forth
INCLUDE src/apple2gs.fs
INCLUDE src/adb-keyboard-state.fs
ALSO GS
4 TRUE GS-ADB-KEYBOARD-SCAN!
GS-ADB-KEYBOARD-PREPARE0  \ 00 FF true
TRUE GS-ADB-KEYBOARD-COMPLETE
PREVIOUS
```

一次資料と実MCU受信の根拠は [KEYBOARD_DEVICE_REFERENCE.md](KEYBOARD_DEVICE_REFERENCE.md)。Caps=$39、矢印wire3B〜3E、Control36を使う。Macintosh driverへ再割当されたcodeやToolbox表の誤差を転写しない。

## 対象と保持状態

標準handler1を対象とした仮想US modelで、同referenceの基本US表だけを実装する。A〜Z、数字、基本編集/記号、4矢印、基本keypad、左右Ctrl/Shift/Alt/GUIが対象。F-key、追加Home/Page/Help等、ISO/JIS固有、Reset/Powerのusageは広告せず、未知usageとして無視する。GUI→Command、Alt→Optionは既決定の対応。

HID usage0〜255の物理heldを256bytes、wire code0〜127の保持数を128bytesで持つ。左右modifierは同じwirecodeに集約し、保持数0→1だけpress、1→0だけreleaseを追加する。同じ物理press/releaseの重複は何も追加しない。

Capsは物理heldとlogical latchを分離する。重複ではないhost pressごとにlatchを反転し、on時39、off時B9を追加する。host releaseは物理heldだけを解放し、wireへ出さない。Reg2もlatchを参照する。host OSのCaps LEDとは独立した仮想device modelである。

## API

公開語のprefixはすべて `GS-ADB-KEYBOARD-`。

| suffix | stack / 動作 |
| --- | --- |
| `SCAN!` | `( usage held -- )`。対応usageの物理edgeを反映 |
| `REG2@` | `( -- word )`。標準Reg2の16bit値 |
| `LISTEN2!` | `( byte0 byte1 -- )`。受信は完了扱いとし、read-only状態を変更しない |
| `PENDING?` | `( -- flag )`。FIFOにtransitionがあるか |
| `PREPARE0` | `( -- byte0 byte1 true \| false )`。最大2transitionのsnapshotを用意 |
| `COMPLETE` | `( success -- )`。送信完了を通知。成功かつepoch一致の場合だけsnapshot分を消費 |
| `FLUSH` | `( -- )`。FIFOを破棄しepochを進める。物理heldとCaps latchを保持 |
| `BUS-RESET` | `( -- )`。FLUSH後、現在のlogical heldをwirecode昇順のpressへ再構成 |
| `RELEASE-ALL` | `( -- )`。通常key/modifierを解放し、physical Caps heldも解放。Caps latchは保持 |
| `RESYNC` | `( bitmap32 -- )`。32bytesの物理bitmapから差分を反映 |
| `RESET` | `( -- )`。power-on用。物理held、latch、FIFO、prepared packet、epochを全clear |

`bitmap32` はbyte `usage/8`、bit `usage&7` がそのusageのheldを表すLSB-first形式。未知usageのbitは無視する。RESYNCは最終物理行列からlogical保持数を先に求め、旧/新とも保持数>0のwirecodeへtransitionを出さない。例えばL-Ctrlのみ→R-CtrlのみはCtrl保持のままである。実際のlogical releaseを全て先に、その後pressを追加し、それぞれwirecode昇順とする。

RESYNCのCaps bitはphysical heldだけを合わせ、latchを反転しない。次の重複ではないphysical pressから通常のtoggleを再開する。RELEASE-ALLとBUS-RESETは、Capsのlatchを消去する操作ではない。

## FIFOと原子性

FIFOは256transitions。最も古いtransitionをwire先頭へ、次を後半へ置き、1transitionなら後半はFF。pending無しのPREPARE0はfalseだけを返し、無入力packetを作らない。

SCAN!/RESYNC/RELEASE-ALLは候補行列・候補保持数・候補eventをprivate作業領域へ計算してから必要なFIFO空きを確認する。足りなければ `GS-ADB-KEYBOARD-QUEUE-FULL` (-4792) をthrowする。公開される物理held、保持数、Caps latch、FIFO内容/head/count、epoch、prepared snapshotは一切変更しない。呼出側は完了packetを消費した後、同じ操作を再試行できる。追加eventのないidempotent操作や左右集約状態の更新は、FIFO満杯でも可能である。

BUS-RESETはheld codeごとに1pressを再構成する。このmapの異なるwirecode数は128未満なので、空にした256byte FIFOへ必ず収まる。これは物理heldの仮想再走査modelであり、keyboard内CPUの動作を再現したという保証ではない。

## prepared packetの寿命

1packetだけをin-flightとして扱う。同じepochでPREPARE0を再度呼ぶと同じsnapshotを返す。後続のSCAN!はFIFO末尾へ追加できるが、既存snapshotのbytesや消費数を変えない。COMPLETE(false)はFIFOを消費せずpreparedを解放する。次回PREPARE0は、その時点の先行最大2transitionから新しく用意する。

FLUSH/BUS-RESETはepochを進め、古いprepared packetをstaleにする。staleが残っている間のPREPARE0は、新しいFIFOにデータがあってもfalseを返す。古いwire完了のCOMPLETE(true/false)はstaleを解放するだけで、新しいFIFOを消費しない。その後、新しいPREPARE0を行える。

RESETはpower-onの完全初期化であり、wire側が送信と古い完了callbackをcancelしてから呼ぶ。引数にpacket tokenを持たないAPIなので、古いpower-on以前の完了callbackを、新しいpacketのCOMPLETEとして渡してはならない。

## Reg2とadapter境界

REG2@は予約bitを1として返す互換model。Delete bit14、Caps13、Ctrl11、Shift10、Option9、Command8はactive-low。Reset bit12は常にup。標準handler1でLEDや拡張Reg2を広告せず、LISTEN2!は物理状態や予約bitを変更しない。予約bit=1/Listen2 read-onlyは今回明示したmodel policyであり、原本の予約bit値保証とは分ける。

Reg3、address、handler交渉、SRQ、activator、self-test、wire上のcollision/attention/timeoutはadapter側の担当。adapterはpayloadの送信成功/失敗をCOMPLETEへ渡す。PENDING?は残存FIFOを表し、guest IRQを直接立てる語ではない。

監視用に `HID`、`HELD`、`QUEUE` 配列と `HEAD / COUNT / CAPS / EPOCH / PREPARED / PREPARED-EPOCH / PREPARED-COUNT / BYTE0 / BYTE1` 変数を公開する。直接書き換えない。`TMP-*` とstage/push/map生成語はprivate作業用であり、公開状態の更新には上記APIを使う。

## 検証

```powershell
pwsh -NoProfile -File scripts/test-adb-keyboard-state.ps1
```

作者fixtureは通常key、左右集約、Caps、Reg2 read-only、snapshot中の後続入力、成功/失敗commit、epoch破棄、BUS-RESET再構成、logical RESYNC、FIFO overflowの全公開状態保持と再試行を検証する。wireやnative windowを使わない。独立fixtureと、実MCUへ接続した後の自然poll/OS入力受入は別の検証として扱う。

Resetキーは`GS-ADB-KEYBOARD-RESET-KEY! ( held -- )`で送る。FIFOには1件(押下7F、解放FF)として入り、送信時は同じcodeを2つ並べた専用packet(7F7F/FFFF)になる。前後の通常キーとは1つのpacketにまとめない。
