# MCUからの本体リセット接続の検討

2026-12-24、tque 3600、3762〜3764。レモンの進行指示を受け、一次資料を優先する限定互換モデルを実装した。

## 現在の境界

`src/mcu/machine.fs`はP2.5の実効出力がlowへ変わった際に、assert回数・pendingを記録する。現在levelとpendingは別で、host命令の途中でassert/releaseが両方起きてもpendingが残る。診断器は`GS-MCU-HOST-BOUNDARY`を接続し、保持・解除を有限区間で処理する。従来の`GS-MCU-HOST-GUARD`も、接続しないcaller向けのstrict APIとして残す。

この保護を削除してCPUだけを初期化しても、board resetの受入にはならない。通常のROM/OS試験でreset要求が発生しなかったことも、この機能の検証にはならない。

## 確認した根拠

根拠の所在と指紋は[LANGSEL_REFERENCE.md](LANGSEL_REFERENCE.md)、[M50740_REFERENCE.md](M50740_REFERENCE.md)を参照。今回もrepo内の原本画像と固定MAMEコードを読み直した。新規外部アクセスは行っていない。

| 対象 | 根拠と内容 | 採用上の区分 |
| --- | --- | --- |
| LC | Hardware Reference第2版p38。resetでROM read、RAM write許可、bank2 | 一次資料で確認 |
| Shadow | 同p22。resetでclear | 一次資料で確認 |
| Speed | 同p22。resetでclear。power-up bit6の特例は別 | 一次資料で確認 |
| NEWVIDEO、aux/slot切替、video、IRQ mask | 固定MAMEの`adbmicro_p2_out`はNEWVIDEO=41、LC/aux/slot切替、video scr/res=0、IRQ mask=0等を設定 | 互換方針。全項目の実機reset値の一次保証とはしない |
| Shadow/SpeedとMAMEとの差 | 同callbackはShadow/Speedを初期化していない | MAME callbackの転記だけでは上記一次記述を満たさない |
| LANGSEL | 現在の資料ではhost reset時の全byte値が未確定 | 既存保持値を根拠なく0にしない |
| A2 bus | 同callbackはbus resetも呼ぶ | 仮想slot7 controllerへの対応付けは本プロジェクト側で定義が必要 |

## 実装に使えない既存の一括初期化

- `GS-MMU-RESET`はdevice chain、外部slot ROM、NEWVIDEO等のhookを外す。実行中のboard resetとして直接呼ばない。
- `GS-MACHINE-DEVICES-RESET`は多数のdeviceをpower-onしてchainを構築する。warm resetとの一致は保証されない。
- `GS-MCU-MACHINE-POWER-ON`はMCUのRAM・時刻・ADB hook等も初期化する。P2.5が要求するhost resetでMCU自身を再起動しない。
- `GS-RTC-POWER-ON`はPRAMを消去する。host resetには使わない。
- `GS-TIME-RESET`は仮想時刻と全eventを消去する。reset保持中のMCU/video/timer進行に使わない。
- `CPU-POWER-ON`はA/X/Y等にも決定的初期値を入れる。host resetでは既存`CPU-RESET`の保持契約と区別する。

## 採用した接続範囲

一次で確認した集合に、明示したMAME互換集合を加える。本書の受入範囲はこの集合と命令境界モデルであり、全ICの電気位相の再現を含まない。

1. host命令境界でpendingを取り込み、board latchを一度だけ適用する。MCUのevent callbackからCPUを再入しない。
2. assert中はhost命令を実行しない。仮想時計とMCU/video/deviceのeventは進める。host側へ有限区間で制御を返し、停止操作を妨げない。
3. release後にreset vectorをfetchし、IRQ sourceを再集約して通常実行へ戻す。pendingだけが残る短いpulseも一度だけ処理する。
4. RAM、ROM、MCU RAM/firmware、RTC秒/PRAM、仮想時刻、媒体base/COW、host windowを保持する。
5. MMU/映像/IRQの変更は既存hookと時刻付き更新を通す。device chainを組み直さない。IRQの他sourceを一律に消さない。
6. 明示接続した仮想slot7はcontrollerの転送・FIFOをresetし、mounted mediaとCOWを保持する。完了済み書込みを取り消さない。実行中転送の取消しとevent slotの所有照合は独立試験で検証する。未接続のカードへresetを送らない。
7. IWM、DOC、RTC通信中状態等は、P2.5によるreset対象だという根拠を追加確認できるまで、電源投入時初期化で代用しない。

