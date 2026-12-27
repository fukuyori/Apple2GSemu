\ What the standalone player keeps between runs: the settings and every disk, as ordinary files.
\ Include in GS after state.fs. docs/APP.md describes the folder.
BASE @ DECIMAL
ALSO EXTENSION ALSO GS DEFINITIONS
4 CONSTANT GS-APP-ROLES \ 0 settings, 1 hard disk, 2 3.5-inch, 3 5.25-inch
CREATE GS-APP-ROLE-OPTIONS GS-APP-PRAM , GS-APP-DISK , GS-APP-FLOPPY35 , GS-APP-FLOPPY525 ,
CREATE GS-APP-MEMORIES GS-APP-ROLES CELLS ALLOT \ the bytes to start with
: GS-APP-ROLE-OPTION ( role -- option ) CELLS GS-APP-ROLE-OPTIONS + @ ;
: GS-APP-MEMORY ( role -- address ) CELLS GS-APP-MEMORIES + ;
: GS-APP-ROLE-FILE ( role -- address length )
 CASE 0 OF S" pram.bin" ENDOF 1 OF S" disk.2mg" ENDOF 2 OF S" floppy35.2mg" ENDOF S" floppy525.dsk" ROT ENDCASE ;
\ The record of one save: mark, sequence, (size, CRC) of the four inputs, the same of the four saved
\ files, CRC of all that. A role that is not used has 0 0.
19 CELLS CONSTANT GS-APP-RECORD-BYTES $3153534732504100 CONSTANT GS-APP-MARK
CREATE GS-APP-RECORD GS-APP-RECORD-BYTES ALLOT CREATE GS-APP-FOUND GS-APP-RECORD-BYTES 1+ ALLOT ALIGN
: GS-APP-INPUT ( role record -- address ) SWAP 2* 2 + CELLS + ;
: GS-APP-SAVED ( role record -- address ) SWAP 2* 10 + CELLS + ;
: GS-APP-NOTE { memory size at -- } size at ! 0 memory size CRC32 at CELL+ ! ;
: GS-APP-RECORD-CRC ( record -- crc ) 0 SWAP 18 CELLS CRC32 ;
: GS-APP-READ-ROLE { role | option -- memory size }
 role GS-APP-ROLE-OPTION TO option
 role CASE 0 OF 256 256 option GS-APP-READ ENDOF 3 OF
  \ A ProDOS-order image has the same size: only the name tells.
  option GS-APP-VALUE S" .dsk" GS-APP-ENDS? option GS-APP-VALUE S" .do" GS-APP-ENDS? OR 0= IF
   option S" 5.25インチは.dskと.doだけを使えます" GS-APP-FAIL THEN
  143360 143360 option GS-APP-READ ENDOF option GS-APP-IMAGE ROT ENDCASE ;
: GS-APP-BLANK-PRAM ( -- memory size ) \ without --pram: the same as a file of zeros, with the same save
 256 GS-APP-PRAM GS-APP-ALLOCATE DUP 256 ERASE 256 ;
: GS-APP-READ-INPUTS ( -- )
 GS-APP-RECORD GS-APP-RECORD-BYTES ERASE
 GS-APP-ROLES 0 DO I GS-APP-ROLE-OPTION GS-APP-GIVEN? DUP I 0= OR IF
  IF I GS-APP-READ-ROLE ELSE GS-APP-BLANK-PRAM THEN OVER I GS-APP-MEMORY ! I GS-APP-RECORD GS-APP-INPUT GS-APP-NOTE ELSE DROP THEN LOOP ;

CREATE GS-APP-PATH-TEXT 2048 ALLOT VARIABLE GS-APP-PATH-LENGTH VARIABLE GS-APP-FOLDER-LENGTH
CREATE GS-APP-PATH-2 2048 ALLOT
VARIABLE GS-APP-SLOT VARIABLE GS-APP-LOCK \ slot 1 or 2 of the save in use, 0 for none
: GS-APP-STOP ( address length -- ) GS-APP-ERROR CR GS-APP-FAILED THROW ;
: GS-APP-PATH+ { address length -- }
 GS-APP-PATH-LENGTH @ length + 2048 > IF S" 保存先の名前が長すぎます" GS-APP-STOP THEN
 address GS-APP-PATH-TEXT GS-APP-PATH-LENGTH @ + length MOVE length GS-APP-PATH-LENGTH +! ;
