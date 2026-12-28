\ Apple 800K GCR: 12 tag bytes + 512 data bytes, explicit opt-in.
\ Independent implementation against pinned MAME; see GCR35_REFERENCE.md.
ALSO GS DEFINITIONS BASE @ DECIMAL
[UNDEFINED] GS-GCR-ALPHABET [IF] INCLUDE src/gcr.fs [THEN]
-4940 CONSTANT GS-GCR35-BAD-ARGUMENT
524 CONSTANT GS-GCR35-SECTOR-BYTES
703 CONSTANT GS-GCR35-CODE-BYTES
100000 CONSTANT GS-GCR35-MAX-CELLS
CREATE GS-GCR35-SOURCE 524 ALLOT
CREATE GS-GCR35-DECODED 524 ALLOT
CREATE GS-GCR35-TRIPLE 4 ALLOT
CREATE GS-GCR35-HEADER 5 ALLOT
CREATE GS-GCR35-HEADER-VALUES 5 ALLOT
CREATE GS-GCR35-CODE 703 ALLOT
CREATE GS-GCR35-TRACK-STAGE 524 12 * ALLOT
: GS-GCR35-ROTATE ( byte -- byte ) DUP 1 LSHIFT 255 AND SWAP 7 RSHIFT OR ;
: GS-GCR35-PACK3 { a b c destination -- }
 a 6 RSHIFT 16 * b 6 RSHIFT 4 * OR c 6 RSHIFT OR
 GS-GCR-ALPHABET + C@ destination C!
 GS-GCR-ALPHABET a 63 AND + C@ destination 1+ C!
 GS-GCR-ALPHABET b 63 AND + C@ destination 2 + C!
 GS-GCR-ALPHABET c 63 AND + C@ destination 3 + C! ;
: GS-GCR35-UNPACK3 { source count | prefix a b c -- a b c valid? }
 GS-GCR-INVERSE source C@ + C@ TO prefix
 GS-GCR-INVERSE source 1+ C@ + C@ TO a
 GS-GCR-INVERSE source 2 + C@ + C@ TO b
 count 4 = IF GS-GCR-INVERSE source 3 + C@ + C@ ELSE 0 THEN TO c
 prefix 255 = a 255 = OR b 255 = OR c 255 = OR IF 0 0 0 FALSE EXIT THEN
 prefix 4 RSHIFT 64 * a OR prefix 2 RSHIFT 3 AND 64 * b OR
 prefix 3 AND 64 * c OR TRUE ;
: GS-GCR35-ENCODE { source destination | ca cb cc a b c suma sumb count -- }
 source GS-GCR35-SOURCE 524 MOVE
 0 TO ca 0 TO cb 0 TO cc
 175 0 DO
  GS-GCR35-SOURCE I 3 * + C@ TO a GS-GCR35-SOURCE I 3 * 1+ + C@ TO b
  I 174 < IF GS-GCR35-SOURCE I 3 * 2 + + C@ ELSE 0 THEN TO c
  cc GS-GCR35-ROTATE TO cc
  ca a + cc 1 AND + TO suma suma 255 AND TO ca a cc XOR TO a
  cb b + suma 8 RSHIFT + TO sumb sumb 255 AND TO cb b ca XOR TO b
  I 174 < IF cc c + sumb 8 RSHIFT + 255 AND TO cc THEN
  c cb XOR TO c a b c GS-GCR35-TRIPLE GS-GCR35-PACK3
  I 174 < IF 4 ELSE 3 THEN TO count
  GS-GCR35-TRIPLE destination I 4 * + count MOVE
 LOOP ca cb cc destination 699 + GS-GCR35-PACK3 ;
