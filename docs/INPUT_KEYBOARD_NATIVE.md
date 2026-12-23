# native keyboard取込みの受入

2026-12-23、3701。専用SigmaプロセスのWin32 window messageを入力し、Sigma physical tracker→KEY-EVENT→`input-keyboard.fs`→純粋ADB keyboard stateまで通す試験を行った。人が物理キーを押した受入、MCU/wire/guestへ接続した受入、OS全体のshortcut受入とは分ける。

## 現在の結果

### 17:07の受入成功（3706）

レモンの「テストを開始して」により、承認済みPowerShell＋手動focus方式で再実行した。実foregroundが専用windowと一致し、Forth側でもWINDOW-OPEN?/WINDOW-FOCUSED?/SCAN-INPUT?が全trueとなった。22件のnative edgeを取り込み、98検査すべてに成功した。Aのpress/release、左右Ctrl/GUI/Altの集約と片側release、左右Shiftの短いedge、Capsのrepeat重複排除・host release後のlatch保持・次pressでの解除を確認した。

source/fixture/runner/既存Sigmaの入力指紋は前後一致した。終了コード0、WINDOW-CLOSE後に専用子processの終了を照合した。結果は`build/input-keyboard-native/result.json`、stdout/stderrも同directoryへ保存する。`failure.json`は以前の失敗記録であり、今回の成功結果と区別する。人の物理キー押下やOS全体のshortcutを試験した結果ではない。

以下は成功前の経緯。3706の方法選択やwindow表示の質問を繰り返す必要はない。

### 16:36の再試験（3706）

レモンがPowerShell試験＋手動focus方式を承認し、改訂runnerを実行した。専用windowを検出し、BringWindowToTop/SetForegroundWindowを一度呼んだ後に60秒待ったが、foregroundと対象windowの一致には到達しなかった。キー送信前に停止し、専用子processを終了した。失敗JSONとstdout/stderrは`build/input-keyboard-native/`へ保存した。

read-onlyの環境照合では、実行threadのdesktopとinput desktopは共にDefault、UserInteractive=true、foreground windowも存在した。windowがレモンの画面で見えたかは、返答を得てから表示位置とfocusの次の切分を決める。クリックしなかったことやWindows側の故障を、この結果だけから原因と断定しない。

方式1の承認は継続する。次の再開で方法の許可を求め直さず、表示の有無を確認する。成功経路の前後入力指紋比較には到達していないため、キー送信を含む受入で比較する。以下の初回記録とは区別する。

3705で改訂版をUI実行せず、PowerShell構文解析、埋込みC#型のcompile、Forth定義のみのcompileに成功した。Forthの最終KN-MAIN呼出しを除いた私有copyを使用し、この確認ではwindowを開いていない。native key受入3706の成功とは別の結果である。

初回の実行で64×32のRGB画像、384×192要求の専用native windowを作成し、1000msのWINDOW-PAINT-WAIT成功後に初期ready marker `R` へ到達した。runnerは対象PIDかつclass `SigmaGraphicsWindow` の可視windowを見つけた。

その後、通常SetForegroundWindowを呼んでもGetForegroundWindowが対象Hwndと一致せず、次のエラーで停止した。

```text
Owned Sigma window could not receive normal foreground focus.
```

**キー送信前の停止であり、native keyboard受入全体の成功には数えない。** 初回版のfinallyは作成した子プロセスだけを終了させた。終了後のprocess照合では、残っているSigmaはMainWindowHandle=0のheadless processだけだった。実windowは残っていない。

初回版は失敗前のPID/Hwndとstdoutを結果ファイルへ保存する構成ではなかった。現runnerには失敗時の `failure.json`、stdout/stderr保存とcleanupを追加した。この改訂版の再openはmainの指示で保留しており、その実行結果は次回の受入で記録する。PowerShell構文解析は成功している。

## 実装照合した経路

参照は既存 `D:/home/source/zig/forthz/src/host_window.zig`、`physical_key_map.zig`、`core/physical_keys.zig`。Sigmaは再ビルドしていない。

Windows windowProcはWM_KEYDOWN/UP（0100/0101）とWM_SYSKEYDOWN/UP（0104/0105）の両方を文字処理より先に処理し、lParamのscan codeとextended bit24を `windowsScan` へ渡してphysical trackerを更新する。trackerは重複press/releaseを捨て、KEY-EVENTへedgeを保持する。KEY-RESYNCはbitmap取得とnative queueのclear/ackを同時に行う。

この経路はPostMessageで通せるが、OSのGetKeyState自体を変えるものではない。特にShiftは16msのtimerでGetKeyState由来のrelease照合があるため、PostMessageだけで長いheldを保証できない。今回のShift試験は左右それぞれの短いdown/up burstに限定した。Ctrl/GUI/Altは左右heldを段階的に確認した。

| key | VK / make scan / extended |
| --- | --- |
| A | 41 / 1E / false |
| 左/右Ctrl | 11 / 1D / false・true |
| 左/右GUI | 5B・5C / 5B・5C / true |
| 左/右Alt | 12 / 38 / false・true、SYSKEY経路 |
| 左/右Shift | 10 / 2A・36 / false |
| Caps | 14 / 3A / false |

releaseのlParamはbit30/31を立てる。Capsにはrepeat bit30付きの重複downも含め、virtual latchが二度反転しない期待値を持つ。GUI→Command、Alt→Optionは既決定のmappingである。

## runnerと安全境界

```powershell
pwsh -NoProfile -File scripts/test-input-keyboard-native.ps1
```

このコマンドは実windowを開く。再実行はmainの再開案内に従う。

- 対象はrunner自身が作ったSigma PIDと、その `SigmaGraphicsWindow` だけ。各PostMessage前にもPID/classを照合する。
- SendInput、SetCursorPos、他appへのmessage、AttachThreadInput、WM_SETFOCUSの手動偽装は使わない。
- 通常BringWindowToTop→SetForegroundWindowを一度試し、失敗時はGetForegroundWindow一致を最大60秒待つ。待機中はキーを送らず、PID/Hwnd/ready pathをCLIへ出す。
- 全体timeout初期120秒、範囲10〜180秒。Forth側にも初期90秒・以後各段階15秒の待機上限を持つ。
- 取得した実foregroundとWINDOW-FOCUSED?の両方が成立してから、各stageの固定key列を送る。
- 通常終了はWINDOW-CLOSE。エラー/timeout時は作成した子プロセスだけをkillし、他のSigmaやappを終了しない。
- 同時実行をmutexで防ぎ、結果とIPCは `build/input-keyboard-native/` に保存する。

今回の固定期待値はAのpress/release、左右Ctrl/GUI/Altの集約と片側release時のReg2維持、左右Shift edge、Caps press/repeat/release後のlatch保持と次pressによる解除。キー送信開始用のstage A readyは初回snapshotの後に出し、native event counterまで待ってからpacketとReg2を照合する。試験成功のためにSRC、ROM、GLU、keyboard stateを直接書き換えることはしない。

## 再試験時の条件

再試験する場合も、focusの手動受入とComputerUse専用の受入を分ける。現runnerでは、自動前面化が拒否された場合、利用者が専用windowを一度選択して60秒以内に実focusを与える方法がある。ComputerUseを使う場合は、現PowerShellのmessage送信と同じturnに混在させず、focusと入力操作を同スキルだけで行う別の待受fixtureを先に用意する。

固定Sigma SHA256は `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。今回の成功ログ、全入力hash一致、終了後cleanupを揃え、3701/3706のnative message受入を完了した。
