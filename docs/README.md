# 文書の一覧

使う人は[利用の手引き](USER_GUIDE.md)、開発を続ける人は[引き継ぎ](HANDOFF.md)から読んでください。

「過去の記録」は、書いた時点の内容のまま残しています。今の状態と食い違う時は、「今の状態と進め方」の文書が正しいものとします。

## 使う人へ

- [利用の手引き](USER_GUIDE.md)
- [変更履歴](../CHANGELOG.md)

## 今の状態と進め方

- [引き継ぎ(今の状態と残りの作業)](HANDOFF.md)
- [仕様と対応状況](SPECIFICATION.md)
- [検証記録](VALIDATION.md)
- [速度改善の手法](PERFORMANCE.md)
- [プレイヤーの速度(仮の値)](PLAYER_SPEED.md)
- [バージョン更新チェックリスト](version-update-checklist.md)

## 実行ファイルとプレイヤー

- [単体で動く実行ファイル](APP.md)
- [起動スクリプト](START_SCRIPT.md)
- [ゲームパッド](GAMEPAD.md)
- [開発用の`run-player.ps1`](PLAYER.md)
- [設定と媒体の自動保存・自動引継ぎ](PERSISTENCE.md)
- [実行途中の状態の保存(方式と検討の記録)](STATE_SAVE_PLAN.md)
- [起動中のディスクの入替え(案と記録)](DISK_SWAP_PLAN.md)
- [Sigma物理キーの取込み](INPUT_KEYBOARD.md)
- [host FIFOからADB mouseへの配送](INPUT_MOUSE.md)
- [Sigmaからの入力取込み](INPUT_HOST.md)
- [ホスト入力状態](INPUT_HOST_STATE.md)

## CPU、メモリー、時刻

- [高速な65C816コアとMCUの先行処理](FAST_CPU.md)
- [CPU・バス契約と命令対応表](CPU_BUS_CONTRACT.md)
- [P1バス・時刻基盤](MEMORY_BUS.md)
- [ROM 01 MMUの実装と検証](MMU.md)
- [参照観測に基づく互換時計](COMPAT_CLOCK.md)
- [位相・周期伸長・refreshの注入モデル](PHASE_CLOCK.md)
- [機体とVGCの割り込み状態](INTERRUPTS.md)
- [C02Cの通常読取りに対する限定互換対応](C02C_READ.md)
- [空きスロットのI/O](EMPTY_SLOT_IO.md)

## 画面と音

- [IIe互換表示・走査・Sigma出力](VIDEO.md)
- [IIe互換RGB描画](VIDEO_RENDERER.md)
- [Sigma表示接続](VIDEO_HOST.md)
- [RGB表示アダプター](VIDEO_RGB_HOST.md)
- [Super Hi-Res表示](SHR.md)
- [DOCとSound GLUの接続](DOC.md)

## 入力、時計、シリアル

- [ADB GLUとCPUコマンドの論理モデル](ADB.md)
- [共通ADB wireと標準keyboard adapter](ADB_BUS.md)
- [標準ADB keyboardの純粋状態管理](ADB_KEYBOARD_STATE.md)
- [仮想ADB mouse](ADB_MOUSE.md)
- [ROM01 ADB MCU実行](M50740.md)
- [RTCの時刻注入とbyte通信モデル](RTC.md)
- [SCC制御・IRQの初期互換モデル](SCC.md)

## ディスク

- [仮想block機器](STORAGE.md)
- [2IMG媒体とRAM COW](MEDIA.md)
- [800KBの3.5インチ媒体とIWM接続](FLOPPY35.md)
- [800KB 2IMG媒体とsector COW](FLOPPY35_MEDIA.md)
- [5.25インチディスク](FLOPPY525.md)
- [合成トラックとIWM磁束経路](SYNTHETIC_FLOPPY.md)
- [未接続IWMの状態実行](IWM.md)
- [IWM TEST modeの限定対応](IWM_TEST_MODE.md)
- [ProDOS保存ファイルの読取り検証](PRODOS_READ.md)

## 資料との照合

