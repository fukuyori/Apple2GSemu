\ The running machine in one file, for the standalone player. docs/APP.md describes it.
\ Addresses and execution tokens are the same in every run of one executable, so memory is kept as it is:
\ the data from GS-STATE-LOW to GS-STATE-HIGH, which the build defines around the emulator, and the heap,
\ which holds the disks, without the part of the window and the sound. Stop the sound first. The file holds the ROMs: never pass it on.
\ Include in GS after app-files.fs.
BASE @ DECIMAL
ALSO EXTENSION ALSO GS DEFINITIONS
UTIME DROP CONSTANT GS-STATE-BUILD \ another executable has other addresses
HERE UNUSED + CONSTANT GS-STATE-HEAP \ where Sigma's heap begins
$3154415453534700 CONSTANT GS-STATE-MARK
67108864 CONSTANT GS-STATE-LARGE \ larger than any hole in the heap
\ mark, build, number of the save, bytes of the heap, CRC of all that and of the memory
5 CELLS CONSTANT GS-STATE-HEAD-BYTES CREATE GS-STATE-HEAD GS-STATE-HEAD-BYTES ALLOT
VARIABLE GS-STATE-FILE VARIABLE GS-STATE-CRC
: GS-STATE-HEAP-BYTES ( -- address ) GS-STATE-HEAD 3 CELLS + ;
: GS-STATE-CRC+ ( address size -- ) GS-STATE-CRC @ -ROT CRC32 GS-STATE-CRC ! ;
: GS-STATE-CRC-START ( -- ) 0 GS-STATE-CRC ! GS-STATE-HEAD 4 CELLS GS-STATE-CRC+ ;
: GS-STATE-EACH { xt -- } \ xt ( address size -- )
 GS-STATE-LOW GS-PN-HOST-LOW OVER - xt EXECUTE GS-PN-HOST-HIGH GS-STATE-HIGH OVER - xt EXECUTE GS-STATE-HEAP GS-STATE-HEAP-BYTES @ xt EXECUTE ;
: GS-STATE-WRITE ( address size -- ) GS-STATE-FILE @ WRITE-FILE THROW ;
: GS-STATE-READ ( address size -- ) TUCK GS-STATE-FILE @ READ-FILE THROW <> THROW ;
: GS-STATE-SAVE-BODY { number -- }
 GS-STATE-MARK GS-STATE-HEAD ! GS-STATE-BUILD GS-STATE-HEAD CELL+ ! number GS-STATE-HEAD 2 CELLS + !
 \ A block has 16 bytes in front. One that fits in no hole begins where the used heap ends.
 GS-STATE-LARGE ALLOCATE THROW DUP FREE THROW 16 - GS-STATE-HEAP - GS-STATE-HEAP-BYTES !
 GS-STATE-CRC-START ['] GS-STATE-CRC+ GS-STATE-EACH GS-STATE-CRC @ GS-STATE-HEAD 4 CELLS + !
 GS-STATE-HEAD GS-STATE-HEAD-BYTES GS-STATE-WRITE ['] GS-STATE-WRITE GS-STATE-EACH ;
: GS-STATE-SAVE { number address length | error -- }
 address length W/O BIN CREATE-FILE THROW GS-STATE-FILE !
 number ['] GS-STATE-SAVE-BODY CATCH TO error error IF DROP THEN
 GS-STATE-FILE @ CLOSE-FILE error IF DROP error THEN THROW ;

0 CONSTANT GS-STATE-GOOD 1 CONSTANT GS-STATE-NONE 2 CONSTANT GS-STATE-FOREIGN 3 CONSTANT GS-STATE-DAMAGED
: GS-STATE-CHECK { number | size memory -- result } \ changes nothing of the machine
 GS-STATE-HEAD GS-STATE-HEAD-BYTES GS-STATE-FILE @ READ-FILE THROW GS-STATE-HEAD-BYTES <>
 GS-STATE-HEAD @ GS-STATE-MARK <> OR IF GS-STATE-DAMAGED EXIT THEN
 GS-STATE-HEAD CELL+ @ GS-STATE-BUILD <> IF GS-STATE-FOREIGN EXIT THEN
 GS-STATE-HEAD 2 CELLS + @ number <> IF GS-STATE-NONE EXIT THEN
 GS-STATE-FILE @ FILE-SIZE THROW DROP GS-STATE-HEAD-BYTES - TO size
 size GS-STATE-HIGH GS-PN-HOST-HIGH - GS-PN-HOST-LOW + GS-STATE-LOW - GS-STATE-HEAP-BYTES @ + <> IF GS-STATE-DAMAGED EXIT THEN
 size ALLOCATE THROW TO memory memory size GS-STATE-READ
 GS-STATE-CRC-START memory size GS-STATE-CRC+ memory FREE THROW
 GS-STATE-CRC @ GS-STATE-HEAD 4 CELLS + @ = IF GS-STATE-GOOD ELSE GS-STATE-DAMAGED THEN ;
: GS-STATE-REPLACE { | end top -- }
 \ Extend the used heap over the saved one, read both parts, and make the rest one free block.
 GS-STATE-HEAP-BYTES @ GS-STATE-LARGE MAX DUP ALLOCATE THROW + TO end
 GS-STATE-HEAD-BYTES 0 GS-STATE-FILE @ REPOSITION-FILE THROW ['] GS-STATE-READ GS-STATE-EACH
 GS-STATE-HEAP GS-STATE-HEAP-BYTES @ + TO top end top - 16 - top ! 0 top CELL+ !
 1 ALLOCATE THROW FREE THROW ;
: GS-STATE-LOAD { number address length | result -- result } \ an error after the check leaves no usable machine
 address length R/O BIN OPEN-FILE IF DROP GS-STATE-NONE EXIT THEN GS-STATE-FILE !
 number ['] GS-STATE-CHECK CATCH IF DROP GS-STATE-DAMAGED THEN TO result result GS-STATE-GOOD = IF GS-STATE-REPLACE THEN
 GS-STATE-FILE @ CLOSE-FILE THROW result ;
PREVIOUS PREVIOUS DEFINITIONS
BASE !
