# IIe互換表示・走査・Sigma出力

2026-12-18。tque 3105、3176〜3179、3183。描画は [VIDEO_RENDERER.md](VIDEO_RENDERER.md)、走査の根拠は [VIDEO_TIMING_REFERENCE.md](VIDEO_TIMING_REFERENCE.md)、Sigma出力は [VIDEO_HOST.md](VIDEO_HOST.md) を参照。

## 対応範囲

GS-SLOWのE0/E1から40/80桁文字、LoRes/DLoRes、HGR/DHGR、MIXED、PAGE2/80STOREを描く。560×192の色番号画像をSigma側で縦2倍にし、任意のborder余白へ送信する。fontはMITの互換ASCII資産で、文字ROM(`344s0047`)と比べると、95文字のうち同じ形は空白とバッククォートの2文字だけ(2026-12-28)。実機と同じ形にするには、文字ROMを指定する。MouseTextの図形はない。SHR、composite精密再現、PALは対象外。

C022は上位nibbleが文字、下位が背景。C021はcomposite側のwrite-only設定を保持するが、RGB画像へ影響させず、CPU readbackも実装しない。C034 writeはborderの下位nibbleを反映し、RTC処理へ委譲する。RTC未接続時はそこでstrict errorとなる。RTC上位bitを0で返して通信を成功扱いにはしない。

## 時刻と有効化

通常のheadless coreロードは描画の自動接続やwindow作成を行わない。MMUを有効にして互換時計を選んだ後、`GS-VIDEO-TIMING-RESET GS-VIDEO-ATTACH` で走査とdevice handlerを接続する。MMU reset後はdeviceを再attachする。時計を0へ戻す場合はvideo timingもresetする。

`GS-VIDEO-TO ( tick -- )` は単調な時刻で呼び、CPU区間の後やhostへ送る前にも進める。NTSCは912 ticks/line、262 lines/frame。stretch cycle42は16 ticks。counterはC02E/C02F、C019のVBLはIIeと逆でblank時bit7=1。phaseはMAME比較に基づく互換モデルで、ROM01実機の全位相を証明したものではない。