: GS-GCR35-DECODE { source destination | ca cb cc a b c suma sumb count -- valid? }
 0 TO ca 0 TO cb 0 TO cc
 175 0 DO
  I 174 < IF 4 ELSE 3 THEN TO count
  source I 4 * + count GS-GCR35-UNPACK3 0= IF 2DROP DROP FALSE UNLOOP EXIT THEN
  TO c TO b TO a cc GS-GCR35-ROTATE TO cc a cc XOR TO a
  ca a + cc 1 AND + TO suma suma 255 AND TO ca b ca XOR TO b
  cb b + suma 8 RSHIFT + TO sumb sumb 255 AND TO cb c cb XOR TO c
  a GS-GCR35-DECODED I 3 * + C! b GS-GCR35-DECODED I 3 * 1+ + C!
  I 174 < IF
   cc c + sumb 8 RSHIFT + 255 AND TO cc c GS-GCR35-DECODED I 3 * 2 + + C!
  THEN
 LOOP
 source 699 + 4 GS-GCR35-UNPACK3 0= IF 2DROP DROP FALSE EXIT THEN
 TO c TO b TO a a ca <> b cb <> OR c cc <> OR IF FALSE EXIT THEN
 GS-GCR35-DECODED destination 524 MOVE TRUE ;
: GS-GCR35-SECTORS ( track -- sectors )
 DUP 0< OVER 80 >= OR IF DROP GS-GCR35-BAD-ARGUMENT THROW THEN 16 / 12 SWAP - ;
: GS-GCR35-BLOCK { track head sector | zone sectors before -- block }
 track GS-GCR35-SECTORS TO sectors
 head 0< head 1 > OR sector 0< OR sector sectors >= OR IF GS-GCR35-BAD-ARGUMENT THROW THEN
 track 16 / TO zone
 zone 12 * zone zone 1- * 2 / - 16 * track 16 MOD sectors * + TO before
 before 2 * head sectors * + sector + ;
\ The order of the sectors on a new track: 2:1, as in the pinned MAME, or 3:1 for loaders that miss the next
\ sector of a 2:1 track and wait a whole turn for it. One row of 12 for each speed zone.
VARIABLE GS-GCR35-3TO1 FALSE GS-GCR35-3TO1 !
CREATE GS-GCR35-3TO1-ORDER
 0 C, 4 C, 8 C, 1 C, 5 C, 9 C, 2 C, 6 C, 10 C, 3 C, 7 C, 11 C,
 0 C, 4 C, 8 C, 1 C, 5 C, 9 C, 2 C, 6 C, 10 C, 3 C, 7 C, 0 C,
 0 C, 7 C, 4 C, 1 C, 8 C, 5 C, 2 C, 9 C, 6 C, 3 C, 0 C, 0 C,
 0 C, 3 C, 6 C, 1 C, 4 C, 7 C, 2 C, 5 C, 8 C, 0 C, 0 C, 0 C,
 0 C, 3 C, 6 C, 1 C, 4 C, 7 C, 2 C, 5 C, 0 C, 0 C, 0 C, 0 C,
: GS-GCR35-PHYSICAL-SECTOR { slot track | sectors -- sector }
 track GS-GCR35-SECTORS TO sectors
 slot 0< slot sectors >= OR IF GS-GCR35-BAD-ARGUMENT THROW THEN
 GS-GCR35-3TO1 @ IF 12 sectors - 12 * slot + GS-GCR35-3TO1-ORDER + C@ EXIT THEN
 slot 2 / slot 1 AND IF sectors 1+ 2 / + THEN ;
: GS-GCR35-CELLS ( track -- cells )
 DUP GS-GCR35-SECTORS DROP 16 / CASE
  0 OF 394 ENDOF 1 OF 429 ENDOF 2 OF 472 ENDOF 3 OF 525 ENDOF 4 OF 590 ENDOF
 ENDCASE 30318342 SWAP / ;
: GS-GCR35-DATA-BIT { slot track -- bit }
 slot track GS-GCR35-PHYSICAL-SECTOR DROP
 track GS-GCR35-CELLS track GS-GCR35-SECTORS 6208 * - slot 6208 * + 552 + ;
