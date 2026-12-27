# 3.5インチGCRドライブの制御契約

2026-12-24、3783。対象はROM01用の800KB相当Sony DD/MFD51W互換モデル。媒体の符号化・track保存・IWMとの結合は別モジュールとする。本書の時刻は固定参照から選んだ決定的モデルで、実機のモーター・headの物理精度を保証するものではない。

## 根拠

固定MAME revision `8d21d5fd131a4382efb0144ca76be77fc57e3c14`の以下をGitHubから取得して読んだ。ライセンスはBSD-3-Clause、表示著作者はNathan Woods、Olivier Galibert、Miodrag Milanovic。制御の意味を照合し、本モジュールは独立したForthの状態配列として実装する。

- [`src/devices/imagedev/floppy.cpp`](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/devices/imagedev/floppy.cpp)：`mac_floppy_device`、`mfd51w_device`、genericの`mon_w/stp_w/ss_w/index_resync/call_unload`。私有cache `tmp/floppy35-mame-floppy.cpp`、SHA256 `F391D8A15EC14751CE7BA5780B4D8B2FB31ACD783FAD997B0D5E7BC9CC702E49`。
- 同[`floppy.h`](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/devices/imagedev/floppy.h)、cache `tmp/floppy35-mame-floppy.h`、SHA256 `7BF60D50E9E1CADBCC0CFCF7BE79E13D36F1F1988FFDE20EB6BB51F1D60FDA04`。
- `tmp/iwm-applefdintf.cpp/.h`は3.5 DDの既定deviceをMFD51Wへ対応付ける。`tmp/3164-mame-apple2gs.cpp`の`phases_w/devsel_w`とC031制御は、種類・unit・headの接続に使用する。C031の一次資料と極性は[DISK_CONTROL_REFERENCE.md](DISK_CONTROL_REFERENCE.md)を優先する。

固定ソース冒頭の「初期f-c値」コメントと、直後の各status returnを単純な初期4bit値へ置換した結果には相違がある。statusは個別の実コード分岐を優先し、コメント4bit列を期待値には使わない。

## 命令とstatus

phase低3bitがselector、C031 headがselector bit3。phase3の立上りで命令を実行し、同じhighの繰返しでは実行しない。両unitへphase/strobeレベルを通知し、非選択unitはレベルだけ更新する。命令は選択中の立上りだけで処理し、再選択による架空のedgeを作らない。headは選択unitだけ更新する。

| selector | 命令 | status senseの値 |
| --- | --- | --- |
| 0 | 方向をcylinder増加へ | 方向raw。増加=0、減少=1 |
| 1 | 即時step | 常時1。固定MAMEはstep delayを省略 |
| 2 | motor on | motor offなら1 |
| 3 | eject終了（状態変更なし） | disk-change rawの反転 |
| 4 | 方向をcylinder減少へ | MFD51Wでは0 |
| 5 | step off（状態変更なし） | Superdriveではないため0 |
| 6 | motor off | 両面driveのため1。挿入媒体のside数とは別 |
| 7 | eject | drive存在のため0 |
| 8 | 状態変更なし | 媒体がなければ1 |
| 9 | MFM指示はDDでは無効 | write protectedでなければ1 |
| A | 状態変更なし | cylinderが0以外なら1 |
| B | 状態変更なし | 回転位置から求めるtach。停止・媒体無しでは0 |
| C | disk-change rawを1へ | MFD51Wでは0 |
| D | GCR（既定のまま） | MFMではないため0 |
| E | 状態変更なし | raw not-ready |
| F | 状態変更なし | MFD51Wの新interface支持として1 |

