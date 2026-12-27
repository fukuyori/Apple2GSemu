\ Explicit pure MFD51W-compatible two-head GCR drive state, no media or IWM.
\ Fixed-reference contract and model timing choices: FLOPPY35_DRIVE_REFERENCE.md.
BASE @ DECIMAL
-4930 CONSTANT GS-F35-BAD-STATE
2 CONSTANT GS-F35-UNITS
22 CONSTANT GS-F35-STATE-CELLS
CREATE GS-F35-STATES GS-F35-UNITS GS-F35-STATE-CELLS * CELLS ALLOT
GS-F35-STATES GS-F35-UNITS GS-F35-STATE-CELLS * CELLS ERASE
\ valid,time,cylinder,head,phases,selected,direction,motor,present,protected,
\ media-sides,dskchg,generation,position,period,ready-count,not-ready,
\ ejects,commands,steps,revolutions,reserved.
: GS-F35-FIELD ( state field -- address ) CELLS + ;
: GS-F35-RAW { unit -- state }
 unit 1 < unit GS-F35-UNITS > OR IF GS-F35-BAD-STATE THROW THEN
 GS-F35-STATES unit 1- GS-F35-STATE-CELLS * CELLS + ;
: GS-F35-RECORD ( unit -- state )
 GS-F35-RAW DUP @ 0= IF DROP GS-F35-BAD-STATE THROW THEN ;
: GS-F35-CHECK-TICK ( tick -- )
 DUP 0< SWAP GS-NEVER >= OR IF GS-F35-BAD-STATE THROW THEN ;
: GS-F35-RPM { cylinder -- rpm }
 cylinder 0< cylinder 79 > OR IF GS-F35-BAD-STATE THROW THEN
 cylinder 16 < IF 394 EXIT THEN cylinder 32 < IF 429 EXIT THEN
 cylinder 48 < IF 472 EXIT THEN cylinder 64 < IF 525 ELSE 590 THEN ;
: GS-F35-PERIOD-FOR ( cylinder -- ticks ) GS-F35-RPM 859090890 SWAP / ;
: GS-F35-RESET { tick unit | state -- }
 tick GS-F35-CHECK-TICK unit GS-F35-RAW TO state
 state GS-F35-STATE-CELLS CELLS ERASE TRUE state !
 tick state 1 GS-F35-FIELD ! 0 GS-F35-PERIOD-FOR state 14 GS-F35-FIELD !
 TRUE state 16 GS-F35-FIELD ! ;
: GS-F35-RUN-TO { tick unit | state elapsed total crossings -- }
 tick GS-F35-CHECK-TICK unit GS-F35-RECORD TO state
 tick state 1 GS-F35-FIELD @ - TO elapsed elapsed 0< IF GS-F35-BAD-STATE THROW THEN
 state 7 GS-F35-FIELD @ state 8 GS-F35-FIELD @ AND IF
  state 13 GS-F35-FIELD @ elapsed + TO total
  total state 14 GS-F35-FIELD @ / TO crossings
  total state 14 GS-F35-FIELD @ MOD state 13 GS-F35-FIELD !
  crossings state 20 GS-F35-FIELD +!
  state 15 GS-F35-FIELD @ ?DUP IF
   crossings - 0 MAX DUP state 15 GS-F35-FIELD !
   0= IF FALSE state 16 GS-F35-FIELD ! THEN
  THEN
 THEN tick state 1 GS-F35-FIELD ! ;
: GS-F35-SPINUP { state -- }
 \ Ready counts two index rising edges. Position inside the one-percent
 \ index window contributes the first immediately, as motor-on does in MAME.
 2 state 15 GS-F35-FIELD ! TRUE state 16 GS-F35-FIELD !
 state 13 GS-F35-FIELD @ 100 * state 14 GS-F35-FIELD @ < IF
  1 state 15 GS-F35-FIELD ! THEN ;
