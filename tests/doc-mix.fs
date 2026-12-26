\ Mixed DOC samples against values worked out by hand from DOC_REFERENCE.md. Only generated waves.
\ A slot is 16 ticks and the first one is at tick 16, so voice V is visited at 16 * (V + 1) and then once
\ per scan of N + 2 slots. A mix bin starts every 544 ticks and holds the output of the latest visit.
\ Nothing here calls the engine for an expected value: both engines sharing a mistake must still fail.
INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL
VARIABLE DM-CHECKS VARIABLE DM-CASE VARIABLE DM-BIN VARIABLE DM-SOUNDING
600 CONSTANT DM-BINS
: DM= ( actual expected -- )
 2DUP <> IF ." DOC-MIX case/bin/expected/got " DM-CASE @ . DM-BIN @ . . . CR -4986 THROW THEN 2DROP 1 DM-CHECKS +! ;
\ Two 256 byte waves without a zero: A at page 64, B at page 80.
: DM-A ( i -- sample ) 200 MOD 1+ ;
: DM-B ( i -- sample ) 150 MOD 255 SWAP - ;
: DM-LEVEL ( sample volume -- n ) 256 * SWAP 128 - * ; \ straight levels: 256 for each volume step
: DM-REG ( byte register -- ) GS-DOC-REG! ;
: DM-INIT { stepwise -- }
 GS-TIME-RESET GS-BUS-RESET GS-MMU-RESET stepwise GS-DOC-STEPWISE ! FALSE GS-DOC-MEASURED! GS-DOC-POWER-ON 0 GS-DOC-IRQ-XT ! GS-DOC-ATTACH
 GS-DOC-RAM 65536 128 FILL 256 0 DO I DM-A 16384 I + GS-DOC-RAM + C! I DM-B 20480 I + GS-DOC-RAM + C! LOOP
 32 0 DO 1 160 I + DM-REG LOOP
 GS-DOC-MIX-BUFFER GS-DOC-MIX-BINS CELLS ERASE TRUE GS-DOC-MIX-ON ! ;
: DM-VOICE { page freq volume control voice -- } \ freq 512 moves one byte per visit
 freq 255 AND voice DM-REG freq 8 RSHIFT 32 voice + DM-REG volume 64 voice + DM-REG
 page 128 voice + DM-REG 0 192 voice + DM-REG control 160 voice + DM-REG ;
: DM-START ( voices -- ) 1- 2* 225 DM-REG ; \ the scan begins with this write
: DM-TO { step | end -- } \ in one go, or in small unequal pieces
 DM-BINS 544 * TO end
 BEGIN GS-TICKS @ end < WHILE GS-TICKS @ step + end MIN GS-TICKS ! GS-DOC-SYNC REPEAT ;
: DM-VISIT { bin voice voices | at -- visit } \ latest visit at the start of the bin, -1 for none
 bin 544 * voice 1+ 16 * - TO at at 0< IF -1 ELSE at voices 2 + 16 * / THEN ;
\ Expected output of each case, summed over its voices, at one bin.
: DM-RAMP { bin | n -- level } bin 5 32 DM-VISIT TO n n 0< IF 0 ELSE n 256 MOD DM-A 100 DM-LEVEL THEN ;
: DM-TWO { bin | n -- level } \ voice 0 at half speed and full volume, voice 31 at three times the speed
 bin 0 32 DM-VISIT TO n n 0< IF 0 EXIT THEN n 2/ 256 MOD DM-A 255 DM-LEVEL
 bin 31 32 DM-VISIT 3 * 256 MOD DM-B 40 DM-LEVEL + ;
: DM-SHORT-SCAN { bin | n -- level } bin 1 2 DM-VISIT TO n n 0< IF 0 ELSE n 256 MOD DM-B 90 DM-LEVEL THEN ;
: DM-ONE-SHOT { bin | n -- level } bin 4 32 DM-VISIT TO n n 0 256 WITHIN IF n DM-A 200 DM-LEVEL ELSE 0 THEN ;
: DM-ZERO-END { bin | n -- level } bin 4 32 DM-VISIT TO n n 0 40 WITHIN IF n DM-A 200 DM-LEVEL ELSE 0 THEN ;
\ The even voice hands over within the scan of its last sample; the way back costs one silent visit.
: DM-SWAP { bin | n -- level }
 bin 4 32 DM-VISIT TO n 0
 n 0 256 WITHIN IF n DM-A 200 DM-LEVEL + THEN
 n 255 511 WITHIN IF n 255 - DM-B 70 DM-LEVEL + THEN
 n 512 >= IF n 512 - DM-A 200 DM-LEVEL + THEN ;
\ Sync: the end of voice 2 at visit 255, 511, ... restarts voice 3 before its visit in the same scan.
: DM-SYNC { bin | n -- level }
 bin 2 32 DM-VISIT TO n n 0< IF 0 EXIT THEN n 256 MOD DM-A 60 DM-LEVEL
 n 255 < IF n ELSE n 1+ 256 MOD THEN 2/ DM-B 50 DM-LEVEL + ;