: GS-APP-PATH ( -- address length ) GS-APP-PATH-TEXT GS-APP-PATH-LENGTH @ ;
: GS-APP-FOLDER ( -- address length ) GS-APP-FOLDER-LENGTH @ GS-APP-PATH-LENGTH ! GS-APP-PATH ;
: GS-APP-SLOT-FOLDER ( slot -- address length ) GS-APP-FOLDER 2DROP S" /" GS-APP-PATH+ 0 <# #S #> GS-APP-PATH+ GS-APP-PATH ;
: GS-APP-SLOT-FILE ( address length slot -- address length ) GS-APP-SLOT-FOLDER 2DROP S" /" GS-APP-PATH+ GS-APP-PATH+ GS-APP-PATH ;
: GS-APP-NEW-FOLDER { address length -- } \ or one that is there
 address length 448 MKDIR-PARENTS DUP 0= SWAP -529 = OR 0= IF \ -529: EEXIST
  S" 保存先のフォルダーを作れません: " GS-APP-ERROR address length TYPE CR GS-APP-FAILED THROW THEN ;
: GS-APP-FIND-FOLDER ( -- ) \ one folder for each set of inputs, whatever their names are
 0 GS-APP-PATH-LENGTH !
 GS-APP-STATE-DIR GS-APP-GIVEN? IF GS-APP-STATE-DIR GS-APP-VALUE GS-APP-PATH+ ELSE
  S" LOCALAPPDATA" GETENV DUP 0= IF 2DROP S" HOME" GETENV THEN DUP 0= IF S" 保存先を決められません。--state-dirで指定してください" GS-APP-STOP THEN
  GS-APP-PATH+ S" /Apple2gs" GS-APP-PATH+ THEN
 S" /" GS-APP-PATH+ 0 0 GS-APP-RECORD GS-APP-INPUT 8 CELLS CRC32
 BASE @ >R HEX 0 <# # # # # # # # # #> R> BASE ! GS-APP-PATH+
 GS-APP-PATH-LENGTH @ GS-APP-FOLDER-LENGTH ! GS-APP-PATH GS-APP-NEW-FOLDER ;
: GS-APP-LOCK-PATH ( -- address length ) GS-APP-FOLDER 2DROP S" /lock" GS-APP-PATH+ GS-APP-PATH ;
CREATE GS-APP-LOCK-IDS 4 CELLS ALLOT \ two cells that name this run, then the two in the file
\ Two runs can start in the same microsecond, and Sigma tells nothing that differs between them. The moments
\ of many clock readings do: they shift with everything the processor does in between. About 0.3 ms.
: GS-APP-RUN-NUMBER ( -- n ) 0 4000 0 DO NTIME DROP XOR 6364136223846793005 * DUP 29 RSHIFT XOR LOOP ;
: GS-APP-LOCK-OWN ( -- address length ) \ a file of this run only: the time and its number
 GS-APP-LOCK-PATH 2DROP S" -" GS-APP-PATH+ BASE @ >R HEX GS-APP-LOCK-IDS 2@ <# #S #> R> BASE ! GS-APP-PATH+ GS-APP-PATH ;
: GS-APP-LOCK-STOP ( address length -- ) GS-APP-LOCK-OWN DELETE-FILE DROP GS-APP-STOP ;
: GS-APP-IN-USE S" このディスクの組合せは、別のapple2gsで使用中です" GS-APP-LOCK-STOP ;
\ The lock is a file held open. Windows puts no other file in the place of an open one, so a lock that can
\ be replaced was left behind. Each run renames a file of its own to it; of several at the same moment
\ the last one finds its own numbers there. No step depends on how long another takes.
: GS-APP-TAKE-LOCK { | file length -- }
 UTIME DROP GS-APP-RUN-NUMBER GS-APP-LOCK-IDS 2! GS-APP-LOCK-IDS 2 CELLS + 2 CELLS ERASE
 GS-APP-LOCK-OWN W/O BIN CREATE-FILE IF DROP S" 保存先に書き込めません" GS-APP-LOCK-STOP THEN TO file
 GS-APP-LOCK-IDS 2 CELLS file WRITE-FILE file CLOSE-FILE OR IF S" 保存先に書き込めません" GS-APP-LOCK-STOP THEN
 GS-APP-LOCK-OWN TO length GS-APP-PATH-2 length MOVE
 GS-APP-PATH-2 length GS-APP-LOCK-PATH RENAME-FILE IF GS-APP-IN-USE THEN
 GS-APP-LOCK-PATH R/O BIN OPEN-FILE IF DROP GS-APP-IN-USE THEN TO file
 GS-APP-LOCK-IDS 2 CELLS + 2 CELLS file READ-FILE 2DROP
 GS-APP-LOCK-IDS 2 CELLS 2DUP + OVER COMPARE IF file CLOSE-FILE DROP GS-APP-IN-USE THEN file GS-APP-LOCK ! ;
