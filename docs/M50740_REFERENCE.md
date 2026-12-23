# ROM01用M50740実行モデルの資料対応

2026-12-23、tque 3592。ROM01のMCU RAM $0051を、実firmwareが生成する状態として扱うための命令・時計・GLUの契約。ROM内容は転載せず、私有assetをGitへ登録しない。

## 一次資料と参照実装

- [1984 Mitsubishi Single Chip Microcontroller Databook](https://bitsavers.trailing-edge.com/components/mitsubishi/_dataBooks/1984_Mitsubishi_Single_Chip_Microcontroller.pdf)、M50740-XXXSP節、印刷3-3以降。特に3-7 CPU/stack、3-8 IRQ、3-9〜11 timer/reset、3-12〜14 oscillator/port、3-27以降の個別命令表を参照した。`tmp/pdfs/mitsubishi-mcu-1984.pdf`、SHA256 `A06AA39388AA5FD2B7902BC83E486DAAE23AFF7FB54386254684EC1184B96304`。表・回路図は画像でも確認。
- [Renesas 740 Family Software Manual](https://www.renesas.com/en/document/mas/740-family-software-manual?r=1051581)、**Rev.2.00、Nov 14 2006、REJ09B0322-0200**。`tmp/pdfs/740-software.pdf`、SHA256 `3D40183E72B0F60589038553CCB8A80472E7EC5C0E101B2DE693460AB10718DB`。後年のfamily共通資料であり、M50740個別命令表と食い違う箇所は個別表を優先する。
- [MAME固定revision](https://github.com/mamedev/mame/tree/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/devices/cpu/m6502)、`m740.cpp/.h`、`om740.lst`、`dm740.lst`、`m5074x.cpp/.h`。読み始めにBSD-3-Clauseを確認した。m740はOlivier Galibert、m5074xはR. Belmont/Olivier Galibert。ローカルは`tmp/mcu-*`。仕様比較用でありコードをコピーしない。
- IIgs配線は既存固定取得の`tmp/3164-mame-apple2gs.cpp`（BSD-3-Clause/R. Belmont）と[Neil Parker資料](https://llx.com/Neil/a2/adb.html)を比較した。Neilの記述は二次資料。一次資料に相違する箇所を優先しない。

## 対象assetとaddress

選定したMCU firmwareは`roms/341s0345.bin`、3072bytes、SHA1 `97e421f5247c00a0ca34cd08b6209df573101480`、SHA256 `3AFBE899E4B4DE8013BAC5AF45CF5EE7ED7E3513F3D303FE4AD798E318964B7C`。取得・利用の記録はasset管理側へ置く。

M50740は13bit address、0000..005Fの96byte RAM、1400..1FFFの3072byte ROM。stackはpage0で、pushは現在SへwriteしてSを減算、popはSを増算してreadする。system CPUのpage1 stackとは別。上位addressのmaskと、未搭載穴の動作は別の契約であり、全8192byteをRAMにしない。

## clockとreset

個別資料3-12は通常の内部φが入力clock/4と説明する。MAMEのm5074xもclocks↔cyclesの換算は4。IIgs設定master/8の入力clockに、さらにcore divider4が掛かる。既存14M tickでは、入力clockが4tick、通常CPU cycleは**16tick**。master/8をそのままinstruction-cycle rateにしない。

I/O expander D0..DFのアクセスではφが入力clock/8になる（個別3-12〜14）。未接続と、CPUの実際のaccess timingは別。通常port E0..E9のGLUアクセスへこの遅延を勝手に追加しない。

個別資料3-11図7、PDF48を画像確認したreset確定値：

| 状態 | reset |
| --- | --- |
| DDR E1/E3/E5/E9 | 00（input） |
| FC prescaler X | FF |
| FD Timer X | 01 |
| FE interrupt control | 00 |
| FF timer control | 00 |
| PS I | 1 |
| PC low/high | 1FFE/1FFFの内容 |

SP、A/X/Y、PSの他bit、一般RAM初期内容は図7が値を指定しない。決定的な初期値を使う場合、モデル方針と記録する。MAMEのm5074x resetはFC/FDを0にしており、上の原本値と一致しないため転記しない。

RESET pinは2µs以上low。外部RESETout解除は8〜15入力clockの内部状態依存（図6と3-12）。CPU coreのreset sequence cycle数のモデルと、pinの全電気phaseが一致したとは説明しない。

## 命令、flags、cycle

PSはN,V,T,B,D,I,Z,C。TはSETで1、CLTで0。演算命令のあと自動でclearするものではなく、PLP/RTIで復元する場合を含め状態として保持する。T=1ではXが示すzero-page byteがAの代わりになる。

| 命令 | T=1時 | 追加cycle（通常表比） |
| --- | --- | ---: |
| ADC/AND/EOR/ORA/SBC | M(X)へ結果、A保持 | +3 |
| LDA | M(X)へload、A保持 | +2 |
| CMP | M(X)とoperandを比較、両方保持 | +1 |

上表は個別表と740 Software Manualの各命令注で確認する。ADC/SBCのdecimal時、N/V/Zは後年manualがinvalidと明記する。NMOS式等の具体的bitを決定的モデルに選ぶなら互換方針であり、原本が保証するflagと混ぜない。Dだけを理由にcycleを追加する注はADC/SBCの表にない。decimal演算後、SEC/CLC/CLDの前に少なくとも一命令を実行する注意がある。

branchは通常2cycle、takenで+2。page crossingによる追加cycleを持つ6502の規則を流用しない。絶対indexedのreadなどは表が固定の費用を示す。store系はread系の表をそのまま使わず個別opcode欄のcycleを読む。

JSR absolute6、special page5、zero-page indirect7。JSRが保存したPCをRTSはpop後+1して復帰する（Software Manual p83）。RTIはPS、PC low、PC highを復元し、PCに+1しない。JMP absolute3、indirect5、zero-page indirect4。後年manual p65はJMP($XXFF)を実行不可と注意する。NMOSのpage-wrap bugを保証仕様として実装せず、strict境界または明記した互換方針にする。

BRKはPC+2をpush、B=1をstackへ保存、I=1、T/Dは保持、7cycle（Software Manual p44）。外部IRQではB=0を保存する。generic6502のstatus bit5固定1をTへ混入しない。割り込み受理のcycleは命令表から機械的に増減せず、coreのentry sequenceとして試験する。

### M50740でのC2/E2とSTP

**後年family表のC2=WITを、M50740へ適用してはいけない。** 個別原本の印刷3-28（PDF65）はFST=E2、2cycle/1byte、印刷3-32（PDF69）はSLW=C2、2cycle/1byteを明記する。

FST/SLWはRC発振回路のSWoscを閉じる／開く命令（個別3-13）。IIgsの固定外部clockモデルでは、この選択状態を保持してもCPUを停止したりclock dividerを勝手に変えたりしない。E2を未定義opcodeとして停止することも避ける。正規NOPのEAと、MAMEのundocumented NOP aliasesは別で、原本の有効命令として根拠のないaliasesはstrictを維持する。MUL/DIV等の後年variant命令を追加しない。

STPは個別原本3-13に実動作が説明される。実行時にFC=FF、FD=01、Timer X prescaler入力をoscillator/16へ強制しoscillation停止。interruptでoscillationを再開するが、Timer X overflowまで内部φは停止して発振安定を待つ。resetだけで復帰する簡略模型とも、interrupt即時に通常cycleを再開する模型とも違う。選択した論理時刻モデルでSTP、wake、stabilizationを状態として分ける。

## MCU割り込み

個別原本3-8（PDF45、`tmp/pdfs/m50740-irq-clear.png`）を画像確認。

| source、優先順 | vector low/high | request / enable |
| --- | --- | --- |
| RESET | 1FFE/1FFF | mask不可 |
| CNTR | 1FFC/1FFD | FE bit7/6 |
| Timer X | 1FFA/1FFB | FF bit7/6 |
| Timer1 | 1FF8/1FF9 | FE bit5/4 |
| Timer2 | 1FF6/1FF7 | FE bit3/2 |
| INT（BRK） | 1FF4/1FF5 | FE bit1/0 |

CNTR/INT pinのhigh→lowでREQがset。timerはzero到達でREQがset。REQとIEとPS I=0が揃うと受理し、選択したREQを**自動clear**することを原本本文が明記する。IE offでもREQを保持する。softwareでREQをclearできるがsetできない。FEの全REQをwrite0clear/write1保持と扱い、FFのTimer X REQも同様。MAMEのlevel風INT解除、受理時clear無し、FE timerREQのsoftware set可能な式は、この一次契約と相違する。

machine側でsource選択と受理通知を用意し、CPUentryが選択sourceのackを返す。MCUのIRQはmain65816のIRQと別線であり、MCUがGLUへdata/statusを書いて初めてmain側の条件が変わる。

## timerとport

個別3-9図4、3-10図5を画像確認。oscillator/16をtimerの基準入力とし、prescaler周期はlatch=nならn+2入力。Timer1/2はprescaler共用。timerは8bit countdownでzero到達時にREQをset、次cycleにlatchをreloadする。prescalerとtimerの両方へ無説明に+2を重ねない。reload phaseを省略する場合は互換モデルとの差として記録する。

Timer X modesは00timer、01pulse output（zeroごとCNTR反転）、10CNTR event count、11CNTR low期間だけosc/16をcount。FF bit5=stopは全modeを止める。primaryはprescaler/timerへ0を設定しないよう注意する。未対応modeや0の処理を単なる成功no-opにしない。

**Timer Xの通常timer00もoscillator/16である。** 個別3-9右列のTimer mode(00)本文とMAMEの`recalc_timer`が一致する。IIgsの入力oscillatorが1clock=4 GS ticksなら、Timer1/2とTimer X timer00はいずれもprescaler出力刻みが`(prescaler+2)*64 GS ticks`。`(prescaler+2)*4`へ短縮しない。STPでoscillator/16を強制する説明は、通常のTimer X timer00がoscillator直結という意味ではなく、別mode選択を一時的に迂回する契約である。

port読値はinput bitには外部pin、output bitにはport latchを返す。DDR=1 output/0 input。DDR writeで新しくoutputになったpinも、保持latchから出力状態を更新する。read-modify-writeがDDRやSTBに作用するため、最終のregister値だけでbus副作用を省略しない。

## IIgs GLU配線

以下はMAME IIgs配線とNeilのGLU表による論理契約。物理波形の全phaseを測定した記録ではない。

- P0はGLU data bus、P2低bitはGLU selector、P2 bit4はSTB。STB lowのaccess期間にP0全bit outputならMCU→GLU write、input側ならGLU→MCU read。単純なP0 latch readとGLU readの副作用を区別する。
- P2 bit5はmain65816 reset。IIgs側pull-up20でinput初期状態でも解除側。falling/risingでassert/deassertを扱う。
- P3 bit3はADB host output、P2 bit7はADB受信。inputとhost output、deviceのopen-collector出力を合成してbus levelを作る。hostだけで架空device responseを作らない。
- ROM01のIIe keyboard非接続時のMAME input方針はP1=FF、P3=07。P2 bit6はROM01では40。これらは無入力環境の参照方針であり、全機種のpin実測値ではない。

| MCU selector | 内容・副作用 |
| --- | --- |
| 0 | keyboard data、MCUwriteでmain key strobe |
| 1 | command。selector4 read後のreadでcommand-full解除 |
| 2/3 | mouse X/Y。X writeでmouse-full |
| 4 | MCU側KGS。bit7 mousefull、6 commandfull、5 datafull、4 keystrobe、0 anykeydown。readで次command-readのackをarm |
| 5 | any-key-down |
| 6 | modifier |
| 7 | MCU→main data。writeでdatafull/IRQ更新。CPU側C027read→C026readでdatafull解除 |

main側IRQは既存のGLU full/IEにより計算する。HLEが先回りしてcommand完了や応答byteを注入する経路は、実MCUが処理する経路と二重に動かさない。MCU RAM $0051はこのfirmwareの実行とevent進行から生成し、ファイル内容のbyteや定数で代用しない。

## 試験の基準

CPUの手製命令列・flags・cycle期待値は一次命令表から作る。ROMbytesやopcode使用集合を仕様の代わりにしない。timerはreset、下降edge、IE offでpending保持、software clear、ack auto-clear、prescaler/reload境界、STP wakeを個別に試験する。GLUはP0DDR切替、STB、selector4→1のcommandack、CPU側status→dataackを別々に確認する。

後年family共通表、M50740個別表、MAMEモデルに相違がある場合、上記の優先順位と採用理由を保つ。ROMが先へ進んだことだけで、実機タイミング全体や外部ADB device通信を受入済みと説明しない。


R-portの未接続入力とphi/8追加周期、P2.5のboard reset範囲の追加照合は[LANGSEL_REFERENCE.md](LANGSEL_REFERENCE.md)に記録。MAMEの未接続入力00を実機保証と混同しない。採用判断はtque3599。
