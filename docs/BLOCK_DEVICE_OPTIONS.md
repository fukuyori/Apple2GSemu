# OS用block機器の方式比較

2026-12-23。**レモンが「推奨で」と回答し、案1（独自SmartPort互換virtualblock＋guestfirmware）を採用した。** 実装は3630〜3633で進める。以下の比較は判断時点の記録。

ROM01は無drive IWMを実行して「Check startup device!」画面まで到達した。ここからOS媒体を接続する方式を比較する。実装はこの文書に含めない。

## 既決定と今回の判断

[SPECIFICATION.md](SPECIFICATION.md)、[IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md)、[PROGRESS.md](PROGRESS.md)を検索した結果、承認済みなのは**OS用block機器先行、2IMGのProDOS順媒体候補、3.5-inch後続**という順序と対象である。`src/storage.fs`のSmartPort／block互換層の範囲は決める必要があると記録されている。独自virtual slot／guest driverか、CFFA等の実card互換かを選んだ記録は見つからない。

初期scopeは拡張カード全般を対象外としている。従って既存方針の再承認は不要だが、**block機器をゲストへ見せるarchitectureとfirmwareの忠実度**は新しい判断になる。CFFA ROMが既に存在すること自体を、CFFA採用の承認と読み替えない。

## 比較

| 項目 | 案1：独自virtual block機器 | 案2：CFFA 2.0互換card |
| --- | --- | --- |
| ゲストからの入口 | 独自slot firmware／guest driverからSmartPort等のblock APIを提供 | 提供済みCFFA firmwareをゲストCPUで実行 |
| ホスト側 | status／read／write／error／capacity等を定義したvirtual interface | CFFA slot ROM、EEPROM、ATA registerとdata latch、status／command等 |
| 実機card再現 | 特定製品の電気interfaceは再現しない | CFFA製品のinterfaceとfirmware依存挙動を支持範囲へ追加 |
| 初期scopeとの関係 | 既定block互換層に近い。互換層の仕様を新設する | 拡張カード対象外から、一種類を明示的に対象へ追加するscope変更 |
| source／素材 | 独自のguest codeと公開API仕様。追加の製品ROMに依存しない設計が可能 | 私有CFFA ROM、製品manual、ATA／slot契約が必要 |
| 検証上の重点 | 新規driverのABI、boot、GS/OSのdevice認識とerror処理 | 既存firmwareの命令実行、card状態機械、ATA応答、EEPROM設定、boot |
| 実機firmware重視 | system ROM01は実行するが、block入口は独自コードになる | system ROM01とCFFA card ROMの両方を実行できる |

案1もdisk imageを配列へ読むだけでは起動できない。ROMのslot検出、boot入口、ProDOS／SmartPort呼出し、GS/OSからの利用に必要なguest側契約を作る。host trapを使う場合、その入口と支持範囲を文書化し、物理controllerを実行したとは説明しない。

案2もCFFA ROMをslotへ置くだけでは動かない。CFFA firmwareが期待するcard IOとATA機器を実装する必要がある。既存guest firmwareを使える利点と、追加hardware互換範囲の両方を判断する。

## SmartPortという名称の区別

Apple IIgs Firmware Reference Beta 10/24/1986、Chapter7はSmartPortをslot5のblock driver拡張として説明し、外部disk portへのcommand転送と、device-specific driver経路を区別する。既存private資料`tmp/pdfs/iigs-firmware-cortland.pdf/txt`を再読した。

SmartPortのguest呼出しABIを支持するvirtual slotと、IWM／disk portの信号・packetまで支持する物理SmartPort互換deviceは同じ実装ではない。案1の「SmartPort互換」はどちらを支持するか明記する必要がある。本比較の案1は、独自virtual interface／guest firmwareによるblock APIを指す。実disk-port packet backendを選ぶ場合は第三の方式として別設計する。

どちらもsystem ROM01を改変せず、実slot検出とboot処理を実行する設計にできる。案1を選ぶことを、system ROMを飛ばしてOSへ直接jumpする許可と解釈しない。

## 提供済みCFFA ROMのidentity

