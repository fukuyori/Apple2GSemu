# バージョン更新チェックリスト

作成日：2026-12-18。

以下の「未作成」のファイルは、作成時に実際の構成へ合わせて更新する。存在しないファイルを更新済みとは記録しない。

## 更新対象

| ファイル | 現在 | 更新内容 |
| --- | --- | --- |
| `VERSION` | 作成済み | アプリの正本バージョン。1行に`X.Y.Z`だけを書く |
| `README.md` | 作成済み（開発段階・検証への案内） | 対応Sigma版、起動例、配布物の説明 |
| `CHANGELOG.md` | 作成済み | 利用者に影響する変更。リリースする時に日付を入れる |
| `docs/USER_GUIDE.md` | 作成済み | 指定、操作、制限。`--help`と一致させる |
| `src/app-cli.fs` | 作成済み | `-V`とヘルプの表示。版は作成時に`VERSION`から埋め込むので、ここには書かない |
| `scripts/build-release.ps1`、`scripts/build-release.sh` | 作成済み | 版は`VERSION`から読むので、変更は不要 |
| `packaging/README.txt` | 作成済み | 使い方、操作、制限。版は書かない |
| `packaging/README-linux.txt` | 作成済み | 使い方、操作、制限(Linux用)。版は書かない。`packaging/README.txt`を変えた時は合わせる |
| `scripts/build-linux-packages.sh` | 作成済み | 版は`VERSION`から読むので、変更は不要 |
| `packaging/README-macos.txt` | 作成済み | 使い方、操作、制限、削除の方法(macOS用)。版は書かない。`packaging/README.txt`を変えた時は合わせる |
| `scripts/build-macos.sh` | 作成済み | 版は`VERSION`から読むので、変更は不要 |
| `scripts/notarize-macos.sh` | 作成済み | 版は`VERSION`から読むので、変更は不要 |
| `.github/workflows/release.yml` | 作成済み | 版は`VERSION`とタグから読むので、変更は不要 |
| `scripts/build-zip.ps1`、`scripts/build-zip.sh` | 作成済み | 版は`VERSION`から読むので、変更は不要 |
| `scripts/build-installer.ps1` | 作成済み | 版は`VERSION`から読むので、変更は不要 |
| `installer/apple2gs.iss` | 作成済み | 版はスクリプトから渡すので、変更は不要。`AppId`は変えない |
| `docs/SPECIFICATION.md` | 作成済み（対象構成・実装契約） | 対応機能と対象ROM・Sigma版 |
| `docs/VALIDATION.md` | 作成済み（P0〜P2の検証記録） | 検証した版・環境・結果 |

## 確認

- 実際の `-V` と `--help`、READMEの引数を照合する。
- Forthソースから作るSAVESYS実行ファイルと、Inno Setupに渡す版を一致させる。
- `-Sign` と `CODESIGN_CERT` による実行ファイル・インストーラー・アンインストーラーの署名処理を維持する。
- ビルド・配布状況を確認してから作業する。パッケージはスクリプト確認時、または依頼された場合に作成する。
- タスク完了時のコミット・プッシュは許可済み。検証とリモート確認を行い、tqueへ記録する。タグ作成・リリース公開は別途明示された場合だけ行う。
