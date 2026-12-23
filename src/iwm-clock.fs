\ IIgs Q3 falling-edge grid: line 912 ticks, 130 edges, phases 4/11.
\ The long Mega II cycle inserts two ticks before edge 87 of each line.
\ Independent arithmetic implementation of the IWM_REFERENCE.md contract.
: GS-IWM-Q3-COUNT ( tick -- edges )
 DUP 0< IF DROP GS-BAD-TIME THROW THEN
 DUP 912 / 130 * SWAP 912 MOD
 DUP 604 >= IF 2 - THEN
 DUP 4 < IF DROP ELSE 4 - 7 / 1+ + THEN ;
: GS-IWM-Q3-TIME ( edges -- first-tick )
 DUP 0< IF DROP GS-BAD-TIME THROW THEN
 DUP 0= IF EXIT THEN
 1- DUP 130 / 912 * SWAP 130 MOD
 DUP 7 * 4 + SWAP 86 >= IF 2 + THEN + ;
