# Native focus境界の受入

## 2026-12-25 実押下の受入

`-Run -HeldOnly -PhysicalMouse -MinimizeAfterHold -RestoreAfterMinimize`に成功した(INPUT-FOCUS-RESTORE-NATIVE-PASS)。`-PhysicalMouse`では、窓が白くなってから約40秒まで押下を待ち、押す前と復帰clickの後のカーソル移動を許す。押下・最小化での解放・復帰後のbuttonの検査は変えていない。操作は「白くなったら中央を長押し、消えたら離す、戻ったら中央を1回click」。

## 18:48 復帰後のbaseline・キー再入力に成功

3732をレモンの開始指示後、0f42e3aの試験コードで実行しINPUT-FOCUS-RESTORE-NATIVE-PASSを確認した。PID22024/HWND35787476、実押下保持→最小化時解放→physical buttonを離す→同じSigmaを復帰→中央で新たなclick/releaseの順で実行した。復帰後は実foreground=Sigma/nativeFocus=true/capture=false、button0/modifier0/REG2FFFF、FIFO空、baseline280/211を照合した。復帰clickの古いedgeを通常focus境界処理で破棄し、相対移動のjumpを出さず、合成の短A tapを0/80として順に受け取った。全入力指紋一致、専用child/window終了、sink無し、証跡`build/input-focus-native-1848/`。

3714のfocus解放・復帰受入は3730/3731/3732で完了した。これはhost input/pure device状態の受入であり、guest OSや人の物理keyboard操作全体の保証ではない。復帰後のmouse移動量・通常click配送は3713へ分けて続行する。下の旧全合成fixtureのM/T(mouse移動/click)を通過したとは扱わない。

## 18:42 最小化時の入力解放に成功

3731をレモンの開始指示後、e7bffceの試験コードで実行しINPUT-FOCUS-LOSS-NATIVE-PASSを確認した。PID22296/HWND13374208、最小化前はGUI/Alt held=true、REG2FCFF、raw/host leftbutton1、capture=true。最小化後は実foreground=other、nativeFocus=false、capture=false、IsIconic=true。physical左buttonの補助観測は最小化前後ともdown=trueで、その間にnative/host側button0とkeyboard release、REG2FFFF/modifier0、pointer baseline無効を検査した。window存在を保ち、待機中に置いた短A tapもfocus境界で破棄された。focusとcapture喪失の個別順序はこの観測区間では区別しない。全入力指紋一致、専用child/window終了、sink生成なし。証跡`build/input-focus-native-1842/`。

次の3732は上記に`-RestoreAfterMinimize`を加える。解放検査後、physical buttonの解放を最大10秒で待ち、所有Sigmaを正常なSW_RESTORE=9で復帰させる。表示後は自動でfocusを得ても先へ進まず、中央での新たなpress/releaseを実foregroundとclient内座標で最大60秒待つ。Forthでもnative focusとbutton解放の250ms安定を待ち、通常pollがfocus境界の古いmouse edgeを破棄した後、FIFO空・button0・modifier0・REG2FFFF・有効baselineを確認する。最後に合成の短A tapを送り0/80 packetと空queueを検査して閉じる。pointer注入、sink、他windowへの操作は無し。

このmodeはfocus復帰後の無入力baselineとkeyboard再入力の受入であり、復帰後のmouse移動量や通常clickの配送は3713側と区別する。通常/restore分岐のForth定義とC# helperはheadless compile成功、入力指紋一致。native復帰の試験は、二回の操作を説明してレモンの開始指示後に実行する。

操作案内は「最初にSigma中央を押したまま待ち、最小化で消えたら離す。5秒で消えなければ離してよい。戻ったSigmaの中央を一度clickして離す。その後は操作せず、閉じたら終了」。二回目のclick後約5秒の見込み、全体上限2分。「停止」で中断できる。

## 18:34の実押下比較と最小化試験の準備

