\ Optional ROM01 MCU backend. Load after src/apple2gs.fs in vocabulary GS.
INCLUDE src/mcu/cpu.fs
INCLUDE src/adb-glu.fs
INCLUDE src/mcu/machine.fs
INCLUDE src/mcu/fast.fs
\ Board reset needs a machine-wide reset contract. Stop at the next host
\ instruction boundary rather than silently running through an asserted line.
-4623 CONSTANT GS-MCU-HOST-RESET-REQUIRED
: GS-MCU-HOST-GUARD ( -- )
 GS-MCU-RESET-PENDING @ GS-MCU-RESET-LINE @ OR IF
  GS-MCU-HOST-RESET-REQUIRED THROW THEN ;
\ Explicit alternative to the strict guard, called outside event dispatch.
\ FALSE means this bounded opportunity serviced reset, not a CPU instruction.
: GS-MCU-HOST-BOUNDARY ( -- runnable? )
 GS-DISPATCHING @ IF GS-BAD-TIME THROW THEN
 GS-MCU-RESET-PENDING @ IF
  FALSE GS-MCU-RESET-PENDING !
  ['] GS-MACHINE-HOST-RESET CATCH ?DUP IF
   TRUE GS-MCU-RESET-PENDING ! THROW
  THEN
  TRUE GS-MCU-HOST-RESET-ACTIVE ! 1 GS-MCU-HOST-RESET-COUNT +!
 THEN
 GS-MCU-RESET-LINE @ IF
  \ Clock/event progress only: there is no bus access or opcode fetch.
  1 CPU-IDLE FALSE EXIT
 THEN
 GS-MCU-HOST-RESET-ACTIVE @ IF
  CPU-RESET GS-MACHINE-IRQ-SYNC
  FALSE GS-MCU-HOST-RESET-ACTIVE ! 1 GS-MCU-HOST-RESET-RELEASES +!
  FALSE EXIT
 THEN TRUE ;
: GS-MCU-HOST-STEP ( -- ) GS-MCU-HOST-BOUNDARY IF CPU-STEP THEN ;
