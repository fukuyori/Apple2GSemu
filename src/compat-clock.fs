\ Independent implementation from the functional reference-comparison document.
\ 14M units. Phase is a compatibility observation, not a proven ROM01 circuit.
VARIABLE GS-CC-LAST-REQUEST
: GS-CC-REQUEST ( now -- counter ) 1+ 50 / ;
: GS-CC-SLOW { now | phase boundary -- end }
  now 912 MOD TO phase now phase - TO boundary
  phase 588 > IF
    phase 604 <= IF 604 ELSE phase 604 - 13 + 14 / 14 * 604 + THEN
  ELSE phase 13 + 14 / 14 * THEN
  DUP 588 = IF 16 ELSE 14 THEN + boundary + ;
: GS-CC-MULTI { now n class | request pending -- goal }
  n 0= IF now EXIT THEN
  class 0= IF
    now n 1- 5 * + GS-CC-REQUEST GS-CC-LAST-REQUEST ! now n 5 * + EXIT
  THEN
  n 0 DO
    now GS-CC-REQUEST TO request request GS-CC-LAST-REQUEST @ > TO pending
    request GS-CC-LAST-REQUEST !
    class 3 = IF now 5 + pending IF 5 + THEN TO now
    ELSE now GS-CC-SLOW TO now THEN
  LOOP now ;
: GS-COMPAT-END ( now n class -- goal )
  OVER 0= IF 2DROP EXIT THEN
  OVER 1 = IF
    NIP DUP 0= IF DROP DUP GS-CC-REQUEST GS-CC-LAST-REQUEST ! 5 + EXIT THEN
    3 = IF
      DUP GS-CC-REQUEST DUP GS-CC-LAST-REQUEST @ > SWAP GS-CC-LAST-REQUEST !
      IF 10 ELSE 5 THEN + EXIT
    THEN
    DUP GS-CC-REQUEST GS-CC-LAST-REQUEST ! GS-CC-SLOW EXIT
  THEN GS-CC-MULTI ;
