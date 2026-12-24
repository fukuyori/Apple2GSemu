\ Apple II 16-sector 4-and-4 / 6-and-2 sector codec; explicit opt-in.
\ Sector data only: no address/data prologues, track gaps, skew or flux.
\ GCR alphabet from MAME flopimg.cpp (Olivier Galibert, BSD-3-Clause).
\ See licenses/mame-gcr-BSD-3-Clause.txt and docs/GCR_REFERENCE.md.
ALSO GS DEFINITIONS BASE @ DECIMAL
CREATE GS-GCR-ALPHABET
HEX
96 C, 97 C, 9A C, 9B C, 9D C, 9E C, 9F C, A6 C,
A7 C, AB C, AC C, AD C, AE C, AF C, B2 C, B3 C,
B4 C, B5 C, B6 C, B7 C, B9 C, BA C, BB C, BC C,
BD C, BE C, BF C, CB C, CD C, CE C, CF C, D3 C,
D6 C, D7 C, D9 C, DA C, DB C, DC C, DD C, DE C,
DF C, E5 C, E6 C, E7 C, E9 C, EA C, EB C, EC C,
ED C, EE C, EF C, F2 C, F3 C, F4 C, F5 C, F6 C,
F7 C, F9 C, FA C, FB C, FC C, FD C, FE C, FF C,
DECIMAL
CREATE GS-GCR-INVERSE 256 ALLOT
CREATE GS-GCR-62-WORK 342 ALLOT
: GS-GCR-INITIALIZE
 GS-GCR-INVERSE 256 255 FILL
 64 0 DO I GS-GCR-ALPHABET I + C@ GS-GCR-INVERSE + C! LOOP ;
GS-GCR-INITIALIZE
: GS-GCR-44-ENCODE ( byte -- hi lo )
 255 AND DUP 1 RSHIFT 170 OR SWAP 170 OR ;
: GS-GCR-44-DECODE { hi lo -- byte valid? }
 hi 0< hi 255 > OR lo 0< OR lo 255 > OR IF 0 FALSE EXIT THEN
 hi 170 AND 170 <> lo 170 AND 170 <> OR IF 0 FALSE EXIT THEN
 hi 1 LSHIFT 170 AND lo 85 AND OR TRUE ;
: GS-GCR-SWAP-LOW2 ( byte -- pair )
 DUP 1 AND 1 LSHIFT SWAP 2 AND 1 RSHIFT OR ;
: GS-GCR-ENCODE-62 { source destination | value previous -- }
 \ Pack before emitting, so source/destination overlap is also safe.
 86 0 DO
  source I + C@ GS-GCR-SWAP-LOW2
  source I 86 + + C@ GS-GCR-SWAP-LOW2 2 LSHIFT OR
  I 84 < IF source I 172 + + C@ GS-GCR-SWAP-LOW2 4 LSHIFT OR THEN
  GS-GCR-62-WORK I + C!
 LOOP
 256 0 DO source I + C@ 2 RSHIFT GS-GCR-62-WORK I 86 + + C! LOOP
 0 TO previous
 342 0 DO
  GS-GCR-62-WORK I + C@ TO value
  GS-GCR-ALPHABET value previous XOR + C@ destination I + C!
  value TO previous
 LOOP
 GS-GCR-ALPHABET previous + C@ destination 342 + C! ;
: GS-GCR-DECODE-62 { source destination | value previous -- valid? }
 \ Validate all symbols and checksum before changing any destination byte.
 0 TO previous
 342 0 DO
  GS-GCR-INVERSE source I + C@ + C@ TO value
  value 255 = IF FALSE UNLOOP EXIT THEN
  value previous XOR TO previous previous GS-GCR-62-WORK I + C!
 LOOP
 GS-GCR-INVERSE source 342 + C@ + C@ previous <> IF FALSE EXIT THEN
 256 0 DO
  GS-GCR-62-WORK I 86 + + C@ 2 LSHIFT
  GS-GCR-62-WORK I 86 MOD + C@ I 86 / 2 * RSHIFT
  GS-GCR-SWAP-LOW2 OR destination I + C!
 LOOP TRUE ;
BASE ! PREVIOUS DEFINITIONS
