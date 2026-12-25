# 同じ時刻・順序を保つイベント検索の高速化

2026-12-24、3823〜3825。3799の操作遅延調査から、全64枠を毎回走査するNEXTを、active slot索引で検索する実装へ変更した。guest clock、device処理、IRQ、命令数を省略していない。

## 動作の維持

公開64slot配列とslot番号は維持する。ATは最小の空slotを割り当て、CANCEL・dispatch・CLEARが密なactive索引とslot→positionを同期する。取消とdispatchでは末尾との入替えで索引を除去する。

NEXTは時刻、次にslot番号で比較する。同tickへcallbackが再登録した場合も、低いslotが先になる。callbackを実行する前にslotを解放し、同じslotを再利用できる。公開TIMESは取消・CLEAR・dispatchで消さない。

`GS-NEXT-EVENT`は従来と同じ位置だけで更新し、CANCEL後やcallback例外後に古い値を残す契約を維持する。GS-NEVER以上も登録・占有できるが、NEXTでは選ばない。例外後のticks/cycles/残eventや再入拒否も維持する。

疎な場合の走査はactive数に限定する。単体測定では24枠付近で差が小さくなり、32/64枠では密索引だけの版が遅くなったため、24枠以上は従来の全走査へ切り替える。wrapperと各走査のlocals frameを分け、密な場合に不要なframeを作らない。

既存のsrc/testsで配列への直接書込みはtiming.fs内だけだった。device側の所有XT・deadlineの読取りは従来どおり可能。登録・取消にはAT/CANCEL等を用い、raw配列を直接変更して索引と不整合にしない。

## 独立検証と実ROM比較

`tests/timing-index.fs` は別名の全64slot走査モデルを参照し、各操作後の公開状態・callback順を比較する。固定期待値の境界群と3seed×2000操作を含み、同tick再登録、満杯、GS-NEVER、clock hook、取消・CLEAR、例外とstale NEXTを照合する。5,118,797検査が成功した。

```powershell
pwsh -NoProfile -File scripts/test-timing-index.ps1
Get-Help ./scripts/test-timing-index.ps1 -Full
```

実ROM/実MCU、同じHDD・SystemTools2・PRAM、固定RTC、Wait0、同じ3200万命令のheadless比較は、基準444.155秒、候補389.724秒。呼出し全体の単発比較であり、統計的な性能保証や実画面の操作感へ転用しない。

CPU/MCU/MMU/IRQ/DOC/IWM/storage/video状態、fast RAM＋slow RAM＋MCU RAM/port/timer等の連結出力、最終raw画像、PRAM、3.5出力、HDD出力、event slot/deadlineが一致した。source採用前に原本ソースの指紋を再照合し、旧timing.fsをread-onlyの私有backupへ保存した。

証跡は `build/perf-3823-8cf1dce1d3d44a45be7e84fd9021d57b/full-state-comparison.json`、`full-baseline.json`、`full-event-candidate.json`。採用SHA256は `750B9D2CCB02336F08179B93EC2D8E772DE37B01093DFE50AD43FEF64329EC04`、backupは `build/timing-adoption-04a7edd70bcb454ebdb895d8c88ae4a1/`。

採用後の19本の直列回帰は `build/timing-regression-3a8d546e05484c6bb20dcae3454bcc3b/summary.json`。時刻・割込み・MCU・DOC・IWM・player・3.5媒体と、windowなしの保存再開を検証した。SIGMAは既存binaryのままで、全試験processの終了と入力指紋一致を記録している。

## 採用しなかったDOC試作

3828/3829では、停止中free-run oscillatorの共通経路を同じ状態更新へ短縮する案を私有コピーで試した。原本をoracleとする185808ケース・5759555検査は成功したが、起動初期900000命令区間の単発比較は7.950→7.786秒にとどまり、十分な速度効果を示せなかった。DOCの本体変更は見送る。private試作と証跡 `build/doc-fast-3829-tests/run-713fbb584da14d21b849bc05177aaac7/` は保持する。

## 操作応答の継続項目

このイベント検索の短縮を、3799の操作困難が解消した証拠にはしない。mouse FIFO滞留と送信停滞は別に扱う。[入力方針の判断案](MOUSE_RESPONSE_PLAN.md)をレモンに確認してから次の実装へ進む。原本媒体は変更せず、旧実画面contextは証跡として保持する。
