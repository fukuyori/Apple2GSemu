# 参照観測に基づく互換時計

2026-12-18。tque 3148。MAMEの機能記述をまとめた [TIMING_REFERENCE_COMPARISON.md](TIMING_REFERENCE_COMPARISON.md) から独立にForthで実装した。参照ソースのコードや実装式は移植していない。

## 根拠と限界

単位は14M系tick。fastは5、slowは行内index 42だけ16、その他64周期は14で、一行912 tickとする。slow要求は現在時刻以上の次の周期開始境界へ合わせる。境界に一致すればその境界で開始できる。

refreshは50 tickごと、初期位相49（要求時刻49,99,149,...）。各CPU cycle開始時に要求番号が前回から更新されたかを確認する。更新があれば当該cycleがfast RAMのときだけ5 tickを追加する。ROM/internal/slowも要求番号を消費するが追加待ちはない。複数回の要求を跨いでも過去の全要求数ぶんをRAMへ加算しない。

これらはMAMEに記録されたROM 03実機の観測に基づく互換モデルであり、ROM 01へ適用する本プロジェクトでの実機検証ではない。slow伸長位置とrefreshの完全な電気的根拠をApple一次資料から独立に証明したモデルとも呼ばない。比較文書に参照revision・ライセンス・Apple資料との関係を記録している。

## 選択と状態

- `GS-CLOCK-XT` が0なら従来の抽象費用表を使う。`GS-TICK` のlogical cycle数は従来どおり進める。
- `GS-COMPAT-CLOCK ( -- )` はlogical cycle・機械tick・予定イベントを初期化し、互換時計を選択する。現在のfastかつ書き込み可能なRAMページをclass 3へ分類する。選択後に新しくマップするfast RAMも呼出側がclass 3を指定する。
- `GS-ABSTRACT-CLOCK ( -- )` は時計・予定イベントを初期化し、class 3のRAMをclass 0へ戻す。
- `GS-BUS-RESET` と `GS-BUS-TEST-RAM` は従来どおり抽象時計へ戻す。`GS-TIME-RESET` もclock hookを解除する。
- CPUのソフトリセットは上の時計選択語を呼ばない。実機のCPU resetが位相を0へ戻すことを仮定していない。

classは0=fast/internal/ROM、1=slow、2=I/O slow、3=fast RAMへ拡張した。GS-COSTSとページmapの許容classも4件へ拡張している。抽象時計ではclass 3の既定費用は1なので、過去のCPU論理サイクル試験を維持する。

`src/compat-clock.fs` の `GS-COMPAT-END ( now n class -- goal )` は時計hookの内部入口である。n=0はrefresh要求を消費しない。class 0の連続internal cycleは最後のcycle開始までの要求番号を計算し、まとめて時間を進める。RAM/slowはcycleごとに要求を処理する。hookの返したgoalまで現行スケジューラーがイベントを処理し、busの読書き副作用は従来どおりGS-TICKの後に起こる。

## 独立期待値

初期時刻・前回要求番号が0の例を使う。

| 要求 | 完了tick |
| --- | ---: |
| fast/internal、now=0 | 5 |
| slow/I/O、now=0 | 14 |
| slow、now=573/574 | 588 |
| slow、now=575/587/588 | 604 |
| slow、now=589/604 | 618 |
| slow、now=910/912 | 926 |
| slow、now=913 | 940 |
| fast RAM、now=48 | 53 |
| fast RAM、now=49 | 59 |
| fast RAM、now=50 | 60 |
| ROM、now=49 → RAM | ROM完了54、RAM完了59 |
| slow、now=49 → RAM | slow完了70、RAM完了75 |
| ROM、now=200 → RAM | ROM完了205、RAM完了210 |
| RAM、now=200（前回番号0） | 210。過去4要求ぶんを加算しない |

100,000 internal cycleは500,000 tick、65,000 slow cycleは912,000 tick。分割しても同じ結果と要求状態を得る。fast RAMの連続列も一括呼出と分割呼出で一致する。機械tick 7に置いたイベントはfast cycle完了5では発火せず、次cycleの途中のtick 7で呼ばれる。

## 検証

```powershell
pwsh -NoProfile -File scripts/test-compat-clock.ps1 -Sigma .\build\sigma-release\bin\sigma.exe
pwsh -NoProfile -File scripts/test-bus.ps1 -Sigma .\build\sigma-release\bin\sigma.exe
pwsh -NoProfile -File scripts/test-cpu.ps1 -Sigma .\build\sigma-release\bin\sigma.exe
pwsh -NoProfile -File tests/cpu/external.ps1 -Sigma .\build\sigma-release\bin\sigma.exe
```

結果：互換時計52検査、既存bus35検査、CPU semantics 4,211検査、算術1,168,576検査、固定revisionの外部ベクトル120件が成功した。時計選択前に追加したRAM写像・host pointer・guestデータの維持と、clock/eventの初期化も独立に検査した。使用SigmaのSHA256は `46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。最適化済みビルドの条件は [SIGMA_RELEASE_VALIDATION.md](SIGMA_RELEASE_VALIDATION.md) に記録した。

## 後続の測定と未対応

互換時計を使う性能試験は、bus/CPU/clockの初期化を済ませてから `GS-COMPAT-CLOCK` を呼び、ROMページからの連続実行とfast RAMからの連続実行を分ける。logical cycle/秒、14M tick/実秒、結果一致、選択profileを記録し、抽象時計の測定と混ぜない。今回の項目では速度未測定。

CPUは現在、命令内部cycleの不足を命令末尾に補完する。このため合計cycle数が一致しても、refresh要求が処理される位置やslow同期が実機と同一とは限らない。命令途中のI/O副作用配置・全bus列・DMA・shadowの物理的な二段階転送精度を達成したとは扱わない。

現在のbusは転送完了end時刻に到達してからread/write副作用を起こす。参照MAMEが示す「最後のtickで転送」と、各tick境界での厳密なイベント順序まで一致させた実装ではない。この1tick内の位置差は機械状態の進行順・I/Oデバイスを統合するときの検証事項として残る。

`phase-clock.fs` の注入モデルは半開区間のrefresh占有と転送の重なりを避ける設計である。本互換時計はcycle開始時のrefresh要求を処理する設計であり、異なるモデルとして保つ。両者のrefresh挙動を混ぜていない。
