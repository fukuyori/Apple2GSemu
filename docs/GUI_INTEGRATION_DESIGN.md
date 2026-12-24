# 実ROM GUI統合fixtureの実行契約

3716、2026-12-23。3666の限定fixture用設計。既存sourceと固定Sigmaを使い、headless30M命令のdesktopからnative RGB表示、host入力、ADB device、実MCU、OS menuまでの経路を検証する。汎用player/runtime3108の実装や等速性能の受入とは分離する。sourceの変更は本調査に含めない。

## 実行順とslice

既存trace-romと同じ機体初期化、ROM/MCU/media copy、compat clock、video、IRQ、slot guardを維持する。2026-12-24の3600で、host resetは`RD-BOUNDARY-XT`の`GS-MCU-HOST-BOUNDARY`へ接続した。入力用にこのhookや`RD-BEFORE-STEP-XT`を上書きしない。30Mでerror0/WAI無しという観測は固定ROM経路の事実であり、その後の全OS codeでWAIが出ない保証ではない。

初回はRGB OPEN→SHOW→有限PAINT-WAIT→実windowとforegroundの確認→input reset/attach済み状態で最初のpoll、という順とする。`GS-RGB-HOST-READY`は設定済みflagで、実windowの存在とは別。初SHOW前のREADYだけを入力可否にしない。

以後は概ね1000stepの`RD-RUN`、close/open確認、mouse DELIVERとhost poll、keyboard poll、必要な画面提出の有限反復とする。DELIVERで既存FIFOを先に空け、poll後もDELIVERして入力を進める。次のCPU sliceがMCUとdevice deadlineを進める。描画はframe進行や操作後checkpointで提出し、各sliceごとの無条件描画は必須にしない。

`RD-RUN`は呼ぶたびにCOUNT/ERROR/REASONをresetする。総step数はfixture側でRD-COUNTを加算する。reason0は有限の境界処理回数の上限、1は例外、2はSTP、3はWAI。reset保持・解除の処理はRD-COUNTへ加算せず、RD-OPPORTUNITIESへ別集計する。IRQ entry等もCPU-STEP単位に含まれるため、集計を実行opcodeの厳密個数と呼び替えない。ring/counterを都度消して操作traceを失わない。

## WAIと無進行

今回の非汎用fixtureはreason3を専用の明示errorで停止できる。未知のclock classや任意のGS-TICKを挿入してWAIを抜けたことにしない。GS-TICKSをpaintやhost待機時間に合わせて直接進めず、既存CPU/bus clockとevent処理を使う。

CPU-STEPはWAIT中かつIRQ/NMI/ABORT無しならcycle/tickを変更しない。masked IRQでWAITが解除される一回もcycle/tick不変になり得るため、「単一stepが進まなかったら全てerror」という判定はしない。reason3またはslice全体が無進行なら停止し、PC/PBR/P/WAIT/IRQ/NMI/ABORT、前後cycle/tick、NEXT-EVENTとdevice期限を記録する。汎用runtimeでのWAI中event待機・clock進行は3108側の別契約である。

私有`tmp/gui-wai-contract-probe.fs`は12検査PASS。WAIでRD-COUNT1/reason3、次CPU-STEPのcycle/tick不変、未来eventが発火しないこと、masked IRQでWAITだけ解除後に次NOPが進行することを確認した。UTIME/MSの公開語も固定binaryで実行した。probeは手製CPU fixtureであり、実ROMの全WAI経路の受入ではない。

## 有限待機と終了

RGB adapterのPENDINGがある場合、次COMPOSE/SHOWは有限paint待機を行う。初期上限250ms、変更は既存WAIT!の範囲0〜60000msを使う。timeout -4761を成功に変換せず、PENDINGと前画面を保持したまま診断し、終了cleanupへ進む。FRAMES/paint成功はnative描画完了で、物理monitorへの提示ではない。

close確認はinput pollの外側にも置く。FIFO満杯でpollがfalseでもcloseに応答できることが必要。WINDOW-CLOSESの増加、WINDOW-OPEN? false、外側deadlineをそれぞれ区別して終了理由を残す。早期closeは中断として記録し、menu操作成功へ数えない。終了時はRGB CLOSEを呼び、WINDOW-OPEN? falseを確認する。Sigmaのcloseには約5秒の別上限があり、paint WAIT!とは異なる。

