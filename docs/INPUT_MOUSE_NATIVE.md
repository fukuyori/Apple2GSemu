# native mouse座標・倍率の受入

## 2026-12-25 座標の受入

`-RunWindow -CoordinatesOnly`に成功した(INPUT-MOUSE-COORDINATES-NATIVE-PASS)。窓が自動で前面に出ることがあるため、カーソルが描画領域の外に2秒とどまってから座標の検査を始める(最大45秒待つ)。操作は「カーソルを窓の外に置いて待つ」。

## 19:20 座標専用のnative受入に成功

レモンへ操作を説明して開始指示を受け、1610c11の`-RunWindow -CoordinatesOnly -TimeoutSeconds 120`を実行した。PID25256/HWND15733504、実foreground取得後、21stage/132検査が成功しINPUT-MOUSE-COORDINATES-NATIVE-PASSで終了した。全入力指紋一致、専用child/window終了。実cursorのclient座標は全message前後で172/-13（titlebar上）のままで、pointer buttonの合成無し。証跡`build/input-mouse-native-1920/`。

client/viewportはA=1100×800/(0,37,1100,725)、L=1000×700/(0,20,1000,659)、N=1000×700/(148,118,704,464)、U=1000×700/(0,0,1000,700)。native座標と半pixel余り、実resize、fit-only境界のrebase、letterbox x=-1、active-height192/200を照合した。raw WINDOW-CHANGESはresizeで1→2だけ、host layout tokenはfit-only変更も含め1→4へ進み、e3fd71dの補正を実windowでも検証できた。

以前の通常入力を混在させる全合成試験は今回の成功範囲へ含めず、座標はこの専用mode、button保持/解放は実操作の3714/3735に分ける。過去の受信WM列そのものは取得していないため、旧失敗を特定のmessageのせいと断定しない。3734は座標/倍率だけの完了で、通常click/held領域外解放は3735で続行する。

## 座標専用modeの準備（3734）

focus解放/復帰は3714で実押下により検証した。次の座標・倍率検査ではbuttonの合成を省き、通常pointer入力と固定座標の混在を避けるため、実cursorをclient外に置く。`-CoordinatesOnly`の既定compile-onlyとC#helper compile、Gの固定差分とQ/Sの領域外/再baselineを公開pure APIでheadless検証した。native座標の受入は、このmodeの画面実行結果で判断する。

```powershell
# windowを開かず追加分岐をcompile
pwsh -NoProfile -File scripts/test-input-mouse-native.ps1 -CoordinatesOnly
# レモンの開始指示後だけ実行
pwsh -NoProfile -File scripts/test-input-mouse-native.ps1 -RunWindow -CoordinatesOnly -TimeoutSeconds 120
```

手順は「Sigma上部のタイトル文字付近を一度clickして離す。その位置にcursorを置いたまま操作せず待つ」。windowの大きさ/fitは自動変更する。click後約10秒の見込み、全体上限2分、終了時に閉じmainが結果を報告。「停止」で中断。固定座標messageの前後にread-only cursor位置を検査し、実cursorが描画領域へ入れば混在を避けるため中断する。global pointer操作、fakefocus、他window操作は行わない。

初期clientを1100×800とし、resize検査で1000×700へ縮小する。titlebar上の実cursorを拡大後のclientが覆う状況を避けるためのfixture構成で、geometry変更検査は維持する。A/B/C/G/H/I/J/K/L/M/N/O/Q/S/T/U/V/W/X/Y/Zの21段階を実行し、buttonを使うD/E/F/P/Rは省く。GはCから99/49を期待し、Qはbutton0のままimage x=-1のletterbox座標を検査する。SはQの領域外判定後なので新baselineとし、移動を出さない。成功markerはINPUT-MOUSE-COORDINATES-NATIVE-PASS。半pixel余り、実resize、fit-only geometry境界、aspect/integer/stretch矩形、letterbox入力、active-height192/200を検査する。通常clickとheld領域外解放は3735で別に進める。旧全合成modeの成功とは扱わない。

2026-12-23、3713。専用Sigmaの704×464 RGB viewportへWin32 mouse messageを送り、native client座標→Sigma image座標→host input FIFOの差分変換を確認する試験。人の物理mouse操作、ADB wire/MCU/GLU、OS desktop上のpointer操作の受入とは分ける。

## 現在の範囲

18:11/18:12の再試験では実foregroundを取得した。最初はA100/100に一致後、B101/101待機中に422/79を観測して停止。2秒settle追加後はA待機中に40/206を観測して停止した。等倍704×464の送信座標/lParamは整合している。別のWM_MOUSEMOVEによる上書きは仮説で、現在の受信ログだけでは確定できない。最初の証跡を`build/input-mouse-native-1811/`へ保存した。次回用にstage時刻、read-only実cursor client座標の送信前後、MOUSEが変わったときの値、timeout時の残留edgeを追加。JSON深度6で座標配列を保持し、失敗時も入力指紋を照合する。各送信前の実foreground照合も行う。C#helper/Forth定義compileは成功。これらを使ったnative再試験は、概要説明とレモンの開始指示の後に実行する。

17:23のnative実行では、専用PID16520/HWND33558724が実foregroundと一致せず、60秒待機後に座標message送信前で停止した。専用子processは終了済み。座標変換シナリオの結果を得るには、表示直後に専用Sigmaをクリックできるタイミングで再開する。停止理由とcoordinateObservations=nullは`build/input-mouse-native/failure.json`に保存している。

`tests/input-mouse-native.fs` と `scripts/test-input-mouse-native.ps1` を用意した。defaultのcompile-onlyは成功し、全入力fingerprintが一致した。**実windowの開始はmainが他のGUI試験と順番を調整して通知するまで行わない。** compile-onlyの成功をnative座標受入の成功には数えない。

