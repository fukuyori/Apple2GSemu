\ Stateless IIe compatibility renderer adapted from Apple2e MIT and a2rs MIT.
\ Reads physical E0/E1 slow RAM; see docs/VIDEO_RENDERER.md and licenses/.
\ See licenses/a2rs-MIT.txt. Graphics colors are chosen from bit patterns, not decoded from a composite signal.
560 CONSTANT GS-VIDEO-WIDTH 192 CONSTANT GS-VIDEO-HEIGHT
CREATE GS-VIDEO-PICTURE GS-VIDEO-WIDTH GS-VIDEO-HEIGHT * ALLOT GS-VIDEO-PICTURE GS-VIDEO-WIDTH GS-VIDEO-HEIGHT * ERASE
\ The fixed colors of Apple IIgs TN63 Table 1, for text, graphics and the border alike.
CREATE GS-VIDEO-PALETTE
$000000 , $DD0033 , $000099 , $DD22DD , $007722 , $555555 , $2222FF , $66AAFF ,
$885500 , $FF6600 , $AAAAAA , $FF9988 , $11DD00 , $FFFF00 , $44FF99 , $FFFFFF ,
CREATE GS-VIDEO-HGR-COLORS 0 C, 3 C, 12 C, 12 C, 3 C, 6 C, 9 C, 9 C, 6 C, 15 C,
VARIABLE GS-VIDEO-FLASH
VARIABLE GS-VIDEO-TEXT-COLOR $F2 GS-VIDEO-TEXT-COLOR !
VARIABLE GS-VIDEO-MONO
VARIABLE GS-VIDEO-CACHE-RESET-XT
: GS-VIDEO-TEXT-OFFSET ( row -- offset ) DUP 7 AND 128 * SWAP 8 / 40 * + ;
: GS-VIDEO-HGR-OFFSET ( y -- offset ) DUP 7 AND 1024 * OVER 3 RSHIFT 7 AND 128 * + SWAP 6 RSHIFT 40 * + ;
: GS-VIDEO-DISPLAY-PAGE2? ( -- flag ) GS-MMU-STATE @ 64 AND 0<> GS-MMU-80STORE @ 0= AND ;
: GS-VIDEO-TEXT-ADDRESS ( y column -- address ) SWAP 8 / GS-VIDEO-TEXT-OFFSET + GS-VIDEO-DISPLAY-PAGE2? IF $800 ELSE $400 THEN + ;
: GS-VIDEO-HGR-ADDRESS ( y column -- address ) SWAP GS-VIDEO-HGR-OFFSET + GS-VIDEO-DISPLAY-PAGE2? IF $4000 ELSE $2000 THEN + ;
: GS-VIDEO-TEXT-LINE? ( y -- flag ) 160 >= GS-MMU-MIXED @ AND GS-MMU-TEXT @ OR ;
\ 256 glyphs of a Mega II character ROM, bit 6 on the left. Until one is loaded the font of font.fs is used.
CREATE GS-VIDEO-CHARSET 2048 ALLOT GS-VIDEO-CHARSET 2048 ERASE
VARIABLE GS-VIDEO-CHARSET-LOADED FALSE GS-VIDEO-CHARSET-LOADED !
\ The ROM holds inverse capitals in $00-$3F and MouseText in $40-$5F. Codes and their
\ meaning: get_text_character in the fixed MAME apple2video.cpp (BSD-3-Clause), reimplemented.
: GS-VIDEO-CHARSET-ROW { code y | mask -- bits }
 code 255 AND TO code
 code $40 $80 WITHIN IF
  GS-MMU-ALTCHAR @ IF code $60 >= IF code $80 OR TO code 127 TO mask THEN
  ELSE code 63 AND TO code GS-VIDEO-FLASH @ 0= IF 127 TO mask THEN THEN THEN
 GS-VIDEO-CHARSET code 8 * + y 7 AND + C@ mask XOR ;
: GS-VIDEO-CHAR-ROW { code y | ascii inverse -- bits }
 GS-VIDEO-CHARSET-LOADED @ IF code y GS-VIDEO-CHARSET-ROW EXIT THEN
 code 127 AND TO ascii
 ascii 32 < IF ascii 64 + TO ascii THEN
 code $C0 AND 0= TO inverse
 code $C0 AND $40 = GS-MMU-ALTCHAR @ 0= AND IF
  code 63 AND DUP 32 < IF 64 + THEN TO ascii
  GS-VIDEO-FLASH @ IF TRUE TO inverse THEN THEN
 \ Original IIe alternate $40-$7F is inverse; $60-$7F is lower case.
 code $40 $80 WITHIN GS-MMU-ALTCHAR @ AND IF TRUE TO inverse THEN
 GS-VIDEO-FONT ascii 8 * + y 7 AND + C@ inverse IF 127 XOR THEN ;
: GS-VIDEO-DRAW-GLYPH { bits dest scale -- }
 7 0 DO bits 6 I - RSHIFT 1 AND IF GS-VIDEO-TEXT-COLOR @ 4 RSHIFT 15 AND ELSE GS-VIDEO-TEXT-COLOR @ 15 AND THEN
  dest I scale * + scale ROT FILL LOOP ;
