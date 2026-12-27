\ The start script of the standalone player (--script): settings first, then keys, waits and disks.
\ Include in GS after app-disk-window.fs. docs/START_SCRIPT.md describes the format. The text is only data:
\ nothing in it is run as Forth.
BASE @ DECIMAL
ALSO GRAPHICS ALSO GS DEFINITIONS
-4902 CONSTANT GS-SCRIPT-BAD \ the reason has been shown already
16384 CONSTANT GS-SCRIPT-MOST CREATE GS-SCRIPT-TEXT GS-SCRIPT-MOST ALLOT
VARIABLE GS-SCRIPT-SIZE VARIABLE GS-SCRIPT-AT VARIABLE GS-SCRIPT-LINE-NUMBER
VARIABLE GS-SCRIPT-FIRST VARIABLE GS-SCRIPT-FIRST-LINE \ where the commands begin
VARIABLE GS-SCRIPT-ON VARIABLE GS-SCRIPT-OP VARIABLE GS-SCRIPT-AGE \ AGE: pictures since the command began
VARIABLE GS-SCRIPT-LIMIT VARIABLE GS-SCRIPT-NUMBER VARIABLE GS-SCRIPT-ROLE VARIABLE GS-SCRIPT-INDEX
2VARIABLE GS-SCRIPT-ARGUMENT
CREATE GS-SCRIPT-KEYS 8 CELLS ALLOT VARIABLE GS-SCRIPT-KEY-COUNT \ usages, the modifiers first
CREATE GS-SCRIPT-ROW 80 ALLOT
: GS-SCRIPT-FAIL ( address length -- )
 S" スクリプトの" GS-APP-ERROR GS-SCRIPT-LINE-NUMBER @ . ." 行目: " TYPE CR GS-SCRIPT-BAD THROW ;
: GS-SCRIPT-WRONG ( -- ) S" 書き方が違います" GS-SCRIPT-FAIL ;
: GS-SCRIPT-TRIM { address length -- address length }
 BEGIN length IF address C@ 33 < ELSE FALSE THEN WHILE 1 +TO address -1 +TO length REPEAT
 BEGIN length IF address length + 1- C@ 33 < ELSE FALSE THEN WHILE -1 +TO length REPEAT address length ;
: GS-SCRIPT-UNTIL { address length char | at -- at } \ place of the character, or the length
 BEGIN at length < IF address at + C@ char <> ELSE FALSE THEN WHILE 1 +TO at REPEAT at ;
: GS-SCRIPT-NEXT-LINE { | address length -- address length } \ length 0 at the end
 BEGIN GS-SCRIPT-AT @ GS-SCRIPT-SIZE @ < WHILE
  GS-SCRIPT-TEXT GS-SCRIPT-AT @ + TO address
  address GS-SCRIPT-SIZE @ GS-SCRIPT-AT @ - 10 GS-SCRIPT-UNTIL TO length
  length 1+ GS-SCRIPT-AT +! 1 GS-SCRIPT-LINE-NUMBER +!
  address length GS-SCRIPT-TRIM TO length TO address
  length IF address C@ [CHAR] # <> IF address length EXIT THEN THEN
 REPEAT 0 0 ;
: GS-SCRIPT-SPLIT { address length | at -- rest length word length } \ at the first space
 address length 32 GS-SCRIPT-UNTIL TO at address length at /STRING GS-SCRIPT-TRIM address at ;
: GS-SCRIPT-QUOTED { address length -- address length }
 length 2 < IF GS-SCRIPT-WRONG THEN
 address C@ 34 <> address length + 1- C@ 34 <> OR IF GS-SCRIPT-WRONG THEN address 1+ length 2 - ;
: GS-SCRIPT-NUMBER? ( address length -- n )
 DUP 1 8 WITHIN 0= IF GS-SCRIPT-WRONG THEN 0 0 2SWAP >NUMBER NIP IF GS-SCRIPT-WRONG THEN DROP ;