: GS-GCR35-HEADER-BIT ( slot track -- bit ) GS-GCR35-DATA-BIT 168 - ;
: GS-GCR35-ENCODE-HEADER { track head sector info destination | side -- }
 track head sector GS-GCR35-BLOCK DROP
 info 0< info 63 > OR IF GS-GCR35-BAD-ARGUMENT THROW THEN
 track 6 RSHIFT head 32 * OR TO side
 GS-GCR-ALPHABET track 63 AND + C@ destination C!
 GS-GCR-ALPHABET sector + C@ destination 1+ C!
 GS-GCR-ALPHABET side + C@ destination 2 + C!
 GS-GCR-ALPHABET info + C@ destination 3 + C!
 GS-GCR-ALPHABET track sector XOR side XOR info XOR 63 AND + C@ destination 4 + C! ;
: GS-GCR35-NO-HEADER ( -- track head sector info valid? ) 0 0 0 0 FALSE ;
: GS-GCR35-DECODE-HEADER { source | value track side sector info -- track head sector info valid? }
 5 0 DO GS-GCR-INVERSE source I + C@ + C@ TO value
  value 255 = IF GS-GCR35-NO-HEADER UNLOOP EXIT THEN
  value GS-GCR35-HEADER-VALUES I + C!
 LOOP
 GS-GCR35-HEADER-VALUES 2 + C@ TO side
 GS-GCR35-HEADER-VALUES C@ side 1 AND 64 * OR TO track
 GS-GCR35-HEADER-VALUES 1+ C@ TO sector GS-GCR35-HEADER-VALUES 3 + C@ TO info
 side 30 AND track 80 >= OR IF GS-GCR35-NO-HEADER EXIT THEN
 sector track GS-GCR35-SECTORS >= IF GS-GCR35-NO-HEADER EXIT THEN
 track sector XOR side XOR info XOR 63 AND GS-GCR35-HEADER-VALUES 4 + C@ <> IF
  GS-GCR35-NO-HEADER EXIT
 THEN track side 5 RSHIFT 1 AND sector info TRUE ;
VARIABLE GS-GCR35-BUILD-DESTINATION VARIABLE GS-GCR35-BUILD-POSITION
: GS-GCR35-PUT-BITS { value width -- }
 width 0 ?DO value width 1- I - RSHIFT 1 AND
  GS-GCR35-BUILD-DESTINATION @ GS-GCR35-BUILD-POSITION @ + C!
  1 GS-GCR35-BUILD-POSITION +!
 LOOP ;
: GS-GCR35-SYNC48 ( -- ) $FF3FCF 24 GS-GCR35-PUT-BITS $F3FCFF 24 GS-GCR35-PUT-BITS ;
: GS-GCR35-BUILD-TRACK { source track head destination | cells sectors pregap prefix sector -- cells }
 track head 0 GS-GCR35-BLOCK DROP
 track GS-GCR35-CELLS TO cells track GS-GCR35-SECTORS TO sectors
 source GS-GCR35-TRACK-STAGE sectors 524 * MOVE
 destination GS-GCR35-BUILD-DESTINATION ! 0 GS-GCR35-BUILD-POSITION !
 cells sectors 6208 * - TO pregap pregap 48 MOD TO prefix
 prefix 24 >= IF $FF3FCF prefix 24 - GS-GCR35-PUT-BITS
  $F3FCFF 24 GS-GCR35-PUT-BITS
 ELSE $F3FCFF prefix GS-GCR35-PUT-BITS THEN
 pregap 48 / 0 ?DO GS-GCR35-SYNC48 LOOP
 sectors 0 DO
  I track GS-GCR35-PHYSICAL-SECTOR TO sector
  8 0 DO GS-GCR35-SYNC48 LOOP
  $D5AA96 24 GS-GCR35-PUT-BITS
  track head sector 34 GS-GCR35-HEADER GS-GCR35-ENCODE-HEADER
  5 0 DO GS-GCR35-HEADER I + C@ 8 GS-GCR35-PUT-BITS LOOP
  $DEAAFF 24 GS-GCR35-PUT-BITS GS-GCR35-SYNC48
  $D5AAAD 24 GS-GCR35-PUT-BITS
  GS-GCR-ALPHABET sector + C@ 8 GS-GCR35-PUT-BITS
  GS-GCR35-TRACK-STAGE sector 524 * + GS-GCR35-CODE GS-GCR35-ENCODE
  703 0 DO GS-GCR35-CODE I + C@ 8 GS-GCR35-PUT-BITS LOOP
  $DEAAFFFF 32 GS-GCR35-PUT-BITS
 LOOP
 GS-GCR35-BUILD-POSITION @ cells <> IF GS-GCR35-BAD-ARGUMENT THROW THEN cells ;