```powershell
# 実windowを開かない構文・定義の検査
pwsh -NoProfile -File scripts/test-input-mouse-native.ps1

# mainの開始案内後にだけ実行する
pwsh -NoProfile -File scripts/test-input-mouse-native.ps1 -RunWindow
```

## Sigma sourceの照合

指定されたread-only参照先 `D:/home/source/zig/forthz` の `src/host_window.zig`、`src/window_layout.zig`、`src/core/graphics_input.zig`、`docs/GRAPHICS_AND_SOUND.md` を照合した。既存Sigma SHA256は `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`、再ビルドは行わない。

WindowsのWM_MOUSEMOVE/LBUTTONDOWN/LBUTTONUPはlParamのsigned16bit client x/yをmouseMovedへ渡す。保存したmouse_clientを、次式でimageのpixelへ変換する。

`imagePixel = floor((clientPixel - imageOrigin) * imageSize / drawnSize)`

画像外は負数またはimage寸法以上になり、clampで画像内へ押し戻さない。MOUSEはhost queueを通常経路でpumpし、最後のimage x/y/buttonsを返す。MOUSE-EVENTのbutton edgeには、その時点のimage座標が付く。PostMessageでもこのnative経路へ入る。

GetCursorPosを使うのはapplyCursorの表示/非表示判定だけで、保存mouse座標を読み直す処理ではない。global SetCursorPosやSendInputを使う必要はない。実cursor由来のWM_MOUSEMOVEが追加されれば最後の座標は当然変わるので、試験中の物理mouse操作と競合した場合はtimeout/座標ログで判定し、fakeで補正しない。

resizeとWINDOW-FIT変更時にはmouseRelaidが保存client座標を新layoutで再計算する。WINDOW-IMAGE-RECTは現在のclient寸法・image寸法・fitから求めた描画矩形を返す。WINDOW-CHANGESはsize/monitor/DPIの変化を数えるが、source照合ではfit単独変更を数えないため、host側は描画矩形の変化もgeometryとして区別する必要がある。この境界をmainへ報告し、3717の補正・再凍結後にnative受入を行う。

## 固定期待値

viewportは常に704×464。追加の水平縮小や縦拡大をhost層へ入れない。host active領域はx32〜671、height200ならy32〜431、height192ならy32〜415。

runnerはSigmaが報告するWINDOW-PIXELSからfit仕様に従って独立に矩形を計算し、WINDOW-IMAGE-RECTとの一致を確認する。その矩形から、指定したimage pixelへ到達するclient pixelをceilで選ぶ。観測した矩形・client/image座標・raw WINDOW-CHANGESをstageごとにresult.jsonへ残す。

| stage | 期待する動作 |
| --- | --- |
| A〜C | image100/100をbaselineとし、101/101でdx1/dy0/余り1、101/102でdx0/dy1 |
| D〜F | 左downを保持したままactive外x10へ移動すると解放event。後の物理upは重複解放を作らない |
| G〜K | active復帰はbaselineのみ。正負の縦半pixelと反転時のsigned余りを確認 |
| L〜M | client要求1000×700へresize。最初はbaseline、続くimage差8/6はFIFO差8/3になる |
| N〜P | 同じclientでFIT-INTEGERへ変更してbaselineを取り直し、移動と左downを確認 |
| Q〜R | integer-fitの左letterbox内（image x=-1）へheld移動すると解放。upは追加event無し |
| S〜V | active復帰後の端数を残し、FIT-STRETCHへ変更するとbaseline/端数をリセット。差8/6は8/3を維持 |
| W〜Z | active-height192でy420を領域外とし、y410から差2/2→2/1。height200へ戻したy420は新baseline |

初期focus操作の履歴だけを通常MOUSE-EVENTでdrainしてから、controlled stageのpure stateをRESETする。以後は標準MOUSE/MOUSE-EVENTとGS-INPUT-HOST-POLLを使い、private stateを書き換えて期待値へ合わせない。実際のMOUSEが指定image座標へ到達したことを先に確認し、host FIFOの固定dx/dy/buttonsと照合する。

## 実windowの境界とcleanup

- `-RunWindow` は共有mutex `Local\Apple2gsGuiAcceptance` を取得する。他のGUI受入と同時にwindowを作らない。
- 対象はrunnerが作ったPIDかつclass `SigmaGraphicsWindow` だけ。各message送信前にも照合する。他appへ送らない。
- 通常BringWindowToTop/SetForegroundWindowを一度使い、実foregroundとWINDOW-FOCUSED?を確認する。取得できなければ最大60秒待ち、fakefocusやAttachThreadInputで代用しない。
- 送るのはWM_MOUSEMOVE/LBUTTONDOWN/LBUTTONUPだけ。native側がbutton downで行う通常のcapture/releaseもそのまま通す。
- viewportは704×464、client要求は最初704×464、resize後1000×700。実client寸法はmetadataから検査する。
- 全体timeout初期120秒。Forth側にもstageごとの有限待機を持つ。通常はWINDOW-CLOSE、失敗/timeout時は作成した子プロセスだけを終了させる。
- IPC、geometry、stdout/stderr、成功/失敗結果は `build/input-mouse-native/` に置く。source/fixture/runner/Sigmaのhash変化があれば結果を棄却する。

native受入を実行した後は、取得したfocus、実client/fit矩形、固定FIFO期待値、hash一致、終了後のwindow cleanupを揃えて結果を追記する。compile-onlyやsource読取だけでこれらを成功扱いにしない。
