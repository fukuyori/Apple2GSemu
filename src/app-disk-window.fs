\ The disk window of the standalone player (Ctrl+F1): Tcl/Tk through Sigma, as in FM7emu by the same author.
\ Include in GS after app-save.fs and player-native.fs. Tk only shows and asks; every decision is made here.
BASE @ DECIMAL
ALSO GRAPHICS ALSO EXTENSION ALSO GS DEFINITIONS
HERE CONSTANT GS-DISK-SCRIPT S" src/app-disk-window.tcl" SLURP-FILE OVER SWAP DUP CONSTANT GS-DISK-SCRIPT-LENGTH
HERE OVER ALLOT SWAP MOVE FREE THROW ALIGN
\ The file chosen in the window, as an option without a name that no command line can give.
CREATE GS-DISK-FILE 0 , TRUE , TRUE , 0 , 0 , 0 ,
CREATE GS-DISK-TEXT 2048 ALLOT VARIABLE GS-DISK-TEXT-LENGTH VARIABLE GS-DISK-DONE
: GS-DISK-TEXT+ { address length -- }
 GS-DISK-TEXT-LENGTH @ length + 2048 > IF EXIT THEN
 address GS-DISK-TEXT GS-DISK-TEXT-LENGTH @ + length MOVE length GS-DISK-TEXT-LENGTH +! ;
: GS-DISK-ARGUMENT { address length -- } \ any text, in hexadecimal
 S"  -" GS-DISK-TEXT+ BASE @ >R HEX
 length 0 ?DO address I + C@ 0 <# # # #> GS-DISK-TEXT+ LOOP R> BASE ! ;
: GS-DISK-ARGUMENT-NAME ( index -- ) DUP 0< IF DROP 0 0 ELSE GS-DISK GS-DISK-NAME THEN GS-DISK-ARGUMENT ;
: GS-DISK-SHOW { role -- } \ the disk in the drive, the disk to come, a message
 0 GS-DISK-TEXT-LENGTH ! S" ::gsdisk::drive " GS-DISK-TEXT+ role 0 <# # #> GS-DISK-TEXT+
 role GS-DISK-IN? IF role GS-DISK-NOW @ ELSE GS-DISK-NONE THEN GS-DISK-ARGUMENT-NAME
 role GS-DISK-NEXT @ GS-DISK-ARGUMENT-NAME
 role GS-DISK-NOTE 2@ GS-DISK-ARGUMENT
 role GS-DISK-NEXT @ GS-DISK-EMPTY = IF S"  1" ELSE S"  0" THEN GS-DISK-TEXT+
 GS-DISK-TEXT GS-DISK-TEXT-LENGTH @ TCL ;
: GS-DISK-REFUSE ( address length -- ) GS-DISK-FILE -ROT GS-APP-FAIL ;
: GS-DISK-FIND { role size crc | free -- index } \ the entry of this file, or a free one
 GS-DISK-NONE TO free
 GS-DISK-LIMIT 0 DO I GS-DISK DUP @ 0= IF I 1 > free 0< AND IF I TO free THEN THEN
  DUP @ role = OVER CELL+ @ size = AND SWAP 2 CELLS + @ crc = AND IF I UNLOOP EXIT THEN LOOP
 free 0< IF S" 替えたディスクが多すぎます。一度終了してください" GS-DISK-REFUSE THEN free ;
