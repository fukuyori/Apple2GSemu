# ROM初期実行の停止診断

2026-12-18。tque 3175。Monitor/BASIC起動完了とは別の、上限付きheadless実行である。

```powershell
pwsh -NoProfile -File scripts/trace-rom.ps1 -Rom roms/ROM -MaxInstructions 100000 -TraceEntries 32
```

選定したROM01のサイズ・SHA256を検査し、読み取り専用でロードする。ROM・生成コード・ログ・結果JSONはGit登録しない。元ROM、Sigma、src、診断fixtureとrunner、生成コードの実行前後の指紋を照合する。

出力は `build/rom-diagnostic/report.json` と `stdout.log`。停止理由は命令上限、guest/core例外、STP、WAIを区別する。guest例外は診断結果として保存し、runner自体の失敗とは区別する。上限到達やWAIを起動成功とは扱わない。

stateには失敗命令の開始PC、停止時PCとregister、IRQ/NMI/ABORT、cycle/tick、最後に試みたbus addressと方向を記録する。直近最大256件の成功転送にはaddress、byte、read/write、cycle/tick、その時点のPBR/PC、最後にdecodeしたopcodeを残す。失敗転送は成功列へ追加しない。例外時の途中状態やI/O副作用は巻き戻さない。

## 初回結果

ROMの指紋は [ASSET_VALIDATION.md](ASSET_VALIDATION.md) のROM01と一致。22命令を完了し、`FF:9F88` からの命令が `00:C015` のreadで `GS-UNMAPPED (-4502)` となった。CPUはnativeへ移行済み。89 logical cycles、1150 ticksの時点で停止し、IRQ/NMI/ABORTはすべて0だった。

C015はINTCXROMのbit7にfloating-busの下位7bitを合わせるstatus read。MMUの選択処理は実装済みだが、表示側のfloating-bus providerがまだ未接続のため、strict診断が停止した。値0を返して先へ進めた結果ではない。次はP2表示・走査位置とfloating busの実装へ進む。

## 診断器の検証

`scripts/test-rom-diagnostic.ps1` で26検査成功。合成RAMプログラムを使い、命令上限、STP、WAI、bus例外、リングの周回、失敗命令開始PCと未実装I/Oのaddress/方向を独立に確認した。ROM実行結果の再現は上のコマンドで行う。
