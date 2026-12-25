\ Synthetic circular flux timestamps, in GS ticks. No drive/format emulation.
\ Explicit opt-in after apple2gs.fs. State is owned by the main VM.
BASE @ DECIMAL
-4910 CONSTANT GS-FT-BAD-HANDLE
-4911 CONSTANT GS-FT-BAD-DATA
-4912 CONSTANT GS-FT-CAPACITY
-4913 CONSTANT GS-FT-WRITE-PROTECTED
-4914 CONSTANT GS-FT-GATE-ERROR
-4915 CONSTANT GS-FT-FILE-IO
-4916 CONSTANT GS-FT-NO-MEMORY
192 CONSTANT GS-FT-MAX-HANDLES
131072 CONSTANT GS-FT-MAX-OFFSETS
16 CONSTANT GS-FT-RECORD-CELLS
CREATE GS-FT-RECORDS GS-FT-MAX-HANDLES GS-FT-RECORD-CELLS * CELLS ALLOT
GS-FT-RECORDS GS-FT-MAX-HANDLES GS-FT-RECORD-CELLS * CELLS ERASE
VARIABLE GS-FT-NEXT-HANDLE
VARIABLE GS-FT-LAST-IOR
CREATE GS-FT-IO-BUFFER 24 ALLOT
CREATE GS-FT-MAGIC 71 C, 83 C, 70 C, 84 C, 49 C, 76 C, 69 C, 0 C,
\ Record cells: token,period,base,count,overlay,count,dirty,protected,gate,
\ start,last-pulse,pending-ring,pending-count,pending-head,stage,stage-count.
: GS-FT-FIELD ( record field -- address ) CELLS + ;
: GS-FT-RECORD { handle | record -- record }
 handle 0<= IF GS-FT-BAD-HANDLE THROW THEN
 GS-FT-MAX-HANDLES 0 DO
  GS-FT-RECORDS I GS-FT-RECORD-CELLS * CELLS + TO record
  record @ handle = IF record UNLOOP EXIT THEN
 LOOP GS-FT-BAD-HANDLE THROW ;
: GS-FT-ALLOC { bytes | address ior -- address }
 bytes ALLOCATE TO ior TO address ior IF GS-FT-NO-MEMORY THROW THEN address ;
: GS-FT-FREE-MEM ( address -- ) ?DUP IF FREE DROP THEN ;
: GS-FT-CHECK-TICK ( tick -- ) DUP 0< SWAP GS-NEVER >= OR IF GS-FT-BAD-DATA THROW THEN ;
: GS-FT-OPEN-READ ( record -- ) 8 GS-FT-FIELD @ IF GS-FT-GATE-ERROR THROW THEN ;
: GS-FT-CURRENT { record -- offsets count }
 record 6 GS-FT-FIELD @ IF record 4 GS-FT-FIELD @ record 5 GS-FT-FIELD @
 ELSE record 2 GS-FT-FIELD @ record 3 GS-FT-FIELD @ THEN ;
: GS-FT-PERIOD@ ( handle -- period ) GS-FT-RECORD 1 GS-FT-FIELD @ ;
: GS-FT-DIRTY? ( handle -- flag ) GS-FT-RECORD 6 GS-FT-FIELD @ ;
: GS-FT-WRITE-PROTECT? ( handle -- flag ) GS-FT-RECORD 7 GS-FT-FIELD @ ;
: GS-FT-WRITE-PROTECT! { flag handle | record -- }
 handle GS-FT-RECORD TO record record GS-FT-OPEN-READ
 flag 0<> record 7 GS-FT-FIELD ! ;
: GS-FT-COUNT@ ( handle -- count ) GS-FT-RECORD DUP GS-FT-OPEN-READ GS-FT-CURRENT NIP ;
: GS-FT-OFFSET@ { index handle | record offsets count -- offset }
 handle GS-FT-RECORD TO record record GS-FT-OPEN-READ
 record GS-FT-CURRENT TO count TO offsets
 index 0< index count >= OR IF GS-FT-BAD-DATA THROW THEN offsets index CELLS + @ ;