: GS-SCRIPT-PICTURES ( ms -- pictures ) 60 * 999 + 1000 / ;
\ A name in a script is relative to the folder of the script. The text stays in the dictionary.
: GS-SCRIPT-PATH { address length | folder start -- address length }
 length 0= IF GS-SCRIPT-WRONG THEN
 address C@ DUP [CHAR] / = SWAP 92 = OR length 1 > IF address 1+ C@ [CHAR] : = OR THEN 0= IF
  GS-APP-SCRIPT GS-APP-VALUE BEGIN DUP IF 2DUP + 1- C@ DUP [CHAR] / <> SWAP 92 <> AND ELSE FALSE THEN WHILE 1- REPEAT TO folder DROP THEN
 HERE TO start folder length + ALLOT
 GS-APP-SCRIPT GS-APP-VALUE DROP start folder MOVE address start folder + length MOVE start folder length + ;

\ Settings: the options of the command line in capitals and without the dashes.
CREATE GS-SCRIPT-NAME 16 ALLOT
: GS-SCRIPT-OPTION { address length -- option | 0 }
 length 13 > IF 0 EXIT THEN S" --" GS-SCRIPT-NAME SWAP MOVE
 length 0 ?DO address I + C@ DUP [CHAR] A [CHAR] Z 1+ WITHIN IF 32 + ELSE DUP [CHAR] Z > IF DROP 0 UNLOOP EXIT THEN THEN
  GS-SCRIPT-NAME 2 + I + C! LOOP
 GS-SCRIPT-NAME length 2 + GS-APP-FIND DUP GS-APP-SCRIPT = OVER GS-APP-HELP = OR IF DROP 0 THEN ;
: GS-SCRIPT-SETTING { address length option -- } \ GIVEN is 1 for a setting of the script
 option GS-APP-VALUE? IF address length GS-SCRIPT-QUOTED GS-SCRIPT-PATH TO length TO address
 ELSE length IF GS-SCRIPT-WRONG THEN THEN
 option GS-APP-GIVEN @ 1 = IF S" 同じ設定が2回あります" GS-SCRIPT-FAIL THEN
 option GS-APP-GIVEN? IF EXIT THEN
 1 option GS-APP-GIVEN ! address option 3 CELLS + ! length option 4 CELLS + ! ;
: GS-SCRIPT-SETTINGS { | at line option -- }
 BEGIN GS-SCRIPT-AT @ TO at GS-SCRIPT-LINE-NUMBER @ TO line
  GS-SCRIPT-NEXT-LINE DUP IF GS-SCRIPT-SPLIT GS-SCRIPT-OPTION TO option ELSE 0 TO option THEN
 option WHILE option GS-SCRIPT-SETTING REPEAT 2DROP
 at GS-SCRIPT-FIRST ! line GS-SCRIPT-FIRST-LINE ! ;

\ Keys. USB usages 4 to 56 of a US keyboard, plain and with Shift; the letter A stands where there is no character.
CREATE GS-SCRIPT-PLAIN S" abcdefghijklmnopqrstuvwxyz1234567890aaaa -=[]\a;'`,./" HERE SWAP DUP ALLOT MOVE
CREATE GS-SCRIPT-SHIFTED S" ABCDEFGHIJKLMNOPQRSTUVWXYZ!@#$%^&*()AAAAA_+{}|A:" HERE SWAP DUP ALLOT MOVE
 34 C, S" ~<>?" HERE SWAP DUP ALLOT MOVE
