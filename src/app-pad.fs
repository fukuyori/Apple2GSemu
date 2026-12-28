\ A gamepad of the host that presses keys of the guest. docs/GAMEPAD.md describes it.
\ Include in GS after app-settings.fs and before app-disk-window.fs, which opens the window for the keys.
BASE @ DECIMAL
ALSO GRAPHICS ALSO EXTENSION ALSO GS DEFINITIONS
HERE CONSTANT GS-PAD-SCRIPT S" src/app-pad-window.tcl" SLURP-FILE OVER SWAP DUP CONSTANT GS-PAD-SCRIPT-LENGTH
HERE OVER ALLOT SWAP MOVE FREE THROW ALIGN
\ The parts of a gamepad: 0 to 31 buttons, 32 to 35 hat up right down left, 36 to 39 stick left right up down.
40 CONSTANT GS-PAD-PARTS
CREATE GS-PAD-MAP GS-PAD-PARTS 1+ ALLOT ALIGN \ the usage of the key of each part, 0 for none
CREATE GS-PAD-WANTED 256 ALLOT
VARIABLE GS-PAD-USED VARIABLE GS-PAD-MOVED \ any key at all?, axes that have moved
CREATE GS-PAD-LINE-TEXT 48 ALLOT VARIABLE GS-PAD-LINE-LENGTH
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
\ The keys belong to the disk that the run starts with: 5.25-inch, 3.5-inch, then hard disk. Another disk in the
\ drive changes nothing. A disk without keys of its own takes the common ones.
: GS-PAD-ROLE ( -- role ) 1 3 DO I GS-APP-RECORD GS-APP-INPUT @ IF I UNLOOP EXIT THEN -1 +LOOP 0 ;
: GS-PAD-LINE+ { address length -- }
 address GS-PAD-LINE-TEXT GS-PAD-LINE-LENGTH @ + length MOVE length GS-PAD-LINE-LENGTH +! ;
: GS-PAD-LINE { own -- address length } \ the name of the setting
 0 GS-PAD-LINE-LENGTH ! S" PAD " GS-PAD-LINE+
 own IF BASE @ HEX GS-PAD-ROLE GS-APP-RECORD GS-APP-INPUT DUP CELL+ @ 0 <# # # # # # # # # #> GS-PAD-LINE+ S" -" GS-PAD-LINE+
  @ 0 <# #S #> GS-PAD-LINE+ BASE ! ELSE S" common" GS-PAD-LINE+ THEN S"  " GS-PAD-LINE+ GS-PAD-LINE-TEXT GS-PAD-LINE-LENGTH @ ;
: GS-PAD-GET ( own -- found? ) GS-PAD-LINE GS-PAD-PARTS GS-SET-GET ;
: GS-PAD-LOAD ( -- )
 GS-PAD-USED @ IF 0 GS-PAD-PRESS THEN GS-PAD-MAP GS-PAD-PARTS ERASE
 GS-PAD-ROLE IF TRUE GS-PAD-GET ELSE FALSE THEN DUP 0= IF DROP FALSE GS-PAD-GET THEN
 IF GS-SET-BYTES GS-PAD-MAP GS-PAD-PARTS MOVE THEN
 0 GS-PAD-PARTS 0 DO GS-PAD-MAP I + C@ OR LOOP GS-PAD-USED !
 FALSE GS-PAD-PARTS 0 DO GS-PAD-MAP I + C@ GS-PAD-JOY 244 WITHIN OR LOOP GS-PAD-JOY-USED !
 -1 -1 GS-JOY-AT 2! 0 GS-PAD-JOYSTICK ;
: GS-PAD-TICK { keys? -- } \ once for each picture; keys? is false while a script types, the joystick stays connected
 GS-PAD-USED @ IF GS-INPUT-KEYBOARD-FOCUSED @ IF
  GS-PAD-XT @ EXECUTE DUP GS-PAD-JOYSTICK keys? IF ['] GS-PAD-PRESS CATCH IF DROP THEN ELSE DROP THEN
 ELSE GS-PAD-JOY-USED @ IF 128 128 GS-JOY-AT 2! THEN THEN THEN ; \ let go while another window is in front
PREVIOUS PREVIOUS PREVIOUS DEFINITIONS
BASE !
