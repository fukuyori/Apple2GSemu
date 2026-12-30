# P1 CPU・時計の速度改善

2026-12-18、tque 3151と3157〜3160。レモンの「1」（高速化先行）を受けて実施した。基準値280万logical cycles/sは変更していない。

## 調査と変更

基準コミットは `42ef93c`。Git管理ファイルだけを `tmp/3151-baseline-42ef93c` へ展開し、ROM・媒体を使わず比較した。時刻・演算の計装版は別の `tmp/3151-diagnostic` に置き、採否を決める速度測定には使用しない。

呼出し回数の診断で、NOP 100万命令はM幅判定400万回・X幅判定300万回、算術40万命令はM幅判定260万回・X幅判定120万回だった。算術ではtickを150万回呼び、そのうち20万回は追加サイクル0だった。これは回数の計測であり、計装版の実時間を改善率には使わない。

- CPU-PREPAREはE/Pを毎回読み、emulationでは固定8bit幅とRTI補正だけを処理する。nativeではM/X別に条件をまとめる。raw状態書込みを見落とすキャッシュは導入していない。
- STEP末尾の正規化は省略せず、同じE/P判定を直接行う語へ変更した。既存の公開CPU-NORMALIZEは維持する。
- 互換時計はn=0/n=1を汎用locals・ループへ入る前に処理する。batch経路、refresh要求、slow境界、n=0での要求不消費を維持する。GS-TICK自体のcustom hook・同時刻イベント・例外処理は省略しない。

診断の500,000回実行ではprepare/E1中央値132433→20292 µs、native16は130385→35727 µs。時計の200,000回ではRAM計算単独12344→8808 µs、GS-TICK込みRAM20655→17904 µsだった。短い診断値であり、CPU全体の改善率とは区別する。

## 採否を決めた測定

Zig 0.17.1の最適化済みSigma、SHA256 `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`、Windows 10.0.26300、Ryzen 7 7700。各版でウォームアップ1プロセスを除外し5試行。起動・初期化・結果検査をUTIME計測区間から除外した。他担当の診断・検証は止め、主担当が直列に実行した。

時計だけ改善、CPUだけ改善、両方改善、旧版再測定を順に測った。最初の旧版算術中央値は2.743M、最後の旧版再測定は2.738Mだった。次表は最後の旧版再測定と同じfixture・論理cycles・tick数で比較する。

| 負荷 | 旧版中央値 M cycles/s | 時計のみ | CPUのみ | 両方 | 両方の最小 | 旧版に対する改善 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| RAM NOP | 2.906 | 3.020 | 4.592 | 4.846 | 4.761 | 66.8% |
| ROM NOP | 2.994 | 3.034 | 4.702 | 4.913 | 4.888 | 64.1% |
| RAM算術・分岐 | 2.738 | 2.834 | 3.440 | 3.636 | 3.630 | 32.8% |

3負荷すべての5試行で固定280万基準を通過した。仮想時間比の中央値はRAM NOP 1.692、ROM NOP 1.716、算術1.395。これは互換モデルでのCPU単体値であり、実機・OS・映像・音声を含む等速動作の確認ではない。

emulation負荷だけへの最適化になっていないことも確認した。native M=X=0で16bit INC dp / LDA dp / EOR immediate / BRAを100,000周、40万命令・170万cycles実行する追加fixtureを用意し、旧版/改善版を交互に測った。各版ウォームアップ1回除外・5試行の中央値は3.157M→3.953M（25.2%改善）、改善版最小3.914M。PC・16bitメモリ・A・E/M/X・cycles・空スタックを検査した。

生データはGit除外の `build/3151-{baseline,baseline-repeat,clock-only,cpu-only,combined}-performance.json`、比較一覧は `build/3151-optimization-variants.json`、native16は `build/3151-native16-performance.json`。各性能報告にsource/binary指紋を含む。snapshot内のGit照会は親リポジトリのHEAD/statusを返すため、基準版の同定にはarchive元42ef93cと各source指紋を使う。

## 検証結果

- 代表CPU状態4211、独立算術1168576、外部固定sample120件が成功。
- 全512 flags × Eの2状態 × Pの256値を旧PREPAREと比較し、公開decode値5項目を含む1310767検査が成功。
- 時計の時刻・refresh番号、custom hook、n=0イベント、例外・再入制約を含む262965検査が成功。既存互換時計52、バス35、純粋位相34、P0試作も成功。
- 旧版と改善版を別プロセスで実行し、36592行のCPU状態・公開decode値・時刻・イベント・例外等が一致した。最終16 MiB RAMの2種類の指紋も一致。指紋には衝突の可能性があり、全中間メモリを完全比較した結果ではない。

比較対象にはbaselineから残る制限も含む。全バス内部配置・転送tick内の副作用順・命令途中ABORT・ROM01実機位相は未検証または未実装であり、この速度改善で解消したとは扱わない。

## 再実行

```powershell
scripts/test.py cpu
scripts/test.py compat-clock
./scripts/measure-compat-cpu.ps1
```

旧版との比較に使った`scripts/test-optimization.ps1`と`tests/optimization/`は、役目を終えたので2026-12-30に削除した(#4300)。`120eec6`までの履歴に残る。今のCPUと時計は、`python3 scripts/test.py cpu cpu-fast cpu-vectors compat-clock`で確かめる。

次は、当時の比較をやり直す時の手順。独立比較には基準snapshotと速度改善直後のsnapshotが必要。後続のcycle配置修正とは分けて3151を再現する。新規checkoutでは、Git管理ファイルだけを展開する。

```powershell
New-Item -ItemType Directory -Force tmp
git archive --format=zip --output=tmp/3151-baseline-42ef93c.zip 42ef93c
Expand-Archive tmp/3151-baseline-42ef93c.zip tmp/3151-baseline-42ef93c
git archive --format=zip --output=tmp/3150-baseline-ec315b3.zip ec315b3
Expand-Archive tmp/3150-baseline-ec315b3.zip tmp/3150-baseline-ec315b3
```

CPU/時計単独比較は、このsnapshotを別ディレクトリへ展開し、CPUだけなら `src/cpu/cpu.fs`、時計だけなら `src/compat-clock.fs` を改善版に置き換える。それぞれのsnapshot内の `scripts/measure-compat-cpu.ps1` へ同じSigma実行ファイルの絶対パスを指定する。ルート相対のINCLUDEが各版のsourceを読むことを確認する。
