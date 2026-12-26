Apple IIgs Emulator

Apple IIgs(ROM 01)のエミュレーターです。64ビットのWindows 11で確認しています。

■ 用意するもの
ROMとディスクは入っていません。お持ちの次のファイルを指定してください。

  Apple IIgs ROM 01            128 KB
  キーボード用MCUのROM         341S0345、3 KB
  設定メモリー(PRAM)の初期値   256 byte
  ディスク                     2IMG、または2IMGを1つ含むZIP

PRAMのファイルがない時は、PowerShellで空のファイルを作れます。

  [IO.File]::WriteAllBytes("$PWD\pram.bin", [byte[]]::new(256))

■ 使い方
コマンドプロンプトかPowerShellで、ファイルを指定して実行します。

  apple2gs --rom ROM --mcu-rom 341s0345.bin --pram pram.bin --disk harddisk.2mg

指定できるものの一覧は、次で表示します。

  apple2gs --help

■ ディスクの指定
  --disk FILE        ハードディスク(2IMG、または2IMGを1つ含むZIP)
  --floppy35 FILE    3.5インチ 800 KB(2IMGまたはZIP)。--diskも必要
  --floppy525 FILE   5.25インチ 140 KB(.dsk、.do)

ディスクは起動する時に指定します。起動中の入替えはできません。
保存は、指定したディスクの組合せごとに分かれます。

■ 操作
  F9          早送りの切替え
  F12         終了
  Ctrl+F11    Control-Reset
  左Alt       Command
  右Alt       Option

■ 保存
窓の閉じるボタンかF12で終了すると、設定とディスクの変更を保存し、次回はその続きから始めます。
指定したファイルそのものは書き換えません。
一緒に出る文字の窓(コンソール)を閉じると、保存されません。

保存先は %LOCALAPPDATA%\Apple2gs です。--state-dir で変えられます。

■ 制限
ジョイスティックは使えません。ソフトからは、何もつないでいないように見えます。

■ ライセンス
このプログラムは LICENSE.txt、利用しているプログラムは licenses フォルダーをご覧ください。
