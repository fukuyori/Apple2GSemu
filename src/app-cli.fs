\ Command line of the standalone player. No emulator words are needed.
\ The build defines GS-APP-VERSION ( -- address length ) from the VERSION file first.
BASE @ DECIMAL
VARIABLE GS-APP-OPTIONS 0 GS-APP-OPTIONS ! \ the last option; each one links to the one before
\ link, takes a value?, given?, value address, value length, name length, name
: GS-APP-OPTION: ( value? address length "name" -- )
 CREATE HERE GS-APP-OPTIONS @ , GS-APP-OPTIONS ! ROT , 0 , 0 , 0 , DUP , HERE SWAP DUP ALLOT MOVE ALIGN ;
: GS-APP-VALUE? ( option -- flag ) CELL+ @ ;
: GS-APP-GIVEN ( option -- address ) 2 CELLS + ;
: GS-APP-GIVEN? ( option -- flag ) GS-APP-GIVEN @ ;
: GS-APP-VALUE ( option -- address length ) 3 CELLS + DUP @ SWAP CELL+ @ ;
: GS-APP-NAME ( option -- address length ) 5 CELLS + DUP CELL+ SWAP @ ;
TRUE S" --rom" GS-APP-OPTION: GS-APP-ROM
TRUE S" --mcu-rom" GS-APP-OPTION: GS-APP-MCU-ROM
TRUE S" --pram" GS-APP-OPTION: GS-APP-PRAM
TRUE S" --disk" GS-APP-OPTION: GS-APP-DISK
TRUE S" --floppy35" GS-APP-OPTION: GS-APP-FLOPPY35
TRUE S" --floppy525" GS-APP-OPTION: GS-APP-FLOPPY525
TRUE S" --char-rom" GS-APP-OPTION: GS-APP-CHAR-ROM
TRUE S" --state-dir" GS-APP-OPTION: GS-APP-STATE-DIR
TRUE S" --script" GS-APP-OPTION: GS-APP-SCRIPT
FALSE S" --resume" GS-APP-OPTION: GS-APP-RESUME
FALSE S" --no-save" GS-APP-OPTION: GS-APP-NO-SAVE
FALSE S" --no-sound" GS-APP-OPTION: GS-APP-NO-SOUND
FALSE S" --interleave3" GS-APP-OPTION: GS-APP-INTERLEAVE3
FALSE S" --help" GS-APP-OPTION: GS-APP-HELP
\ Not --version: Sigma answers that itself, with its own version, before it starts a saved program.
FALSE S" -V" GS-APP-OPTION: GS-APP-SHOW-VERSION
: GS-APP-FIND { address length | option -- option | 0 }
 GS-APP-OPTIONS @ TO option
 BEGIN option WHILE address length option GS-APP-NAME COMPARE 0= IF option EXIT THEN option @ TO option REPEAT 0 ;
VARIABLE GS-APP-ERRORS
VARIABLE GS-APP-SCRIPT-XT 0 GS-APP-SCRIPT-XT ! \ ( -- ) adds the settings of the script; app-script.fs
: GS-APP-ERROR ( address length -- ) 1 GS-APP-ERRORS +! ." apple2gs: " TYPE ;
: GS-APP-CLEAR { | option -- }
 0 GS-APP-ERRORS ! GS-APP-OPTIONS @ TO option
 BEGIN option WHILE option GS-APP-GIVEN 3 CELLS ERASE option @ TO option REPEAT ;
: GS-APP-WANTED? { option -- flag } \ asked for anywhere in the arguments
 ARGC @ 1 ?DO I ARG option GS-APP-NAME COMPARE 0= IF TRUE UNLOOP EXIT THEN LOOP FALSE ;
: GS-APP-HAS-VALUE? { index -- flag } \ is there a next argument, not empty and not an option?
 index 1+ ARGC @ >= IF FALSE EXIT THEN
 index 1+ ARG DUP 0= IF 2DROP FALSE EXIT THEN GS-APP-FIND 0= ;