IRQはboard/VGCのenableと、C027(キーボード、データ、マウス)のenableをclearする。pending・周期phase、C027のfull、SCC/DOCのsourceは保持する。

C027のenableは、2026-12-30に保持からclearへ改めた(#4291)。Finderがマウスの割込みを有効にした後でResetすると、起動し直す途中のROMに割込みが入り、担当が見つからずMonitor(FF65)へ飛んで、ビープ音の処理を繰り返していた。ROMはこのenableを自分で消さずに割込みを許可する。実機のResetで消えるという記載は、読めた資料には見つからなかった(実機でも消えると推測)。

`GS-INT-RESET`は呼ばない。MAMEのscr_w(0)はPAGE2解除、res_w(0)はHIRES解除であり、TEXT/MIXED/80COL/ALTCHAR/DHIRESを初期化する処理にはしていない。

## 境界と診断の契約

`GS-MCU-HOST-BOUNDARY ( -- runnable? )`は、reset処理をした場合false、通常のCPU stepを実行できる場合trueを返す。保持中はbus転送・opcode fetchをせず、1回の内部clock機会だけ進めて返る。event callbackからの呼出しはGS-BAD-TIMEで拒否する。board処理が例外を返した場合はpendingを復元し、短いpulseを消費したことにしない。

解除時は既存`CPU-RESET`の7cycleとvector fetchを一まとまりで実行する。**このreset sequence中の再assertは次の境界で処理する**。sequence内部の電気levelに合わせてvector fetchを途中で分割するモデルではない。再assertを記録したまま次の通常opcodeを実行しないことを検査する。

診断器の`RD-BOUNDARY-XT`はこのbool API専用。従来の`RD-BEFORE-STEP-XT`を入力処理で上書きしない。`RD-RUN`のlimitは有限の境界処理回数であり、保持・reset機会は`RD-COUNT`へ加算しない。`RD-OPPORTUNITIES`は機会数を別に累計する。`trace-rom.ps1`の既存parameter名`MaxInstructions`は維持し、helpとJSONのbudgetPolicyで意味を明示する。reason0はこの上限で返ったという意味で、OS起動成功を示さない。

## 受入項目

- assert保持の境界処理中はopcode fetch無し、MCU/timer/映像の進行、release後のreset sequence一回。
- 同levelの重複通知、複数回reset、host命令中に完結したpulseの取りこぼし無し。
- LC/Shadow/Speedと、採用した互換集合の遷移を個別に照合。
- RAM/ROM/MCU/PRAM/COW・event所有者・chain・IRQ他sourceの保持。
- STP/WAI中のreset、release時のreset再assert、停止要求への有限応答。
- 合成試験と実firmwareのreset経路を分離し、通常のOS起動成功で代用しない。

## 検証結果

- 合成試験：`scripts/test.py host-reset`、136869検査成功(2026-12-30)。証跡`build/host-reset-3da688c696ff47848921b7adb7e21def/result.json`。前後指紋一致・専用process終了を確認。
- 実firmware：`scripts/test.py host-reset-firmware`、25検査成功。通常GLU経由のresetSysからassert/release各1回、board reset/CPU reset各1回、実ROM vector read2byteを確認。MCU RAM/portへの試験値注入なし。両ROMと入力指紋を保持。証跡`build/host-reset-firmware-e8227bb6dc074e4e963e3de8d8d1e0fa/result.json`。
- この実firmware試験はOSを起動せず、reset経路だけを実行する。画面の手動操作やSigma再ビルドは必要ない。

```
python3 scripts/test.py host-reset host-reset-firmware
```
