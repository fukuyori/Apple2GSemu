# Apple2GSemu

Forth Sigmaで開発するApple IIgsエミュレータです。MMU・shadow・互換表示とSHR、SCC・RTC・実ADB MCUと割り込み、独自SmartPort互換block機器を実装しています。実媒体からSystem 6.0.1のデスクトップ表示まで進みました。Monitor/BASIC・GUIの入力操作とファイル操作の検証は継続中です。

既存の[Apple IIeエミュレータ](https://github.com/fukuyori/Apple2emu)を参考に、Sigmaのタスク管理、グラフィックス、PCM音声出力を活用します。

- [開発計画書](docs/IMPLEMENTATION_PLAN.md)
- [開発引き継ぎ](docs/HANDOFF.md)
- [進捗と対象構成の判断項目](docs/PROGRESS.md)
- [初期対象と実装上の契約](docs/SPECIFICATION.md)
- [MMUの実装と検証](docs/MMU.md)
- [互換表示・走査・Sigma出力](docs/VIDEO.md)
- [SHRの画素・palette・走査IRQ](docs/SHR.md)
- [ROM初期実行の停止診断](docs/ROM_DIAGNOSTIC.md)
- [RTCの時刻注入と通信モデル](docs/RTC.md)
- [ADBのGLU・コマンド・入力モデル](docs/ADB.md)
- [機体・VGCの割り込み状態](docs/INTERRUPTS.md)
- [仮想SmartPort・ProDOS block機器](docs/STORAGE.md)
- [2IMG媒体と書込みの別保存](docs/MEDIA.md)
- [IWMの合成磁束・GCRと読書き検証](docs/SYNTHETIC_FLOPPY.md)
- [800KBの3.5インチ媒体とIWM接続](docs/FLOPPY35.md)
- [有限playerの起動・3.5媒体指定・保存と再開](docs/PLAYER.md)
- [参照資料と確認範囲](docs/SOURCES.md)
- [バージョン更新チェックリスト](docs/version-update-checklist.md)

ROM、OS・ゲームのディスクイメージは含めません。`roms/`、`disks/`、`demos/`はGitの除外対象です。初期対象はROM 01・NTSC・高速RAM 4 MiB、System 6.0.1とSynth Labです。実際の対応状況は進捗・検証記録を参照してください。
