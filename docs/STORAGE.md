# 仮想block機器

slot7の独自guest firmwareが通常のCPU命令とbusを通してmailboxを操作する。実CFFAカードの再現ではない。外部ABIは[VIRTUAL_BLOCK_REFERENCE.md](VIRTUAL_BLOCK_REFERENCE.md)、設計は[VIRTUAL_BLOCK_DESIGN.md](VIRTUAL_BLOCK_DESIGN.md)、媒体の保全は[MEDIA.md](MEDIA.md)を参照。

## 接続

coreのロード、通常の`GS-MACHINE-DEVICES-RESET`だけでは接続しない。媒体のmount後、CPUの起動前に`GS-MACHINE-STORAGE-POWER-ON`を明示して、slot ROM、C800 latch、mailboxを初期化・接続する。ROMによるslot設定の読込みはそのまま行う。選定ROM01はblank PRAMからYour Card/Scanを設定する動作を観測した。保存済みBRAMを与える場合もslot7が外部cardかを確認する。

`GS-STORAGE-RESET`は実行中commandをcancelし、媒体とCOWを保持する。`GS-MEDIA-UNMOUNT`は世代番号を更新する。submit後に媒体が交換された場合、完了は$2Fとなり交換後の媒体には書かない。失敗したmountは既存媒体の世代も維持する。

## Mailboxの状態遷移

port表は設計書を参照。書込みはFIFO reset、512byte入力、unit/LBA設定、command2、busyが解除されるまでpoll、error確認の順。読込みはFIFO reset、unit/LBA設定、command1、poll、error確認、512byte出力の順。command0は媒体のonline状態を返し、FIFO出力は作らない。

command受付時のunit/LBA/媒体世代/書込み512byteを捕捉し、1 GS tick後のscheduler eventで完了する。guest RAMへのhost DMAは使わない。guest側firmwareが512byteを転送する。commandの1tickは仮想機器の仕様で、物理driveの速度ではない。

busy中にcommand、parameter、FIFO data、FIFO resetを書いた場合、およびdataを読んだ場合はprotocol違反をlatchし、完了を$27としてCOWを更新しない。short write、FIFOの方向違い、513byte目のaccessも$27。status/error等のreadはpollに使用できる。C0F8/F9はmailboxの対象にせず、既存FPI経路を通す。

判定順はprotocol $27、媒体世代変化 $2F、unit $11、command $01、media結果。media結果はunmounted $2F、range $2D、locked $2B、allocation $27。scheduler slot不足はhostの例外で停止し、busyやcommandを変更しない。

## Guest firmware

`GS-STORAGE-FIRMWARE-BUILD`は独自コードをCnXX256byte/C8002048byteへ書き込む。コード領域を節約するため、本体は`src/storage-firmware.fs`のバイト列だけを持つ。ソースは`src/storage-firmware-source.fs`で、変更した時は`scripts/build-storage-firmware.ps1`で作り直す。両者の一致は`test-storage-firmware.ps1`が確かめる。system ROMや既存card firmwareは取り込まない。boot entry C700、ProDOS C780、SmartPort C783。CnFC/FDは0としてSTATUSで容量を取得する。CnFE=07でread/write/statusを広告し、formatは広告しない。

SmartPortはstandard/extendedのSTATUS/READ/WRITE、controller unit0のINIT、CONTROL0 resetを扱う。controller STATUSは常に接続device数1の8byte、unit1のSTATUS/DIBは媒体のonline/readonlyと容量を返す。媒体なしでもdevice自体は残り、online bitをclearする。DIBはtype02/subtypeA0、IDは`Virtual Block`、version0001。READ/WRITEの512byteはすべてguest命令でbusへ転送する。上位byte非zeroの32bit pointerは$27とし、黙って24bitへ切り詰めない。

callerは原本の契約に従い、有効RAMのparameter/bufferと35byteの空stackを用意し、転送先が使用stackを破壊しないようにする。ROM/I/O/active stack等の不正pointerを一般的に検出して$27へ変換する機能は提供しない。通常busの例外やI/O副作用をhost側で成功に置換しない。INIT/CONTROLは作者試験、独立ABI試験は有効RAMへのSTATUS/DIB/READ/WRITEを中心とする。

ProDOS unitのlow4bitは無視し、slot7/drive1を選ぶ。ProDOSのerrorはunit/offline→28、write-protect→2B、その他の失敗→27。SmartPortは各詳細errorを保つ。ProDOS16bit STATUS容量に入らない媒体は$27とし、容量を丸めたり切り捨てたりしない。SmartPortは32bit容量を扱う。

