# 未接続IWMの状態実行

2026-12-23、tque3617〜3619。構成は[IWM_CONFIGURATION.md](IWM_CONFIGURATION.md)、詳細契約と資料差は[IWM_REFERENCE.md](IWM_REFERENCE.md)、TESTの限定範囲は[IWM_TEST_MODE.md](IWM_TEST_MODE.md)。

## 機体への接続

core loaderは`src/iwm.fs`と`src/iwm-clock.fs`を定義する。MMU reset後の`GS-MACHINE-DEVICES-RESET`がpower-onし、Q3 clock hooks、C031 route hook、IWMのdevice wrapperを接続する。driveや媒体は作らない。

独立利用は`GS-IWM-POWER-ON`、clock hooks登録、`GS-IWM-ATTACH`の順。`GS-IWM-Q3-COUNT-XT ( tick -- edges )`と`GS-IWM-Q3-TIME-XT ( edges -- first-tick )`には、機体では同名のXT無しhelperを登録する。912tick/lineの130edgeを使い、長いMega II cycleの2tick延長を含める。平均周波数だけで換算しない。

`GS-IWM-SYNC`は現在GS tick、`GS-IWM-RUN-TO`は指定絶対tickまで進める。外部観測を伴わないno-flux read shiftはlazy更新で、I/Oまたは明示SYNCで追いつく。write出力、clear期限、disable-delayはeventで進める。counterを読んだだけでread shiftが最新になるとは扱わない。診断reportは最後にSYNCする。

読取りdataの更新期限(SYNC/ASYNC)はIRQを起こさないため、eventを予約しない。I/OまたはSYNCの時に、読む前に反映する。driveは`GS-IWM-FAST-READ-XT ( target -- done? )`で読取り区間をまとめて進められる。0または偽の返却なら`GS-IWM-RUN-STEPS`が従来どおり1段ずつ進める。

## 状態と出力

C0E0..EFのphase、Q6/Q7、mode、data/status/handshake、enable/devsel、read/write shiftと期限を分離した。未接続入力はsense1・磁束transitionなしという固定参照互換モデル。idle dataはFF、active dataは実latchであり、常時readyにはしない。書込みも内部shiftとhandshakeを進め、mediaへ捨てるだけの無時間no-opにはしない。

`GS-IWM-OUTPUT-XT ( phases devsel disk-control tick -- )`はcontrollerの出力観測、`GS-IWM-WRITE-FLUX-XT ( tick -- )`はwrite pulseの観測用。C031の出力hookに`GS-IWM-ROUTE! ( value tick -- )`を接続する。どのrouteにも物理driveを生成しない。MMUのslot motor maskとIWM内部のenable猶予は別状態として維持する。IWMから架空のIRQを作らない。

初期control/mode/data等0、handshake BF、active/rw idle、sense1は明示したモデル方針。RESETはcold初期化・観測counterの再開始用であり、機体のwarm reset全体はtque3600の対象。hookは外部接続として保持する。

## 範囲と相違

通常timerは2^23 master/4 clocks、16777216 GS ticksの決定的期限とし、同期writeのQ3から独立させる。原本の許容差、latch modeの留保、固定参照のQ3時換算との違いを資料に記録した。async初loadも固定MAME profileを採用し、原本Rev19のslow内部CLK位相を完全再現したとは扱わない。

odd readはcontrolを更新しread値を返すが、mode/dataへ0を書き込まない。mode/data writeはodd addressのwriteに限定する。TEST bit5は保持・再設定/status経路のみ。TEST中または8MHz指定でengine開始を要求すると-4650。bit6/7設定、Q3 hook無しの同期writeもstrict。TEST内部動作や短縮timerを通常engineへ流用していない。

2026-12-24の合成媒体先行分では、optional flux入力・write gateと、明示接続する合成循環トラック/GCRを追加した。[SYNTHETIC_FLOPPY.md](SYNTHETIC_FLOPPY.md)参照。実drive、物理PLL/回転・head移動、実媒体形式の取込みと別保存は後続P4。C0E0の通過や合成試験を実floppy読書き成功と説明しない。

## 検証

```powershell
pwsh -NoProfile -File scripts/test-iwm-clock.ps1
pwsh -NoProfile -File scripts/test-iwm.ps1
pwsh -NoProfile -File scripts/test-machine.ps1 -Sigma build/sigma-release/bin/sigma.exe
pwsh -NoProfile -File scripts/trace-rom.ps1 -Video -RtcSeconds 3880865506 -MaxInstructions 3000000 -TimeoutSeconds 90
```

Q3独立20873、IWM独立375、機体82検査成功。同期A5のpulse585/699/867/979は長cycleとline境界を跨ぎ、asyncのpulse/underrunと別に検証する。TEST保持・通常mode復帰・実行時strict、no-flux read、delay境界、再enable、他event保持、C031/slotmotor/chainも含む。実媒体や実機IWMの測定を行ったという意味ではない。

診断はIWMの転送ring256件、総数、状態とcounterを記録する。peripheral ringは実際にI/O dispatchされたbank00/01/E0/E1だけを対象とし、同じC0xx offsetのRAMや空bankを数えない。全bus ringはそれらも保持する。

ROMは100万・300万命令の上限まで例外なしで進み、300万時点の画面メモリーから`Check startup device!`を確認した。native windowを開いた検証ではなく、headless描画の確認。媒体を接続していないため、OS起動の達成ではない。次のblock機器方式は[BLOCK_DEVICE_OPTIONS.md](BLOCK_DEVICE_OPTIONS.md)で比較する。