`MEDIA!`はsourceを読む関数ではなく、媒体present/protected/sidesの通知である。disk-change rawは、電源投入後の最初の挿入で1、eject時に0になる。ejectの後の挿入では0のまま残し、命令Cだけが1へ戻す(2026-12-27、#3989、レモンの承認)。固定MAMEは挿入時にも1へ戻すので、ここは意図して変えた。空の間にゲストが見に来なくても、交換が伝わるようにするためである。System 6は、交換を見つけると自分で命令Cを出す。実機のドライブとの照合はしていない。ejectはpresentをfalseにしてgenerationを進めるが、motorとrawreadyを電源投入値へ戻さない。固定MAMEも通常MFD51Wのunloadではrawreadyを更新しないため、eject直後にstatus Eが0のままでもstatus8は1になり得る。媒体へのアクセス条件は`READY?`だけで決めず、`PRESENT?`、`MOTOR?`、選択headと媒体side数も照合する。

eject後の媒体overlayの保管・書出しは呼出側の責務である。drive層は媒体を所有せず、原本・COWを破棄しない。

## 幾何・回転・ready

driveは80cylinder・2head。stepは0..79へ飽和させ、固定MAMEと同様に移動待ちを設けない。実機head settleの保証ではない。今回のDDにHD/MFM動作や400KB片面driveのPWM速度制御は追加しない。

| cylinder | RPM | 1回転のGS ticks |
| --- | ---: | ---: |
| 0..15 | 394 | 2180433 |
| 16..31 | 429 | 2002542 |
| 32..47 | 472 | 1820107 |
| 48..63 | 525 | 1636363 |
| 64..79 | 590 | 1456086 |

RPMは固定MAMEのGCR zone表。GS tickの周波数をmaster `28636363/2 Hz`とし、periodは`floor(859090890/RPM)`で算出する。浮動小数のMAME periodをそのまま再現した値ではなく、1回転あたり1tick未満の切捨てがある。zone変更時は現在角度を新periodへ比例変換する。固定MAMEの旧rotation epochへ新RPMを適用する処理とは区別した、承認済みの時刻単調モデルである。

停止中は位置を保持し、再始動でそこから進める。媒体交換通知は位置と回転数を0にする。motorと媒体が揃った場合にready待ちを開始し、index立上り2回を数える。始動位置がindex窓（回転の最初の1%）内なら最初の立上りを現在時刻で数えるため、初期位置0のmotor開始では1回転後にreadyとなる。窓外からの再始動では次とその次のindexまで待つ。挿入時のindex初期化順序までMAME全経路と同一だとは扱わない。

tachはMAMEと同様、回転位置を`0..199999999`へ正規化し、`position % 3333334 < 1666667`を返す。120反転/回転相当の互換モデルであり、電気波形の測定値ではない。

期限はready待ちの次indexだけを`NEXT-DEADLINE`で返す。tickによる解析的な進行で、架空のIWM IRQやGS eventを登録しない。C031で3.5経路を外した後の30VBL相当猶予は結合層が所有し、期限に`MOTOR-OFF`を呼ぶ。

## 公開API

`src/apple2gs.fs`の後、GS内で`src/floppy35-drive.fs`を明示includeする。ロードだけではunitは有効にならず、`RESET`で構成する。unitは1/2、tickは非負・GS-NEVER未満で単調増加。違反は`GS-F35-BAD-STATE (-4930)`。

| word | stack |
| --- | --- |
| `GS-F35-RESET` | `( tick unit -- )`。cold model初期化 |
| `GS-F35-MEDIA!` | `( present protected sides tick unit -- )`。side数は0..2、present時は1/2。世代を進める |
| `GS-F35-OUTPUT` | `( phases head selected tick unit -- )` |
| `GS-F35-SENSE` | `( tick unit -- level )` |
| `GS-F35-RUN-TO` | `( tick unit -- )` |
| `GS-F35-MOTOR-OFF` | `( tick unit -- )` |
| `GS-F35-POSITION@` / `READY?` | `( tick unit -- position/ready )`。READYはraw not-readyの反転 |
| `GS-F35-CYLINDER@` / `HEAD@` / `PERIOD@` | `( unit -- value )` |
| `GS-F35-MOTOR?` / `PRESENT?` / `PROTECTED?` | `( unit -- flag )` |
| `GS-F35-MEDIA-SIDES@` / `MEDIA-GENERATION@` | `( unit -- value )` |
| `GS-F35-NEXT-DEADLINE` | `( unit -- tick/GS-NEVER )` |
| `GS-F35-COMMANDS@` / `STEPS@` / `REVOLUTIONS@` | `( unit -- count )`。STEPSは飽和端でのstep指示も数える |

drive層はCPU、MMU、IWM、媒体、host filesystemを変更せず、`GS-TICK`も呼ばない。合成試験と実媒体を通した受入は別に結果を記録する。

mainが既存Sigmaで直列実行し、276検査が成功した。入力指紋一致、stderr空、専用process終了を確認。証跡は`build/floppy35-drive-9dc01afef4b6418394692cd2a225ca42/result.json`。全status、strobe、全80cylinder/zone、ready/index、停止再始動、世代・eject、chunking、時刻後退拒否を含む。
