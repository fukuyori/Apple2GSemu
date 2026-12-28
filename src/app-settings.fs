\ The settings of the standalone player: one text file for every run, written when a setting changes.
\ Include in GS after app-save.fs. docs/SETTINGS.md describes the file. Nothing of it stays in the heap,
\ because --resume replaces that: each look at the settings reads the file again.
BASE @ DECIMAL
ALSO GS DEFINITIONS
-4903 CONSTANT GS-SET-UNREADABLE
32768 CONSTANT GS-SET-MOST CREATE GS-SET-TEXT GS-SET-MOST ALLOT VARIABLE GS-SET-SIZE
CREATE GS-SET-PATHS 4096 ALLOT VARIABLE GS-SET-PATH-LENGTH \ the file, and the same name with another ending
VARIABLE GS-SET-BAD VARIABLE GS-SET-OUT \ BAD: keep the file that is there as settings.bad
CREATE GS-SET-BYTES 256 ALLOT
CREATE GS-SET-NEW-LINE 10 C, ALIGN
: GS-SET-HEAD S" APPLE2GS-SETTINGS 1" ;
: GS-SET-OPEN ( -- ) \ before the save is opened: both use the same text
 GS-APP-HOME-FOLDER S" settings.txt" GS-APP-PATH+ GS-APP-PATH DUP GS-SET-PATH-LENGTH !
 2DUP GS-SET-PATHS SWAP MOVE GS-SET-PATHS 2048 + SWAP MOVE FALSE GS-SET-BAD ! ;
: GS-SET-PATH ( -- address length ) GS-SET-PATHS GS-SET-PATH-LENGTH @ ;
: GS-SET-OTHER ( ending length -- address length ) \ settings.new or settings.bad
 GS-SET-PATHS 2045 + GS-SET-PATH-LENGTH @ + SWAP MOVE GS-SET-PATHS 2048 + GS-SET-PATH-LENGTH @ ;
: GS-SET-WARN ( -- ) S" 設定を読めないため、初期値を使います: " GS-APP-ERROR GS-SET-PATH TYPE CR ;
: GS-SET-DAMAGED ( -- ) GS-SET-BAD @ 0= IF GS-SET-WARN TRUE GS-SET-BAD ! THEN ;
: GS-SET-MATCH? { at address length -- flag }
 at length + GS-SET-SIZE @ > IF FALSE EXIT THEN GS-SET-TEXT at + length address length COMPARE 0= ;
: GS-SET-READ { | file -- } \ no file: an empty text
 0 GS-SET-SIZE ! GS-SET-PATH R/O BIN OPEN-FILE IF
  DROP GS-SET-PATH FILE-STATUS NIP 0= IF GS-SET-UNREADABLE THROW THEN EXIT THEN TO file
 GS-SET-TEXT GS-SET-MOST file READ-FILE file CLOSE-FILE DROP THROW GS-SET-SIZE !
 GS-SET-TEXT C@ 239 = GS-SET-SIZE @ 2 > AND IF -3 GS-SET-SIZE +! GS-SET-TEXT 3 + GS-SET-TEXT GS-SET-SIZE @ MOVE THEN \ the mark of UTF-8
 GS-SET-SIZE @ GS-SET-MOST = 0 GS-SET-HEAD GS-SET-MATCH? 0= OR IF 0 GS-SET-SIZE ! GS-SET-DAMAGED THEN ;
: GS-SET-LINE-END ( at -- at ) GS-SET-TEXT OVER + GS-SET-SIZE @ ROT TUCK - SWAP >R 10 GS-APP-UNTIL R> + ;
: GS-SET-FIND { address length | at -- at | -1 } \ behind the name of the setting
 BEGIN at GS-SET-SIZE @ < WHILE at address length GS-SET-MATCH? IF at length + EXIT THEN
  at GS-SET-LINE-END 1+ TO at REPEAT -1 ;
: GS-SET-HEX { address count | good -- good? } \ into BYTES
 TRUE TO good BASE @ HEX count 0 ?DO
  0 0 address I 2* + 2 >NUMBER NIP IF FALSE TO good THEN DROP GS-SET-BYTES I + C! LOOP BASE ! good ;
: GS-SET-GET-BODY { address length count | at -- found? } \ into BYTES
 GS-SET-READ address length GS-SET-FIND TO at at 0< IF FALSE EXIT THEN
 at GS-SET-LINE-END at - count 2* >= IF GS-SET-TEXT at + count GS-SET-HEX ELSE FALSE THEN
 DUP 0= IF GS-SET-DAMAGED THEN ;
