# Sigma物理キーの取込み

3698。`src/input-keyboard.fs`は`adb-keyboard-state.fs`の後に明示ロードする。KEY-EVENTとKEY-RESYNCを使い、文字INKEYを同時に注入しない。windowの生成、MCU/GLU書込み、wire送信は行わない。

`GS-INPUT-KEYBOARD-POLL ( -- finished? )`は最大64件の新しいnative eventを処理する。先行pendingを一件持つ場合はその再試行も含む。press/releaseは純粋stateのSCAN!へ渡し、queue満杯なら消費済みscan/kindを保持してfalseで戻る。pendingが受理されるまで次のnative eventは消費しない。

kind3の再同期では、32byteのphysical held snapshotを取り、純粋stateのRESYNCへ渡す。満杯時は取得済みbitmapを保持する。retry時に新しいbitmapへすり替えない。SigmaのKEY-RESYNCはsnapshot取得とnative historyの破棄・ackを同時に行うので、その後に発生したeventをsnapshotより前へ並べない。transportがstaleの間はkind3が繰り返され得るが、一回64件という上限を保つ。

初回focusとfocus復帰ではsnapshotからbaselineを作る。focus/open/physical入力availabilityがない場合は古いpendingをrelease-allへ置き換え、成功後にnative historyを破棄する。releaseが満杯で入らない時もpendingを保持する。Caps latchはrelease-allで解除しない。境界中の短tapは保証せず、focusが安定した期間のpress/release順序を保持する。

`GS-INPUT-KEYBOARD-RESET`はpollerのメタ情報だけを初期化し、deviceのkey状態やFIFOを破棄しない。power-on時はwireをcancelしてからdevice RESETを別に行う。`GS-INPUT-KEYBOARD-NATIVE`はEVENT/RESYNC/OPEN/FOCUS/AVAILABLEの5callback XTをSigmaへ戻す。headless独立試験ではこれらをmockへ置き換える。

## PCのキーの割当て

