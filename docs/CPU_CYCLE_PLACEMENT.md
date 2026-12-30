# CPU命令内アクセス位置の照合

更新日：2026-12-18。tque 3162。基準版：`ec315b3`。有効転送の位置を改善した記録であり、CPU全pin状態の再現を完了したという記録ではない。

## 根拠と比較条件

- [WDC W65C816S Datasheet 2024-03-13](https://www.westerndesigncenter.com/wdc/documentation/w65c816s.pdf) 表5-7、印刷p35〜43。アドレッシングごとの内部cycleと有効転送の順序を確認した。
- 固定した[SingleStepTests/65816](https://github.com/SingleStepTests/65816/tree/307c63f5673c8c6b861c52f71ddb89212a227480)、MIT。取得版・各ファイルSHA256は `build/cpu-external/manifest.json` と `build/cpu-cycles/report.json` のfilesに記録する。ROMやソフトの試験ではなく、独立実装の単一命令ベクトルである。
- 元の6ファイルは69.n、e9.n、b2.e、b2.n、22.e、fc.e。B2のmode違いを含む5 opcode、各20件で計120ケース。追加11ファイルはbd.n、9d.n、b5.e、b3.n、06.e、48.n、68.n、20.e、40.n、d4.e、62.nで、計340ケースにした。

比較時は全領域を試験RAMへ写像し、abstract clockを使用する。callbackのcycleとtickは命令先頭からの1始まりで、SSTの元cycle indexへ1を加えた位置と比べる。VDA/VPA/VPBがすべて不活性の区間は有効転送列から除くが、そのcycle位置は詰めない。状態、メモリ結果、総cycle数も独立に検査する。

## 実装前に確認した不一致

元の120ケース中、B2.e/B2.n/JSL22.e/JSR-FC.eの80ケース、458フィールドで有効転送位置が異なった。69.n/e9.nの40ケースは一致した。120件すべてで状態・データ・総cycleは一致しており、内部cycleを末尾で補うだけでは転送位置を確認できないことを示した。

| 先頭ケースの対象 | 独立列の1始まり位置 | 基準実装との差 |
| --- | --- | --- |
| B2、DL≠0 | opcode1、operand2、内部3、pointer low4/high5、data6（M=0ならhigh7） | pointer以降が1cycle早く、余りを命令末尾へ配置していた |
| JSL22 | opcode1、low2/high3、PBR push4、内部5、bank operand6、return high7/low8 | bank operand以降が1cycle早かった |
| JSR indexed FC | opcode1、operand low2、return high3/low4、operand high5、内部6、target low7/high8 | target転送が1cycle早かった |

最初の修正後に120ケースは全比較項目が一致した。WDCの追加区間を改善してから340件へ拡張した際は、06.eの20件に40フィールドの位置不一致が残り、RMWのnew write前へ内部cycleを置いて解消した。

## 配置を変更した処理

`CPU-IDLE ( n -- )` は転送を起こさずclass0で `GS-TICK` を進める。論理cycleも進むため、`GS-EXTRA` へ同じ区間を再度加算しない。既存の基本cycleと条件追加の合計を維持し、命令末尾の `CPU-COMPLETE` は残る不足だけを補う。超過は従来どおり例外になる。

| 処理 | 変更した位置 | 主な根拠 |
| --- | --- | --- |
| direct low追加 | DL≠0の1cycleをpointer/dataの前へ置く | 表5-7 p39、注2 |
| direct indexed | index計算の1cycleを有効アクセスの前へ置く | p39形式11/16/17 |
| absolute indexed / (d),y | store/RMW、またはX=0/ページ跨ぎreadで内部区間をdata前へ置く | p35〜39、注4 |
| stack relative | operand後に内部1、間接indexedはpointer後にも内部1 | p42形式23/24 |
| RMW | modify区間をnew writeの前へ置く。16bitの有効writeはhigh→low | p35/39、注17、06.eの独立列 |
| TSB/TRB | RMWと同じ内部位置・high→low書込みへ統一 | p35/39のRMW命令群。合成期待列も追加 |
| stack push | opcode後の内部1を最初のstack writeの前へ置く | p41形式22c |
| stack pull / return | opcode後の内部2を最初のstack readの前へ置く | p41〜42形式22b/22g/22h/22i |
| JSR / JSL / PER / JMP indexed | 各形式のoperand、push、pointer間の指定位置へ置く | p35〜37、p41 |
| IRQ/NMI/境界ABORT | 現在PCのdiscarded readをcycle1に行い、内部cycle2後にstack転送を行う | p41形式22a。有効転送とread副作用を含む |
| RESET | vector low/highをcycle6/7に配置 | p41形式22aのreset条件。先行5cycleの物理stackアドレスread列までは再現していない |

06.eのmodify区間はSSTで`---w...`という不活性の書込み方向として表される。今回の有効転送契約では、この区間に旧NMOSの有効dummy writeを追加しない。実機周辺回路が不活性区間のpinレベルをどうデコードするかは、今回の有効転送比較から保証しない。

## 検証と限界

- `tests/cpu/bus-order.fs` はWDC由来の手製期待列15群。indexed read/store、direct indexed、stack relative indirect、16bit RMW/TSB/TRB、stack push/pull、JSR/PER、IRQ/NMI、RESET vector位置を確認する。
- `test-cpu-cycles.ps1`(今は`scripts/test.py cpu-vectors`に含む)はnative RMW・TSB/TRBも加えた固定400ケースで、有効転送アドレス・データ・方向・logical cycle・tick、状態、総cycleがすべて一致した。bus trace API自体の28検査も成功した。
- 既存semantics 4211件、算術1168576件、最適化回帰1310767件も確認する。旧版と時刻まで完全一致させる比較は、この意図的修正の正しさの根拠には使わない。

全256命令・全モードのbus位置を網羅したとはしない。現在の固定SSTで動いた命令とWDCの命令群から修正した処理を上表に分けて記録する。残りの末尾補完を一律に削除せず、必要な対象を独立列で追加検証する。機械時刻のrefresh/slow同期との統合性能は、メイン担当が直列に測定する。

## ABORT：初期機種とCPU coreの範囲

Apple 256K回路図Part 1で、U18（65SC816）のpin3 ABORTはR134 4.7kΩで+5Vへpull-upされ、J20 memory connectorのpin32へ出ている。未接続で常に無視できる入力とは断定しない。初期構成で外部拡張機器によるABORT生成をモデル化しないことと、CPUが途中ABORTを再現できることは別である。

WDC §2.13 p12は、現在命令の内部register変更を抑え、命令完了後にABORT応答へ進み、aborted opcodeのアドレスをreturn PCとしてstackへ積むと説明する。[Programming the 65816](https://storage.googleapis.com/apple2gs-downloads/library/Programmanual.pdf) p201も、命令完了まで進めてregisterを変更しない方式を説明する。

ただしWDC §7.4 p50は、受付時刻による例外を明記する。RMWのmodify後はstatus、RTIのcycle3後はstatus、interrupt/BRK/COPのcycle2後はPBR/DBR等が変更され得る。WAIにも§7.13のABORTに関する注意がある。資料はメモリ書込みや不可逆I/O副作用の自動rollbackを保証していない。

したがって、命令先頭のarchitecture 96byteを毎回コピーして末尾で一律復元する案は採用していない。途中ABORTでは、命令別のregister commit位置、受付cutoff、既に発生したbus副作用、stack応答を設計・検証する必要がある。時計や外部IRQ/NMI入力をsnapshotへ巻き戻す仕様も追加しない。

現状のCPUは境界ABORT APIのみ。命令途中にABORTが入った場合のopcode開始PCへの復帰とlate例外処理は未実装である。メイン担当へ次の選択肢を報告した。

- 推奨：初期構成のABORT入力はinactiveとし、境界API制限を明記してROM起動を優先する。
- 代案：ROM起動より前に、命令別ABORT受付・commit/cutoffと外部故障入力を分割設計し実装する。

この選択を完了済みとは記録しない。System/Synth Labの機能互換目標へ、全電気的pin精度を独自の追加必須条件として課すこともしない。

2026-12-18追記：レモンが選択1を承認した。初期外部ABORT生成をinactiveとしてROM起動を先行し、途中ABORTの命令別対応はtque 3165でROM起動後へ延期する。CPUの未実装制限と境界APIは保持する。

### 2026-12-27の調査と決定(#3165): 実装しない

**レモンが案Aに決めた(2026-12-27)。**命令の境界でのABORTだけを残す。ABORTを出す拡張カードを対象に加える時に、改めて始める。`src`は変えていない。

**ABORTを出すものがない。**
- `src`に`GS-ABORT`を立てる処理はない。立てるのは試験だけである。
- IIgsの回路図で外へ出ているのは、メモリー拡張コネクターJ20のpin32だけである。その先の拡張カードは、本エミュレーターの対象に入っていない。
- 比較に使うMAMEのIIgs用ソースと、KEGSのCPUのソース(`tmp`の写し)にも、ABORTの処理は見当たらない。MAMEの共通の65816本体(`g65816op.ipp`)は、2026-12-29にGitHubで確かめた。ABORTの入力とvectorの定義はあるが、入力を受けても何もしない(#4168)。
- ABORTを使う市販の拡張カードやソフトは、2026-12-29にWebで探したが、見つからなかった(#4168)。存在しないことの証明ではない。

**資料だけでは決められない点がある。**

| 項目 | 資料の記述 | 残る問題 |
|---|---|---|
| 命令途中のABORT | レジスターを変えずに命令を終え、その命令の番地を積む(WDC §2.13) | 例外は§7.4の3種類(RMW、RTI、割込みの入口)。16bitのRMWのどのcycleからかは書かれていない |
| メモリーへの書込み | Programming the 65816のPDF 55ページは「メモリーもレジスターも更新させない」、201ページは「レジスターを変えない」 | 2か所の説明が異なる。WDCはレジスターだけを述べる |
| WAI中のABORT | WAIは中断されるがCPUは再始動せず、次の割込みの後でWAIへ戻る(WDC §7.13) | **今の実装はABORTで起きて、すぐABORTの処理へ進む。**資料と異なる |
| 対象のCPU | 資料は2024年版のW65C816S | IIgsに載っている版と同じかは確かめられない |

WDC §7.4.2は、ABORTを仮想記憶のためのものとし、非同期に使うと望ましくない結果になり得ると注意している。

**案**

| 案 | 内容 | 評価 |
|---|---|---|
| **A. 実装しない** | 命令の境界でのABORTだけを残し、制限として記録する。ABORTを出す拡張カードを対象に加える時に、改めて始める | 推奨。今の動作に影響がなく、正しさを確かめる相手もない |
| B. 境界の分だけ直す | WAI中のABORTを§7.13に合わせる | 小さい変更だが、使う場面がない |
| C. 途中のABORTも実装する | ABORTの発生源がある時だけ、高速な経路を使わず、1命令ごとにレジスターを控える。命令の終わりに戻し、§7.4の例外を適用する | 発生源がなければ速度への影響は小さい見込み(※推測です)。コード領域は、レジスターの控えと復元、例外の判定だけの試作で約190 op(2026-12-29、#4168)。高速なCPUとの接続は含まず、試作の動作は試験していない。実機との照合ができない |