: GS-VIDEO-DRAW-TEXT { address y dest -- }
 GS-MMU-80COL @ IF
  GS-SLOW 65536 + address + C@ y GS-VIDEO-CHAR-ROW dest 1 GS-VIDEO-DRAW-GLYPH
  GS-SLOW address + C@ y GS-VIDEO-CHAR-ROW dest 7 + 1 GS-VIDEO-DRAW-GLYPH
 ELSE GS-SLOW address + C@ y GS-VIDEO-CHAR-ROW dest 2 GS-VIDEO-DRAW-GLYPH THEN ;
: GS-VIDEO-DRAW-LORES { address y dest | main auxiliary -- }
 GS-SLOW address + C@ y 4 AND IF 4 RSHIFT THEN 15 AND TO main
 GS-MMU-DHIRES @ GS-MMU-80COL @ AND IF
  GS-SLOW 65536 + address + C@ y 4 AND IF 4 RSHIFT THEN 15 AND TO auxiliary
  \ Auxiliary lores colors are rotated one bit relative to main.
  auxiliary 1 RSHIFT auxiliary 7 AND 3 LSHIFT OR 15 AND TO auxiliary
  dest 7 auxiliary FILL dest 7 + 7 main FILL
 ELSE dest 14 main FILL THEN ;
: GS-VIDEO-DRAW-HGR { address column dest | b previous next run odd offset color pixel left right -- }
 GS-SLOW address + C@ TO b
 column IF GS-SLOW address 1- + C@ ELSE 0 THEN TO previous
 column 39 < IF GS-SLOW address 1+ + C@ ELSE 0 THEN TO next
 previous $60 AND 5 RSHIFT b 127 AND 2 LSHIFT OR next 3 AND 9 LSHIFT OR TO run
 column 1 AND 2* TO odd b 128 AND 5 RSHIFT TO offset
 7 0 DO
  run I 1+ RSHIFT 1 AND TO left run I 2 + RSHIFT 1 AND TO pixel run I 3 + RSHIFT 1 AND TO right
  pixel IF left right OR IF 9 ELSE offset odd + I 1 AND + 1+ THEN
  ELSE left right AND IF offset odd + 2 + I 1 AND - ELSE 0 THEN THEN
  GS-VIDEO-HGR-COLORS + C@ TO color dest I 2* + 2 color FILL
 LOOP ;
: GS-VIDEO-DRAW-DHGR { address column dest | bits phase raw color -- }
 GS-SLOW 65536 + address + C@ 127 AND GS-SLOW address + C@ 127 AND 7 LSHIFT OR TO bits
 column 39 < IF GS-SLOW 65536 + address 1+ + C@ 127 AND 14 LSHIFT bits OR TO bits THEN
 column 1 AND 2* TO phase
 bits phase LSHIFT TO bits
 phase IF GS-SLOW address 1- + C@ 5 RSHIFT 3 AND bits OR TO bits THEN
 14 0 DO
  bits I phase + 2 RSHIFT 2 LSHIFT RSHIFT 15 AND TO raw
  \ Four serial bits form NTSC color phase, rotate to lores palette order.
  raw 7 AND 2* raw 8 AND 3 RSHIFT OR TO color
  color dest I + C!
 LOOP ;
\ C021 monochrome applies to composite output, not this RGB palette renderer.
-4570 CONSTANT GS-VIDEO-BAD-COORD
: GS-VIDEO-DRAW-BYTE { y column | address dest -- }
 y 0< y 192 >= OR column 0< OR column 40 >= OR IF GS-VIDEO-BAD-COORD THROW THEN
 GS-VIDEO-PICTURE y GS-VIDEO-WIDTH * + column 14 * + TO dest
 y GS-VIDEO-TEXT-LINE? IF y column GS-VIDEO-TEXT-ADDRESS y dest GS-VIDEO-DRAW-TEXT EXIT THEN
 GS-MMU-HIRES @ IF
  y column GS-VIDEO-HGR-ADDRESS TO address
  GS-MMU-DHIRES @ GS-MMU-80COL @ AND
  IF address column dest GS-VIDEO-DRAW-DHGR ELSE address column dest GS-VIDEO-DRAW-HGR THEN
 ELSE y column GS-VIDEO-TEXT-ADDRESS y dest GS-VIDEO-DRAW-LORES THEN ;

: GS-VIDEO-RENDER ( -- )
 GS-LANGSEL-REQUIRE-VIDEO
 GS-VIDEO-CACHE-RESET-XT @ ?DUP IF EXECUTE THEN
 192 0 DO 40 0 DO J I GS-VIDEO-DRAW-BYTE LOOP LOOP ;
: GS-VIDEO-RESET ( -- )
 GS-VIDEO-CACHE-RESET-XT @ ?DUP IF EXECUTE THEN
 $F2 GS-VIDEO-TEXT-COLOR ! 0 GS-VIDEO-MONO ! 0 GS-VIDEO-FLASH !
 GS-VIDEO-PICTURE GS-VIDEO-WIDTH GS-VIDEO-HEIGHT * ERASE ;
GS-VIDEO-RESET
