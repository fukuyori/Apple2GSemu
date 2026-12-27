# Apple2GSemu

[Forth Sigma](https://github.com/fukuyori/ForthSigma)で作ったApple IIgs(ROM 01)のエミュレーターです。System 6.0.1のデスクトップ、アプリ、ゲームを、音付きで動かせます。

**ROMとディスクは含みません。** お持ちのファイルを指定して使います。

## できること

- System 6.0.1の起動、Finderでの操作、ファイルのコピーと保存
- ハードディスク(2IMG)、3.5インチ800 KB、5.25インチ140 KBのディスク
- Super Hi-Resを含む画面、Ensoniq DOCの音(モノラル)、キーボードとマウス
- 終了時の設定とディスクの保存と、終了した時の画面からの再開。指定した元のファイルは書き換えません

できないことは、[利用の手引き](docs/USER_GUIDE.md#制限)にまとめています。ジョイスティックの操作と、起動中のディスクの入替えには対応していません。

## 使い方

Windows 11(64ビット)で確認しています。

### 用意するファイル

| ファイル | 大きさ | 起動時の指定 | 必須 |
|---|---|---|---|
| Apple IIgs ROM 01(部品番号 342-0077-B) | 131,072 byte | `--rom` | はい |
| キーボード用MCUのROM(341S0345) | 3,072 byte | `--mcu-rom` | はい |
| 設定メモリー(PRAM)の初期値 | 256 byte | `--pram` | はい |
| 文字ROM(344S0047) | 16,384 byte | `--char-rom` | いいえ。省略すると内蔵の字形で表示 |
| 起動するディスク | | `--disk`、`--floppy35`、`--floppy525` | |

ROMは内容を照合するので、ROM 03などの別の版は使えません。ファイル名は自由です。正しいファイルかどうかは、[SHA-256で確かめられます](docs/USER_GUIDE.md#romを確かめる)。

PRAMはROMではありません。ファイルがない時は、PowerShellで空のファイルを作ります。

```powershell
[IO.File]::WriteAllBytes("$PWD\pram.bin", [byte[]]::new(256))
```

### 起動

ファイルのあるフォルダーで実行します。最初の3つの指定は、いつも必要です。

```powershell
# ハードディスク(2IMG、または2IMGを1つ含むZIP)から起動する
apple2gs --rom ROM --mcu-rom 341s0345.bin --pram pram.bin --disk harddisk.2mg

# 文字ROMと、3.5インチのディスクを付ける(--diskも必要)
apple2gs --rom ROM --mcu-rom 341s0345.bin --pram pram.bin --char-rom 344s0047.bin --disk harddisk.2mg --floppy35 game.2mg

# 5.25インチのディスク(.dsk、.do)から起動する
apple2gs --rom ROM --mcu-rom 341s0345.bin --pram pram.bin --floppy525 prodos.dsk

# 前回終了した時の画面から続ける。ほかの指定は前回と同じにする
apple2gs --rom ROM --mcu-rom 341s0345.bin --pram pram.bin --disk harddisk.2mg --resume
```

F12か、窓の閉じるボタンで、保存して終了します。ほかの指定、キー操作、保存の仕組みは[利用の手引き](docs/USER_GUIDE.md)を参照してください。指定の一覧は`apple2gs --help`でも表示できます。

## ソースから作る

Forth Sigma 0.15.9以降とPowerShell 7が必要です。

```powershell
pwsh -NoProfile -File scripts/build-app.ps1   # build/app/apple2gs.exe
```

配布用の作り方は[単体の実行ファイル](docs/APP.md)にあります。

## 文書

- [利用の手引き](docs/USER_GUIDE.md)
- [変更履歴](CHANGELOG.md)
- [文書の一覧](docs/README.md): 設計、部品ごとの説明、検証記録

## ライセンス

このプログラムは[MIT License](LICENSE)です。利用したデータとプログラムの表示は[licenses](licenses)にあります。実行ファイルにはForth Sigmaの実行部分が含まれ、配布物にはその表示も入れています。

Apple IIgsのROM、OS、ソフトウェアの権利は、それぞれの権利者にあります。
