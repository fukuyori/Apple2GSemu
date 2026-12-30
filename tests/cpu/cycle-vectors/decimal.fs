\ Comparison words for cpu-decimal of scripts/test_data.py: ADC and SBC with an immediate operand.
INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL
VARIABLE T-CASES VARIABLE T-FAILED VARIABLE T-DECIMAL VARIABLE T-WIDE VARIABLE T-INVALID VARIABLE T-BAD
: T-DIGITS? ( n -- flag ) FALSE SWAP 4 0 DO DUP 15 AND 9 > ROT OR SWAP 4 RSHIFT LOOP DROP ;
: T= ( actual expected -- ) 2DUP <> IF -1 T-BAD ! T-FAILED @ 5 < IF ." MISMATCH case/actual/expected " T-CASES @ . SWAP . . CR ELSE 2DROP THEN ELSE 2DROP THEN ;
: T { a p e pc pbr op low high ra rp rpc | wide at -- }
 pbr 16 LSHIFT TO at
 op at pc OR GS-BUS-POKE low at pc 1+ 65535 AND OR GS-BUS-POKE high at pc 2 + 65535 AND OR GS-BUS-POKE
 e GS-E ! p GS-P ! pc GS-PC ! pbr GS-PBR ! a GS-A ! CPU-NORMALIZE
 e 0= p 32 AND 0= AND TO wide 0 T-BAD ! CPU-STEP
 GS-A @ ra T= GS-P @ rp T= GS-PC @ rpc T=
 1 T-CASES +! T-BAD @ IF 1 T-FAILED +! THEN
 p 8 AND IF 1 T-DECIMAL +! wide IF 1 T-WIDE +! THEN
  wide IF a T-DIGITS? high 8 LSHIFT low OR T-DIGITS? ELSE a 255 AND T-DIGITS? low T-DIGITS? THEN OR IF 1 T-INVALID +! THEN THEN ;
: T-REPORT ." CPU-DECIMAL cases/failed/decimal/wide/invalid " T-CASES @ . T-FAILED @ . T-DECIMAL @ . T-WIDE @ . T-INVALID @ . DEPTH . CR ;
GS-BUS-TEST-RAM CPU-POWER-ON
