\ The player for scripts/test_app.py, with a main program that checks the five saved states.
\ T_DO is a list of steps: >role=path put in, <role out, number: so many pictures, w role=value write into the disk,
\ ? show the disks, kUSAGE press a key and let it go, t the title, s what the guest is like.
ALSO GRAPHICS ALSO EXTENSION ALSO GS
CREATE T-BUFFER 4096 ALLOT
: T-GO ( pictures -- ) 0 ?DO 1 GS-PLAYER-RUN DROP GS-PLAYER-ERROR @ THROW LOOP ;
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
: T-SUM ." SUM " 0 GS-FAST 131072 CRC32 GS-SLOW 131072 CRC32 . GS-TICKS @ . GS-PLAYER-PC .
 GS-TICKS @ GS-VIDEO-TO GS-BORDER-COMPOSE 0 GS-BORDER-VIEW GS-BORDER-WIDTH GS-BORDER-HEIGHT * 4 * CRC32 . CR ;
: T-KEY { usage -- } usage TRUE GS-INPUT-KEYBOARD-EDGE usage TRUE GS-INPUT-KEYBOARD-EDGE GS-SLOT-HOST usage FALSE GS-INPUT-KEYBOARD-EDGE ;
: T-STEP { address length | role -- }
 length 1 > IF address 1+ C@ 48 - TO role THEN
 address C@ CASE
  [CHAR] > OF address 3 + length 3 - role T-PUT ENDOF
  [CHAR] < OF GS-DISK-EMPTY role GS-DISK-WANT ENDOF
  [CHAR] w OF role address 3 + length 3 - T-NUMBER T-WRITE ENDOF
  [CHAR] ? OF T-SHOW ENDOF
  [CHAR] k OF address 1+ length 1- T-NUMBER T-KEY ENDOF
  [CHAR] t OF ." TITLE " GS-DISK-TEXT GS-DISK-TEXT-LENGTH @ TYPE CR ENDOF
  [CHAR] s OF T-SUM ENDOF
  address length T-NUMBER T-GO ENDCASE ;
: T-STEPS { address length | at -- }
 BEGIN length WHILE 0 TO at BEGIN at length < IF address at + C@ 124 <> ELSE FALSE THEN WHILE 1 +TO at REPEAT
  address at T-STEP at length < IF 1 +TO at THEN address at + TO address length at - TO length REPEAT ;
: T-RUN ( -- failed? )
 GS-APP-LOAD 3849984000 GS-APP-BEGIN 0 GS-PLAYER-WAIT-MS ! FALSE GS-PLAYER-NATIVE-SOUND !
 ['] GS-APP-HOST GS-PLAYER-INPUT-XT ! S" T_DO" GETENV T-STEPS GS-PLAYER-STOP! 1 GS-PLAYER-RUN DROP 0 GS-APP-ENDED ;
: T-MAIN GS-APP-ARGUMENTS GS-APP-START <> IF QUIT THEN
 ['] T-RUN CATCH GS-APP-GIVE-LOCK DUP GS-APP-FAILED = IF DROP QUIT THEN THROW IF QUIT THEN DEPTH IF ." DEPTH" CR QUIT THEN ;
