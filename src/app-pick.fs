\ The first window of the standalone player: a list of start scripts, when the program is started without arguments.
\ Include in GS after app-disk-window.fs. Tk makes the list. The chosen script runs in a second process of this
\ program, so that a failure can come back to the list and --resume finds the memory as in every other run.
BASE @ DECIMAL
ALSO GRAPHICS ALSO EXTENSION ALSO GS DEFINITIONS
HERE CONSTANT GS-PICK-SCRIPT S" src/app-pick-window.tcl" SLURP-FILE OVER SWAP DUP CONSTANT GS-PICK-SCRIPT-LENGTH
HERE OVER ALLOT SWAP MOVE FREE THROW ALIGN
VARIABLE GS-PICK-ACTION \ 0 none yet, 1 close, 2 run, 3 run with --resume
CREATE GS-PICK-PATH 4096 ALLOT VARIABLE GS-PICK-LENGTH \ the script
4096 CONSTANT GS-PICK-MOST CREATE GS-PICK-TEXT GS-PICK-MOST ALLOT VARIABLE GS-PICK-SIZE \ what the second process said last
: GS-PICK-LINE S" START " ;
: GS-PICK-SAVED { | at -- address length } \ the folder or script of the last time, in hexadecimal
 GS-SET-READ GS-PICK-LINE GS-SET-FIND TO at at 0< IF 0 0 EXIT THEN
 GS-SET-TEXT at + DUP at GS-SET-LINE-END at - 32 GS-APP-UNTIL ;
: GS-PICK-CALL { address length command size -- } \ any text as the argument
 0 GS-DISK-TEXT-LENGTH ! command size GS-DISK-TEXT+ address length GS-DISK-ARGUMENT GS-DISK-TEXT GS-DISK-TEXT-LENGTH @ TCL ;
: GS-PICK-EVENT { address length -- } \ c: close, f: a folder, r0 and r1: run, r1 with --resume; paths in hexadecimal
 address C@ [CHAR] c = IF 1 GS-PICK-ACTION ! EXIT THEN
 address C@ [CHAR] r = IF address 1+ C@ 46 - GS-PICK-ACTION ! 1 +TO address -1 +TO length THEN
 1 +TO address length 1- 2/ 4096 MIN GS-PICK-LENGTH !
 GS-PICK-LENGTH @ 0 ?DO address I 2* + GS-DISK-DIGITS GS-PICK-PATH I + C! LOOP
 GS-PICK-LINE GS-PICK-PATH GS-PICK-LENGTH @ 2DUP ['] GS-SET-PUT CATCH IF
  2DROP 2DROP 2DROP S" 設定を保存できませんでした" GS-APP-ERROR CR THEN ;
: GS-PICK-DIALOG ( -- )
 0 GS-PICK-ACTION ! GS-PICK-SCRIPT GS-PICK-SCRIPT-LENGTH TCL
 ['] GS-PICK-SAVED CATCH IF 0 0 THEN 900 MIN S" ::gspick::start" GS-PICK-CALL
 GS-PICK-TEXT GS-PICK-SIZE @ 900 MIN S" ::gspick::say" GS-PICK-CALL S" ::gspick::show" TCL
 BEGIN GS-PICK-ACTION @ 0= WHILE TCL-EVENT IF GS-PICK-EVENT ELSE 10 MS THEN REPEAT ;
: GS-PICK-WINDOW ( -- error ) ['] GS-PICK-DIALOG CATCH ['] TCL-STOP CATCH DROP ;
: GS-PICK-HEARD { address length -- } \ on to the console, and the last of it for the window
 address length TYPE GS-PICK-SIZE @ length + GS-PICK-MOST > IF 0 GS-PICK-SIZE ! THEN
 address length GS-PICK-MOST MIN GS-PICK-TEXT GS-PICK-SIZE @ + SWAP DUP GS-PICK-SIZE +! MOVE ;
: GS-PICK-LISTEN { file | size end -- } \ until the second process closes its output
 BEGIN GS-DISK-TEXT 2048 file READ-AVAILABLE THROW TO end TO size
  size IF GS-DISK-TEXT size GS-PICK-HEARD ELSE end IF EXIT THEN 5 MS THEN AGAIN ;
: GS-PICK-RUN { | proc -- code }
 0 GS-PICK-SIZE ! PROC-NEW THROW TO proc
 0 ARG proc PROC-ARG THROW S" --script" proc PROC-ARG THROW GS-PICK-PATH GS-PICK-LENGTH @ proc PROC-ARG THROW
 GS-PICK-ACTION @ 3 = IF S" --resume" proc PROC-ARG THROW THEN
 2 0 proc PROC-IO THROW 3 2 proc PROC-IO THROW proc PROC-START THROW
 proc PROC-STDOUT THROW GS-PICK-LISTEN proc -1 PROC-WAIT THROW NIP proc PROC-FREE DROP ;
: GS-PICK ( -- shown? ) \ false without Tcl/Tk; back to the list after a run that failed
 0 GS-PICK-SIZE ! ['] GS-SET-OPEN CATCH IF FALSE EXIT THEN
 BEGIN GS-PICK-WINDOW IF FALSE EXIT THEN GS-PICK-ACTION @ 1 = IF TRUE EXIT THEN
  ['] GS-PICK-RUN CATCH ?DUP IF DROP -1 THEN \ its exit code
  DUP IF GS-PICK-SIZE @ 0= IF S" 起動できませんでした" GS-PICK-HEARD THEN THEN 0= UNTIL TRUE ;
PREVIOUS PREVIOUS PREVIOUS DEFINITIONS
BASE !
