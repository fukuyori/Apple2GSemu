# 共通ADB wireと標準keyboard adapter

3696、2026-12-23。[ADB_MOUSE.md](ADB_MOUSE.md)のwire decoder、期限、送信engineを共有し、keyboardの純粋状態をcallbackで接続する。別のwire engineをMCU hookへ重ねない。初期対象は一button mouse一台、標準US keyboard一台、異なるaddressの構成である。device内CPUや追加ROMは要求しない。第三者codeの移植はない。

## 接続と公開API

`src/apple2gs.fs`を読みGS vocabulary内で`src/mcu.fs`、`src/adb-mouse.fs`、`src/adb-keyboard-state.fs`、`src/adb-keyboard.fs`の順に追加する。keyboard state/adapterは内部でGS選択と基数を保存・復元する。core loaderは変更していない。

`GS-ADB-BUS-ATTACH ( -- )`は`GS-ADB-KEYBOARD-ATTACH`の同義語。mouse wireをMCUへattachし、keyboard callbackを登録する。同じbackendへの再attachは状態を保持する。別のsecondary backendを黙って上書きせず、-4785で拒否する。MCU POWER-ONでMCU hookが消えた場合は再attachで共通wireを再接続する。

| 公開観測 | 意味 |
|---|---|
| GS-ADB-WIRE-OWNER | 0=なし、1=mouse、2=keyboard。prepare時に固定するtransaction owner |
| GS-ADB-WIRE-TX-COUNT / RX-COUNT | 共通wireで成功したpacket/Listenの数。既存MOUSE TX/RX counterはmouse分のみ |
| GS-ADB-KEYBOARD-ADDRESS / HANDLER / SRQ-ENABLE | adapterの現在register3状態 |
| GS-ADB-KEYBOARD-TX-COUNT / RX-COUNT | keyboardの正常送信完了/Listen受理数 |
| GS-ADB-KEYBOARD-COLLISION / SELFTEST-FAILED | adapterのprotocol状態 |
| GS-ADB-KEYBOARD-REJECTED-HANDLERS | 未対応handler変更の拒否数 |

OWNERは正常TX stop完了、abort、Listen完了、Flush、無応答command完了で0へ戻る。送信準備後にhost入力が増えても、owner/payloadを取り直さない。純粋key stateのAPIは[ADB_KEYBOARD_STATE.md](ADB_KEYBOARD_STATE.md)、一次資料とbyte順の根拠は[KEYBOARD_DEVICE_REFERENCE.md](KEYBOARD_DEVICE_REFERENCE.md)を参照する。GUI→Command、Alt→Optionは承認済みmappingであり、別案への再確認は不要。

keyboard adapterの観測counterはinclude後の累計で、protocol resetでは保持する。keyboard stateのqueue COUNTとは別である。既存MOUSE名のTIME/STATE/RELEASED/ABORTSは共通wire engineの観測として使う。public mouse RESETはwire TX/RXを0へ戻すが、GENERATIONは増加を維持する。

## wire callbackの境界

callback XTはmouse単独時には全て0。既存mouse単独APIとtimingを維持する。secondaryを登録するadapterは次の一式を設定する。

| XT変数 | stack / 責務 |
|---|---|
| GS-ADB-WIRE-ADDRESS-XT | `( -- address )`。現在のsecondary address |
| GS-ADB-WIRE-PREPARE-XT | `( reg -- byte0 byte1 true \| false )`。送信snapshot。まだ消費しない |
| GS-ADB-WIRE-LISTEN-XT | `( reg byte0 byte1 -- )`。2byteとstopを検証した後だけ適用 |
| GS-ADB-WIRE-COMPLETE-XT | `( reg success collision -- )`。正常stopでtrue、abortでfalse。snapshot所有元へ通知 |
| GS-ADB-WIRE-FLUSH-XT | `( -- )`。有効なcommand stopの後に呼ぶ |
| GS-ADB-WIRE-RESET-XT | `( -- )`。共通reset時に全deviceを同期 |
| GS-ADB-WIRE-SRQ-XT | `( -- flag )`。pendingかつそのdeviceのSRQ enable |

