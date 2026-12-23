<#
.SYNOPSIS
Run bounded ROM01 diagnostics with real M50740 firmware, SCC, RTC and board IRQs.
.PARAMETER McuRom
Path to the selected 3072-byte ROM01 M50740 firmware (341s0345.bin).
.PARAMETER RtcSeconds
Inject fixed unsigned seconds since local 1904-01-01 for reproducible tests.
Omit to sample the PC's local calendar time once at startup. The guest RTC then
advances only with virtual machine ticks.
.PARAMETER MaxInstructions
Maximum number of completed guest instructions to attempt (default 1000000).
Reaching the bound does not prove successful boot.
.PARAMETER Video
Attach headless legacy video timing and floating bus. Does not open a window.
#>

#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma='', [string]$Rom='roms/ROM',
 [string]$McuRom='roms/341s0345.bin',
 [switch]$Video,
 [Nullable[uint32]]$RtcSeconds=$null,
 [ValidateRange(1,10000000)][int]$MaxInstructions=1000000,
 [ValidateRange(0,256)][int]$TraceEntries=32,
 [ValidateRange(1,120)][int]$TimeoutSeconds=30)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'rtc-time.ps1')
$rtcHostTime=$null
if($null -eq $RtcSeconds){
 $rtcHostTime=[DateTimeOffset]::Now
 $rtcInitialSeconds=ConvertTo-RtcSeconds $rtcHostTime.DateTime
 $rtcTimeSource='host-local-once'
}else{
 $rtcInitialSeconds=[uint32]$RtcSeconds
 $rtcTimeSource='fixed-seconds'
}
$root=Split-Path -Parent $PSScriptRoot
if(-not $Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$romPath=if([IO.Path]::IsPathRooted($Rom)){$Rom}else{Join-Path $root $Rom}
$romPath=(Resolve-Path -LiteralPath $romPath).Path
if($romPath -match '["\r\n]'){throw 'ROM path cannot contain quotes or newlines.'}
$romHash=(Get-FileHash -LiteralPath $romPath).Hash
if((Get-Item -LiteralPath $romPath).Length -ne 131072 -or
 $romHash -ne '34CD454C6201BFD26839D6ACE2FF6B1231E09D6279E49B4890311756DC3825FB'){
 throw 'This diagnostic requires the selected, fingerprinted ROM01 image.'
}
$mcuPath=if([IO.Path]::IsPathRooted($McuRom)){$McuRom}else{Join-Path $root $McuRom}
$mcuPath=(Resolve-Path -LiteralPath $mcuPath).Path
if($mcuPath -match '["\r\n]'){throw 'MCU ROM path cannot contain quotes or newlines.'}
$mcuHash=(Get-FileHash -LiteralPath $mcuPath).Hash
if((Get-Item -LiteralPath $mcuPath).Length -ne 3072 -or
 $mcuHash -ne '3AFBE899E4B4DE8013BAC5AF45CF5EE7ED7E3513F3D303FE4AD798E318964B7C'){
 throw 'This diagnostic requires the selected, fingerprinted ROM01 M50740 image.'
}
$work=Join-Path $root 'build/rom-diagnostic'
[void][IO.Directory]::CreateDirectory($work)
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/rom/diagnostic.fs'),$PSCommandPath,(Join-Path $PSScriptRoot 'rtc-time.ps1')
function Get-Fingerprints {
 @($files | Sort-Object FullName | ForEach-Object {
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash $_.FullName).Hash}
 })
}
$before=@(Get-Fingerprints);$binaryHash=(Get-FileHash $exe).Hash
$videoSetup=if($Video){'GS-VIDEO-TIMING-RESET GS-VIDEO-ATTACH'}else{''}
$forth=@"
INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL
INCLUDE src/mcu.fs
INCLUDE tests/rom/diagnostic.fs
VARIABLE RD-FILE
S" $($romPath.Replace('\','/'))" R/O OPEN-FILE THROW RD-FILE !
GS-ROM 131072 RD-FILE @ READ-FILE THROW 131072 <> IF -4511 THROW THEN
RD-FILE @ CLOSE-FILE THROW
S" $($mcuPath.Replace('\','/'))" R/O OPEN-FILE THROW RD-FILE !
GS-MCU-ROM 3072 RD-FILE @ READ-FILE THROW 3072 <> IF -4511 THROW THEN
RD-FILE @ CLOSE-FILE THROW
GS-MMU-RESET GS-MMU-COMPAT-CLOCK
GS-MACHINE-DEVICES-RESET
GS-MCU-MACHINE-POWER-ON GS-GLU-ATTACH GS-MCU-SCHEDULER-START
['] GS-MCU-HOST-GUARD RD-BEFORE-STEP-XT !
$rtcInitialSeconds GS-MACHINE-RTC-POWER-ON
$videoSetup
['] RD-CLASS GS-ACCESS-CLASS-XT ! ['] RD-TRACE GS-BUS-TRACE-XT !
['] CPU-POWER-ON CATCH DUP RD-ERROR ! IF 1 RD-REASON ! ELSE GS-MACHINE-IRQ-SYNC $MaxInstructions RD-RUN THEN
GS-RTC-SYNC GS-IWM-SYNC
." ROM-DOC-STATE " GS-DOC-CONTROL @ . GS-DOC-ADDRESS @ . GS-DOC-READ-BUFFER @ .
GS-DOC-STATE @ . GS-DOC-IRQ @ . GS-DOC-ENABLED @ . GS-DOC-SLOT-NUMBER @ . GS-DOC-TIME @ . CR
." ROM-RTC-SECONDS " GS-RTC-SECONDS@ . CR
." ROM-MCU-STATE " GS-MCU-PC @ . GS-MCU-INSTRUCTION-PC @ . GS-MCU-OP @ .
GS-MCU-LAST-ADDRESS @ . GS-MCU-LAST-WRITING @ . GS-MCU-CYCLES @ . GS-MCU-TIME @ .
GS-MCU-RAM 81 + C@ . GS-MCU-RAM51-WRITES @ . GS-MCU-RAM51-WRITE-PC @ .
GS-MCU-RESET-LINE @ . GS-MCU-RESET-ASSERTIONS @ . GS-MCU-RESET-PENDING @ . CR
." ROM-IWM-STATE " GS-IWM-CONTROL @ . GS-IWM-PHASES @ . GS-IWM-MODE @ .
GS-IWM-STATUS @ . GS-IWM-DATA @ . GS-IWM-HANDSHAKE @ . GS-IWM-ACTIVE @ . GS-IWM-RW @ .
GS-IWM-TIME @ . GS-IWM-DELAY-UNTIL @ . GS-IWM-DEVSEL @ . GS-IWM-DISK-CONTROL @ .
GS-IWM-READ-BITS @ . GS-IWM-WRITTEN-BITS @ . GS-IWM-WRITE-PULSES @ . CR
." ROM-EMPTY-ROM-STATE " GS-EMPTY-ROM-READS @ . GS-EMPTY-ROM-WRITES @ . GS-EMPTY-ROM-LAST-ADDRESS @ . GS-EMPTY-ROM-LAST-WRITING @ . GS-EMPTY-ROM-LAST-TICK @ . CR
." ROM-UNPOP-STATE " GS-UNPOP-READS @ . GS-UNPOP-WRITES @ . GS-UNPOP-LAST-ADDRESS @ . GS-UNPOP-LAST-WRITING @ . GS-UNPOP-LAST-TICK @ . CR
." ROM-DISK-STATE " GS-DISK-CONTROL @ . GS-DISK-CONTROL-WRITES @ . GS-DISK-CONTROL-LAST-TICK @ . CR
." ROM-SPEAKER-STATE " GS-SPEAKER-STATE @ . GS-SPEAKER-LEVEL @ . GS-SPEAKER-EDGES @ . GS-SPEAKER-LAST-TICK @ . CR
." ROM-ANN-STATE " GS-ANN-OUTPUTS C@ . GS-ANN-OUTPUTS 1+ C@ . GS-ANN-OUTPUTS 2 + C@ . CR
." ROM-LANGSEL " GS-LANGSEL @ . CR
." ROM-GLU-STATE " GS-ADB-STATUS @ . GS-ADB-IRQ @ . CR
." ROM-INT-STATE " GS-INT-ENABLE @ . GS-INT-PENDING @ . GS-INT-IRQ @ .
GS-VGC-ENABLE @ . GS-VGC-PENDING @ . GS-VGC-IRQ @ . CR
$TraceEntries RD-REPORT BYE
"@
# IF is compile-only in standard Forth: put the generated sequence in one word.
$forth=$forth.Replace('VARIABLE RD-FILE',"VARIABLE RD-FILE`n: RD-MAIN")
$forth=$forth.Replace("$TraceEntries RD-REPORT BYE","$TraceEntries RD-REPORT ; RD-MAIN BYE")
$program=Join-Path $work 'run.fs';[IO.File]::WriteAllText($program,$forth)
$programHash=(Get-FileHash $program).Hash
$info=[Diagnostics.ProcessStartInfo]::new()
$info.FileName=$exe;$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true;$info.ArgumentList.Add($program)
$p=[Diagnostics.Process]::new();$p.StartInfo=$info
try {
 [void]$p.Start();$outTask=$p.StandardOutput.ReadToEndAsync();$errTask=$p.StandardError.ReadToEndAsync()
 if(-not $p.WaitForExit($TimeoutSeconds*1000)){$p.Kill($true);$p.WaitForExit();throw 'ROM diagnostic timed out.'}
 $stdout=$outTask.GetAwaiter().GetResult();$stderr=$errTask.GetAwaiter().GetResult()
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
 [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
 $after=@(Get-Fingerprints)
 if(($before|ConvertTo-Json -Depth 4 -Compress)-ne($after|ConvertTo-Json -Depth 4 -Compress) -or
  $romHash-ne(Get-FileHash $romPath).Hash -or $mcuHash-ne(Get-FileHash $mcuPath).Hash -or $binaryHash-ne(Get-FileHash $exe).Hash -or
  $programHash-ne(Get-FileHash $program).Hash){throw 'Diagnostic inputs changed during execution.'}
 if($p.ExitCode -ne 0 -or $stderr.Trim() -or -not $stdout.Contains('ROM-DIAGNOSTIC-END')){
  throw "ROM diagnostic harness failed: $stdout $stderr"
 }
 $line=[regex]::Match($stdout,'(?m)^ROM-STATE ([^\r\n]+)')
 $values=@($line.Groups[1].Value.Trim() -split '\s+' | ForEach-Object {[long]$_})
 $names=@('reason','error','instructions','instructionStart','pbr','pc','a','x','y','s','p','e','irq','nmi','abort','cycles','ticks','lastAddress','lastWriting')
 if($values.Count -ne $names.Count){throw 'Unexpected ROM state format.'}
 $state=[ordered]@{};for($i=0;$i-lt$names.Count;$i++){$state[$names[$i]]=$values[$i]}
 $rtcTransfers=@([regex]::Matches($stdout,'(?m)^ROM-RTC ([^\r\n]+)') | ForEach-Object {
  $v=@($_.Groups[1].Value.Trim() -split '\s+' | ForEach-Object {[long]$_})
  if($v.Count -ne 5){throw 'Unexpected RTC transfer format.'}
  [ordered]@{address=$v[0];byte=$v[1];writing=($v[2]-ne 0);cycle=$v[3];tick=$v[4]}
 })
 $rtcFinalMatch=[regex]::Match($stdout,'(?m)^ROM-RTC-SECONDS (\d+)')
 $rtcCountMatch=[regex]::Match($stdout,'(?m)^ROM-RTC-COUNT (\d+)')
 if(-not $rtcFinalMatch.Success -or -not $rtcCountMatch.Success){throw 'Missing RTC diagnostics.'}
 $mcuMatch=[regex]::Match($stdout,'(?m)^ROM-MCU-STATE ([^\r\n]+)')
 $mcuValues=@($mcuMatch.Groups[1].Value.Trim() -split '\s+' | ForEach-Object {[long]$_})
 $mcuNames=@('pc','instructionStart','opcode','lastAddress','lastWriting','cycles','ticks','ram0051','ram0051Writes','ram0051LastWritePc','hostResetAsserted','hostResetAssertions','hostResetPending')
 if($mcuValues.Count -ne $mcuNames.Count){throw 'Unexpected MCU diagnostics.'}
 $mcuState=[ordered]@{};for($i=0;$i-lt$mcuNames.Count;$i++){$mcuState[$mcuNames[$i]]=$mcuValues[$i]}
 $gluMatch=[regex]::Match($stdout,'(?m)^ROM-GLU-STATE (\d+) (-?\d+)')
 if(-not $gluMatch.Success){throw 'Missing GLU diagnostics.'}
 $intMatch=[regex]::Match($stdout,'(?m)^ROM-INT-STATE ([^\r\n]+)')
 $intValues=@($intMatch.Groups[1].Value.Trim() -split '\s+' | ForEach-Object {[long]$_})
 if($intValues.Count -ne 6){throw 'Unexpected board interrupt diagnostics.'}
 $adbCountMatch=[regex]::Match($stdout,'(?m)^ROM-ADB-COUNT (\d+)')
 if(-not $adbCountMatch.Success){throw 'Missing ADB transfer count.'}
 $adbTransfers=@([regex]::Matches($stdout,'(?m)^ROM-ADB ([^\r\n]+)') | ForEach-Object {
  $v=@($_.Groups[1].Value.Trim() -split '\s+' | ForEach-Object {[long]$_})
  if($v.Count -ne 5){throw 'Unexpected ADB transfer format.'}
  [ordered]@{address=$v[0];byte=$v[1];writing=($v[2]-ne 0);cycle=$v[3];tick=$v[4]}
 })
 $docStateMatch=[regex]::Match($stdout,'(?m)^ROM-DOC-STATE ([^\r\n]+)')
 $docValues=@($docStateMatch.Groups[1].Value.Trim() -split '\s+' | ForEach-Object {[long]$_})
 $docNames=@('control','address','readBuffer','accessState','irq','enabledOscillators','slotNumber','ticks')
 if($docValues.Count-ne $docNames.Count){throw 'Unexpected DOC state format.'}
 $docState=[ordered]@{};for($i=0;$i-lt$docNames.Count;$i++){$docState[$docNames[$i]]=$docValues[$i]}
 $docCountMatch=[regex]::Match($stdout,'(?m)^ROM-DOC-COUNT (\d+)')
 if(-not $docCountMatch.Success){throw 'Missing DOC transfer count.'}
 $docTransfers=@([regex]::Matches($stdout,'(?m)^ROM-DOC ([^\r\n]+)') | ForEach-Object {
  $v=@($_.Groups[1].Value.Trim() -split '\s+' | ForEach-Object {[long]$_})
  if($v.Count -ne 5){throw 'Unexpected DOC transfer format.'}
  [ordered]@{address=$v[0];byte=$v[1];writing=($v[2]-ne 0);cycle=$v[3];tick=$v[4]}
 })
 $iwmCountMatch=[regex]::Match($stdout,'(?m)^ROM-IWM-COUNT (\d+)')
 if(-not $iwmCountMatch.Success){throw 'Missing IWM transfer count.'}
 $iwmTransfers=@([regex]::Matches($stdout,'(?m)^ROM-IWM ([^\r\n]+)') | ForEach-Object {
  $v=@($_.Groups[1].Value.Trim() -split '\s+' | ForEach-Object {[long]$_})
  if($v.Count-ne 5){throw 'Unexpected IWM transfer format.'}
  [ordered]@{address=$v[0];byte=$v[1];writing=($v[2]-ne 0);cycle=$v[3];tick=$v[4]}
 })
 function Get-StateNumbers([string]$tag,[int]$count) {
  $m=[regex]::Match($stdout,'(?m)^'+[regex]::Escape($tag)+' ([^\r\n]+)')
  if(-not $m.Success){throw "Missing $tag diagnostics."}
  $v=@($m.Groups[1].Value.Trim() -split '\s+' | ForEach-Object {[long]$_})
  if($v.Count-ne $count){throw "Unexpected $tag diagnostics."}
  $v
 }
 $iwmValues=@(Get-StateNumbers 'ROM-IWM-STATE' 15)
 $iwmNames=@('control','phases','mode','status','data','handshake','active','rw','ticks','disableDue','devsel','diskControl','readBits','writtenBits','writePulses')
 $iwmState=[ordered]@{};for($i=0;$i-lt$iwmNames.Count;$i++){$iwmState[$iwmNames[$i]]=$iwmValues[$i]}
 $report=[ordered]@{time=[DateTimeOffset]::Now.ToString('o');romSha256=$romHash;mcuRomSha256=$mcuHash;sigmaSha256=$binaryHash
  sourceHashes=$before;fingerprintsMatch=$true;programSha256=$programHash
  maxInstructions=$MaxInstructions;videoAttached=[bool]$Video;sccAttached=$true;rtcAttached=$true
  rtc=[ordered]@{initialSeconds=$rtcInitialSeconds;source=$rtcTimeSource
   hostLocalDateTime=$(if($rtcHostTime){$rtcHostTime.ToString('o')}else{$null})
   hostTimeZone=$(if($rtcHostTime){[TimeZoneInfo]::Local.Id}else{$null})
   progression='virtual GS ticks only';epoch='1904-01-01 local calendar';pram='new blank 256-byte image'
   finalSeconds=[uint32]$rtcFinalMatch.Groups[1].Value
   transferCount=[long]$rtcCountMatch.Groups[1].Value;lastTransfers=$rtcTransfers}
  mcu=[ordered]@{model='M50740 ROM01';state=$mcuState
   initialStatePolicy='RAM zero; A/X/Y zero; S=FF; P=14; reset 7 cycles. Unspecified silicon state uses deterministic model values.'
   hostResetPolicy='strict at host instruction boundary until board-wide reset is implemented'
   inputPolicy='No ADB peripherals; IIe keyboard disconnected; external ADB line high; disconnected R-port input=00 (MAME compatibility)'
   clockPolicy='16 GS ticks per CPU cycle; timer input oscillator/16';firmwareSha256=$mcuHash}
  adb=[ordered]@{backend='M50740 firmware via GLU';status=[long]$gluMatch.Groups[1].Value;irq=[long]$gluMatch.Groups[2].Value
   transferCount=[long]$adbCountMatch.Groups[1].Value;lastTransfers=$adbTransfers}
  doc=[ordered]@{attached=$true;state=$docState;adcPolicy='unconnected input requires explicit ADC hook';pcmOutput='not attached';transferCount=[long]$docCountMatch.Groups[1].Value;lastTransfers=$docTransfers}
  iwm=[ordered]@{attached=$true;drives=0;sense=1;flux='no transitions';transferCount=[long]$iwmCountMatch.Groups[1].Value;lastTransfers=$iwmTransfers;state=$iwmState}
  unpopulatedRom=[ordered]@{policy='ROM01 F0..FD read bank byte / ignored write; FE/FF remain actual ROM';state=@(Get-StateNumbers 'ROM-EMPTY-ROM-STATE' 5)}
  unpopulatedRam=[ordered]@{policy='40..7F read bank byte / ignored write; no added RAM or card aliases';state=@(Get-StateNumbers 'ROM-UNPOP-STATE' 5)}
  diskControl=@(Get-StateNumbers 'ROM-DISK-STATE' 3)
  speaker=@(Get-StateNumbers 'ROM-SPEAKER-STATE' 4)
  annunciator=@(Get-StateNumbers 'ROM-ANN-STATE' 3)
  langsel=[long]([regex]::Match($stdout,'(?m)^ROM-LANGSEL (\d+)').Groups[1].Value)
  interrupts=[ordered]@{boardEnable=$intValues[0];boardPending=$intValues[1];boardIrq=$intValues[2]
   vgcEnable=$intValues[3];vgcPending=$intValues[4];vgcIrq=$intValues[5]}
  sccPinPolicy='MAME IIgs compatibility: A CTS/DCD asserted, B unasserted; not measured cable levels';state=$state
  reasonLegend='0=instruction limit,1=guest/core exception,2=STP,3=WAI; none proves successful boot'
  log=(Join-Path $work 'stdout.log')}
 $report|ConvertTo-Json -Depth 6|Set-Content (Join-Path $work 'report.json')
 [ordered]@{state=$state;report=(Join-Path $work 'report.json')}|ConvertTo-Json -Depth 4
} finally {$p.Dispose()}
