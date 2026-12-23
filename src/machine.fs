\ Explicit device wiring. Loading the core never attaches devices.
\ Source bits are host wiring identifiers, not an Apple hardware register.
1 CONSTANT GS-IRQ-SCC
VARIABLE GS-MACHINE-IRQ-SOURCES
: GS-MACHINE-IRQ-SYNC ( -- ) GS-MACHINE-IRQ-SOURCES @ 0<> GS-IRQ ! ;
: GS-MACHINE-IRQ! { asserted source -- }
 asserted IF GS-MACHINE-IRQ-SOURCES @ source OR
 ELSE GS-MACHINE-IRQ-SOURCES @ source INVERT AND THEN
 GS-MACHINE-IRQ-SOURCES ! GS-MACHINE-IRQ-SYNC ;
: GS-MACHINE-SCC-IRQ ( asserted -- ) GS-IRQ-SCC GS-MACHINE-IRQ! ;
: GS-MACHINE-ATTACH ( -- )
 \ Call after MMU reset, once per chain construction; never reattach a lower
 \ device after another device has wrapped it. Repeating while topmost is safe.
 ['] GS-MACHINE-SCC-IRQ GS-SCC-IRQ-XT ! GS-SCC-ATTACH
 GS-SCC-IRQ @ GS-MACHINE-SCC-IRQ ;
: GS-MACHINE-DEVICES-RESET ( -- )
 \ MMU must already be reset. This does not reset CPU, MMU, ROM, or video.
 \ Pinned MAME IIgs compatibility policy: A CTS/DCD asserted; B unasserted.
 \ This is not a claim about measured disconnected physical cable levels.
 0 GS-MACHINE-IRQ-SOURCES ! 0 GS-SCC-IRQ-XT ! GS-SCC-POWER-ON
 40 1 GS-SCC-INITIAL-PINS 0 0 GS-SCC-INITIAL-PINS GS-MACHINE-ATTACH ;
\ CPU-POWER-ON clears its IRQ input: call GS-MACHINE-IRQ-SYNC afterwards.
: GS-MACHINE-RTC-POWER-ON ( seconds -- )
 \ Call after SCC wiring and before video attaches its shared C034 observer.
 GS-RTC-POWER-ON GS-RTC-ATTACH ;