公開`UTIME ( -- ud )`は1970 epochからのus、double cellでありmonotonic保証はない。`MS ( n -- )`はhost sleepだけで、guest clock/eventを進めない。最終期限は外側PowerShellのStopwatch/WaitForExitなど既存process機構で制限する。UTIMEをloop補助に使うならdoubleを維持し、後退を検出した時は明示中断する。短いhost yieldは可能だが、その時間をguest経過時間に加えない。無期限のpoll再試行、paint待ち、foreground待ちは作らない。

## native座標とgeometry

固定RGB canvasは704×464。inputのactive-heightは現在NEWVIDEO bit7に対応する200/192を渡す。WINDOW-PIXELSや464から推定しない。active領域はx32〜671、y32〜431/415。Xはそのまま、Yは縦2行化のため端数を保持して半分にする。Sigma MOUSEは既にimage座標なのでwindow倍率で再スケールしない。

Windows SigmaのWM_MOUSEMOVEはlparamのclient座標をmouse_clientへ保存し、placeMouseでimage座標へ変換する。GetCursorPosはcursor表示/非表示のapplyCursorだけで使われ、通常のMOUSE値を置き換えない。WM_SIZEやfit変更のmouseRelaidは、保存client座標を新しいimage矩形で再変換する。PostMessage合成座標はこのcacheを検査できるが、後から実cursor由来のWM_MOUSEMOVEが来れば最後の座標へ変わる。fixtureでは実cursorとの競合を避け、resize前後のclient/image矩形とMOUSE値を記録する。合成native入力を人の物理操作と同一の実績にしない。

INPUT_HOSTはlayout-idとactive-heightを別々に比較し、境界で古いeventをdiscardして新snapshotから再開する。WINDOW-CHANGESはsize/monitor/DPIの変化を表すが、FIT単独変更では増加しない。3717のnative wrapperはWINDOW-CHANGESと実WINDOW-IMAGE-RECTを比較し、変化時だけ増えるgeometry tokenを入力へ渡す。HOST-RESETでもcache/tokenを保持して異なるgeometryへのtoken再利用を避ける。今回fixtureの固定FIT-ASPECTという条件も保持する。途中変更の検証は3713で別に行う。

## focusとbackpressure

windowはmainのUI試験で直列に操作する。専用process/windowの所有を確認し、GetForegroundWindow等の実foregroundとForthのOPEN?/FOCUSED?を両方記録する。SetForegroundWindowを呼んだだけで成功としない。Sigmaは他programのfocusを奪わない場合があり、AttachThreadInputによる無期限待機を追加しない。

mouse pollは最大64events、FIFOの空き65未満ならnative APIを一つも呼ばずfalse。falseは部分進行/背圧であり、その場でtrueまでspinしない。DELIVERはdeviceが受理したeventだけFIFOから外し、満杯なら保持する。keyboard pollもpending edge/snapshotを残してfalseを返すため、resetやdropで空きを捏造せずCPU sliceへ戻る。deviceが消費しない場合は外側deadlineで止め、FIFO/device count、pending kind、generationを記録する。

focus喪失時はmouse releaseとmodifier解除、keyboard RELEASE-ALLが配送される。境界中の短click保持を保証するとは書かない。focus復帰/geometry変更はbaseline再設定であり、過去の座標差をまとめてguestへ送らない。INPUT_HOSTのmodifier snapshotは診断用のhost状態で、GLU/C025へ直接書かない。keyboardはKEY-EVENT/RESYNC→pure device→wire→実MCUの経路を使い、INKEYのASCIIやHLE入力を重ねない。

## 独立checkと成功条件

3713はPostMessage座標、resize/FITとimage矩形、native→FIFO→deviceの順序を確認する。3714は実foreground、左右modifier、focus loss、復帰、pending中のreleaseを確認する。両fixtureのUI実行はmainが直列化する。

統合3715では、host event/poll、FIFO受理/device commit、wire TX、実MCUのC024/C027等、実OS frameを同じ操作ごとに記録する。menuは目標ROIの持続した展開と画像を確認し、任意pixel差だけで成功にしない。clockやcursor blinkによる画面差をmenu表示の代用にしない。guest RAM/GLU/ROMを書き換えてcursorやmenuを動かさない。

source、ROM、MCU、Sigma、fixture、媒体copyの実行前後指紋を照合する。入力は既存のnative callbackを使い、未知のcallbackやSDK語を仮定しない。成功範囲はこの固定fixtureの描画・入力・実MCU・menu経路であり、WAI対応runtime、全OS操作、等速性能、長時間安定性の完了には拡大しない。