\ Length, name, usage. Command is the right GUI key and Option the right Alt key: they do not depend on the host.
: GS-SCRIPT-KEY: ( usage address length -- ) DUP C, HERE SWAP DUP ALLOT MOVE C, ;
CREATE GS-SCRIPT-NAMES 40 S" RETURN" GS-SCRIPT-KEY: 41 S" ESC" GS-SCRIPT-KEY: 42 S" DELETE" GS-SCRIPT-KEY:
 43 S" TAB" GS-SCRIPT-KEY: 44 S" SPACE" GS-SCRIPT-KEY: 79 S" RIGHT" GS-SCRIPT-KEY: 80 S" LEFT" GS-SCRIPT-KEY:
 81 S" DOWN" GS-SCRIPT-KEY: 82 S" UP" GS-SCRIPT-KEY: 88 S" ENTER" GS-SCRIPT-KEY: 224 S" CONTROL" GS-SCRIPT-KEY:
 225 S" SHIFT" GS-SCRIPT-KEY: 230 S" OPTION" GS-SCRIPT-KEY: 231 S" COMMAND" GS-SCRIPT-KEY: 0 C, ALIGN
: GS-SCRIPT-ADD ( usage -- )
 GS-SCRIPT-KEY-COUNT @ 7 > IF GS-SCRIPT-WRONG THEN
 GS-SCRIPT-KEYS GS-SCRIPT-KEY-COUNT @ CELLS + ! 1 GS-SCRIPT-KEY-COUNT +! ;
: GS-SCRIPT-CHARACTER { char -- }
 53 0 DO char GS-SCRIPT-PLAIN I + C@ = IF I 4 + GS-SCRIPT-ADD UNLOOP EXIT THEN
  char GS-SCRIPT-SHIFTED I + C@ = IF 225 GS-SCRIPT-ADD I 4 + GS-SCRIPT-ADD UNLOOP EXIT THEN LOOP
 S" 入力できない文字かキーです" GS-SCRIPT-FAIL ;
: GS-SCRIPT-NAMED { address length | at -- }
 length 1 = IF address C@ GS-SCRIPT-CHARACTER EXIT THEN GS-SCRIPT-NAMES TO at
 BEGIN at C@ WHILE at COUNT address length COMPARE 0= IF at COUNT + C@ GS-SCRIPT-ADD EXIT THEN at COUNT + 1+ TO at REPEAT
 S" 入力できない文字かキーです" GS-SCRIPT-FAIL ;
: GS-SCRIPT-CHORD { address length | at -- } \ COMMAND+O; the last key may be + itself
 0 GS-SCRIPT-KEY-COUNT !
 BEGIN length 1 > IF address length [CHAR] + GS-SCRIPT-UNTIL ELSE length THEN TO at at length < WHILE
  address at GS-SCRIPT-NAMED address length at 1+ /STRING TO length TO address REPEAT
 address length GS-SCRIPT-NAMED ;
: GS-SCRIPT-HOLD ( held -- ) \ may be repeated; the queue of the keyboard takes only changes
 GS-SCRIPT-KEY-COUNT @ 0 ?DO DUP IF I ELSE GS-SCRIPT-KEY-COUNT @ 1- I - THEN CELLS GS-SCRIPT-KEYS + @ OVER GS-ADB-KEYBOARD-SCAN! LOOP DROP ;

\ What each command needs behind its name.
: GS-SCRIPT-NO-ARGUMENT ( address length -- ) NIP IF GS-SCRIPT-WRONG THEN ;
: GS-SCRIPT-TIME ( address length -- ) GS-SCRIPT-NUMBER? GS-SCRIPT-PICTURES GS-SCRIPT-NUMBER ! ;
: GS-SCRIPT-STRING ( address length -- ) GS-SCRIPT-QUOTED GS-SCRIPT-ARGUMENT 2! ;
: GS-SCRIPT-SEEN-STRING ( address length -- ) GS-SCRIPT-STRING GS-SCRIPT-ARGUMENT 2@ NIP 1 81 WITHIN 0= IF GS-SCRIPT-WRONG THEN ;
: GS-SCRIPT-TYPED ( address length -- ) GS-SCRIPT-STRING
 GS-SCRIPT-ARGUMENT 2@ 0 ?DO 0 GS-SCRIPT-KEY-COUNT ! DUP I + C@ GS-SCRIPT-CHARACTER LOOP DROP ;