2026-12-25、レモンの決定。2026-12-30に細部を決めた(#4282): LinuxはWindowsと同じにする。macOSでは、WindowsのCtrlをOptionに入れ替える。

| 操作 | Windows・Linux | macOS |
| --- | --- | --- |
| Control-Reset | Ctrl+F11 | Option+F11 |
| playerの終了 | F12 | F12 |
| 早送りの切替え | F9 | F9 |
| マウスの取り込みと解除の切替え | F8 | F8 |
| 状態の保存、スロットの+1、-1、復元 | F1、F2、F3、F4 | F1、F2、F3、F4 |
| ディスクの入替えの画面 | Ctrl+F1 | Option+F1 |
| IIgsの設定画面(Desk Accessories) | Ctrl+F2 | Option+F2 |
| Command | 左Alt、Windowsキー | Command |
| Option | 右Alt | Option |

Linuxでは、SigmaがWindowsキーを受け取らない。F11とF12はIIgsへ送らず、F11は修飾キーがない時は何もしない。CommandやOptionも押していても、IIgsはControl-Resetとして扱う(下の「Resetと一緒に押すキー」)。macOSでは、Optionをいったん離してControlを押した状態にしてからResetを送り、F11を離した時に実際の修飾キーの状態へ戻す。focusを失った時はResetも離す。

F8は押すたびに`GS-INPUT-KEYBOARD-CAPTURE`を立て、`src/player-native.fs`が取り込みを切り替えて戻す(2026-12-27、レモンの決定)。押し続けても1回だけで、IIgsへは送らない。focusを失うと、まだ済んでいない切替えは取り消す。内容は[INPUT_MOUSE.md](INPUT_MOUSE.md)。

Ctrl+F1(macOSはOption+F1)は`GS-INPUT-KEYBOARD-DISKS`を立てる。画面を開くのは単体の実行ファイルだけで、`run-player.ps1`では何も起きない。IIgsのキーボードにF1はなく、F1だけを押しても何も送らない。

Ctrl+F2(macOSはOption+F2)は、IIgsへControl+Command+Escを送る(#3883)。F2を離した時に、実際の修飾キーの状態へ戻す。F2だけでは何も送らない。

F1〜F4は、修飾キーを一つも押していない時だけ、`GS-INPUT-KEYBOARD-SLOT`にusageを入れる(#4146)。押し続けても1回だけ。IIgsへは送らない。処理は`src/app-slots.fs`が行い、`run-player.ps1`では何も起きない。

F9は押すたびに`GS-INPUT-KEYBOARD-TURBO`を切り替える。押し続けても1回だけで、focusを失っても選択は残る。早送り中は、`src/player-native.fs`が待ち時間と音をなくし、画面の表示を4回に1回へ減らす。右上の枠に▶▶を描く。戻すと、音と時刻合わせをその時点からやり直す。起動時は必ず実機の速度で始まる。2026-12-25の測定では、System 6の起動約84秒分が窓で46.5秒(約1.8倍)だった。倍率はPCの性能と場面で変わる。

F12は`GS-INPUT-KEYBOARD-QUIT`を立て、窓を閉じた時と同じ正常終了になる。macOSかどうかは呼出し側が`GS-INPUT-KEYBOARD-MAC`へ設定する(既定FALSE)。単体の実行ファイルは`GS-APP-POWER-ON`が`HOST-OS`で調べて設定し、`run-player.ps1`は自動で設定する。左Altの割当ては`GS-ADB-KEYBOARD-ALT-COMMAND!`で変える(単体の既定はOption、窓ではmacOS以外でCommand)。

AVAILABLE、SEEN、FOCUSED、KIND、SCAN、BITMAP、EVENTS、RESYNCS、RELEASESは観測用。EVENTSはstateへ渡したnative press/release数であり、wire packet数ではない。不正なevent kindは-4808。native Caps LEDとの同期や、未広告の拡張keyを勝手に追加する機能はない。

`scripts/test.py input-keyboard`は3,164検査に成功した(2026-12-30)。設定画面の呼出し、Reset・終了・左Altの割当て、snapshot/queue clear、短tap、左右GUI/Alt、Caps、各満杯retry、bitmap保持、focus解放、64件継続、availability、reset非破壊性を検証し、入力指紋は前後一致した。native windowからの取込みとOS操作は別に受け入れる。

## macOSでの確認

2026-12-30、Mac(M5、macOS 27.2.1)のキーボードで、レモンが確かめた(#4283)。

- **効く:** F1〜F4、F8、F9、F12、Option+F1、Option+F2、Option+F11、Command+O、Command+N、Command+W。
- **macOSが使う:** Command+Tab、Command+Space。IIgsには届かない。
- **何も起きない:** Command+Q。終了はF12か窓の閉じるボタン。

## Linuxでの確認

2026-12-30、Ubuntu 26.04.1(GNOME、Wayland)のキーボードで、レモンが確かめた(#4284)。

- **効く:** F1〜F4、F8、F9、F12、Ctrl+F1、Ctrl+F2、Ctrl+F11、左Alt+O、左Alt+N、左Alt+W。
- **Linuxが使う:** Alt+Tab、Alt+Space。IIgsには届かない。
- **Alt+F4:** 保存して終わる。
- Ctrl+Alt+F11は、仮想端末の切替えと重なるため、確認は省略。ResetはCtrl+F11で行う。

## Resetと一緒に押すキー

2026-12-30、#4328。レモンの決定で、動作はこのままにする。

Control-Command-Reset(再起動)、Control-Option-Reset(Control Panelや50/60 Hzを選ぶメニュー)、Control-Command-Option-Reset(自己診断)は、どれも普通のControl-Resetになる。Windows、Linux、macOSで共通。

- **原因:** Resetを離した後、ROMの指示でキーボード用マイコンが初期化され、CommandとOptionの線を下げる。ROMはその後でC061とC062を読むので、押し続けていても、押されていないと判断する。実機でどう伝わるかは、実機がないため確認できない。
- **代わりの方法:** 再起動はF12で終了して起動し直す。Control PanelはCtrl+F2(macOSはOption+F2)で開く。
- **試作の結果:** Resetの間と直後だけ`GS-ADB-SWITCHES`で押下を伝えると、再起動とメニューが動いた。自己診断は始まるが、SCCのデータの番地を使うところでエラー-4580になる。
