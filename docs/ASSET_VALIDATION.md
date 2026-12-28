# ローカルROM・媒体の確認

確認日：2026-12-18。ROM・媒体原本は変更していない。起動試験ではなく、読取調査の結果である。

## ROM 01

初期構成に使うROMは **`roms/ROM`**。

- サイズ：131072 bytes
- SHA1：`E4FC7560B69D062CB2DA5B1FFBE11CD1CA03CC37`
- SHA256：`34CD454C6201BFD26839D6ACE2FF6B1231E09D6279E49B4890311756DC3825FB`

SHA1とサイズは[MAME公式のROM定義](https://github.com/mamedev/mame/blob/master/src/mame/apple/apple2gs.cpp)の `apple2gsr1`、部品番号 `342-0077-B`（ROM 01）と一致することを確認した。ファイル名だけによる判定ではない。ROMそのものは取得・転載していない。MAMEのソースコードも取り込んでいない。

`roms/apple2gs.rom` は262144 bytes、SHA1 `BC32BC0E8902946663998F56AEA52BE597D9E361`。今回のROM 01対象には使わない。こちらの版は未同定であり、サイズだけからROM 03とは断定しない。

## OS・Synth Lab候補

ZIPをメモリ上で開き、2IMGヘッダのデータ範囲とProDOS順のブロック数を照合した。ProDOSディレクトリはルートから再帰して読んだ。ディレクトリの循環・範囲外・未対応レイアウトは検出するが、割当ビットマップと全ファイルのブロックも照合した(2026-12-28)。下の表のProDOSのディスクはすべて、使用中のブロックと割当ての印が一致し、重複、範囲外、ブロック数の違いは0件。

| 候補ZIP | ボリューム | ブロック数 | ディレクトリ項目数 | 確認内容 |
| --- | --- | ---: | ---: | --- |
| `gs-os.zip` | SYSTEM6 | 10240 | 53 | `SYSTEM/GS.OS`、`START.GS.OS`、`FINDER` |
| System 6.0.1 Disk 1 Install | INSTALL | 1600 | 102 | GS.OS、インストールスクリプト |
| System 6.0.1 Disk 2 System | SYSTEM.DISK | 1600 | 49 | GS.OS、FINDER.DATA |
| System 6.0.1 Disk 3 System Tools 1 | SYSTEMTOOLS1 | 1600 | 78 | FINDER |
| System 6.0.1 Disk 4 System Tools 2 | SYSTEMTOOLS2 | 1600 | 62 | SYSTEM配下の項目 |
| System 6.0.1 Disk 5 Fonts | FONTS | 1600 | 30 | SYSTEM配下の項目 |
| System 6.0.1 Disk 6 Synth Lab | SYNTHLAB | 1600 | 24 | SYNTHLAB、TOOL035、SEQ.AND.INSTR配下の曲・音色 |
| System 6.0.1 Disk 7 Apple II Setup | 未認識 | 1600 | ― | 2IMGの範囲は確認。ProDOSルートとしては認識しなかった |
| System Software 6.0.1 Harddisk | HARDDISK | 65534 | 190 | `SYSTEM/GS.OS`、`START.GS.OS`、`FINDER`と`SYNTHLAB/SYNTHLAB`、曲・音色 |

ブロック機器の初期検証候補は **System Software 6.0.1 Harddisk名のZIP**。OSとSynth Lab双方のファイルがあるため候補にする。ただし、**実際のOS版が6.0.1であること、正常起動、アプリ動作は未検証**。ファイル名の年号を確定情報として扱わない。

| 指紋 | SHA256 |
| --- | --- |
| Harddisk ZIP | `D6CCE08A10E70AAD3611ADAFB054C38E338F84A0D55D0E2E53ED9707674119A2` |
| Harddisk内2mg | `0987514DF50A66EDA2F9DCB1256FCDC9F49238F3A6CDDA0F1E703D6B85D500AF` |
| Synth Lab Disk 6 ZIP | `C4091683630A4A46CDBC5D29E5D85A1618983895F4671ABAAA58293816BD8608` |
| Synth Lab Disk 6内2mg | `E95DDCD5306CB2DCFC4B1D26F2836FFF14CD1E9F2ACC7315BD30CC7BE4BC1A61` |

## 再確認

リポジトリのルートからPowerShellで実行する。

```powershell
./scripts/inspect-assets.ps1
```

JSONとしてROM指紋、媒体指紋、ヘッダとディレクトリ一覧を標準出力へ返す。ROMバイト列や媒体内容をファイルへ複製しない。ROM・ZIPの既定位置はGit除外された `roms/`、`disks/`。ローカル専用の結果を保存する場合は除外された `tmp/` を使う。

形式の数値配置は[CiderPress II TwoIMG](https://github.com/fadden/ciderpress2/blob/main/DiskArc/Disk/TwoIMG.cs)と[ProDOS実装](https://github.com/fadden/ciderpress2/blob/main/DiskArc/FS/ProDOS.cs)の定義に照らした。コードは移植せず、この調査用スクリプトを新規作成した。対応範囲はProDOS順の2IMGと39 bytes・13項目のディレクトリに限定する。


## ROM01のADB MCU firmware（2026-12-23追加確認）

レモンが追加した`roms/341s0345.bin`を読み取りで照合した。

- サイズ：3072 bytes
- SHA1：`97E421F5247C00A0CA34CD08B6209DF573101480`
- SHA256：`3AFBE899E4B4DE8013BAC5AF45CF5EE7ED7E3513F3D303FE4AD798E318964B7C`

参照MAMEの`apple2gsr1` ADB MCU定義と一致。ROM01対象のM50740 firmwareとして採用する。4096byteの`341s0632-2.bin`（SHA1 `141D18C36A617AB9DCE668445440D34354BE0672`）はROM03側の定義と一致するため、今回のROM01用へ読み替えない。

firmwareはMCUの1400..1FFFへマップし、RAM0051の固定応答やsystem ROMの推測切出しの代わりに、命令・I/O・timer・GLUの実行で内部状態を生成する。firmwareファイルはGitへ登録しない。必要な実行モデルの作業はtque3592〜3595。