: GS-SCRIPT-KEY-ARGUMENT ( address length -- ) \ and how long to hold it
 GS-SCRIPT-SPLIT GS-SCRIPT-CHORD DUP IF GS-SCRIPT-TIME ELSE 2DROP 4 GS-SCRIPT-NUMBER ! THEN ;
: GS-SCRIPT-DRIVE ( address length -- rest length )
 GS-SCRIPT-SPLIT GS-SCRIPT-NUMBER? DUP 35 = IF 2 ELSE DUP 525 = IF 3 ELSE GS-SCRIPT-WRONG THEN THEN GS-SCRIPT-ROLE ! DROP ;
: GS-SCRIPT-DRIVE-ONLY ( address length -- ) GS-SCRIPT-DRIVE GS-SCRIPT-NO-ARGUMENT ;
: GS-SCRIPT-DRIVE-FILE ( address length -- ) GS-SCRIPT-DRIVE GS-SCRIPT-STRING GS-SCRIPT-ARGUMENT 2@ NIP 0= IF GS-SCRIPT-WRONG THEN ;

\ What each command does, once for each picture of the guest.
: GS-SCRIPT-ASCII { code -- char }
 code 128 < IF GS-MMU-ALTCHAR @ 0<> code 95 > AND 0= IF code 63 AND TO code THEN THEN
 code 127 AND DUP 32 < IF 64 + THEN ;
: GS-SCRIPT-SEEN? { | columns address -- flag } \ is the text in one row of the screen?
 192 0 DO I GS-VIDEO-TEXT-LINE? IF 0 TO columns
   40 0 DO J I GS-VIDEO-TEXT-ADDRESS GS-SLOW + TO address
    GS-MMU-80COL @ IF address 65536 + C@ GS-SCRIPT-ASCII GS-SCRIPT-ROW columns + C! 1 +TO columns THEN
    address C@ GS-SCRIPT-ASCII GS-SCRIPT-ROW columns + C! 1 +TO columns LOOP
   GS-SCRIPT-ROW columns GS-SCRIPT-ARGUMENT 2@ SEARCH NIP NIP IF TRUE UNLOOP EXIT THEN THEN 8 +LOOP FALSE ;
: GS-SCRIPT-WAIT ( -- done? )
 GS-SCRIPT-AGE @ 7 AND IF FALSE EXIT THEN GS-SCRIPT-SEEN? IF TRUE EXIT THEN
 GS-SCRIPT-AGE @ GS-SCRIPT-LIMIT @ >= IF S" 時間内に文字が表示されませんでした" GS-SCRIPT-FAIL THEN FALSE ;
: GS-SCRIPT-SLEEP ( -- done? ) GS-SCRIPT-AGE @ GS-SCRIPT-NUMBER @ >= ;
: GS-SCRIPT-TIMEOUT ( -- done? ) GS-SCRIPT-NUMBER @ GS-SCRIPT-LIMIT ! TRUE ;
: GS-SCRIPT-PRESS { most -- done? } \ held for MOST pictures, then four pictures without it
 GS-SCRIPT-AGE @ most < GS-SCRIPT-HOLD GS-SCRIPT-AGE @ most 4 + >= ;
: GS-SCRIPT-KEY ( -- done? ) GS-SCRIPT-NUMBER @ GS-SCRIPT-PRESS ;
\ The next key waits until the guest has taken the one before, but not for more than two seconds.
: GS-SCRIPT-TYPE ( -- done? )
 GS-SCRIPT-AGE @ 0= IF GS-ADB-STROBE @ GS-SCRIPT-NUMBER @ 120 < AND IF 1 GS-SCRIPT-NUMBER +! -1 GS-SCRIPT-AGE ! FALSE EXIT THEN
  0 GS-SCRIPT-NUMBER ! 0 GS-SCRIPT-KEY-COUNT !
  GS-SCRIPT-ARGUMENT 2@ GS-SCRIPT-INDEX @ = IF DROP 40 GS-SCRIPT-ADD ELSE GS-SCRIPT-INDEX @ + C@ GS-SCRIPT-CHARACTER THEN THEN
 4 GS-SCRIPT-PRESS IF -1 GS-SCRIPT-AGE ! 1 GS-SCRIPT-INDEX +! GS-SCRIPT-INDEX @ GS-SCRIPT-ARGUMENT @ > ELSE FALSE THEN ;
