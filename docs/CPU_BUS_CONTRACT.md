# CPU・バス契約と命令対応表

更新日：2026-12-18。tque 3099、3101、3102。状態：契約と全256命令ハンドラを実装し、代表試験・算術oracle・外部sampleを検証。完全なbus時刻精度と性能は別途検証する。

## 根拠と確認範囲

[WDC W65C816S Datasheet（2024-03-13）](https://www.westerndesigncenter.com/wdc/documentation/w65c816s.pdf) の第2節、第3節、表5-4、表5-7、第7節を読んだ。ページ番号はPDFに印刷された番号を使う。

現行W65C816Sの文書であり、Apple IIgs搭載CPUとの完全一致を確認した資料ではない。Appleの機種固有タイミング・メモリ配置・shadow・高速/低速切替は別途Apple Hardware Referenceと訂正資料で照合する。未照合の数値をこの文書から決定しない。他エミュレータのコードは使用していない。

## CPU状態

主VMがCPUとゲストRAM・デバイスの可変状態を所有する。CPU実行を隔離タスクへ移さない。

| 状態 | 保持と境界条件 | 出典 |
| --- | --- | --- |
| A/B | 内部は16bitを保持。M=1時の8bit演算でBを失わない | §2.4、§7.23 |
| X/Y | 内部は16bit。X=1への遷移時に上位byteを0にする | §2.7、§7.10 |
| D | 16bit direct-page基底。低byteが0かで追加サイクルと境界処理が変わる | §2.6、§7.2 |
| S | nativeはbank 0内の16bit、emulationはpage 01。スタック命令には個別の例外がある | §2.11、§7.1、§7.21 |
| P | N/V/M/X/D/I/Z/C。Eは別に保持。E=1ではM/X=1を維持 | §2.8、§7.8、§7.10 |
| PC/PBR | PCは16bit、PBRは8bit。通常の命令fetchでPCを更新してもPBRを自動加算しない | §2.9–2.10、§3.4 |
| DBR | 通常データアクセスのbank。命令fetchのPBRと混同しない | §2.5、§3.5 |
| IRQ/NMI/ABORT/RESET | line/edge・保留時刻を区別し、命令境界とWAI/STPの状態を保持する | §2.13、§2.18、§2.21、§2.25、§7.13–7.19 |

外部入力の時刻とIRQ予定も機械状態である。保存時はホストのハンドルではなく、再開に必要なゲスト状態を保存する。

## バス境界と確定API

以下はメイン担当が確定したP1の実装契約。Sigmaの組込み語を意味しない。`GS-` / `CPU-` を接頭辞とし、一般語やIIeの旧名と衝突させない。

| 語 | スタック効果 | 契約 |
| --- | --- | --- |
| `GS-BUS-C@` | `( addr24 -- u8 )` | ゲストbyte読込み1回。I/Oの読込み副作用を含み、GS-CYCLESを1進める |
| `GS-BUS-C!` | `( u8 addr24 -- )` | ゲストbyte書込み1回でGS-CYCLESを1進める。ROM保護・shadow・I/O副作用はバス側の責務 |
| `GS-BUS-PEEK` | `( addr24 -- u8 )` | 診断・試験専用。時刻とI/O副作用を変えない。I/O領域ではthrowする |
| `GS-BUS-POKE` | `( u8 addr24 -- )` | 試験専用のraw書込み。時刻を進めない |
| `GS-TICK` | `( cycles bus-class -- )` | データ転送のないCPUサイクル数をGS-CYCLESへ加算。転送語と二重加算しない |

CPUはアドレッシングごとの有効アドレスを求め、バスは確定した24bitアドレスの1byte転送を担当する。read16/write16を一律にバンク内wrapさせる共通語にはしない。第2byte以降のアドレスもアドレッシング/命令ごとの規則からCPUが渡す。

時刻の所有者はバス/スケジューラー一箇所とする。GS-CYCLESは論理CPUサイクル数、GS-TICKSは設定済み整数時間単位で単調に進む機械時刻。bus-classは0=fast/internal、1=slow、2=I/Oとする。P1では時間単位と周期を注入できる骨格とし、正確なIIgs周期・refresh・slow同期はP2前にApple資料から確定する。暫定値を実機値として報告しない。

CPUは命令開始時のGS-CYCLESを記録し、「基本サイクル＋条件加算」との不足分だけ命令末尾でGS-TICKを進める。bus転送が目標数を超えた場合は不具合として検証し、差を負数加算して隠さない。direct/indexed、RMW、stack、分岐先取得等の内部区間はCPU-IDLEで転送間へ配置した。固定400ケースで有効転送位置・状態・総cycleを照合した範囲と、RESET先行read列などの限界は [CPU_CYCLE_PLACEMENT.md](CPU_CYCLE_PLACEMENT.md) に記録する。全命令・全pin・機種I/Oの副作用時刻を保証するものではない。

## 境界・割り込みの必須試験

- opcode/operand fetchの`PC=FFFF`、分岐の前後、PBRを変えるJML/JSL/RTLを分ける。
- absolute indexedはbankをまたぎ得る（§7.3）。IIeの16bitマスクを全アクセスへ流用しない。
- direct系はE/DL/DHの組合せを分ける。`[d]`、`[d],y`、PEIの例外を通常direct間接と同一にしない（§7.2）。
- JMP/JMLの間接表とJMP/JSR indexed indirectの間接表でbankの選択が異なる（§7.9）。
- E/M/Xの全モード、REP/SEP/PLP/RTI/XCE、8/16bit転送、A上位byte保持を試験する。
- BRK/COP/IRQ/NMIでvector、push順、PBR保存、D/Iの変化をnative/emulation別に試験する。優先順はRESET→ABORT→NMI→IRQ（§7.19）。
- WAIはI=1のIRQでも待ちを解除できる一方、STPの再開はRESET。両者を同じhalt状態にしない（§7.13–7.14）。
- MVN/MVPはbyte単位の進行と割込み再開、A/X/Y/DBRの更新を試験する。一括MOVEでゲストの途中観測を失わない。
- 10進ADC/SBCはNMOS 6502の演算/flag処理を無条件に流用しない。
- 命令内のbusアクセス順、VDA/VPAが無効な区間の扱い、read-modify-writeの書込み順も表5-7から独立に検証する。

## 256命令の対応表

[65C816_OPCODES.csv](65C816_OPCODES.csv) は00〜FFの256件で、命令名・アドレッシング・原表のcycle/byte値・条件分類・出典・試験IDを保持する。`test_id` は命令ごとの詳細試験の識別子案であり、そのIDの試験が存在する、または完全な意味論に合格したという記録ではない。`implementation=handler-added` はハンドラが実装されたことを示す。`review`の`bus-sequence-samples-match`は、公開の試験データの代表例(命令ごとに2モード×20例)で、読み書きの位置が一致したことを示す。全条件の証明ではない([CPU_CYCLE_VALIDATION.md](CPU_CYCLE_VALIDATION.md))。全命令のemulation/native M/X各組のsmokeと、選定した状態・算術・外部ベクトルの検証範囲は [../tests/cpu/README.md](../tests/cpu/README.md) に記録する。

`matrix_cycles` と `matrix_bytes` は表5-4の転記値で、実行時サイクルをそのまま決める値ではない。基準はM=X=1、条件分岐は不成立、BRK/COPはemulation、RTIはnative。即値幅・direct低byte・index幅・ページ跨ぎ・read/write/RMW・Eによる差は表5-7で命令ごとに確認して加える。`cycle_rules` は必要な照合の分類であり、加算を実装した式ではない。

注意点：原表の87（STA [d]）は2サイクルと記載されるが、同PDFの表5-7 p39・形式15は6サイクルを示す。別のWDC一次資料 [Programming the 65816](https://storage.googleapis.com/apple2gs-downloads/library/Programmanual.pdf) p401のSTA表でも87は6サイクル、M=0とDL≠0で各1追加と確認した。CSVは原表値を保持したうえで `base_cycles=6` を採用値とし、疑義を解消した。80（BRA）は原表の2に成立時の1を加える必要があるため `base_cycles=3`、82（BRL）は4で加算を重ねない。WDMのアドレッシング欄は原表のiを保持するが、命令長は2byte。表5-5のAND absolute,Xのopcode欄にも表5-4との不一致があるため、表5-5のみからコードを生成しない。

CSV構造の確認：256行、opcodeの重複なし、00〜FFの連続性、16×16原表のcycle/byte要素数一致を確認した。実装テーブルの基本cycle値も全256件をCSVと照合した。命令の中の読み書きの順番は、256命令×2モードの全512ファイルと照合した。結果と、一致しない3命令の理由は[TIMING_MODEL.md](TIMING_MODEL.md)。

RESETはWDC §2.25とProgramming the 65816表13-3に照合し、M/X/Iの設定・Dの解除、D/DBR/PBRの0化とindex高byteの0化、S高byteの01化を行う。NVZC、A、index下位とS下位は保持する。CPU-POWER-ONは再現可能な初期値を別に与える。ABORTは命令境界の受付のみで、命令途中の再試行は未実装。

## 容量と性能の判断

Sigmaの公開READMEは64bitセル、既定の辞書32 MiBとheap32 MiBを説明する。実行環境の実値はP0の実行確認で記録する。24bit空間をbyte配列とした場合は16 MiB、256byteページ・65536要素のread/write表は64bitセルで合計1 MiBになる。これは容量計算であり、全領域を物理RAMとして割り当てる仕様ではない。4 MiBのゲストRAMとROM、描画、音声、タスクコピー、辞書コードの実消費を別々に測る。

CPU単体は待ちを除いた仮想サイクル/実秒、MMU/I/O込みは別条件で測定する。達成判定には対象CPUの時刻資料とP0の合格線を使う。未達はPC/命令別実行数、バス分類、時刻、I/O/IRQのログで費用を特定する。CPU単体の等速達成はOS・映像・音声を含めた統合等速の証明にはならない。
