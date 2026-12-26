\ C02C (CHARROM) ordinary read: the open bus value, as in MAME. The test mode is not emulated.
\ See docs/C02C_READ.md. No ROM, media or window.
INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL
INCLUDE src/mcu.fs
INCLUDE src/cpu/fast.fs
VARIABLE CR-CHECKS VARIABLE CR-FLOAT VARIABLE CR-FLOATS VARIABLE CR-DEVICES VARIABLE CR-ADDRESS VARIABLE CR-BYTE
: CR= 2DUP <> IF ." C02C expected/got " . . CR -4840 THROW THEN 2DROP 1 CR-CHECKS +! ;
: CR-FLOAT@ ( -- byte ) 1 CR-FLOATS +! CR-FLOAT @ ;
: CR-DOWN@ ( address -- byte ) CR-ADDRESS ! 1 CR-DEVICES +! 165 ;
: CR-DOWN! ( byte address -- ) CR-ADDRESS ! CR-BYTE ! 1 CR-DEVICES +! ;
: CR-INIT ( -- )
 GS-BUS-RESET GS-MMU-RESET ['] CR-FLOAT@ GS-MMU-FLOAT-XT !
 ['] CR-DOWN@ GS-MMU-DEVICE-READ-XT ! ['] CR-DOWN! GS-MMU-DEVICE-WRITE-XT !
 0 CR-FLOATS ! 0 CR-DEVICES ! ;
CREATE CR-BANKS $00C02C , $01C02C , $E0C02C , $E1C02C ,
: CR-BUS { | address -- } \ every value through every bank that has the I/O page
 4 0 DO CR-INIT CR-BANKS I CELLS + @ TO address
  256 0 DO I CR-FLOAT ! address GS-BUS-C@ I CR= LOOP
  CR-FLOATS @ 256 CR= CR-DEVICES @ 0 CR= LOOP ;
: CR-READ $E0C02C GS-BUS-C@ DROP ;
: CR-WRITE 90 $E0C02C GS-BUS-C! ;
: CR-STRICT ( -- )
 CR-INIT 0 GS-MMU-FLOAT-XT ! ['] CR-READ CATCH GS-UNMAPPED CR= \ no video attached: still an error
 CR-INIT CR-WRITE CR-DEVICES @ 1 CR= CR-ADDRESS @ $E0C02C CR= CR-BYTE @ 90 CR= CR-FLOATS @ 0 CR= \ a write goes on to the devices
 CR-INIT ['] GS-NO-IO! GS-MMU-DEVICE-WRITE-XT ! ['] CR-WRITE CATCH GS-UNMAPPED CR=
 \ the neighbours keep their own meaning
 CR-INIT 17 CR-FLOAT ! $E0C02B GS-BUS-C@ 165 CR= CR-ADDRESS @ $E0C02B CR=
 $5A $E0C02D GS-BUS-C! $E0C02D GS-BUS-C@ $5A CR= $E0C06D GS-BUS-C@ 165 CR= CR-ADDRESS @ $E0C06D CR= CR-FLOATS @ 0 CR=
 \ language card shadowing off: ordinary RAM in banks 0 and 1, still I/O in E0
 CR-INIT 17 CR-FLOAT ! 64 $E0C035 GS-BUS-C! $3C $00C02C GS-BUS-C! $00C02C GS-BUS-C@ $3C CR= CR-FLOATS @ 0 CR=
 $E0C02C GS-BUS-C@ 17 CR= ;
CREATE CR-CODE $AF C, $2C C, $C0 C, $E0 C, $EA C, $EA C, \ LDA $E0C02C
: CR-CPU { value slot m8 fast -- } \ one 16 or 8 bit load, on the reference and the fast core
 CR-INIT value CR-FLOAT ! slot $E0C02D GS-BUS-C!
 CR-CODE GS-FAST $021000 + 6 MOVE
 2 GS-PBR ! $1000 GS-PC ! 0 GS-DBR ! 0 GS-D ! $1FF GS-S ! $1234 GS-A ! 0 GS-X ! 0 GS-Y !
 0 GS-E ! m8 IF $24 ELSE 4 THEN GS-P ! 0 GS-WAIT ! 0 GS-STOP ! 0 GS-IRQ ! 0 GS-NMI ! 0 GS-ABORT !
 fast N.ON ! GS-TICKS @ 1+ GS-CPU-RUN-TO
 GS-PC @ $1004 CR= CR-FLOATS @ 1 CR= CR-DEVICES @ 0 CR=
 GS-A @ m8 IF $1200 value OR ELSE slot 8 LSHIFT value OR THEN CR= ;
: CR-CORES ( -- )
 256 0 DO I I 255 XOR FALSE FALSE CR-CPU I I 255 XOR FALSE TRUE CR-CPU
  I 0 TRUE FALSE CR-CPU I 0 TRUE TRUE CR-CPU 5 +LOOP ;
: CR-VIDEO { | byte last changes -- } \ with the scanner attached: the byte the video fetches at that time
 GS-BUS-RESET GS-MMU-RESET GS-VIDEO-TIMING-RESET GS-VIDEO-ATTACH -1 TO last 0 TO changes
 1024 0 DO I 7 * 255 AND GS-SLOW 1024 + I + C! LOOP
 40 0 DO 12345 GS-TICKS +! $C02C GS-MMU-IO@ TO byte byte GS-TICKS @ GS-VIDEO-FLOAT-AT CR=
  byte last <> IF 1 +TO changes byte TO last THEN LOOP changes 10 > TRUE CR= ;
CREATE CR-STATE-CODE $AF C, $68 C, $C0 C, $E1 C, $09 C, $30 C, 0 C, $8F C, $68 C, $C0 C, $E1 C, \ LDA/ORA/STA $E1C068
: CR-STATEREG { value fast -- } \ C069, the upper half of a 16 bit STATEREG access: floats, a write does nothing
 CR-INIT value CR-FLOAT ! CR-STATE-CODE GS-FAST $021000 + 11 MOVE
 2 GS-PBR ! $1000 GS-PC ! 0 GS-DBR ! 0 GS-D ! $1FF GS-S ! 0 GS-A ! 0 GS-X ! 0 GS-Y !
 0 GS-E ! 4 GS-P ! 0 GS-WAIT ! 0 GS-STOP ! 0 GS-IRQ ! 0 GS-NMI ! 0 GS-ABORT ! fast N.ON !
 3 0 DO GS-TICKS @ 1+ GS-CPU-RUN-TO LOOP
 GS-PC @ $100B CR= GS-A @ value 8 LSHIFT 60 OR CR= GS-MMU-STATE @ 60 CR= CR-FLOATS @ 1 CR= CR-DEVICES @ 0 CR= ;
: CR-STATEREGS 256 0 DO I FALSE CR-STATEREG I TRUE CR-STATEREG 5 +LOOP
 CR-INIT $E1C06A GS-BUS-C@ 165 CR= 90 $E1C06A GS-BUS-C! CR-DEVICES @ 2 CR= ; \ C06A is still for the devices
: CR-ALL CR-BUS CR-STRICT CR-CORES CR-STATEREGS CR-VIDEO DEPTH 0 CR= ." C02C-READ-CHECKS " CR-CHECKS @ . CR ." C02C-READ-PASS" CR ;
CR-ALL BYE
