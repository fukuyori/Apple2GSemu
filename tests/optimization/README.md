# 最適化前後の独立比較

PowerShell 7から `./scripts/test-optimization.ps1` を実行する。既定のbaselineは `tmp/3151-baseline-42ef93c`。baselineディレクトリへは書き込まず、同じForth fixtureの絶対パスを別々のWorkingDirectoryから読み込む。

`-Candidate` で比較対象のcheckoutも指定できる。3150のように仕様根拠に従ってアクセス時刻を修正した後は、42ef93cとの時計一致を合格条件にしない。このツールは相違をそのまま報告する。3151の速度改善を再確認する場合は、`ec315b3` のsnapshotを比較対象にする（例：`-Candidate tmp/3150-baseline-ec315b3`）。現在のCPUのcycle位置は独立cycleベクトルとの比較で検証し、古い時計列へ合わせない。

対象はCPUの全レジスター・flags・モード・GS-OP-*観測値、EA周辺・stack書込み周辺・block move先周辺、論理cycles・ticks・refresh counter、イベント発火順と時刻、データスタック、例外コード。加えて実行後16MiBのRAM全体をFNV32と位置加重32で指紋化する。指紋には衝突の可能性があり、全RAMの全中間状態をbyte単位で比較した試験ではない。

emulationとnative M/X全4組の256 opcode、IRQ/NMI/ABORT、開始位相0〜1199・class 0〜3・n=0/1/2/7/31、乱数tick列、同時イベント・callbackからの追加・取消・callback例外・再入禁止を比較する。ROMや媒体を使用せず、16MiBテストRAMを使う。最初にページ分類を行い、その後のclock試験は時刻とrefresh状態だけを初期化して、不要なページ再分類を避ける。

同じ観測結果であることは、baselineに存在する未実装・不具合が解消したことや、実機の電気的精度を証明しない。CPUの独立期待値・外部vectorとの照合は別の試験を使う。

stdout/stderrと指紋は `build/optimization-equivalence/` に保存する。source・バイナリ・fixtureの測定前後不変、終了コード・marker・stderr・timeoutを検査する。性能測定とは別に直列で実行する。
