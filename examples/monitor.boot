# システムモニターに入り、短い機械語を書いて逆アセンブルし、実行する。画面にAが出る。
ROM "../roms/ROM"
MCU-ROM "../roms/341s0345.bin"
NO-SAVE

TIMEOUT 60000
WAIT "Check startup device"
RESET
WAIT "]"
TYPE "CALL -151"
WAIT "*"
TYPE "300:A9 C1 20 ED FD 60"
TYPE "300L"
WAIT "JSR"
TYPE "300G"
