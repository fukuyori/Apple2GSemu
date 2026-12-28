\ The files named on the command line of the standalone player: size, content, 2IMG in a ZIP.
\ Include in GS after app-cli.fs and media.fs.
\ Every input file is only read. A failure ends the program, which gives back its files and memory.
BASE @ DECIMAL
REQUIRE-EXTENSION ALSO EXTENSION ALSO GS DEFINITIONS \ CRC32 and INFLATE
-4901 CONSTANT GS-APP-FAILED \ the reason has been shown already
2VARIABLE GS-APP-REASON \ the last failure, for the disk window
: GS-APP-FAIL { option address length -- }
 address length GS-APP-REASON 2! address length GS-APP-ERROR ."  (" option GS-APP-NAME TYPE SPACE option GS-APP-VALUE TYPE ." )" CR GS-APP-FAILED THROW ;
: GS-APP-ALLOCATE { size option -- memory }
 size ALLOCATE IF DROP option S" メモリーが足りません" GS-APP-FAIL THEN ;
: GS-APP-CHECK-SIZE { size least most option -- }
 size least < size most > OR IF option S" ファイルの大きさが違います" GS-APP-FAIL THEN ;
: GS-APP-READ { least most option | file size memory -- memory size }
 option GS-APP-VALUE R/O BIN OPEN-FILE IF DROP option S" ファイルを開けません" GS-APP-FAIL THEN TO file
 file FILE-SIZE IF 2DROP -1 0 THEN IF DROP -1 THEN TO size
 size least < size most > OR IF file CLOSE-FILE DROP THEN
 size least most option GS-APP-CHECK-SIZE size option GS-APP-ALLOCATE TO memory
 memory size file READ-FILE 0<> SWAP size <> OR IF option S" ファイルを読めません" GS-APP-FAIL THEN
 file CLOSE-FILE DROP memory size ;
\ The first LENGTH bytes of a file that must be one known dump of SIZE bytes.
: GS-APP-DUMP { destination length size crc option | memory -- }
 size size option GS-APP-READ DROP TO memory
 0 memory size CRC32 crc <> IF option S" 対応しているROMではありません" GS-APP-FAIL THEN
 memory destination length MOVE memory FREE DROP ;
: GS-APP-UNTIL { address length char | at -- at } \ place of the character, or the length
 BEGIN at length < IF address at + C@ char <> ELSE FALSE THEN WHILE 1 +TO at REPEAT at ;
: GS-APP-FOLDER-PART ( address length -- length ) \ up to the last slash, with it
 BEGIN DUP IF 2DUP + 1- C@ DUP [CHAR] / <> SWAP 92 <> AND ELSE FALSE THEN WHILE 1- REPEAT NIP ;
: GS-APP-ENDS? { address length end count -- flag } \ END in lower case; the case of the text does not matter
 length count < IF FALSE EXIT THEN
 count 0 ?DO address length + count - I + C@ DUP 65 91 WITHIN IF 32 + THEN end I + C@ <> IF FALSE UNLOOP EXIT THEN LOOP TRUE ;
: GS-APP-ZIP-BAD ( option -- ) S" ZIPを読めません" GS-APP-FAIL ;
\ ZIP offsets here are from the start of the file, which is in memory as a whole.
: GS-APP-ZIP-SIGN { memory size at length sign option -- } \ a record of LENGTH bytes with this signature, inside the file
 at length + size > IF option GS-APP-ZIP-BAD THEN memory at + GS-MEDIA-U32@ sign <> IF option GS-APP-ZIP-BAD THEN ;
: GS-APP-ZIP-END { memory size option -- at } \ the end record, before a comment of any length
 0 size 65557 - MAX size 22 - ?DO memory I + GS-MEDIA-U32@ $06054B50 = IF I UNLOOP EXIT THEN -1 +LOOP option GS-APP-ZIP-BAD ;
: GS-APP-ZIP-ENTRY { memory size option | at found length -- entry } \ address of the only 2IMG in the directory
 memory size option GS-APP-ZIP-END memory + DUP 16 + GS-MEDIA-U32@ TO at 0 TO found
 10 + GS-MEDIA-U16@ 0 ?DO
  memory size at 46 $02014B50 option GS-APP-ZIP-SIGN memory at + 28 + GS-MEDIA-U16@ TO length
  at 46 + length + size > IF option GS-APP-ZIP-BAD THEN
  memory at + 46 + length S" .2mg" GS-APP-ENDS? IF
   found IF option S" ZIPの中に2IMGが2つ以上あります" GS-APP-FAIL THEN memory at + TO found THEN
  memory at + DUP 30 + GS-MEDIA-U16@ SWAP 32 + GS-MEDIA-U16@ + 46 + length + at + TO at
 LOOP found 0= IF option S" ZIPの中に2IMGがありません" GS-APP-FAIL THEN found ;
: GS-APP-INFLATED? { source packed memory size crc -- flag }
 source packed memory size INFLATE IF DROP FALSE EXIT THEN size = IF 0 memory size CRC32 crc = ELSE FALSE THEN ;
: GS-APP-UNPACK { source packed method memory size crc -- flag }
 method 0= IF packed size <> IF FALSE EXIT THEN source memory size MOVE 0 memory size CRC32 crc = EXIT THEN
 source packed memory size crc GS-APP-INFLATED? IF TRUE EXIT THEN
 \ Many ZIPs of Apple IIgs disks have four more bytes after the packed data. The CRC decides.
 packed 4 > IF source packed 4 - memory size crc GS-APP-INFLATED? ELSE FALSE THEN ;
: GS-APP-UNZIP { option | zip length entry at packed memory size -- memory size }
 22 GS-MEDIA-MAX-IMAGE option GS-APP-READ TO length TO zip
 zip length option GS-APP-ZIP-ENTRY TO entry
 entry 8 + GS-MEDIA-U16@ 1 AND entry 10 + GS-MEDIA-U16@ DUP 0<> SWAP 8 <> AND OR IF option GS-APP-ZIP-BAD THEN
 entry 20 + GS-MEDIA-U32@ TO packed entry 24 + GS-MEDIA-U32@ TO size entry 42 + GS-MEDIA-U32@ TO at
 size 64 GS-MEDIA-MAX-IMAGE option GS-APP-CHECK-SIZE
 zip length at 30 $04034B50 option GS-APP-ZIP-SIGN
 zip at + DUP 26 + GS-MEDIA-U16@ SWAP 28 + GS-MEDIA-U16@ + 30 + at + TO at
 at packed + length > IF option GS-APP-ZIP-BAD THEN size option GS-APP-ALLOCATE TO memory
 zip at + packed entry 10 + GS-MEDIA-U16@ memory size entry 16 + GS-MEDIA-U32@ GS-APP-UNPACK 0= IF
  option S" ZIPの中の2IMGが壊れています" GS-APP-FAIL THEN
 zip FREE DROP memory size ;
: GS-APP-IMAGE { option -- memory size } \ a 2IMG file, or the one in a ZIP
 option GS-APP-VALUE S" .zip" GS-APP-ENDS? IF option GS-APP-UNZIP ELSE 64 GS-MEDIA-MAX-IMAGE option GS-APP-READ THEN ;
PREVIOUS PREVIOUS DEFINITIONS
BASE !
