# Sigma物理キーの取込み

3698。`src/input-keyboard.fs`は`adb-keyboard-state.fs`の後に明示ロードする。KEY-EVENTとKEY-RESYNCを使い、文字INKEYを同時に注入しない。windowの生成、MCU/GLU書込み、wire送信は行わない。

`GS-INPUT-KEYBOARD-POLL ( -- finished? )`は最大64件の新しいnative eventを処理する。先行pendingを一件持つ場合はその再試行も含む。press/releaseは純粋stateのSCAN!へ渡し、queue満杯なら消費済みscan/kindを保持してfalseで戻る。pendingが受理されるまで次のnative eventは消費しない。

kind3の再同期では、32byteのphysical held snapshotを取り、純粋stateのRESYNCへ渡す。満杯時は取得済みbitmapを保持する。retry時に新しいbitmapへすり替えない。SigmaのKEY-RESYNCはsnapshot取得とnative historyの破棄・ackを同時に行うので、その後に発生したeventをsnapshotより前へ並べない。transportがstaleの間はkind3が繰り返され得るが、一回64件という上限を保つ。

初回focusとfocus復帰ではsnapshotからbaselineを作る。focus/open/physical入力availabilityがない場合は古いpendingをrelease-allへ置き換え、成功後にnative historyを破棄する。releaseが満杯で入らない時もpendingを保持する。Caps latchはrelease-allで解除しない。境界中の短tapは保証せず、focusが安定した期間のpress/release順序を保持する。

`GS-INPUT-KEYBOARD-RESET`はpollerのメタ情報だけを初期化し、deviceのkey状態やFIFOを破棄しない。power-on時はwireをcancelしてからdevice RESETを別に行う。`GS-INPUT-KEYBOARD-NATIVE`はEVENT/RESYNC/OPEN/FOCUS/AVAILABLEの5callback XTをSigmaへ戻す。headless独立試験ではこれらをmockへ置き換える。

AVAILABLE、SEEN、FOCUSED、KIND、SCAN、BITMAP、EVENTS、RESYNCS、RELEASESは観測用。EVENTSはstateへ渡したnative press/release数であり、wire packet数ではない。不正なevent kindは-4808。native Caps LEDとの同期や、未広告の拡張keyを勝手に追加する機能はない。

`scripts/test-input-keyboard.ps1`は2597検査に成功した。snapshot/queue clear、短tap、左右GUI/Alt、Caps、各満杯retry、bitmap保持、focus解放、64件継続、availability、reset非破壊性を検証し、入力指紋は前後一致した。native windowからの取込みとOS操作は別に受け入れる。
