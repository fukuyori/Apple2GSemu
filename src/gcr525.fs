\ Apple II 16-sector 5.25-inch track image <-> bit cells; explicit opt-in.
\ Include after apple2gs.fs, in GS. No drive, flux or file here.
\ Layout and its evidence: docs/FLOPPY525.md.
[UNDEFINED] GS-GCR-ALPHABET [IF] INCLUDE src/gcr.fs [THEN]
ALSO GS DEFINITIONS BASE @ DECIMAL
-4980 CONSTANT GS-GCR525-BAD-ARGUMENT
35 CONSTANT GS-GCR525-TRACKS
16 CONSTANT GS-GCR525-SECTORS
4096 CONSTANT GS-GCR525-TRACK-BYTES
\ One turn at 300 rpm holds 50000 cells of 4 microseconds.
50000 CONSTANT GS-GCR525-CELLS
CREATE GS-GCR525-STAGE GS-GCR525-TRACK-BYTES ALLOT
CREATE GS-GCR525-CODE 343 ALLOT
CREATE GS-GCR525-HEADER 4 ALLOT
VARIABLE GS-GCR525-OUT
\ DOS 3.3 order: the sector number on the disk to the sector position in a .dsk track.
: GS-GCR525-LOGICAL ( physical -- logical ) DUP 15 <> IF 7 * 15 MOD THEN ;
: GS-GCR525-PUT-BITS { value width -- }
 width 0 ?DO value width 1- I - RSHIFT 1 AND GS-GCR525-OUT @ C! 1 GS-GCR525-OUT +! LOOP ;
\ A sync nibble is FF and two empty cells, so a reader falls into step with it.
: GS-GCR525-SYNC ( count -- ) 0 ?DO 1020 10 GS-GCR525-PUT-BITS LOOP ;
: GS-GCR525-PUT-44 ( byte -- ) GS-GCR-44-ENCODE SWAP 8 GS-GCR525-PUT-BITS 8 GS-GCR525-PUT-BITS ;
: GS-GCR525-BUILD-TRACK { source track volume destination -- } \ source is one track in .dsk order
 track 0< track 63 > OR volume 0< OR volume 255 > OR IF GS-GCR525-BAD-ARGUMENT THROW THEN
 destination GS-GCR525-OUT !
 16 0 DO
  16 GS-GCR525-SYNC $D5AA96 24 GS-GCR525-PUT-BITS
  volume GS-GCR525-PUT-44 track GS-GCR525-PUT-44 I GS-GCR525-PUT-44
  volume track XOR I XOR GS-GCR525-PUT-44 $DEAAEB 24 GS-GCR525-PUT-BITS
  6 GS-GCR525-SYNC $D5AAAD 24 GS-GCR525-PUT-BITS
  source I GS-GCR525-LOGICAL 256 * + GS-GCR525-CODE GS-GCR-ENCODE-62
  343 0 DO GS-GCR525-CODE I + C@ 8 GS-GCR525-PUT-BITS LOOP
  $DEAAEB 24 GS-GCR525-PUT-BITS
 LOOP 65535 16 GS-GCR525-PUT-BITS
 GS-GCR525-OUT @ destination - GS-GCR525-CELLS <> IF GS-GCR525-BAD-ARGUMENT THROW THEN ;
: GS-GCR525-READ-BITS { source cells position width | value -- value }
 width 0 ?DO value 1 LSHIFT source position I + cells MOD + C@ OR TO value LOOP value ;
\ The read latch waits for a 1, so empty cells before a nibble do not count. ProDOS leaves one
\ after the data mark: its first data byte comes 36 cycles after the mark, not 32.
: GS-GCR525-NIBBLE { source cells position -- value after }
 8 0 DO source position cells MOD + C@ IF LEAVE THEN 1 +TO position LOOP
 source cells position 8 GS-GCR525-READ-BITS position 8 + ;
: GS-GCR525-MARK? { source cells position last -- after found? } \ position follows D5
 source cells position GS-GCR525-NIBBLE TO position $AA <> IF 0 FALSE EXIT THEN
 source cells position GS-GCR525-NIBBLE TO position last = position SWAP ;
