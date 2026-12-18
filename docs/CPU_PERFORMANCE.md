# CPU論理サイクル速度の測定

メイン再実行（2026-12-18 16:45 JST）：NOP中央値3,461,843、RAM算術・分岐中央値3,232,440論理cycle/秒。各5試行とも280万を上回った。再実行の結果は `build/cpu-performance-main.json` に保存した。同じCPUソース指紋・同じ最適化済みSigmaを使い、後述の測定条件を変更していない。

tque 3141。2026-12-18。CPU実装・独立試験の完了後、最適化済みSigmaで測定した。下記のCPU単体条件は論理cycle速度の下限を満たした。

## 再実行

```powershell
pwsh -NoProfile -File scripts/measure-cpu.ps1
```

既定は `build/sigma-release/bin/sigma.exe`。`scripts/build-sigma-test.ps1` で作った最適化済みバイナリを使う。`-Sigma` で変更できる。1プロセスをウォームアップとして除外し、続く5プロセスの測定値・中央値・最小・最大を保存する。各プロセスの期限は30秒。JSON報告はGit除外対象の `build/cpu-performance.json` に書き、同じ内容を標準出力にも出す。

## 測定条件と期待値

タイマーはForthのUTIME。起動・ソース読み込み・RAM初期化・結果検査は計測区間に含めない。CPU-STEPを繰り返すCPU-RUNを使い、GS-CYCLESが絶対到達値に達するまで実行する。IRQ・NMI・ABORTと予定デバイスイベントはなし。P1の注入時刻は全bus-classが既定の1tickで、IIgsの実機時間への変換ではない。

| 条件 | 作業 | 独立した期待結果 |
| --- | --- | --- |
| nop | bank 0の64 KiBをNOPにし、PC=0から1,000,000命令 | 2,000,000論理サイクル、PC=16960 |
| ram-arithmetic-branch | PC=1000hexでINC $20 / LDA $20 / EOR #$55 / BRAを100,000周 | 400,000命令、1,300,000論理サイクル、PC=1000hex、RAM[$20]=160、A=245 |
| bus-only | 同じRAM byteへwrite/readを1,000,000組 | 2,000,000論理サイクル、最終byte=85。CPU命令は実行しない |
| clock-only | GS-TICKを1cycleずつ1,000,000回 | 1,000,000論理サイクル、1,000,000注入tick。CPU命令は実行しない |

命令数はテストプログラムと周回数から求めた値。bus-only・clock-onlyの命令数0はCPU命令を実行しない意味であり、Forth命令数ではない。4条件とも結果とサイクルをassertし、最後に主VMのスタックが空であることを確認する。試験プログラムはROMや外部媒体を使わない。

JSONは実行秒へ換算可能なelapsedUs、命令数、論理cycle/秒、CPUソース全件のSHA256、測定時HEADと作業ツリー状態、SigmaのSHA256、OS/CPUを保存する。測定前後でCPUソースの指紋が変われば失敗にし、実装変更と測定が混ざることを避ける。

## 判定

2,800,000論理cycle/秒をP1で不足を判断する下限として比較する。CPUワークロードが下限未達なら、bus-only/clock-onlyとの差を原因調査の手がかりにし、計測ログと追加の費用調査から対処を決める。下限を超えても実機のバス周期配置・refresh・slow同期、I/O負荷、OS・映像・音声を含む等速動作の達成とは扱わない。bus-onlyとclock-onlyはCPU合否の代わりにしない。

## 2026-12-18の実測

初回はCPU条件が約40〜60 msと短かったため、命令数を10倍へ増やして上表の条件で計測した。以下は最終ハーネスの2026-12-18 16:44:17 JSTの5試行。すべての期待状態・サイクル・空スタック検査が成功した。CPUソースの測定前後の指紋は一致している。

| 条件 | 中央値（論理cycle/秒） | 最小 | 最大 |
| --- | ---: | ---: | ---: |
| nop | 3,419,014 | 3,164,512 | 3,505,254 |
| ram-arithmetic-branch | 3,266,857 | 2,956,676 | 3,278,358 |
| bus-only | 11,905,400 | 8,875,595 | 12,169,447 |
| clock-only | 22,127,321 | 11,889,758 | 22,791,503 |

| 試行 | nop（秒） | RAM算術・分岐（秒） | bus-only（秒） | clock-only（秒） |
| --- | ---: | ---: | ---: | ---: |
| 1 | 0.632009 | 0.439683 | 0.225337 | 0.084106 |
| 2 | 0.584964 | 0.396621 | 0.167991 | 0.043876 |
| 3 | 0.589378 | 0.396540 | 0.167826 | 0.048147 |
| 4 | 0.570572 | 0.397936 | 0.171659 | 0.045193 |
| 5 | 0.574100 | 0.398584 | 0.164346 | 0.044972 |

両CPU条件は中央値・最小とも2.8M論理cycle/秒を上回った。RAM条件の中央値の余裕は約17%であり、I/O・描画・音声を追加しても等速になるとはまだ判断できない。bus-onlyとclock-onlyは処理内容の異なる測定なので、その時間を単純に差し引いてCPU内の各語の費用と断定しない。今回の下限未達に基づく停止・設計見直し条件には該当しない。

環境：Windows 11 Pro（10.0.26300）、AMD Ryzen 7 7700。測定HEADは `bfc89bb946613ce870150aec82215833aed4d1ba`。作業ツリーは計測用の本3ファイルと `docs/TIMING_MODEL.md` が未追跡、CPU追跡ソースに差分なし。Sigmaは `build/sigma-release/bin/sigma.exe`、Zig 0.17.1の `-Doptimize=fast`、SHA256 `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。

| ソース | SHA256 |
| --- | --- |
| src/apple2gs.fs | `E57C58644AE22B87725938C65652A920C4DC72FD77B1A099C68E1825293D23DE` |
| src/cpu/address.fs | `904676FA57C7E033D49E79ABEDE2C6650CB44D7C5D52BE944C0B4D8FB99332A9` |
| src/cpu/cpu.fs | `5DC0A8748FCC6A3A25DBF12F6B38E388375FF644A6FE6BABFB1CB9CCA9D09CF4` |
| src/cpu/state.fs | `76D2DEC59DCB14FC9CFA5A87D08D76C28DB9BE61D3FEB3D3710CF86A0BE279DF` |
| src/memory.fs | `7859ABB33E07FD1C829023E32923A2F5F2B2F78A9743E4CE7D34510EEED1DD73` |
| src/timing.fs | `E6ABC8C6FC09C7C401B9EBB14A44EA72AC11BE3A3E807F47ADBD37F021AEE047` |

生の全試行値・環境・指紋は `build/cpu-performance.json` に保存した。この報告はP1の限られたCPU負荷での速度確認であり、全命令組合せやP2以降のデバイス周期精度・統合速度は未確認。
