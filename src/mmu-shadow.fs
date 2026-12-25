\ ROM01 video write-through model. Apple H/W Ref 2ed pp16,18-23; MAME comparison in docs.
\ No memory/timing/IO calls here: return the physical slow host byte to the bus write-through hook.
: GS-MMU-AUX-OFFSET ( offset -- physical-offset )
 GS-MMU-NEWVIDEO @ 1 AND GS-MMU-NEWVIDEO @ $C0 AND 0<> AND IF
  DUP $2000 $A000 WITHIN IF
   DUP 1 AND IF $2000 - 1 RSHIFT $6000 + ELSE $2000 - 1 RSHIFT $2000 + THEN
  THEN
 THEN ;
: GS-MMU-VIDEO-SHADOW? { offset aux | shadow -- flag }
 GS-MMU-SHADOW @ TO shadow
 offset $0400 $0800 WITHIN IF shadow 1 AND 0= EXIT THEN
 \ ROM01 has no text-page-2 shadow, irrespective of bit5.
 offset $2000 $4000 WITHIN IF
  aux IF shadow $12 AND 0= shadow 8 AND 0= OR ELSE shadow 2 AND 0= THEN EXIT
 THEN
 offset $4000 $6000 WITHIN IF
  aux IF shadow $14 AND 0= shadow 8 AND 0= OR ELSE shadow 4 AND 0= THEN EXIT
 THEN
 offset $6000 $A000 WITHIN aux AND IF shadow 8 AND 0= EXIT THEN
 FALSE ;
: GS-MMU-SHADOW-TARGET { address | guest-bank host relative offset aux -- target-or-zero }
 address 16 RSHIFT TO guest-bank
 guest-bank $40 >= IF 0 EXIT THEN
 guest-bank 2 >= GS-MMU-SPEED @ $10 AND 0= AND IF 0 EXIT THEN
 GS-WRITE-PAGES address GS-PAGE CELLS + @ TO host
 host GS-FAST GS-FAST GS-FAST-SIZE + WITHIN 0= IF 0 EXIT THEN
 host address $FF AND + GS-FAST - TO relative
 relative $FFFF AND TO offset relative 16 RSHIFT 1 AND 0<> TO aux
 offset aux GS-MMU-VIDEO-SHADOW? 0= IF 0 EXIT THEN
 aux GS-MMU-NEWVIDEO @ 1 AND 0<> AND IF
  offset GS-MMU-AUX-OFFSET GS-SLOW + $10000 +
 ELSE offset GS-SLOW + THEN ;
\ A page holds either a linear target base or an interleaved target base.
\ Pages outside the populated fast 00..3F can never shadow in this model.
CREATE GS-MMU-SHADOW-PAGES GS-PAGES CELLS ALLOT
CREATE GS-MMU-SHADOW-INTERLEAVED GS-PAGES ALLOT
GS-MMU-SHADOW-PAGES GS-PAGES CELLS ERASE
GS-MMU-SHADOW-INTERLEAVED GS-PAGES ERASE
: GS-MMU-CACHED-SHADOW ( addr24 -- host-or-zero )
 DUP 8 RSHIFT DUP CELLS GS-MMU-SHADOW-PAGES + @ ?DUP IF
  >R GS-MMU-SHADOW-INTERLEAVED + C@ IF
   DUP 1 AND $4000 * SWAP $FF AND 1 RSHIFT +
  ELSE $FF AND THEN R> +
 ELSE 2DROP 0 THEN ;
: GS-MMU-SHADOW-REBUILD { | address target -- }
 GS-MMU-SHADOW-PAGES $4000 CELLS ERASE
 GS-MMU-SHADOW-INTERLEAVED $4000 ERASE
 GS-MMU-SPEED @ $10 AND IF $4000 ELSE $200 THEN 0 DO
  I 8 LSHIFT TO address address GS-MMU-SHADOW-TARGET TO target
  target GS-MMU-SHADOW-PAGES I CELLS + !
  target IF address 1+ GS-MMU-SHADOW-TARGET target - $4000 = IF
   1 GS-MMU-SHADOW-INTERLEAVED I + C!
  THEN THEN
 LOOP ;
' GS-MMU-CACHED-SHADOW GS-MMU-SHADOW-HOST-XT !
' GS-MMU-SHADOW-REBUILD GS-MMU-UPDATE-XT !
' GS-MMU-AUX-OFFSET GS-MMU-AUX-OFFSET-XT !
GS-MMU-SHADOW-PAGES GS-MMU-SHADOW-PAGES-AT ! GS-MMU-SHADOW-INTERLEAVED GS-MMU-SHADOW-INTERLEAVED-AT !
