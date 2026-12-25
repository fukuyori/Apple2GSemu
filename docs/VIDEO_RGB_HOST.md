# RGB表示アダプター

`src/video-rgb-host.fs` は、共通RGB画像とborder timelineをSigmaのwindowへ渡す明示ロード式のアダプターである。coreloaderには自動追加しない。従来の `src/video-host.fs` と `GS-HOST-*` APIは変更しない。

2026-12-23、既存Sigma実行ファイルのSHA256は `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。Sigmaは再ビルドしていない。API契約は、参照先 `D:/home/source/zig/forthz/docs/GRAPHICS_AND_SOUND.md` の `GFX-RGB`、`DISPLAY-WINDOW`、`WINDOW-PAINT-WAIT`、`WINDOW-FRAMES`、`WINDOW-CLOSE` を照合した。

## ロードと画像形式

先に `src/apple2gs.fs` をロードし、機体のvideo timing/attachmentを初期化してから使用する。

```forth
INCLUDE src/video-rgb-host.fs
ALSO GS
GS-RGB-HOST-COMPOSE
PREVIOUS
```

ロードは `REQUIRE-GRAPHICS` による辞書の準備だけを行い、windowの表示・open・描画提出は行わない。数値基数とsearch orderを呼出前へ戻す。

`GS-RGB-HOST-COMPOSE` は現在の `GS-TICKS` まで `GS-VIDEO-TO` を進め、`GS-BORDER-COMPOSE` で704×232のcropを得る。その各行を同じ内容の2行へ複製し、専用 `GS-RGB-HOST-PICTURE` に704×464の画像を作る。水平サイズ、crop、border色を変えず、別の余白は追加しない。

1pixelは4bytes、下位からB/G/R/0の `$00RRGGBB`。幅704、高さ464、stride2816bytes、全体1306624bytesである。Forth cellの幅には依存しない。rendererのRGB/borderバッファーとは別の領域に保持する。

## 公開API

| 語・変数 | 契約 |
| --- | --- |
| `GS-RGB-HOST-WIDTH / HEIGHT / STRIDE / BYTES` | 定数704 / 464 / 2816 / 1306624 |
| `GS-RGB-HOST-PICTURE` | 上記形式の専用転送バッファー |
| `GS-RGB-HOST-READY` | アダプター設定済みflag。実際のwindowの存在とは別 |
| `GS-RGB-HOST-SENT` | 最後のOPEN以降に正常終了したSHOW呼出回数。CLOSE後も保持 |
| `GS-RGB-HOST-PENDING` | 直近の提出についてpaint完了待ちであるflag |
| `GS-RGB-HOST-WAIT! ( ms -- )` | buffer再利用前の待機上限。0〜60000、初期250ms |
| `GS-RGB-HOST-COMPOSE ( -- )` | 描画時刻を追いつかせて画像をコピー。window未設定でも使用可 |
| `GS-RGB-HOST-COMPOSE-ROWS ( -- )` | COMPOSEと同じ画像を行単位で直接作る。枠の色とモードが行内で変わる行だけ16画素単位。SHOWの既定 |
| `GS-RGB-HOST-PER-CELL` | TRUEならSHOWは従来のCOMPOSEを使う。初期値FALSE |
| `GS-RGB-HOST-OPEN ( -- )` | viewport704×464、window要求1408×928、FIT-ASPECT、SMOOTH=false、KEEP-OPEN=trueを設定。設定済みなら何もしない |
| `GS-RGB-HOST-SHOW ( -- )` | READYを確認し、COMPOSE→GFX-RGB→SHOW。成功時にSENTを増やしPENDINGを立てる |
| `GS-RGB-HOST-PAINT-WAIT ( ms -- painted? )` | 有限paint待機。成功ならPENDINGを解除。READY=falseならfalse |
| `GS-RGB-HOST-FRAMES ( -- submitted painted-through )` | READY中はSigmaのWINDOW-FRAMES。READY=falseなら0 0 |
| `GS-RGB-HOST-CLOSE ( -- )` | native closeを要求し、windowが閉じたらREADY/PENDINGを解除。繰返し可能 |

SHOWは `GFX-RGB ( picture 704 464 2816 0 0 -1 )` で転送する。key=-1により透過色は指定しない。追加の画像拡大処理は行わず、ウィンドウ側のFIT-ASPECTだけが表示先サイズへ合わせる。アダプター使用中のSigma描画先はSCREENを前提とする。

## バッファーの再利用と失敗

PENDING=trueのとき、COMPOSEとSHOWは最初に有限paint待機を行う。完了するまで転送バッファーを書き換えない。待機失敗時は `GS-RGB-HOST-PAINT-TIMEOUT` (-4761) をthrowし、前の画像とPENDINGを保持する。呼出側は待機・再試行・CLOSEを選べる。READY=falseのSHOW、不正な待機時間、READY=false/PENDING=trueの矛盾した状態は `GS-RGB-HOST-BAD-STATE` (-4760) をthrowする。

WINDOW-CLOSE自体の有限待機後にもWINDOW-OPEN?がtrueなら、同じtimeoutをthrowしREADY/PENDINGを保持する。Sigmaのnative close待機上限は約5秒であり、この時間はWAIT!のpaint待機値とは別である。正常CLOSEはKEEP-OPENも解除する。

WINDOW-FRAMESのpainted-throughやpaint待機成功は、native backendでの描画完了を示す。物理モニターでの表示完了を保証する値ではない。

## 今回の検証範囲

```powershell
pwsh -NoProfile -File scripts/test-video-rgb-host-data.ps1
```

data-only fixtureは全1306624転送bytesの一致、先頭/末尾、各行の縦2倍化、B/G/R/0の順序、元画像を書き換えても保持される専用バッファー、未設定状態、待機範囲、window無しのtimeoutとCLOSEを検証する。READY/PENDINGの失敗経路にはfixtureからflagを設定する。乱数で作った40画面で、行単位の組立てと従来の組立ての全bytesも照合する。OPENやDISPLAY-WINDOW、成功するSHOWは呼ばず、実windowを開かない。

実windowへの提出・paint成功・native close・入力の受入は後続3113で行う。今回のデータ試験の成功を、これらの受入結果には含めない。

### native API試験（3686）

`pwsh -NoProfile -File scripts/test-video-rgb-host-native.ps1`は短時間のnative windowを開く明示試験である。2回のRGB提出と有限paint待機、SENT/PENDING、WINDOW-FRAMES、close/再closeを14検査で確認した。最初のpainted/submittedは1/1で、2回目もpainted-through>=2だった。実行前後の入力指紋は一致し、終了時WINDOW-OPEN?とREADYはfalseである。

同じnative windowのSCAN-INPUT?と左右8modifierのSCAN-SUPPORTED?は全trueを返した。これは入力元の対応確認であり、実キーの押下・解放やguestへの配送は含まない。画像のbyte一致は先行data試験、OSのGUI入力は3666で分けて検証する。paint待機はnative backendの完了であり、物理モニターへの提示を測定したものではない。
