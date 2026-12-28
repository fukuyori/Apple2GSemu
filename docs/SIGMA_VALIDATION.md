# Sigma実行環境とP0試作

確認日：2026-12-18。tque 3089。実行担当：ロクの調査サブ担当。

## 確認した環境

- Windows 11 Pro、OS version `10.0.26300`、AMD Ryzen 7 7700。
- 実行ファイル：`C:\Program Files\FORTH Sigma\sigma.exe`。
- 標準入力に `BYE` を渡した起動バナー：`FORTH/Sigma 0.15.3 MIT License`。
- 実行ファイルSHA256：`3DB5BC44453C595850889D1D4B12E721B92787A10CE032785CDD4DAD743779EA`。
- 参照ソース：`D:\home\source\zig\forthz`、HEAD `77fd3a73136f2636afa42274c7ceba9cdcc8c4a2`、`VERSION` は `0.15.3`。版表示は一致するが、この版はもう入っていないため、このHEADから作られたかと、ビルド最適化方式は確認できない。Sigmaの公開版を作る`scripts/build-release.ps1`は`-Doptimize=fast`を使う。

実行方法は `sigma <Forthファイル>`。`sigma --help` はファイル名として解釈されるため、本試験では使わない。

## 再実行

リポジトリのルートでPowerShell 7から実行する。

```powershell
pwsh -NoProfile -File scripts/test-p0.ps1
```

`-Sigma` で別の実行ファイルを指定できる。各プロセスの既定タイムアウトは10秒、各TASK-WAITは2秒。出力はJSONで、バイナリ指紋と各試験の終了コード・成功マーカーを含む。タイムアウトはプロセスを停止して失敗にする。参照リポジトリは変更しない。

## 自動検証済み

`tests/p0/capabilities.fs` は `REQUIRE-GRAPHICS`、`REQUIRE-AUDIO`、`REQUIRE-EXTENSION` を読み込み、GFX-INDEXED/GFX-RGB/SHOW、window制御・描画完了、PCMのopen/write/wait/queued/underruns/close、TASK-SNAPSHOT/TASK-WAIT-MANYの語が検索可能であることを確認する。ウィンドウ表示やPCM再生は行わない。

`tests/p0/tasks.fs` は公開契約 `docs/EXTENSION.md` 第7節に従い、TASK-G2へ64 KiBの有限入力を渡す。先頭セルは機械世代、残りのバイトをXOR 85で変換する。

- 同期版とタスク版を、入力42から計算した独立の期待バイト127と比較する。
- submit直後に主VMの入力を99へ変更しても、受け取る結果が元入力に対応することを確認する。
- 世代1の結果を世代2の状態へ適用せず、世代2の結果だけを適用する。
- 成功結果を20回submit/wait/result/releaseで取得する。ロード時のsnapshotは再利用する。
- 終了しない計算へ取消し要求を送り、TASK-CANCELLEDの終端を待ってreleaseする。
- 不正な結果アドレスを返す計算のTASK-FAILEDを確認してreleaseする。
- 全外部task IDとsnapshotをreleaseし、主VMのデータスタックが空で終了することを確認する。releaseが物理終了を保証するとは扱わない。

結果：両ファイルとも終了コード0、`P0-CAPABILITIES-PASS` と `P0-TASKS-PASS` を確認した。

## 計測結果と採用判断

2026-12-18 16:30:54 JSTの試験では、20回分の同期経路が26,092 µs、タスク経路が155,202 µsだった。入力準備は両経路に含め、タスク側は入力コピー、待機、計算、結果コピー、releaseを含む。snapshot取得はロード時の一回だけで計測外。時刻はUTIMEを主VMで読む。これは短い試作の一例であり、統計的な性能保証ではない。

この軽い変換ではタスク経路の方が遅いため、CPUや毎画面の軽い色変換を直ちにタスクへ移さない。主VMが機械状態・時刻・IRQを所有し、同期経路を基準にする。媒体デコードなど別の独立計算を採用するときは、その実負荷と入力応答で改めて比較する。エミュレータの実用速度はまだ測っていない。

## この試作に含まないもの

実ウィンドウ操作、PCM標本の実再生・実聴、混雑/過負荷・全プロファイル上限、TASK-WAIT-MANYの混合イベント、エミュレータ統合、状態復元との連携は、この試作に含まない。窓、音、状態の復元は、その後エミュレータで確かめた([VALIDATION.md](VALIDATION.md))。エミュレータはTASK-の語を使わないので、過負荷とTASK-WAIT-MANYは対象にしない。語の存在確認を、これらの実動作確認とは扱わない。CPU/メモリ実装後には、Release相当と確認できる実行環境でP1の速度測定を行う。
