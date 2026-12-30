Apple IIgs Emulator

Apple IIgs(ROM 01)のエミュレーターです。AppleシリコンのMac(macOS 27)で確認しています。

■ 用意するもの
ROMとディスクは入っていません。お持ちの次のファイルを指定してください。

  --rom FILE         Apple IIgs ROM 01(342-0077-B)、131,072 byte。必須
  --mcu-rom FILE     キーボード用MCUのROM(341S0345)、3,072 byte。必須
  --char-rom FILE    文字ROM(344S0047)、16,384 byte。省略すると内蔵の字形
  --pram FILE        この起動だけで使うIIgsの設定(PRAM)、256 byte。普段は不要
  ディスク           下の「ディスクの指定」を参照

ROMは内容を照合します。ROM 03などの別の版は使えません。ファイル名は自由です。

■ 使い方
ターミナルで、ファイルを指定して実行します。

  apple2gs --rom ROM --mcu-rom 341s0345.bin --disk harddisk.2mg

前回終了した時の画面から続ける時は、同じ指定に --resume を付けます。

  apple2gs --rom ROM --mcu-rom 341s0345.bin --disk harddisk.2mg --resume

指定できるものの一覧は、次で表示します。

  apple2gs --help

指定と起動後のキー入力をテキスト(起動スクリプト、.boot)に書いておけます。
何も指定せずに apple2gs を実行すると一覧が開き、選んで始められます(Tcl/Tkが必要)。
コマンドでは --script で指定します。

  apple2gs --script game.boot

  ROM "ROM"
  MCU-ROM "341s0345.bin"
  FLOPPY525 "game.dsk"
  WAIT "PRESS RETURN"
  KEY RETURN

ファイルの名前は、このテキストのあるフォルダーから探します。
ほかの命令: TYPE "文字"、KEY COMMAND+O、SLEEP ミリ秒、TIMEOUT ミリ秒、RESET、
INSERT 35 "名前"、INSERT 525 "名前"、EJECT 35、EJECT 525。WAIT は文字の画面だけで使えます。

■ ディスクの指定
  --disk FILE        ハードディスク(2IMG、または2IMGを1つ含むZIP)
  --floppy35 FILE    3.5インチ 800 KB(2IMGまたはZIP)。--diskも必要
  --floppy525 FILE   5.25インチ 140 KB(.dsk、.do)

3.5インチと5.25インチのディスクは、起動中に Option+F1 で入れ替えられます。
この画面には Tcl/Tk (wish) が必要です。Homebrewでは brew install tcl-tk で入ります。
保存は、指定したディスクの組合せごとに分かれます。

■ その他の指定
  --resume           前回終了した時の画面から続ける
  --state-dir DIR    ディスクの続きの保存先を変える
  --no-save          保存しない
  --no-sound         音を出さない
  --interleave3      3.5インチのセクターの並びを3:1にする。早く読めるソフトがある

■ 操作
  F1          今の状態を、選んでいるスロットに保存
  F2、F3      スロットを次、前へ切り替える(1〜5)
  F4          選んでいるスロットの状態に戻す
  F8          マウスの取り込みと解除の切替え(取り込み中は右上に F8 と出る)
  Option+F1     ディスクの入替えと、ゲームパッドの割当ての画面
  Option+F2     IIgsの設定の画面(Desk Accessories。Control Panelを選ぶ)
  F9          早送りの切替え
  F12         終了
  Option+F11    Control-Reset
  Command、Option はIIgsの同じ名前のキーになります。

Fキーが画面の明るさなどに割り当てられている時は、fnキーと一緒に押してください。

ゲームの中のカーソルがMacの矢印とずれる時は、F8でマウスを取り込んでください。
別の窓に切り替えると、自動で解除します。

F4で戻すと、ディスクの内容も保存した時のものに戻ります。確認の表示は出ません。
スロットの番号と結果は、窓の題名に出ます。

■ 保存
IIgsの設定とゲームパッドの割当ては、変えた時に保存します。
窓の閉じるボタンかF12で終了すると、ディスクの変更を保存し、次回はそのディスクから起動します。
指定したファイルそのものは書き換えません。
起動したターミナルを閉じると、ディスクの変更は保存されません。

保存先は ~/Apple2gs です。設定は settings.txt に入ります。
保存先の state.bin(--resume 用)と slot-1.bin〜slot-5.bin(F1の保存)は、ROMの内容を含みます。ほかの人に渡さないでください。
apple2gs を新しくした後は、--resume を付けずに起動してください。ディスクと設定は引き継ぎます。
F1で保存した状態は、保存した版の apple2gs でだけ戻せます。

■ 制限
PCのゲームパッドは、Option+F1 の画面で設定すると、ジョイスティック(1本)かキーとして使えます。
SDL 3が必要です。Homebrewでは brew install sdl3 で入ります。
起動した窓が後ろに隠れる時は、窓を一度クリックしてください。
古いMacでは、実機より遅くなり、音が途切れることがあります。

■ 削除
ターミナルで次を実行します。~/Apple2gs の保存は残ります。

  sudo rm -r /usr/local/bin/apple2gs /usr/local/lib/apple2gs /usr/local/share/doc/apple2gs
  sudo pkgutil --forget io.github.fukuyori.apple2gs

■ ライセンス
/usr/local/share/doc/apple2gs の LICENSE.txt と licenses フォルダーをご覧ください。
