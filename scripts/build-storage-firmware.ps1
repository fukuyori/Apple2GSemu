#requires -Version 7.0
<#
.SYNOPSIS
Write src/storage-firmware.fs, the bytes made by src/storage-firmware-source.fs.
#>
[CmdletBinding()]
param([string]$Sigma='sigma')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$relative='build/storage-firmware-'+[guid]::NewGuid().ToString('N')
$work=Join-Path $root $relative
[void][IO.Directory]::CreateDirectory($work)
[IO.File]::WriteAllText((Join-Path $work 'build.fs'),@"
INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL
INCLUDE src/storage-firmware-source.fs
VARIABLE BF
: BF-RUN GS-SF-EMIT-BUILD S" $relative/firmware.bin" W/O BIN CREATE-FILE THROW BF !
 GS-SLOT-ROM7 256 BF @ WRITE-FILE THROW GS-SLOT-EXPANSION GS-SF-SIZE @ BF @ WRITE-FILE THROW
 BF @ CLOSE-FILE THROW ." FIRMWARE-BUILD-PASS" CR ;
BF-RUN BYE
"@)
Push-Location $root
try{$output=(& $Sigma "$relative/build.fs" 2>&1|Out-String)}finally{Pop-Location}
if(-not$output.Contains('FIRMWARE-BUILD-PASS')){throw "Firmware build failed.`n$output"}
$bytes=[IO.File]::ReadAllBytes((Join-Path $work 'firmware.bin'))
$lines=[Collections.Generic.List[string]]::new()
$lines.AddRange([string[]]@('\ Made by scripts/build-storage-firmware.ps1 from src/storage-firmware-source.fs. Do not edit.',
 '\ Original guest storage firmware of the virtual slot 7 card, kept as data to save code space.',
 "$($bytes.Length-256) CONSTANT GS-STORAGE-FW-SIZE",'CREATE GS-STORAGE-FW-BYTES \ C700-C7FF, then C800 on'))
for($i=0;$i-lt$bytes.Length;$i+=16){
 $lines.Add((@($bytes[$i..([Math]::Min($i+15,$bytes.Length-1))]|ForEach-Object{'${0:X2} C,'-f$_})-join' '))
}
$lines.AddRange([string[]]@(': GS-STORAGE-FIRMWARE-BUILD ( -- ) \ CFFF is RTS; the rest above the body is empty',
 ' GS-STORAGE-FW-BYTES GS-SLOT-ROM7 256 MOVE GS-SLOT-EXPANSION 2048 255 FILL',
 ' GS-STORAGE-FW-BYTES 256 + GS-SLOT-EXPANSION GS-STORAGE-FW-SIZE MOVE 96 GS-SLOT-EXPANSION 2047 + C! ;',''))
[IO.File]::WriteAllText((Join-Path $root 'src/storage-firmware.fs'),($lines-join"`r`n"),[Text.UTF8Encoding]::new($false))
"src/storage-firmware.fs: $($bytes.Length) bytes"