: GS-F35-MOTOR! { enabled state -- }
 enabled 0<> TO enabled
 enabled state 7 GS-F35-FIELD @ <> IF
  enabled state 7 GS-F35-FIELD !
  enabled state 8 GS-F35-FIELD @ AND IF state GS-F35-SPINUP
  ELSE 0 state 15 GS-F35-FIELD ! TRUE state 16 GS-F35-FIELD ! THEN
 THEN ;
: GS-F35-MOTOR-OFF { tick unit -- }
 tick unit GS-F35-RUN-TO FALSE unit GS-F35-RECORD GS-F35-MOTOR! ;
: GS-F35-MEDIA! { present protected sides tick unit | state -- }
 sides 0< sides 2 > OR present sides 0= AND OR IF GS-F35-BAD-STATE THROW THEN
 tick unit GS-F35-RUN-TO unit GS-F35-RECORD TO state
 present 0<> state 8 GS-F35-FIELD ! protected 0<> state 9 GS-F35-FIELD !
 sides state 10 GS-F35-FIELD !
 \ After an eject the change stays latched until command 12: the guest may not look while the drive is empty.
 state 11 GS-F35-FIELD @ state 12 GS-F35-FIELD @ 0= OR present 0<> AND state 11 GS-F35-FIELD !
 1 state 12 GS-F35-FIELD +! 0 state 13 GS-F35-FIELD ! 0 state 20 GS-F35-FIELD !
 present state 7 GS-F35-FIELD @ AND IF state GS-F35-SPINUP THEN ;
: GS-F35-STEP { state | cylinder oldPeriod newPeriod -- }
 state 2 GS-F35-FIELD @ state 6 GS-F35-FIELD @ IF 1- ELSE 1+ THEN
 0 MAX 79 MIN TO cylinder
 cylinder state 2 GS-F35-FIELD @ <> IF
  state 14 GS-F35-FIELD @ TO oldPeriod cylinder GS-F35-PERIOD-FOR TO newPeriod
  \ Explicit model choice: a zone change preserves angular position, rather
  \ than retrospectively applying a new speed to the old rotation epoch.
  state 13 GS-F35-FIELD @ newPeriod * oldPeriod / state 13 GS-F35-FIELD !
  newPeriod state 14 GS-F35-FIELD ! cylinder state 2 GS-F35-FIELD !
 THEN 1 state 19 GS-F35-FIELD +! ;
: GS-F35-EJECT { state -- }
 state 8 GS-F35-FIELD @ IF 1 state 12 GS-F35-FIELD +! THEN
 FALSE state 8 GS-F35-FIELD ! FALSE state 9 GS-F35-FIELD !
 0 state 10 GS-F35-FIELD ! FALSE state 11 GS-F35-FIELD !
 0 state 15 GS-F35-FIELD ! 1 state 17 GS-F35-FIELD +!
 \ MFD51W unload does not itself reset the motor or raw ready signal.
 ;
: GS-F35-COMMAND { register state -- }
 1 state 18 GS-F35-FIELD +!
 register CASE
  0 OF FALSE state 6 GS-F35-FIELD ! ENDOF
  1 OF state GS-F35-STEP ENDOF
  2 OF TRUE state GS-F35-MOTOR! ENDOF
  4 OF TRUE state 6 GS-F35-FIELD ! ENDOF
  6 OF FALSE state GS-F35-MOTOR! ENDOF
  7 OF state GS-F35-EJECT ENDOF
  12 OF TRUE state 11 GS-F35-FIELD ! ENDOF
  \ 3=end eject,5=step off,9=MFM unsupported on MFD51W,13=GCR already.
  \ Other register strobes are no-ops in the pinned DD reference.
 ENDCASE ;
: GS-F35-OUTPUT { phases head selected tick unit | state previous -- }
 phases 0< phases 15 > OR head 0< OR head 1 > OR IF GS-F35-BAD-STATE THROW THEN
 tick unit GS-F35-RUN-TO unit GS-F35-RECORD TO state
 state 4 GS-F35-FIELD @ 8 AND TO previous
 phases state 4 GS-F35-FIELD ! selected 0<> state 5 GS-F35-FIELD !
 selected IF
  head state 3 GS-F35-FIELD !
  phases 8 AND previous 0= AND IF phases 7 AND head 8 * OR state GS-F35-COMMAND THEN
 THEN ;
