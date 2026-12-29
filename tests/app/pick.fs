\ The player for scripts/test_app.py, with a main program that checks the list of start scripts.
ALSO GRAPHICS ALSO EXTENSION ALSO GS
\ Tk runs the text of T_TCL in place of showing the window.
: T-HIDE GS-PICK-SCRIPT GS-PICK-SCRIPT-LENGTH S" wm deiconify .pick" SEARCH 0= THROW DROP S" eval $::env(T_TCL)" ROT SWAP MOVE ;
: T-CHILD ( -- ) \ says its arguments; fails for a script named bad
 ." CHILD" ARGC @ 1 ?DO ."  <" I ARG TYPE ." >" LOOP CR
 2 ARG S" bad" SEARCH NIP NIP IF ." apple2gs: 理由はこれです" CR QUIT THEN 2 ARG S" quiet" SEARCH NIP NIP IF QUIT THEN ;
: T-MAIN ARGC @ 1 > IF T-CHILD EXIT THEN T-HIDE GS-PICK IF ." SHOWN" ELSE ." NO WINDOW" THEN CR DEPTH IF ." DEPTH" CR QUIT THEN ;