: GS-SCRIPT-RESET ( -- done? ) \ Control-Reset, as Ctrl+F11
 GS-SCRIPT-AGE @ 12 < IF 224 TRUE GS-ADB-KEYBOARD-SCAN! TRUE GS-ADB-KEYBOARD-RESET-KEY! FALSE EXIT THEN
 FALSE GS-ADB-KEYBOARD-RESET-KEY! 224 FALSE GS-ADB-KEYBOARD-SCAN! GS-SCRIPT-AGE @ 16 >= ;
: GS-SCRIPT-CHANGED? ( -- done? ) GS-SCRIPT-ROLE @ GS-DISK-NEXT @ GS-DISK-NONE = ;
: GS-SCRIPT-INSERT ( -- done? )
 GS-SCRIPT-AGE @ 0= IF GS-SCRIPT-ARGUMENT 2@ GS-SCRIPT-PATH GS-DISK-FILE 3 CELLS + SWAP OVER CELL+ ! !
  GS-SCRIPT-ROLE @ ['] GS-DISK-CHOOSE CATCH IF DROP S" ディスクを入れられません" GS-SCRIPT-FAIL THEN THEN GS-SCRIPT-CHANGED? ;
: GS-SCRIPT-EJECT ( -- done? )
 GS-SCRIPT-AGE @ 0= IF GS-SCRIPT-ROLE @ GS-DISK-IN? IF GS-DISK-EMPTY GS-SCRIPT-ROLE @ GS-DISK-WANT THEN THEN GS-SCRIPT-CHANGED? ;
VARIABLE GS-SCRIPT-OPS 0 GS-SCRIPT-OPS ! \ link, argument, action, length of the name, name
: GS-SCRIPT-OP: { argument action address length -- }
 HERE GS-SCRIPT-OPS @ , GS-SCRIPT-OPS ! argument , action , length , HERE length ALLOT address SWAP length MOVE ALIGN ;
' GS-SCRIPT-SEEN-STRING ' GS-SCRIPT-WAIT S" WAIT" GS-SCRIPT-OP:
' GS-SCRIPT-TYPED ' GS-SCRIPT-TYPE S" TYPE" GS-SCRIPT-OP:
' GS-SCRIPT-KEY-ARGUMENT ' GS-SCRIPT-KEY S" KEY" GS-SCRIPT-OP:
' GS-SCRIPT-TIME ' GS-SCRIPT-SLEEP S" SLEEP" GS-SCRIPT-OP:
' GS-SCRIPT-TIME ' GS-SCRIPT-TIMEOUT S" TIMEOUT" GS-SCRIPT-OP:
' GS-SCRIPT-NO-ARGUMENT ' GS-SCRIPT-RESET S" RESET" GS-SCRIPT-OP:
' GS-SCRIPT-DRIVE-FILE ' GS-SCRIPT-INSERT S" INSERT" GS-SCRIPT-OP:
' GS-SCRIPT-DRIVE-ONLY ' GS-SCRIPT-EJECT S" EJECT" GS-SCRIPT-OP:
: GS-SCRIPT-NEXT { | rest length name size op -- more? } \ reads and checks one command; changes nothing else
 0 GS-SCRIPT-AGE ! 0 GS-SCRIPT-INDEX ! 0 GS-SCRIPT-NUMBER ! 0 GS-SCRIPT-KEY-COUNT !
 GS-SCRIPT-NEXT-LINE DUP 0= IF 2DROP 0 GS-SCRIPT-OP ! FALSE EXIT THEN
 GS-SCRIPT-SPLIT TO size TO name TO length TO rest GS-SCRIPT-OPS @ TO op
 BEGIN op 0= IF
   name size GS-SCRIPT-OPTION IF S" 設定は、最初の操作より前に書きます" ELSE S" 不明な命令です" THEN GS-SCRIPT-FAIL THEN
  op 3 CELLS + DUP CELL+ SWAP @ name size COMPARE WHILE op @ TO op REPEAT
 rest length op CELL+ @ EXECUTE op GS-SCRIPT-OP ! TRUE ;
: GS-SCRIPT-REWIND ( -- ) GS-SCRIPT-FIRST @ GS-SCRIPT-AT ! GS-SCRIPT-FIRST-LINE @ GS-SCRIPT-LINE-NUMBER ! ;
: GS-SCRIPT-READ { | memory -- }
 0 GS-SCRIPT-MOST GS-APP-SCRIPT GS-APP-READ GS-SCRIPT-SIZE ! TO memory
 memory GS-SCRIPT-TEXT GS-SCRIPT-SIZE @ MOVE memory FREE DROP
 0 GS-SCRIPT-LINE-NUMBER ! 0 GS-SCRIPT-AT !
 GS-SCRIPT-SIZE @ 2 > IF GS-SCRIPT-TEXT C@ 239 = IF 3 GS-SCRIPT-AT ! THEN THEN \ the mark of UTF-8
 GS-SCRIPT-SETTINGS GS-SCRIPT-REWIND BEGIN GS-SCRIPT-NEXT WHILE TRUE GS-SCRIPT-ON ! REPEAT
 GS-SCRIPT-ON @ GS-APP-RESUME GS-APP-GIVEN? AND IF S" --resumeと、スクリプトの操作は一緒に使えません。" GS-APP-ERROR CR THEN
 GS-SCRIPT-REWIND 108000 GS-SCRIPT-LIMIT ! ; \ 30 minutes
: GS-SCRIPT-LOAD ( -- ) \ the reason has been shown and counted when this fails
 FALSE GS-SCRIPT-ON ! ['] GS-SCRIPT-READ CATCH DUP GS-SCRIPT-BAD = OVER GS-APP-FAILED = OR IF DROP ELSE THROW THEN ;
' GS-SCRIPT-LOAD GS-APP-SCRIPT-XT !

\ While the commands run, the keys do not depend on which window is in front.
: GS-SCRIPT-FOCUS ( -- flag ) TRUE ;
: GS-SCRIPT-START ( -- ) GS-SCRIPT-ON @ IF ['] GS-SCRIPT-FOCUS GS-INPUT-KEYBOARD-FOCUS-XT ! THEN ;
: GS-SCRIPT-END ( -- )
 FALSE GS-SCRIPT-ON ! ['] WINDOW-FOCUSED? GS-INPUT-KEYBOARD-FOCUS-XT !
 FALSE GS-ADB-KEYBOARD-RESET-KEY! GS-ADB-KEYBOARD-RELEASE-ALL ;
: GS-SCRIPT-STEP ( -- )
 GS-SCRIPT-OP @ 0= IF GS-SCRIPT-NEXT 0= IF GS-SCRIPT-END ." スクリプトが終わりました。" CR EXIT THEN THEN
 GS-SCRIPT-OP @ 2 CELLS + @ EXECUTE IF 0 GS-SCRIPT-OP ! ELSE 1 GS-SCRIPT-AGE +! THEN ;
: GS-SCRIPT-TICK ( -- ) \ once for each picture; after an error the user goes on by hand
 GS-SCRIPT-ON @ 0= IF EXIT THEN ['] GS-SCRIPT-STEP CATCH ?DUP IF
  GS-SCRIPT-BAD <> IF S" スクリプトの操作でエラーが起きました" GS-APP-ERROR CR THEN
  GS-SCRIPT-END ." スクリプトを中止しました。このまま操作できます。" CR THEN ;
PREVIOUS PREVIOUS DEFINITIONS
BASE !
