\ Exhaustive 8-bit arithmetic oracle: integer addition/subtraction and range tests.
\ Valid packed BCD is compared with integer decimal arithmetic, not nibble correction.
INCLUDE src/apple2gs.fs
ALSO GS DEFINITIONS
DECIMAL
VARIABLE AR-COUNT
: AR= 2DUP <> IF ." ARITH actual/expected " SWAP . . CR -1 THROW THEN 2DROP 1 AR-COUNT +! ;
: AR-BCD ( n -- packed ) 10 /MOD 16 * + ;
: AR-SIGNED ( n -- n ) DUP 128 >= IF 256 - THEN ;
: AR-STEP { a b carry opcode decimalMode | difference expected actual flagCarry flagOverflow signedSum -- }
  $AB00 a OR GS-A ! $34 carry OR decimalMode IF 8 OR THEN GS-P !
  $1000 GS-PC ! opcode $1000 GS-BUS-POKE b $1001 GS-BUS-POKE
  CPU-STEP
  opcode $69 = IF a b + carry + TO difference ELSE a b - 1 carry - - TO difference THEN
  decimalMode IF
    a 16 / 10 * a 15 AND + TO a
    b 16 / 10 * b 15 AND + TO b
    opcode $69 = IF a b + carry + TO difference ELSE a b - 1 carry - - TO difference THEN
    opcode $69 = IF difference 100 >= ELSE difference 0>= THEN TO flagCarry
    difference DUP 0< IF 100 + THEN 100 MOD AR-BCD TO expected
  ELSE
    opcode $69 = IF difference 255 > ELSE difference 0>= THEN TO flagCarry
    difference 255 AND TO expected
    opcode $69 = IF a AR-SIGNED b AR-SIGNED + carry + ELSE a AR-SIGNED b AR-SIGNED - 1 carry - - THEN TO signedSum
    signedSum -128 < signedSum 127 > OR TO flagOverflow
    GS-P @ 64 AND 0<> flagOverflow AR=
  THEN
  GS-A @ $AB00 expected OR AR=
  GS-P @ 1 AND 0<> flagCarry AR=
  GS-P @ 130 AND expected 128 AND expected 0= IF 2 OR THEN AR= ;
: AR-RUN
  GS-BUS-TEST-RAM CPU-POWER-ON 1 GS-E ! 0 GS-PBR !
  256 0 DO 256 0 DO 2 0 DO
    K J I $69 FALSE AR-STEP K J I $E9 FALSE AR-STEP
  LOOP LOOP LOOP
  100 0 DO 100 0 DO 2 0 DO
    K AR-BCD J AR-BCD I $69 TRUE AR-STEP
    K AR-BCD J AR-BCD I $E9 TRUE AR-STEP
  LOOP LOOP LOOP
  ." CPU-ARITHMETIC-ASSERTIONS " AR-COUNT @ . CR ." CPU-ARITHMETIC-PASS" CR ;
AR-RUN
BYE