: GS-GCR35-READ-BITS { source cells position width | value -- value }
 0 TO value width 0 ?DO value 1 LSHIFT source position I + cells MOD + C@ OR TO value LOOP value ;
: GS-GCR35-FIND-DATA { source cells position | shift -- after found? }
 0 TO shift cells 0 DO
  shift 1 LSHIFT source position I + cells MOD + C@ OR $FFFFFF AND TO shift
  I 23 >= IF
   shift $D5AA96 = IF 0 FALSE UNLOOP EXIT THEN
   shift $D5AAAD = IF position I + 1+ TRUE UNLOOP EXIT THEN
  THEN
 LOOP 0 FALSE ;
: GS-GCR35-FIELD { source cells afterHeader expectedTrack expectedHead
                  | track head sector info afterData body -- sector valid? }
 5 0 DO source cells afterHeader I 8 * + 8 GS-GCR35-READ-BITS GS-GCR35-HEADER I + C! LOOP
 GS-GCR35-HEADER GS-GCR35-DECODE-HEADER 0= IF 2DROP 2DROP 0 FALSE EXIT THEN
 TO info TO sector TO head TO track
 track expectedTrack <> head expectedHead <> OR info 34 <> OR IF 0 FALSE EXIT THEN
 source cells afterHeader 40 + 16 GS-GCR35-READ-BITS $DEAA <> IF 0 FALSE EXIT THEN
 source cells afterHeader 56 + GS-GCR35-FIND-DATA 0= IF DROP 0 FALSE EXIT THEN TO afterData
 source cells afterData 8 GS-GCR35-READ-BITS GS-GCR-INVERSE + C@ sector <> IF 0 FALSE EXIT THEN
 afterData 8 + TO body
 \ A complete accepted field must fit within a single revolution.
 body 5624 + 16 + afterHeader 24 - - cells > IF 0 FALSE EXIT THEN
 703 0 DO source cells body I 8 * + 8 GS-GCR35-READ-BITS GS-GCR35-CODE I + C! LOOP
 source cells body 5624 + 16 GS-GCR35-READ-BITS $DEAA <> IF 0 FALSE EXIT THEN
 GS-GCR35-CODE GS-GCR35-TRACK-STAGE sector 524 * + GS-GCR35-DECODE
 sector SWAP ;
: GS-GCR35-DECODE-TRACK { source cells track head destination | shift found sectors sector -- valid? }
 cells 24 < cells GS-GCR35-MAX-CELLS > OR track 0< OR track 80 >= OR
 head 0< OR head 1 > OR IF FALSE EXIT THEN
 cells 0 DO source I + C@ 1 > IF FALSE UNLOOP EXIT THEN LOOP
 track GS-GCR35-SECTORS TO sectors 0 TO found 0 TO shift
 \ Precharge so address prologues crossing the index are scanned once.
 23 0 DO shift 1 LSHIFT source cells 23 - I + + C@ OR TO shift LOOP
 cells 0 DO
  shift 1 LSHIFT source I + C@ OR $FFFFFF AND TO shift
  shift $D5AA96 = IF
   source cells I 1+ track head GS-GCR35-FIELD IF
    TO sector found 1 sector LSHIFT AND IF FALSE UNLOOP EXIT THEN
    found 1 sector LSHIFT OR TO found
   ELSE DROP THEN
  THEN
 LOOP
 found 1 sectors LSHIFT 1- <> IF FALSE EXIT THEN
 GS-GCR35-TRACK-STAGE destination sectors 524 * MOVE TRUE ;
BASE ! PREVIOUS DEFINITIONS