: GS-APP-TAKE { index | option -- used } \ one option; the result is the number of arguments used
 index ARG GS-APP-FIND TO option
 option 0= IF S" 不明な指定です: " GS-APP-ERROR index ARG TYPE CR 1 EXIT THEN
 option GS-APP-GIVEN? IF S" 同じ指定が2回あります: " GS-APP-ERROR index ARG TYPE CR THEN
 TRUE option GS-APP-GIVEN !
 option GS-APP-VALUE? 0= IF 1 EXIT THEN
 index GS-APP-HAS-VALUE? 0= IF S" 値がありません: " GS-APP-ERROR index ARG TYPE CR 1 EXIT THEN
 index 1+ ARG option 4 CELLS + ! option 3 CELLS + ! 2 ;
: GS-APP-NEED ( option -- )
 DUP GS-APP-GIVEN? IF DROP ELSE S" 必要な指定がありません: " GS-APP-ERROR GS-APP-NAME TYPE CR THEN ;
: GS-APP-CHECK ( -- )
 GS-APP-ROM GS-APP-NEED GS-APP-MCU-ROM GS-APP-NEED
 GS-APP-FLOPPY35 GS-APP-GIVEN? GS-APP-DISK GS-APP-GIVEN? 0= AND IF
  S" --floppy35には--diskも必要です。" GS-APP-ERROR CR THEN
 GS-APP-NO-SAVE GS-APP-GIVEN? GS-APP-STATE-DIR GS-APP-GIVEN? AND IF
  S" --no-saveと--state-dirは一緒に使えません。" GS-APP-ERROR CR THEN
 GS-APP-NO-SAVE GS-APP-GIVEN? GS-APP-RESUME GS-APP-GIVEN? AND IF
  S" --no-saveと--resumeは一緒に使えません。" GS-APP-ERROR CR THEN ;
: GS-APP-TITLE ." Apple IIgs Emulator " GS-APP-VERSION TYPE CR ;
: GS-APP-USAGE
 GS-APP-TITLE CR
 ." 使い方: apple2gs --rom FILE --mcu-rom FILE [ディスク] [その他]" CR
 ."         apple2gs --script FILE [その他]" CR
 ."         apple2gs           起動スクリプトの一覧を開く" CR CR
 ." 必須 (スクリプトに書いてもよい)" CR
 ."   --rom FILE         Apple IIgs ROM 01 (128 KB)" CR
 ."   --mcu-rom FILE     キーボード用MCUのROM (341S0345)" CR CR
 ." ディスク" CR
 ."   --disk FILE        ハードディスク (2IMG、または2IMGを1つ含むZIP)" CR
 ."   --floppy35 FILE    3.5インチ 800 KB (2IMGまたはZIP)。--diskも必要" CR
 ."   --floppy525 FILE   5.25インチ 140 KB (.dsk、.do)" CR CR
 ." その他" CR
 ."   --script FILE      起動スクリプト。設定と、起動後の操作を書いたテキスト" CR
 ."   --char-rom FILE    文字ROM (344S0047)。省略すると内蔵の字形" CR
 ."   --pram FILE        この起動だけで使うIIgsの設定 (256 byte)。変更は残らない" CR
 ."   --state-dir DIR    ディスクの続きの保存先" CR
 ."   --resume           前回終了した時の続きから始める" CR
 ."   --no-save          保存しない" CR
 ."   --no-sound         音を出さない" CR
 ."   --interleave3      3.5インチのセクターの並びを3:1にする。早く読めるソフトがある" CR
 ."   --help             この説明を表示" CR
 ."   -V                 版を表示" CR ;
0 CONSTANT GS-APP-DONE 1 CONSTANT GS-APP-START 2 CONSTANT GS-APP-REFUSED
: GS-APP-ARGUMENTS { | index -- action }
 GS-APP-CLEAR
 GS-APP-HELP GS-APP-WANTED? IF GS-APP-USAGE GS-APP-DONE EXIT THEN
 GS-APP-SHOW-VERSION GS-APP-WANTED? IF GS-APP-TITLE GS-APP-DONE EXIT THEN
 1 TO index BEGIN index ARGC @ < WHILE index GS-APP-TAKE index + TO index REPEAT
 GS-APP-SCRIPT GS-APP-GIVEN? IF GS-APP-SCRIPT-XT @ ?DUP IF EXECUTE THEN THEN
 GS-APP-CHECK GS-APP-ERRORS @ 0= IF GS-APP-START EXIT THEN
 ARGC @ 1 = IF CR GS-APP-USAGE ELSE ." 使い方は --help で表示します。" CR THEN GS-APP-REFUSED ;
BASE !
