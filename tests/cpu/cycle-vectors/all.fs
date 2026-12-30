\ Comparison words for cpu-vectors of scripts/test_data.py: every transfer, register, given byte and the cycle count.
VARIABLE AV-CASE VARIABLE AV-BAD VARIABLE AV-CASES VARIABLE AV-TRANSFERS VARIABLE AV-AT VARIABLE AV-N
VARIABLE AV-FAILED VARIABLE AV-PAIRS VARIABLE AV-SHOWN
CREATE AV-EXPECTED 60000 4 * CELLS ALLOT
: AV= { actual expected field -- } \ field: 0-9 register, 10 count, 11 cycles, 20 memory, 100+ transfer
 actual expected <> IF 1 AV-BAD +! AV-SHOWN @ 40 < IF 1 AV-SHOWN +!
  ." VECTOR-MISMATCH case/field/actual/expected " AV-CASE @ . field . actual . expected . CR THEN THEN ;
: E+ { address value writing cycle | row -- } \ one expected transfer
 AV-N @ 60000 >= IF -4551 THROW THEN AV-N @ 4 * CELLS AV-EXPECTED + TO row 1 AV-N +!
 address row ! value row CELL+ ! writing row 2 CELLS + ! cycle row 3 CELLS + ! ;
: AV-TRACE { address value writing cycle tick | at -- }
 AV-AT @ AV-N @ < IF AV-AT @ 4 * CELLS AV-EXPECTED + TO at
  address at @ 100 AV= value at CELL+ @ 101 AV= writing at 2 CELLS + @ 102 AV=
  cycle at 3 CELLS + @ 103 AV= tick cycle 104 AV= THEN 1 AV-AT +! ;
: AV-START ( case -- ) AV-CASE ! AV-BAD @ AV-PAIRS ! 0 AV-N ! 0 AV-AT ! 0 GS-BUS-TRACE-XT !
 0 GS-WAIT ! 0 GS-STOP ! 0 GS-IRQ ! 0 GS-NMI ! 0 GS-ABORT ! ;
: AV-REGS ( a x y s d dbr pbr pc p e -- )
 GS-E ! GS-P ! GS-PC ! GS-PBR ! GS-DBR ! GS-D ! GS-S ! GS-Y ! GS-X ! GS-A ! CPU-NORMALIZE ;
: AV-GO ( cycles steps -- ) GS-TIME-RESET ['] AV-TRACE GS-BUS-TRACE-XT ! 0 DO CPU-STEP LOOP 0 GS-BUS-TRACE-XT !
 GS-CYCLES @ SWAP 11 AV= AV-AT @ AV-N @ 10 AV= AV-AT @ AV-TRANSFERS +! ;
: AV-FINAL ( a x y s d dbr pbr pc p e -- )
 GS-E @ SWAP 9 AV= GS-P @ SWAP 8 AV= GS-PC @ SWAP 7 AV= GS-PBR @ SWAP 6 AV= GS-DBR @ SWAP 5 AV=
 GS-D @ SWAP 4 AV= GS-S @ SWAP 3 AV= GS-Y @ SWAP 2 AV= GS-X @ SWAP 1 AV= GS-A @ SWAP 0 AV= ;
: M= ( value address -- ) GS-BUS-PEEK SWAP 20 AV= ;
: AV-END ( -- ) 1 AV-CASES +! AV-BAD @ AV-PAIRS @ <> IF 1 AV-FAILED +! THEN ;
: AV-REPORT ( -- ) DEPTH 0 10 AV= ." CPU-VECTORS cases/transfers/failed/mismatches "
 AV-CASES @ . AV-TRANSFERS @ . AV-FAILED @ . AV-BAD @ . CR ;
