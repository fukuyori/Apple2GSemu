# ROM 01 MMUの実装と検証

2026-12-18。tque 3104、3166〜3171、3173。実装は `src/mmu.fs` と `src/mmu-shadow.fs`。根拠と未確定事項は [MMU_REFERENCE.md](MMU_REFERENCE.md)、[MMU_SHADOW_REFERENCE.md](MMU_SHADOW_REFERENCE.md)。ROM起動・実機精度の完了を示すものではない。

## 有効化とreset

`src/apple2gs.fs` のロードだけではMMUを有効にしない。従来のP1バス・CPU単体試験は同じ基礎マップを使用できる。

- `GS-MMU-RESET`：ページ表を再構築しMMUを接続する。RAM、ROM、共通時刻を保持する。LCはROM読出し・RAM書込み有効・bank2。Shadow=0、Speed=0は一次資料のreset説明を採用。
- State相当0C、NEWVIDEO=01、その他互換switch初期値は参照実装に基づく初期化方針。ROM 01の実機reset全値を検証したものではない。Slot2Dはsoft resetで保持し、生成時の初期値を0とする。
- `GS-MMU-COMPAT-CLOCK`：既存互換時計を選び、時刻を0へ初期化する。Speed bit7とmotor条件によるCPU全体のslow切替を内部cycleにも適用する。
- `GS-BUS-RESET` は従来どおりRAMを消去しROMをFFで埋める。ROMをロードした後には呼ばない。

MMU resetはdevice read/write callbackを未実装診断へ戻す。将来のmachine soft resetではADB/RTC等を再接続する。floating-bus provider、shadow処理と再構築処理の登録は保持する。

## 対応範囲

| 項目 | 実装 |
| --- | --- |
| 高速RAM | 合計4 MiB、00〜3Fの論理容量モデル。特定の4 MiB拡張カード＋内蔵RAMやghost aliasの再現とは区別 |
| 00/E0の低位RAM | ALTZP、RAMRD/RAMWRTの独立切替。80STORE＋PAGE2、HIRESの優先処理 |
| 01/E1 | direct aux経路。NEWVIDEO bit0解除時のE1はE0のswitchを含む経路へ転送 |
| Language Card | globalのROM/RAM読先・bank1/2、経路ごとの裏RAM、全16switchのprewrite/write-enable。State直接writeは両latchを保持 |
| I/O・LC禁止 | Shadow bit6で00/01のC000〜FFFFを連続RAMへ。RAMRD/RAMWRTとE/Fのswizzleを適用。E0/E1ではI/O・LCを維持 |
| slot ROM | Slot2D、INTCXROM、SLOTC3ROM、C300→C800→CFFFの内蔵latch。外付けカード非搭載時はfloating-bus providerへ委譲 |
| 割込み | C071〜C07Fの内蔵ROM読出し。vector pullは通常readから分離し、IOLC有効ならROM、禁止なら通常RAM経路を使用する互換モデル |
| shadow | text1、HGR1/2、aux HGR/SHR、all-bank偶奇。ROM01のtext2はshadowしない。読出しはfastのまま、書込みは1論理cycleでfast/slowへ反映 |
| NEWVIDEO | E1のaux interleave、latch解除、線形経路。描画モード自体は未実装 |
| 速度 | byte単位・read/write別のfast/slow分類、refresh対象RAM、C036とslot4〜7 motor条件 |

ROMBANK=1は未対応として `GS-MMU-UNSUPPORTED` をthrowし、C028等の未実装I/Oはdeviceへ委譲する。未搭載領域を全RAM化したりゼロ応答で隠したりしない。floating-bus providerが未接続なら、戻り値が必要なアクセスは `GS-UNMAPPED` をthrowする。

## バス接続とキャッシュ

`GS-ACCESS-CLASS-XT ( addr writing? defaultClass -- class )` は時刻を進める前に分類する。class変更はI/Oページ属性を変更しない。分類例外では転送も時刻加算も行わない。