`-Run -HeldOnly -PhysicalMouse -TimeoutSeconds 120`は成功した。PID59144/HWND14814920、実mouseのleftbutton=1、native GUI/Alt held=true、REG2=$FCFF、host FIFO1、keyboard queue2/events2/resync1を確認しINPUT-HELD-NATIVE-PASSで終了。実foreground=Sigma/capture=true、全入力指紋一致、sink生成なし。専用child/window終了、証跡は`build/input-focus-native-1834/`。擬似mouse保持が失敗する一方、実際の押下はhostまで保持できると比較できた。focus喪失/復帰の受入全体の完了には数えない。

次の3731は`-Run -HeldOnly -PhysicalMouse -MinimizeAfterHold -TimeoutSeconds 120`。実保持の後、所有Sigmaだけへ[ShowWindowAsync](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-showwindowasync)で[SW_MINIMIZE=6](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-showwindow)を要求する。IsIconicを最大2秒で照合し、native focus=falseへの収束を待ち、window存在を保ったままkeyboard/pointerのreleaseを検査する。待機中に置いた短A tapはfocus境界で破棄されることも検査する。sink、他appへの操作、fakefocus、pointer注入は使わない。OSが次の前面windowを選ぶことは通常の最小化の結果で、試験側から切替先を指定しない。

最小化前後には[GetAsyncKeyState](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getasynckeystate)の最上位bitをread-onlyで記録する。これはphysical左buttonの補助観測で、zeroを確実な解放証明とはしない。focusとcapture喪失が同じ区間なら、button解放の個別message原因を断定しない。最小化後のreleaseまでで終了するmodeで、復帰/rebaseの受入とは別。通常/最小化分岐の定義compileと入力指紋一致は成功、画面実行は操作説明とレモンの開始指示後。

準備中に既存fixtureのRELEASE-ALL packet期待順が逆だと判明した。GUI/Alt pressは37/3Aだが、全解放はphysical usage順でBA/B7。公開APIを使うheadless probeでBA/B7を確認してfixture期待値だけを補正した。production sourceは変更していない。

操作案内は「Sigma中央を左buttonで押したまま待つ。自動最小化で窓が消えたら離す。5秒で消えなければ離してよい。全体最大2分。停止と伝えれば中断」。最小化後に試験が終わり、mainが結果を報告する。

## 18:31の限定採取結果

レモンの開始指示後に`-Run -HeldOnly -TimeoutSeconds 120`を実行した。PID49172/HWND14683848、GUI/Altのnative held=true、REG2=64767($FCFF)、keyboard queue2/events2/resync1を確認した。一方host/raw MOUSEのbuttonはsample0〜400の全11記録で0、pointer FIFOは2から14へ増加した。待機中の実foregroundはSigma、nativeFocus=true、nativeCapture=falseで推移した。keyboard保持は成立しており、mouse保持の不成立で-4822へ停止したと分離できた。全入力指紋一致、own child/window終了。証跡は`build/input-focus-native-1831/`。

