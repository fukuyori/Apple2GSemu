\ A gamepad of the host that presses keys of the guest. docs/GAMEPAD.md describes it.
\ Include in GS after app-save.fs and before app-disk-window.fs, which opens the window for the keys.
BASE @ DECIMAL
ALSO GRAPHICS ALSO EXTENSION ALSO GS DEFINITIONS
HERE CONSTANT GS-PAD-SCRIPT S" src/app-pad-window.tcl" SLURP-FILE OVER SWAP DUP CONSTANT GS-PAD-SCRIPT-LENGTH
HERE OVER ALLOT SWAP MOVE FREE THROW ALIGN
\ The parts of a gamepad: 0 to 31 buttons, 32 to 35 hat up right down left, 36 to 39 stick left right up down.
40 CONSTANT GS-PAD-PARTS
CREATE GS-PAD-MAP GS-PAD-PARTS 1+ ALLOT ALIGN \ the usage of the key of each part, 0 for none. This is also the file.
CREATE GS-PAD-WANTED 256 ALLOT
VARIABLE GS-PAD-USED VARIABLE GS-PAD-MOVED \ any key at all?, axes that have moved
VARIABLE GS-PAD-DISKS -2 GS-PAD-DISKS ! \ the disks the keys were read for; -2: read them again
CREATE GS-PAD-PATH-TEXT 2100 ALLOT VARIABLE GS-PAD-FOLDER-LENGTH VARIABLE GS-PAD-PATH-LENGTH
\ An axis of a joystick without a standard layout reads -32768 until it moves for the first time.
: GS-PAD-AXIS { axis | value bit -- bits } \ 1 low, 2 high
 axis 0 GAMEPAD-AXES >= IF 0 EXIT THEN axis 0 GAMEPAD-AXIS TO value 1 axis LSHIFT TO bit
 value -32768 <> 0 GAMEPAD-MAPPED? OR IF GS-PAD-MOVED @ bit OR GS-PAD-MOVED ! THEN
 GS-PAD-MOVED @ bit AND 0= IF 0 EXIT THEN value -16384 < 1 AND value 16384 > 2 AND OR ;
240 CONSTANT GS-PAD-JOY \ 240 to 243 in the place of a key: the joystick of the guest up, right, down, left
VARIABLE GS-PAD-JOY-USED
: GS-PAD-LEAN ( axis -- value ) \ -32768 to 32767, 0 until it has moved
 GS-PAD-MOVED @ OVER RSHIFT 1 AND IF 0 GAMEPAD-AXIS ELSE DROP 0 THEN ;
VARIABLE GS-PAD-LEAN-XT ' GS-PAD-LEAN GS-PAD-LEAN-XT !
: GS-PAD-READ ( -- mask )
 GAMEPAD-POLL 1 < IF 0 GS-PAD-MOVED ! 0 EXIT THEN
 0 GAMEPAD-BUTTONS $FFFFFFFF AND 0 GAMEPAD-MAPPED? IF $7800 INVERT AND THEN \ those four are the hat as well
 0 GAMEPAD-HATS IF 0 0 GAMEPAD-HAT 15 AND 32 LSHIFT OR THEN
 0 GS-PAD-AXIS 36 LSHIFT OR 1 GS-PAD-AXIS 38 LSHIFT OR ;
VARIABLE GS-PAD-XT ' GS-PAD-READ GS-PAD-XT ! \ ( -- mask )
\ Two neighbouring directions of the keypad are its key between them: 8 and 6 are 9. Many games take one key only.
: GS-PAD-CORNER { a b -- }
 GS-PAD-WANTED a + C@ GS-PAD-WANTED b + C@ AND IF
  0 GS-PAD-WANTED a + C! 0 GS-PAD-WANTED b + C! 1 GS-PAD-WANTED a b + 93 - + C! THEN ;
\ A key stays down while either the gamepad or the keyboard holds it. Only changes reach the queue.
: GS-PAD-KEY { usage down -- }
 usage 0<> usage GS-PAD-JOY < AND IF GS-PAD-WANTED usage + C@ usage GS-INPUT-HOST-HELD-XT @ EXECUTE OR 0<> down = IF
  usage down GS-ADB-KEYBOARD-SCAN! THEN THEN ;
: GS-PAD-KEYS { down -- } GS-PAD-PARTS 0 DO GS-PAD-MAP I + C@ down GS-PAD-KEY LOOP 98 89 DO I down GS-PAD-KEY 2 +LOOP ;
: GS-PAD-WANT { mask -- }
 GS-PAD-WANTED 256 ERASE
 GS-PAD-PARTS 0 DO mask I RSHIFT 1 AND IF 1 GS-PAD-WANTED GS-PAD-MAP I + C@ + C! THEN LOOP ;