: GS-FT-CHECK-NEW { offsets count period | previous value -- }
 1 CELLS 8 <> period 0<= OR period GS-NEVER >= OR
 count 0< OR count GS-FT-MAX-OFFSETS > OR IF GS-FT-BAD-DATA THROW THEN
 -1 TO previous count 0 ?DO
  offsets I CELLS + @ TO value
  value 0< value period >= OR value previous <= OR IF GS-FT-BAD-DATA THROW THEN
  value TO previous
 LOOP ;
\ Offsets are already strictly ascending inside a valid period.
: GS-FT-NEW-ORDERED { offsets count period | record base -- handle }
 0 TO record GS-FT-MAX-HANDLES 0 DO
  GS-FT-RECORDS I GS-FT-RECORD-CELLS * CELLS + DUP @ 0= IF TO record LEAVE ELSE DROP THEN
 LOOP record 0= GS-FT-NEXT-HANDLE @ GS-NEVER 1- >= OR IF GS-FT-CAPACITY THROW THEN
 0 TO base count IF count CELLS GS-FT-ALLOC TO base offsets base count CELLS MOVE THEN
 record GS-FT-RECORD-CELLS CELLS ERASE
 1 GS-FT-NEXT-HANDLE +! GS-FT-NEXT-HANDLE @ record !
 period record 1 GS-FT-FIELD ! base record 2 GS-FT-FIELD ! count record 3 GS-FT-FIELD !
 record @ ;
: GS-FT-NEW { offsets count period -- handle }
 offsets count period GS-FT-CHECK-NEW offsets count period GS-FT-NEW-ORDERED ;
: GS-FT-ABORT-RECORD { record -- }
 record 11 GS-FT-FIELD @ GS-FT-FREE-MEM
 0 record 11 GS-FT-FIELD ! 0 record 12 GS-FT-FIELD ! 0 record 13 GS-FT-FIELD !
 FALSE record 8 GS-FT-FIELD ! ;
: GS-FT-ABORT ( handle -- ) GS-FT-RECORD GS-FT-ABORT-RECORD ;
: GS-FT-FREE { handle | record -- }
 handle GS-FT-RECORD TO record record GS-FT-ABORT-RECORD
 record 2 GS-FT-FIELD @ GS-FT-FREE-MEM record 4 GS-FT-FIELD @ GS-FT-FREE-MEM
 record 14 GS-FT-FIELD @ GS-FT-FREE-MEM record GS-FT-RECORD-CELLS CELLS ERASE ;
: GS-FT-NEXT { after handle | record offsets count period phase low high middle gap -- tick }
 after GS-FT-CHECK-TICK handle GS-FT-RECORD TO record record GS-FT-OPEN-READ
 record GS-FT-CURRENT TO count TO offsets count 0= IF GS-NEVER EXIT THEN
 record 1 GS-FT-FIELD @ TO period after period MOD TO phase
 0 TO low count TO high
 BEGIN low high < WHILE low high + 2 / TO middle
  offsets middle CELLS + @ phase <= IF middle 1+ TO low ELSE middle TO high THEN
 REPEAT
 low count < IF offsets low CELLS + @ phase - TO gap
 ELSE period phase - offsets @ + TO gap THEN
 gap GS-NEVER after - >= IF GS-NEVER ELSE after gap + THEN ;
: GS-FT-BEGIN { tick handle | record pending -- }
 tick GS-FT-CHECK-TICK handle GS-FT-RECORD TO record record GS-FT-OPEN-READ
 record 7 GS-FT-FIELD @ IF GS-FT-WRITE-PROTECTED THROW THEN
 GS-FT-MAX-OFFSETS CELLS GS-FT-ALLOC TO pending
 pending record 11 GS-FT-FIELD ! 0 record 12 GS-FT-FIELD ! 0 record 13 GS-FT-FIELD !
 tick record 9 GS-FT-FIELD ! tick record 10 GS-FT-FIELD ! TRUE record 8 GS-FT-FIELD ! ;
: GS-FT-PENDING@ { index record -- tick }
 record 11 GS-FT-FIELD @ record 13 GS-FT-FIELD @ index + GS-FT-MAX-OFFSETS MOD CELLS + @ ;
: GS-FT-WRITE-CHECK { tick record -- }
 tick GS-FT-CHECK-TICK
 record 8 GS-FT-FIELD @ 0= IF GS-FT-GATE-ERROR THROW THEN
 record 7 GS-FT-FIELD @ IF GS-FT-WRITE-PROTECTED THROW THEN
 tick record 10 GS-FT-FIELD @ < IF GS-FT-BAD-DATA THROW THEN ;
