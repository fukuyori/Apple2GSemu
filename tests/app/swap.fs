\ The player for scripts/test_app.py, with a main program that checks changing the disks.
\ T_DO is a list of steps: >role=path put in, <role out, number: so many pictures, w role=value write into the disk,
\ ? show, b try the change of the 3.5-inch disk during a write,
\ e the guest puts the 3.5-inch disk out, T the disk window. Every run ends with a save, unless --no-save.
ALSO GRAPHICS ALSO EXTENSION ALSO GS
CREATE T-BUFFER 4096 ALLOT
: T-GO ( pictures -- ) 0 ?DO 1 GS-PLAYER-RUN DROP GS-PLAYER-ERROR @ THROW
 4 2 DO I ['] GS-DISK-CHANGE CATCH IF DROP ." CHANGE-FAILED " THEN LOOP LOOP ;
: T-BYTE ( role -- n ) DUP GS-DISK-IN? 0= IF DROP -1 EXIT THEN
 2 = IF 1500 GS-PF35-MEDIA @ GS-F35M-RECORD GS-F35M-SECTOR C@ ELSE 20 T-BUFFER GS-PF525-MEDIA @ GS-F525-TRACK-LOAD T-BUFFER C@ THEN ;
: T-KEPT ( -- n ) 0 GS-DISK-LIMIT 0 DO I GS-DISK GS-DISK-MEDIA @ IF 1+ THEN LOOP ;
: T-LISTED ( -- n ) 0 GS-DISK-LIMIT 0 DO I GS-DISK @ IF 1+ THEN LOOP ;
: T-NAMED ( role -- ) DUP GS-DISK-IN? IF GS-DISK-NOW @ GS-DISK GS-DISK-NAME DUP 5 - 0 MAX /STRING TYPE ELSE DROP ." none" THEN SPACE ;
: T-SHOW ." SHOW " 2 T-BYTE . 2 T-NAMED 3 T-BYTE . 3 T-NAMED ." kept " T-KEPT . ." listed " T-LISTED . CR ;
: T-WRITE { role value -- } role 2 = IF
  512 GS-F35M-ALLOC DUP 512 value FILL 1500 GS-PF35-MEDIA @ GS-F35M-RECORD GS-F35M-PUBLISH ELSE
  T-BUFFER 4096 value FILL T-BUFFER 20 GS-PF525-MEDIA @ GS-F525-TRACK-STORE THEN ;
: T-PUT { address length role -- } address GS-DISK-FILE 3 CELLS + ! length GS-DISK-FILE 4 CELLS + !
 role ['] GS-DISK-CHOOSE CATCH IF DROP ." REFUSED " THEN ;
: T-NUMBER ( address length -- n ) 0 0 2SWAP >NUMBER 2DROP DROP ;
: T-TK ( -- ) \ the window as it is, except that it runs the text in T_TCL and does not appear
 GS-DISK-SCRIPT GS-DISK-SCRIPT-LENGTH S" wm deiconify .disks" SEARCH 0= THROW DROP S" eval $::env(T_TCL) " ROT SWAP MOVE
 GS-DISK-WINDOW ;
: T-STEP { address length | role -- }
 length 1 > IF address 1+ C@ 48 - TO role THEN
 address C@ CASE
  [CHAR] > OF address 3 + length 3 - role T-PUT ENDOF
  [CHAR] < OF GS-DISK-EMPTY role GS-DISK-WANT ENDOF
  [CHAR] w OF role address 3 + length 3 - T-NUMBER T-WRITE ENDOF
  [CHAR] ? OF T-SHOW ENDOF
  [CHAR] b OF TRUE GS-F35A-GATE ! -99999999 2 GS-DISK-TIME ! 2 GS-DISK-CHANGE FALSE GS-F35A-GATE ! ENDOF
  [CHAR] T OF T-TK ENDOF
  [CHAR] e OF 1 GS-F35-RECORD GS-F35-EJECT ENDOF
  address length T-NUMBER T-GO ENDCASE ;
: T-STEPS { address length | at -- }
 BEGIN length WHILE 0 TO at BEGIN at length < IF address at + C@ 124 <> ELSE FALSE THEN WHILE 1 +TO at REPEAT
  address at T-STEP at length < IF 1 +TO at THEN address at + TO address length at - TO length REPEAT ;
: T-PICTURE GS-TICKS @ GS-VIDEO-TO GS-BORDER-COMPOSE
 ." PICTURE " 0 GS-BORDER-VIEW GS-BORDER-WIDTH GS-BORDER-HEIGHT * 4 * CRC32 . ." cylinder " 1 GS-F35-CYLINDER@ . CR ;
: T-RUN ( -- failed? )
 GS-APP-LOAD 3849984000 GS-APP-BEGIN 0 GS-PLAYER-WAIT-MS !
 S" T_DO" GETENV T-STEPS T-PICTURE
 GS-PLAYER-STOP! 1 GS-PLAYER-RUN DROP 0 GS-APP-ENDED ;
: T-MAIN GS-APP-ARGUMENTS GS-APP-START <> IF QUIT THEN
 ['] T-RUN CATCH GS-APP-GIVE-LOCK DUP GS-APP-FAILED = IF DROP QUIT THEN THROW IF QUIT THEN DEPTH IF ." DEPTH" CR QUIT THEN ;
