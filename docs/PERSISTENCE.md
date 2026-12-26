# 設定と媒体の自動保存・自動引継ぎ

2026-12-24、3118、3769〜3772。レモンが推奨案の自動保存・自動引継ぎを選択した。媒体付きのplayerは、正常終了時に媒体と256byte PRAMを同じ世代へ保存し、次回の同じ起動指定で引き継ぐ。

3792/3793で、optional `-Floppy35Image`を同じ保存世代へ加えた。指定無しは従来の4role identity/key、schema1、2payload、selection形を維持する。指定ありはseed ZIP/2MGのpath・length・hashをFloppy35 roleとしてidentityへ追加し、schema2の`media.2mg`・`pram.bin`・`floppy35.2mg`・manifestを検証してからcurrentを原子的に置換する。既存保存先を上書き移行せず、異なるidentityとして管理する。

3894で、optional `-Floppy525Image`を加えた。指定した時だけ、Floppy525 roleをidentityへ追加し、schema3で`floppy525.dsk`を同じ世代へ保存する。この時はblock媒体を省略でき、省略した世代には`media.2mg`を置かない。schema1と2の形とキーは変えていない。

3.5画像の準備は全backup/CRC/read-only privatecopy。保存時はstrict800KB formatと全payload/source/hash/CASを再照合し、欠損や破損、schema不一致ではseedへ黙って戻さない。旧generationと、前回currentは保持する。3.5のquiesce・save・raw退避・endのerrorも正常世代公開を止める。timeout時のRAM raw取得は保証せず、前の世代を保持する。

legacy102検査は`build/player-state-test-cb60681fa2ad4973a9a936ce2b0bc7c2/result.json`、3asset/CAS/中断/破損51検査は`build/player-state-floppy35-39b5113e6ae246edb9e1fff114d20765/result.json`。通常playerのheadless2回でschema2のsaveA→loadA→saveBも成功した。[PLAYER.md](PLAYER.md)に証跡とnative受入手順を記録する。

## 起動方法

```powershell
# 同じ元媒体・seed PRAMの組合せでは、前回の正常保存を自動で使う。
pwsh -NoProfile -File scripts/run-player.ps1 -RunWindow `
  -StorageImage 'disks/System Software 6.0.1 Harddisk (1989)(Apple).zip' `
  -Pram 'build/pram-probe-3635/PRAM-ROM01-tool-verified-20261223.bin'

# 保存先を指定する。相対指定はrepo rootから解釈する。
pwsh -NoProfile -File scripts/run-player.ps1 -Headless `
  -StorageImage 'disks/System Software 6.0.1 Harddisk (1989)(Apple).zip' `
  -Pram 'build/pram-probe-3635/PRAM-ROM01-tool-verified-20261223.bin' `
  -StateDirectory data/my-player-state -MaxSlices 10

# 保存先を読まず、元の入力から起動する。既存の世代は変更しない。
pwsh -NoProfile -File scripts/run-player.ps1 -Headless -NoPersistence `
  -StorageImage 'disks/System Software 6.0.1 Harddisk (1989)(Apple).zip' `
  -Pram 'build/pram-probe-3635/PRAM-ROM01-tool-verified-20261223.bin' `
  -MaxSlices 10
```

既定保存先は`data/player-state/`。`data/`全体はGit除外済み。正常終了は有限予算の終了または利用者のclose/停止要求で、主・追加・cleanup・detach・frame・媒体errorがすべて0の場合を指す。CPU STP・例外・process timeoutでは次回用の参照を更新しない。

`PrepareOnly`と既定の準備実行は保存先を作成しない。`NoPersistence`も保存先を読書きせず、従来の私有診断exportだけを生成する。Headlessも媒体付きなら自動保存するので、試験には専用StateDirectoryを指定する。

保存対象は媒体内容とPRAMであり、CPU/RAMを含む実行途中の状態保存ではない。通常RTCは既決のとおりPCローカル日時を起動時に一度取り込み、以後は仮想時刻で進む。保存したPRAMの読込みによりRTC秒の初期方針を変更しない。

## 保存先の対応付け

元ROM・MCU・元媒体・seed PRAMの絶対path、length、SHA256からidentityを作る。Windowsではpathの大文字小文字を正規化する。元入力の内容やpathが変わる場合は別の組合せとして扱い、以前の保存内容を消さない。