- [参照資料と確認範囲](SOURCES.md)
- [ROM01のADB初期化・応答・IRQの資料対応](ADB_REFERENCE.md)
- [Annunciator出力の資料対応](ANNUNCIATOR_REFERENCE.md)
- [C034 border の色と時刻モデル](BORDER_REFERENCE.md)
- [C031 Disk Interface制御の資料対応](DISK_CONTROL_REFERENCE.md)
- [DOC／Sound GLU資料対応](DOC_REFERENCE.md)
- [3.5インチGCRドライブの制御契約](FLOPPY35_DRIVE_REFERENCE.md)
- [800K・3.5インチ GCR codecとtrack layout](GCR35_REFERENCE.md)
- [5.25インチ16-sector GCR codecの根拠](GCR_REFERENCE.md)
- [入力の資料契約と実装境界](INPUT_REFERENCE.md)
- [ROM起動用割り込み状態レジスターの資料対応](IRQ_REFERENCE.md)
- [無drive IWMの詳細契約と時刻](IWM_REFERENCE.md)
- [ADB keyboard資料照合](KEYBOARD_DEVICE_REFERENCE.md)
- [C02B・Rポート・MCUからのホストreset照合](LANGSEL_REFERENCE.md)
- [ROM01用M50740実行モデルの資料対応](M50740_REFERENCE.md)
- [MMU実装前の未確定事項の照合](MMU_REFERENCE.md)
- [ROM 01 shadow・速度制御の参照対応](MMU_SHADOW_REFERENCE.md)
- [ROM 01起動に向けたMMU・I/Oの資料対応](ROM_BOOT_REGISTERS.md)
- [RTCの通信と時刻契約の資料照合](RTC_REFERENCE.md)
- [ROM起動用SCC制御・IRQの資料照合](SCC_BOOT_REFERENCE.md)
- [SCCマニュアル照合記録](SCC_MANUAL_REVIEW.md)
- [Super Hi-Res の一次資料と互換モデル](SHR_REFERENCE.md)
- [C030 one-bit speaker資料対応](SPEAKER_REFERENCE.md)
- [IIgs時刻モデルの調査記録](TIMING_MODEL.md)
- [時刻モデルの参照実装比較](TIMING_REFERENCE_COMPARISON.md)
- [未搭載RAM領域と拡張カードghostの資料対応](UNPOPULATED_RAM_REFERENCE.md)
- [ROM01未搭載ROM bankの資料対応](UNPOPULATED_ROM_REFERENCE.md)
- [NTSC走査位置・floating busの資料対応](VIDEO_TIMING_REFERENCE.md)
- [Virtual block の一次資料と外部 ABI](VIRTUAL_BLOCK_REFERENCE.md)
- [65C816の全命令と資料の対応(CSV)](65C816_OPCODES.csv)

## 過去の記録

設計の検討、試験の手順と結果、測定の記録です。

- [2026-12-24までの引き継ぎ](HANDOFF_HISTORY.md)
- [ローカルROM・媒体の確認](ASSET_VALIDATION.md)
- [OS用block機器の方式比較](BLOCK_DEVICE_OPTIONS.md)
- [互換時計を有効にしたCPU単体性能](COMPAT_CPU_PERFORMANCE.md)
- [CPU命令内アクセス位置の照合](CPU_CYCLE_PLACEMENT.md)
- [CPUバス時刻の独立比較](CPU_CYCLE_VALIDATION.md)
- [CPU論理サイクル速度の測定](CPU_PERFORMANCE.md)
- [同じ時刻・順序を保つイベント検索の高速化](EVENT_TIMING_PERFORMANCE.md)
- [実ROM GUI統合fixtureの実行契約](GUI_INTEGRATION_DESIGN.md)
- [実ROM GUIのnative入力fixture](GUI_OS_NATIVE.md)
- [MCUからの本体リセット接続の検討](HOST_RESET_DESIGN.md)
- [Forth Sigma Apple IIgs エミュレータ開発計画](IMPLEMENTATION_PLAN.md)
- [実マウスのクリックと領域外解放](INPUT_BUTTON_NATIVE.md)
- [Native focus境界の受入](INPUT_FOCUS_NATIVE.md)
- [native keyboard取込みの受入](INPUT_KEYBOARD_NATIVE.md)
- [native mouse座標・倍率の受入](INPUT_MOUSE_NATIVE.md)
- [実MCUを使うhost入力transport](INPUT_TRANSPORT_DESIGN.md)
- [IWMとドライブ構成の進め方](IWM_CONFIGURATION.md)
- [指定媒体フォルダーの形式調査](MEDIA_DIRECTORY_3782.md)
- [2026-12-24 選択1を承認・実装済み](MOUSE_RESPONSE_PLAN.md)
- [OSファイル保存・再起動後の読取り（3119）](OS_FILE_OPERATIONS.md)
- [P1 CPU・時計の速度改善](P1_OPTIMIZATION.md)
- [OSファイル操作時の応答遅延（3810）](PLAYER_LATENCY.md)
- [進捗と対象構成の判断項目](PROGRESS.md)
- [ROM初期実行の停止診断](ROM_DIAGNOSTIC.md)
- [SHR 表示・時刻モデル設計案](SHR_DESIGN.md)
- [P1測定用Sigmaの最適化ビルド](SIGMA_RELEASE_VALIDATION.md)
- [Sigma実行環境とP0試作](SIGMA_VALIDATION.md)
- [Virtual block device 設計](VIRTUAL_BLOCK_DESIGN.md)
