# ADB keyboard資料照合

2026-12-23、3687。仮想keyboardを実M50740へ接続する前の資料・部分実行結果であり、keyboard backendの実装完了ではない。ROM、GLU、既存sourceは変更していない。

## 一次資料

- [Guide to the Macintosh Family Hardware, Second Edition](https://vintageapple.org/inside_o/pdf/Guide_to_Macintosh_Family_Hardware_2nd_Edition_1990.pdf)：印刷306/PDF345 Fig8-9とTable8-6、印刷307/PDF346 Table8-7/8、印刷308/PDF347 Fig8-10、印刷309〜310/PDF348〜349 Table8-9〜11、印刷315〜316/PDF354〜355のcommand説明。既存PDFの原本画像を再確認した。
- [Apple IIgs Toolbox Reference Volume1](https://apple2.gs/downloads/library/Apple%20IIGS%20Toolbox%20Reference%20Volume%201.pdf)：3-20〜3-22、Table3-4/5。keyboardごとの実コードはそのkeyboardのreferenceを参照するよう本文が明記する。
- [Apple Technical Note HW01](https://leopard-adc.pepas.com/technotes/hw/hw_01.html)：Apple Keyboard Protocol、Autopolling、Bus Initialization、handler変更の説明。
- [Apple Technical Note TN2450 Table1](https://developer.apple.com/library/archive/technotes/tn2450/_index.html)：USB HID keyboard pageのusage番号と物理key名の対応。ADB keycode表そのものではない。
- [Apple IIgs Owner’s Guide p48](https://apple2.callapple.org/manuals/gsowners/page48.html)：Caps Lockは一度押すと物理的にdownへlockし、次の押下でupへ戻る。

固定MAME比較はrevision `8d21d5fd131a4382efb0144ca76be77fc57e3c14` の [adbhlekeyboard.cpp](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/devices/bus/adb/adbhlekeyboard.cpp) / adbhle.cpp。BSD-3-Clause、R. Belmontほか。私有copyを読み比べただけでコードを移植していない。

## 確定した差

| 論点 | 一次資料・実ROM | 固定MAME / Toolboxとの関係 |
| --- | --- | --- |
| Caps Lock | Fig8-9/10でwire code=$39、Shift=$38 | Toolbox Table3-5のCaps=38はこのkeyboardの実codeと一致しない。MAMEは39 |
| F2 | Fig8-10で$78 | Toolbox Table3-5は$7B。MAMEは78。protocol3の右Shift=$7Bとも区別 |
| 矢印 | wire左3B/右3C/下3D/上3E | Macintosh driver側7B/7C/7D/7Eへの再割当をTable8-6/9が明記。driver codeをwireへ流さない |
| Control | wire36 | Macintosh driver code3Bと混同しない |
| Talk0順序 | Table8-7の先頭keyは上位byte。実ROMもwire先頭→後半の順に処理 | MAMEはqueue先行keyをdata[1]、次key/FFをdata[0]へ置き、data[0]から送るため順序が逆 |
| Reg2極性 | Table8-8は0=down | MAMEはinitialFFに対してpressedでOR、releasedでAND NOTとしており、この点は一次極性と反対 |

## 標準keyboard Reg2

default address2、標準handler1を対象とする。16bitをwire上位byte→下位byteとして扱う。

| bit | 意味 |
| --- | --- |
| 15 | 予約 |
| 14 | Delete（Backspace） |
| 13 | Caps Lock |
| 12 | Reset |
| 11 | Control |
| 10 | Shift |
| 9 | Option |
| 8 | Command |
| 7〜0 | 予約 |

有効key bitは0=down、1=up。例えばShiftだけのdownはbit10をclearする。modifierはTalk0でも通常のpress/releaseを通知し、Talk2でも現在状態を返す。左右を共通codeへ集約するhandler1では、同じcodeの保持数が0→1の時だけpress、1→0の時だけreleaseを生成する。左右を交互に押し離ししても、他側が押されている間はreleaseしない。

予約bitのread値はTable8-8に定数指定がない。MAMEのFF/FFを使うなら、予約bitを1とする互換modelとして明記し、有効key bitだけactive-lowで更新する。予約値まで一次保証とは呼ばない。

拡張keyboardはTable8-11でbit7=NumLock/Clear、6=ScrollLock、2/1/0=Scroll/Caps/NumのLEDとなり、0=downまたはLED on、Listen2で変更可能なのはLED bitである。標準handler1の予約低byteへ、このLED機能を広告しない。標準Reg2の物理key状態をListen2で変更する定義は本資料の表にはないため、実装時に受信完了とread-only維持のpolicyを固定する。

## USB HIDからwire keycodeへの照合表

以下は全て16進。USB番号はpage07 usageであり、ASCIIや文字INKEYではない。標準US layoutの物理位置をFig8-9と照合した。未知usageへ推測でcodeを割り当てない。

| HID usage / key列 | ADB wire code列（同じ順） |
| --- | --- |
| 04〜1D / A〜Z | 00 0B 08 02 0E 03 05 04 22 26 28 25 2E 2D 1F 23 0C 0F 01 11 20 09 0D 07 10 06 |
| 1E〜27 / 1 2 3 4 5 6 7 8 9 0 | 12 13 14 15 17 16 1A 1C 19 1D |
| 28 Return / 29 Esc / 2A Backspace / 2B Tab / 2C Space | 24 / 35 / 33 / 30 / 31 |
| 2D minus / 2E equals / 2F left bracket / 30 right bracket / 31 backslash | 1B / 18 / 21 / 1E / 2A |
| 33 semicolon / 34 quote / 35 grave / 36 comma / 37 period / 38 slash / 39 Caps | 29 / 27 / 32 / 2B / 2F / 2C / 39 |
| 4F right / 50 left / 51 down / 52 up | 3C / 3B / 3D / 3E |
| 53 keypad Clear / 54 divide / 55 multiply / 56 subtract / 57 add / 58 enter | 47 / 4B / 43 / 4E / 45 / 4C |
| 59〜61 / keypad1〜9 | 53 54 55 56 57 58 59 5B 5C |
| 62 keypad0 / 63 decimal / 67 equals | 52 / 41 / 51 |
| E0/E4 Ctrl / E1/E5 Shift / E2/E6 Alt / E3/E7 GUI | 36 / 38 / 3A / 37 |

Alt→Option、GUI→Commandはレモンの既決定。ISO/JIS固有usage32/64や国際keyは、このUS表から類推しない。keyboard実装でその入力を対象へ加える時に、該当layoutの原本とSigmaのSCAN-SUPPORTED?を照合する。

Fig8-10の追加keyは次の通り。標準keyboardに存在したkeyと、仮想deviceへ追加する機能の範囲を区別する。

| HID / key列 | wire code列 |
| --- | --- |
| 3A〜45 / F1〜F12 | 7A 78 63 76 60 61 62 64 65 6D 67 6F |
| 68〜6A / F13〜F15 | 69 6B 71 |
| 49 Help/Insert / 4A Home / 4B PageUp / 4C ForwardDelete / 4D End / 4E PageDown | 72 / 73 / 74 / 75 / 77 / 79 |

handler3で右Shift/Option/Controlを別codeにする拡張protocolは別仕様であり、標準handler1の左右集約へ混ぜない。key releaseは通常code OR80。Reset/Powerはpress=7F7F、release=FFFFの2byte特別packetで、通常の1key表へ押し込めない。

## Talk0・SRQ・Flush/Reset

Talk0は最大2transition。先に起きたtransitionをwire先頭へ、次を後半へ置く。1transitionの場合は先頭に置き、後半をFFとする。FF補充は今回の実ROM受信probeで無害と確認した互換条件であり、Table8-7自体はunused欄の定数を説明していない。pending無しでは応答を捏造せずtimeoutを許す。

SRQはpendingを知らせるためcommandの終端で行い、任意のbus位置でlowを開始しない。register3のSRQenableを守り、無効中もhostのTalk0にはpendingがあれば応答する。正常送信完了までqueue消費をcommitせず、collision・途中attention・resetの境界はbus実装の契約と揃える。

Flushは入力bufferを消去し、key-upも失われ得る。Toolbox3-21はFlush、reset、SRQ disableでkey-upを失うとautorepeatが残る点を明記する。勝手に全key-upを生成して消去前のqueueと混ぜない。SendReset/global resetはpower-on状態へ戻し、address/handler/pending/SRQを初期化する。host物理heldを再構成するresyncとdeviceのFlush処理は別の操作として設計する。

Capsのcode39とReg2 bit13に加え、Owner’s Guide p48で実keyboardのlatching動作を確認した。実MCUも39をdown、B9をupとして扱い、pressごとのtoggleを代行しない。したがってmomentaryなhost Caps press/releaseをそのままwireへ流すとCapsは保持されない。

実装案はvirtual keyboardにCaps latchを持ち、hostの重複ではないpressごとに反転し、on時39/off時B9を送る。hostの物理releaseはwireへ流さず、Reg2 bit13も同じlatchへ合わせる。このhost→latch変換をvirtual deviceのmodelとして採用する案をmainへ報告した。native Caps LEDとの同期やfocus/reset後のlatch保持は別の境界であり、keyboard transportの状態設計時に定義し、自然poll後の文字caseまで確認する。文字INKEYやhost repeatを並行注入しない。

## 実ROM部分probe

私有 `tmp/keyboard-receive-order-probe.fs` は既存receive probeを基に、ROMのreceive routineへ通常のstart/data/stop36edgesを与え、受信後に本来のkeyboard処理継続点へ戻す。ROM bytesやGLUへkeyを直接注入せず、M50740自身がP2をpollしてpacketを受信する。

| wire bytes | key処理entryへ入った順 | 最終MCU modifier状態 |
| --- | --- | --- |
| 38 B8 | 38 → B8 | Shift up |
| B8 38 | B8 → 38 | Shift down |
| 38 FF | 38 → FF（FFは無害） | Shift down |
| FF 38 | FF → 38 | Shift down |

first wire byteは受信RAM44、secondはRAM43に入り、下降するbuffer addressを理由にwireを逆順へする必要はない。実行は受信後のkeyboard処理までの部分fixtureであり、startup discovery、自然Talk0、SRQ arbitration、OS入力の受入成功には数えない。

結果は私有 `tmp/keyboard-reference-probe-result.json`、2probeともexit0、全source・probe・MCU ROM・Sigmaのhash before/after一致。FF control writeは各0。ROM SHA256は `3AFBE899E4B4DE8013BAC5AF45CF5EE7ED7E3513F3D303FE4AD798E318964B7C`、Sigmaは `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。

追加の私有 `tmp/keyboard-caps-sequence-probe.fs` はMCU状態をpacket間でresetせず、39 FFでCaps状態を立て、続くB9 FFで解除し、39 B9の同packetでも解除されることをassertした。各36edges、FF control write0。これがhost側にlatchを設ける判断の実ROM根拠となる。

次のkeyboard実装では、同じ順序のpress/release、単key＋FF、左右modifier集約、Talk2のactive-low、Flush後のheld再構成を実MCUの自然pollで検証する。原本PDF画像、ROM派生の私有disassembly、probe結果は公開Gitへ追加しない。
