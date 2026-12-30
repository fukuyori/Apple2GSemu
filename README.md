# Apple2GSemu

[Forth Sigma](https://github.com/fukuyori/ForthSigma)で作ったApple IIgs(ROM 01)のエミュレーターです。System 6.0.1のデスクトップ、アプリ、ゲームを、音付きで動かせます。

**ROMとディスクは含みません。** お持ちのファイルを指定して使います。

## できること

- System 6.0.1の起動、Finderでの操作、ファイルのコピーと保存
- ハードディスク(2IMG)、3.5インチ800 KB、5.25インチ140 KBのディスク
- Super Hi-Resを含む画面、Ensoniq DOCの音(モノラル)、キーボードとマウス
- 起動中のフロッピーディスクの入替え(Tcl/Tkが必要)
- 終了時の設定とディスクの保存と、終了した時の画面からの再開。指定した元のファイルは書き換えません

できないことは、[利用の手引き](docs/USER_GUIDE.md#制限)にまとめています。PCのゲームパッドは、ジョイスティック(1本)として使うか、キーに割り当てられます。

## 使い方

次の環境で確認しています。

- Windows 11(64ビット)
- macOS 27(Appleシリコン)
- Ubuntu 26.04(x86_64)

### 入手とインストール

[Releases](https://github.com/fukuyori/Apple2GSemu/releases)のファイルを使います。

| 機種 | ファイル | 入れ方 |
|---|---|---|
| Windows | `apple2gs-<版>-windows-x64-setup.exe` | 実行する。PATHに加えると、どのフォルダーからも`apple2gs`で起動できる |
| Windows(インストールしない) | `apple2gs-<版>-windows-x64.zip` | 展開して、中の`apple2gs.exe`を使う |
| macOS | `apple2gs-<版>-macos-arm64.pkg` | 開いて、案内に従う |
| Linux | `apple2gs-<版>-linux-amd64.deb` | `sudo apt install ./apple2gs-<版>-linux-amd64.deb` |

### 用意するファイル

| ファイル | 大きさ | 起動時の指定 | 必須 |
|---|---|---|---|
| Apple IIgs ROM 01(部品番号 342-0077-B) | 131,072 byte | `--rom` | はい |
| キーボード用MCUのROM(341S0345) | 3,072 byte | `--mcu-rom` | はい |
| 文字ROM(344S0047) | 16,384 byte | `--char-rom` | いいえ。省略すると内蔵の字形で表示 |
| この起動だけで使うIIgsの設定(PRAM) | 256 byte | `--pram` | いいえ |
| 起動するディスク | | `--disk`、`--floppy35`、`--floppy525` | |

ROMは内容を照合するので、ROM 03などの別の版は使えません。ファイル名は自由です。正しいファイルかどうかは、[SHA-256で確かめられます](docs/USER_GUIDE.md#romを確かめる)。

### 起動

ファイルのあるフォルダーで実行します。`--rom`と`--mcu-rom`は、いつも必要です。

```sh
# ハードディスク(2IMG、または2IMGを1つ含むZIP)から起動する
apple2gs --rom ROM --mcu-rom 341s0345.bin --disk harddisk.2mg

# 文字ROMと、3.5インチのディスクを付ける(--diskも必要)
apple2gs --rom ROM --mcu-rom 341s0345.bin --char-rom 344s0047.bin --disk harddisk.2mg --floppy35 game.2mg

# 5.25インチのディスク(.dsk、.do)から起動する
apple2gs --rom ROM --mcu-rom 341s0345.bin --floppy525 prodos.dsk

# 前回終了した時の画面から続ける。ほかの指定は前回と同じにする
apple2gs --rom ROM --mcu-rom 341s0345.bin --disk harddisk.2mg --resume
```

ROMやディスクの指定と、起動した後のキー入力は、テキストファイル(起動スクリプト、`.boot`)に書いておけます。書き方は[起動スクリプト](docs/START_SCRIPT.md)、見本は[examples](examples)にあります。

```sh
apple2gs --script game.boot
```

F12か、窓の閉じるボタンで、保存して終了します。ほかの指定、キー操作、保存の仕組みは[利用の手引き](docs/USER_GUIDE.md)を参照してください。指定の一覧は`apple2gs --help`でも表示できます。

## ソースから作る

Forth Sigma 0.15.9以降と、WindowsではPowerShell 7、LinuxとmacOSではBashとPerlが必要です。

```powershell
pwsh -NoProfile -File scripts/build-release.ps1   # Windows。build/release/apple2gs.exeができる
```

```sh
./scripts/build-release.sh                       # LinuxとmacOS。build/app/apple2gsができる
```

### Sigmaから起動する

実行ファイルを作らずに、まとめたソースをSigmaで動かすこともできます。リポジトリのフォルダーで実行します。

最初と、ソースを変えた時に、ソースを1つのファイルにまとめます(WindowsではGit Bashを使います)。

```sh
mkdir -p build/app
./scripts/build-release.sh --source-only build/app/apple2gs.fs
printf 'GS-APP-MAIN\nBYE\n' >> build/app/apple2gs.fs
```

起動します。ファイル名の後ろには、`apple2gs`と同じ指定を書けます。

```sh
sigma -m256M build/app/apple2gs.fs --rom ROM --mcu-rom 341s0345.bin --disk harddisk.2mg

# 起動スクリプトを使う
sigma -m256M build/app/apple2gs.fs --script examples/basic.boot
```

- `-m256M`は、使うメモリーの大きさです。Sigmaの既定(32 MiB)では、System 6のハードディスクなどが入りません。
- `--resume`と、F1で保存した状態は使えません。ディスクと設定は保存され、`apple2gs`と共通です。
- 起動スクリプトは`--script`で指定します。書き方は[起動スクリプト](docs/START_SCRIPT.md)にあります。

### 自動試験

```sh
python3 tests/test.py          # 窓を開かない試験をすべて動かす
python3 tests/test.py cpu mmu  # 名前を指定して動かす。一覧は--list
```

配布用の作り方は[単体の実行ファイル](docs/APP.md)にあります。

## 文書

- [利用の手引き](docs/USER_GUIDE.md)
- [起動スクリプトの書き方](docs/START_SCRIPT.md)
- [変更履歴](CHANGELOG.md)
- [文書の一覧](docs/README.md): 設計、部品ごとの説明、検証記録

## ライセンス

このプログラムは[MIT License](LICENSE)です。利用したデータとプログラムの表示は[licenses](licenses)にあります。実行ファイルにはForth Sigmaの実行部分が含まれ、配布物にはゲームパッド用の`SDL3.dll`(zlib License)が付きます。配布物には、それぞれの表示も入れています。

Apple IIgsのROM、OS、ソフトウェアの権利は、それぞれの権利者にあります。
