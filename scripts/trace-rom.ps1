<#
.SYNOPSIS
Run bounded ROM01 diagnostics with SCC, RTC, ADB and board interrupts attached.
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
INCLUDE tests/rom/diagnostic.fs
VARIABLE RD-FILE
S" $($romPath.Replace('\','/'))" R/O OPEN-FILE THROW RD-FILE !
GS-ROM 131072 RD-FILE @ READ-FILE THROW 131072 <> IF -4511 THROW THEN
RD-FILE @ CLOSE-FILE THROW
GS-MMU-RESET GS-MMU-COMPAT-CLOCK
GS-MACHINE-DEVICES-RESET
$rtcInitialSeconds GS-MACHINE-RTC-POWER-ON
$videoSetup
['] RD-CLASS GS-ACCESS-CLASS-XT ! ['] RD-TRACE GS-BUS-TRACE-XT !
['] CPU-POWER-ON CATCH DUP RD-ERROR ! IF 1 RD-REASON ! ELSE GS-MACHINE-IRQ-SYNC $MaxInstructions RD-RUN THEN
GS-RTC-SYNC
." ROM-RTC-SECONDS " GS-RTC-SECONDS@ . CR
." ROM-ADB-STATE " GS-ADB-COMMAND @ . GS-ADB-PARAM-COUNT @ . GS-ADB-PARAM-NEEDED @ .
GS-ADB-REQUEST-ADDRESS @ . GS-ADB-STATUS @ . GS-ADB-IRQ @ . CR
." ROM-ADB-PARAMS " GS-ADB-PARAMS C@ . GS-ADB-PARAMS 1+ C@ .
GS-ADB-PARAMS 2 + C@ . GS-ADB-PARAMS 3 + C@ . CR
." ROM-ADB-SRQ " GS-ADB-SRQ-MASK @ . GS-ADB-SRQ-PENDING @ . CR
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
  $romHash-ne(Get-FileHash $romPath).Hash -or $binaryHash-ne(Get-FileHash $exe).Hash -or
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
 $adbMatch=[regex]::Match($stdout,'(?m)^ROM-ADB-STATE ([^\r\n]+)')
 $adbValues=@($adbMatch.Groups[1].Value.Trim() -split '\s+' | ForEach-Object {[long]$_})
 if($adbValues.Count -ne 6){throw 'Unexpected ADB diagnostics.'}
 $adbParamsMatch=[regex]::Match($stdout,'(?m)^ROM-ADB-PARAMS ([^\r\n]+)')
 $adbParameters=@($adbParamsMatch.Groups[1].Value.Trim() -split '\s+' | ForEach-Object {[long]$_})
 if($adbParameters.Count -ne 4){throw 'Unexpected ADB parameter diagnostics.'}
 $adbSrqMatch=[regex]::Match($stdout,'(?m)^ROM-ADB-SRQ (\d+) (\d+)')
 if(-not $adbSrqMatch.Success){throw 'Missing ADB SRQ diagnostics.'}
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
 $report=[ordered]@{time=[DateTimeOffset]::Now.ToString('o');romSha256=$romHash;sigmaSha256=$binaryHash
  sourceHashes=$before;fingerprintsMatch=$true;programSha256=$programHash
  maxInstructions=$MaxInstructions;videoAttached=[bool]$Video;sccAttached=$true;rtcAttached=$true
  rtc=[ordered]@{initialSeconds=$rtcInitialSeconds;source=$rtcTimeSource
   hostLocalDateTime=$(if($rtcHostTime){$rtcHostTime.ToString('o')}else{$null})
   hostTimeZone=$(if($rtcHostTime){[TimeZoneInfo]::Local.Id}else{$null})
   progression='virtual GS ticks only';epoch='1904-01-01 local calendar';pram='new blank 256-byte image'
   finalSeconds=[uint32]$rtcFinalMatch.Groups[1].Value
   transferCount=[long]$rtcCountMatch.Groups[1].Value;lastTransfers=$rtcTransfers}
  adb=[ordered]@{command=$adbValues[0];parametersReceived=$adbValues[1];parametersNeeded=$adbValues[2]
   parameters=$adbParameters;requestedAddress=$adbValues[3];status=$adbValues[4];irq=$adbValues[5]
   srqMask=[long]$adbSrqMatch.Groups[1].Value;srqPending=[long]$adbSrqMatch.Groups[2].Value
   requirement=$(if($state.error -eq -4601){'MCU state/firmware specification required'}else{$null})
   requestedMemoryKind=$(if($adbValues[0] -eq 9 -and $adbValues[3] -lt 96){'MCU RAM'}else{$null})
   transferCount=[long]$adbCountMatch.Groups[1].Value;lastTransfers=$adbTransfers}
  interrupts=[ordered]@{boardEnable=$intValues[0];boardPending=$intValues[1];boardIrq=$intValues[2]
   vgcEnable=$intValues[3];vgcPending=$intValues[4];vgcIrq=$intValues[5]}
  sccPinPolicy='MAME IIgs compatibility: A CTS/DCD asserted, B unasserted; not measured cable levels';state=$state
  reasonLegend='0=instruction limit,1=guest/core exception,2=STP,3=WAI; none proves successful boot'
  log=(Join-Path $work 'stdout.log')}
 $report|ConvertTo-Json -Depth 6|Set-Content (Join-Path $work 'report.json')
 [ordered]@{state=$state;report=(Join-Path $work 'report.json')}|ConvertTo-Json -Depth 4
} finally {$p.Dispose()}
