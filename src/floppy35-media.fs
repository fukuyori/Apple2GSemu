\ Strict 800KB ProDOS-order 2IMG, separate from global GS-MEDIA-* storage.
\ Include after apple2gs.fs and gcr35.fs. Caller owns every file handle.
BASE @ DECIMAL
-4950 CONSTANT GS-F35-MEDIA-BAD-IMAGE
-4951 CONSTANT GS-F35-MEDIA-BAD-HANDLE
-4952 CONSTANT GS-F35-MEDIA-PROTECTED
-4953 CONSTANT GS-F35-MEDIA-BATCH-ERROR
-4954 CONSTANT GS-F35-MEDIA-FILE-IO
-4955 CONSTANT GS-F35-MEDIA-NO-MEMORY
-4956 CONSTANT GS-F35-MEDIA-BAD-DATA
-4957 CONSTANT GS-F35-MEDIA-CAPACITY
4 CONSTANT GS-F35M-MAX-HANDLES
12 CONSTANT GS-F35M-RECORD-CELLS
67108864 CONSTANT GS-F35M-MAX-IMAGE
1600 CONSTANT GS-F35M-BLOCKS
CREATE GS-F35M-RECORDS GS-F35M-MAX-HANDLES GS-F35M-RECORD-CELLS * CELLS ALLOT
GS-F35M-RECORDS GS-F35M-MAX-HANDLES GS-F35M-RECORD-CELLS * CELLS ERASE
VARIABLE GS-F35M-NEXT-HANDLE VARIABLE GS-F35M-LAST-IOR
\ token,base,size,data-offset,COW-table,dirty-count,header-lock,runtime-lock,
\ batch-open,batch-table,staged-count,reserved.
: GS-F35M-FIELD ( record index -- address ) CELLS + ;
: GS-F35M-RECORD { handle | record -- record }
 handle 0<= IF GS-F35-MEDIA-BAD-HANDLE THROW THEN
 GS-F35M-MAX-HANDLES 0 DO
  GS-F35M-RECORDS I GS-F35M-RECORD-CELLS * CELLS + TO record
  record @ handle = IF record UNLOOP EXIT THEN
 LOOP GS-F35-MEDIA-BAD-HANDLE THROW ;
: GS-F35M-FREE-MEM ( address -- ) ?DUP IF FREE DROP THEN ;
: GS-F35M-ALLOC { bytes | address ior -- address }
 bytes ALLOCATE TO ior TO address ior IF GS-F35-MEDIA-NO-MEMORY THROW THEN address ;
: GS-F35M-IO-CHECK ( ior -- ) DUP GS-F35M-LAST-IOR ! IF GS-F35-MEDIA-FILE-IO THROW THEN ;
: GS-F35M-U16@ ( address -- value ) DUP C@ SWAP 1+ C@ 8 LSHIFT OR ;
: GS-F35M-U32@ ( address -- value ) DUP GS-F35M-U16@ SWAP 2 + GS-F35M-U16@ 16 LSHIFT OR ;
: GS-F35M-INTERSECT? { left lsize right rsize -- flag }
 lsize 0> rsize 0> AND left right rsize + < AND right left lsize + < AND ;
: GS-F35M-METADATA { base field size dataoff | offset length -- offset length }
 base field + GS-F35M-U32@ TO offset base field 4 + + GS-F35M-U32@ TO length
 length 0= IF offset IF GS-F35-MEDIA-BAD-IMAGE THROW THEN 0 0 EXIT THEN
 offset 64 < offset length + size > OR
 offset length dataoff 819200 GS-F35M-INTERSECT? OR IF GS-F35-MEDIA-BAD-IMAGE THROW THEN
 offset length ;
