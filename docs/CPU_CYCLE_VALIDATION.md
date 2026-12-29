# CPUバス時刻の独立比較

2026-12-18。tque 3163。対象はCPU内部cycle配置と有効なbus転送の位置。ROM・OS起動の検証ではない。

## 外部ベクトルの意味と利用条件

[SingleStepTests/65816の固定revision README](https://github.com/SingleStepTests/65816/blob/307c63f5673c8c6b861c52f71ddb89212a227480/README.md) を確認した。revisionは `307c63f5673c8c6b861c52f71ddb89212a227480`。MITライセンス（Thomas Harte et al）の本文も取得・確認し、元JSON、ライセンス、生成Forth、manifestとログはGit除外の `build/` にのみ置く。

cycle列は `[address, value, outputs]`。outputsの各位置はVDA、VPA、VPB、RWB、E、M/XのM、M/XのX、MLB。先頭3文字がすべて `-` のcycleでは、参照試験環境はRAMを有効にしない。read値にはnullが入り得る。RWBのwrite表示だけでは有効メモリ転送とは判断しない。

本比較はVDA/VPA/VPBのどれかがactiveなcycleを有効転送として抽出する。元のcycle位置は削らず、JSONのindex 0を論理cycle 1へ対応させる。invalid cycleを含む列全体の長さは命令の総cycle数として照合する。VDAとVPAの違い、VPB/MLB/MXの実出力は現CPUのAPIから観測できないため、それらのpin値全体が一致したという意味ではない。

## trace API

`GS-BUS-TRACE-XT` は既定0。非0なら次のcallbackを呼ぶ。

```forth
( addr24 value writing? logicalCycle machineTick -- )
```

`GS-BUS-C@` はGS-TICKと値取得の後、`GS-BUS-C!` はGS-TICKと書込み副作用の後に通知する。valueは実際に転送したbyte、writing?はFALSE=read、TRUE=write。ROM保護で無視されたwriteも、試行された値を持つwriteとして記録する。I/O handlerがthrowした場合や未map領域でthrowした場合は成功転送の通知を行わない。PEEK/POKEは記録しない。

callbackは診断用であり、スタック効果を守って戻る観測処理を渡す。callback自体のthrowは伝播し、その時点で完了したread/write副作用を巻き戻さない。GS-BUS-CLEAR/RESETはcallbackを解除する。時計の選択はcallbackを解除しない。通常はtraceをoffにして使う。

`tests/cpu/cycle-vectors/trace.fs` は28検査で、off時の動作、byteと方向・cycle/tick、PEEK/POKE非記録、ROMの無視write、I/O副作用後の通知、I/O/未mapの例外、callback例外時の非rollback、reset時の解除、空スタックを確認した。

## 比較手順

```powershell
pwsh -NoProfile -File scripts/test-cpu-cycles.ps1
```

既定は20ファイルの先頭各20件、計400件。`-SamplesPerFile` と `-Files` で小さい集合を選べる。配列はPowerShellから直接呼び出す（例：`./scripts/test-cpu-cycles.ps1 -Files @('06.n.json','04.n.json','14.n.json')`）。通常の失敗は終了コードを失敗にし、調査用 `-AllowMismatch` では不一致を報告して継続できる。診断28検査は先に別プロセスで実行する。各プロセスに期限を設ける。

既存6ファイルのcacheがあれば `build/cpu-external/manifest.json` の固定revisionとSHA256を検査する。cacheがない場合や追加14ファイルは同revisionから取得して `build/cpu-cycles/` に保持し、取得内容のSHA256と件数を報告へ残す。追加cacheは初回の指紋を保存し、後の再実行でも指紋が変わっていないことを検査する。巨大な全命令集合を取得せず、選択したファイルだけを使用する。

全ケースでA/X/Y/S/D/DBR/PBR/PC/P/E、指定RAM、総logical cycle数を比較する。さらにcallbackの件数、各有効転送のaddress/value/read-write/論理cycle位置を比較する。抽象時計を使うためmachineTickも同じ期待cycle位置と比較する。物理refresh込みの時刻を外部JSONから合成しない。

emulationのS高byteなど物理的に強制される状態には実行前のCPU-NORMALIZEを適用する。既存外部状態試験と同じ方針で、JSONの期待結果・cycle列やRAMデータは修正しない。

### 全命令の比較

```powershell
pwsh -NoProfile -File scripts/test-cpu-vectors.ps1
```

256命令×2モードの全512ファイルから先頭20例ずつ、計10,240例を比べる。236,265回の読み書きがすべて一致した(2026-12-27)。初回だけ同じrevisionから先頭部分を取得し(約14 MB)、`build/cpu-vectors/`に置く。取得した内容はSHA256で固定し、リポジトリには入れない。

試験データと数え方が違う3命令は、スクリプトの中で期待値を明示して変えている。WDMは予約の2 byte目を読むこと、WAIとSTPは停止後の1周期を数えないこと。無効な周期の端子の値と、高速版のCPUは対象にしていない。高速版は`scripts/test.py cpu-fast`が標準版との一致を確かめる。

## 調査経過

最初の6ファイル120件では、69.n/e9.nの40件は有効転送位置まで一致し、b2.e/b2.n/22.e/fc.eの80件は総cycleと状態は一致したが有効転送位置に458項目の差があった。例：b2.eの最初のケースはopcode=1、operand=2、invalid=3、DP pointer low=4/high=5、data=6が期待値で、初期CPUのpointer/data転送は1cycle早かった。

CPU担当がdirect-page追加cycle、JSL、indexed JSRの内部idle位置を修正後、同じ120件はすべて一致した。期待ベクトルの変更で差を消したものではない。

追加11ファイルで340件へ広げた初回は320件が一致し、06.eの20件でnew writeが1cycle早い差だけが残った。06.e先頭のmodify区間はRWBがwriteでもoutputsは `---wemxl` である。参照環境ではinvalidのため、旧値を有効なRAM writeとして追加する根拠には使わず、new writeの前に必要なidle位置をCPU担当が確認する。I/O回路での物理的なdecode副作用まで、このRAM試験だけから断定しない。

## ファイル範囲

元の6件は69.n、e9.n、b2.e、b2.n、22.e、fc.e。追加はBD.n、9D.n、B5.e、B3.n、06.e、48.n、68.n、20.e、40.n、D4.e、62.n。read/storeのindex、stack-relative、RMW、push/pull、JSR/RTI、PEI/PERに対象を広げる。さらに変更したnative RMW・TSB/TRBの独立確認として06.n、04.n、14.nを加える。

機種I/Oの全副作用、割り込み中の全cycle、全256opcode・全mode・全境界のbus列を検証したものではない。最終結果と各入力指紋・case名・case番号は `build/cpu-cycles/report.json`、差分詳細は `stdout.log`、生成プログラムは `vectors.fs` に保存する。

## 最終検証結果

CPU担当がRMWの有効write直前のidleを配置した後、同じ固定17ファイル・先頭各20件を再実行し、340件でfailedCases=0、mismatches=0を確認した。6件・11件のいずれの段階でも期待cycle列やRAMデータを変更していない。

同時にtrace専用28検査、既存bus35検査、CPU semantics 4,211検査、算術1,168,576検査、CPU最適化同値1,310,767検査が成功した。使用した最適化済みSigmaのSHA256は `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。

さらにnative RMW・TSB/TRBの3ファイル60件を加え、メインで既定20ファイル400件を再実行した。failedCases=0、mismatches=0。実行前後の全src指紋・Sigma指紋・生成Forth指紋も一致した。

報告JSONへ実行時刻とsrc下の各Forthソースの指紋も保存している。診断容量は1命令あたり64有効転送に制限し、超える外部ケースは生成時に拒否する。現20ファイルの400件はこの範囲内。巨大なMVN/MVP等の連続転送の網羅試験ではない。

trace offで互換時計を結合し、warmupを除く各5試行を直列測定した。中央値はRAM NOP 4.796M、ROM NOP 4.828M、RAM算術・分岐3.528M logical cycles/s。各負荷の最小値は4.779M、4.734M、3.394Mで、固定280万基準を維持した。今回の精度改善後の算術中央値は直前版3.636Mから低下している。ROM/OSを含む統合等速の結果ではない。記録は `build/3150-cycle-placement-performance.json`。