scratchは空stackを使う。page1境界を跨ぐ全S位置を扱い、DP register/DBR/hidden B/Iを保全し、decimal D flagはclearする。PLB等のwide stack操作はpage境界を避けるhelperを使う。inline command/parameter pointerの取得はcallerのbank00内16bit wrap、data/parameterのextended転送は24bit bank carryとして分離する。inline helperはDPを一時使用して復元し、zero pageを書き換えない。通常の戻りは、CnXXのRTS(C7F8)で終わり、C800は選択したまま残す。ほかのcardは、使う前にCFFFを読んで解放する。**2026-12-26に変更**: 以前はCFFFに置いたRTSで終わり、その取得でlatchを解放していた。IRQを戻した後なので、CFFFの直前でIRQを受け付けると、受付の空読みがCFFFを読んで解放し、復帰した時にRTSが消えて00(BRK)を実行した。Lemmingsがロゴの画面で止まることから見つかった。起動時の出口はIRQを止めたまま通るので、CFFFのRTSを使い続ける。boot内部で公開ProDOS entryを呼ぶ箇所はCnXX thunkを経由して再獲得し、最終boot成功は0801へ移譲する。

公開ProDOS/SmartPort入口はCFFF参照前にMSLOT($07F8)へC7を設定する。Hardware Reference印刷186の共有規則に従い、割り込んだdeviceはMSLOTから元cardを再選択する。BOOTで一度設定するだけでは、OSが別slotを呼んだ後の値が残る。body中は既存のPHP/SEIでIRQを保留し、return時に元のIを復元する。非準拠ISRがCFFFで解除したまま戻ることまで、card側の契約として成功へ変えない。

## 検証コマンド

```powershell
pwsh -NoProfile -File scripts/test-storage.ps1
pwsh -NoProfile -File scripts/test-storage-independent.ps1
pwsh -NoProfile -File scripts/test-slot.ps1
pwsh -NoProfile -File scripts/test-storage-firmware.ps1
pwsh -NoProfile -File scripts/test-storage-guest-independent.ps1
```

mailbox試験は合成媒体を使用し、FIFO全512byte、COWとbaseの差、期限前の書込み禁止、busy中の違反、error、reset時のcancel、bank00/E0のI/O経路を検査する。guest firmwareと実OSの結果は、これらのhost側試験と区別して起動診断へ記録する。

作者FW70436、slot/helper6175、独立guest417386検査が成功した段階。guest命令のstack bus writeを測定し、caller JSR frameを含む最大使用量はREAD35byte/WRITE33byteだった。FWはC800側2045byte、CFFFのRTSを除く上限2047byteに収まる。独立試験ではLCのRAM readを使ったFFFB callerの標準/拡張inline wrap、synthetic system ROM全byteの保持も検査した。旧24bit fetchと同じ意味のprivate helperでは実際にbank010000を読んだcounterexampleを採取した。これは旧binaryの再実行ではなく、独自生成firmwareだけを一時変更した機構の再現である。

SHR接続前の段階では、選定実媒体と正規Tool保存PRAMを使うROM起動が、block0→0801→READ39/STATUS1まで進み、0074A4→E007F7writeの表示同期で`GS-VIDEO-UNSUPPORTED(-4520)`に停止した。その後SHRを接続してSystem6.0.1起動画面を取得したが、OSデスクトップの検証は3119で継続する。媒体とCOWのAPI、guest ABI、boot sector移譲、OS全体の互換性を同じ完了条件にしない。

### 実OS割り込みのMSLOT回帰

SHR接続後、READ328/command366でC800命令取得が崩れた。初回不整合guardとCFFF専用ringにより、21795578命令/CE9C復帰直前にMSLOT=C5、C7C6の公開入口とFFBA61のROM処理がともにその値を使い、owner0になったことを記録した。public入口にMSLOT更新がなかったのが原本契約との差で、CFFF前の5byte追加で修正した。Cn内16byteに収まり、拡張ROM2045byte/最大stack35byteは変わらない。

独立IRQ試験8585検査は、SP/PD・C7入口/C8入口/body要求/末尾要求・健全ISR/MSLOT準拠ISRの16ケースで正常READ512、I/S/DP/DBR/Bとowner復帰を確認する。2026-12-26に、戻りの命令の直前で受け付ける4ケースを足した。変更前のfirmwareでは、CFFFで不合格になる。同じ準拠ISRを修正前FW snapshotで動かすとMSLOT=C5→owner0の反例になる。CFFFだけを読み再選択しない非準拠ISRのストレス例とは分けてprivate logに保持した。実OSの修正後停止位置はROM診断で追跡する。

### 転送ループの高速化（3659）

COPY専用helperは、stack上のpointer wordが連続するS.low<=F4のとき65816のstack-relative indirect indexed命令を使う。F5..FFでは16bit stack wrapを保つ従来helperへ戻る。parameter/inlineの読取り契約は変えず、CPU trapやhost DMAは使わない。

同じ通常stack位置で512byte READは58247命令/186876cyclesから6531命令/24050cycles、WRITEは49503/157567から6492/23925へ減った。拡張ROMは2036byte。作者869668、独立guest421276、IRQ8585検査が成功し、全256 stack位置・24bit bank carry・fast/slow境界・全転送byte・register保存を検査した。35byteの空stackという公開契約は維持する。実ROMの診断は8106351命令でREAD552へ進み、次の00:C0B0readでstrict停止した。OSデスクトップの受入は3119で継続する。
