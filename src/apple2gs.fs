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
PREVIOUS DEFINITIONS BASE !