[固定MAME revision](https://github.com/mamedev/mame/blob/8d21d5fd131a4382efb0144ca76be77fc57e3c14/src/devices/bus/a2bus/a2cffa.cpp)（BSD-3-Clause、R. Belmont）、cache `tmp/block-a2cffa.cpp`を読み取り照合した。ローカルassetを読み取りでhash計算し、両方が定義の4096byte／SHA1と完全一致した。ROM byteは出力・転載していない。

| 私有ファイル | 対象CPU系統 | SHA1 |
| --- | --- | --- |
| `roms/cffa20eec02.bin` | 65C02 firmware。IIgsの65C816にも対応する側 | `080FF88F19DE22328E162954EE2B51EE65F9D5CD` |
| `roms/cffa20ee02.bin` | 6502 firmware | `D600692ED9626668233A22A48236AF639410CB7B` |

SHA256は順に`A08CB25AD80054649EE5FCB620E01ED56F025ACB28C753BC28DD187A1D149CAB`、`3D7F6918F9AF3828F5A6299299A817DF0D354EE62E547BC0238755DE66162A88`。

[製品manual v2.11](https://dreher.net/projects/CFforAppleII/downloads/CFFA_Manual_2.11.pdf)はfirmware2.0のCPU variant、4096byte形式、IIgsでの65C02側利用を説明する。CFFAはProDOS／SmartPort driverを持つCF／IDE cardであり、CFFA3000と同じ製品として扱わない。hash一致はidentity確認であって、ROM再配布の許諾確認ではない。MAME sourceのBSD licenseがROM本体へ自動的に及ぶとは解釈しない。

## CFFAで追加される具体的な機能

固定MAMEはCnXXにslotごとのROM領域、C800領域にaux EEPROMを見せる。C0n0でATA data highをlatchし、C0n8でlowと合わせて16bit転送、残るATA command/status registerも中継する。EEPROM write-protectと設定永続化も持つ。現在のMMUは外部slot ROMをfloatingとして返すので、案1／2のどちらでもslot ROMとC800選択の接続を追加する必要がある。

MAMEは起動時にEEPROM defaultの一部を変更して複数deviceの探索数を広げる。これはそのemulatorの設定方針であり、今回提供されたROMを無説明にpatchする理由にはしない。原本ファイルはread-only、必要なEEPROM設定は機体の作業stateとして分離し、採用内容を記録する。

CFFAのATA sector配置と2IMG containerは同じ形式ではない。container headerをATA sector0へそのまま見せず、payloadのLBA mapping、容量、CFFAが期待するpartition構成を仕様化してから接続する。媒体を初期化し直してbootを試す案は採らない。

## 媒体候補の再照合と保全

`disks/System Software 6.0.1 Harddisk (1989)(Apple).zip`を読み取りで再hashし、[ASSET_VALIDATION.md](ASSET_VALIDATION.md)と一致した。ZIP SHA256 `D6CCE08A10E70AAD3611ADAFB054C38E338F84A0D55D0E2E53ED9707674119A2`。内包2mg SHA256 `0987514DF50A66EDA2F9DCB1256FCDC9F49238F3A6CDDA0F1E703D6B85D500AF`。

2IMG headerはProDOS順、65534blocks、payload offset64、payload長33553408bytes。今回はhashとheaderを再照合し、全filesystem修復やOS実行時versionの判定は行っていない。OS/Finder/Synth Labファイル存在は既存asset調査の記録であり、起動成功の代わりにはしない。

実装時は元ZIP／2mgを保全し、読み取り基点と書込み先の作業copy／overlayを分離する。選択した方式のguest writeを元媒体へ戻す許可とは扱わない。ROM／OS／ゲームをGitへ登録しない。

## レモンへの判断案

初期scopeと既存block先行方針を優先するなら、**案1を推奨**する。ただし独自guest driverを作る設計判断と、その互換検証が必要であることを説明する。実card firmwareを動かす忠実度を優先するなら案2が適し、CFFA一種類を対象へ追加することへの承認を得る。

確認する内容は「block先行でよいか」の再質問ではなく、**独自virtual block interfaceか、CFFA実card互換まで対象に広げるか**である。これは現在の記録で方式まで決定済みではなく、レモンのarchitecture／fidelity判断に当たる。回答後、slot、device数、容量・書込み保全を選択案の具体設計として固める。

本書は方式比較のみ。どちらもboot済み、GS/OS対応済み、CFFA card対応済みとはしない。