`GS-WRITE-THROUGH-XT ( byte addr -- )` は成功したhost RAM書込みの後、traceの前に呼ぶ。I/O、ROMへの無視write、PEEK/POKEでは呼ばない。shadowは再帰的なbusアクセスを行わず、同じcycleの終端でraw slow RAMへ複写する。callback例外は既発生の書込みや時間を巻き戻さない。

`GS-BUS-V@` と `GS-VECTOR-READ-XT` はvector pull専用。未接続時は通常のbus read。CPU RESET・割込みはこの経路を使い、通常のLDA等にはROM強制を適用しない。ROM選択時もtraceのaddressはCPU側の低16bitアドレスを保持する。

MMUの分類表とshadow転送先はページ単位でキャッシュする。soft-switch/register更新後に再構築し、all-bank解除時の古い転送先も消す。aux interleaveはbyteの偶奇を保持する。診断で状態変数やページ表を直接変更した場合は `GS-MMU-UPDATE` が必要。外部からの任意map変更を自動追跡するAPIではない。

## 自動検証

`scripts/test.py mmu-bus`、`scripts/test.py mmu`、`scripts/test.py mmu-shadow` を、`--sigma ./build/sigma-release/bin/sigma.exe`にあたる指定で実行した。

| 検査 | 結果 |
| --- | --- |
| バス拡張 | 99成功。分類・tick・転送・複写・traceの順序、例外、byte切捨て、eventによるmap変更、reset解除 |
| MMU独立期待値 | status訂正後566成功。4経路のRAM/LC、全16switchのread/write、latch、slot、status、reset保持、read/write別class、vectorのE/native×IOLC両設定 |
| shadow | 395149成功。独立手製truth・全bit境界sweep、cached対pure、レジスター操作による無効化、aux interleaveとE1実アクセス |
| 既存回帰 | bus35、CPU4211、算術1168576、CPU最適化1310767、手製bus列15群、互換時計52、時計最適化262965、位相34が成功 |
| 外部単一命令 | 固定400ケースで状態・RAM・総cycle・有効転送位置一致、実行前後のsource指紋一致 |

vector選択は境界ABORTも試験するが、初期構成の外部ABORT生成はinactive。途中ABORT実装済みという意味ではない。

表示資料の追加照合で、第2版p74はC011〜C01Fのstatus下位7bitを0とすることを確認した。IIe方式でfloating busを加えていた処理を訂正し、providerが呼ばれないことも検証した。初回ROMのC015停止の説明は [ROM_DIAGNOSTIC.md](ROM_DIAGNOSTIC.md) で訂正する。

## 速度

同一最適化済みSigma、warmup除外後5試行。`scripts/measure-compat-cpu.ps1 -Program tests/perf/mmu-cpu.fs -ReportName mmu-cpu-after-cache` で再実行できる。

| MMU有効時 | 初回中央値 | キャッシュ化後中央値 | 改善後の最小値 |
| --- | ---: | ---: | ---: |
| RAM NOP | 3.591M | 4.176M | 4.146M |
| ROM NOP | 3.638M | 4.251M | 4.165M |
| RAM算術・分岐 | 2.395M | 2.980M | 2.867M |

単位はlogical cycles/s。初回は固定280万基準を下回り、分類・shadow転送先・slow条件の再計算を減らして回復した。5試行すべてが固定基準を通過。算術のモデル仮想時間比は中央値0.919から1.144へ改善。変更前後で5負荷すべてのlogical cycle/tick値は一致した。

入力・表示・音源・OSを含む統合等速ではない。特定カードのalias、open busの実画面由来値、ROMBANK非推奨機能、全電気的pin精度は未検証または未対応。

## 配置表の保存

切替えの設定ごとに、作成済みの配置表を32組まで保存する。同じ設定へ戻った時は、作り直さずに写す。`FALSE GS-MMU-MAPS-ON !`で毎回作り直す。全bank shadow(C036 bit4)の間は保存しない。照合は`scripts/test.py mmu-maps`、概要は[FAST_CPU.md](FAST_CPU.md)。
