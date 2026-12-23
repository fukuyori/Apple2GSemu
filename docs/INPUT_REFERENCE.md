# 入力の資料契約と実装境界

2026-12-23、3661。srcの変更を伴わない照合記録。物理ADB busとhost論理入力を区別する。

## 根拠

- Apple IIgs Hardware Reference第2版、印刷130〜133。原本画像`tmp/rom-adb-154.png`〜`157.png`を参照。130の注記、131表6-6、132/133表6-7が対象。
- Apple IIgs Firmware Reference Beta Draft、1986-10-24、10-2〜10-4、Appendix E。`tmp/pdfs/iigs-firmware-cortland.pdf`。10-3/PDF79を画像でも確認した（`tmp/pdfs/input-firmware79.png`）。公開元は[Apple documentation archive](https://mirrors.apple2.org.za/Apple%20II%20Documentation%20Project/Computers/Apple%20II/Apple%20IIGS/Manuals/Cortland%20Documentation/Volume%202/v2_01_AppleIIGSFirmwareReferenceManual.pdf)。Beta資料の相違を後年仕様として断定しない。
- 固定MAME `8d21d5fd131a4382efb0144ca76be77fc57e3c14`、`tmp/3164-mame-apple2gs.cpp`、GLU selector、`keyglu_mcu_write`、`keyglu_816_read`。コードは移植しない。
- [Neil ParkerのADB controller資料](https://llx.com/Neil/a2/adb.html)はMCU配線の二次資料。selector2=X、3=Yという表だけで実ROMの入力axisを実測したとは扱わない。
- 現実装`src/adb-glu.fs`、`src/mcu/machine.fs`、`src/mcu.fs`、`src/machine.fs`と既存[ADB_REFERENCE.md](ADB_REFERENCE.md)、[M50740_REFERENCE.md](M50740_REFERENCE.md)。

## C024の順序と相違

Hardware第2版130の注記は、連続2回のreadがY→Xとなり、奇数回readするとcursorが乱れると明記する。一方Firmware Beta10-3表10-2と、その直後の汚染データ回復手順はX→Yである。同表とAppendix EはC027 bit1=0でXが次、1でYが次とする。Firmware10-2本文はMCUがY→Xの順にGLUへ書くと説明するが、同じ段落のCPUがYを先に読むという文は10-3の具体手順と一致しない。

MCUの書込順と65816の読出し順は別である。MAMEと現GLUの確定した機械的契約は次の通り。

| 動作 | 現GLUと固定MAME |
|---|---|
| MCU selector3 write | byteを保持。fullを立てない |
| MCU selector2 write | byteを保持、fullを立て、次read位置を0へ戻す |
| C024 read、位置0 | selector2を返し、位置1へ進む |
| C024 read、位置1 | selector3を返し、位置0へ戻し、mouse-fullを解除 |
| C027 bit1 | 次read位置。0=selector2、1=selector3。fullとは独立 |
| mouse IRQ | mouse-fullかつC027 bit6。別sourceのIRQを解除しない |

したがってMAMEのenum X/Yという名前を取り除いても、この順序はsourceから確認できる。実MCUはP0 bus、P2低bit selector、P2.4 STBを通じて`GS-GLU-MCU!`へ到達する。hostが直接selector値を注入した試験は、この経路を実MCU ROMが生成した証明にはならない。

追加の私有probe（`tmp/input-mcu-selector-probe.fs`）では、ROM01 MCU assetを変更せず、その実ROMの受信後処理$14C7〜$14D0を実行した。受信bufferの$44へ131、$43へ133を置き、実際のP2/STBとP0方向切替を経由した結果、selector3へ131、selector2へ133の順にwriteした。write時のMCU PCは$1F1C。CPU側の読値はstatus128→data133→status130→data131→status0であった。この試験はGLUへ直接mouse値を注入していない。静的照合では、受信routine$177Dがstack位置$44から受信byteをPHAで下方向へ格納し、最初のbyteを$44、次を$43へ置く。従ってpacket先頭→REG3→CPUの二回目、packet後半→REG2→CPUの一回目という対応が得られる。Firmware表10-1のpacket順Y→Xと合わせるとCPUはX→Yとなり、10-3の具体手順と整合する。

probeは受信後のbufferをstagingしたため、ADB serial waveform、device pollやSRQ全体の受入ではない。実OSが非対称dx/dyをどの座標へ反映するかは、後続GUI統合でXだけ/Yだけの入力とC024/C027/OS座標を同時に記録して確認する。今回の結果でHardware130の記載を実機測定により訂正したとは扱わない。

推奨はFirmwareの具体手順・実ROM受信後処理・MAMEの一致するX→Yをhost論理入力の互換契約として採用し、Hardware130との相違を残すこと。物理ADBまで保証する条件は、Xだけ/Yだけを動かすdevice packetをMCUへ配送し、P2 selector/STB・P0値・CPU C024/C027・OS座標を同一traceに残すことである。原本の相違を解消済みの実機保証とは呼ばない。

## ボタン、差分、full、reset

Hardware131はC024 bit7=1がbutton up、0がdown、bit6を7bit二の補数の符号とする。差分は-64〜+63、Xは右、Yは下を正とする。Firmware10-4のbutton極性の文章は逆なので、Hardwareの図表を優先し、host注入ではactive-lowのupをbit7へ反映する。Firmwareの2button表ではX側がbutton1、Y側がbutton0であり、通常の一button mouseのprimary buttonをどちらへ反映するかはOS実行traceで確認する。両byteへ同じprimary状態を入れる案は互換方針であり、別々の物理buttonを再現したことにはならない。

Firmware10-2はfull中にMCUが新しい組を書かないこと、二回目readでIRQを解除することを説明する。host論理入力でもfull中の組を上書きせず、未配送の差分をhost側へ残し、full解除後に新しい組を作る。差分が範囲を超える場合は一組を範囲内へ分割し、余りを失わない。これはhost queueの設計であり、実mouseの移動分解能やaccelerationの実測値ではない。

Firmwareのposition clampはguest firmwareがRAM上で管理し、tools経由で設定する。hostがguest clamp RAMやOS cursorへ直接書き込む根拠はない。host側は相対差分を渡し、guestが絶対位置とclampを適用する。reset時のGLUは非interrupt状態、mouse IE off。現GLU resetは全latchを0、read位置0へ戻す。hostのpending差分・保持button・基準座標も同時にclearし、次の有効座標は基準の設定だけに使って巨大な復帰deltaを作らない。

## Sigma host入力

参照先は指定済み`D:/home/source/zig/forthz/docs/GRAPHICS_AND_SOUND.md`と`src/core/graphics_input.zig`、`src/core/words_graphics.zig`、`src/host_window.zig`、`src/window_layout.zig`。実行対象は既存`build/sigma-release/bin/sigma.exe`のみ。今回のSHA256確認値は`46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。Sigmaのbuild/変更は行わない。

| 公開語 | 契約 |
|---|---|
| MOUSE / GFX-MOUSE | `( -- x y buttons )`。既に表示image内のpixel座標。位置がない場合-1 -1。buttons=左1/右2/中4 |
| MOUSE-EVENT | `( -- x y button kind true \| false )`。kind1押下/2解放/3wheel。64件queueで超過は古いものを破棄。poll間の短いclickを保持 |
| INKEY | `( -- key \| -1 )`。press queue。Enter13、Backspace8、Tab9、Esc27、特殊key256〜277。Ctrl+Cは-28をthrow |
| KEY-HELD? | `( key -- flag )`。Windows nativeではkeyupとfocus喪失を反映。release event queueそのものではない |
| SCAN-INPUT? / SCAN-SUPPORTED? | `( -- flag )` / `( scan -- flag )`。物理入力全体と個別usageの利用可否。native window開始後に判定する |
| SCAN-HELD? | `( scan -- flag )`。USB HID keyboard page0x07 usageの保持状態。文字入力と独立 |
| KEY-EVENT | `( -- scan kind true \| false )`。kind1press/2release/3sticky resync(scan0)。先行256edgeを保持し、超過分は失われるがheldは更新 |
| KEY-RESYNC | `( bitmap32 -- )`。32byteの現在held bitmapを書き、再同期する。overflowやfocus変化をguestの押しっぱなしとして残さない |
| WINDOW-FOCUSED? / WINDOW-OPEN? | 現在のfocus/open状態。inputが許可されるかhost側で判定できる |
| WINDOW-CLOSES | user close回数。keep-open設定時はreadでack。各frameで読む |
| WINDOW-KEEP-OPEN / WINDOW-CLOSE | close要求と実closeを区別するためのhost API |

`MOUSESTATE`という公開Forth語はこの公開docs/sourceの対応表にはない。Zig内部の`mouseState`関数をForth語名として使わない。MOUSEは入力をpumpし、途中で得たkeyはINKEYへ保持する。native windowはMOUSE-ON無しでもmouseを報告する。

同じ固定Sigma binaryへ`tmp/input-sigma-api-probe.fs`を実行し、公開語の存在とheadless状態を確認した。結果はMOUSE=(-1,-1,0)、MOUSE-EVENT=false、INKEY=-1、KEY-HELD?(65)=false、WINDOW-OPEN?/FOCUSED?/CLOSESは全0。native windowを開いていないため、物理mouse/key操作やfocus遷移の実行試験とは区別する。

物理key APIも同じbinaryで評価できた。headless時のSCAN-INPUT?、SCAN-SUPPORTED?(SC-LSHIFT)、SCAN-HELD?(SC-LSHIFT)、KEY-EVENTは全false。SC-LCTRL/LSHIFT/LALT/LGUI/RCTRL/RSHIFT/RALT/RGUIは順に224〜231であり、左右modifierを識別できる公開語が存在する。詳細は指定参照先の`docs/PHYSICAL_KEY_IMPLEMENTATION.md`、`docs/WORD_REFERENCE.md`と`src/core/words_graphics.zig`。headlessのfalseはAPI不存在ではなく、入力元が開いていない状態である。native windowを開いた後に各supported値を再評価する。

Windows nativeの逆変換は`floor((clientCoordinate-imageOrigin)*imageSize/drawnSize)`。WINDOW-FIT、scale、letterboxをSigmaが処理済みである。MOUSEへ再度WINDOW-PIXELS比率を掛けない。image外は負値またはimage幅/高さ以上となり、edgeへclampされない。window resizeやfit変更でも静止mouseのimage座標が変化するので、WINDOW-CHANGESが変わったframeでは基準座標を取り直す。focus喪失はbutton解放、window closeはkey/button解放と位置無効化をnative側が処理する。

704×232 border cropを表示する場合、activeの原点は(32,16)、幅640、高さはmodeにより200/192。余白を加えたGFX canvasならその余白も先に差し引く。guest mouseは相対deviceなので、この座標をguest画面へのabsolute warpに変換しない。320modeも表示面が640なら差分を勝手に半減しない。pixel差分とmouse countの倍率はhost互換modelとして明示する。

## 推奨する最初のhost境界

focusがあるwindow内だけ受け付け、pointer capture/OS cursor warpは使わない。最初の座標・focus復帰・resizeは基準設定だけにし、次pollから相対差分を蓄積する。image外やfocus喪失ではbuttonを解放し、基準を無効にする。短いclickはMOUSE-EVENT順に配送し、MOUSEの最終状態だけで押下/解放をまとめて消さない。wheelと右/中buttonはguest機能へ根拠なく割り当てない。closeはemulation loopを抜けるhost操作であり、guest電源断commandを捏造しない。

この方式はwindow内操作の最小実装として技術判断で進められる。window外でも動き続けるrelative capture、escape操作、button remap、mouse count倍率を利用者向け設定として採用する場合はレモンの選択が必要になる。現行Sigma公開APIにrelative capture/warpはなく、その機能が存在すると仮定した実装はしない。

Command/Optionのhost key対応はguest配線だけで決まらない。候補1はSC-LGUI/RGUIをCommand、SC-LALT/RALTをOptionとして配列に対応させる方式だが、Windows側のshortcutが優先される場合がある。候補2はAltをCommand、別の明示keyをOptionへ割り当てる方式で、host shortcutを避ける代わりに通常の配列と異なる。推奨はmappingを明示設定にして候補1を基本とし、初期のmouse経路と独立にレモンへ選択を求めること。左右modifierを物理KEY-EVENT/SCAN-HELD?で扱い、文字INKEYから推測しない。同じpressを物理入力と文字入力の両経路からguestへ二重注入しない。

### キー割当の決定（3664）

2026-12-23、レモンが選択1を承認した。左右Windows/GUIキー（usage227/231）はCommand、左右Alt（226/230）はOptionへ割り当てる。左右Ctrl（224/228）とShift（225/229）も各組をORし、一方を解放しても他方が押されていれば維持する。host側の状態はC025用のCommand80/Option40/Control02/Shift01として保持し、Caps/keypad/repeat等はこの割当から生成しない。Windows shortcutの抑止やkey remapを自動追加する承認ではない。

物理ADBを実装する場合はdevice address/handler、Talk/Listen、SRQ、open-collector waveform、MCU pollingを通す。host論理注入はその後段のGLU互換入力であり、MCUのserial firmware・device検出・poll latencyを検証したことにはならない。既存実MCUと同じlatchへ二重に応答を発生させない。
