# Native focus境界の受入

3714、2026-12-23。対象はrunnerが起動する固定Sigmaと、runner自身が生成する専用sinkの2windowだけ。同一Sigma内の第2native windowを作る公開APIがないため、main承認の別PID sinkを使用する。利用者の他appは操作しない。

## 実行前の準備

```powershell
# 既定はheadless compileだけ。windowを開かない。
pwsh -NoProfile -File scripts/test-input-focus-native.ps1

# mainの開始通知後だけ実行する。
pwsh -NoProfile -File scripts/test-input-focus-native.ps1 -Run
```

runnerは`Local\Apple2gsGuiAcceptance`を排他取得し、Sigma PID/class=`SigmaGraphicsWindow`と専用sinkのPID/class=`Apple2gsFocusSinkWindow`を各操作前に照合する。sinkはDefWindowProcを使う専用top-level classで、runnerのSTA threadに作り、最初は非activate表示する。正常な`SetForegroundWindow`だけでfocusを移す。拒否時には、指定されたSigmaまたは「Apple2gs Focus Sink (test only)」を人がクリックする60秒の待機がある。全体にも有限timeoutがあり、終了時はown Sigmaとsinkだけを片付ける。

キーはown foreground Sigmaへの`WM_KEYDOWN/UP`・`WM_SYSKEYDOWN/UP`、pointerは同windowへの`WM_MOUSEMOVE/LBUTTONDOWN/UP`から入れる。取得側はSigmaのnative callbackと通常の`GS-INPUT-KEYBOARD-POLL`、`GS-INPUT-HOST-POLL`を使う。GLU、CPU、host stateへの直接書込みは行わない。初期化には公開RESET APIを使う。fakeの`WM_SETFOCUS/KILLFOCUS`、SendInput、SetCursorPos、AttachThreadInput、他appへのmessage、Sigma rebuildは使わない。

## 受入項目

1. GUI/Altと左buttonを保持し、ADB Command/Option pressとpointer pressを確認する。
2. Aの短いdown/upをqueueへ置いたまま専用sinkへfocusを移す。focus boundaryの古いtapは破棄する設計で、Command/Optionとbuttonの解放を確認する。
3. Sigmaへ戻り、離れたpointer位置を新baselineとして採り直す。押しっぱなしや復帰時の相対移動を出さない。
4. 復帰後の小さな移動をcanvas座標差分と照合し、安定したfocus下の短A tapと左clickは順序通り保持する。

keyboard eventは最終snapshotだけで捏造せず、pure ADB stateのpacketから読む。pointer eventも公開FIFOから読む。human focus-clickの履歴はscenario開始前に通常pollで消費し、その後pointer baselineを公開RESETで初期化する。今回のmessage経路成功を人の物理キー操作やOS shortcut全体の保証へ広げない。

## 解放原因の扱い

指定Sigma source `D:/home/source/zig/forthz/src/host_window.zig`の照合では、`WM_KILLFOCUS`はphysical key trackerとbuttonを解放する。`WM_CAPTURECHANGED`もbuttonを解放し、window closeも同様に清掃する。現source全体で`WM_MOUSELEAVE` handlerは見つからず、mouseleaveを原因とする断定はしない。

runnerは各focus操作前後のforeground、own native threadのfocus/capture、cursorのclient内外をread-onlyで記録する。Forth側もnative focus/buttonが変わった順を`FOCUS-TRACE`へ記録する。capture喪失がfocusより先に起きた場合、buttonの解放をKILLFOCUS単独の証明としない。両者が同じ観測区間なら個別順序は判定できない。native message hookやruntime改変で因果を作らない。

実foregroundの一致後、Sigma側の非同期focus callbackが反映されるまで最大2秒、`WINDOW-FOCUSED?`の収束を待つ。focusを捏造せず、期限内に収束しなければ停止する。追加後の定義コンパイルと前後指紋比較も成功した。

固定binary SHA256は`46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。現Sigma sourceとそのbinaryの完全な対応を本試験では断定せず、実native観測を優先する。

## 記録

2026-12-23 17:29の実行では、Sigma PID20376/HWND34934980と専用sinkを生成した。正常な前面化後も実foregroundは他windowのままで、60秒待機後に入力送信前で停止した。全入力指紋は一致し、両試験用windowと子processを終了した。focus解放シナリオの結果はまだ得られていない。再開には表示直後に専用Sigmaをクリックできるタイミングを合わせる。`build/input-focus-native/failure.json`に実foreground/nativeFocus/captureの経過を保存した。

`build/input-focus-native/`へcompile-result、実行resultまたはfailure、stdout/stderrを保存する。実行前後に全src、fixture、runner、Sigmaの指紋を比較する。main開始通知まではcompile-onlyを行い、実windowの受入結果は起動後にここへ追記する。
