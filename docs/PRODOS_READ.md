# ProDOS保存ファイルの読取り検証

`scripts/prodos-read.ps1` は2IMGのスナップショットを読取り専用で検査する。ゲスト側の保存操作を代行せず、ファイルや割当情報の修復・注入も行わない。

```powershell
. ./scripts/prodos-read.ps1
$image = Open-ProDosImage -Path ./build/example/exported.2mg
$manifest = Get-ProDosManifest -Image $image
$file = Read-ProDosFile -Image $image -Path /VOLUME/LEMON.TEST
Assert-ProDosFile -Image $image -Path /VOLUME/LEMON.TEST `
    -ExpectedBytes ([Text.Encoding]::ASCII.GetBytes('LEMON3119-SAVE-RESTART')) `
    -ExpectedFileType 4 -ExpectedAuxType 0
```

上の期待値はAPIの例である。実受入れでは、ゲストエディターの保存形式と末尾CRの仕様を確認して期待バイト列を固定する。`Assert-ProDosFile` はデータフォークのEOF・全バイト・ファイルタイプ・補助タイプを比較する。リソースフォークは `Read-ProDosFile -Fork Resource` で取得できる。マニフェストには各ファイルの両フォークのEOF/SHA256、タイプ、アクセス属性、日時、ディレクトリを収録する。保存前後や再起動後の比較は呼出し側が行う。

## 検査範囲

標準64バイトヘッダー、バージョン0/1、ProDOS順序の2IMGを対象とする。入力上限は64MiB、ボリュームは7〜65535ブロック。データ長、ブロック数、コメント・creator領域の範囲と非重複を検査する。入力パスのreparse pointを拒否し、読取り前後と取得バイト列のSHA256が一致しなければ失敗する。

対応するファイル格納形式はseedling(1)、sapling(2)、tree(3)、extended(5)、およびディレクトリ(D/E/F)。extendedはデータ・リソースの各記述子が1/2/3のものを対象とする。未対応形式は例外とし、検査を省略して成功にしない。疎ファイルの未割当領域はゼロで読み出すが、EOFが格納形式の容量（seedling512バイト、sapling128KiB、tree16MiB未満）を超えれば拒否する。旧CiderPressの読取り互換処理には容量外の末尾をゼロ補完する実装があるが、この寛容な読取り動作を媒体の整合性判定には採用しない。先頭データブロックはEOFゼロでも必要とする。

全ディレクトリの前後リンク、親リンク、名前、header pointer、file count、ブロック数、EOFを検査する。全フォークの索引・データブロックとextended key、ディレクトリ、起動ブロック0/1、ビットマップ自身を所有者へ割り当てる。範囲外参照、重複所有、循環、参照済みブロックの空き指定を拒否する。

ビットマップの使用中ブロックに所有者が存在しない場合も失敗する。対象形式を全走査した結果と、使用中を示すビットが一致することを受入条件とするためである。削除済み領域や未知の予約領域として独自に除外しない。この判定は修復ではなく、保存試験の前提となる厳密な整合性ゲートである。対応外の拡張・意図的な不整合を含む媒体は、別の調査と利用者判断が必要となる。

## 根拠とライセンス

主資料はリポジトリ内 `tmp/pdfs/prodos8-techref.pdf` の *ProDOS 8 Technical Reference Manual*, Appendix B（印刷ページ148〜165）。ディレクトリ、索引、ビットマップ（B.2.2、150ページ）、疎ファイルの定義を参照した。

extended fork記述子とProDOS索引の照合には [CiderPress ProDOS.cpp](https://github.com/fadden/ciderpress/blob/8f9ebfdc2e925e1ccea3e20614d81459c4491cb6/diskimg/ProDOS.cpp) を参照した。参照版はBSD 3-Clauseであり、[ライセンス](https://github.com/fadden/ciderpress/blob/8f9ebfdc2e925e1ccea3e20614d81459c4491cb6/LICENSE.txt) を確認した。本helperはレイアウト資料を基に独立実装し、CiderPressのコードを転記していない。

extendedのディレクトリエントリ側EOFは512とする。[CiderPress2 ProDOS_FileEntry.cs](https://github.com/fadden/CiderPress2/blob/3134148daf0436b1197085fa4fe7f255beb2e9de/DiskArc/FS/ProDOS_FileEntry.cs) の `EndOfFile` 説明とextended処理も、extended key blockの長さ512と明記する。実際の両フォークのEOFはkey block内の各記述子を使用する。旧CiderPressが読取り時にディレクトリ側EOFを使用しないことだけでは、その値の整合性を保証できないため、512以外は本試験の厳密ゲートで拒否する。

独立試験は `pwsh -NoProfile -File scripts/test-prodos-read.ps1`。ゲストに装着しない合成画像のみを専用 `build/prodos-read-test-*` に作成し、疎ファイル、両フォーク、親子ディレクトリ、破損拒否、入力・実装の指紋保持を検査する。実媒体とゲスト操作の検証はこの合成試験と別に行う。
