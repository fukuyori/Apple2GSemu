# 800KBの3.5インチ媒体とIWM接続

2026-12-24、3116、3783〜3786/3790。レモンが指定した`disks/`の800KB媒体を使い、5.25インチ実媒体受入より先行した。5.25固有の3115/3628/3782は完了にしない。

3119のファイル走査で、下記の低水準試験に用いたCopy II Plusのディレクトリ参照異常を検出した。既存のflux・GCR・別保存試験とは別の条件であり、この画像をOS文書保存先には採用しない。整合性を検査したDISCQUESTへ変更する。[選定根拠](OS_FILE_OPERATIONS.md)を参照。

## モジュールと接続

coreはoptionalな`GS-IWM-SENSE-XT ( tick -- level )`を持ち、status readの同期後に呼ぶ。hook0なら従来の`GS-IWM-SENSE`を使用する。resetはhookを保持する。GS-TICKをcallbackから再入しない。

`apple2gs.fs`をGS語彙へ読み、`floppy-track.fs`、`gcr35.fs`、`floppy35-drive.fs`、`floppy35-media.fs`、`floppy35.fs`を明示ロードする。ロードだけではdriveを作らない。callerのread-only file handleを`GS-F35-IMPORT`へ渡して閉じ、IWM idle時に`GS-F35A-ATTACH ( media -- )`する。今回接続する実機器モデルはunit1のMFD51W、80cylinder・2head・5zone。unit2と5.25経路はsense1/磁束なしである。

phase3の立上りcommand、C031のhead/family、IWM devsel、motor、回転位置、senseを接続する。statusのreadyは独立した信号であり、raw磁束を禁止する条件へ追加しない。seekは固定参照同様に即時、zone変更は回転角度を比例保持する決定的モデル。実機の加減速やseek遅延を測定したものではない。各極性と固定MAMEとの差は[FLOPPY35_DRIVE_REFERENCE.md](FLOPPY35_DRIVE_REFERENCE.md)。

回転周期は`floor(859090890/RPM)` GS tick。trackのcell数は参照の`30318342/RPM`。cellを角度へ正規化して磁束時刻を作る。IWMのfast windowは28tickのbit周期を持ち、参照trackの平均cell幅とは小差があるため、既存のrecenterモデルで読み取る。writeは実際にcontrollerが出した時刻を保存し、元のbit格子へ強制しない。

C031のbit6 clear書込みごとに`912*262*30` tick後のmotor-off猶予を設定し、3.5側unit1/2選択で取消す。固定参照の30VBLを、書込み時点からの30frame分として近似したもので、現在のVBL位相への丸めまで同一ではない。IWM chip resetだけでは外部driveのmotorをresetしない。全体時刻を巻き戻すcold初期化は、先にgateを閉じてadapterを外す。

## 高速読取り

2026-12-25。`GS-F35A-ATTACH`は`GS-IWM-FAST-READ-XT`へ`GS-F35A-FAST-READ ( target -- done? )`を登録し、detachで外す。読取り中は、次の磁束位置を覚えたまま目標時刻まで1つのloopで進める。書込み、Q3時計、motor停止・disable-delayの期限前後、他driveは従来の`GS-IWM-RUN-STEPS`で処理する。

trackの組立ては、bit配列を作らずに磁束時刻を直接書く。`GS-FT-NEW-ORDERED`は昇順と範囲が保証された入力専用で、外部入力には検査付きの`GS-FT-NEW`を使う。

`scripts/test.py floppy35-read`は、全160 trackと、IWMの16 modeの乱数操作(seek、head切替、motor停止、書込みを含む)を従来処理と照合する。

`GS-F35A-PREBUILD ( -- )`は、まだ組み立てていないtrackを1本だけ先に作る。runnerは、時間合わせの待ちが残ったsliceで呼ぶ。driveがまだ使っていない先読みtrackは媒体と同じ内容なので、2MGの保存では復元と検査を省く。割当てに失敗した時は先読みをやめ、driveが使う時に従来どおり報告する。

## 原本と書込みの保持

