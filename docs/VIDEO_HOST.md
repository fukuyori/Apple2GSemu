# Sigma表示接続

2026-12-18。3105のSigma接続部分。`src/video-host.fs` はrendererとCPUから独立した、明示ロード式のホスト表示moduleである。headless rendererへREQUIRE-GRAPHICSを持ち込まない。

## 入力とロード

先にrendererをロードし、GS vocabularyへ次の公開データを用意する。

| 名前 | 契約 |
| --- | --- |
| GS-VIDEO-WIDTH / HEIGHT | 定数560 / 192 |
| GS-VIDEO-PICTURE | 560×192 byte。各byteは色番号0〜15 |
| GS-VIDEO-PALETTE | 16 cellのRGB色。各cellは`$RRGGBB` |
| GS-VIDEO-BORDER | 変数。低4bitはパレット内のborder色番号 |

```forth
INCLUDE src/video-host.fs
ALSO GS
16 16 GS-HOST-MARGINS!
GS-HOST-OPEN
GS-HOST-SHOW
1000 GS-HOST-PAINT-WAIT .
GS-HOST-FRAMES . .
GS-HOST-CLOSE
PREVIOUS
```

moduleは `REQUIRE-GRAPHICS` と公開GRAPHICS vocabularyを用い、定義先をGSへ限定する。呼出元の数値基数とsearch orderへ戻る。rendererの16cell paletteはSigmaの要求する256cell bufferへコピーし、残りは0へ初期化する。

## API

| 語 | 効果 |
| --- | --- |
| GS-HOST-MARGINS! `( x y -- )` | bitmapの左右・上下のcanvas余白を設定。各0〜256、初期16。open中は変更不可 |
| GS-HOST-COMPOSE `( -- )` | renderer画像の各行を2行へ複製し、560×384 indexed bufferを作る。windowを開かない |
| GS-HOST-OPEN `( -- )` | Sigmaの明示window backendとcanvasを準備。open済みなら何もしない。送信数を0へ初期化 |
| GS-HOST-SHOW `( -- )` | palette/border/画像を更新してSHOWへ渡し、成功時にGS-HOST-SENTを1増やす |
| GS-HOST-PAINT-WAIT `( ms -- painted? )` | Sigmaの期限付きWINDOW-PAINT-WAIT。送信と描画完了を区別する |
| GS-HOST-FRAMES `( -- submitted painted-through )` | SigmaのWINDOW-FRAMESをそのまま返す。全window送信の番号であり、GS-HOST-SENTとは別 |
| GS-HOST-CLOSE `( -- )` | windowを明示closeする。未openなら何もしない |

画像自身は560×384で、marginを加えたcanvas全体をwindowへ渡す。初期window要求は1120×768、FIT-ASPECTとnearest-neighborを使う。borderはcanvas内の余白であり、windowのaspect合わせでさらに外側にできる黒帯とは区別する。marginを0,0にすればborder部分は画像で覆われる。

SHOWは非同期コピーの送信であり、PAINT-WAITやFRAMESが示すのも描画完了である。物理モニターでの提示時刻・表示枚数とは呼ばない。送信後にrendererの次frameを進められる。headless時はこのmoduleをロードせず、rendererだけを利用する。

閉じた状態でのSHOW、範囲外margin、open中のmargin変更は `GS-HOST-BAD-STATE`（-4590）をthrowする。明示DISPLAY-WINDOWを使うため、利用不可をterminal表示で隠さない。windowの所有者はこのhost moduleを使うplayer一つとし、他のSigma graphics処理が同じscreenへ同時に描く構成は未対応。上位playerはWINDOW-CLOSES等で利用者のclose要求を処理する必要がある。

## 有限smoke検証

```powershell
pwsh -NoProfile -File scripts/test-video-host.ps1 -Sigma .\build\sigma-release\bin\sigma.exe
```

短時間だけnative windowが開き、自動で閉じる。各paint待機は1秒、全プロセスは既定15秒の期限付き。失敗時も可能な範囲でcloseし、runnerの期限超過では子プロセスを停止する。

synthetic renderer入力で26検査を行う。先頭・末尾両行の縦2倍複製、RGB化されたborder/画像の座標値、border色変更、送信数と描画完了、marginなしの再open、closeの再実行、異常状態、空スタックを検査する。初回4枚＋再open後1枚を送り、それぞれ有限waitを行う。GFX-PGETはSigmaのoffscreen画像の検査であり、windowを目視した代わりにはしない。

使用する最適化済みSigmaのSHA256は `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。2026-12-18に終了コード0と `VIDEO-HOST-SMOKE-PASS checks=26` を確認した。CPU/ROM起動やrendererの文字・artifact色の正しさ、物理モニター提示・目視はこの試験の対象ではない。

## 参照資料とライセンス

Sigmaの `docs/GRAPHICS_AND_SOUND.md` を公開APIの根拠とした。windowの開閉・indexed表示と縦2倍化の構成は既存Apple IIe `src/player.fs` のHOST-OPEN/HOST-SHOWを参考にした。Sigma内部backendは実装していない。IIe参照部分のMIT表示を以下に維持する。

```text
MIT License

Copyright (c) 2026 fukuyori

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