参照sourceではmouse messageのwParamからbutton状態を更新し、button無しならcaptureを解放する。[MicrosoftのWM_MOUSEMOVE仕様](https://learn.microsoft.com/en-us/windows/win32/inputdev/wm-mousemove)もwParamでbutton状態を通知する。[Mouse movementの説明](https://learn.microsoft.com/en-us/windows/win32/learnwin32/mouse-movement)には物理的な移動が無い場合のmessage生成も記載される。擬似downと通常mouse messageが混在して保持を外す可能性はあるが、今回の受信WM列は採っていないため解除原因そのものは断定しない。固定binaryと現Sigma sourceの完全な対応も断定しない。

次の比較用に`-Run -HeldOnly -PhysicalMouse -TimeoutSeconds 120`を追加した。このmodeではpointerのPostMessageを一切送らず、人がwindow中央で左buttonを押したままにしてHを採る。keyboardだけ従来と同じ擬似edgeを送る。初期click解放待ちと合成移動stage Aを省き、FN-INITの通常pollで初期FIFOを読み捨てた後に同じ保持条件を検査する。sink生成/窓切替は行わず、成功時も失敗時も閉じる。純粋なfocus喪失受入には数えない。通常modeとphysical branchのheadless compile、入力指紋一致を確認した。native比較の開始はレモンの指示後。

操作案内は「Sigmaの中央を左buttonで押したまま待ち、閉じたら離す。5秒で閉じなければbuttonを離してよい。全体上限2分。停止と伝えれば中断」。自動的なpointer移動や他windowへの入力は行わない。

## 18:19の試験結果と再開手順

原因切り分けの次回採取には`-Run -HeldOnly`を使う。初期click→解放待ち→stage A→保持Hだけを実行し、成功時もその場で閉じる。sinkを生成せず窓を切り替えない。成功markerはINPUT-HELD-NATIVE-PASSであり、focus喪失/復帰の受入とは別。失敗時もHの個別状態を採取する。click後約5秒の見込み（実測前）、初期click待機は最大60秒、全体上限を120秒で実行する。

```powershell
pwsh -NoProfile -File scripts/test-input-focus-native.ps1 -Run -HeldOnly -TimeoutSeconds 120
```

試験概要を説明し、レモンの開始指示を受けて18:19:39に実行した。PID10780/HWND40113394で実foreground取得、初回clickのpress/release、解放の250ms連続安定、stage Aの空入力検査まで成功した。次の保持待機でREG2=$FCFFとhost left-button=1が2秒以内に同時成立せず、-4822で停止した。別窓へ切り替えるstage Lには進んでいない。入力指紋一致、専用child/window終了を確認し、ログを`build/input-focus-native-1819/`へ保存する。保持指示直後の実foregroundはSigma、native focus=true、capture=falseだった。既存ログにはREG2とbuttonの個別値が無く、停止条件のどちらが満たされなかったかは、このログから確定できない。

次回用にHELD-STATEを追加し、約200msごととtimeout時にnative GUI/Alt、REG2、host button/FIFO、keyboard queue/events/resync、raw MOUSEを別々に記録する。controllerも待機中の実foreground/capture変化を約100ms間隔で観測する。初回click解放待ち、残留keyboard/pointerの別診断も追加した。純粋keyboard状態で期待値FCFFが成立すること、診断wordのstack中立性、C#/Forth定義compileと入力指紋一致をheadlessで検証した。これをnative保持検査の成功とは扱わない。

次の画面試験前にmainが目的・窓の変化・利用者操作・所要時間・終了/停止方法を説明し、レモンの開始指示を受ける。最初はSigmaだけを表示する。一度clickしてbuttonを離した後は操作せず待つ。保持検査を通過した後だけ専用sinkを表示し、正常な前面化を試みる。自動切替できなければ対象windowを案内する。処理時間はclick後約10秒の見込みで、完走時間はまだ測定できていない。全体上限は240秒、個別のforeground待機は60秒。終了時に試験窓を閉じmainが結果を報告する。「停止」でmainが所有対象を確認して中断する。

3714、2026-12-23。対象はrunnerが起動する固定Sigmaと、runner自身が生成する専用sinkの2windowだけ。同一Sigma内の第2native windowを作る公開APIがないため、main承認の別PID sinkを使用する。利用者の他appは操作しない。

## 実行前の準備

```powershell
# 既定はheadless compileだけ。windowを開かない。
pwsh -NoProfile -File scripts/test-input-focus-native.ps1

# mainの開始通知後だけ実行する。
pwsh -NoProfile -File scripts/test-input-focus-native.ps1 -Run
```

runnerは`Local\Apple2gsGuiAcceptance`を排他取得し、Sigma PID/class=`SigmaGraphicsWindow`と専用sinkのPID/class=`Apple2gsFocusSinkWindow`を各操作前に照合する。sinkはDefWindowProcを使う専用top-level classで、保持検査後にrunnerのSTA threadへ作り、非activate表示する。生成前後のcapture/focusも観測し、window生成による変化と切替要求を区別する。正常な`SetForegroundWindow`だけでfocusを移す。拒否時には、指定されたSigmaまたは「Apple2gs Focus Sink (test only)」を人がクリックする60秒の待機がある。全体にも有限timeoutがあり、終了時はown Sigmaとsinkだけを片付ける。

キーはown foreground Sigmaへの`WM_KEYDOWN/UP`・`WM_SYSKEYDOWN/UP`、pointerは同windowへの`WM_MOUSEMOVE/LBUTTONDOWN/UP`から入れる。取得側はSigmaのnative callbackと通常の`GS-INPUT-KEYBOARD-POLL`、`GS-INPUT-HOST-POLL`を使う。GLU、CPU、host stateへの直接書込みは行わない。初期化には公開RESET APIを使う。fakeの`WM_SETFOCUS/KILLFOCUS`、SendInput、SetCursorPos、AttachThreadInput、他appへのmessage、Sigma rebuildは使わない。

## 受入項目

1. GUI/Altと左buttonを保持し、ADB Command/Option pressとpointer pressを確認する。
2. Aの短いdown/upをqueueへ置いたまま専用sinkへfocusを移す。focus boundaryの古いtapは破棄する設計で、Command/Optionとbuttonの解放を確認する。
3. Sigmaへ戻り、離れたpointer位置を新baselineとして採り直す。押しっぱなしや復帰時の相対移動を出さない。
4. 復帰後の無入力baselineと短A tapの順序を照合する。mouse移動量と通常click配送のnative受入は3713で続行する。

keyboard eventは最終snapshotだけで捏造せず、pure ADB stateのpacketから読む。pointer eventも公開FIFOから読む。human focus-clickの履歴はscenario開始前に通常pollで消費し、その後pointer baselineを公開RESETで初期化する。今回のmessage経路成功を人の物理キー操作やOS shortcut全体の保証へ広げない。

## 解放原因の扱い

指定Sigma source `D:/home/source/zig/forthz/src/host_window.zig`の照合では、`WM_KILLFOCUS`はphysical key trackerとbuttonを解放する。`WM_CAPTURECHANGED`もbuttonを解放し、window closeも同様に清掃する。現source全体で`WM_MOUSELEAVE` handlerは見つからず、mouseleaveを原因とする断定はしない。

runnerは各focus操作前後のforeground、own native threadのfocus/capture、cursorのclient内外をread-onlyで記録する。Forth側もnative focus/buttonが変わった順を`FOCUS-TRACE`へ記録する。capture喪失がfocusより先に起きた場合、buttonの解放をKILLFOCUS単独の証明としない。両者が同じ観測区間なら個別順序は判定できない。native message hookやruntime改変で因果を作らない。

実foregroundの一致後、Sigma側の非同期focus callbackが反映されるまで最大2秒、`WINDOW-FOCUSED?`の収束を待つ。focusを捏造せず、期限内に収束しなければ停止する。追加後の定義コンパイルと前後指紋比較も成功した。

固定binary SHA256は`46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。現Sigma sourceとそのbinaryの完全な対応を本試験では断定せず、実native観測を優先する。

## 記録

2026-12-23 17:29の実行では、Sigma PID20376/HWND34934980と専用sinkを生成した。正常な前面化後も実foregroundは他windowのままで、60秒待機後に入力送信前で停止した。全入力指紋は一致し、両試験用windowと子processを終了した。focus解放シナリオの結果はまだ得られていない。再開には表示直後に専用Sigmaをクリックできるタイミングを合わせる。`build/input-focus-native/failure.json`に実foreground/nativeFocus/captureの経過を保存した。

`build/input-focus-native/`へcompile-result、実行resultまたはfailure、stdout/stderrを保存する。実行前後に全src、fixture、runner、Sigmaの指紋を比較する。main開始通知まではcompile-onlyを行い、実windowの受入結果は起動後にここへ追記する。
