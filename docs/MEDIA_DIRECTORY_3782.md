# 指定媒体フォルダーの形式調査

2026-12-24 15:14 JST、tque3782。レモンが指定したrepo内`disks/`を再帰調査した。元ファイルの変更・媒体実行・書込み・展開による修復は行っていない。

## 確認できた内容

| 対象 | 結果 |
| --- | --- |
| ファイル | ZIP1175件、ZIP以外0件 |
| ZIP内で読めたentry | 1173件、全て拡張子2mg |
| entry長 | 最小819200、最大33553496byte |
| 2IMG magic | 1167件。全てformat1（ProDOS order） |
| blocks1600 | 1127件。512byte/blockなら800KB |
| 上記のうちdataLength819200・data範囲成立 | 619件 |
| 5.25候補 | 140KB sector/標準nibble容量、WOZ/NIB等の候補なし |
| ZIP読取りエラー | 2件。中央directoryがなく、7-Zipでもarchive error |

blocks1600の残る508件はdataLengthが0または32768で、block数と一致しない。magicが2IMG以外のentryも6件ある。そのため拡張子だけで全画像を正常な2IMGとして扱わない。今回の確認はentry先頭64byteとZIP一覧までで、全entryの展開・CRC検査やファイルシステム検証ではない。

ZIP2件（Gauntlet、Silpheed Disk2）は7-Zipのlocal header一覧ではそれぞれ819272/819264byteの2mg entryを宣言しているが、archive errorがあるため受入用には選ばない。欠けたデータを補完したり原本を修復したりしない。

証跡は`build/media-header-scan-7331bbb1fce74b609601804e61ea9f6f/summary.json`、`entries.json`、`errors.json`、2件の`*.7z-list.log`。再現用調査scriptは`build/scan-media-headers-3782.ps1`。媒体やその内容はGitへ登録しない。

## 次の判断

このフォルダーから5.25インチ受入用の候補は特定できなかった。推奨は、このフォルダーの800KB媒体を候補として3.5インチ対応3116へ進むこと。選定時には正常なheader、全展開とCRC、原本hashを照合し、完全なbackupとprivate copyを用意する。3.5インチは機械・GCR・sector配置の契約が5.25と異なるため、完成した合成5.25経路へそのまま接続しない。

もう一つの選択肢は、5.25インチ媒体がある別フォルダーまたはファイルを指定してもらい、3782を継続すること。3.5インチへ進む選択を受けた場合は、3116の依存先3115を丸ごと完了にするのではなく、再利用できるIWM/磁束基盤と、5.25固有の残作業を分けて依存関係を整理し、子タスクと終了予定を示してから実装する。
