\ Optional ROM01 MCU backend. Load after src/apple2gs.fs in vocabulary GS.
INCLUDE src/mcu/cpu.fs
INCLUDE src/adb-glu.fs
INCLUDE src/mcu/machine.fs
\ Board reset needs a machine-wide reset contract. Stop at the next host
\ instruction boundary rather than silently running through an asserted line.
-4623 CONSTANT GS-MCU-HOST-RESET-REQUIRED
: GS-MCU-HOST-GUARD ( -- )
 GS-MCU-RESET-PENDING @ GS-MCU-RESET-LINE @ OR IF
  GS-MCU-HOST-RESET-REQUIRED THROW THEN ;