全160surfaceをlazy cacheし、循環磁束のbaseとCOWを保持する。共通backendの上限は192handle・1track131072transition/pending。部分書込みや不正なsectorもraw overlayとして保持し、head移動・ejectで勝手に捨てない。有限heapの割当失敗は停止する。

`GS-F35A-EXPORT ( file -- )`は新規の空caller fileへ2MGを別保存する。全cached trackを周期内の隣接transition間隔からbit列へ復元し、全sectorのheader・metadata・一意性・checksum・epilogueを検査する。tagsの非zeroは2MGで表せないため保存を拒否する。全track成功後にだけ媒体層のbatchを確定する。どこかで失敗すればbatchを取り消し、出力は空、raw overlayは保持する。特殊な弱磁束・不正format・MFM・非標準timingまで2MGへ正規化できる契約ではない。

`GS-F35A-RAW-EXPORT ( file track head -- )`でrawを独自GSFT1LE形式へ別保存できる。これはWOZ/NIBではない。normal gate終了後は、baseへ戻った書込みも含めて再保存が必要になる。保存後B→元A→再度Bを全containerで照合した。

idleの`GS-F35A-DETACH`は全hookの所有権を照合し、保存前の変更があれば拒否する。`GS-F35A-DISCARD`は明示的に破棄を選ぶcaller専用。媒体handleはcallerが最後にFREEする。保存失敗時にrawを先に取り出してから破棄できる。通常playerは`-Floppy35Image`で明示接続し、3payloadを同一保存世代へ含める。[PLAYER.md](PLAYER.md)を参照。

## 実媒体受入

```
python3 scripts/test.py floppy35 floppy35-read
python3 scripts/test.py floppy35 --floppy35 <800 KBの2IMG>
```

指定した2IMGは写しだけを使い、書込み禁止の印は写しで外す。省くと、作った媒体を使う。次の記録は、2026-12の`test-floppy35.ps1`によるもの。

既存Sigmaを使い、ROM・OS・アプリ・GUIは起動しない。Copy II Plus v9.1を媒体データとして使う。ZIP CRC=0、完全ZIP backupとentry私有copyを作り、元ZIP/backup/private/sourceのhashを前後比較する。アプリの動作実績を表すものではない。

`build/floppy35-6a8829a1a9894ebeb31fdc43b07c4483/result.json`で10897検査が成功した。IWMのphase/command・data read/write/handshakeを通し、5zone両headのsectorを読み、LBA0の512byteだけを変更して別保存、再読込、元へ復元、再変更を照合した。不正な部分書込みは2MG出力0byteのまま拒否し、rawを保持した。

| 対象 | SHA256 |
| --- | --- |
| 元ZIP/完全backup | `F761FD0B7AD6BC263F6223C47A0619DC91E6A6DA7E1E17D510D6D6410EFC426C` |
| 元の私有2MG/復元出力 | `F74FF3BB8EE8AACE042E6211446B96FD2D15ACC4B5AA608B75CBBE7D465E6033` |
| 変更出力/再変更出力 | `81B957DFF2A26334854E94832ABE5919092946AC990D169EFED23D779E7E2D75` |

入力指紋一致、専用Sigma終了、stderr空。改変LBA0以外のheader/metadata/全sectorは元と一致した。正常rawは50050transition/400424byte、不正rawも53633transition/429088byteをGSFT1LEで保持した。

独立試験はdrive276、[GCR](GCR35_REFERENCE.md)642306、[媒体](FLOPPY35_MEDIA.md)1675646に成功した。動的sense込みIWM134は`build/iwm-flux-1292d6c37b8145baad602b5a3af23310/result.json`、拡張循環track133は`build/floppy-track-f9e9493b26554cc7a53de6f2396038d1/result.json`。既存IWM375、5.25合成結合785、machine82、disk-control2849、host-reset136866、player1195も成功した。host-resetは`build/host-reset-7022732989ed4b45aacd94dedf7572b9/result.json`、playerは`build/player-c5d22d89edb64d7eaece949fa77a1da4/result.json`。