: GS-APP-GIVE-LOCK ( -- ) GS-APP-LOCK @ ?DUP IF CLOSE-FILE DROP 0 GS-APP-LOCK ! GS-APP-LOCK-PATH DELETE-FILE DROP THEN ;

: GS-APP-DAMAGED { slot -- }
 S" 保存データを読めません: " GS-APP-ERROR slot GS-APP-SLOT-FOLDER TYPE CR
 ." このフォルダーを別の場所へ移すと、もう一方の保存から始めます。" CR
 ." もう一方がなければ、指定したファイルの最初の状態から始めます。" CR GS-APP-FAILED THROW ;
: GS-APP-SLURP { address length size | file memory got -- memory | 0 } \ a file of exactly this size
 address length R/O BIN OPEN-FILE IF DROP 0 EXIT THEN TO file
 size 1+ ALLOCATE IF DROP file CLOSE-FILE DROP 0 EXIT THEN TO memory
 memory size 1+ file READ-FILE 0= SWAP size = AND TO got file CLOSE-FILE DROP
 got IF memory ELSE memory FREE DROP 0 THEN ;
: GS-APP-FIND-RECORD { slot | memory -- sequence } \ into FOUND; 0 without a save in this slot
 S" save.dat" slot GS-APP-SLOT-FILE FILE-STATUS NIP IF 0 EXIT THEN
 GS-APP-PATH GS-APP-RECORD-BYTES GS-APP-SLURP TO memory memory 0= IF slot GS-APP-DAMAGED THEN
 memory GS-APP-FOUND GS-APP-RECORD-BYTES MOVE memory FREE DROP
 GS-APP-FOUND @ GS-APP-MARK <> GS-APP-FOUND 18 CELLS + @ GS-APP-FOUND GS-APP-RECORD-CRC <> OR
 0 GS-APP-FOUND GS-APP-INPUT 8 CELLS 0 GS-APP-RECORD GS-APP-INPUT 8 CELLS COMPARE OR IF slot GS-APP-DAMAGED THEN
 GS-APP-FOUND CELL+ @ ;
: GS-APP-RESTORE-ROLE { role | at memory -- }
 role GS-APP-FOUND GS-APP-SAVED TO at at @ 0= IF EXIT THEN
 role GS-APP-ROLE-FILE GS-APP-SLOT @ GS-APP-SLOT-FILE at @ GS-APP-SLURP TO memory
 memory 0= IF GS-APP-SLOT @ GS-APP-DAMAGED THEN
 0 memory at @ CRC32 at CELL+ @ <> IF GS-APP-SLOT @ GS-APP-DAMAGED THEN
 role GS-APP-MEMORY @ FREE DROP memory role GS-APP-MEMORY ! ;
: GS-APP-RESTORE { | first second -- } \ the newer of the two saves, if there is one
 1 GS-APP-FIND-RECORD TO first 2 GS-APP-FIND-RECORD TO second
 first second MAX GS-APP-RECORD CELL+ ! first second OR 0= IF 0 GS-APP-SLOT ! EXIT THEN
 first second > IF 1 ELSE 2 THEN DUP GS-APP-SLOT ! GS-APP-FIND-RECORD DROP
 GS-APP-ROLES 0 DO I GS-APP-RESTORE-ROLE LOOP ;
: GS-APP-SAVING? ( -- flag ) GS-APP-NO-SAVE GS-APP-GIVEN? 0= ;
: GS-APP-OPEN-SAVE ( -- ) GS-APP-SAVING? IF GS-APP-FIND-FOLDER GS-APP-TAKE-LOCK GS-APP-RESTORE THEN ;