```text
data/player-state/<identity>/
  store.lock
  current.json
  generation-<id>/
    media.2mg
    pram.bin
    manifest.json
  generation-<previous-id>/...
```

元ZIP、元PRAM、ROM、以前のexportを上書きしない。世代ごとに完全な媒体copyとPRAMを作り、古い世代は自動削除しない。currentには現在世代・前世代・manifest指紋を記録する。

## 保存の順序と保全

1. 実行前に排他lockを取得する。同じidentityの同時起動は待ち続けずに拒否する。
2. current、schema、identity、manifest、媒体/PRAMの長さと指紋を照合する。保存内容が破損していれば停止し、元入力へ黙って戻さない。
3. 選択した媒体とPRAMを実行用の私有copyへ固定する。元入力・helper・私有snapshotの指紋も記録する。
4. 終了直前に受付済みの媒体転送があれば、CPU命令を再開せず最大64内部clock機会で完了を待つ。失敗・未完了は-4890で保存を拒否する。実行中のwriteを取り消して保存済みと扱わない。
5. 私有media exportとPRAM出力が完成し、すべての入力/出力を検証してから新世代へcopyする。各fileはCreateNewで作りFlushする。
6. currentが開始時から変わっていないこと、新世代の両payloadとmanifestが一致することを再照合し、同じdirectory内でcurrentを一度だけ置換する。既存pointerはFile.Replace、初回は置換しないMoveを使う。
7. 終了・例外の両方でlockを解放する。公開前に失敗した場合はcurrentを更新せず、前回の正常世代を保持する。

保存先や世代のreparse point、directory外へのpath、名前の不正、identity不整合は拒否する。通常の保存APIは旧世代を編集しない。失敗した実行の診断copyと、次回の正常起動に使うcurrentは別の記録である。

## APIと結果

`scripts/player-state.ps1`はsource identity、open/read/publish/closeのhelperを定義する。playerはhelperも私有copyから実行し、元helperとcopyの指紋を残す。store lockは読込みから実行・保存の完了まで保持する。

`run-player.ps1`の結果には`persistence.enabled / directory / loadedGeneration / savedGeneration / saved / pramOutput`を追加した。私有PRAM入力の元path・copy・指紋は`execution-inputs.json`に記録する。

## 検証結果

- 世代store：102検査成功。A→B→reopen、旧世代と原本保持、排他、保存途中の例外、current CAS、payload/manifest破損、size境界、reparse/出力先変更拒否を検査。証跡`build/player-state-test-ecb31f33f2f647b7bcb31799b1cd064c/result.json`。
- 終了時の転送完了：4207検査成功。受付済WRITEのCOW反映・base不変、READ、他event保持、CPUを実行しないこと、64回目完了成功・65回目予定の有限拒否を検査。証跡`build/player-storage-drain-23620f7ea0f244a4b0532cb6162e129c/result.json`。
- player接続：21検査成功。実ROMを短く2回起動し、自動保存・読込み、NoPersistence/PrepareOnlyのstore無変更、timeout時の旧世代保持、破損PRAM拒否を検査。証跡`build/player-persistence-a85002238292448bba17a5ee7c65f0aa/result.json`。試験用に変更した媒体/PRAMはcopyだけで、ゲストOSのファイル保存実績とは区別する。
- 3772のnative受入も成功。レモンの開始指示後、cab7705で窓を2回開き、双方ともclose理由1・主/追加/cleanup/detach error0で正常保存した。1回目の`generation-205c239d98ed4d55b5438a304bcef63c`を2回目が読み込み、`generation-dfea2e8baac149db8de64b4228f76cfc`を保存。PRAMと媒体の実入力hash、旧世代payload保持、元入力とsource指紋を照合した。CPU stepsは725000/986000。証跡`build/player-persistence-native-12735e71dc3848a3842c0e04189b203a/result.json`と各runのreport。通常のdata保存先は使わず、試験専用storeで実行した。ゲストOS上のファイル作成・設定変更の操作受入は3119で扱う。

```powershell
pwsh -NoProfile -File scripts/test-player-state.ps1
pwsh -NoProfile -File scripts/test-player-storage-drain.ps1
pwsh -NoProfile -File scripts/test-player-persistence.ps1
# 既定は準備のみ。窓を2回開く受入は開始指示後に-RunWindowを付ける。
pwsh -NoProfile -File scripts/test-player-persistence-native.ps1
```
