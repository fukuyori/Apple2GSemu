\ Compare optimized clocks with the preserved pre-optimization project algorithm.
VOCABULARY GS ALSO GS DEFINITIONS
INCLUDE src/timing.fs
INCLUDE src/compat-clock.fs
VARIABLE TO-REF-LAST VARIABLE TO-CHECKS
: TO= ( actual expected -- ) 2DUP <> IF ." TIMING mismatch " SWAP . . CR -1 THROW THEN
  2DROP 1 TO-CHECKS +! ;
: TO-REF-SLOW { now | phase boundary -- end }
 now 912 MOD TO phase now phase - TO boundary
 phase 588 > IF
 phase 604 <= IF 604 ELSE phase 604 - 13 + 14 / 14 * 604 + THEN
 ELSE phase 13 + 14 / 14 * THEN
 DUP 588 = IF 16 ELSE 14 THEN + boundary + ;
: TO-REF-END { now n class | request pending -- goal }
 n 0= IF now EXIT THEN
 class 0= IF now n 1- 5 * + 1+ 50 / TO-REF-LAST ! now n 5 * + EXIT THEN
 n 0 DO
  now 1+ 50 / TO request request TO-REF-LAST @ > TO pending request TO-REF-LAST !
  class 3 = IF now 5 + pending IF 5 + THEN TO now ELSE now TO-REF-SLOW TO now THEN
 LOOP now ;
: TO-CASE { now n class previous | expected -- }
 previous TO-REF-LAST ! previous GS-CC-LAST-REQUEST !
 now n class TO-REF-END TO expected now n class GS-COMPAT-END expected TO=
 GS-CC-LAST-REQUEST @ TO-REF-LAST @ TO= ;
: TO-MATRIX
 1826 0 DO 9 0 DO 4 0 DO
   K J I 0 TO-CASE
   K J I K 1+ 50 / TO-CASE
  LOOP LOOP LOOP ;
VARIABLE TO-EVENTS
VARIABLE TO-HOOK-CALLS
: TO-EVENT 1 TO-EVENTS +! ;
: TO-ERR-EVENT -4530 THROW ;
: TO-REENTER 1 0 GS-TICK ;
: TO-NEG -1 0 GS-TICK ;
: TO-BAD-CLASS 1 4 GS-TICK ;
: TO-TICK-ZERO 0 0 GS-TICK ;
: TO-TICK-ONE 1 0 GS-TICK ;
: TO-CUSTOM { now n class -- goal } now n 7 * + class + ;
: TO-HOOK-COUNT { now n class -- goal }
 1 TO-HOOK-CALLS +! now n 7 * + class + ;
: TO-HOOK-ERROR DROP 2DROP -4531 THROW ;
: TO-SCHEDULER
 GS-TIME-RESET 0 TO-EVENTS !
 0 ['] TO-EVENT GS-EVENT-AT DROP 0 0 GS-TICK TO-EVENTS @ 1 TO=
 GS-CYCLES @ 0 TO= GS-TICKS @ 0 TO=
 ['] TO-NEG CATCH GS-BAD-TIME TO= ['] TO-BAD-CLASS CATCH GS-BAD-TIME TO=
 GS-TIME-RESET 0 ['] TO-ERR-EVENT GS-EVENT-AT DROP
 ['] TO-TICK-ZERO CATCH -4530 TO= GS-DISPATCHING @ 0 TO=
 1 0 GS-TICK GS-TICKS @ 1 TO=
 GS-TIME-RESET 1 ['] TO-REENTER GS-EVENT-AT DROP
 ['] TO-TICK-ONE CATCH GS-BAD-TIME TO= GS-DISPATCHING @ 0 TO=
 GS-TIME-RESET ['] TO-CUSTOM GS-CLOCK-XT !
 2 1 GS-TICK GS-TICKS @ 15 TO= GS-CYCLES @ 2 TO=
 GS-TIME-RESET 0 TO-HOOK-CALLS ! ['] TO-HOOK-COUNT GS-CLOCK-XT !
 0 0 GS-TICK TO-HOOK-CALLS @ 1 TO= GS-CYCLES @ 0 TO= GS-TICKS @ 0 TO=
 GS-TIME-RESET ['] TO-HOOK-ERROR GS-CLOCK-XT !
 ['] TO-TICK-ONE CATCH -4531 TO= GS-CYCLES @ 0 TO= GS-TICKS @ 0 TO=
 GS-DISPATCHING @ 0 TO=
 GS-TIME-RESET 1 0 GS-TICK GS-TICKS @ 1 TO= ;
TO-MATRIX TO-SCHEDULER
: TO-STACK DEPTH 0 TO= ; TO-STACK
TO-CHECKS @ . ." TIMING-OPTIMIZATION-PASS" CR BYE
