# CPU検証の範囲

`semantics.fs` の期待値はWDC W65C816S datasheet（2024-03-13）の状態・アドレッシング・命令表から手作業で設定した。本体から期待値を生成せず、外部エミュレータのコードや試験データも移植していない。

代表群は8/16bitロード、A上位byte保持、M/X切替、XCE、binary/decimal演算、stack、long/bank/PC境界、emulation direct indirectのpage wrap、分岐、BRK/COP/IRQ/NMI、WAI/STP、MVN/MVP。選択した命令ではサイクル数も検査する。

別に全256 opcodeをemulationとnativeのM/X全4組で実行し、正のCPUサイクル、PC範囲、Forthデータスタックの保持、emulationのM/X維持を検査するsmoke試験がある。これは全命令・全モードの意味論や全バスサイクルの正確さを保証する試験ではない。未対応の命令・モードの詳細試験は追加が必要。ABORTの命令途中での再試行は検証範囲外。

`arithmetic.fs` は8bit ADC/SBCの全A/B/carry組と、有効なBCD00〜99の全A/B/carry組を検査する。BCD期待値は整数の十進加減算から作り、本体のnibble補正処理を流用しない。binaryは結果・carry・overflow・N/Z、decimalは結果・carry・N/Zを確認する。無効なBCDの桁と16bitは、下の`scripts/test.py cpu-decimal`で公開の試験データと比べる。16bitの全組合せは数が多く、対象にしていない。

実行は`python3 scripts/test.py cpu`。標準出力・標準エラーは`build/test/cpu/`に保存する。終了コード・PASS marker・stderr・timeoutをすべて確認する。

## 独立した外部ベクトル

`python3 scripts/test.py cpu-vectors`は、[SingleStepTests/65816](https://github.com/SingleStepTests/65816)(MIT、Thomas Harte et al)の固定revision `307c63f5673c8c6b861c52f71ddb89212a227480` から、256命令×2モードの全512ファイルの先頭20例ずつ、計10,240例を比べる。全レジスター、指定されたメモリ、総cycle数、有効な転送の位置を照合する。データはGit対象外の`build/cpu-vectors/data`に置き、配布しない。初回だけGitHubへの接続が要る。詳細は[CPU_CYCLE_VALIDATION.md](../../docs/CPU_CYCLE_VALIDATION.md)。

`python3 scripts/test.py cpu-decimal`は、同じ固定revisionの`69.e`、`69.n`、`e9.e`、`e9.n`(即値のADCとSBC)の全40,000例を比べる。うち十進は19,970例、その中で16bitは5,022例、無効な桁を含むものは17,450例。A、P、PCがすべて一致した(2026-12-29、#4166)。データは`build/cpu-vectors/full`に取得し、SHA256で固定する。

emulationのS高byteなど物理的に強制されるビットは、実行前にCPU-NORMALIZEを適用する。以前の`external.ps1`の120例は`cpu-vectors`にすべて含まれるので、2026-12-30に削除した(#4300)。
