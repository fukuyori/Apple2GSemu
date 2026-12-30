# 800KB 2IMG媒体とsector COW

2026-12-24、3785。`src/floppy35-media.fs`は既存のslot7用`GS-MEDIA-*`とは独立した媒体backend。`apple2gs.fs`、`gcr35.fs`の後にGS vocabularyで明示ロードする。読み込みだけではファイルやdriveを開かない。

## 対応範囲

800KB、80 cylinder、2 head、ProDOS順の1600 blocksを対象にする。`2IMG`、header長64、version 0/1、format 1、block数1600、data長819200を検査する。data・comment・creator範囲はheader外でファイル内に収まり、互いに重ならないことを要求する。最大container長は64MiB、同時に所有できる媒体は8個。範囲外・途中で切れたcontainer・未知の形式は例外になる。

container全体をimmutableな私有baseとして保持する。headerの未知領域、flags、data前後のpadding、comment、creator、余剰trailerは書き換えず、exportでもそのまま保存する。書込みは512byte sector単位のRAM COWへ置く。現在内容がbaseと一致したsectorはCOWから除去し、DIRTYは現在の差分を表す。

2IMGにはこの実装で扱う524byte sectorの12byte tagを保存する領域がない。TRACK-STOREは非zero tagを拒否し、黙って捨てない。raw fluxの部分書込み・不正checksum・復号できないtrackの保持と、export前の全track検証は上位cacheの責務である。

## 幾何と根拠

repo内に固定取得したMAME `ap_dsk35.cpp`の`apple_2mg_format::load`と`save`を照合した。BSD-3-Clause表示と著作者O. Galibert / R. Belmontを確認し、コードを転載せず契約を独立実装した。cacheは`tmp/gcr35-mame-ap_dsk35.cpp`、SHA256 `A4A1FDAA01629144945C717E062605F4DB877FC892304BFD07A764BB1EF46BA2`。

- cylinder 0..15は12 sectors、16..31は11、32..47は10、48..63は9、64..79は8。
- data順はcylinder→head→logical sector。LBAは`2 × 前cylinderまでのsector数合計 + head × 当該sector数 + sector番号`。
- zone開始LBAは0、384、736、1056、1344。最後のcylinder79/head1/sector7はLBA1599。
- physical interleaveはcodecが扱う。TRACK-LOAD/STOREの引数領域はlogical sector番号順の`524 × sector数`で、先頭12byteがtag、続く512byteがdata。

この媒体層の成功は、driveの電気配線・回転時刻・OS起動・アプリ動作の成功とは別である。

## API

`handle`はopaque token。0、解放後のtoken、他の整数は拒否する。backendはpathを開かず、callerが開いたfile handleだけを使う。

| 語 | stack | 動作 |
| --- | --- | --- |
| `GS-F35-IMPORT` | `( file -- handle )` | file先頭から全containerを読んで検査・私有copy化。callerのfileは閉じない |
| `GS-F35-FREE` | `( handle -- )` | COWとbatchを含む所有メモリを解放 |
| `GS-F35-SIZE@` | `( handle -- bytes )` | 元container全長 |
| `GS-F35-WRITE-PROTECT?` | `( handle -- flag )` | header bit31とruntime保護のOR |
| `GS-F35-WRITE-PROTECT!` | `( flag handle -- )` | batch外でruntime保護を設定。元headerの保護は解除しない |
| `GS-F35-DIRTY?` / `DIRTY-COUNT@` | `( handle -- flag/count )` | commit済みCOWの有無・sector数 |
| `GS-F35-READ-SECTOR` | `( block dst handle -- )` | 512byteをコピー |
| `GS-F35-WRITE-SECTOR` | `( src block handle -- )` | 512byteを私有copyして更新 |
| `GS-F35-TRACK-LOAD` | `( cylinder head dst handle -- )` | tagをzeroにし、logical順のsectorをコピー |
| `GS-F35-TRACK-STORE` | `( src cylinder head handle -- )` | 全tag検査・全sectorの私有copy後にtrack単位で更新 |
| `GS-F35-BATCH-BEGIN` | `( handle -- )` | 保存用のstagingを開始 |
| `GS-F35-BATCH-COMMIT` | `( handle -- )` | 全staged sectorsを追加allocationなしで反映 |
| `GS-F35-BATCH-ABORT` | `( handle -- )` | stagingだけを破棄。batchが無ければ何もしない |
| `GS-F35-EXPORT` | `( file handle -- )` | emptyなcaller出力fileへ元container＋COWを書く。fileは閉じない |