wireがaddressからtargetを選び、共通clockで同じ36edgeを送る。mouseとkeyboardが同addressで、commandのtargetが曖昧な場合は`GS-ADB-WIRE-AMBIGUOUS (-4796)`。先に登録したdeviceを優先する処理や、二台分を一つの正常packetへ捏造する処理はない。Listenによるaddress変更自体は保持し、次の曖昧なtargetで拒否する。この段階では同型device複数台のcollision arbitrationを保証しない。

## keyboard registerとcommit

default address2、handler1。Talk0は純粋stateのPREPARE0が返すoldest-firstの2byteをそのまま送る。単transitionは後半FF。pendingなしは無応答。正常stopのreleaseでCOMPLETE(true)、中断時はCOMPLETE(false)を呼ぶ。Reg2/3を送った時にkey queueを消費しない。

Talk2はREG2@の16bit active-low状態をhigh byte→low byteで送る。Listen2はreadonly仕様として受理後も状態を変えない。LEDや未対応keyの能力を返却値だけで宣言しない。

Talk3はhigh byteのbit6=exceptional、bit5=SRQ enable、low nibble=random、low byte=handler。初期exceptional1はmouseと同じ仮想device方針。keyboard randomはseed2、prepareごと`(n*5+1)&15`でB,8,9,…となり、初回は6B/01。これは再現可能な比較modelであり実機乱数ではない。Listen3の00はaddress/IE更新、FEはcollision無しならaddress更新、FFはqueue count/head/prepared count/handlerの内部整合からself-test結果を算出する。failureではhandler欄0を返す。未知handlerは拒否し、1を維持する。FDはoptional activator非搭載としてaddress不変。任意の押下keyをactivatorへ割り当てない。

## SRQとreset

target以外の各deviceのpending/SRQenableをORし、command stopを共通wireで延長する。mouseがdisableでもkeyboard enable/pendingならSRQを出す。keyboardがdisableでもmouse enable/pendingを消さない。own targetの処理へSRQを重ねない。延長幅は既存mouseのstop開始から240usというmodelを共用する。

別deviceのSRQでstopが延長された時、Talk応答とListen待ちの起点を`max(host stop release, SRQ release)`へ置く。延長前のhost edgeだけを基準にして、実busの解放から200us未満でreplyを始めない。callbackはCPU/GS-TICKを再入せず、一つのNEXT/RUN期限系を使う。

共通resetでは先にinflight ownerへCOMPLETE(false)を通知し、準備中snapshotを解放してからkeyboard BUS-RESETを呼ぶ。keyboardはphysical held/Capsを保持し、旧queueを捨ててheld wirecodeの昇順pressを再構成する。cold power-onでphysical stateも消す時は、wireをcancel/resetしてから純粋stateのRESETを呼ぶ。逆順にstateだけresetして送信中snapshotを失わせない。

mouse queue/button/addressとkeyboard adapter address/handler/IEを同じresetで初期化し、既存`GS-ADB-MOUSE-GENERATION`を一度だけ増加させる。この名前は既存ABIを維持したもので、両deviceの共通reset障壁として使える。host bridgeは世代差で古い入力を捨て、最新physical状態を再同期する。

## 検証

作者`tests/adb-bus.fs`はReg0/Reg2、byte順、交互通信、prepare後の他device入力、abort再送、held keyを保つreset、SRQ集約、handler拒否、FD、Flush、同address strictを検査する。`scripts/test-adb-bus.ps1`は固定Sigmaでsource/state/test/script/binaryの前後hashを比較する。mouse単独の既存73検査と独立10837検査はdefault XT0の回帰として別実行する。実OSでの入力操作は統合受入で確認する。

今回の共通sourceで作者64件、独立6525件、mouse作者73件、mouse独立10837件がPASSし、全runで入力hashが一致した。共通wireの独立fixtureはReg0/2/3、address、prepare固定とlate input、abort後再送、epoch Flush、SRQ集約と延長後200us、inflight reset、同address strictを確認した。実MCUでは38/B8、39/FF、B9/FFをkey entryへ順に受信し、Shiftの解放、Capsのon/off、MCU ROM全byte不変を確認した。部分的な実MCU処理の成功をOS全操作の成功へ拡大しない。