: GS-FT-PULSE { tick handle | record period cutoff count head -- }
 handle GS-FT-RECORD TO record tick record GS-FT-WRITE-CHECK
 record 12 GS-FT-FIELD @ TO count
 count IF count 1- record GS-FT-PENDING@ tick = IF EXIT THEN THEN
 record 1 GS-FT-FIELD @ TO period tick period - 0 MAX TO cutoff
 BEGIN count 0> IF 0 record GS-FT-PENDING@ cutoff < ELSE FALSE THEN WHILE
  record 13 GS-FT-FIELD @ 1+ GS-FT-MAX-OFFSETS MOD record 13 GS-FT-FIELD !
  count 1- TO count count record 12 GS-FT-FIELD !
 REPEAT
 count GS-FT-MAX-OFFSETS >= IF GS-FT-CAPACITY THROW THEN
 record 13 GS-FT-FIELD @ count + GS-FT-MAX-OFFSETS MOD TO head
 tick record 11 GS-FT-FIELD @ head CELLS + !
 count 1+ record 12 GS-FT-FIELD ! tick record 10 GS-FT-FIELD ! ;
: GS-FT-SAME? { left lcount right rcount -- same }
 lcount rcount <> IF FALSE EXIT THEN
 lcount 0 ?DO left I CELLS + @ right I CELLS + @ <> IF FALSE UNLOOP EXIT THEN LOOP TRUE ;
: GS-FT-KEEP-OLD? { offset start duration period -- keep }
 duration period >= IF FALSE EXIT THEN
 offset start >= IF offset start - ELSE period start - offset + THEN duration >= ;
: GS-FT-STAGE-APPEND { value record | count stage -- }
 record 15 GS-FT-FIELD @ TO count record 14 GS-FT-FIELD @ TO stage
 count IF stage count 1- CELLS + @ value = IF EXIT THEN THEN
 count GS-FT-MAX-OFFSETS >= IF GS-FT-CAPACITY THROW THEN
 value stage count CELLS + ! count 1+ record 15 GS-FT-FIELD ! ;
: GS-FT-BUILD-END { tick record | old oldcount period start duration cutoff first pcount pivot
                                  previous value index oldindex pendingindex oldvalue pendingvalue capacity -- }
 record GS-FT-CURRENT TO oldcount TO old record 1 GS-FT-FIELD @ TO period
 record 9 GS-FT-FIELD @ TO start tick start - TO duration start period MOD TO start
 tick period - 0 MAX TO cutoff 0 TO first record 12 GS-FT-FIELD @ TO pcount
 BEGIN first pcount < IF first record GS-FT-PENDING@ cutoff < ELSE FALSE THEN WHILE first 1+ TO first REPEAT
 pcount first - TO pcount 0 TO pivot -1 TO previous
 pcount 0 ?DO first I + record GS-FT-PENDING@ period MOD TO value
  value previous < IF I TO pivot LEAVE THEN value TO previous LOOP
 oldcount pcount + 1 MAX TO capacity
 capacity CELLS GS-FT-ALLOC record 14 GS-FT-FIELD ! 0 record 15 GS-FT-FIELD !
 0 TO oldindex 0 TO pendingindex
 BEGIN oldindex oldcount < pendingindex pcount < OR WHILE
  GS-NEVER TO oldvalue
  BEGIN oldindex oldcount < IF
   old oldindex CELLS + @ start duration period GS-FT-KEEP-OLD? 0= ELSE FALSE THEN WHILE
   oldindex 1+ TO oldindex
  REPEAT
  oldindex oldcount < IF old oldindex CELLS + @ TO oldvalue THEN
  GS-NEVER TO pendingvalue pendingindex pcount < IF
   pivot pendingindex + pcount MOD first + record GS-FT-PENDING@ period MOD TO pendingvalue
  THEN
  oldvalue GS-NEVER = pendingvalue GS-NEVER = AND IF EXIT THEN
  oldvalue pendingvalue <= IF oldvalue record GS-FT-STAGE-APPEND oldindex 1+ TO oldindex
  ELSE pendingvalue record GS-FT-STAGE-APPEND pendingindex 1+ TO pendingindex THEN
 REPEAT ;