\ The stick gives its real position; the hat and the buttons go all the way and come first.
: GS-PAD-POSITION { axis low high -- position }
 GS-PAD-WANTED low + C@ IF 0 EXIT THEN GS-PAD-WANTED high + C@ IF 255 EXIT THEN
 GS-PAD-MAP 36 + axis 2* + C@ GS-PAD-JOY < IF 128 EXIT THEN axis GS-PAD-LEAN-XT @ EXECUTE 32768 + 8 RSHIFT 255 AND ;
: GS-PAD-JOYSTICK ( mask -- )
 GS-PAD-JOY-USED @ 0= IF DROP EXIT THEN $FFFFFFFFF AND GS-PAD-WANT
 0 243 241 GS-PAD-POSITION GS-JOY-AT ! 1 240 242 GS-PAD-POSITION GS-JOY-AT CELL+ ! ;
: GS-PAD-PRESS ( mask -- )
 GS-PAD-WANT
 96 94 GS-PAD-CORNER 96 92 GS-PAD-CORNER 90 94 GS-PAD-CORNER 90 92 GS-PAD-CORNER
 FALSE GS-PAD-KEYS TRUE GS-PAD-KEYS ; \ first what goes up, so that the new key is the last one the guest hears of
: GS-PAD-PATH+ { address length -- }
 address GS-PAD-PATH-TEXT GS-PAD-PATH-LENGTH @ + length MOVE length GS-PAD-PATH-LENGTH +! ;
: GS-PAD-DISK { role -- size crc } \ of the file as it was given; size 0 for none
 role 1 = IF 1 GS-APP-RECORD GS-APP-INPUT ELSE
  role GS-DISK-NOW @ 0< IF 0 0 EXIT THEN role GS-DISK-NOW @ GS-DISK CELL+ THEN DUP @ SWAP CELL+ @ ;
: GS-PAD-PATH { role | size crc -- address length } \ role 0: for every disk. Length 0: no such disk
 GS-PAD-FOLDER-LENGTH @ GS-PAD-PATH-LENGTH !
 role IF role GS-PAD-DISK TO crc TO size size 0= IF GS-PAD-PATH-TEXT 0 EXIT THEN
  BASE @ >R HEX crc 0 <# # # # # # # # # #> GS-PAD-PATH+ S" -" GS-PAD-PATH+ size 0 <# #S #> GS-PAD-PATH+ R> BASE !
 ELSE S" common" GS-PAD-PATH+ THEN S" .pad" GS-PAD-PATH+ GS-PAD-PATH-TEXT GS-PAD-PATH-LENGTH @ ;
: GS-PAD-TRY { role | memory -- found? }
 role GS-PAD-PATH DUP 0= IF 2DROP FALSE EXIT THEN GS-PAD-PARTS GS-APP-SLURP TO memory
 memory 0= IF FALSE EXIT THEN memory GS-PAD-MAP GS-PAD-PARTS MOVE memory FREE DROP TRUE ;
: GS-PAD-LOAD ( -- ) \ the floppy disks before the hard disk, then the keys for every disk
 GS-PAD-USED @ IF 0 GS-PAD-PRESS THEN GS-PAD-MAP GS-PAD-PARTS ERASE
 3 GS-PAD-TRY 0= IF 2 GS-PAD-TRY 0= IF 1 GS-PAD-TRY 0= IF 0 GS-PAD-TRY DROP THEN THEN THEN
 0 GS-PAD-PARTS 0 DO GS-PAD-MAP I + C@ OR LOOP GS-PAD-USED !
 FALSE GS-PAD-PARTS 0 DO GS-PAD-MAP I + C@ GS-PAD-JOY 244 WITHIN OR LOOP GS-PAD-JOY-USED !
 -1 -1 GS-JOY-AT 2! 0 GS-PAD-JOYSTICK ;
: GS-PAD-OPEN ( -- ) \ before the save is opened: both use the same text
 GS-APP-BASE-FOLDER S" gamepads/" GS-APP-PATH+ GS-APP-PATH DUP GS-PAD-FOLDER-LENGTH ! GS-PAD-PATH-TEXT SWAP MOVE ;
: GS-PAD-TICK { keys? | disks -- } \ once for each picture; keys? is false while a script types, the joystick stays connected
 2 GS-DISK-NOW @ 1+ 64 * 3 GS-DISK-NOW @ 1+ + TO disks
 disks GS-PAD-DISKS @ <> IF disks GS-PAD-DISKS ! GS-PAD-LOAD THEN
 GS-PAD-USED @ IF GS-INPUT-KEYBOARD-FOCUSED @ IF
  GS-PAD-XT @ EXECUTE DUP GS-PAD-JOYSTICK keys? IF ['] GS-PAD-PRESS CATCH IF DROP THEN ELSE DROP THEN
 ELSE GS-PAD-JOY-USED @ IF 128 128 GS-JOY-AT 2! THEN THEN THEN ; \ let go while another window is in front
PREVIOUS PREVIOUS PREVIOUS DEFINITIONS
BASE !
