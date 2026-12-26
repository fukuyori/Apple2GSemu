# Apple2GSemu

[Forth Sigma](https://github.com/fukuyori/ForthSigma)で作ったApple IIgs(ROM 01)のエミュレーターです。System 6.0.1のデスクトップ、アプリ、ゲームを、音付きで動かせます。

**ROMとディスクは含みません。** お持ちのファイルを指定して使います。

## できること

- System 6.0.1の起動、Finderでの操作、ファイルのコピーと保存
- ハードディスク(2IMG)、3.5インチ800 KB、5.25インチ140 KBのディスク
- Super Hi-Resを含む画面、Ensoniq DOCの音(モノラル)、キーボードとマウス
- 終了時の設定とディスクの保存。指定した元のファイルは書き換えません

できないことは、[利用の手引き](docs/USER_GUIDE.md#制限)にまとめています。ジョイスティックの操作と、起動中のディスクの入替えには対応していません。

## 使い方

Windows 11(64ビット)で確認しています。

```powershell
apple2gs --rom ROM --mcu-rom 341s0345.bin --pram pram.bin --disk harddisk.2mg
```

必要なファイル、操作、保存の仕組みは[利用の手引き](docs/USER_GUIDE.md)を参照してください。

## ソースから作る

Forth SigmaとPowerShell 7が必要です。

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