: GS-APP-STORE-ROLE { role slot | file memory size -- }
 role GS-APP-RECORD GS-APP-INPUT @ TO size size 0= IF EXIT THEN
 role GS-APP-ROLE-FILE slot GS-APP-SLOT-FILE W/O BIN CREATE-FILE THROW TO file
 role 0= IF GS-RTC-PRAM 256 file WRITE-FILE THROW THEN
 role 1 = IF file GS-MEDIA-EXPORT-TO IF GS-MEDIA-HOST-IO THROW THEN THEN
 file CLOSE-FILE THROW
 role 2 = IF GS-APP-PATH GS-PF35-SAVE THEN role 3 = IF GS-APP-PATH GS-PF525-SAVE THEN
 GS-APP-PATH size GS-APP-SLURP TO memory memory 0= IF GS-MEDIA-HOST-IO THROW THEN
 memory size role GS-APP-RECORD GS-APP-SAVED GS-APP-NOTE memory FREE DROP ;
: GS-APP-STATE-PATH ( slot -- address length ) >R S" state.bin" R> GS-APP-SLOT-FILE ;
\ Before the disks, because writing them ends a disk write that the guest has not finished. Its number is
\ that of the record to come, so without that record it is never used. The disks matter more: go on after an error.
: GS-APP-STORE-STATE { slot -- }
 GS-APP-RECORD CELL+ @ 1+ slot GS-APP-STATE-PATH ['] GS-STATE-SAVE CATCH IF 2DROP DROP
  slot GS-APP-STATE-PATH DELETE-FILE DROP S" 続きから始めるための状態は保存できませんでした" GS-APP-ERROR CR THEN ;
: GS-APP-STORE { | slot file -- } \ into the slot that is not in use; its record comes last
 GS-PLAYER-DRAIN-STORAGE GS-RTC-SYNC
 GS-APP-SLOT @ 1 = IF 2 ELSE 1 THEN TO slot slot GS-APP-SLOT-FOLDER GS-APP-NEW-FOLDER
 S" save.dat" slot GS-APP-SLOT-FILE 2DUP DELETE-FILE DROP FILE-STATUS NIP 0= IF GS-MEDIA-HOST-IO THROW THEN
 slot GS-APP-STORE-STATE GS-APP-ROLES 0 DO I slot GS-APP-STORE-ROLE LOOP
 GS-APP-MARK GS-APP-RECORD ! 1 GS-APP-RECORD CELL+ +! GS-APP-RECORD GS-APP-RECORD-CRC GS-APP-RECORD 18 CELLS + !
 S" save.new" slot GS-APP-SLOT-FILE DUP >R GS-APP-PATH-2 SWAP MOVE GS-APP-PATH-2 R@ W/O BIN CREATE-FILE THROW TO file
 GS-APP-RECORD GS-APP-RECORD-BYTES file WRITE-FILE THROW file CLOSE-FILE THROW
 GS-APP-PATH-2 R> S" save.dat" slot GS-APP-SLOT-FILE RENAME-FILE THROW slot GS-APP-SLOT !
 3 slot - GS-APP-STATE-PATH DELETE-FILE DROP ; \ only the newest state can be used, and it is large
: GS-APP-CONTINUE ( -- ) \ the machine as it was at the save in use; call it after the power-on
 GS-APP-SLOT @ IF GS-APP-RECORD CELL+ @ GS-APP-SLOT @ GS-APP-STATE-PATH GS-STATE-LOAD ELSE GS-STATE-NONE THEN
 CASE GS-STATE-GOOD OF GS-PLAYER-RESET EXIT ENDOF
  GS-STATE-FOREIGN OF S" 保存した状態は、別の版のapple2gsのものです" GS-APP-ERROR ENDOF
  GS-STATE-DAMAGED OF S" 保存した状態が壊れています" GS-APP-ERROR ENDOF
  S" 続きから始めるための状態がありません" GS-APP-ERROR ENDCASE CR
 ." --resumeを付けなければ、保存したディスクから起動します。" CR GS-APP-FAILED THROW ;
: GS-APP-CLOSE-SAVE { | error -- failed? } \ after a run that ended as the user wanted
 GS-APP-SAVING? 0= IF FALSE EXIT THEN
 ['] GS-APP-STORE CATCH TO error error GS-APP-FAILED = IF TRUE EXIT THEN
 error IF S" 保存できませんでした。前回の保存は残っています。番号 " GS-APP-ERROR error . CR TRUE EXIT THEN
 ." 保存しました: " GS-APP-SLOT @ GS-APP-SLOT-FOLDER TYPE CR FALSE ;
PREVIOUS PREVIOUS DEFINITIONS
BASE !
