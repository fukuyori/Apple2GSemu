# host FIFOからADB mouseへの配送

3695。`src/input-mouse.fs`は`input-host-state.fs`と`adb-mouse.fs`の後に明示ロードする。native入力取得やGLU書込みは行わず、取得済みの相対移動とbuttonを仮想機器へ渡す。

`GS-INPUT-MOUSE-ATTACH`はMCU POWER-ON後にmouse backendを接続し、初回だけ現在のgenerationを記録する。再attachはhost FIFOを消さず、MCU再初期化後にbackendがresetされた場合は次の配送で世代差を扱う。`GS-INPUT-MOUSE-DELIVER ( -- count )`はFIFOを順にpeekし、deviceが受理した後だけNEXTで取り除く。device満杯なら入力を保持して戻る。count/SENTは受理したhost event数であり、分割後のwire packet数ではない。

device resetでgenerationが変わった時は、最新のphysicalbuttonだけを0/0移動として再同期し、古い未配送motion/clickを破棄する。`GS-INPUT-POINTER-DISCARD`はFIFOとbaseline/縦端数を無効にし、現在のbutton・modifierを保持する。次の有効sampleから新しいbaselineを取る。device満杯で再同期できない場合は、世代とFIFOを変更せず再試行する。

`GS-INPUT-MOUSE-RESET`はbridgeの観測値だけを初期化し、deviceとhost FIFOを消さない。初回起動はhost RESET、MCU POWER-ON、bridge ATTACHの順。未接続または別backendがMCU hookを所有する時のDELIVERは-4804で停止する。

`scripts/test-input-mouse.ps1`は92検査に成功した(うち45件は下記のカーソルの一本化)。非対称dx/dy、press/release FIFO、満杯再試行、reset世代障壁、再同期中の満杯、baseline取り直し、MCU POWER-ON後の再接続を確認した。入力指紋は前後一致し、既存host状態の独立5181検査も成功した。OS操作の統合診断は3688以降で分けて行う。

## 集約方式の選択（3832）

`GS-INPUT-MOUSE-COALESCE`の初期値はfalse。falseは従来ENQUEUE、trueはENQUEUE-COALESCEDを選ぶ。bridge RESETはこの方式を保持し、失敗時は入力を消費しない。native STARTは元の値を保存してtrueへ切り替え、ENDは元の値とhookを復元する。runnerの`-ExactMouseMotion`はnative開始後、最初の入力前にfalseを選ぶ。

方式切替・RESET維持・END復元と繰返し・START事前条件失敗の237検査が成功。正のnative STARTと実画面反応はこのwindowなしfixtureの対象に含めず、3799で確認する。証跡`build/player-mouse-policy-c92cb18b554d450499c2c9afcd63b309/result.json`。

## カーソルの一本化

2026-12-25、レモンの決定。窓では、IIgsのカーソルをPCのpointerの位置へ追従させ、描画領域の上ではPC側のカーソルを隠す。

- 送るのは従来と同じADBの相対移動だけで、guestのRAMやカーソルへは書き込まない。移動量を「PCの位置−IIgsの位置」にする。
- IIgsの位置は、mouse firmwareが使うslot 4のscreen hole(`$047C/$057C`、`$04FC/$05FC`)から読むだけである。未送信の移動がない状態が6画面分続いた時に、予測と照合する。
- 横幅640/320は0行目のSCB(論理`E1/9D00`、物理`E1/5E80`)で判定する。
- 最初にmouseを動かし、IIgsの位置が変わったことを確かめてから追従を始める。それまでは両方のカーソルが見える。
- 送った移動で位置が変わらないことが3回続くと、独自に位置を管理するソフトとみなし、PCの移動量をそのまま送る方式へ戻してPC側のカーソルも表示する。位置が再び変われば追従へ戻る。
- SHR以外の画面、描画領域の外、focusがない時は、PC側のカーソルを表示する。

runnerの`-RelativeMouse`で従来の動作になる。module単体の既定は従来動作で、`GS-INPUT-TRACK`をTRUEにすると追従する。

## マウスの取り込み(F8)

2026-12-27、#3128。Lemmingsのように、ADBの移動量を直接読んで位置を自分で持つソフトのための方式。Sigma 0.15.9の`MOUSE-CAPTURE`を使う([ForthSigma #15](https://github.com/fukuyori/ForthSigma/issues/15))ので、それより前のSigmaでは動かない。

- F8を押すたびに、取り込みと解除を切り替える。取り込み中は、`MOUSE`の位置ではなく`MOUSE-DELTA`と`MOUSE-EVENT-DELTA`の移動量を、`GS-INPUT-POINTER-MOVE`でそのまま送る。位置による追従は使わない。
- 縦は従来と同じく2画素で1。横は、Super Hi-Resの320ドットの画面(0行目のSCBで判定)だけ2画素で1にし、ほかは1画素で1のままにする。端数は次へ繰り越す。
- 取り込み中は、窓の右上の枠に`F8`と描く。Sigmaの窓の題名は固定で、変える語がないため、題名では案内しない。
- focusを失うとSigmaが解除し、押していたボタンも離す。戻っても取り込み直さない。
- 切り替えた後は、追従を最初からやり直す。取り込まない時の動作は変えていない。

窓なしの試験は、`test-input-host-poll`(取り込み中の移動量、クリックとの順番、解除、focus)、`test-input-keyboard`(F8)、`test-player-pace`(切替えと印)にある。2026-12-27にレモンがLemmingsとSystem 6の窓で確かめ、問題なしとした。

## 一本化の確認

実ROMとSystem 6で、合成したpointerにより四隅、HARDDISKとsynthLABのfolderを開く操作、synthLABの起動を行い、位置の一致を確認した。320モードは、2026-12-29にDark Castleのメニューで確かめた(#4163、窓なし)。合成したpointerを6か所へ動かし、どこでもIIgsの位置が計算した座標と一致した。狙った位置のクリックで「Play」も押せた。
