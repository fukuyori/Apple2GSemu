\ 5.25-inch drive mechanics: head, spindle and write-protect switch. No media bytes, no IWM.
\ Include after apple2gs.fs, in GS. Model choices: docs/FLOPPY525.md.
BASE @ DECIMAL
-4987 CONSTANT GS-F525D-BAD-STATE
2 CONSTANT GS-F525D-UNITS
10 CONSTANT GS-F525D-STATE-CELLS
2863636 CONSTANT GS-F525D-PERIOD \ one turn at 300 rpm in ticks
164 CONSTANT GS-F525D-LAST-QUARTER \ mechanical stop at track 41
\ valid,time,quarter-track,phases,motor,present,protected,position,generation,moves.
CREATE GS-F525D-STATES GS-F525D-UNITS GS-F525D-STATE-CELLS * CELLS ALLOT
GS-F525D-STATES GS-F525D-UNITS GS-F525D-STATE-CELLS * CELLS ERASE
\ Quarter track, modulo 8, that each set of energised coils pulls the head to. 255: no pull.
CREATE GS-F525D-PULL
255 C, 0 C, 2 C, 1 C, 4 C, 255 C, 3 C, 255 C,
6 C, 7 C, 255 C, 255 C, 5 C, 255 C, 255 C, 255 C,
: GS-F525D-FIELD ( state field -- address ) CELLS + ;
: GS-F525D-RAW { unit -- state }
 unit 1 < unit GS-F525D-UNITS > OR IF GS-F525D-BAD-STATE THROW THEN
 GS-F525D-STATES unit 1- GS-F525D-STATE-CELLS * CELLS + ;
: GS-F525D-RECORD ( unit -- state )
 GS-F525D-RAW DUP @ 0= IF DROP GS-F525D-BAD-STATE THROW THEN ;
: GS-F525D-CHECK-TICK ( tick -- ) DUP 0< SWAP GS-NEVER >= OR IF GS-F525D-BAD-STATE THROW THEN ;
: GS-F525D-RESET { tick unit | state -- } \ power-on: head at track 0, stopped, empty
 tick GS-F525D-CHECK-TICK unit GS-F525D-RAW TO state
 state GS-F525D-STATE-CELLS CELLS ERASE TRUE state ! tick state 1 GS-F525D-FIELD ! ;
: GS-F525D-RUN-TO { tick unit | state elapsed -- }
 tick GS-F525D-CHECK-TICK unit GS-F525D-RECORD TO state
 tick state 1 GS-F525D-FIELD @ - TO elapsed elapsed 0< IF GS-F525D-BAD-STATE THROW THEN
 state 4 GS-F525D-FIELD @ IF
  state 7 GS-F525D-FIELD @ elapsed + GS-F525D-PERIOD MOD state 7 GS-F525D-FIELD ! THEN
 tick state 1 GS-F525D-FIELD ! ;
: GS-F525D-MEDIA! { present protected tick unit | state -- }
 tick unit GS-F525D-RUN-TO unit GS-F525D-RECORD TO state
 present 0<> state 5 GS-F525D-FIELD ! protected 0<> state 6 GS-F525D-FIELD !
 1 state 8 GS-F525D-FIELD +! ;
: GS-F525D-SEEK { state | quarter pull move -- }
 GS-F525D-PULL state 3 GS-F525D-FIELD @ + C@ TO pull pull 255 = IF EXIT THEN
 state 2 GS-F525D-FIELD @ TO quarter
 \ The nearest place this pull leads to. Exactly opposite coils do not move the head.
 pull quarter - 4 + 7 AND 4 - TO move move -4 = IF EXIT THEN
 quarter move + 0 MAX GS-F525D-LAST-QUARTER MIN DUP quarter <> IF 1 state 9 GS-F525D-FIELD +! THEN
 state 2 GS-F525D-FIELD ! ;
\ The enable line powers the spindle and the coils together.
: GS-F525D-OUTPUT { phases selected tick unit | state -- }
 phases 0< phases 15 > OR IF GS-F525D-BAD-STATE THROW THEN
 tick unit GS-F525D-RUN-TO unit GS-F525D-RECORD TO state
 phases state 3 GS-F525D-FIELD ! selected 0<> state 4 GS-F525D-FIELD !
 selected IF state GS-F525D-SEEK THEN ;
: GS-F525D-QUARTER@ ( unit -- quarter ) GS-F525D-RECORD 2 GS-F525D-FIELD @ ;
: GS-F525D-MOTOR? ( unit -- flag ) GS-F525D-RECORD 4 GS-F525D-FIELD @ ;
: GS-F525D-PRESENT? ( unit -- flag ) GS-F525D-RECORD 5 GS-F525D-FIELD @ ;
: GS-F525D-GENERATION@ ( unit -- n ) GS-F525D-RECORD 8 GS-F525D-FIELD @ ;
: GS-F525D-MOVES@ ( unit -- n ) GS-F525D-RECORD 9 GS-F525D-FIELD @ ;
\ A quarter track off centre still follows the track; half way between there is none.
: GS-F525D-TRACK@ ( unit -- track | -1 )
 GS-F525D-QUARTER@ DUP 3 AND 2 = IF DROP -1 ELSE 1+ 4 / THEN ;
: GS-F525D-SENSE ( unit -- level ) \ TRUE: protected, or no disk
 GS-F525D-RECORD DUP 5 GS-F525D-FIELD @ 0= SWAP 6 GS-F525D-FIELD @ OR ;
: GS-F525D-POSITION@ { tick unit -- ticks }
 tick unit GS-F525D-RUN-TO unit GS-F525D-RECORD 7 GS-F525D-FIELD @ ;
BASE !
