\ Five states of the running machine, kept with F1 and brought back with F4; F2 and F3 choose the slot.
\ Include in GS after app-script.fs. docs/APP.md describes the files. One file holds the whole machine with all
\ its disks, so it does not depend on the saves at the end of a run, which change later.
BASE @ DECIMAL
ALSO GRAPHICS ALSO EXTENSION ALSO GS DEFINITIONS
5 CONSTANT GS-SLOT-COUNT VARIABLE GS-SLOT 1 GS-SLOT !
: GS-APP-RTC-SECONDS { second minute hour day month year -- seconds } \ local time, from 1904, in 32 bits
 month 3 < IF year 1- TO year month 12 + TO month THEN
 year 365 * year 4 / + year 100 / - year 400 / + month 3 - 153 * 2 + 5 / + day + 1- 695361 -
 24 * hour + 60 * minute + 60 * second + $FFFFFFFF AND ;
: GS-SLOT-TITLE ( -- ) S" Apple IIgs Emulator" WINDOW-TITLE ; \ until a slot is used; also for the window opened later
: GS-SLOT-SAY { address length -- } \ in the title of the window
 0 GS-DISK-TEXT-LENGTH ! S" Apple IIgs Emulator - スロット" GS-DISK-TEXT+ GS-SLOT @ GS-DISK-NUMBER S" : " GS-DISK-TEXT+
 address length GS-DISK-TEXT+ GS-DISK-TEXT GS-DISK-TEXT-LENGTH @ WINDOW-TITLE ;
: GS-SLOT-PATH { address length -- address length } \ the file of the slot, with this end of its name
 GS-APP-FOLDER 2DROP S" /slot-" GS-APP-PATH+ GS-SLOT @ 0 <# #S #> GS-APP-PATH+ address length GS-APP-PATH+ GS-APP-PATH ;
: GS-SLOT-DISKS { | entry memory -- } \ all of them into memory, also those that are in no drive
 GS-DISK-LIMIT 0 DO I GS-DISK TO entry entry @ 0<> entry GS-DISK-MEDIA @ 0= AND IF
  I GS-APP-SLOT @ GS-DISK-LOAD TO memory memory 0= IF GS-MEDIA-HOST-IO THROW THEN
  memory entry CELL+ @ entry @ GS-DISK-IMPORT entry GS-DISK-MEDIA ! THEN LOOP ;
: GS-SLOT-LISTS { back? | at -- } \ the lists of the disks, which are outside the saved memory
 GS-STATE-EXTRA TO at
 GS-DISK-LIST at back? IF SWAP THEN GS-DISK-CRC-AT MOVE at GS-DISK-CRC-AT + TO at
 GS-DISK-NEXTS at back? IF SWAP THEN 2 CELLS MOVE at 2 CELLS + TO at
 GS-DISK-TIMES at back? IF SWAP THEN 2 CELLS MOVE ;
: GS-SLOT-WRITE { | length -- } \ the file of before stays until the new one is complete
 GS-PLAYER-DRAIN-STORAGE GS-RTC-SYNC GS-SLOT-DISKS FALSE GS-SLOT-LISTS
 0 S" .new" GS-SLOT-PATH GS-STATE-SAVE
 S" .new" GS-SLOT-PATH TO length GS-APP-PATH-2 length MOVE GS-APP-PATH-2 length S" .bin" GS-SLOT-PATH RENAME-FILE THROW ;
: GS-SLOT-SAVE ( -- )
 ['] GS-SLOT-WRITE CATCH IF S" .new" GS-SLOT-PATH DELETE-FILE DROP S" 保存できませんでした" ELSE S" 保存しました" THEN GS-SLOT-SAY ;
: GS-SLOT-GO-ON ( turbo -- ) \ what belongs to the present: the input, the clock, the settings, the gamepad
 TRUE GS-SLOT-LISTS TRUE GS-DISK-KEEP !
 GS-INPUT-RESET GS-INPUT-HOST-RESET GS-INPUT-KEYBOARD-RESET GS-INPUT-MOUSE-RESET GS-INPUT-MOUSE-ATTACH -1 GS-INPUT-MOUSE-GENERATION !
 GS-INPUT-KEYBOARD-TURBO ! -1 GS-PLAYER-NATIVE-FRAME ! TIME&DATE GS-APP-RTC-SECONDS GS-RTC-SECONDS!
 GS-SCRIPT-ON @ IF GS-SCRIPT-END THEN GS-SET-PRAM-BEGIN GS-PAD-LOAD ;
: GS-SLOT-LOAD ( -- ) \ nothing changes unless the file is good
 GS-SET-END GS-INPUT-KEYBOARD-TURBO @ 0 S" .bin" GS-SLOT-PATH GS-STATE-LOAD
 DUP GS-STATE-GOOD = IF DROP GS-SLOT-GO-ON S" 戻しました" ELSE NIP
  CASE GS-STATE-NONE OF S" 保存がありません" ENDOF GS-STATE-FOREIGN OF S" 別の版のapple2gsで保存したものです" ENDOF
   S" 保存した状態が壊れています" ROT ENDCASE THEN GS-SLOT-SAY ;
: GS-SLOT-STEP ( n -- )
 GS-SLOT @ 1- + GS-SLOT-COUNT + GS-SLOT-COUNT MOD 1+ GS-SLOT !
 S" .bin" GS-SLOT-PATH FILE-STATUS NIP IF S" 空" ELSE S" 保存あり" THEN GS-SLOT-SAY ;
: GS-SLOT-HOST ( -- ) \ at every look at the input, before the machine goes on
 GS-INPUT-KEYBOARD-SLOT @ DUP 0= IF DROP EXIT THEN 0 GS-INPUT-KEYBOARD-SLOT !
 GS-APP-SAVING? 0= IF DROP S" --no-saveの時は使えません" GS-SLOT-SAY EXIT THEN
 CASE 58 OF ['] GS-SLOT-SAVE GS-PN-STILL ENDOF 59 OF 1 GS-SLOT-STEP ENDOF 60 OF -1 GS-SLOT-STEP ENDOF
  61 OF ['] GS-SLOT-LOAD GS-PN-STILL ENDOF ENDCASE ;
PREVIOUS PREVIOUS PREVIOUS DEFINITIONS
BASE !
