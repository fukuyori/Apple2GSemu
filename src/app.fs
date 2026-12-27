\ The standalone player: loads the files, powers the machine on, runs it and saves.
\ Include in GS after app-script.fs, player-native.fs and the floppy modules. Loading starts nothing.
\ Every input file is only read. A failure ends the program, which gives back its files and memory.
BASE @ DECIMAL
CREATE GS-APP-FONT 2048 ALLOT
: GS-APP-LOAD ( -- ) \ all that can be refused before the machine is on, except the content of the disks
 GS-ROM 131072 131072 $42F124B0 GS-APP-ROM GS-APP-DUMP
 GS-MCU-ROM 3072 3072 $48CD5779 GS-APP-MCU-ROM GS-APP-DUMP
 GS-APP-CHAR-ROM GS-APP-GIVEN? IF GS-APP-FONT 2048 16384 $2D541944 GS-APP-CHAR-ROM GS-APP-DUMP THEN
 GS-APP-READ-INPUTS GS-PAD-OPEN GS-APP-OPEN-SAVE ;
: GS-APP-MOUNT { xt role | error -- } \ xt ( memory size -- )
 role GS-APP-ROLE-OPTION GS-APP-GIVEN? 0= IF EXIT THEN
 role GS-APP-MEMORY @ role GS-APP-RECORD GS-APP-INPUT @ xt CATCH TO error
 error IF role GS-APP-ROLE-OPTION S" 使えるディスクイメージではありません" GS-APP-FAIL THEN ;
: GS-APP-FLOPPY525-IN ( memory size -- ) DROP GS-PF525-MOUNT-MEMORY ;
: GS-APP-RTC-SECONDS { second minute hour day month year -- seconds } \ local time, from 1904, in 32 bits
 month 3 < IF year 1- TO year month 12 + TO month THEN
 year 365 * year 4 / + year 100 / - year 400 / + month 3 - 153 * 2 + 5 / + day + 1- 695361 -
 24 * hour + 60 * minute + 60 * second + $FFFFFFFF AND ;
: GS-APP-POWER-ON ( seconds -- )
 GS-MMU-RESET GS-MMU-COMPAT-CLOCK GS-MACHINE-DEVICES-RESET
 GS-MCU-MACHINE-POWER-ON GS-GLU-ATTACH GS-ADB-BUS-ATTACH GS-INPUT-MOUSE-ATTACH GS-MCU-SCHEDULER-START
 GS-MACHINE-RTC-POWER-ON 0 GS-APP-MEMORY @ GS-RTC-PRAM 256 MOVE
 ['] GS-MEDIA-MOUNT-MEMORY 1 GS-APP-MOUNT GS-APP-DISK GS-APP-GIVEN? IF GS-MACHINE-STORAGE-POWER-ON THEN
 GS-VIDEO-TIMING-RESET GS-VIDEO-ATTACH
 GS-APP-CHAR-ROM GS-APP-GIVEN? IF GS-APP-FONT GS-VIDEO-CHARSET! THEN
 CPU-POWER-ON GS-MACHINE-IRQ-SYNC
 ['] GS-PF35-MOUNT-MEMORY 2 GS-APP-MOUNT GS-APP-FLOPPY35 GS-APP-GIVEN? 0= IF 0 GS-F35A-ATTACH THEN
 ['] GS-F35A-PREBUILD GS-PLAYER-IDLE-XT !
 ['] GS-APP-FLOPPY525-IN 3 GS-APP-MOUNT GS-APP-FLOPPY525 GS-APP-GIVEN? 0= IF 0 GS-F525A-ATTACH THEN GS-DISK-ADOPT
 GS-PLAYER-RESET GS-PLAYER-ATTACH
 238944 GS-PLAYER-FAST-TICKS ! 1000 GS-PLAYER-SLICE-SIZE ! 1 GS-PLAYER-WAIT-MS ! ;
: GS-APP-BEGIN ( seconds -- ) \ power on, or go on from the last end with the clock at the present time
 DUP GS-APP-POWER-ON GS-APP-RESUME GS-APP-GIVEN? IF GS-APP-CONTINUE GS-RTC-SECONDS! ELSE DROP THEN ;
: GS-APP-INPUT-SYNC ( -- ) -1 GS-INPUT-MOUSE-GENERATION ! ; \ tell the guest the button as it is now, not as saved
VARIABLE GS-APP-PICTURE
: GS-APP-HOST ( -- ) \ at every look at the input; the keys of the script and of the gamepad once for each picture
 GS-DISK-HOST GS-TICKS @ GS-VIDEO-FRAME-TICKS / DUP GS-APP-PICTURE @ = IF DROP EXIT THEN GS-APP-PICTURE !
 GS-SCRIPT-ON @ IF GS-SCRIPT-TICK ELSE GS-PAD-TICK THEN ;
: GS-APP-PLAY ( -- ) \ until the window closes, the guest stops the CPU, or an error
 GS-APP-NO-SOUND GS-APP-GIVEN? 0= GS-PLAYER-NATIVE-SOUND ! GS-PLAYER-NATIVE-START GS-APP-INPUT-SYNC
 ['] GS-APP-HOST GS-PN-HOST-XT ! GS-SCRIPT-START
 BEGIN 1000000 GS-PLAYER-RUN GS-PLAYER-BUDGET <> UNTIL ;
: GS-APP-ENDED { error -- failed? } \ error of the run, or of closing the window; saves only after a normal end
 GS-PLAYER-ERROR @ ?DUP IF TO error THEN
 error 0= GS-PLAYER-REASON @ GS-PLAYER-CLOSED = AND IF GS-APP-CLOSE-SAVE EXIT THEN
 error IF S" エラーで終了しました。番号 " GS-APP-ERROR error . ." 場所 " GS-PLAYER-SNAPSHOT @ HEX U. DECIMAL CR
 ELSE S" プログラムがCPUを停止しました。" GS-APP-ERROR CR THEN
 GS-APP-SAVING? IF ." 今回の変更は保存していません。" CR THEN TRUE ;
: GS-APP-RUN ( -- failed? )
 GS-APP-LOAD TIME&DATE GS-APP-RTC-SECONDS GS-APP-BEGIN
 ['] GS-APP-PLAY CATCH ['] GS-PLAYER-NATIVE-END CATCH OVER IF DROP ELSE NIP THEN GS-APP-ENDED ;
: GS-APP-MAIN ( -- ) \ exit code 0, or 1 through QUIT
 GS-APP-ARGUMENTS DUP GS-APP-DONE = IF DROP EXIT THEN
 GS-APP-REFUSED = IF QUIT THEN
 ['] GS-APP-RUN CATCH GS-APP-GIVE-LOCK DUP GS-APP-FAILED = IF DROP QUIT THEN THROW IF QUIT THEN ;
BASE !
