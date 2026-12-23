# ホスト入力状態

`src/input-host-state.fs` は、ポインター座標・左ボタン・物理modifierを保持する純粋な状態管理moduleである。native window、ホストの実入力取得、ADB、MCU、guest memoryにはアクセスしない。coreloaderへ自動includeしない。

```forth
INCLUDE src/apple2gs.fs
INCLUDE src/input-host-state.fs
ALSO GS
GS-INPUT-RESET
PREVIOUS
```

GS vocabularyは先に存在する必要がある。moduleは自分で `ALSO GS DEFINITIONS` を設定し、ロード後に基数とsearch orderを戻す。ロード時と `GS-INPUT-RESET` で内部状態をすべて0へ初期化する。

## ポインター

| 語 | 契約 |
| --- | --- |
| `GS-INPUT-POINTER-SAMPLE ( x y buttons focused layout-id active-height -- )` | image座標のsampleを取り込み、差分とボタン変化をqueueへ追加 |
| `GS-INPUT-POINTER-NEXT ( -- dx dy buttons true \| false )` | FIFOから1eventを取得。空ならfalseだけを返す |
| `GS-INPUT-RESET ( -- )` | queue、baseline、ボタン、縦端数、geometry、modifierを消去 |
| `GS-INPUT-POINTER-DISCARD ( -- )` | queueとbaseline/縦端数を無効化し、現在のボタン・modifierを保持。device reset障壁で使用 |

canvasは704×464。active領域はx=32〜671、y=32〜415（height192）または32〜431（height200）。`active-height` は192/200だけを受け付け、他の値は `GS-INPUT-BAD-HEIGHT` (-4771) をthrowする。この場合、状態を変更しない。`layout-id` は呼出側が与えるgeometry識別値であり、値の一致だけを使う。

最初の有効sample、focus復帰、layout-id変更、active-height変更では現在座標を新しいbaselineとし、移動は発生させず縦端数も0へ戻す。現在の左ボタン状態が前の状態と違えば、移動0/0のボタンeventを追加する。`buttons` はmask1、左bit0だけを保持し、他のbitは無視する。

通常sampleのdxはcanvas座標の差分。dyは「canvasの縦差分＋前の端数」を2で割り、商を**0に向かって切り捨て**る。余りは-1/0/1として次回へ保持する。例えば縦+1ではdy=0/余り+1、続く+1でdy=+1/余り0となる。負方向も-1/余り-1、続く-1でdy=-1/余り0となる。ホストForthの負数除算規約には依存しない。

変換後のdx/dyが非zero、または左ボタンが変わる場合にだけeventを追加する。縦端数だけが変化したsampleはqueueへ追加しない。eventは `( dx dy buttons )` を同時に保持し、移動とボタンの前後関係を変えない。大きな差分は分割しない。transport側が必要な範囲へ量子化する。

active領域外またはfocused=falseでは、左ボタンを保持していた場合だけ `(0 0 0)` の解放eventを追加する。その後baselineと端数を無効にし、ボタンを解放する。次に有効となった座標から移動を再開する。

queueは256events。追加が必要なsampleで満杯なら `GS-INPUT-QUEUE-FULL` (-4770) をthrowし、**queue内容、head/count、baseline、座標、geometry、ボタン、端数をすべて保持**する。呼出側はeventを消費してから同じsampleを再試行できる。追加の不要なsampleはqueueが満杯でも取り込める。

観測用の `GS-INPUT-POINTER-HEAD / COUNT / BASELINE / X / Y / BUTTONS / REMAINDER / LAYOUT / HEIGHT` は変数で公開する。直接書き換えず、更新にはSAMPLE/NEXT/RESETを使用する。

## 物理modifier

| 語 | 契約 |
| --- | --- |
| `GS-INPUT-SCAN! ( scan held -- )` | usage224〜231の左右modifierを個別に保持。未知scanは無視 |
| `GS-INPUT-MODIFIERS@ ( -- c025-mask )` | Shift=$01、Ctrl=$02、Option=$40、Command=$80のOR |
| `GS-INPUT-KEYS-CLEAR ( -- )` | modifierをすべて解放。ポインターとqueueは変更しない |

usage224/228は左/右Ctrl、225/229はShift、226/230はAlt→Option、227/231はGUI→Command。同じ押下・解放の重複は状態を変えない。片側を解放しても他側が押されていれば対応bitを維持する。

POINTER-SAMPLEはmodifierを変更しない。imageの外にいてもwindow focusがある場合を区別するため、呼出側が**windowのfocus喪失時にKEYS-CLEARを別に呼ぶ**。Caps、keypad、repeatの状態はこのmoduleで作らず、transport側が実際の状態から決める。

## 検証の区分

作者側private fixtureでは、正負の縦端数、baseline切替、範囲外の解放、左右modifierのOR、満杯時の無変更と同sample再試行を検証した。独立fixtureは別担当がAPIの固定期待値から検証する。native windowやguestへの注入は本moduleの検証に含めない。

`pwsh -NoProfile -File scripts/test-input-host-state-independent.ps1`は5181検査に成功した。全256modifier組合せと片側解放、正負端数、focus/layout/height、queue満杯時のmove/geometry/releaseの原子性と再試行を含み、入力指紋は前後一致した。
