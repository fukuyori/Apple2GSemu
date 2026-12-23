# host FIFOからADB mouseへの配送

3695。`src/input-mouse.fs`は`input-host-state.fs`と`adb-mouse.fs`の後に明示ロードする。native入力取得やGLU書込みは行わず、取得済みの相対移動とbuttonを仮想機器へ渡す。

`GS-INPUT-MOUSE-ATTACH`はMCU POWER-ON後にmouse backendを接続し、初回だけ現在のgenerationを記録する。再attachはhost FIFOを消さず、MCU再初期化後にbackendがresetされた場合は次の配送で世代差を扱う。`GS-INPUT-MOUSE-DELIVER ( -- count )`はFIFOを順にpeekし、deviceが受理した後だけNEXTで取り除く。device満杯なら入力を保持して戻る。count/SENTは受理したhost event数であり、分割後のwire packet数ではない。

device resetでgenerationが変わった時は、最新のphysicalbuttonだけを0/0移動として再同期し、古い未配送motion/clickを破棄する。`GS-INPUT-POINTER-DISCARD`はFIFOとbaseline/縦端数を無効にし、現在のbutton・modifierを保持する。次の有効sampleから新しいbaselineを取る。device満杯で再同期できない場合は、世代とFIFOを変更せず再試行する。

`GS-INPUT-MOUSE-RESET`はbridgeの観測値だけを初期化し、deviceとhost FIFOを消さない。初回起動はhost RESET、MCU POWER-ON、bridge ATTACHの順。未接続または別backendがMCU hookを所有する時のDELIVERは-4804で停止する。

`scripts/test-input-mouse.ps1`は47検査に成功した。非対称dx/dy、press/release FIFO、満杯再試行、reset世代障壁、再同期中の満杯、baseline取り直し、MCU POWER-ON後の再接続を確認した。入力指紋は前後一致し、既存host状態の独立5181検査も成功した。OS操作の統合診断は3688以降で分けて行う。