: GS-F35-SENSE { tick unit | state register position -- level }
 tick unit GS-F35-RUN-TO unit GS-F35-RECORD TO state
 state 4 GS-F35-FIELD @ 7 AND state 3 GS-F35-FIELD @ 8 * OR TO register
 register CASE
  0 OF state 6 GS-F35-FIELD @ ENDOF
  1 OF TRUE ENDOF
  2 OF state 7 GS-F35-FIELD @ 0= ENDOF
  3 OF state 11 GS-F35-FIELD @ 0= ENDOF
  4 OF FALSE ENDOF
  5 OF FALSE ENDOF
  6 OF TRUE ENDOF
  7 OF FALSE ENDOF
  8 OF state 8 GS-F35-FIELD @ 0= ENDOF
  9 OF state 9 GS-F35-FIELD @ 0= ENDOF
  10 OF state 2 GS-F35-FIELD @ 0<> ENDOF
  11 OF state 8 GS-F35-FIELD @ state 7 GS-F35-FIELD @ AND IF
    state 13 GS-F35-FIELD @ 200000000 * state 14 GS-F35-FIELD @ / TO position
    position 3333334 MOD 1666667 < ELSE FALSE THEN ENDOF
  12 OF FALSE ENDOF
  13 OF FALSE ENDOF
  14 OF state 16 GS-F35-FIELD @ ENDOF
  15 OF TRUE ENDOF
  FALSE SWAP
 ENDCASE ;
: GS-F35-CYLINDER@ ( unit -- cylinder ) GS-F35-RECORD 2 GS-F35-FIELD @ ;
: GS-F35-HEAD@ ( unit -- head ) GS-F35-RECORD 3 GS-F35-FIELD @ ;
: GS-F35-MOTOR? ( unit -- flag ) GS-F35-RECORD 7 GS-F35-FIELD @ ;
: GS-F35-PRESENT? ( unit -- flag ) GS-F35-RECORD 8 GS-F35-FIELD @ ;
: GS-F35-PROTECTED? ( unit -- flag ) GS-F35-RECORD 9 GS-F35-FIELD @ ;
: GS-F35-MEDIA-SIDES@ ( unit -- sides ) GS-F35-RECORD 10 GS-F35-FIELD @ ;
: GS-F35-MEDIA-GENERATION@ ( unit -- generation ) GS-F35-RECORD 12 GS-F35-FIELD @ ;
: GS-F35-PERIOD@ ( unit -- period ) GS-F35-RECORD 14 GS-F35-FIELD @ ;
: GS-F35-COMMANDS@ ( unit -- count ) GS-F35-RECORD 18 GS-F35-FIELD @ ;
: GS-F35-STEPS@ ( unit -- count ) GS-F35-RECORD 19 GS-F35-FIELD @ ;
: GS-F35-REVOLUTIONS@ ( unit -- count ) GS-F35-RECORD 20 GS-F35-FIELD @ ;
: GS-F35-POSITION@ { tick unit -- position }
 tick unit GS-F35-RUN-TO unit GS-F35-RECORD 13 GS-F35-FIELD @ ;
: GS-F35-READY? { tick unit -- ready? }
 tick unit GS-F35-RUN-TO unit GS-F35-RECORD 16 GS-F35-FIELD @ 0= ;
: GS-F35-NEXT-DEADLINE { unit | state delta -- tick }
 unit GS-F35-RECORD TO state
 state 7 GS-F35-FIELD @ state 8 GS-F35-FIELD @ AND state 15 GS-F35-FIELD @ 0> AND IF
  state 14 GS-F35-FIELD @ state 13 GS-F35-FIELD @ - TO delta
  delta GS-NEVER state 1 GS-F35-FIELD @ - >= IF GS-NEVER
  ELSE state 1 GS-F35-FIELD @ delta + THEN
 ELSE GS-NEVER THEN ;
BASE !
