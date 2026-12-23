# Virtual block の一次資料と外部 ABI

作成: 2026-12-23、タスク3630。独自slot firmwareの設計資料であり、Appleのfirmwareコードを移植するものではない。採用した仮想registerは [VIRTUAL_BLOCK_DESIGN.md](VIRTUAL_BLOCK_DESIGN.md) に分離する。

## 参照資料と照合箇所

| 資料 | 使用箇所・位置 |
|---|---|
| [Apple IIGS Firmware Reference、Cortland Beta 1986-10-24](https://mirrors.apple2.org.za/Apple%20II%20Documentation%20Project/Computers/Apple%20II/Apple%20IIGS/Manuals/Cortland%20Documentation/Volume%202/v2_01_AppleIIGSFirmwareReferenceManual.pdf) | 第7章、特に7-2/PDF28、7-6/32、7-7/33、7-9〜11/35〜37を原本画像でも確認。署名、entry、call/return、status/DIB。D-16はBRAM read/write vector、G-8とG-13は起動設定 |
| [SmartPort Extensions v00.20、Ray Montagne、Apple Computer、1986-03-17](https://www.brutaldeluxe.fr/documentation/cortland/v3/SmartPort%20Extensions%20-%20Ray%20Montagne%20-%20v00.20%20-%2019860317.pdf) | pp6–7のboot手順。p7は原本画像でも確認。初期草稿として扱い、Betaのcall ABIと突き合わせる |
| [ProDOS 8 Technical Reference Manual](https://mirrors.apple2.org.za/ftp.apple.asimov.net/documentation/os/prodos/Apple%20ProDOS%208%20Technical%20Reference%20Manual.pdf) | §6.3、再構成PDF114のCnFC〜FF表を画像でも確認。スキャン原本ではなく組版し直した資料である |
| Apple IIGS Toolbox Reference Volume 1 | ローカル `tmp/pdfs/iigs-toolbox-volume1.pdf`、14-9〜12、PDF665のWriteBParamと666の表。PDF665画像でtool numberは$0B03と確認（OCRの0803は誤読） |
| [Apple IIGS Toolbox Reference Volume 2](https://storage.googleapis.com/apple2gs-downloads/library/Apple%20IIGS%20Toolbox%20Reference%20Volume%202.pdf) | 24-4/PDF482とA-2/PDF650を原本画像確認。ROMtoolのstartup firmware初期化、application StartUp、TPT構造。A-4〜5も本文照合 |
| Apple IIGS Hardware Reference 第2版 | 印刷185〜187/PDF209〜211の原本画像。CnXX enable、CFFF disable、MSLOT、card screen-hole RAM |
| [Apple IIGS Technical Note #18](https://apple2.gs/technotes/tn-iigs-018/) | ROM03より前ではReadBParam($27)=0がAppleTalk、非zeroが外部card側となる公式サンプル |
| [固定MAME apple2gs.cpp](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/mame/apple/apple2gs.cpp) | read_slot_rom/write_slot_rom/c800_r/c800_w。slot latchの互換モデル比較。一次資料とは呼ばない |

取得資料SHA256: Firmware Beta `8727F7296D2ADDEF2960F3F149FF4010F15AF8AEEC6E40468E122DA371A0CC40`、Extensions `B822E7BE1319FB53F7B90ACE5D93D166A90061DDA49C7B0FE15A17D8E8AFD435`、ProDOS `D82965D865557730323115A79EC150C5449F13A335C258273DCB0171FA692FF8`、Toolbox Volume2 `9852C9E13B0B6EE275F4556BFE18F3F0CD30E6B302C511B249A7F993352B2431`。PDFやROMの内容を配布物へ含めない。

## Slot firmware の識別

slot nのCn01=$20、Cn03=$00、Cn05=$03、Cn07=$00がSmartPort識別。CnFBのbit7がextended対応、bit1がSCSI、bit0がRAMcard、その他は予約。独自block deviceはextended対応だけを示す$80とし、SCSIカードやRAMcardを名乗らない。

CnFFはProDOS entryのlow byte。ProDOS entryはCn00+CnFF、SmartPort entryはその3byte後。extended対応driverはstandard callも処理する。CnFC/FDは容量16bit little endianで、$0000ならSTATUSで容量を得る。今回65534blockならFE FF。

ProDOSのCnFEはbit7 removable、6 interruptible、5〜4 volume数、3 format、2 write、1 read、0 status。bit0/1は必須。単一の固定RW deviceでformatを提供しない初期モデルは$07。媒体readonlyは実行時status/errorにも反映する。

## ProDOS block entry

| bank00 zero page | 内容 |
|---|---|
| $42 | command: 0 STATUS、1 READ、2 WRITE、3 FORMAT |
| $43 | unit: bit7 drive2、bits6〜4 slot。slot7 drive1は$70。low nibbleはdriver識別に使わない |
| $44/45 | buffer pointer16bit、bank00 |
| $46/47 | block number16bit LE |

STATUSはA=0/C=0、X=容量low、Y=容量high。READ/WRITEは512byte。失敗はC=1/A=error。最低限のエラーは$27 I/O、$28 deviceなし、$2B write protected。SmartPortの$2D等をそのままProDOSへ返すときは呼出側との整合を検証する。format非対応をCnFEで明示し、勝手な成功にしない。

## SmartPort call と return

| 項目 | standard | extended |
|---|---|---|
| 呼出 | JSR entry | JSR entry（JSLではない） |
| inline command | command | command OR $40 |
| inline parameter-list pointer | word、bank00 | longword **4byte** |
| buffer pointer | word、bank00 | longword **4byte** |
| block number | 24bit LE | 32bit LE |
| inline領域を越えるreturn調整 | saved RTS addressへ3加算 | saved RTS addressへ5加算 |

E=1、D register=0、DBR=0で呼ぶ。native callerも環境を保存してemulationへ切り替える。35byteの空stackをcallerが確保する。絶対zero pageへの転送は一般には使えない。原本にSP下位byteの最小値やpage1 wrap禁止という明文はない。stack-relative addressingでpage1境界を越える場合の扱いは実装側で検証し、35byte要件だけを根拠にnowrapを追加条件として断定しない。

成功はA=0/C=0、失敗はA=error/C=1。D flagはclear、I flagはentry時を保持する。device→host転送ではX=bytecount low/Y=high、逆方向のXYは規定しない。したがってReadBlock成功はX=0/Y=2。標準Statusは4、extended Statusは5、controller Statusは8、DIBは25/26byte。図7-7は8bit Acc/X/Yだけを記載し、隠しA上位Bの破壊許可を明記していない。実装はBも保全する。

## unit、status、DIB

SmartPort unit0はcontrollerを指し、STATUS/INIT/CONTROLで使用する。データdeviceはunit1から。今回の一台はguest unit1、内部backend unit0へ変換する。mailboxのunit0をSmartPort controller0と混同しない。

unit0のSTATUS code0は8byteで、先頭が接続device数、後続7byteは予約。unit1のSTATUS code0はgeneral status1byteと容量3byte（extendedは4byte）。general statusはbit7 block、6 write allowed、5 read allowed、4 online、3 format allowed、2 write protected、1 interrupting、0 character open。固定RW mounted/no-formatは$F0、readonly mountedは$B4となる。

STATUS code3はDIB。順序はstatus、容量3/4byte、ID文字数1byte、ID16byte、type1、subtype1、version2。IDは7bit ASCIIで余りをspace埋めする。type=$02/subtype=$A0は非removable hard disk/extended対応として表に定義される。資料のDIB欄名「Block Size」は512byteというsector長ではなく、直前STATUSと同じ**block数**である。STATUS code1/2を提供できなければ$21を返す。

| SmartPort error | 意味・初期モデルでの用途 |
|---|---|
| $00 | success |
| $01 | command不正・非対応 |
| $04 | parameter count不正 |
| $11 | unit number不正 |
| $21 | status/control code不正・非対応 |
| $22 | control parameter list不正 |
| $27 | I/O失敗、host allocation等 |
| $28 | controllerはあるがdrive非接続 |
| $2B | write protected |
| $2D | block number範囲外 |
| $2F | deviceに媒体がない/offline |

unit1が存在し媒体だけ外れた状態は$2F、構成に存在しないunitは$11とするのが今回のモデル。媒体backendのerror番号を直接guestへ露出しない。

## Boot と slot ROM latch

Extensions pp6–7はMSLOT($07F8)に$Cnを置き、block0を$000800へ読み、[$0800]=$01かつ[$0801]≠0を検査し、X=$n0で$000801へ渡す。AutoScan由来の失敗（ZP word $00=$Cn00）は$FABAへ進み、次slotの走査を続ける。手動boot失敗はI/O hooksをsystemへ戻し、text/error表示後BASICへ戻る例であり、単純RTSではない。

固定MAMEでは外部CnXX read/write双方が、未獲得の場合だけC800 ownerを選択する。既存ownerを他slotアクセスで奪わず、非搭載slotアクセスも保持する。CFFF readは旧ownerのbyteを返してから解除、writeは旧ownerへ配送してから解除する。INTCXROM有効時には外部ownerを解除しない条件もある。この詳細はMAME互換方針であり、物理カード全種類のbus競合を保証するものではない。内部C3によるINTC8選択は既存MMUが担当し、card側で無視しない。

Hardware Reference p186はCFFFへのaddress参照で全cardのexpansion-ROM latchをdisableすると説明し、read限定とはしない。firmwareは先にMSLOTへCnを記録してからCFFFを参照し、次のCnXX命令で自分のROMを再選択する。first-one-winsという競合解決そのものはMAME側の選択であり、この一次回路図が保証する仕様とは分ける。

p185はCnXXにaddress参照すると/IOSELがactiveとなりcardのlatchをsetすると説明する。ここにもread限定の条件はなく、writeでも選択するMAMEとの一致を確認できる。

## 起動設定とBRAM

Firmware Beta G-8の表はslot7=Built-in AppleTalk、Startup=Scanを記載する。ただし2026-12-23の選定ROM01実行では、blank PRAMから3M命令後にRTC PRAM[$27]=1、[$28]=0、C02D=$80を観測した。実ROMの既定はこの実行ではYour Card/Scanであり、Beta表の値をROM01の既定と断定した初版説明を訂正する。G-13は電源投入時にBRAM checksumを検査し、失敗すればUS標準設定をE1のbufferへ作る。D-16のTOREADBRはchecksumだけでなく値の範囲も検査して既定値へ戻す。先行してMMU bit7を設定するだけでBRAM設定保存を代用しない。

Toolbox Vol1 Table14-3はparameter $27=slot7 internal/external、$28=startup slot、$FC..FF=checksumと定義する。WriteBParam($0B03)は次bootの既定設定を変更し、現在の設定を直接変えない。ReadBParamは$0C03。WriteBRam($0903)は252byteを受け取りchecksum4byteを生成する。TN18により旧ROMの$27=0はAppleTalk、外部設定は非zeroと確認できる。今回Your Cardは1、slot指定は7として正規tool経由で設定し、再boot後にC02D/実際のslot scanを追う方法を推奨する。Scanの符号値はここで読んだ一次表に明記がないので、ROMのReadBParamで既定値を取得して維持する。

正規toolにchecksum生成を委ねれば、非公式なraw checksum式や他機種PRAM形式を推測で実装せずに済む。Toolbox Vol1 p1-2にはProDOS16 boot時のTool Locator初期化という説明もあるが、より詳しいVol2 A-2はROM TPT pointerがfirmwareによりpower-up/warmbootで初期化され、24-4はstartup firmwareがTLBootInitで全ROMtoolを初期化すると明記する。A-4のactive TPT pointerはE103C0、dispatcher領域はE10000。ROM待機状態の実traceとこのpointerを照合し、初期化済みの根拠を取ったうえで正規toolを呼ぶ。

toolを直接呼べる初期化条件が成立した場合はnative E/M/X=0でXにcall番号を置きJSL $E10000。WriteBParamはPEA data→PEA parameter referenceの順でpushし、resultはない。ReadBParamはPEA 0(result word)→PEA reference、call後PLAでlow byteの値を得る。application startup順はTLStartUp($0201、引数なし)、MMStartUp($0202、PEA0のresultをPLAでuserIDとして保存)、MTStartUp($0203、引数なし)。ただしMMStartUpはvalidなMM block外のprogramで$0207 idErrになり得る（Vol1 12-17）。rawRAM診断programではこの条件をerror/traceで確認する。TLStatusは常にtrueという仕様なのでstartup確認の代用品にしない。applicationからTLBootInit/MTBootInitを呼んではならない。

TOWRITEBRのvector位置保証だけを理由に、内部BRAM bufferを直接変更する方法は採用しない。Firmware D-17はE1 BRAM bufferの変更をmiscellaneous tools経由だけと明記し、AppendixHもbufferの固定addressやM/X/DBR条件を公開しない。TOBRAMSETUPはcarry clearならslot設定を反映、setなら反映しないが、これも内部buffer位置保証を追加する記述ではない。

system ROM改変、内蔵ROM readの外部偽装、startup処理の強制skipは採用しない。GS/OSが一般SmartPort driverを通して使うかは、実媒体boot後にdevice列挙・standard/extended call trace・read/writeを記録して検証する。ABIが一致するだけでGS/OSの起動成功を保証した扱いにはしない。

### 選定ROM01での正規Tool実行結果

3635で媒体なし3M命令後の実行を調べた。ROMはFE000Dからdispatcher E10000..0Fへ16write、FE0018/FE001FからTPT pointer E103C0..C3へ4writeを行った。TPTは00FE012F、dispatcher targetはFE00AF。初期化済みという判断はこのtraceによる。

独自193byteのnative guest programをbank02に置き、通常CPUのJSLでTLStartUp、MMStartUp、MTStartUp、ReadBParam($27)、WriteBParam($27=1)、再Readを呼んだ。MMStartUpのみ$0207 idErr、他はcarry clear/A=0、readのresultwordは前後とも1。MMStartUpの失敗を初期化成功と扱わない。raw programはMM blockへ登録していないが、設定読書き自体は成功した。resultwordをpopした最終Sは1FFF、診断stubは88795命令/error0で独自STPに到達した。

Tool成功後のPRAM256byteを新規private fileへ保存し、別processでRTC初期化直後に注入してfresh bootした。3M命令/error0、ROMのC02D write8回/最後80、$27=1/$28=0を確認。snapshot SHA256は99026725FDAECABE5364E0B5F47D23535B7CAD60638A3E09235F14A0E763E849。checksumは正規Toolが生成し、hostで式を推測していない。全src/runner/probe/ROM/MCU/Sigma/PRAMの前後指紋は一致。privateの再現手順・ログは`build/pram-probe-3635/RESULT.md`に保持する。任意のBRAM設定やOS起動全体の検証へ広げない。
