# 単体で動く実行ファイル

2026-12-26。`run-player.ps1`とSigmaを使わずに動く実行ファイルの内部を記す。

| 部分 | ファイル | 状態 |
|---|---|---|
| 引数、ヘルプ、版 | `src/app-cli.fs`、`VERSION` | 実装済み(#3917) |
| ROMとディスクの読込み | `src/app-files.fs` | 実装済み(#3918) |
| 保存、引継ぎ、二重起動の防止 | `src/app-save.fs` | 実装済み(#3919) |
| 実行途中の状態の保存と復元 | `src/state.fs` | 実装済み(#3129) |
| 起動スクリプト | `src/app-script.fs` | 実装済み(#4056)。[START_SCRIPT.md](START_SCRIPT.md) |
| ゲームパッド | `src/app-pad.fs`、`src/app-pad-window.tcl` | 実装済み(#4057)。[GAMEPAD.md](GAMEPAD.md) |
| 起動と終了 | `src/app.fs` | 実装済み |
| 作成スクリプト | `scripts/build-release.ps1`(Windows)、`scripts/build-release.sh`(Linux、macOS) | 実装済み(#3920、#4285) |

2026-12-26にレモンが窓で受け入れた。System 6の起動、音、文字と色、Finderでのフォルダー作成、F12と閉じるボタンでの終了、保存と次回への引継ぎ、二重起動の拒否を確認した。同じ日に、`$C01E`の修正後の版で、3.5インチのArkanoid IIが窓で動作することもレモンが確認した。5.25インチは、窓なしの比較だけ。

## 作り方と使い方

```powershell
pwsh -NoProfile -File scripts/build-release.ps1
build/release/apple2gs.exe --rom roms/ROM --mcu-rom roms/341s0345.bin --pram <256byteのPRAM> `
  --char-rom roms/344s0047.bin --disk <2IMGかZIP>
```

`build/release/apple2gs.exe`ができ、Sigmaの`SDL3.dll`も隣に写す。ROMとディスクは含まない。署名はなく、配布物ではない。署名済みのものがあっても上書きする。

LinuxとmacOSでは`./scripts/build-release.sh`を使い、`build/app/apple2gs`ができる。BashとPerlで動く。macOSのものは、`build/app/bin`と`build/app/lib`へのリンクになる(理由は「macOSのpkg」)。ファイルと外す語の一覧は`app-source.ps1`から読むので、変える時は`app-source.ps1`だけを直す。組み立てたソースが`build-release.ps1`のものと1 byteも違わないことを、2026-12-30に確かめた。`--source-only PATH`は、そのソースを書き出して終わる。

## リリース用の作成

ビルドは`build-release`だけが行う。ほかのスクリプトは、できているものを包むだけで、なければ止まる。配布するファイルは、どの機種でも`dist`にできる。署名付きの作成はレモンだけが行う。

| | Windows | Linux | macOS |
|---|---|---|---|
| 1. ビルド | `build-release.ps1` | `build-release.sh` | `build-release.sh` |
| 2. インストール用 | `build-installer.ps1 -Sign` | `build-linux-packages.sh` | `build-macos.sh`(公証まで行う) |
| 3. ZIP | `build-zip.ps1 -Sign` | `build-zip.sh` | `build-zip.sh --sign` |

### Windowsの実行ファイルとZIP

```powershell
pwsh -NoProfile -File scripts/build-release.ps1     # build/release/apple2gs.exeを作る。署名はしない
pwsh -NoProfile -File scripts/build-zip.ps1 -Sign   # 実行ファイルに署名し、dist/apple2gs-<版>-windows-x64.zipを作る
```

- 署名は`build-zip.ps1`と`build-installer.ps1`の`-Sign`で行う。先に動かした方が`build/release/apple2gs.exe`に署名し、後の方はそれをそのまま使うので、両方に同じ実行ファイルが入る。
- 実行ファイルに署名がない時、ZIPの名前は`-unsigned.zip`で終わる。確認用で、配布しない。
- 版は`VERSION`から読み、ファイルのプロパティにも入れる。Sigmaの私有の複製から署名を外して版の情報を入れ、その複製で実行ファイルを作る。インストール済みのSigmaは変更しない。
- 署名には、証明書の名前を入れた環境変数`CODESIGN_CERT`と、Windows SDKの`signtool.exe`を使う。時刻印も付け、署名と時刻印が有効なことを確かめる。
- ZIPには、実行ファイル、ゲームパッドの読取りに使う`SDL3.dll`(Sigmaに付属するものをそのまま使う。署名はしない)、`packaging/README.txt`、`LICENSE`、`licenses`、Sigmaのライセンス表示を入れる。一覧は`scripts/release-parts.ps1`にあり、インストーラーと共通。ROMとディスクは入れない。
- コンソール窓は残す。窓のタイトルはSigmaに固定で書かれているため、変えていない。
- 2026-12-26にレモンが当時の`-Sign -Zip`で実行し、成功した。ZIPを展開した実行ファイルで、署名と時刻印が有効なこと、版の表示、エラー表示を確認した。ただし、この時のファイルは`$C01E`と二重起動の修正前なので配布しない。

### インストーラー

```powershell
pwsh -NoProfile -File scripts/build-installer.ps1 -Sign    # 配布用。ビルド済みの実行ファイルからdist/apple2gs-<版>-windows-x64-setup.exeを作る
pwsh -NoProfile -File scripts/build-installer.ps1 -Check   # 設定の検査だけ。何も作らない
```

- Inno Setup 6を使う。設定は`installer/apple2gs.iss`。`-Sign`で、実行ファイル、インストーラー、アンインストーラーに署名する。
- 管理者権限は使わず、利用者ごとに入れる。選ぶと、その利用者のPATHへ追加し、アンインストールで取り除く。
- スタートメニューには、起動スクリプトの一覧、使い方、アンインストールを置く。
- アンインストールしても、`%LOCALAPPDATA%\Apple2gs`の保存は残る。
- 動作中のエミュレーターを自動では閉じない。閉じると保存されないためである。
- 2026-12-26にレモンが当時の`-Sign -Zip`で作成した。実行ファイルとインストーラーの署名と時刻印、版、ZIPの中身を確認した。

### Linuxのdeb

```sh
./scripts/build-release.sh          # build/app/apple2gsを作る
./scripts/build-linux-packages.sh   # dist/apple2gs-<版>-linux-amd64.debを作る
./scripts/build-zip.sh              # dist/apple2gs-<版>-linux-amd64.zipを作る。zipコマンドが必要
```

- Linuxで実行する。必要なものは、PATHにあるSigma、Perl、`dpkg-deb`。PowerShellとPythonは使わない。
- 実行ファイルは`/usr/bin/apple2gs`に入れる。文書は`/usr/share/doc/apple2gs`に入れる(`LICENSE`、`packaging/README-linux.txt`、`licenses`、Sigmaのライセンス表示)。ROMとディスクは入れない。
- 版は`VERSION`から読み、実行ファイルの`-V`と一致しなければ止まる。
- Sigmaのライセンス表示は、Sigmaのdebの文書か、Sigmaの実行ファイルのフォルダーから取る。見つからない時は止まる。
- 音(`libpulse0`か`libasound2`)と、ディスクの画面(`tk`)は推奨、ゲームパッド(`libsdl3-0`)は提案のパッケージにした。なくても起動はする。
- debとZIPには署名しない。
- 2026-12-30にUbuntuで試しに作った。中身、所有者と権限、取り出した実行ファイルの`-V`と`--help`、`apt-get install --simulate`に問題はなかった。

### macOSのpkg

```sh
scripts/build-release.sh      # build/app/binとbuild/app/libを作る
scripts/build-macos.sh        # 署名と公証の付いたdist/apple2gs-<版>-macos-arm64.pkgを作る。レモンだけが実行する
scripts/build-zip.sh --sign   # dist/apple2gs-<版>-macos-arm64.zipを作る。中のSigmaの署名を確かめ、そのまま使う
```

- AppleシリコンのMacで実行する。`build-macos.sh`と`notarize-macos.sh`にオプションはない。必要なものは、PATHにある署名済みのSigma、Xcodeのコマンドラインツール、キーチェーンの「Developer ID Installer」の証明書。公証には`xcrun notarytool store-credentials`で登録したプロファイルも使う。
- `SAVESYS`の実行ファイルには正しい署名ができない(#4430)。中身がMach-Oの後ろに付くためで、署名し直すと中身が消える。そのため、署名済みのSigmaをそのまま入れ、エミュレーターのソースを横に置く。`/usr/local/bin/apple2gs`は、両方をつないで起動する短いスクリプト。
- 入れる場所は、`/usr/local/bin/apple2gs`、`/usr/local/lib/apple2gs`(Sigma、ソース、画面のTclファイル)、`/usr/local/share/doc/apple2gs`(`packaging/README-macos.txt`、`LICENSE`、`licenses`、Sigmaのライセンス表示)。ROMとディスクは入れない。
- 起動のたびにソースを読む。M5で0.03秒。`--resume`とF1の保存は、ソースとSigmaの内容から計算した番号が同じ時だけ使える。
- `build-macos.sh`はビルドをしない。pkgに署名した後、`notarize-macos.sh`を呼んで公証まで行う。公証だけが失敗した時は、署名済みのpkgが`dist`に残るので、`scripts/notarize-macos.sh`だけをやり直す(レモンだけが実行する)。ZIPには公証の結果を付けられないので、Gatekeeperの判定まで済んだ形で配るのはpkgだけになる。
- `notarize-macos.sh`は、`dist/apple2gs-<版>-macos-arm64.pkg`(署名済み)を公証へ送り、結果をpkgに付け、Gatekeeperの判定を確かめる。ビルドと署名はしない。公証済みなら送らずに確かめるだけ。プロファイルは`notarytool`、`sigma`、`notary`の順に探す。
- 2026-12-30にM5(macOS 27.2.1)で署名なしのpkgを作った。中身、Sigmaの署名、`-V`、`--help`、誤った指定の終了コード、System 6の起動と保存、`--resume`(続けて動かした場合と状態が一致)に問題はなかった。

### GitHubでのリリース登録

`.github/workflows/release.yml`が、Linuxのdebだけを自動で登録する。

- `v<版>`のタグをプッシュすると、debを作り、debとSHA-256を付けたリリースの下書きを作る。タグと`VERSION`が一致しなければ止まる。
- Windows版とmacOS版は、手動で下書きに追加してから公開する。
- Actionsの画面から手動で実行した時は、debを作って実行結果に残すだけで、リリースは作らない。
- Sigmaは、公開されている最新のdebを使う。
- ROMが必要な試験はCIではできない。タグを付ける前に手元で行う。

## 起動の順序

入口は`GS-APP-MAIN`。引数がない時は、`src/app-pick.fs`が[起動スクリプトの一覧](START_SCRIPT.md#一覧から選ぶ)を開く。選んだスクリプトは、自分自身をもう1つ起動して動かし、その出力をコンソールへ流す。終了コードが0でなければ、出力を理由として一覧に戻る。

1. 引数を読む。ヘルプと版の表示なら、ここで終わる。
2. `GS-APP-LOAD`が、ROM、文字ROM、`--pram`、ディスクを読む。続けて保存先を開き、前回のディスクの保存があれば、その内容に置き換える。
3. `GS-APP-POWER-ON`が、`run-player.ps1`と同じ順に機体を組み立て、ディスクを付ける。時計はPCの地方時から始める。IIgsの設定は[設定ファイル](SETTINGS.md)から入れる。
4. `GS-APP-PLAY`が窓を開き、閉じられるまで動かす。
5. `GS-APP-ENDED`が、正常に終わった時だけ保存する。

読込みの失敗は、理由と、指定した引数とファイルを表示し、窓を開かずに終了コード1で終わる。指定したファイルは読むだけで、書き込まない。

## 保存

ここではディスクの続きと`--resume`の状態を扱う。IIgsの設定とゲームパッドの割当ては、変えた時に[設定ファイル](SETTINGS.md)へ書く。

保存先は、`--state-dir`で指定したフォルダー。省略すると`%LOCALAPPDATA%\Apple2gs`(この変数がなければ`HOME`の下の`Apple2gs`)。`run-player.ps1`の`data/player-state`とは別で、互いに読まない。

```text
<保存先>/<8桁の番号>/lock          使用中の印
<保存先>/<8桁の番号>/slot-1.bin 〜 slot-5.bin   F1で保存した状態
<保存先>/<8桁の番号>/1/            保存の枠1
<保存先>/<8桁の番号>/2/            保存の枠2
  disk.2mg  floppy35.2mg  floppy525.dsk  disks.dat  save.dat  state.bin
  swap-2.2mg  swap-3.dsk …    起動中に入れたディスク
```

- **番号:** 起動時に指定した各ディスクの、大きさとCRC32から決める。IIgsの設定や`--pram`では変わらない。名前や場所が変わっても、内容が同じなら同じ保存を使う。ZIPと、それを展開した2IMGも同じになる。1つでも違えば別の保存になる。
- **2つの枠:** 新しい保存は、使っていない方の枠へ書く。各ファイルを読み直してCRC32を記録し、最後に目録`save.dat`を置く。途中で止まった枠には目録がないので、次の起動は前回の保存を使う。ディスクへの同期(電源断への備え)は行わない。
- **ディスクのファイル:** 変更を反映した普通のディスクイメージなので、そのまま取り出して使える。
- **破損:** 大きさ、CRC32、目録のどれかが合わなければ、場所と戻し方を表示して止まる。黙って古い方へは戻さない。
- **保存しない時:** `--no-save`、エラーでの終了、ゲストがCPUを止めた時。前回の保存は残る。
- **二重起動:** `lock`を開いたままにする。自分の番号を書いたファイル`lock-<番号>`を作り、`lock`へ改名し、開いて自分の番号が読めた時だけ起動する。Windowsでは開いているファイルへ改名で上書きできないので、上書きできた`lock`は前回の異常終了の残りである。同じ瞬間の起動は、最後に改名した1つに決まる。番号は、時刻と、時計を4,000回読んだ値を混ぜた数である。以前は時刻とメモリーの位置で、位置が毎回同じだったため、同じマイクロ秒に始めた2つが両方とも起動できた。`app-save`の試験は、Windowsで、4つを同じ時刻に始めることを繰り返して確かめる。待ち時間には頼らない。Windows以外ではこの方法は働かない。
- **コンソール窓を閉じる、または強制終了すると、保存されない。** 終了には、画面の窓の閉じるボタンかF12を使う。
- **実行途中の状態:** `state.bin`は、エミュレーターのデータ領域とヒープをそのまま書いたもの。先頭に、目印、作成ごとの番号、保存の番号、ヒープの大きさ、全体のCRC32を置く。`--resume`の時は、すべて確かめてから今の状態を置き換え、時計をPCの時刻に合わせる。合わなければ、理由を表示して止まり、何も変えない。最新の保存の分だけを残す。書けなかった時は知らせて、ディスクの保存は続ける。
- **スロットの状態(F1〜F4、#4146):** `slot-1.bin`〜`slot-5.bin`。形式は`state.bin`と同じで、保存の番号は0。ディスクの一覧と交換の予定も入れ、ドライブにないディスクも保存の前にメモリーへ読むので、1つのファイルだけで戻せる。終了時の保存には頼らない。`.new`に書き終えてから置き換えるので、失敗しても前の状態が残る。窓と音の変数(`GS-PN-HOST-LOW`〜`GS-PN-HOST-HIGH`)は、どちらの保存にも含めない。戻す前にファイル全体を確かめ、使えなければ何も変えない。戻した後は、入力をやり直し、時計をPCの時刻に合わせ、ディスクをすべてメモリーに置いたままにする。
- 状態は、ディスクより先に書く。5.25インチの保存は、ゲストが書込み中なら、その書込みを終わらせるためである。
- 窓は状態に含めない。開き直した時に、押されていないキーとマウスのボタンをゲストへ伝える。
- 3.5インチと5.25インチに、通常の形式で表せない書込みがあると、保存は失敗する。`run-player.ps1`のような磁束の書出しは、まだない。

## 起動中のディスクの入替え

Ctrl+F1(macOSはOption+F1)で画面を開く。2026-12-27、#3980。操作は[利用の手引き](USER_GUIDE.md#ディスクを入れ替える)、決めた経緯は[DISK_SWAP_PLAN.md](DISK_SWAP_PLAN.md)。

- **画面:** `src/app-disk-window.tcl`を作成時に実行ファイルへ埋め込み、SigmaのTcl/Tk連携で`wish`へ送る。Tkは表示と選択だけを行い、検査と判断は`src/app-disk-window.fs`が行う。閉じるたびに`wish`を終わらせる。
- **交換:** `src/app-disks.fs`の`GS-DISK-CHANGE`を、入力を見るたびに呼ぶ。取り出してから180画面分(約3秒)は空にする。空の時間がないと、System 6のFinderは交換に気付かない。空の間に見に来ないソフトのために、3.5インチのドライブは「ディスクが替わった」信号を、ゲストが確認するまで残す(#3989)。書込み中は取り出さない。ドライブが回っている時は、約3秒まで止まるのを待つ。
- **ドライブ:** 起動時に指定がなくても、3.5インチと5.25インチのドライブを空のまま接続する。ゲストが自分で取り出した3.5インチにも、次のディスクを入れられる。
- **一覧:** ディスクは、種類と、元のファイルの大きさとCRC32で見分ける。32枚まで(最初の2枚は起動時の指定)。変更のないディスクは、取り出すとメモリーから消す。変更のあるディスクは、終了までメモリーに置く。同時に置けるのは種類ごとに8枚で、超えると新しいディスクを断る。
- **保存:** `disks.dat`に、目印、保存の番号、2台に入っているディスク、一覧、CRC32を書く。番号が`save.dat`と合わなければ使わない。壊れていれば止まる。以前の版の保存には`disks.dat`がなく、そのまま読める。`floppy35.2mg`と`floppy525.dsk`は、入っているかどうかに関係なく、起動時に指定したディスクの内容である。
- 使われなくなった`swap-`のファイルは消さない。

## 受け付けるファイル

- **ROM:** 大きさとCRC32で確かめる。`run-player.ps1`がSHA-256で確かめているものと同じファイルだけを使える。SigmaにSHA-256の語がないため、CRC32を使う。
- **2IMG:** 検査は`src/media.fs`と`src/floppy35-media.fs`が行う。ZIPから読む時も同じ検査を通る。
- **ZIP:** 2IMGを1つだけ含むもの。一時ファイルは作らず、メモリーの中で展開し、CRC32を確かめる。
- **5.25インチ:** `.dsk`と`.do`。ProDOS順のファイルも同じ大きさなので、名前で見分ける。

ZIPはSigmaの`ZIP-OPEN`などを使わず、`src/app-files.fs`が一覧を読む。Apple IIgsのディスクのZIPには、圧縮データの後ろに4 byteの余りがあるものがあり、Sigmaの`ZIP-READ`はこれを拒否するためである。手元の1,175個では26個が該当した。余りを除いて展開し、CRC32が合う時だけ使う。`run-player.ps1`の3.5インチは、このZIPを今も拒否する。

## コード領域

3.5インチ、5.25インチ、引数、読込み、保存、起動、実行途中の状態、ディスクの入替え、起動スクリプト、ゲームパッド、スロットをすべて含めた空きは2,993 op(2026-12-28、上限は65,535 op)。残しておく空きの下限は2,000 opなので、あと約990 op使える(下限は2026-12-27、レモンの了承で4,500 opから下げた)。大きな機能を足す時は、先に使わない処理を外して空きを増やす。Sigma付属の語のうち、グラフとZIPの部分は読込みの直後に`FORGET`で消す(+1,640 op)。`CRC32`と`INFLATE`は組込みなので残る。図形の`FRAME`以降をすべて消し、使う11語を書き直すと約600 op増やせるが、Sigmaの内部用の語(`GFX-`)に頼るので、足りなくなった時の次の手とする。実行ファイルで使わない87語は、`scripts/app-source.ps1`が作成時に外す。一覧も同じファイルにある。必要な語を外すと、作成が失敗する。2,000を下回りそうなら止めて相談する。上限の65,535 opはSigmaの固定値で、設定では変えられない。拡張(CRC32、`INFLATE`)の読込みに約1,400 opを使う。

## 試験

```sh
python3 tests/test.py app-cli app-script app-pick app-pad app-save app-state app-slots app-disks app-disks-save app-load
python3 tests/test.py app-state app-slots app-disks app-load --disk <System 6のハードディスク> \
 --floppy35 <2IMG> --second <2IMG> --floppy525 <dsk> --char-rom roms/344s0047.bin
```

引数のない`tests/test.py`にも、この10本が入る。`app-cli`と`app-pick`の他には私有のROMが要り、`app-pick`、`app-pad`、`app-disks`には`wish`が要る。ない時は飛ばす。どれも窓は開かず、保存先は`build/test/<名前>/`の中を使う。`--disk`などを付けると、検査が増える。256 byteのPRAMは`--pram`で指定でき、省くと空のものを使う。試験の本体は`tests/test_app.py`、試験用の実行ファイルのソースは`tests/app/`にある。

- `app-reset`: キーボードとマウスの割込みを使っている時にControl-Resetしても、ROMが起動し直すことを確かめる。System 6の`--disk`を付けると、FinderからResetして、同じ画面のFinderへ戻ることも確かめる。
- `app-state`: 続けて動かした時と、保存して`--resume`で続けた時のメモリーが同じことを確かめる。`--disk`などを付けると、ディスクの転送中や、キーとボタンを押したままの保存も含む。
- `app-slots`: F1の後とF4の後で、CPU、メモリー、画面、ディスクが同じことを、同じ実行、後の実行、ディスクを替えた後で確かめる。
- `app-disks`、`app-disks-save`: 交換の時間、書込みの引継ぎ、使えないファイル、保存、`--resume`、壊れた保存を確かめる。Tkの画面は隠したまま動かす。`--disk`、`--floppy35`、`--second`を付けると、System 6が新しいディスクを読むことも確かめる。
- `app-load`: 読込み、断るファイル、時計を確かめる。Windowsで`--disk`と`--floppy35`を付けると、同じ画面数を`run-player.ps1`でも実行し、CPUの状態、画面、PRAM、各ディスクの内容がすべて一致することを確かめる。3.5インチを省くと、実行ファイルだけが空のドライブをつなぐので、起動の経過が変わり、比べられない。
