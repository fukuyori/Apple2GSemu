# 実マウスのクリックと領域外解放

## 20:17のnative受入結果

レモンへ操作を説明して開始指示を受け、3434be5の`-RunWindow -TimeoutSeconds 120`を実行しINPUT-BUTTON-NATIVE-PASSで終了した。PID34180/HWND6688610、実foreground取得、pointer/key注入無し、全入力指紋一致、専用child/window終了を確認した。証跡は`build/input-button-native-2017/`。

最初のclickはnative press313/233→release313/232を受け、FIFOの1→0を保持した。次の実押下326/218から左へdragし、raw28/212/left1・focus=trueの間にhostbutton0/baselinefalseとFIFO releaseを照合し黄色を表示した。最後のraw26/214/left0に対応するnative upを受けてもhostの二重releaseは発生しなかった。通常移動のdx/dy packetはそのまま許容した。

3735と3734により、3713のnative座標/倍率・通常click・held領域外解放を完了した。これはhost input/pure FIFOまでの受入であり、実ROM/MCU経由でOSへ届ける3715とは別に扱う。

専用の Sigma ウィンドウで、人が操作した左ボタンを `MOUSE` / `MOUSE-EVENT` → `GS-INPUT-HOST-POLL(192)` → 公開 pointer FIFO の順に検査する。Sigma、MCU、GLU、入力状態の実装は変更しない。ポインター移動、キー、ウィンドウメッセージの注入は行わない。

## 実行

既定はウィンドウを開かないパーサー検査。

```powershell
pwsh -File scripts/test-input-button-native.ps1
```

実操作はメイン担当が開始を案内した後だけ実行する。

```powershell
pwsh -File scripts/test-input-button-native.ps1 -RunWindow
```

固定済みの `build/sigma-release/bin/sigma.exe` を使い、再ビルドしない。全体の制限時間は既定で120秒、初回の前面化待ちは最大60秒。GUI試験の共有 mutex `Local\Apple2gsGuiAcceptance` を取得してから実行用 wrapper を生成する。対象は子プロセスの PID と `SigmaGraphicsWindow` クラスが一致するウィンドウに限定する。通常の `SetForegroundWindow` を一度試み、前面化できなければ最初のクリックを待つ。フォーカスの偽装は行わない。

## 操作は2回

画面は704×464。左端の x=0..31 が赤帯、中央の x=224..479 / y=144..303 が操作する色付き領域。

1. 中央の緑を一度クリックして離す。前面化のための最初のクリックも、このクリックとして検査する。
2. 中央が青になったら、中央で左ボタンを押し、押したまま左端の赤帯までドラッグする。中央が黄色になったら離す。黄色にならなければ5秒程度で離してよい。その場合、領域外で押下を保持した証拠が得られなければ失敗として終了する。

初期化はウィンドウを開く前に行う。前面化の通知後は Sigma 側の実フォーカス反映を待ち、初回のネイティブイベントを捨てずに poll する。検査中に前面化が失われた場合は中断する。他のアプリは操作しない。

## 判定と記録

FIFO のボタン遷移を通常クリックの `0→1→0`、ドラッグの `0→1→0` の順に確認する。人による移動なので dx/dy の固定値は要求せず、ボタンが同じ通常の移動は許容する。

通常クリックでは中央でのネイティブ press/release の両方を観測してから青にする。ドラッグでは、フォーカスを保った raw `MOUSE` の x<32 / 左押下と、公開ホスト状態の button=0 / baseline=false、FIFO の release を同じ段階で確認して黄色にする。通常の capture 経路で負の座標が返る場合も x<32 の対象となる。黄色の後に物理ボタンが上がっても、ホストの余分な release がないことを確認する。早すぎる up、再 press、中央以外での press、フォーカス喪失には個別の失敗ラベルを付ける。

観測用の `EVENT-XT` wrapper は、公開 `MOUSE-EVENT` を正確に一度だけ呼ぶ。false は false だけ、true は元の x/y/button/kind/flag を同じ値・順序で返す。元flagはreturn stackへ一時保存し、そのまま戻す。追加消費、キュー編集、値補正、純粋入力状態への書き込みはしない。これは公開 Forth callback の観測であり、ネイティブ WM hook ではない。raw座標/押下はhost pollの前後で読み、poll後もoutside-heldを観測できた場合だけ領域外保持の証拠として扱う。

`build/input-button-native/` に段階通知、raw 座標・ボタン、ネイティブ edge、ホスト状態、FIFO のログと、実行前後のハッシュ、`result.json` または `failure.json` を保存する。終了時は専用ウィンドウを閉じ、失敗・制限時間超過時も所有する子プロセスだけを終了する。

## 準備段階の検証

headless 検査は正常な2組の遷移、領域外保持の証拠がない release、早すぎる再 press、余分な release、observer の true 時の値・スタック順序、中央座標の判定を検査する。異常ケースで出る `BUTTON-FAIL` 行は捕捉した期待どおりの失敗で、最後の `INPUT-BUTTON-HEADLESS-PASS` が検査完了を示す。

現段階はobserverのfalse契約を含むheadlessの20検査、前後指紋一致、C#helper compile、Get-HelpのRunWindow表示が成功した。R readinessを得られなければwindowをactivateせず停止する。完了phase Dの後は通常closeによるforeground喪失を中断と誤判定せず、process終了・成功marker・stderrを照合する。実ウィンドウを開く受入はメイン担当が別途実行し、そのログで判定する。headless の成功だけでは、人の操作やネイティブの capture・フォーカス経路が成功したとは扱わない。
