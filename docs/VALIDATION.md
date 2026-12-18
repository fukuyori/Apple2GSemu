# 検証記録

## P0：2026-12-18

担当ロク。サブ担当の成果物をメインで再実行した。結果はエミュレータの起動確認ではない。

| 対象 | 実行と結果 | 制限 |
| --- | --- | --- |
| 資産調査 | `./scripts/inspect-assets.ps1` 成功。ROM 01の指紋、媒体の2IMG範囲とProDOSディレクトリを再取得 | OS版・全ファイル整合性・起動は未検証 |
| 公開API | `pwsh -NoProfile -File scripts/test-p0.ps1`、capabilities/tasksとも終了0 | 描画/PCMは語登録のみ。実画面/実再生/実聴は未実施 |
| タスク | コピー受渡し、独立期待値、旧世代排除、成功/取消し/失敗回収に合格 | 全プロファイル・負荷・混合待機は未検証 |
| タスク費用 | 16:31:37 JSTの再実行：20回×64 KiB、同期27443 µs、タスク150689 µs | installed Sigma 0.15.3、最適化方式未確認。CPU性能の根拠にはしない |
| CPU資料表 | 全256 opcodeの重複/連続性、試験ID、BRA/BRL/STA[d]の採用値を確認 | 命令実行試験ではない |

環境とバイナリ指紋は [SIGMA_VALIDATION.md](SIGMA_VALIDATION.md)、ROM・媒体指紋は [ASSET_VALIDATION.md](ASSET_VALIDATION.md) を参照する。ローカルの取得データや資料PDFはGit除外の `tmp/` に置き、ROMや媒体自体は配布しない。

## P1以降

CPU命令、実機相当の詳細タイミング、MMU、ROM/OS起動、映像、DOC音声、実操作、継続動作、状態復元、配布試験は未実施。各段階で実装済み・自動検証済み・実操作確認済み・未実施を分けて追記する。