: GS-F35M-VALIDATE { base size | offset coff clen aoff alen -- dataoff }
 size 819264 < size GS-F35M-MAX-IMAGE > OR IF GS-F35-MEDIA-BAD-IMAGE THROW THEN
 base C@ 50 <> base 1+ C@ 73 <> OR base 2 + C@ 77 <> OR base 3 + C@ 71 <> OR
 base 8 + GS-F35M-U16@ 64 <> OR base 10 + GS-F35M-U16@ 1 > OR
 base 12 + GS-F35M-U32@ 1 <> OR base 20 + GS-F35M-U32@ 1600 <> OR
 base 28 + GS-F35M-U32@ 819200 <> OR IF GS-F35-MEDIA-BAD-IMAGE THROW THEN
 base 24 + GS-F35M-U32@ TO offset
 offset 64 < offset 819200 + size > OR IF GS-F35-MEDIA-BAD-IMAGE THROW THEN
 base 32 size offset GS-F35M-METADATA TO clen TO coff
 base 40 size offset GS-F35M-METADATA TO alen TO aoff
 coff clen aoff alen GS-F35M-INTERSECT? IF GS-F35-MEDIA-BAD-IMAGE THROW THEN offset ;
: GS-F35M-READ-ALL { file base size -- }
 0 0 file REPOSITION-FILE GS-F35M-IO-CHECK
 base size file READ-FILE GS-F35M-IO-CHECK size <> IF GS-F35-MEDIA-BAD-IMAGE THROW THEN ;
: GS-F35M-FREE-RECORD { | record -- record }
 GS-F35M-MAX-HANDLES 0 DO
  GS-F35M-RECORDS I GS-F35M-RECORD-CELLS * CELLS + DUP @ 0= IF TO record LEAVE ELSE DROP THEN
 LOOP record 0= GS-F35M-NEXT-HANDLE @ GS-NEVER 1- >= OR IF GS-F35-MEDIA-CAPACITY THROW THEN record ;
: GS-F35M-ADOPT { base size | record overlay offset ior -- handle }
 base size GS-F35M-VALIDATE TO offset GS-F35M-FREE-RECORD TO record
 GS-F35M-BLOCKS CELLS ALLOCATE TO ior TO overlay ior IF GS-F35-MEDIA-NO-MEMORY THROW THEN
 overlay GS-F35M-BLOCKS CELLS ERASE record GS-F35M-RECORD-CELLS CELLS ERASE
 1 GS-F35M-NEXT-HANDLE +! GS-F35M-NEXT-HANDLE @ record !
 base record 1 GS-F35M-FIELD ! size record 2 GS-F35M-FIELD ! offset record 3 GS-F35M-FIELD !
 overlay record 4 GS-F35M-FIELD ! base 16 + GS-F35M-U32@ 2147483648 AND 0<> record 6 GS-F35M-FIELD !
 record @ ;
