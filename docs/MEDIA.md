# 2IMG媒体とRAM COW

2026-12-23、tque3631。媒体ファイルとguestの512byte blockを分離する。形式は[CiderPress IIの2IMG format notes](https://ciderpress2.com/formatdoc/TwoIMG-notes.html)を照合した。原案へのリンクも辿ったが、今回の取得では本文に到達できなかった。原案本文を直接照合したという意味ではない。

## 対応する形式

署名2IMG、64byte header、version0/1、format1（ProDOS順）のみを扱う。block数はheaderから読み、正数であること、data lengthがblock数×512と一致すること、data offsetがheader以降であること、各chunkがファイル内に収まることを検査する。comment・creator dataはdata以降の順序で許可し、間のpaddingも保存する。headerのreserved16byteは0を要求する。flags bit31をwrite protectionとして扱い、他のflagsは解釈せず元のbytesを保存する。

52byte headerやWOOFのdata length=0など、format notesに記載された古い形式の例外は今回の対応範囲に含めない。DOS順・nibble形式、filesystem修復、OS版判定、volumeの初期化も行わない。候補assetの65534blocksは固定応答ではなく、選定2IMGのheaderから得る容量である。

## APIと所有権

`src/apple2gs.fs`は語をロードするだけで媒体を自動mountしない。

| API | 契約 |
| --- | --- |
| `GS-MEDIA-MOUNT ( path length -- )` | R/Oで開き全containerをRAMへsnapshotしてclose。失敗はTHROW。成功が確定するまで現在のmountとCOWを保持 |
| `GS-MEDIA-UNMOUNT ( -- )` | base snapshotとCOWを解放。保存していないCOWは破棄 |
| `GS-MEDIA-READ ( block destination -- error )` | 512bytesをcallerのbufferへ転送。COWがあればそちらを優先 |
| `GS-MEDIA-WRITE ( block source -- error )` | 512bytesをRAM COWへcopy。初回write時だけblockを確保。baseとhost fileには書かない |
| `GS-MEDIA-SNAPSHOT ( destination capacity -- bytes error )` | header・padding・COW反映payload・trailingを一つのRAM bufferへcopy |
| `GS-MEDIA-EXPORT-TO ( file-id -- error )` | callerが用意した新規出力handleへcontainerをstreamしflush。pathの選択やfile作成・closeは行わない |

`GS-MEDIA-MOUNTED/BLOCKS/LOCKED`が媒体状態、`GS-MEDIA-DIRTY`がCOWにあるblock数を示す。同じblockの上書きではdirty数を増やさない。bufferはcallerが所有する有効なhost memoryで、media内部のbase・overlay領域を転送先として渡さない。mountを成功させると、それまでの媒体のCOWは解放される。

全container分のRAMに加えblockごとのpointer tableを確保し、dirty blockごとに512bytesを追加確保する。選定32MiB媒体のbase snapshotは約32MiB、pointer tableは64bit環境で約512KiBとなる。container全体は既存asset検査と同じ64MiB上限とし、超過fileはallocation前に対応範囲外として拒否する。

選定assetはSigmaの既定32MiB heapではbaseがほぼ全域を占めてoverlay tableを確保できない。既存Sigmaの`-m128M`でdictionary/heap容量を設定して利用する。`scripts/test-media.ps1`は`-MemoryMiB 128`が既定で、実行reportにも値を残す。Sigmaの再ビルドは行わない。容量不足はmountまたはwriteのallocationエラーとして返し、既存mount/COWを保持する。

## エラー

READ/WRITEは0=成功、1=unmounted、2=block範囲外、3=locked、4=allocation失敗。exportの5はhost I/O失敗、snapshotの5はbuffer不足である。SmartPortのエラー番号とは別で、上位層が変換する。

mountのTHROWは-4710=形式または対応範囲外、-4714=allocation失敗、-4715=host I/O失敗。`GS-MEDIA-LAST-IOR`は最後に行ったnative file operationのiorであり、SmartPortエラーではない。失敗したmountで既存媒体を解除せず、失敗したREADでdestinationを書き換えず、locked/range errorのWRITEでCOWを変更しない。

## exportのファイル保護

`GS-MEDIA-GENERATION`は正常なmountによる媒体交換、およびunmountで更新する。失敗したmountでは保持する。非同期controllerは受付時の世代と完了時の世代を比較し、別媒体への誤った書込みを防ぐ。

media APIはhost fileをW/Oで開かない。出力handleをcallerから受け取るため、新規出力先であることはhost側の契約で保証する。標準`CREATE-FILE`は既存fileをtruncateするので、このmoduleでは使わない。

host helperは専用作業場所で`FileMode.CreateNew`による新規temporaryを作り、そのfileだけをForthへ渡す。成功・close後に上書きを許さないmoveで新しいexport先へ公開する。失敗時の部分出力はこのtemporaryだけに残り、baseとCOWは保持する。既存fileやbaseへの書戻し操作をexportと呼ばない。

## 検証

`scripts/test-media.ps1`が小型合成2IMG、locked、paddingとtrailing metadata、対応外headerを作り、境界・COW・read-after-write・mount失敗時の状態保持を検証する。export先はPSで新規作成し、出力containerを別に構成した期待bytesと全byte比較する。readonly出力handle・invalid handleの失敗、元image・source・runner・Sigmaの前後指紋も検査する。

`-Image <作業copyの2mg>`は選定assetのSHA256を照合して追加検証する。65534block容量と、hostが抽出した先頭・最終block期待値にREADを比較する。実媒体や元ZIPを変更しない。guestのOS起動・filesystem全体の整合性はこのAPI試験の結果とは別に記録する。

実copyを含む正式試験は`-m128M`で21676検査成功。先頭・最終blockの比較に加え、最終block65533へのRAM COWとread-after-write、先頭blockとbase snapshotの不変、block65534の範囲外判定を確認した。32MiB heapの別processでは、large mount allocation失敗時の旧mount/COW保持と、heap不足時のWRITE error4・dirty不変を1049検査で確認した。source・runner・Sigma・元imageの指紋は両processの前後で一致した。

32MiB profileはSigma VM内の固定heapを対象とし、host OSのメモリーを枯渇させる試験ではない。allocation失敗後に確保済み領域を解放し、既存COWの読出しを再確認する。


## version0互換

選定assetはcreator RVLW、header64、version0、format1、65534blocks、payload offset64であり、comment24bytesを持つ。headerを1へ変更せず、そのまま読み込む。

format notesはversionを1と記載する。一方、同著者の[CiderPress `TwoImgHeader::UnpackHeader`](https://github.com/fadden/ciderpress/blob/b42cc8efe9930b8c3a4839158d41e2e3c0046ec5/diskimg/TwoImg.cpp#L334)は共通の64byte headerをdecodeし、versionが1を超えた場合だけ対応外にする。この0/1互換を採用し、2以上は引き続き拒否する。CiderPress2も共通headerで処理し、version差を警告する。資料に反してversion0が正式1と同義だと断定せず、既存実装との互換として扱う。

固定取得source SHA256は51E18EC7F722F90650ABA5577BA80BC7F67B37BC3CDFC7D6E78CC96CFC1FAF19、LICENSE.txtはBSD-3-Clause。形式契約の照合だけに使用し、コードを移植しない。version0合成imageのREAD/COWとexport header保持も試験する。
