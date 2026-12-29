\ The player for scripts/test_app.py, with a main program that checks the gamepad.
\ T_DO is a list of steps: m the parts held, k the usage held on the keyboard, f the focus (0 or 1), number: so many pictures,
\ j axis value: the stick (j0-32768), J show the joystick of the guest, <3 out, >3=path in, ? show the held keys and the first key, T the disk window with the text of T_TCL.
ALSO GRAPHICS ALSO EXTENSION ALSO GS
VARIABLE T-MASK VARIABLE T-KEY VARIABLE T-SEEN CREATE T-AXES 0 , 0 ,
: T-LEAN ( axis -- value ) CELLS T-AXES + @ ;
: T-PAD ( -- mask ) T-MASK @ ;
: T-HELD? ( usage -- flag ) T-KEY @ = ;
: T-NUMBER ( address length -- n ) 0 0 2SWAP >NUMBER 2DROP DROP ;
: T-SHOW ." SHOW" 256 0 DO GS-ADB-KEYBOARD-HID I + C@ IF SPACE I 0 <# #S #> TYPE THEN LOOP ."  map " GS-PAD-MAP C@ . CR ;
: T-TK GS-DISK-SCRIPT GS-DISK-SCRIPT-LENGTH S" wm deiconify .disks" SEARCH 0= THROW DROP S" eval $::env(T_TCL) " ROT SWAP MOVE GS-DISK-WINDOW ;
: T-PUT { address length role -- } address GS-DISK-FILE 3 CELLS + ! length GS-DISK-FILE 4 CELLS + ! role GS-DISK-CHOOSE ;
: T-STEP { address length -- }
 address C@ CASE
  [CHAR] m OF address length 1 /STRING T-NUMBER T-MASK ! ENDOF
  [CHAR] k OF address length 1 /STRING T-NUMBER T-KEY ! ENDOF
  [CHAR] f OF address length 1 /STRING T-NUMBER GS-INPUT-KEYBOARD-FOCUSED ! ENDOF
  [CHAR] j OF address 2 + length 2 - T-NUMBER 32768 - address 1+ C@ 48 - CELLS T-AXES + ! ENDOF
  [CHAR] J OF ." SHOW joy " GS-JOY-AT @ . GS-JOY-AT CELL+ @ . CR ENDOF
  [CHAR] < OF GS-DISK-EMPTY 3 GS-DISK-WANT ENDOF
  [CHAR] > OF address 3 + length 3 - 3 T-PUT ENDOF
  [CHAR] ? OF T-SHOW ENDOF
  [CHAR] T OF T-TK ENDOF
  address length T-NUMBER 0 ?DO 1 GS-PLAYER-RUN DROP GS-PLAYER-ERROR @ THROW LOOP ENDCASE ;
: T-STEPS { address length | at -- }
 BEGIN length WHILE address length [CHAR] | GS-APP-UNTIL TO at
  address at T-STEP at length < IF 1 +TO at THEN address at + TO address length at - TO length REPEAT ;
: T-RUN ( -- failed? )
 GS-APP-LOAD 3849984000 GS-APP-BEGIN 0 GS-PLAYER-WAIT-MS ! ['] GS-APP-HOST GS-PLAYER-INPUT-XT !
 ['] T-PAD GS-PAD-XT ! ['] T-LEAN GS-PAD-LEAN-XT ! ['] T-HELD? GS-INPUT-HOST-HELD-XT ! TRUE GS-INPUT-KEYBOARD-FOCUSED !
 S" T_DO" GETENV T-STEPS GS-PLAYER-STOP! 1 GS-PLAYER-RUN DROP 0 GS-APP-ENDED ;
: T-MAIN GS-APP-ARGUMENTS GS-APP-START <> IF QUIT THEN
 ." REAL " GS-PAD-READ . CR
 ['] T-RUN CATCH GS-APP-GIVE-LOCK DUP GS-APP-FAILED = IF DROP QUIT THEN THROW IF QUIT THEN DEPTH IF ." DEPTH" CR QUIT THEN ;
