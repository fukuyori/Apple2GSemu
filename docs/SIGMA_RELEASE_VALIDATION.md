# P1測定用Sigmaの最適化ビルド

> 過去のビルドの記録。apple2gsの実行・試験・計測はPATH上の`sigma`を使い、版を固定しない(2026-12-24、レモンの指示)。

確認日：2026-12-18。tque 3135。

## ビルド方法

```powershell
pwsh -NoProfile -File scripts/build-sigma-test.ps1
```

参照先 `D:\home\source\zig\forthz` のソースを変更せず、生成物をこのリポジトリの `build/sigma-release`、ローカルキャッシュを `tmp/sigma-local-cache`、グローバルキャッシュを `tmp/sigma-global-cache` に置く。参照先の既存 `zig-out` やローカルキャッシュは出力先にしない。生成物とキャッシュはGit除外対象である。

Zig 0.17.1の `zig build --help` で確認した最適化指定は `-Doptimize=fast`。旧表記のReleaseFastに相当する性能優先ビルドとして使う。グローバルキャッシュは `ZIG_GLOBAL_CACHE_DIR` で指定し、スクリプト終了時に元の値へ戻す。`zig env` でも専用キャッシュへの反映を確認した。

実行する主要コマンドは次のとおり（パスはスクリプト内で絶対パスへ解決する）。

```powershell
$env:ZIG_GLOBAL_CACHE_DIR = 'D:\home\source\forth\apple2gs\tmp\sigma-global-cache'
zig build -Doptimize=fast --prefix 'D:\home\source\forth\apple2gs\build\sigma-release' --cache-dir 'D:\home\source\forth\apple2gs\tmp\sigma-local-cache'
```

事前にbuild.zigを確認した。既定のinstallは実行ファイル・include・ライセンス表示をprefixへ出力し、動作検証用の別stepは呼ばない。依存定義のbuild.zig.zonはなく、CORE-MATH等はローカルソースからコンパイルする。資料/ソースの取得やパッケージ公開は行わない。

初回試行では `--global-cache-dir` と `-Doptimize=ReleaseFast` を指定したが、Zig 0.17.1は前者を受け付けず、コンパイル開始前に失敗した。この試行とhelp表示ではbuild runnerが既定AppDataキャッシュを使用した。修正版は上記の実際に確認した引数と専用キャッシュを使う。

## ソース基準

- HEAD：`77fd3a73136f2636afa42274c7ceba9cdcc8c4a2`。
- `VERSION`：`0.15.3`。
- 着手前の作業ツリー：未追跡の `package-lock.json` が1件。これを変更・削除していない。
- Sigmaは全機能を既定値で有効にし、native-codeは既定のoff、fast-loopは既定のon。データ領域/heapは既定の各32 MiB。

## 実行結果

ビルド完了後にスクリプトが `scripts/test-p0.ps1 -Sigma build/sigma-release/bin/sigma.exe` を実行し、指紋と試験結果をJSONで出力する。P0の試験範囲と限界は [SIGMA_VALIDATION.md](SIGMA_VALIDATION.md) を参照する。

2026-12-18 16:37:22 JSTにビルド・P0試験とも成功した。

- バイナリ：`build/sigma-release/bin/sigma.exe`、2,708,992 bytes。
- SHA256：`46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82`。
- 起動バナー：`FORTH/Sigma 0.15.3 MIT License`。
- `capabilities`、`tasks` はともに終了コード0、成功マーカーあり。
- 20回×64 KiBの試作測定：同期20,429 µs、タスク156,746 µs。この計算では同期版を維持する。
- ビルド後も参照先HEADは同一。`git status --short` は開始前と同じ未追跡 `package-lock.json` のみで、追跡ソースの差分なし。

このバイナリをP1速度測定の基準に使える。GUI表示や実音声は試験していない。短いタスク試作の結果をCPUエミュレーションの性能達成とは扱わない。
