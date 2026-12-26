# 単体で動く実行ファイル

2026-12-26。`run-player.ps1`とSigmaを使わずに動く実行ファイルの内部を記す。まだ完成していない。

| 部分 | ファイル | 状態 |
|---|---|---|
| 引数、ヘルプ、版 | `src/app-cli.fs`、`VERSION` | 実装済み(#3917) |
| ROMとディスクの読込み、起動 | `src/app.fs` | 実装済み(#3918)。窓を開く本番の経路は未確認 |
| 保存、引継ぎ、二重起動の防止 | — | 未実装(#3919)。**今は終了時に何も保存しない** |
| 作成スクリプトと受入れ | — | 未実装(#3920) |

## 起動の順序

入口は`GS-APP-MAIN`。

1. 引数を読む。ヘルプと版の表示なら、ここで終わる。
2. `GS-APP-LOAD`が、ROM、PRAM、文字ROM、ハードディスクを読む。
3. `GS-APP-POWER-ON`が、`run-player.ps1`と同じ順に機体を組み立て、3.5インチと5.25インチを付ける。時計はPCの地方時から始める。
4. `GS-APP-PLAY`が窓を開き、閉じられるまで動かす。

読込みの失敗は、理由と、指定した引数とファイルを1行で表示し、窓を開かずに終了コード1で終わる。入力のファイルは読むだけで、書き込まない。

## 受け付けるファイル

- **ROM:** 大きさとCRC32で確かめる。`run-player.ps1`がSHA-256で確かめているものと同じファイルだけを使える。SigmaにSHA-256の語がないため、CRC32を使う。
- **2IMG:** 検査は`src/media.fs`と`src/floppy35-media.fs`が行う。ZIPから読む時も同じ検査を通る。
- **ZIP:** 2IMGを1つだけ含むもの。一時ファイルは作らず、メモリーの中で展開し、CRC32を確かめる。
- **5.25インチ:** `.dsk`と`.do`。ProDOS順のファイルも同じ大きさなので、名前で見分ける。

ZIPはSigmaの`ZIP-OPEN`などを使わず、`src/app.fs`が一覧を読む。Apple IIgsのディスクのZIPには、圧縮データの後ろに4 byteの余りがあるものがあり、Sigmaの`ZIP-READ`はこれを拒否するためである。手元の1,175個では26個が該当した。余りを除いて展開し、CRC32が合う時だけ使う。`run-player.ps1`の3.5インチは、このZIPを今も拒否する。

## コード領域

3.5インチ、5.25インチ、引数処理、起動処理をすべて含めた空きは5,699 op(上限は65,535 op)。拡張(CRC32、`INFLATE`)の読込みに約1,400 opを使う。

## 試験

```powershell
pwsh -NoProfile -File scripts/test-app-cli.ps1
pwsh -NoProfile -File scripts/test-app.ps1 -Pram <256byteのPRAM>
pwsh -NoProfile -File scripts/test-app.ps1 -Pram <PRAM> -Disk <2IMGかZIP> -Floppy35 <2IMG> -Floppy525 <dsk> -CharacterRom roms/344s0047.bin
```

`test-app.ps1`には私有のROMが要る。窓は開かない。`-Disk`を付けると、同じ画面数を`run-player.ps1`でも実行し、CPUの状態、画面、PRAM、各ディスクの内容がすべて一致することを確かめる。