: GS-SET-GET ( address length count -- found? ) ['] GS-SET-GET-BODY CATCH IF 2DROP DROP GS-SET-WARN FALSE THEN ;
: GS-SET-WRITE ( address length -- ) GS-SET-OUT @ WRITE-FILE THROW ;
: GS-SET-LINE ( address length -- ) GS-SET-WRITE GS-SET-NEW-LINE 1 GS-SET-WRITE ;
: GS-SET-LINES { address length from count | at end -- } \ the other lines as they are, then this one
 GS-SET-HEAD GS-SET-LINE
 BEGIN at GS-SET-SIZE @ < WHILE at GS-SET-LINE-END TO end
  at GS-SET-HEAD GS-SET-MATCH? at address length GS-SET-MATCH? OR 0= IF GS-SET-TEXT at + end at - GS-SET-LINE THEN
  end 1+ TO at REPEAT
 count IF address length GS-SET-WRITE
  BASE @ HEX count 0 DO from I + C@ 0 <# # # #> GS-SET-WRITE LOOP BASE ! THEN ;
: GS-SET-PUT { address length from count note size | error -- } \ COUNT 0 takes the setting out; an error changes nothing
 GS-SET-READ GS-SET-PATH 13 - GS-APP-NEW-FOLDER
 S" new" GS-SET-OTHER W/O BIN CREATE-FILE THROW GS-SET-OUT !
 address length from count ['] GS-SET-LINES CATCH TO error error IF 2DROP 2DROP DECIMAL THEN
 error 0= count AND IF S"  # " GS-SET-WRITE note size GS-SET-LINE THEN
 GS-SET-OUT @ CLOSE-FILE error OR THROW
 GS-SET-BAD @ IF GS-SET-PATH S" bad" GS-SET-OTHER RENAME-FILE THROW FALSE GS-SET-BAD ! THEN
 S" new" GS-SET-OTHER GS-SET-PATH RENAME-FILE THROW ;

\ The settings of the guest, which it keeps in the PRAM of its clock. It writes them byte by byte with a check
\ value at the end, so they are kept when nothing has changed for 60 pictures.
CREATE GS-SET-PRAM 256 ALLOT VARIABLE GS-SET-WAIT VARIABLE GS-SET-DIRTY
: GS-SET-PRAM-LINE S" PRAM " ;
: GS-SET-PRAM-LOAD ( -- ) \ after the clock is on; without a file the ROM fills in its own values
 GS-APP-PRAM GS-APP-GIVEN? IF 0 GS-APP-MEMORY @ ELSE GS-SET-PRAM-LINE 256 GS-SET-GET 0= IF EXIT THEN GS-SET-BYTES THEN
 GS-RTC-PRAM 256 MOVE ;
: GS-SET-PRAM-SEEN ( -- ) GS-RTC-PRAM GS-SET-PRAM 256 MOVE 60 GS-SET-WAIT ! ;
: GS-SET-PRAM-BEGIN ( -- ) GS-SET-PRAM-SEEN FALSE GS-SET-DIRTY ! ;
: GS-SET-PRAM-SAVE ( -- )
 GS-SET-DIRTY @ 0= IF EXIT THEN FALSE GS-SET-DIRTY !
 GS-APP-SAVING? 0= GS-APP-PRAM GS-APP-GIVEN? OR IF EXIT THEN
 GS-SET-PRAM-LINE GS-SET-PRAM 256 S" Control Panel" ['] GS-SET-PUT CATCH IF
  2DROP 2DROP 2DROP TRUE GS-SET-DIRTY ! 3600 GS-SET-WAIT ! S" 設定を保存できませんでした" GS-APP-ERROR CR THEN ;
: GS-SET-PRAM-CHANGED? ( -- flag )
 GS-RTC-PRAM 256 GS-SET-PRAM 256 COMPARE 0= IF FALSE EXIT THEN GS-SET-PRAM-SEEN TRUE DUP GS-SET-DIRTY ! ;
: GS-SET-TICK ( -- ) \ once for each picture
 GS-SET-PRAM-CHANGED? IF EXIT THEN GS-SET-DIRTY @ IF -1 GS-SET-WAIT +! GS-SET-WAIT @ 0= IF GS-SET-PRAM-SAVE THEN THEN ;
: GS-SET-END ( -- ) GS-SET-PRAM-CHANGED? DROP GS-SET-PRAM-SAVE ; \ whatever way the run ends
PREVIOUS DEFINITIONS
BASE !
