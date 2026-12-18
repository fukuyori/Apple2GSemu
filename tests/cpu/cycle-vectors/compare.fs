CREATE CV-ACT 320 CELLS ALLOT CREATE CV-EXP 320 CELLS ALLOT
VARIABLE CV-ACT-N VARIABLE CV-EXP-N VARIABLE CV-CASE VARIABLE CV-CASE-FAIL
VARIABLE CV-MISMATCHES VARIABLE CV-CASES-FAILED
: CV= { actual expected field -- }
 actual expected <> IF
 ." MISMATCH " CV-CASE @ . field . actual . expected . CR
 1 CV-MISMATCHES +! TRUE CV-CASE-FAIL ! THEN ;
: CV-TRACE { address value writing cycle tick | base -- }
 CV-ACT-N @ 64 >= IF -4550 THROW THEN
 CV-ACT CV-ACT-N @ 5 * CELLS + TO base
 address base ! value base CELL+ ! writing base 2 CELLS + !
 cycle base 3 CELLS + ! tick base 4 CELLS + ! 1 CV-ACT-N +! ;
: CV-COMPARE
 CV-ACT-N @ CV-EXP-N @ 12 CV=
 CV-ACT-N @ CV-EXP-N @ MIN 5 * 0 DO
 CV-ACT I CELLS + @ CV-EXP I CELLS + @ I 100 + CV=
 LOOP ;
: CV-CASE-DONE CV-CASE-FAIL @ IF 1 CV-CASES-FAILED +! THEN ;
