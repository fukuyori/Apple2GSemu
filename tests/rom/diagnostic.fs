\ Bounded, headless ROM bring-up. No ROM data is embedded in this file.
VARIABLE RD-COUNT VARIABLE RD-ERROR VARIABLE RD-REASON
VARIABLE RD-BEFORE-STEP-XT
VARIABLE RD-LAST-ADDRESS VARIABLE RD-LAST-WRITING VARIABLE RD-START-PC
VARIABLE RD-NEXT VARIABLE RD-TRANSFERS
CREATE RD-RING 256 8 * CELLS ALLOT
VARIABLE RD-RTC-NEXT VARIABLE RD-RTC-TRANSFERS
CREATE RD-RTC-RING 256 5 * CELLS ALLOT
VARIABLE RD-ADB-NEXT VARIABLE RD-ADB-TRANSFERS
CREATE RD-ADB-RING 64 5 * CELLS ALLOT
: RD-CLASS { address writing? class -- class }
 address RD-LAST-ADDRESS ! writing? RD-LAST-WRITING !
 address writing? class GS-MMU-ACCESS-CLASS ;
: RD-TRACE { address byte writing? cycle tick | row -- }
 address 65535 AND 49190 49192 WITHIN IF
  RD-ADB-RING RD-ADB-NEXT @ 5 * CELLS + TO row
  address row ! byte row CELL+ ! writing? row 2 CELLS + !
  cycle row 3 CELLS + ! tick row 4 CELLS + !
  RD-ADB-NEXT @ 1+ 64 MOD RD-ADB-NEXT ! 1 RD-ADB-TRANSFERS +!
 THEN
 address 65535 AND 49203 49205 WITHIN IF
  RD-RTC-RING RD-RTC-NEXT @ 5 * CELLS + TO row
  address row ! byte row CELL+ ! writing? row 2 CELLS + !
  cycle row 3 CELLS + ! tick row 4 CELLS + !
  RD-RTC-NEXT @ 1+ 256 MOD RD-RTC-NEXT ! 1 RD-RTC-TRANSFERS +!
 THEN
 RD-RING RD-NEXT @ 8 * CELLS + TO row
 address row ! byte row CELL+ ! writing? row 2 CELLS + !
 cycle row 3 CELLS + ! tick row 4 CELLS + !
 GS-PBR @ row 5 CELLS + ! GS-PC @ row 6 CELLS + ! GS-OP @ row 7 CELLS + !
 RD-NEXT @ 1+ 256 MOD RD-NEXT ! 1 RD-TRANSFERS +! ;
: RD-STEP ( -- )
 RD-BEFORE-STEP-XT @ ?DUP IF EXECUTE THEN CPU-STEP ;
: RD-RUN { limit | err -- }
 0 RD-COUNT ! 0 RD-ERROR ! 0 RD-REASON !
 limit 0 DO
  GS-PBR @ 16 LSHIFT GS-PC @ OR RD-START-PC !
  ['] RD-STEP CATCH TO err
  err IF err RD-ERROR ! 1 RD-REASON ! UNLOOP EXIT THEN
  1 RD-COUNT +!
  GS-STOP @ IF 2 RD-REASON ! UNLOOP EXIT THEN
  GS-WAIT @ IF 3 RD-REASON ! UNLOOP EXIT THEN
 LOOP ;
: RD-REPORT { entries | count start row -- }
 ." ROM-STATE " RD-REASON @ . RD-ERROR @ . RD-COUNT @ . RD-START-PC @ .
 GS-PBR @ . GS-PC @ . GS-A @ . GS-X @ . GS-Y @ . GS-S @ . GS-P @ . GS-E @ .
 GS-IRQ @ . GS-NMI @ . GS-ABORT @ . GS-CYCLES @ . GS-TICKS @ .
 RD-LAST-ADDRESS @ . RD-LAST-WRITING @ . CR
 entries RD-TRANSFERS @ MIN 256 MIN TO count
 RD-NEXT @ count - 256 + 256 MOD TO start
 count 0 ?DO RD-RING start I + 256 MOD 8 * CELLS + TO row
  ." ROM-BUS " 8 0 DO row I CELLS + @ . LOOP CR
 LOOP
 ." ROM-RTC-COUNT " RD-RTC-TRANSFERS @ . CR
 RD-RTC-TRANSFERS @ 256 MIN TO count
 RD-RTC-NEXT @ count - 256 + 256 MOD TO start
 count 0 ?DO RD-RTC-RING start I + 256 MOD 5 * CELLS + TO row
  ." ROM-RTC " 5 0 DO row I CELLS + @ . LOOP CR
 LOOP
 ." ROM-ADB-COUNT " RD-ADB-TRANSFERS @ . CR
 RD-ADB-TRANSFERS @ 64 MIN TO count
 RD-ADB-NEXT @ count - 64 + 64 MOD TO start
 count 0 ?DO RD-ADB-RING start I + 64 MOD 5 * CELLS + TO row
  ." ROM-ADB " 5 0 DO row I CELLS + @ . LOOP CR
 LOOP ." ROM-DIAGNOSTIC-END" CR ;
