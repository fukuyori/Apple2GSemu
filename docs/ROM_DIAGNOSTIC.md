# ROM初期実行の停止診断

2026-12-18、2026-12-23追記。tque 3175／3182。Monitor/BASIC起動完了とは別の、上限付きheadless実行である。

```powershell
pwsh -NoProfile -File scripts/trace-rom.ps1 -Rom roms/ROM -Video -MaxInstructions 100000 -TraceEntries 32
```

選定したROM01のサイズ・SHA256を検査し、読み取り専用でロードする。SCCは機体の明示接続APIで初期化し、IRQをsourceごとにOR集約する。`-Video` はlegacy走査・floating busを接続し、windowは作成しない。省略時はvideo未接続。ROM・生成コード・ログ・結果JSONはGit登録しない。元ROM、Sigma、src、診断fixtureとrunner、生成コードの実行前後の指紋を照合する。

出力は `build/rom-diagnostic/report.json` と `stdout.log`。停止理由は命令上限、guest/core例外、STP、WAIを区別する。guest例外は診断結果として保存し、runner自体の失敗とは区別する。上限到達やWAIを起動成功とは扱わない。

stateには失敗命令の開始PC、停止時PCとregister、IRQ/NMI/ABORT、cycle/tick、最後に試みたbus addressと方向を記録する。直近最大256件の成功転送にはaddress、byte、read/write、cycle/tick、その時点のPBR/PC、最後にdecodeしたopcodeを残す。失敗転送は成功列へ追加しない。例外時の途中状態やI/O副作用は巻き戻さない。

## 初回結果

ROMの指紋は [ASSET_VALIDATION.md](ASSET_VALIDATION.md) のROM01と一致。22命令を完了し、`FF:9F88` からの命令が `00:C015` のreadで `GS-UNMAPPED (-4502)` となった。CPUはnativeへ移行済み。89 logical cycles、1150 ticksの時点で停止し、IRQ/NMI/ABORTはすべて0だった。

この時点ではC015の下位7bitをIIe由来のfloating busから得ていた。その後、Hardware Reference第2版p74でIIgs statusの下位7bitは0と確認し、このMMU処理と独立期待値を訂正した。初回停止を「実機仕様としてfloating bus接続が必要」と説明した点も訂正する。

## status訂正後の再実行

最新コードと `-Video` で再実行し、42命令を完了後、`FF:B697` から `00:C039` へのwriteが未接続SCCで `GS-UNMAPPED (-4502)` となった。156 logical cycles、1530 ticks。Aは十進11（0B）、IRQ/NMI/ABORTは0。C015は通過している。

これは2026-12-18時点の結果。SCC接続後の現在の停止点は次節に記録する。

## SCC接続後の再実行（2026-12-23）

Zilogマニュアル複製との照合に基づき、SCCのreset mask、ACKでのIP保持、software-IACK A/B strictを修正した。core loaderへ登録し、MMU reset後の`GS-MACHINE-DEVICES-RESET`と、CPU power-on後の`GS-MACHINE-IRQ-SYNC`でROMへ明示接続した。

上のコマンドで**159命令完了**。失敗命令開始は`FF:B66A`、`E1:C033`へのwriteで`GS-UNMAPPED (-4502)`。A=十進184（B8）、570 logical cycles、4392 ticks、IRQ/NMI/ABORT=0。C033はRTCデータレジスターで、SCCのC038/C039 control初期化を通過した。RTCは次の実装対象であり、Monitor/BASIC・OS起動には至っていない。

reportには`sccAttached=true`と初期端子policyも記録する。A CTS/DCD asserted・B unassertedは指定MAME IIgs参照モデルに合わせた互換方針であり、実機の無接続pin値の測定結果ではない。実行前後のsource・ROM・Sigma・runner・生成コードの指紋は一致した。Sigma SHA256は`46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。

## 診断器の検証

`scripts/test-rom-diagnostic.ps1` で26検査成功。合成RAMプログラムを使い、命令上限、STP、WAI、bus例外、リングの周回、失敗命令開始PCと未実装I/Oのaddress/方向を独立に確認した。ROM実行結果の再現は上のコマンドで行う。