: GS-DISK-IMPORT { memory size role | media -- media } \ takes the memory
 role 2 = IF memory size GS-F35-IMPORT-MEMORY EXIT THEN
 memory ['] GS-F525-ADOPT CATCH memory FREE DROP THROW ;
: GS-DISK-CHOOSE { role | memory size crc index entry -- } \ GS-DISK-FILE holds the path
 role GS-DISK-FILE GS-APP-READ-ROLE TO size TO memory 0 memory size CRC32 TO crc
 role size crc GS-DISK-FIND TO index index GS-DISK TO entry
 index role GS-DISK-NOW @ = role GS-DISK-IN? AND IF memory FREE DROP GS-DISK-NONE role GS-DISK-WANT EXIT THEN
 entry GS-DISK-MEDIA @ IF memory FREE DROP ELSE
  entry GS-DISK-SAVED @ IF \ with the changes of before
   memory FREE DROP index GS-APP-SLOT @ GS-DISK-LOAD TO memory
   memory 0= IF S" 保存したディスクを読めません" GS-DISK-REFUSE THEN THEN
  memory size role ['] GS-DISK-IMPORT CATCH IF 2DROP DROP S" 使えるディスクイメージではありません" GS-DISK-REFUSE THEN
  entry GS-DISK-MEDIA ! role size crc entry GS-DISK-SET THEN
 GS-DISK-FILE GS-APP-VALUE entry GS-DISK-NAME! index role GS-DISK-WANT ;
: GS-DISK-DIGITS ( address -- n ) BASE @ >R HEX 0 0 ROT 2 >NUMBER 2DROP DROP R> BASE ! ;
: GS-DISK-PATH! { address length -- } \ decodes in place
 length 2/ 0 ?DO address I 2* + GS-DISK-DIGITS address I + C! LOOP
 address length 2/ GS-DISK-FILE 3 CELLS + SWAP OVER CELL+ ! ! ;
: GS-DISK-EVENT { address length | role -- } \ c: close, e2: put out, i2 and a path in hexadecimal: put in
 address C@ [CHAR] c = IF TRUE GS-DISK-DONE ! EXIT THEN
 address 1+ C@ 48 - TO role 0 0 role GS-DISK-NOTE 2!
 address C@ [CHAR] e = IF role GS-DISK-IN? IF GS-DISK-EMPTY ELSE GS-DISK-NONE THEN role GS-DISK-WANT ELSE
  address 2 + length 2 - GS-DISK-PATH! 0 0 GS-APP-REASON 2!
  role ['] GS-DISK-CHOOSE CATCH IF DROP
   GS-APP-REASON 2@ DUP 0= IF 2DROP S" 操作できませんでした" THEN role GS-DISK-NOTE 2! THEN THEN
 role GS-DISK-SHOW ;
: GS-DISK-DIALOG ( -- )
 FALSE GS-DISK-DONE ! GS-DISK-SCRIPT GS-DISK-SCRIPT-LENGTH TCL 2 GS-DISK-SHOW 3 GS-DISK-SHOW S" ::gsdisk::show" TCL
 BEGIN GS-DISK-DONE @ 0= WHILE
  BEGIN TCL-EVENT WHILE GS-DISK-EVENT REPEAT
  GS-PLAYER-NATIVE-CLOSE? IF TRUE GS-DISK-DONE ! ELSE 10 MS THEN REPEAT ;
: GS-DISK-WINDOW ( -- ) \ the machine goes on without the window when there is no Tcl/Tk
 ['] GS-DISK-DIALOG CATCH ['] TCL-STOP CATCH DROP GS-DISK-NOTES 4 CELLS ERASE
 IF S" ディスクの画面を使えません。Tcl/Tk (wish) が必要です" GS-APP-ERROR CR THEN ;
: GS-DISK-HOST ( -- ) \ at every look at the input
 4 2 DO I ['] GS-DISK-CHANGE CATCH IF DROP GS-DISK-NONE I GS-DISK-WANT
  S" ディスクを取り出せませんでした。前のディスクを使います" I GS-DISK-NOTE 2! TRUE GS-INPUT-KEYBOARD-DISKS ! THEN LOOP
 GS-INPUT-KEYBOARD-DISKS @ IF FALSE GS-INPUT-KEYBOARD-DISKS ! ['] GS-DISK-WINDOW GS-PN-PAUSE THEN ;
PREVIOUS PREVIOUS PREVIOUS DEFINITIONS
BASE !