\ A container already in ALLOCATEd memory. The medium owns that memory from here on, also after an error.
: GS-F35-IMPORT-MEMORY { base size | error -- handle }
 base size ['] GS-F35M-ADOPT CATCH TO error
 error IF 2DROP base GS-F35M-FREE-MEM error THROW THEN ;
: GS-F35-IMPORT { file | size base error -- handle }
 file FILE-SIZE GS-F35M-IO-CHECK DUP IF DROP DROP GS-F35-MEDIA-BAD-IMAGE THROW THEN DROP TO size
 size 819264 < size GS-F35M-MAX-IMAGE > OR IF GS-F35-MEDIA-BAD-IMAGE THROW THEN
 GS-F35M-FREE-RECORD DROP size GS-F35M-ALLOC TO base
 file base size ['] GS-F35M-READ-ALL CATCH TO error
 error IF DROP 2DROP base GS-F35M-FREE-MEM error THROW THEN
 base size GS-F35-IMPORT-MEMORY ;
: GS-F35M-READABLE ( record -- ) 8 GS-F35M-FIELD @ IF GS-F35-MEDIA-BATCH-ERROR THROW THEN ;
: GS-F35M-PROTECTED? ( record -- flag ) DUP 6 GS-F35M-FIELD @ SWAP 7 GS-F35M-FIELD @ OR ;
: GS-F35M-WRITABLE ( record -- ) GS-F35M-PROTECTED? IF GS-F35-MEDIA-PROTECTED THROW THEN ;
: GS-F35-WRITE-PROTECT? ( handle -- flag ) GS-F35M-RECORD GS-F35M-PROTECTED? ;
: GS-F35-WRITE-PROTECT! { flag handle | record -- }
 handle GS-F35M-RECORD TO record record GS-F35M-READABLE flag 0<> record 7 GS-F35M-FIELD ! ;
: GS-F35-DIRTY? ( handle -- flag ) GS-F35M-RECORD 5 GS-F35M-FIELD @ 0<> ;
: GS-F35-DIRTY-COUNT@ ( handle -- count ) GS-F35M-RECORD 5 GS-F35M-FIELD @ ;
: GS-F35-SIZE@ ( handle -- size ) GS-F35M-RECORD 2 GS-F35M-FIELD @ ;
: GS-F35M-CHECK-BLOCK ( block -- ) DUP 0< SWAP GS-F35M-BLOCKS >= OR IF GS-F35-MEDIA-BAD-DATA THROW THEN ;
: GS-F35M-BASE-SECTOR { block record -- address }
 record 1 GS-F35M-FIELD @ record 3 GS-F35M-FIELD @ + block 512 * + ;
: GS-F35M-SECTOR { block record | overlay -- address }
 record 4 GS-F35M-FIELD @ block CELLS + @ TO overlay
 overlay IF overlay ELSE block record GS-F35M-BASE-SECTOR THEN ;
: GS-F35-READ-SECTOR { block destination handle | record -- }
 handle GS-F35M-RECORD TO record record GS-F35M-READABLE block GS-F35M-CHECK-BLOCK
 block record GS-F35M-SECTOR destination 512 MOVE ;
: GS-F35M-SAME-SECTOR? { left right -- same }
 512 0 DO left I + C@ right I + C@ <> IF FALSE UNLOOP EXIT THEN LOOP TRUE ;
: GS-F35M-APPLY { source block record | slot old -- }
 record 4 GS-F35M-FIELD @ block CELLS + TO slot slot @ TO old
 source block record GS-F35M-BASE-SECTOR GS-F35M-SAME-SECTOR? IF
  source GS-F35M-FREE-MEM old IF old GS-F35M-FREE-MEM 0 slot ! -1 record 5 GS-F35M-FIELD +! THEN
 ELSE old IF old GS-F35M-FREE-MEM ELSE 1 record 5 GS-F35M-FIELD +! THEN source slot ! THEN ;
: GS-F35M-PUBLISH { source block record | slot -- }
 record 8 GS-F35M-FIELD @ IF
  record 9 GS-F35M-FIELD @ block CELLS + TO slot
  slot @ ?DUP IF GS-F35M-FREE-MEM ELSE 1 record 10 GS-F35M-FIELD +! THEN source slot !
 ELSE source block record GS-F35M-APPLY THEN ;
: GS-F35-WRITE-SECTOR { source block handle | record copy -- }
 handle GS-F35M-RECORD TO record record GS-F35M-WRITABLE block GS-F35M-CHECK-BLOCK
 512 GS-F35M-ALLOC TO copy source copy 512 MOVE copy block record GS-F35M-PUBLISH ;
: GS-F35-BATCH-BEGIN { handle | record stage -- }
 handle GS-F35M-RECORD TO record record GS-F35M-READABLE record GS-F35M-WRITABLE
 GS-F35M-BLOCKS CELLS GS-F35M-ALLOC TO stage stage GS-F35M-BLOCKS CELLS ERASE
 stage record 9 GS-F35M-FIELD ! 0 record 10 GS-F35M-FIELD ! TRUE record 8 GS-F35M-FIELD ! ;
: GS-F35M-BATCH-ABORT { record | stage -- }
 record 9 GS-F35M-FIELD @ TO stage stage IF
  GS-F35M-BLOCKS 0 DO stage I CELLS + @ GS-F35M-FREE-MEM LOOP stage GS-F35M-FREE-MEM THEN
 0 record 9 GS-F35M-FIELD ! 0 record 10 GS-F35M-FIELD ! FALSE record 8 GS-F35M-FIELD ! ;
: GS-F35-BATCH-ABORT ( handle -- ) GS-F35M-RECORD GS-F35M-BATCH-ABORT ;
: GS-F35-BATCH-COMMIT { handle | record stage -- }
 handle GS-F35M-RECORD TO record
 record 8 GS-F35M-FIELD @ 0= IF GS-F35-MEDIA-BATCH-ERROR THROW THEN
 record GS-F35M-WRITABLE record 9 GS-F35M-FIELD @ TO stage
 GS-F35M-BLOCKS 0 DO stage I CELLS + @ ?DUP IF I record GS-F35M-APPLY 0 stage I CELLS + ! THEN LOOP
 record GS-F35M-BATCH-ABORT ;
: GS-F35M-TRACK-CHECK { track head -- count }
 track head 0 GS-GCR35-BLOCK DROP track GS-GCR35-SECTORS ;
: GS-F35-TRACK-LOAD { track head destination handle | record count -- }
 handle GS-F35M-RECORD TO record record GS-F35M-READABLE track head GS-F35M-TRACK-CHECK TO count
 count 0 DO destination I 524 * + DUP 12 ERASE 12 +
  track head I GS-GCR35-BLOCK record GS-F35M-SECTOR SWAP 512 MOVE LOOP ;
: GS-F35M-CLONE-TRACK { source copies count -- }
 count 0 DO 512 GS-F35M-ALLOC DUP copies I CELLS + ! source I 524 * + 12 + SWAP 512 MOVE LOOP ;
: GS-F35-TRACK-STORE { source track head handle | record count copies error -- }
 handle GS-F35M-RECORD TO record record GS-F35M-WRITABLE track head GS-F35M-TRACK-CHECK TO count
 count 0 DO 12 0 DO source J 524 * + I + C@ IF GS-F35-MEDIA-BAD-DATA THROW THEN LOOP LOOP
 count CELLS GS-F35M-ALLOC TO copies copies count CELLS ERASE
 source copies count ['] GS-F35M-CLONE-TRACK CATCH TO error
 error IF DROP 2DROP count 0 DO copies I CELLS + @ GS-F35M-FREE-MEM LOOP
  copies GS-F35M-FREE-MEM error THROW THEN
 count 0 DO copies I CELLS + @ track head I GS-GCR35-BLOCK record GS-F35M-PUBLISH LOOP
 copies GS-F35M-FREE-MEM ;
: GS-F35-EXPORT { file handle | record base size offset high -- }
 handle GS-F35M-RECORD TO record record GS-F35M-READABLE
 file FILE-SIZE GS-F35M-IO-CHECK OR IF GS-F35-MEDIA-BAD-DATA THROW THEN
 0 0 file REPOSITION-FILE GS-F35M-IO-CHECK
 record 1 GS-F35M-FIELD @ TO base record 2 GS-F35M-FIELD @ TO size record 3 GS-F35M-FIELD @ TO offset
 base offset file WRITE-FILE GS-F35M-IO-CHECK
 GS-F35M-BLOCKS 0 DO I record GS-F35M-SECTOR 512 file WRITE-FILE GS-F35M-IO-CHECK LOOP
 base offset + 819200 + size offset - 819200 - file WRITE-FILE GS-F35M-IO-CHECK
 file FLUSH-FILE GS-F35M-IO-CHECK ;
: GS-F35-FREE { handle | record overlay -- }
 handle GS-F35M-RECORD TO record record GS-F35M-BATCH-ABORT
 record 4 GS-F35M-FIELD @ TO overlay
 GS-F35M-BLOCKS 0 DO overlay I CELLS + @ GS-F35M-FREE-MEM LOOP overlay GS-F35M-FREE-MEM
 record 1 GS-F35M-FIELD @ GS-F35M-FREE-MEM record GS-F35M-RECORD-CELLS CELLS ERASE ;
BASE !
