Apple IIgs Emulator

Apple IIgs(ROM 01)のエミュレーターです。Windows 10 / 11(64ビット)で動きます。

■ 用意するもの
ROMとディスクは入っていません。お持ちの次のファイルを指定してください。

  Apple IIgs ROM 01            128 KB
  キーボード用MCUのROM         341S0345、3 KB
  設定メモリー(PRAM)の初期値   256 byte
  ディスク                     2IMG、または2IMGを1つ含むZIP

■ 使い方
コマンドプロンプトかPowerShellで、ファイルを指定して実行します。

  apple2gs --rom ROM --mcu-rom 341s0345.bin --pram pram.bin --disk harddisk.2mg

指定できるものの一覧は、次で表示します。

  apple2gs --help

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

■ ライセンス
licenses フォルダーをご覧ください。
