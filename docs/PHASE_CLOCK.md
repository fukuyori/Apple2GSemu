# 位相・周期伸長・refreshの注入モデル

2026-12-18。tque 3147。`src/phase-clock.fs` は純粋な時刻計算モジュールであり、現在の `src/timing.fs` や `src/memory.fs` へは未結合。

## APIと設定

`GS` vocabularyでロードする。`GS-PHASE-END ( now class -- endTick )` は整数時刻を受け取り、転送完了時刻を返す。CPU論理cycle数・`GS-TICKS`・入力パラメータを変更しない。

| class | 処理 |
| --- | --- |
| 0 | fast/internal/ROM。要求時刻からFASTだけ進め、refresh待ちは加えない |
| 1 | slow。EPOCHからの周期位相へ合わせる |
| 2 | I/O slow。class 1と同じ注入モデル |
| 3 | fast RAM。refresh占有区間との重なりを避ける |

設定変数は `GS-PH-FAST`、`GS-PH-SLOW`、`GS-PH-LINE-CYCLES`、`GS-PH-STRETCH`、`GS-PH-EPOCH`、`GS-PH-REFRESH-PERIOD`、`GS-PH-REFRESH-START`、`GS-PH-REFRESH-LENGTH`。FAST/SLOW/LINE-CYCLESは正値、STRETCH/EPOCHは非負。実機定数の既定プロファイルはなく、未設定のまま呼び出すとエラーになる。以下の値はすべて試験用。

入力値・積・和・最終結果は0〜2^62−1へ制限する。負値、class範囲外、epochより前の要求、乗算/加算overflowは `GS-PH-BAD`（-4520）をthrowする。計算は主VMで使い、CATCH等による異常処理は呼出側が行う。

## slowの契約

EPOCHを最初の周期の開始とし、SLOWをS、LINE-CYCLESをK、STRETCHをXとする。一列は `S*K+X` tick。K個の周期のうち最後だけS+X tick、それ以外はS tick。要求時刻が周期開始境界にちょうど一致すれば同境界から開始し、周期内なら次の開始境界まで待つ。

S=28、K=65、X=4、EPOCH=0なら一列は1824 tick。

- now=0 → end=28、now=5 → start=28/end=56。
- end=56から続けて要求するとstart=56/end=84。
- 最後の周期はstart=1792/end=1824。
- now=1793は最後の周期の途中なので、次列のstart=1824/end=1852。

列数・列内位置を整数除算で求めるため、長時間進んでも一列ずつ走査するループは使わない。開始点はEPOCHを基準とし、now自体を大きな浮動小数へ変換しない。

## fast RAMのrefresh

REFRESH-PERIODをP、STARTをR、LENGTHをLとすると、占有区間は各周期の `[EPOCH+n*P+R, EPOCH+n*P+R+L)`。転送区間も半開区間として、占有開始の直前で終わる転送は許可する。重なれば開始をrefresh末尾へ移し、その後FAST tickで完了する。

P=100、R=40、L=10、FAST=10、EPOCH=0ならnow=35はend=60、now=30はend=40、now=40/49/50はいずれもend=60。class 0のROM/internalならnow=35はend=45。

設定は0≤R<P、0≤L<P、R+L≤Pを満たす必要がある。占有区間が周期境界を跨ぐ表現は本APIでは受け付けない。P=0ならR=L=0としてrefreshを無効にする。L=0も待ちなし。class 3ではFAST≤P−Lを要求し、連続する空き区間へ収まらない転送は無限再試行せずエラーにする。これらの条件の下では、衝突による移動は最大1回の算式で決まる。

## 独立試験と実行結果

```powershell
pwsh -NoProfile -File scripts/test-phase-clock.ps1 -Sigma .\build\sigma-release\bin\sigma.exe
```

最適化済みSigmaのSHA256は `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。2026-12-18に終了コード0、`34 PHASE-CLOCK-PASS` を確認した。各プロセスの既定期限は15秒。

`tests/phase-clock.fs` は上の独立数値例、epoch移動、refresh無効、負値・不正class・ゼロ周期・refresh範囲外・slotなし・overflowを検査する。S=3、K=4、X=2の試験では100,000回の連続slow転送の完了値350,000 tickを独立の周期数から確認し、50,000回ずつ分割しても同じ値になることを確認する。GS-CYCLES=123、GS-TICKS=456の番兵値が変わらないことと、主VMの空スタックも検査する。

## 適用範囲

Apple IIgsの実際の周期・refresh占有・基準epochを同定した実測モデルではない。機種資料から物理profileの根拠が揃うまでは選択しない。CPU命令内の内部cycle配置、DMA/arbitration、VDA/VPA、I/O副作用の正確な位相はこのAPIだけでは再現できない。現在のtiming/busへの結合とその回帰試験は後続作業である。