batch中のWRITE-SECTOR/TRACK-STOREはstagingだけを更新する。READ-SECTOR/TRACK-LOAD/EXPORTは拒否するため、途中の状態は読めない。上位層は全dirty trackの復号をstageし、すべて成功してからCOMMITする。どこかで失敗したらABORTし、raw trackの差分は上位cacheに残す。

EXPORTは非empty fileを拒否する。出力はcaller側でCreateNewした新規ファイルに限定する。出力失敗でCOWやbaseを変更せず、途中の出力を正規保存として公開しない。

例外は-4950（画像形式）、-4951（handle）、-4952（保護）、-4953（batch状態）、-4954（host file I/O）、-4955（allocation）、-4956（block/tag/出力状態）、-4957（媒体handle上限）。元のhost I/O値は`GS-F35M-LAST-IOR`へ残す。

## 私有実媒体の選定と保全

619件の正常800KB header候補をstreamingで再照合し、619件を読めた。header保護あり251件、保護なし368件。証跡は`build/floppy35-assets-ceb30b48e4e347d4bc6a38e10de62c73/800kb-flags.json`。

書込み用にはutility名`Copy II Plus v9.1 (1989)(Central Point Software)`の2IMGを選定した。7-Zipの全archive testは終了0。元ZIP全体のbackupと一致、entry全体を新しい私有fileへコピーした。

- 証跡：`build/floppy35-assets-7b6ff7d5681446f9b1a24a5a28cbe96a/asset-protection.json`
- ZIP原本/全backup SHA256：`F761FD0B7AD6BC263F6223C47A0619DC91E6A6DA7E1E17D510D6D6410EFC426C`
- 私有2IMG SHA256：`F74FF3BB8EE8AACE042E6211446B96FD2D15ACC4B5AA608B75CBBE7D465E6033`
- header：version0、format1、flags0、1600blocks、data offset64、data長819200。

System 6.0.1の選定候補はheader保護ありだったため、そのflagを解除せず保護試験用に保持した。TOSEC側System diskの7-Zip testは終了0、ZIP全backup・entryコピーを保持した。証跡は`build/floppy35-assets-a0fa1be973c9478da9a130c326001492/asset-protection.json`。直下のSystem/Install/Fonts ZIPは7-Zipがpayload末尾の余剰データを報告したため、正常write受入用には使わない。

ここまでの確認はarchive CRC、container構造、指紋の保全である。utilityやOSを起動して操作する試験はこの媒体taskの対象に含めない。元ZIP・私有copy・ROM・実媒体・backupはGitへ登録しない。

## 試験方法

```
python3 scripts/test.py floppy35-media
python3 scripts/test.py floppy35-media --floppy35 <800 KBの2IMG>
```

指定した2IMGは`build/test/floppy35-media/`への写しだけを使い、書込み禁止の印は写しで付け外しする。省くと、作った媒体を使う。入力の写しが変わらないことも比べる。合成geometry全1600sectors、tag拒否、track/batchのatomic更新、保護、異常container、既存global媒体との独立性を検査する。合成exportは指定した3sector以外の全byte、実媒体exportはLBA13の独立したXOR編集以外の全byteを比較する。

次の結果は、2026-12の`test-floppy35-media.ps1`によるもの。mainがsource確定後に直列実行し、1675646検査が成功した。入力指紋・元ZIP・全backup・私有entryは一致し、metadata保持、実媒体のread/writeと別保存の全byte照合、専用process終了を確認した。証跡は`build/floppy35-media-3ede34acd67c404fb4cda9fa20f21b24/result.json`。この結果は媒体層の試験であり、IWM結合・アプリ・OS操作の達成を表さない。
