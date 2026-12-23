# Virtual block device 設計

作成: 2026-12-23、タスク3630。レモンが承認した「独自guest firmwareを持つSmartPort互換virtual block device」を具体化する。実CFFAカードの再現は追加しない。外部ABIの根拠は [VIRTUAL_BLOCK_REFERENCE.md](VIRTUAL_BLOCK_REFERENCE.md) を参照。

## 構成と責務

slot7に独自CnXX/C800 firmwareを搭載し、guest CPUがProDOS/SmartPort entryを実行する。mailbox→媒体backendへ処理を依頼し、512byteをguest命令で転送する。system ROMを変更せず、CPU trapでOSへ直接jumpしない。bootもblock0を$0800へ読み、header検査後に実際のboot code $0801へ制御を渡す。

初期構成は一台65534×512byte（33,553,408byte）。SmartPort unit1/ProDOS slot7 drive1がbackend unit0を表す。unit0 controller Statusはguest firmware自身が8byteを構成する。原媒体はread-only、変更はRAM COWへ保存し、元媒体へ直接書き戻さない。2IMG形式・mount/COW APIの詳細は媒体担当の仕様を正本とする。

## 独自mailbox ABI version1

以下は**本エミュレーター独自の仮想hardware仕様**でありAppleのSmartPort bus registerではない。guest firmwareとhost deviceで一緒にversion管理する。

| offset | read | write |
|---|---|---|
| C0F0 | status: bit7 busy、6 error、2 FIFO ready、1 readonly、0 mounted | 予約 |
| C0F1 | command latch | 0 status、1 read block、2 write blockを発行 |
| C0F2 | SmartPort形式error | 予約 |
| C0F3 | backend unit | unit設定、初期構成は0のみ |
| C0F4..F7 | LBA32 LE | LBA設定 |
| C0F8/F9 | 既存FPI motor検出の対象 | mailboxには使用しない |
| C0FA | FIFO data | FIFO data |
| C0FB | ABI version=1 | 0でFIFO cursor/転送準備をreset |
| C0FC..FF | capacity32 LE | 予約 |

firmwareは8bit幅で各portを操作する。16bit storeで隣接registerへ意図しないcommandを送らない。busyやFIFO readyを固定ready値にせず、command受付、tick期限、media結果、FIFO位置を保持する。

command完了の1 GS tickは仮想モデルの選択で、実SmartPort bus/物理driveの速度ではない。command受付時点のunit/LBAとwrite FIFOをtransactionとして捕捉し、実行中のregister書換えで宛先を変更しない。FIFOは512byte単位で、read成功後に512byteを提供、writeは512byteを用意してから発行する。short/overrun/busy中再発行等のprotocol違反は成功にせず、device側の明示errorへ結び付ける。実装時のerror優先順位・busy再発行処理はhost側仕様と試験で固定する。

backend resultの変換は0→$00、1 unmounted→$2F、2 range→$2D、3 locked→$2B、4 memory→$27。nonzero backend unitは$11。SmartPort controller unit0の要求をbackend unit0 data要求へそのまま送らない。

## Guest firmware の提供範囲

standard/extendedのSTATUS、READ BLOCK、WRITE BLOCKを提供し、INITIALIZEとCONTROL resetはtransaction状態を整理して戻る。STATUS code0と3(DIB)を提供し、DCB/newlineや未知controlは$21。format/open/close/character転送は非対応errorとし、format可・removable・SCSI・割込みをadvertiseしない。ProDOS entryはstatus/read/writeを提供し、formatを実行した扱いにしない。

CnFB=$80、CnFC/FD=00 00（容量はSTATUS取得）、CnFE=$07、CnFF=$80とする。ProDOS entryはC780、SmartPort entryはC783。DIB type02/subtypeA0、IDは`Virtual Block`（13byte）を16byteへspace埋め、versionは0001。readonly/online/errorは媒体状態から生成する。

standard parameter pointerはbank00、extendedは4byteで受け取る。24bit物理addressを越える上位byteは$27とし、黙って捨てない。原本のcaller条件に従い、buffer/parameterは有効RAM、転送で使用stackを破壊しない配置とする。独立試験はこの条件内でbank末端・parameter境界・全stack位置を検査する。初版のROM/I/O/active stack宛試験案はcaller条件の外と整理した。一般的な不正pointerを事前判定して$27へ変換する機能は提供しない。通常CPU busを使うため、条件外ではMMU例外やI/O副作用になり得る。この制限を単純なaddress maskやhost DMAで隠さない。

scratchはstacklocalを用い、zero pageを固定予約しない。D/DBR/Iと隠しBを保全し、D flagはclear、carry/A/必要XYを外部ABIに合わせる。35byteの空stackというcaller側条件内で最大使用量を数える。emulation stackのpage1 wrapとstack-relative indirectのaddress計算の差を試験する。原本にnowrap条件はないので、通常起動の深度だけ通ることを全callerの互換保証に広げない。

## Slot selection と boot 設定

外部C7XX read/writeで、ownerがなければC800 owner7を選択する。外部C1..6XX非搭載アクセスではowner7を保持し、CFFFは旧ownerから値を返してから解除する。MMU内部ROM選択とINTC8は先に判定し、仮想cardは内蔵側を上書きしない。

Beta資料のslot7既定表はAppleTalkだが、選定ROM01をblank PRAMから3M命令実行した結果は$27=1（Your Card）、$28=0（Scan）、C02D=$80だった。この実観測を現在のROM01の動作として優先する。電源投入前にMMU bit7だけ設定する方法を設定保存とみなさず、ROMのBRAM検証をそのまま実行する。既存の設定が外部cardなら書換えは不要。変更する場合はControl Panel、または初期化条件を確認した正規WriteBParamを使う。保存済みBRAMの他の設定は維持する。C02DへのROM write、C700 signature scan、C800 ownership、block0 load、0801到達をtraceで確認する。

boot失敗時はAutoScan/手動呼出を区別し、次slot走査またはsystemの表示/BASICへ戻す。読込失敗を成功に変えず、画像がない状態でOS起動済みとしない。

## 完了判定

host mailboxの状態遷移・期限・FIFO全512byte・媒体error、guest ABIのinline skip/stack/flags/standard/extended/bank境界、ProDOS unitと容量、slot latch、boot failureを独立に試験する。その後、元媒体から作った作業copyでROM01の正規boot経路を追い、OS/Finderの画面とdevice列挙、block read/writeとCOW保存先を確認する。GS/OSの一般firmware driverとの互換性はこの実行結果を記録してから対応済みとする。
