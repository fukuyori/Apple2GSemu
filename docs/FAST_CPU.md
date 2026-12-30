# 高速な65C816コアとMCUの先行処理

2026-12-25。従来の`src/cpu/cpu.fs`と`src/mcu/cpu.fs`はそのまま残し、結果が同じになる速い経路を追加した。通常の`GS-PLAYER-SLICE`は従来どおり1機会1命令で動く。速い経路は`GS-PLAYER-FAST-TICKS`に0以外を入れた時だけ使う。

## 構成

| 内容 | ファイル | 従来の動作へ戻す方法 |
| --- | --- | --- |
| 65C816の命令ごとの語と実行ループ | `src/cpu/fast.fs` | `FALSE N.ON !` |
| M50740の命令ごとの語と先行処理 | `src/mcu/fast.fs` | `FALSE M.ON !` |
| 設定ごとのメモリ配置表の保存 | `src/mmu.fs` | `FALSE GS-MMU-MAPS-ON !` |

入口は`GS-CPU-RUN-TO ( tick -- )`。指定時刻に達するまで命令単位で進む。基板のresetが必要な時と、WAI・STPなどでcycleが進まない時は早く戻る。event処理の中からは呼ばない。

`src/cpu/fast.fs`と`src/mcu/fast.fs`の`BEGIN generated`から`END generated`までは生成部分で、直接編集しない。`scripts/gen-cpu-fast.sh`、`scripts/gen-mcu-fast.sh`(BashとPerl)を変更して実行する。`--check`を付けると、書き換えずに一致だけを確かめる。

## 従来のコアが処理するもの

- 10進モード、割込みの受付、WAI、STP、COPなど、語を用意していない命令。
- I/O領域にあるプログラム。slot 7のカードROMと内蔵ROMのC100〜CFFEは速い経路で読む。
- 互換時計(`GS-MMU-COMPAT-CLOCK`)以外の時計を使う時。
- `GS-BUS-TRACE-XT`に観測処理がある時。RAMとROMのアクセスが抜けてよい観測なら、同じXTを`GS-BUS-TRACE-PASSIVE-XT`にも入れると速い経路を使う。I/Oのアクセスは必ず観測処理へ届く。

## MCUの先行処理

`M.LIMIT`が未来の時刻なら、MCUは65C816から見える次のアクセス(GLUの読み書き、reset線の変化、C061/C062になるCommand・Optionの端子の変化)の直前まで先に進む。timer・VBL・ADB線の変化より先へは、まとめて進まない。

## 診断値の違い

次の値はゲストから見えない。速い経路では従来と異なる。

- `GS-PLAYER-STEPS`は増えない。`GS-PLAYER-OPPORTUNITIES`はコアの呼出し回数になる。
- 最後のアクセスaddressは、I/Oなどbus経由のものだけを記録する。
- `GS-SLOT-NOTIFIES`は、内蔵ROMからの命令読取りを数えない。
- 異常終了時の「命令開始PC」は、その区間を始めた時のPCになる。PC自体は従来と一致する。cycle数は失敗した命令の分だけ異なることがある。

## 検証

```powershell
python3 tests/test.py cpu-fast mcu-fast mmu-maps
pwsh -NoProfile -File tests/run-player.ps1 -Headless -FastTicks 238944 -MaxSlices 60 -WaitMilliseconds 0
pwsh -NoProfile -File tests/run-player.ps1 -Headless -FastTicks 238944 -MaxSlices 60 -WaitMilliseconds 0 -ReferenceCore
```

`disk-read-fast`は、ディスクのデータの近道(`N-DISK-R`)を、装置を順番に呼ぶ道と、従来のコアの両方と比べる。画面への書込みの近道は`shr-batch`が比べる。

最初の行の3本は、乱数で作った状態を新旧の両方で実行し、register・時刻・メモリ・I/Oアクセスの時刻・errorを比べる。MCUの照合では、乱数プログラムが止まらないように、例外の箇所だけを置き換えた私有の写しを使う。

後の2本は同じ区間を新旧のコアで実行する。2026-12-25に、ハードディスクと3.5インチ媒体を付けた起動で比べた。メモリ・画面・CPU・MCUの状態は一致した。時間は他の処理と並行して動かした各1回の測定で、窓・音声・待機を含まない。

| ゲスト時間 | 従来のコア | 速い経路 |
| --- | ---: | ---: |
| 20.4秒(起動) | 45.1秒 | 14.9秒 |
| 145.3秒(起動、Finder操作、synthLABの演奏) | 385.5秒 | 101.3秒 |
