\ Load from the repository root. All guest/runtime words live in GS.
BASE @ DECIMAL
VOCABULARY GS ALSO GS DEFINITIONS
INCLUDE src/timing.fs
INCLUDE src/compat-clock.fs
INCLUDE src/memory.fs
INCLUDE src/cpu/state.fs
INCLUDE src/cpu/address.fs
INCLUDE src/cpu/cpu.fs
INCLUDE src/mmu.fs
INCLUDE src/mmu-shadow.fs
INCLUDE src/slot.fs
INCLUDE src/media.fs
INCLUDE src/storage.fs
INCLUDE src/storage-firmware.fs
INCLUDE src/unpopulated-ram.fs
INCLUDE src/unpopulated-rom.fs
INCLUDE src/scc.fs
INCLUDE src/clock.fs
INCLUDE src/adb.fs
INCLUDE src/doc.fs
INCLUDE src/langsel.fs
INCLUDE src/annunciator.fs
INCLUDE src/speaker.fs
INCLUDE src/disk-control.fs
INCLUDE src/iwm.fs
INCLUDE src/iwm-clock.fs
INCLUDE src/empty-slot-io.fs
INCLUDE src/font.fs
INCLUDE src/video.fs
INCLUDE src/video-cache.fs
INCLUDE src/video-timing.fs
INCLUDE src/video-shr.fs
INCLUDE src/video-border.fs
INCLUDE src/video-scanner.fs
INCLUDE src/interrupts.fs
INCLUDE src/video-composite.fs
INCLUDE src/machine.fs
PREVIOUS DEFINITIONS BASE !
