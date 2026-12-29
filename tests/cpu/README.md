# CPU検証の範囲

`semantics.fs` の期待値はWDC W65C816S datasheet（2024-03-13）の状態・アドレッシング・命令表から手作業で設定した。本体から期待値を生成せず、外部エミュレータのコードや試験データも移植していない。

代表群は8/16bitロード、A上位byte保持、M/X切替、XCE、binary/decimal演算、stack、long/bank/PC境界、emulation direct indirectのpage wrap、分岐、BRK/COP/IRQ/NMI、WAI/STP、MVN/MVP。選択した命令ではサイクル数も検査する。

別に全256 opcodeをemulationとnativeのM/X全4組で実行し、正のCPUサイクル、PC範囲、Forthデータスタックの保持、emulationのM/X維持を検査するsmoke試験がある。これは全命令・全モードの意味論や全バスサイクルの正確さを保証する試験ではない。未対応の命令・モードの詳細試験は追加が必要。ABORTの命令途中での再試行は検証範囲外。

`arithmetic.fs` は8bit ADC/SBCの全A/B/carry組と、有効なBCD00〜99の全A/B/carry組を検査する。BCD期待値は整数の十進加減算から作り、本体のnibble補正処理を流用しない。binaryは結果・carry・overflow・N/Z、decimalは結果・carry・N/Zを確認する。無効なBCDの桁と16bitは、下の`scripts/test-cpu-decimal.ps1`で公開の試験データと比べる。16bitの全組合せは数が多く、対象にしていない。

実行はPowerShell 7で `./scripts/test-cpu.ps1`。標準出力・標準エラーは `build/cpu-tests/` に保存する。終了コード・PASS marker・stderr・timeoutをすべて確認する。

## 独立した外部ベクトル

`./tests/cpu/external.ps1` は [SingleStepTests/65816](https://github.com/SingleStepTests/65816) のMITライセンス（Thomas Harte et al）を確認したうえで、固定revision `307c63f5673c8c6b861c52f71ddb89212a227480` の6ファイル（69.n、e9.n、b2.e、b2.n、22.e、fc.e）から各20件を実行する。外部ベクトル・ライセンス・取得manifest・生成Forth・ログはGit除外された `build/cpu-external/` に置き、配布しない。再実行にはGitHubへのアクセスが必要。

`scripts/test-cpu-decimal.ps1`は、同じ固定revisionの`69.e`、`69.n`、`e9.e`、`e9.n`(即値のADCとSBC)の全40,000例を比べる。うち十進は19,970例、その中で16bitは5,022例、無効な桁を含むものは17,450例。A、P、PCがすべて一致した(2026-12-29、#4166)。データは`build/cpu-vectors/full`に取得し、SHA256で固定する。

`external.ps1`では、全レジスターと指定されたメモリを照合し、計120件で一致した。sampleには16bit ADC/SBCと無効BCD桁のケースも含むが、その全組合せを網羅した結果ではない。emulationのS高byteなど物理的に強制されるビットは実行前にCPU-NORMALIZEを適用する。外部の期待値は変更しない。命令の全バス時系列とサイクル配列はこの試験では比較しない。