: GS-FT-END { tick handle | record error old oldcount stage count -- }
 handle GS-FT-RECORD TO record tick record GS-FT-WRITE-CHECK
 tick record ['] GS-FT-BUILD-END CATCH TO error
 error IF 2DROP record 14 GS-FT-FIELD @ GS-FT-FREE-MEM
  0 record 14 GS-FT-FIELD ! 0 record 15 GS-FT-FIELD ! error THROW THEN
 record 14 GS-FT-FIELD @ TO stage record 15 GS-FT-FIELD @ TO count
 record GS-FT-CURRENT TO oldcount TO old
 stage count old oldcount GS-FT-SAME? 0= IF
  record 4 GS-FT-FIELD @ GS-FT-FREE-MEM
  stage count record 2 GS-FT-FIELD @ record 3 GS-FT-FIELD @ GS-FT-SAME? IF
   0 record 4 GS-FT-FIELD ! 0 record 5 GS-FT-FIELD ! FALSE record 6 GS-FT-FIELD !
  ELSE stage record 4 GS-FT-FIELD ! count record 5 GS-FT-FIELD !
   TRUE record 6 GS-FT-FIELD ! 0 TO stage THEN
 THEN
 stage GS-FT-FREE-MEM 0 record 14 GS-FT-FIELD ! 0 record 15 GS-FT-FIELD !
 record GS-FT-ABORT-RECORD ;
: GS-FT-IO-CHECK ( ior -- ) DUP GS-FT-LAST-IOR ! IF GS-FT-FILE-IO THROW THEN ;
: GS-FT-LE64! { value address -- } 8 0 DO value I 8 * RSHIFT 255 AND address I + C! LOOP ;
: GS-FT-LE64@ { address -- value } 0 8 0 DO address I + C@ I 8 * LSHIFT OR LOOP ;
: GS-FT-EXPORT { file handle | record offsets count -- }
 handle GS-FT-RECORD TO record record GS-FT-OPEN-READ record GS-FT-CURRENT TO count TO offsets
 GS-FT-MAGIC GS-FT-IO-BUFFER 8 MOVE
 record 1 GS-FT-FIELD @ GS-FT-IO-BUFFER 8 + GS-FT-LE64!
 count GS-FT-IO-BUFFER 16 + GS-FT-LE64!
 GS-FT-IO-BUFFER 24 file WRITE-FILE GS-FT-IO-CHECK
 count 0 ?DO offsets I CELLS + @ GS-FT-IO-BUFFER GS-FT-LE64!
  GS-FT-IO-BUFFER 8 file WRITE-FILE GS-FT-IO-CHECK LOOP ;
: GS-FT-READ-EXACT { address length file -- }
 address length file READ-FILE GS-FT-IO-CHECK length <> IF GS-FT-BAD-DATA THROW THEN ;
: GS-FT-READ-ARRAY { file offsets count -- }
 count 0 ?DO GS-FT-IO-BUFFER 8 file GS-FT-READ-EXACT
  GS-FT-IO-BUFFER GS-FT-LE64@ offsets I CELLS + ! LOOP
 GS-FT-IO-BUFFER 1 file READ-FILE GS-FT-IO-CHECK IF GS-FT-BAD-DATA THROW THEN ;
: GS-FT-IMPORT { file | period count offsets error handle -- handle }
 GS-FT-IO-BUFFER 24 file GS-FT-READ-EXACT
 8 0 DO GS-FT-IO-BUFFER I + C@ GS-FT-MAGIC I + C@ <> IF GS-FT-BAD-DATA THROW THEN LOOP
 GS-FT-IO-BUFFER 8 + GS-FT-LE64@ TO period GS-FT-IO-BUFFER 16 + GS-FT-LE64@ TO count
 period 0<= period GS-NEVER >= OR count 0< OR count GS-FT-MAX-OFFSETS > OR IF GS-FT-BAD-DATA THROW THEN
 0 TO offsets count IF count CELLS GS-FT-ALLOC TO offsets THEN
 file offsets count ['] GS-FT-READ-ARRAY CATCH TO error
 error IF DROP 2DROP offsets GS-FT-FREE-MEM error THROW THEN
 offsets count period ['] GS-FT-NEW CATCH TO error
 error IF DROP 2DROP offsets GS-FT-FREE-MEM error THROW THEN
 TO handle offsets GS-FT-FREE-MEM handle ;
BASE !
