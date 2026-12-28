\ The floppy disks of one run of the standalone player, and changing them while the machine runs.
\ Include in GS after app-files.fs and the floppy modules, before app-save.fs. docs/APP.md describes it.
BASE @ DECIMAL
ALSO EXTENSION ALSO GS DEFINITIONS
\ role (2: 3.5-inch, 3: 5.25-inch, 0: free), size and CRC of the file as it was given, size and CRC of its
\ file in the save (0: none), media handle (0: not in memory), length of the name, name.
\ Entries 0 and 1 are the disks of the command line.
32 CONSTANT GS-DISK-LIMIT 128 CONSTANT GS-DISK-BYTES 72 CONSTANT GS-DISK-NAME-LIMIT
$3153444732504100 CONSTANT GS-DISK-MARK
\ This is also the file disks.dat: mark, number of the save, disks in the two drives, entries, CRC of all that.
4 CELLS GS-DISK-LIMIT GS-DISK-BYTES * + CONSTANT GS-DISK-CRC-AT
CREATE GS-DISK-LIST GS-DISK-CRC-AT CELL+ ALLOT
: GS-DISK ( index -- entry ) GS-DISK-BYTES * GS-DISK-LIST + 4 CELLS + ;
: GS-DISK-SAVED ( entry -- address ) 3 CELLS + ;
: GS-DISK-MEDIA ( entry -- address ) 5 CELLS + ;
: GS-DISK-NAME ( entry -- address length ) 6 CELLS + DUP CELL+ SWAP @ ;
: GS-DISK-NOW ( role -- address ) CELLS GS-DISK-LIST + ; \ index of the disk in the drive, or -1
-1 CONSTANT GS-DISK-NONE -2 CONSTANT GS-DISK-EMPTY
CREATE GS-DISK-NEXTS 2 CELLS ALLOT CREATE GS-DISK-TIMES 2 CELLS ALLOT CREATE GS-DISK-NOTES 4 CELLS ALLOT
: GS-DISK-NEXT ( role -- address ) 2 - CELLS GS-DISK-NEXTS + ; \ what is wanted: NONE, EMPTY or an index
: GS-DISK-TIME ( role -- address ) 2 - CELLS GS-DISK-TIMES + ;
: GS-DISK-NOTE ( role -- address ) 2 - 2* CELLS GS-DISK-NOTES + ; \ text for the window
: GS-DISK-NAME! { address length entry -- } \ the end of the path; the window shows the part after the last slash
 address length DUP GS-DISK-NAME-LIMIT - 0 MAX /STRING DUP entry 6 CELLS + ! entry 7 CELLS + SWAP MOVE ;
: GS-DISK-SET { role size crc entry -- } role entry ! size entry CELL+ ! crc entry 2 CELLS + ! ;
: GS-DISK-CLEAR ( -- )
 GS-DISK-LIST GS-DISK-CRC-AT CELL+ ERASE GS-DISK-NOTES 4 CELLS ERASE
 4 2 DO GS-DISK-NONE I GS-DISK-NOW ! GS-DISK-NONE I GS-DISK-NEXT ! LOOP ;
: GS-DISK-ADOPT ( -- ) \ after a mount, or after the memory was replaced: only the disks in the drives are there
 GS-DISK-LIMIT 0 DO 0 I GS-DISK GS-DISK-MEDIA ! LOOP
 4 2 DO I GS-DISK-NOW @ DUP 0< IF DROP ELSE
  I 2 = IF GS-PF35-MEDIA ELSE GS-PF525-MEDIA THEN @ SWAP GS-DISK GS-DISK-MEDIA ! THEN LOOP ;
: GS-DISK-IN? { role -- flag } \ the guest can put a 3.5-inch disk out by itself
 role GS-DISK-NOW @ 0< IF FALSE EXIT THEN role 2 = IF 1 GS-F35-PRESENT? ELSE TRUE THEN ;
: GS-DISK-CHANGED? ( entry -- flag ) DUP GS-DISK-MEDIA @ SWAP @ 2 = IF GS-F35-DIRTY? ELSE GS-F525-CHANGED@ 0<> THEN ;
: GS-DISK-RELEASE { entry -- }
 entry GS-DISK-MEDIA @ entry @ 2 = IF GS-F35-FREE ELSE GS-F525-FREE THEN 0 entry GS-DISK-MEDIA ! ;
VARIABLE GS-DISK-KEEP FALSE GS-DISK-KEEP ! \ after going back to a saved state the files of the save are not those of the list
: GS-DISK-TIDY { index | entry -- } \ keep in memory only what cannot be read again
 index 0< GS-DISK-KEEP @ OR IF EXIT THEN index GS-DISK TO entry
 entry GS-DISK-MEDIA @ 0= index entry @ GS-DISK-NOW @ = OR index entry @ GS-DISK-NEXT @ = OR IF EXIT THEN
 entry GS-DISK-CHANGED? IF EXIT THEN
 entry GS-DISK-SAVED @ IF entry GS-DISK-RELEASE EXIT THEN
 index 1 > IF entry GS-DISK-RELEASE entry GS-DISK-BYTES ERASE THEN ;
: GS-DISK-WANT { index role | old -- } \ happens while the machine runs
 role GS-DISK-NEXT @ TO old index role GS-DISK-NEXT ! old GS-DISK-TIDY GS-TICKS @ role GS-DISK-TIME ! ;
: GS-DISK-OUT { role | index -- }
 role GS-DISK-NOW @ TO index
 role 2 = IF GS-F35A-TAKE 0 GS-PF35-MEDIA ! ELSE GS-F525A-TAKE 0 GS-PF525-MEDIA ! THEN DROP
 GS-DISK-NONE role GS-DISK-NOW ! index GS-DISK-TIDY GS-TICKS @ role GS-DISK-TIME ! ;
: GS-DISK-PUT { role | index media -- }
 role GS-DISK-NEXT @ TO index index GS-DISK GS-DISK-MEDIA @ TO media
 role 2 = IF media GS-F35A-PUT media GS-PF35-MEDIA ! ELSE
  media GS-F525A-PUT media GS-PF525-MEDIA ! THEN
 index role GS-DISK-NOW ! GS-DISK-NONE role GS-DISK-NEXT ! ;
238944 180 * CONSTANT GS-DISK-GAP \ 3 seconds without a disk, or System 6 does not see the change
: GS-DISK-CHANGE { role | since -- }
 role GS-DISK-NEXT @ GS-DISK-NONE = IF EXIT THEN GS-IWM-SYNC
 GS-TICKS @ role GS-DISK-TIME @ - TO since
 role GS-DISK-NOW @ 0< 0= IF \ not in the middle of a transfer; some programs never stop the drive
  GS-F35A-GATE @ GS-F525A-GATE @ OR GS-IWM-ACTIVE @ 0<> since GS-DISK-GAP < AND OR IF EXIT THEN
  role GS-DISK-OUT EXIT THEN
 role GS-DISK-NEXT @ GS-DISK-EMPTY = IF GS-DISK-NONE role GS-DISK-NEXT ! EXIT THEN
 since GS-DISK-GAP < IF EXIT THEN role GS-DISK-PUT ;
PREVIOUS PREVIOUS DEFINITIONS
BASE !
