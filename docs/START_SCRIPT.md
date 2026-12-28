# 起動スクリプト

2026-12-28、#4056。`apple2gs --script FILE`で、設定と、起動後の操作をテキストファイルから読む。考え方はPC8001emuの起動スクリプトを参考にし、コードは新しく書いた。

```text
# BASICで計算する
ROM "roms/ROM"
MCU-ROM "roms/341s0345.bin"
CHAR-ROM "roms/344s0047.bin"

TIMEOUT 60000
WAIT "Check startup device"
RESET
WAIT "]"
TYPE "PRINT 6*7"
WAIT "42"
```

1行に1つ書く。文字はUTF-8、大きさは16,384 byteまで。空行と、`#`で始まる行は読み飛ばす。命令とキーの名前は大文字で書く。起動前に全体を検査し、誤りがあれば行番号を出して起動しない。

## 例

- `examples/basic.boot`: BASICのプログラムを入力して実行する。
- `examples/hires.boot`: BASICで図を描く。
- `examples/monitor.boot`: モニターで機械語を書いて実行する。

どれもディスクは使わず、ROMを`roms`から読む。3.5インチのゲームは、起動直後に`RESET`でBASICへ入り、`TYPE "PR#5"`で直接起動できる。Finderでは、名前を`KEY`で続けて打って選び、`KEY COMMAND+O`で開く。

## 設定

最初の操作より前に書く。名前は、コマンドラインの指定から`--`を除いて大文字にしたもの。

| 設定 | 値 |
|---|---|
| `ROM` `MCU-ROM` `CHAR-ROM` `PRAM` `DISK` `FLOPPY35` `FLOPPY525` `STATE-DIR` | `"名前"` |
| `RESUME` `NO-SAVE` `NO-SOUND` `INTERLEAVE3` | なし |

- 同じ指定がコマンドラインにもある時は、コマンドラインを使う。
- **相対パスは、スクリプトのあるフォルダーが基準。** どこから起動しても同じファイルを指す(コマンドラインの相対パスは、これまで通り起動した時のフォルダーが基準)。
- `RESUME`か`--resume`は、設定だけのスクリプトで使える。操作があると起動しない。

## 操作

| 命令 | 動作 |
|---|---|
| `WAIT "文字"` | 文字画面の1行の中に、その文字が出るまで待つ。80 byteまで。大文字と小文字を区別する |
| `TYPE "文字"` | 文字を順に入力し、最後にReturnを押す。中の`"`はそのまま書く |
| `KEY 名前 [ミリ秒]` | キーを押して離す。`KEY COMMAND+O`のように同時に押せる。時間を書くと、その間押し続ける |
| `SLEEP ミリ秒` | 待つ |
| `TIMEOUT ミリ秒` | この後の`WAIT`の制限時間。初めは30分 |
| `RESET` | Control-Reset。Ctrl+F11と同じ |
| `INSERT 35 "名前"` `INSERT 525 "名前"` | 3.5インチ、5.25インチのディスクを入れる。入っていれば替える |
| `EJECT 35` `EJECT 525` | ディスクを取り出す |

- キーの名前: 文字1つ、`RETURN` `ENTER`(テンキー) `ESC` `DELETE` `TAB` `SPACE` `UP` `DOWN` `LEFT` `RIGHT` `CONTROL` `SHIFT` `COMMAND` `OPTION`。
- 時間はゲストの時間で、7桁まで。
- **`WAIT`は、画像として描かれた文字を読めない。** Finderや多くのゲームでは、`SLEEP`と`KEY`で進める。すでに画面にある文字にも反応する。
- `TYPE`は、前のキーをソフトが受け取るまで、最長約2秒待ってから次を押す。
- マウスの操作はできない。
- 時間切れやディスクの誤りでは、行番号を出してスクリプトを中止し、そのまま手で操作できる。
- 操作が終わるまで、ゲームパッドは働かない。別の窓を前に出しても、操作は続く。

## 内部

`src/app-script.fs`。引数の処理の中で全体を読み、設定を引数と同じ場所へ入れる。操作は、ゲストの1画面ごとに`GS-SCRIPT-TICK`が1段階進める。中の文字をForthとして実行することはない。試験は`scripts/test-app-script.ps1`(窓は開かない)。