raw line16〜207、cycle1〜40で旧表示の40byteを確定する。RAMや表示設定が同じtickで変わるときは、**fetch確定→変更**の順。画面の時刻は`GS-VIDEO-NOW`で、読み書きが終わる`GS-TICKS`の1 tick前。周期の境界ちょうどに終わる書込みは、その境界のfetchに間に合う(#3877)。slow RAMへの直接writeはbusのbefore-write callback、fast RAMからのshadowはslow側へ複写する前、表示switchは値を変更する前に描画を進める。MMU resetの描画履歴はmachine側で先にflushする責務とし、reset自体はstatic判定をdirtyにする。

floating busはlegacy scannerからmainのslow RAMを読み、最初の5 HBL cycleとline200以降では直近の成功CPU bus byteを返す互換モデル。80COL/DHIRESの描画がauxを使うこととは別である。SHRへはlegacy値を返さず `GS-VIDEO-UNSUPPORTED` で停止する。

### バスとキャッシュの契約

`GS-BUS-BEFORE-WRITE-XT ( byte addr -- )` は成功先のhost RAMが分かった後、実際の書込みの前に呼ぶ。時刻とeventは先に処理済み。callback例外で時刻を戻さず、まだprimary RAMは変更しない。I/O、ROMへの無視write、PEEK/POKEは対象外。

任意のhostページ範囲を `GS-BUS-BEFORE-WRITE-MIN/MAX` で限定できる。境界は256byteページに合わせ、判定はhostページ先頭。既定は全host対象、videoはslow RAMだけを監視する。明示aliasでも同じhostなら監視する。bus clearはhookと範囲を既定へ戻す。

14画素slotごとのkeyは実際のsource byteと表示条件を正確に格納し、確率的hashを使わない。画素が変わらないslotは描き直さない。全slotが有効で、追跡する変更から1frame以上経った画面は走査cursorだけを進める。CPU bus書込み・表示設定変更・MMU resetはdirtyを記録し、16frameごとの点滅境界でも再処理する。

診断でraw RAM/fontを直接書き換える場合は `GS-VIDEO-INVALIDATE` を呼ぶ。PEEK/POKEは時刻や表示副作用を持たない。全画面のstateless renderと各resetはcacheをinvalidateする。static処理省略は仮想時刻やCPUを止めず、次のfetch位置も保持する。

## 行単位の描画

2026-12-25。テキスト・LORES・HGRは、期限の来たcellを1行の中でまとめて描く。取得時刻は1 cellずつの場合と同じ。guestの表示memory・switchの変更は、先に`GS-VIDEO-TO`で現在tickまで描いてから反映するため、まとめた区間の中で入力は変わらない。各行は描いた時のmodeとsource byteを保持し、同じ内容なら描き直さない。文字の形と色は表を作って使い回す。枠は色とmodeが変わらない区間をまとめて塗る。

画面を外から書き換えた場合は`GS-VIDEO-INVALIDATE`を呼ぶ。`GS-VIDEO-DRAW-CACHED`を直接呼んだ行は、次の描画で比較からやり直す。

`GS-VIDEO-PER-CELL`をTRUEにすると、1 cellずつ描き、枠を1 slotずつ塗る従来処理になる。`scripts/test.py video-batch`は両方を同じ乱数操作で動かし、画面・枠・内部状態を照合する。

## 検証

最適化済みSigma SHA256 `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82` をPowerShellから使用した。

| runner | 結果 |
| --- | --- |
| scripts/test.py video-render | 323076検査。手製期待画素と境界、各mode、C021のRGB非影響 |
| scripts/test.py video-timing | 50961検査。全行/cycle、scanner、counter、VBL、blank保持、I/O委譲、SHR例外 |
| scripts/test.py video-order | 197検査。境界ちょうどに終わる書込み、同tickのslow/shadow/aux write前描画、switch readの変更前bus値、host監視範囲、例外 |
| scripts/test.py video-cache | 7311592検査。全mode・状態変化でstateless画像と一致、依存byte、invalidate |
| scripts/test.py video-static | 2915044検査。全frame tickのcursor、static skip、write/設定変更、FLASH16/32、複数frame |
| scripts/test.py video-host | 26検査。synthetic画像をnative windowへ計5枚、描画待機、borderと縦複製、再open、自動close |
| scripts/test.py video-integration | 10検査。実renderer画像をnative windowへ送信・描画待機し、色と行複製を確認 |

`build/video-demo.png` の合成文字・LoRes・HiRes画像もメインで目視した。これはROM画面や物理モニター提示の検証ではない。CPU/bus/clock、MMU566、shadow395149、診断器26、外部400ケースも再実行成功。

## 結合性能

`scripts/measure-compat-cpu.ps1 -Program tests/perf/video-cpu.fs -ReportName video-cpu-after-static`。同一Sigma、warmup除外後5試行、source指紋一致。CPUを最大512論理cycleの区間で進め、その都度rasterを処理する。SHOW・入力・音声・ROM・OSは含めない。

| 負荷 | 初回中央値 | static改善後中央値 | 最小値 | 仮想時間比の中央値/最小 |
| --- | ---: | ---: | ---: | ---: |
| RAM NOP | 3.072M | 3.977M | 3.912M | 1.389 / 1.366 |
| ROM NOP | 3.075M | 4.041M | 4.024M | 1.411 / 1.405 |
| RAM算術・分岐 | 2.266M | 2.862M | 2.831M | 1.098 / 1.087 |

単位はlogical cycles/s。初回の算術仮想時間比0.869の未達を検出して改善し、全5試行が固定280万を通過した。全5負荷のlogical cycle/tick値は変更前後で一致。video未接続のMMU経路も算術中央値2.963M・最小2.928Mで基準を維持した。

MMU自体を未接続にした従来P1経路も再測定し、算術中央値3.246M・最小3.241Mで固定基準を維持した。各reportは `build/video-cpu-after-static.json`、`build/video-disabled-mmu-performance.json`、`build/video-bus-disabled-performance.json`。

この算術負荷は画面RAMを変更しないためstatic処理省略が効く。動画・SHR・音源・OS・window送信を含む総合等速の証明ではない。P6で実負荷を測る。
