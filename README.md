# Apple2GSemu

Forth Sigmaで開発するApple IIgsエミュレータです。現在はP0（対象構成の確定）を開始した段階で、エミュレータ本体は未実装です。

既存の[Apple IIeエミュレータ](https://github.com/fukuyori/Apple2emu)を参考に、Sigmaのタスク管理、グラフィックス、PCM音声出力を活用します。

- [開発計画書](docs/IMPLEMENTATION_PLAN.md)
- [進捗と対象構成の判断項目](docs/PROGRESS.md)
- [参照資料と確認範囲](docs/SOURCES.md)
- [バージョン更新チェックリスト](docs/version-update-checklist.md)

ROM、OS・ゲームのディスクイメージは含めません。`roms/`はGitの除外対象です。対象ROM・機種構成・検証用ソフトは、実装開始前に確定します。
