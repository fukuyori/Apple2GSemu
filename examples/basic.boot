# Applesoft BASICでプログラムを入力して実行する。ディスクは使わない。
# ROMは、このファイルの1つ上のromsフォルダーに置く。
ROM "../roms/ROM"
MCU-ROM "../roms/341s0345.bin"
NO-SAVE

TIMEOUT 60000
WAIT "Check startup device"
RESET
WAIT "]"
TYPE "NEW"
TYPE "10 FOR I=1 TO 9"
TYPE "20 PRINT I;" SQUARED = ";I*I"
TYPE "30 NEXT"
TYPE "RUN"
WAIT "9 SQUARED = 81"
