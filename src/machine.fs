\ Explicit device wiring. Loading the core never attaches devices.
\ Source bits are host wiring identifiers, not an Apple hardware register.
1 CONSTANT GS-IRQ-SCC
2 CONSTANT GS-IRQ-ADB
4 CONSTANT GS-IRQ-BOARD
8 CONSTANT GS-IRQ-VGC
16 CONSTANT GS-IRQ-DOC
VARIABLE GS-MACHINE-IRQ-SOURCES
\ Optional card's bus-reset handler. It is bound only by its explicit power-on.
VARIABLE GS-MACHINE-CARD-RESET-XT
: GS-MACHINE-IRQ-SYNC ( -- ) GS-MACHINE-IRQ-SOURCES @ 0<> GS-IRQ ! ;
: GS-MACHINE-IRQ! { asserted source -- }
 asserted IF GS-MACHINE-IRQ-SOURCES @ source OR
 ELSE GS-MACHINE-IRQ-SOURCES @ source INVERT AND THEN
 GS-MACHINE-IRQ-SOURCES ! GS-MACHINE-IRQ-SYNC ;
: GS-MACHINE-SCC-IRQ ( asserted -- ) GS-IRQ-SCC GS-MACHINE-IRQ! ;
: GS-MACHINE-ADB-IRQ ( asserted -- ) GS-IRQ-ADB GS-MACHINE-IRQ! ;
: GS-MACHINE-BOARD-IRQ ( asserted -- ) GS-IRQ-BOARD GS-MACHINE-IRQ! ;
: GS-MACHINE-VGC-IRQ ( asserted -- ) GS-IRQ-VGC GS-MACHINE-IRQ! ;
: GS-MACHINE-DOC-IRQ ( asserted -- ) GS-IRQ-DOC GS-MACHINE-IRQ! ;
: GS-MACHINE-ATTACH ( -- )
 \ Call after MMU reset, once per chain construction; never reattach a lower
 \ device after another device has wrapped it. Repeating while topmost is safe.
 ['] GS-MACHINE-SCC-IRQ GS-SCC-IRQ-XT ! GS-SCC-ATTACH
 GS-SCC-IRQ @ GS-MACHINE-SCC-IRQ ;
: GS-MACHINE-DEVICES-RESET ( -- )
 \ MMU must already be reset. This does not reset CPU, MMU, ROM, or video.
 \ Pinned MAME IIgs compatibility policy: A CTS/DCD asserted; B unasserted.
 \ This is not a claim about measured disconnected physical cable levels.
 0 GS-MACHINE-CARD-RESET-XT !
 0 GS-MACHINE-IRQ-SOURCES ! 0 GS-SCC-IRQ-XT ! GS-SCC-POWER-ON
 40 1 GS-SCC-INITIAL-PINS 0 0 GS-SCC-INITIAL-PINS GS-MACHINE-ATTACH
 0 GS-ADB-IRQ-XT ! GS-ADB-POWER-ON
 ['] GS-MACHINE-ADB-IRQ GS-ADB-IRQ-XT ! GS-ADB-ATTACH
 GS-ADB-IRQ @ GS-MACHINE-ADB-IRQ
 0 GS-INT-IRQ-XT ! 0 GS-VGC-IRQ-XT ! GS-INT-RESET
 ['] GS-MACHINE-BOARD-IRQ GS-INT-IRQ-XT !
 ['] GS-MACHINE-VGC-IRQ GS-VGC-IRQ-XT ! GS-INT-ATTACH
 ['] GS-VIDEO-INVALIDATE GS-LANGSEL-CHANGED-XT !
 GS-LANGSEL-RESET GS-LANGSEL-ATTACH
 GS-ANN-RESET GS-ANN-ATTACH
 0 GS-DOC-IRQ-XT ! GS-DOC-POWER-ON
 ['] GS-MACHINE-DOC-IRQ GS-DOC-IRQ-XT ! GS-DOC-ATTACH
 GS-SPEAKER-RESET GS-SPEAKER-ATTACH
 GS-DISK-CONTROL-RESET GS-DISK-CONTROL-ATTACH
 GS-EMPTY-SLOT-ATTACH
 GS-IWM-POWER-ON
 ['] GS-IWM-Q3-COUNT GS-IWM-Q3-COUNT-XT ! ['] GS-IWM-Q3-TIME GS-IWM-Q3-TIME-XT !
 ['] GS-IWM-ROUTE! GS-DISK-CONTROL-OUTPUT-XT !
 GS-DISK-CONTROL @ GS-TICKS @ GS-IWM-ROUTE! GS-IWM-ATTACH
 GS-UNPOP-RESET GS-UNPOP-ATTACH
 GS-EMPTY-ROM-RESET GS-EMPTY-ROM-ATTACH ;
\ CPU-POWER-ON clears its IRQ input: call GS-MACHINE-IRQ-SYNC afterwards.
: GS-MACHINE-RTC-POWER-ON ( seconds -- )
 \ Call after SCC wiring and before video attaches its shared C034 observer.
 GS-RTC-POWER-ON GS-RTC-ATTACH ;
: GS-MACHINE-CARD-HOST-RESET ( -- )
 GS-STORAGE-HOST-RESET GS-SLOT-HOST-RESET ;
: GS-MACHINE-STORAGE-POWER-ON ( -- )
 \ Explicit opt-in virtual card, after normal device reset and before boot.
 \ The ROM subsequently applies battery-backed slot settings as usual.
 GS-STORAGE-RESET GS-SLOT-RESET GS-STORAGE-FIRMWARE-BUILD
 GS-SLOT-ATTACH GS-STORAGE-ATTACH
 GS-MMU-SLOT @ 128 OR GS-MMU-SLOT !
 ['] GS-MACHINE-CARD-HOST-RESET GS-MACHINE-CARD-RESET-XT ! ;
: GS-MACHINE-HOST-RESET ( -- )
 \ Apply at a host instruction boundary, never inside an event callback.
 \ Primary reference: LC ROM-read/RAM-write/bank2, Shadow/Speed clear.
 \ Pinned MAME compatibility: remaining aux/slot/PAGE2/HIRES latches and
 \ NEWVIDEO=41. TEXT/MIXED/80COL/ALTCHAR/DHIRES are not reset here.
 \ Keep device chains, RAM, RTC/PRAM, MCU, media COW and virtual time.
 GS-DISPATCHING @ IF GS-BAD-TIME THROW THEN
 GS-MMU-VIDEO-TO
 12 GS-MMU-STATE ! 0 GS-MMU-SHADOW ! 0 GS-MMU-SPEED !
 FALSE GS-MMU-PREWRITE ! TRUE GS-MMU-LCWRITE !
 FALSE GS-MMU-80STORE ! FALSE GS-MMU-SLOTC3 ! FALSE GS-MMU-INTC8 !
 FALSE GS-MMU-HIRES !
 65 $C029 GS-MMU-IO!
 \ Mask board/VGC requests without restarting periodic events or clearing
 \ their pending bits. SCC/DOC source state and enables are preserved.
 0 GS-INT-ENABLE ! 0 GS-VGC-ENABLE ! GS-INT-IRQ-UPDATE
 \ The enables of C027 (keyboard, data, mouse) too, the full bits stay: the ROM starts again
 \ without clearing them, and an interrupt of the mouse before its handlers are set ends in the Monitor.
 GS-ADB-STATUS @ 84 INVERT AND GS-ADB-STATUS ! GS-ADB-IRQ-UPDATE
 GS-MACHINE-CARD-RESET-XT @ ?DUP IF EXECUTE THEN
 GS-MACHINE-IRQ-SYNC ;