\ Amplitude modulation: voice 1 is the volume of voice 2 and is not heard itself.
: DM-AM { bin | n -- level } bin 2 32 DM-VISIT TO n n 0< IF 0 ELSE n 256 MOD DUP DM-B SWAP DM-A DM-LEVEL THEN ;
: DM-AM-SHORT { bin | n -- level } bin 2 3 DM-VISIT TO n n 0< IF 0 ELSE n 256 MOD DUP DM-B SWAP DM-A DM-LEVEL THEN ;
\ Measured levels, worked out from the published formula: volume 25, 90 and 255. The top voice counts 3 times.
: DM-MEASURED { bin | n -- level }
 bin 0 32 DM-VISIT TO n n 0< IF 0 EXIT THEN n 256 MOD DM-A 128 - 409 *
 n 256 MOD DM-B 128 - DUP 16538 * SWAP 65280 * + + ;
: DM-TOP { bin | n -- level } bin 31 32 DM-VISIT TO n n 0< IF 0 ELSE n 256 MOD DM-A 128 - 16538 * 3 * THEN ;
: DM-TOP-SHORT { bin | n -- level } bin 1 2 DM-VISIT TO n n 0< IF 0 ELSE n 256 MOD DM-B 128 - 3585 * 3 * THEN ;
\ Three voices: the modulated voice 2 is the top one. Its volume follows voice 1, a constant 90 here.
: DM-TOP-AM { bin | n -- level } bin 2 3 DM-VISIT TO n n 0< IF 0 ELSE n 256 MOD DM-B 128 - 16538 * 3 * THEN ;
: DM-SILENT ( bin -- level ) DROP 0 ;
: DM-SETUP ( case -- expected-xt )
 CASE
  0 OF 64 512 100 0 5 DM-VOICE 32 DM-START ['] DM-RAMP ENDOF
  1 OF 64 256 255 0 0 DM-VOICE 80 1536 40 0 31 DM-VOICE 80 512 0 0 7 DM-VOICE 32 DM-START ['] DM-TWO ENDOF
  2 OF 80 512 90 0 1 DM-VOICE 2 DM-START ['] DM-SHORT-SCAN ENDOF
  3 OF 64 512 200 2 4 DM-VOICE 32 DM-START ['] DM-ONE-SHOT ENDOF
  4 OF 0 GS-DOC-RAM 16424 + C! 64 512 200 0 4 DM-VOICE 32 DM-START ['] DM-ZERO-END ENDOF
  5 OF 64 512 200 6 4 DM-VOICE 80 512 70 7 5 DM-VOICE 32 DM-START ['] DM-SWAP ENDOF
  6 OF 64 512 60 4 2 DM-VOICE 80 256 50 0 3 DM-VOICE 32 DM-START ['] DM-SYNC ENDOF
  7 OF 64 512 255 4 1 DM-VOICE 80 512 77 0 2 DM-VOICE 32 DM-START ['] DM-AM ENDOF
  8 OF 64 512 255 4 1 DM-VOICE 80 512 77 0 2 DM-VOICE 3 DM-START ['] DM-AM-SHORT ENDOF
  9 OF 64 512 255 4 1 DM-VOICE 80 512 77 1 2 DM-VOICE 32 DM-START ['] DM-SILENT ENDOF
  10 OF 64 512 255 4 31 DM-VOICE 32 DM-START ['] DM-SILENT ENDOF
  11 OF TRUE GS-DOC-MEASURED! 64 512 25 0 0 DM-VOICE 80 512 90 0 4 DM-VOICE 80 512 255 0 30 DM-VOICE
   64 512 0 0 7 DM-VOICE 32 DM-START ['] DM-MEASURED ENDOF
  12 OF TRUE GS-DOC-MEASURED! 64 512 90 0 31 DM-VOICE 32 DM-START ['] DM-TOP ENDOF
  13 OF TRUE GS-DOC-MEASURED! 80 512 40 0 1 DM-VOICE 2 DM-START ['] DM-TOP-SHORT ENDOF
  14 OF TRUE GS-DOC-MEASURED! GS-DOC-RAM 24576 + 256 90 FILL 96 512 255 4 1 DM-VOICE 80 512 77 0 2 DM-VOICE
   3 DM-START ['] DM-TOP-AM ENDOF
 ENDCASE ;
15 CONSTANT DM-CASES
: DM-COMPARE { expected -- }
 0 DM-SOUNDING !
 DM-BINS 0 DO I DM-BIN ! GS-DOC-MIX-BUFFER I CELLS + @ DUP IF 1 DM-SOUNDING +! THEN I expected EXECUTE DM= LOOP
 -1 DM-BIN ! DM-SOUNDING @ 0> expected ['] DM-SILENT <> DM= ;
: DM-RUN { | step expected -- }
 -1 DUP DM-CASE ! DM-BIN ! GS-DOC-MEASURED @ TRUE DM= GS-DOC-LEVELS 90 CELLS + @ 16538 DM= \ the default
 DM-CASES 0 DO I DM-CASE !
  2 0 DO 2 0 DO
   J NEGATE DM-INIT DM-CASE @ DM-SETUP TO expected I IF 1009 ELSE DM-BINS 544 * THEN TO step
   step DM-TO expected DM-COMPARE
   \ the halted voice keeps the volume it was given
   DM-CASE @ 9 = IF 66 GS-DOC-REG@ 77 DM= THEN
  LOOP LOOP LOOP
 FALSE GS-DOC-STEPWISE ! FALSE GS-DOC-MIX-ON ! TRUE GS-DOC-MEASURED! DEPTH 0 DM=
 ." DOC-LEVELS" 256 0 DO GS-DOC-MEASURED-LEVELS I CELLS + @ . LOOP CR
 ." DOC-MIX-CHECKS " DM-CHECKS @ . CR ." DOC-MIX-PASS" CR ;
DM-RUN BYE