: GS-GCR525-READ-HEADER { source cells position | hi -- after valid? }
 4 0 DO
  source cells position GS-GCR525-NIBBLE TO position TO hi
  source cells position GS-GCR525-NIBBLE TO position
  hi SWAP GS-GCR-44-DECODE 0= IF DROP 0 FALSE UNLOOP EXIT THEN GS-GCR525-HEADER I + C!
 LOOP
 source cells position GS-GCR525-NIBBLE TO position $DE <> IF 0 FALSE EXIT THEN
 source cells position GS-GCR525-NIBBLE TO position $AA <> IF 0 FALSE EXIT THEN
 position 0 4 0 DO GS-GCR525-HEADER I + C@ XOR LOOP 0= ;
\ The data field belongs to this address field only if no other address field comes first.
: GS-GCR525-FIND-DATA { source cells position | shift -- after found? }
 cells 0 DO
  shift 1 LSHIFT source position I + cells MOD + C@ OR 255 AND TO shift
  shift $D5 = IF
   source cells position I + 1+ $96 GS-GCR525-MARK? NIP IF 0 FALSE UNLOOP EXIT THEN
   source cells position I + 1+ $AD GS-GCR525-MARK? IF TRUE UNLOOP EXIT THEN DROP THEN
 LOOP 0 FALSE ;
: GS-GCR525-READ-SECTOR { source cells start track destination | position -- sector valid? }
 source cells start GS-GCR525-READ-HEADER 0= IF DROP 0 FALSE EXIT THEN TO position
 GS-GCR525-HEADER 1+ C@ track <> GS-GCR525-HEADER 2 + C@ 15 > OR IF 0 FALSE EXIT THEN
 source cells position GS-GCR525-FIND-DATA 0= IF DROP 0 FALSE EXIT THEN TO position
 343 0 DO source cells position GS-GCR525-NIBBLE TO position GS-GCR525-CODE I + C! LOOP
 source cells position GS-GCR525-NIBBLE TO position $DE <> IF 0 FALSE EXIT THEN
 source cells position GS-GCR525-NIBBLE TO position $AA <> IF 0 FALSE EXIT THEN
 position start 24 - - cells > IF 0 FALSE EXIT THEN
 GS-GCR525-HEADER 2 + C@ GS-GCR525-CODE destination GS-GCR-DECODE-62 ;
CREATE GS-GCR525-SECTOR 256 ALLOT
: GS-GCR525-SAME? { left right -- flag }
 256 0 DO left I + C@ right I + C@ <> IF FALSE UNLOOP EXIT THEN LOOP TRUE ;
\ Damaged fields are skipped. Every sector must be found; two copies must agree.
: GS-GCR525-DECODE-TRACK { source cells track destination | shift found sector place after -- valid? }
 cells 24 < IF FALSE EXIT THEN
 7 0 DO shift 1 LSHIFT source cells 7 - I + + C@ OR TO shift LOOP
 cells 0 DO
  shift 1 LSHIFT source I + C@ OR 255 AND TO shift
  shift $D5 = IF source cells I 1+ $96 GS-GCR525-MARK? ELSE 0 FALSE THEN SWAP TO after IF
   source cells after track GS-GCR525-SECTOR GS-GCR525-READ-SECTOR IF
    TO sector sector GS-GCR525-LOGICAL 256 * GS-GCR525-STAGE + TO place
    found sector RSHIFT 1 AND IF
     GS-GCR525-SECTOR place GS-GCR525-SAME? 0= IF FALSE UNLOOP EXIT THEN
    ELSE GS-GCR525-SECTOR place 256 MOVE 1 sector LSHIFT found OR TO found THEN
   ELSE DROP THEN
  THEN
 LOOP
 found 65535 <> IF FALSE EXIT THEN
 GS-GCR525-STAGE destination GS-GCR525-TRACK-BYTES MOVE TRUE ;
BASE ! PREVIOUS DEFINITIONS
