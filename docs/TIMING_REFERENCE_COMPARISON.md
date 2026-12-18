# 時刻モデルの参照実装比較

更新日：2026-12-18。3140/3145の調査記録。参照実装を読み、定数・分類・観測条件を比較した。今回MAME/KEGSを起動して比較測定した結果ではない。コードは移植していない。

## 対象と利用条件

| 対象 | 確認した版 | 閲覧前に確認したライセンス |
| --- | --- | --- |
| MAME | `8d21d5fd131a4382efb0144ca76be77fc57e3c14` | apple2gs.cpp、apple2gs_cpu.cpp/hの先頭にBSD-3-Clause、著作者R. Belmont |
| KEGS | `bc26a96805dd997340164d9c737811863a426f82` | リポジトリLICENSEはGPL v3。sim65816.c、engine_c.c、moremem.cの先頭もGPL v3を明記 |

GPLコードの翻案を独自Forth実装へ混在させない。今回の成果は挙動の説明、比較条件、互換モデル案であり、ソースのコピーや移植ではない。ROM/媒体も取得・登録していない。

参照箇所：

- [MAME driverの時計説明と定数](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/mame/apple/apple2gs.cpp#L16)
- [MAME CPU wrapperの周期・位相定義](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/mame/apple/apple2gs_cpu.h#L28)
- [MAME CPU wrapperの同期・refresh](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/mame/apple/apple2gs_cpu.cpp#L160)
- [MAMEのread/write別アクセス分類](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/mame/apple/apple2gs.cpp#L3021)
- [KEGSの速度別固定小数費用](https://github.com/a2kegs/kegs/blob/bc26a96805dd997340164d9c737811863a426f82/src/sim65816.c#L1111)
- [KEGS engineの時計丸めとI/O・shadowアクセス](https://github.com/a2kegs/kegs/blob/bc26a96805dd997340164d9c737811863a426f82/src/engine_c.c#L69)
- [KEGSメモリのshadowマッピング](https://github.com/a2kegs/kegs/blob/bc26a96805dd997340164d9c737811863a426f82/src/moremem.c)

## 比較で確認したこと

| 論点 | MAME | KEGSの確認範囲 | Apple一次資料との関係 |
| --- | --- | --- | --- |
| 時計の単位 | 14Mを単位とし、masterは28,636,363 Hzを指定 | 16bitの小数部を持つ整数時刻。通常fastは2.8、slowは1に対応する費用 | Apple回路図の発振器28.63636 MHzとは表記精度が異なる。MAME整数Hzを実機の厳密測定値とは呼ばない |
| fast cycle | 14Mの5tick。転送は最後のtick | 命令の加算費用を速度係数で進める | Apple p14の約2.8 MHzという説明と整合する候補 |
| slow cycle | 64個を14tick、1個を16tick。1行912tick。長いcycleは行内index42 | I/Oを通る際の整数境界への丸めがある | 65周期伸長はApple p14〜15にある。index42は参照実装の位相定義で、今回Apple本文から独立に証明していない |
| slowへの同期 | 現時刻以上の次slow境界へ同期。既に境界上ならそこで開始 | I/O read/writeおよび速度制限時shadow writeを丸める | Appleの「次Mega IIサイクルまで待つ」と整合。両実装が同一の位相精度を持つという証拠ではない |
| refresh | 自走する50tickカウンター。新しい要求を次CPU cycle開始時に処理。fast RAMアクセスだけ5tick追加 | 読んだ3ファイルにはこの50tick DRAM機構を確認できない。`g_cycs_in_refresh_line`等は表示更新用なので混同しない | MAME driverはROM 03実機のFPITEST測定とTextFunkでの観測を根拠としてコメントに記す。これは今回の実測でも、ROM 01での独立確認でもない |
| refresh位相 | 既定49。headerコメントは実機の位相が電源投入時に異なる奇数になると説明 | 同じ位相を保有することは確認していない | Apple p14の約8%だけではこの位相を決められない |
| refreshとROM/slow | 要求カウンターの進行は全アクセスで追い、ROM/FPI/slowには追加待ちを課さない | 一般RAM/ROMは通常の速度係数でアクセス | AppleのROMがrefresh減速を受けない説明と整合。未処理refreshをROMアクセスの間ずっと貯めて次RAMへ累積加算する方式ではない |
| shadow read/write | readはRAM、対象writeをslowに分類。handler内でfastとMega II側の両方へ反映 | write側ページのshadow属性から両メモリへ反映し、変更情報も記録。readはfast側の通常経路 | Apple p18〜19のread/write差と整合。fast/slowの物理的な書込み瞬間を二段階のイベントとして厳密に分けている、という主張ではない |
| 原機種との差 | text Page 2のshadowはROM 03条件で有効 | ROM 01と利用者のoverride設定を区別する | Apple p35の原機種にはtext Page 2 shadowなし、という記述に合わせて原機種を検証する |

MAMEは各bus transferを時間軸へ置き、KEGSの今回読んだ経路は実行費用・イベント時刻・I/O丸めを重視している。互換動作という目標へ向けた異なる精度のモデルとして比較する。KEGS全体に存在しない機能を、3ファイルの検索だけで断定しない。

## 採用を検討できる互換モデル

提案：14M単位の整数時計、fast/fast-RAM/slowの分類、read/write別shadow分類を独自実装する。fast5tick、slow14/16tick、行912tick、refresh要求50tick・fast-RAM追加5tickは「MAMEの実機観測に基づく互換モデル」と出典を明記して使う。ROM 01への適用は検証対象とする。電気的な全位相の証明を、System 6.0.1/Synth Labの受け入れとは別の追加必須条件にしない。

現在のbus-class 0=fast/internal、1=slow、2=I/Oだけではfast ROMとrefresh対象RAMを区別できない。メモリのread/writeページ属性でrefresh対象かを追加分類するか、内部専用の分類値を追加する。CPU公開契約を変える場合は主担当がテストと合わせて決める。

refreshの参照モデルでは「そのCPU cycle開始までに新しい要求があったか」を判定し、追加費用は当該cycleがRAMの場合だけ付ける。ROM/slowを挟んだ後に過去の全要求をRAMへ追加しない。slowは行位相から次の境界を計算し、単発アクセスに一律平均待ちを足さない。書込み副作用をslow転送時刻へ置く方式は両参照実装の機能比較に使える。

CPU内部サイクルが命令末尾へまとまる現段階では、命令全体のcycle合計が正しくてもrefresh・slow同期が命令中の同じ位置で発生するとは限らない。正確なbus列との一致を必要とするラスタデモ等は未対応条件として記録する。ABORTも現在は命令境界での処理であり、命令途中の副作用巻戻しと再試行は未対応。この制限から全てのROM・OS動作が不可能とは判断しない。

## 独立比較の検証条件

1. ROM版・RAM・speed・shadow・仮想時刻の初期位相を揃える。まずROM 01同士で比較する。異なるROMで得た値を同一条件の結果に混ぜない。
2. 既知の小プログラムでROM連続実行、RAM連続実行、単発E0 read、連続E0 read、shadow read/writeを比較する。実時間fpsではなくゲスト時計と状態を照合する。
3. 14M単位でslow境界の直前/一致/直後、index41/42/43、refresh要求の直前/一致/直後を掃引する。MAMEを使って値を出す場合は「参照実装の出力」と記録し、Apple仕様由来ベクトルと区別する。
4. refresh要求を跨ぐROM→RAM、slow→RAM、RAM→RAMの列を比べ、未処理要求の累積待ちを誤って入れていないか確認する。
5. shadow対象readとwriteの違い、00/01とE0/E1の内容、原機種text Page 2非shadowを照合する。表示が同じだけでメモリ副作用も同じと判断しない。
6. CPU内部サイクル末尾補完に起因する差はbus列と時刻ログで分離する。ROM起動ではPC/命令/アクセス種別/IRQを比較し、停止の原因を絞る。
7. OSデスクトップ・ファイル操作・Synth Labの動作は実際に起動して確認する。ドキュメントの対応宣言や参照実装の存在だけを、今回の合格結果にはしない。

この段階で確認できるのは機能互換モデルの構成と今後の比較手順までである。MAME/KEGSとの実行ログ一致、実機の波形一致、System/Synth Lab動作はまだ確認していない。

## 参照モデルの位相と数値ベクトル

MAMEの `REFRESH_PHASE=49` は「要求が49、99、149…tickで増える」という意味である。`floor((now+49)/50)` ではない。確認したCPU wrapperは `REFRESH_TICKS - REFRESH_PHASE`、つまり1を現時刻に加えてから50で整数除算する。したがって要求番号は `floor((now+1)/50)` となる。これは参照実装の式を数学として説明したもので、実機の位相が常に49という根拠ではない。

CPU cycle開始時にこの要求番号と前回処理済み番号を比べる。異なれば、その時点までの要求を処理済みにして、当該cycleがfast RAMの場合だけ5tick追加する。ROM/slowも処理済み番号を更新する。複数の要求時刻を一度に跨いでも、番号差に比例する複数回の待ちを足さない。

次表は参照実装に対する、実行せずに式から求めた期待値である。時刻単位は14M tick。「完了」は次cycleの開始可能時刻とし、転送・副作用は完了の1tick前とする。最初の行以外は相互に独立した開始状態であり、表の上から連続実行する列ではない。

| cycle開始now | 事前の処理済み番号 | 今回の要求番号 | 分類 | 追加refresh | 転送/完了 |
| ---: | ---: | ---: | --- | ---: | --- |
| 0 | 0 | 0 | fast RAM | 0 | 4 / 5 |
| 48 | 0 | 0 | fast RAM | 0 | 52 / 53 |
| 49 | 0 | 1 | fast RAM | 5 | 58 / 59 |
| 50 | 0 | 1 | fast RAM | 5 | 59 / 60 |
| 50 | 1 | 1 | fast RAM | 0 | 54 / 55 |
| 49 | 0 | 1 | ROM/fast | 0 | 53 / 54 |
| 54 | 1 | 1 | fast RAM | 0 | 58 / 59 |
| 49 | 0 | 1 | slow | 0 | 69 / 70（開始境界56） |
| 149 | 0 | 3 | fast RAM | 5（3回分ではない） | 158 / 159 |

連続例：0からfast RAM cycleを5tickずつ開始すると、45で始まるcycleは50で完了し、49の要求をまだ処理しない。次の50で始まるcycleが要求番号1を処理し、10tickを使って60で完了する。ROM cycleが49の要求を先に処理した後にRAMへ移る場合は、その要求をRAMへ持ち越さない。

slow側は行位相0をcycle index0の開始とした場合、index0〜41が14tick、index42が16tick、index43〜64が14tickとなる。index42の開始は588、次index43は604、次の行は912で始まる。伸長区間は半開区間 `[588,604)` である。

| slow要求時刻 | 同期するcycle開始 | cycle長 | 転送/完了 |
| ---: | ---: | ---: | --- |
| 587 | 588（index42） | 16 | 603 / 604 |
| 588 | 588（index42） | 16 | 603 / 604 |
| 589 | 604（index43） | 14 | 617 / 618 |
| 603 | 604（index43） | 14 | 617 / 618 |
| 604 | 604（index43） | 14 | 617 / 618 |
| 605 | 618（index44） | 14 | 631 / 632 |
| 911 | 912（次行index0） | 14 | 925 / 926 |
| 912 | 912（次行index0） | 14 | 925 / 926 |

この0位相は比較試験用の初期条件である。CPUのソフトRESETだけで表示位相・refreshの処理済み番号を0へ戻す、と実機仕様として追加しない。MAMEは処理済みrefresh番号や進行中cycleを状態保存の対象とし、CPU resetでは時刻の基準を取り直す。保存・復元時には時刻とこれらの位相状態を一組で扱う。
