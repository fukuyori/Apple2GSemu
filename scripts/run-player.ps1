#requires -Version 7.0

<#
.SYNOPSIS
Run the bounded Apple IIgs player with an optional native window.
.DESCRIPTION
The default compiles private source snapshots without starting the ROM or a window.
Native mode displays from startup. Closing its window ends the run.
Original ROM, PRAM and media remain read-only; exports use new private files.
Media-backed runs save settings and media together after a normal exit and
automatically load the last complete generation on the next matching run.
.PARAMETER RunWindow
Start a native window and deliver physical keyboard/mouse input through ADB.
.PARAMETER Headless
Run without a window for the specified finite slice budget.
.PARAMETER PrepareOnly
Compile definitions and validate the composed runner without starting the guest.
.PARAMETER MaxSlices
Maximum number of finite CPU slices. Default 1000000.
.PARAMETER SliceSize
Boundary opportunities per slice, between 1 and 10000. Default 1000.
.PARAMETER WaitMilliseconds
Finite host sleep between slices, between 0 and 1000. Default 1.
.PARAMETER TimeoutSeconds
Host process deadline in seconds, at most 900. Default 900.
.PARAMETER StorageImage
Optional 2IMG/ZIP media copied into private storage; requires Pram as well.
.PARAMETER Pram
Optional existing 256-byte PRAM used with StorageImage; never overwritten.
.PARAMETER RtcSeconds
Optional fixed local-1904 epoch seconds for repeatable diagnostics.
Omit to use the PC local calendar once at startup, then advance in guest time.
.PARAMETER StateDirectory
Parent directory for private persistent sessions. Default data/player-state.
Original media and seed PRAM identify a session; generations are retained.
.PARAMETER NoPersistence
Use the original inputs without reading or writing the persistent store.
Private diagnostic exports are still produced.
#>
[CmdletBinding()]
param([switch]$RunWindow,[switch]$Headless,[switch]$PrepareOnly,[string]$Sigma='',
 [string]$Rom='roms/ROM',[string]$McuRom='roms/341s0345.bin',
 [string]$StorageImage='',[string]$Pram='',
 [string]$StateDirectory='',[switch]$NoPersistence,
 [Nullable[uint32]]$RtcSeconds=$null,
 [ValidateRange(1,1000000)][int]$MaxSlices=1000000,
 [ValidateRange(1,10000)][int]$SliceSize=1000,
 [ValidateRange(0,1000)][int]$WaitMilliseconds=1,
 [ValidateRange(1,900)][int]$TimeoutSeconds=900)
$ErrorActionPreference='Stop'
if(([int][bool]$RunWindow+[int][bool]$Headless+[int][bool]$PrepareOnly)-gt1){throw 'Choose only one execution mode.'}
if([bool]$StorageImage-ne[bool]$Pram){throw 'Specify both StorageImage and Pram.'}
$root=Split-Path -Parent $PSScriptRoot
foreach($assetName in @('Rom','McuRom','StorageImage','Pram')){
 $assetValue=Get-Variable -Name $assetName -ValueOnly
 if($assetValue-and-not[IO.Path]::IsPathRooted($assetValue)){
  Set-Variable -Name $assetName -Value (Join-Path $root $assetValue)
 }
}
if(-not$Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$relative='build/player-'+[guid]::NewGuid().ToString('N')
$work=Join-Path $root $relative
[void][IO.Directory]::CreateDirectory((Join-Path $work 'src'))
$source=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files=@($source.FullName)+@($PSCommandPath,(Join-Path $PSScriptRoot 'trace-rom.ps1'),
 (Join-Path $PSScriptRoot 'player-state.ps1'),
 (Join-Path $root 'tests/rom/diagnostic.fs'),$exe)
foreach($asset in @($Rom,$McuRom,$StorageImage,$Pram)){
 if($asset){$files+=if([IO.Path]::IsPathRooted($asset)){$asset}else{Join-Path $root $asset}}
}
function Get-PlayerHashes {
 @($files|Sort-Object -Unique|ForEach-Object {
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_);sha256=(Get-FileHash -LiteralPath $_).Hash}
 })
}
$before=@(Get-PlayerHashes)
$before|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs.json')
$privateStateHelper=Join-Path $work 'player-state.ps1'
[IO.File]::Copy((Join-Path $PSScriptRoot 'player-state.ps1'),$privateStateHelper)
. $privateStateHelper
foreach($file in $source){
 $part=[IO.Path]::GetRelativePath((Join-Path $root 'src'),$file.FullName)
 $destination=Join-Path (Join-Path $work 'src') $part
 [void][IO.Directory]::CreateDirectory((Split-Path -Parent $destination))
 [IO.File]::WriteAllText($destination,[IO.File]::ReadAllText($file.FullName).Replace('INCLUDE src/','INCLUDE '+$relative+'/src/'))
}
[IO.File]::Copy((Join-Path $root 'tests/rom/diagnostic.fs'),(Join-Path $work 'diagnostic.fs'))
$windowLiteral=if($RunWindow){'TRUE'}else{'FALSE'}
$fixture=@'
VARIABLE PR-CLEANUP-ERROR VARIABLE PR-OUTER-ERROR VARIABLE PR-DETACH-ERROR
: PR-SAVE-PRAM { | file -- }
 GS-PLAYER-DRAIN-STORAGE
 GS-RTC-SYNC
 S" @@WORK@@/pram-output.bin" W/O BIN CREATE-FILE THROW TO file
 GS-RTC-PRAM 256 file WRITE-FILE THROW file CLOSE-FILE THROW ;
: PR-READY
 S" @@WORK@@/window-ready" W/O BIN CREATE-FILE THROW CLOSE-FILE THROW ;
: PR-CLEANUP { | error -- }
 ['] GS-PLAYER-NATIVE-END CATCH TO error
 ['] GS-PLAYER-DETACH CATCH DUP PR-DETACH-ERROR !
 error IF DROP ELSE TO error THEN error THROW ;
: PR-RUN
 GS-PLAYER-RESET GS-PLAYER-ATTACH
 @@SLICE@@ GS-PLAYER-SLICE-SIZE ! @@WAIT@@ GS-PLAYER-WAIT-MS !
 @@WINDOW@@ IF GS-PLAYER-NATIVE-START PR-READY THEN
 @@SLICES@@ GS-PLAYER-RUN DROP ;
: PR-EXECUTE { | error -- }
 ['] PR-RUN CATCH DUP PR-OUTER-ERROR ! TO error
 error IF error GS-PLAYER-ERROR ! GS-PLAYER-FAILED GS-PLAYER-REASON ! THEN
 GS-PLAYER-CAPTURE
 ['] PR-CLEANUP CATCH PR-CLEANUP-ERROR !
 GS-PLAYER-STEPS @ RD-COUNT !
 GS-PLAYER-OPPORTUNITIES @ RD-OPPORTUNITIES !
 GS-PLAYER-SNAPSHOT CELL+ @ RD-START-PC !
 GS-PLAYER-ERROR @ ?DUP IF RD-ERROR ! 1 RD-REASON !
 ELSE PR-CLEANUP-ERROR @ ?DUP IF RD-ERROR ! 1 RD-REASON !
 ELSE GS-PLAYER-REASON @ GS-PLAYER-STP = IF 2 ELSE 0 THEN RD-REASON ! THEN THEN
 ." PLAYER-RESULT " GS-PLAYER-REASON @ . GS-PLAYER-ERROR @ . PR-CLEANUP-ERROR @ .
 GS-PLAYER-STEPS @ . GS-PLAYER-OPPORTUNITIES @ . GS-PLAYER-IDLES @ . GS-PLAYER-SLICES @ . CR
 ." PLAYER-SECONDARY " GS-PLAYER-SECONDARY-ERROR @ . PR-DETACH-ERROR @ . CR
 ." PLAYER-SNAPSHOT " 16 0 DO GS-PLAYER-SNAPSHOT I CELLS + @ . LOOP CR
 GS-PLAYER-ERROR @ PR-CLEANUP-ERROR @ OR GS-PLAYER-SECONDARY-ERROR @ OR 0=
 GS-PLAYER-REASON @ GS-PLAYER-BUDGET = GS-PLAYER-REASON @ GS-PLAYER-CLOSED = OR AND IF
  PR-SAVE-PRAM
  GS-PLAYER-CAPTURE
 THEN ;
'@
$fixture=$fixture.Replace('@@WORK@@',$relative).Replace('@@SLICE@@',[string]$SliceSize).
 Replace('@@WAIT@@',[string]$WaitMilliseconds).Replace('@@SLICES@@',[string]$MaxSlices).
 Replace('@@WINDOW@@',$windowLiteral)
[IO.File]::WriteAllText((Join-Path $work 'player-run.fs'),$fixture)
$includes=@('INCLUDE '+$relative+'/src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL',
 'INCLUDE '+$relative+'/src/mcu.fs', 'INCLUDE '+$relative+'/diagnostic.fs',
 'INCLUDE '+$relative+'/src/player.fs','INCLUDE '+$relative+'/src/player-native.fs',
 'INCLUDE '+$relative+'/player-run.fs')
$compile=Join-Path $work 'compile.fs'
[IO.File]::WriteAllText($compile,($includes-join[Environment]::NewLine)+
 [Environment]::NewLine+': PR-COMPILE DEPTH IF -4870 THROW THEN ." PLAYER-COMPILE-PASS" CR ; PR-COMPILE BYE')
$compileInfo=[Diagnostics.ProcessStartInfo]::new()
$compileInfo.FileName=$exe;$compileInfo.WorkingDirectory=$root;$compileInfo.UseShellExecute=$false
$compileInfo.CreateNoWindow=$true;$compileInfo.RedirectStandardOutput=$true;$compileInfo.RedirectStandardError=$true
$compileInfo.ArgumentList.Add('-m128M');$compileInfo.ArgumentList.Add($compile)
$compiler=[Diagnostics.Process]::new();$compiler.StartInfo=$compileInfo
try {
 [void]$compiler.Start();$out=$compiler.StandardOutput.ReadToEndAsync();$err=$compiler.StandardError.ReadToEndAsync()
 if(-not$compiler.WaitForExit(30000)){$compiler.Kill($true);$compiler.WaitForExit();throw 'Player compile timed out.'}
 $compileOutput=$out.GetAwaiter().GetResult();$compileError=$err.GetAwaiter().GetResult()
 if($compiler.ExitCode-ne0-or$compileError.Trim()-or-not$compileOutput.Contains('PLAYER-COMPILE-PASS')){
  throw "Player compile failed: $compileOutput $compileError"
 }
} finally {$compiler.Dispose()}
$runner=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'trace-rom.ps1'))
function Replace-PlayerOnce([string]$text,[string]$old,[string]$new){
 if(([regex]::Matches($text,[regex]::Escape($old))).Count-ne1){throw "Player composition marker missing or ambiguous: $old"}
 $text.Replace($old,$new)
}
$extra='INCLUDE tests/rom/diagnostic.fs'+[Environment]::NewLine+
 'INCLUDE '+$relative+'/src/player.fs'+[Environment]::NewLine+
 'INCLUDE '+$relative+'/src/player-native.fs'+[Environment]::NewLine+
 'INCLUDE '+$relative+'/player-run.fs'
$runner=Replace-PlayerOnce $runner 'INCLUDE tests/rom/diagnostic.fs' $extra
$runner=Replace-PlayerOnce $runner 'GS-MCU-MACHINE-POWER-ON GS-GLU-ATTACH GS-MCU-SCHEDULER-START' 'GS-MCU-MACHINE-POWER-ON GS-GLU-ATTACH GS-ADB-BUS-ATTACH GS-INPUT-MOUSE-ATTACH GS-MCU-SCHEDULER-START'
$runner=Replace-PlayerOnce $runner 'GS-MACHINE-IRQ-SYNC $MaxInstructions RD-RUN THEN' ('GS-MACHINE-IRQ-SYNC 0 RD-COUNT ! 0 RD-REASON ! THEN'+[Environment]::NewLine+'RD-ERROR @ 0= IF PR-EXECUTE THEN')
$waitMarker='if(-not $p.WaitForExit($TimeoutSeconds*1000)){$p.Kill($true);$p.WaitForExit();throw ''ROM diagnostic timed out.''}'
$processRecord=@'
 [ordered]@{pid=$p.Id;executable=$p.StartInfo.FileName;work='@@WORK@@';program=$program;started=[DateTimeOffset]::Now.ToString('o')}|
 ConvertTo-Json|Set-Content -LiteralPath '@@WORK@@/controller-process.json'
 Write-Host "PLAYER-RUNNING pid=$($p.Id) work=@@WORK@@"
'@
$processRecord=$processRecord.Replace('@@WORK@@',$work.Replace("'","''"))
$runner=Replace-PlayerOnce $runner $waitMarker ($processRecord+[Environment]::NewLine+$waitMarker)
$runner=$runner.Replace('$PSScriptRoot',("'"+$PSScriptRoot.Replace("'","''")+"'"))
$runner=$runner.Replace("'build/rom-diagnostic'",("'"+$relative+"/diagnostic'"))
$runner=$runner.Replace('INCLUDE src/','INCLUDE '+$relative+'/src/')
$runner=$runner.Replace('INCLUDE tests/rom/diagnostic.fs','INCLUDE '+$relative+'/diagnostic.fs')
$runner=$runner.Replace("Join-Path "+'$root '+"'src'",("Join-Path "+'$root '+"'"+$relative+"/src'"))
$runner=$runner.Replace("'tests/rom/diagnostic.fs'",("'"+$relative+"/diagnostic.fs'"))
$runner=Replace-PlayerOnce $runner 'maxInstructions=$MaxInstructions;initialBoundaryBudget=$MaxInstructions' ('maxInstructions=$null;initialBoundaryBudget=0;playerMaxSlices='+$MaxSlices+';playerSliceSize='+$SliceSize)
$runner=Replace-PlayerOnce $runner "budgetPolicy='bounded boundary opportunities; reset/hold opportunities do not count as CPU steps'" "budgetPolicy='player slice budget; reset/hold opportunities do not count as CPU steps'"
$privateRunner=Join-Path $work 'trace-player.ps1'
[IO.File]::WriteAllText($privateRunner,$runner)
$tokens=$null;$parseErrors=$null
[void][Management.Automation.Language.Parser]::ParseFile($privateRunner,[ref]$tokens,[ref]$parseErrors)
if($parseErrors.Count){throw 'Composed player runner syntax failed.'}
$privateFiles=@(Get-ChildItem $work -Recurse -File|Where-Object Name -ne 'inputs.json')
function Get-PlayerSnapshotHashes {
 @($privateFiles|Sort-Object FullName|ForEach-Object {
  [ordered]@{file=[IO.Path]::GetRelativePath($work,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
 })
}
$privateBefore=@(Get-PlayerSnapshotHashes)
$privateBefore|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'snapshot-inputs.json')
if(-not$RunWindow-and-not$Headless){
 if(($before|ConvertTo-Json -Compress)-ne(@(Get-PlayerHashes)|ConvertTo-Json -Compress)){throw 'Player inputs changed.'}
 [ordered]@{mode='prepare-only';windowOpened=$false;fingerprintsMatch=$true;output=$compileOutput.Trim();work=$work}|ConvertTo-Json
 return
}
$mutex=$null;$locked=$false;$stateSession=$null
$persistenceEnabled=[bool]$StorageImage-and-not$NoPersistence
$stateLoaded=$null;$statePublished=$null;$pramInputSource=$null;$pramInputHash=$null
try {
 if($RunWindow){
  $mutex=[Threading.Mutex]::new($false,'Local\Apple2gsGuiAcceptance')
  $locked=$mutex.WaitOne(0)
  if(-not$locked){throw 'Another native acceptance owns the UI gate.'}
 }
 $effectiveMedia=$StorageImage;$effectivePram=$Pram
 if($persistenceEnabled){
  if(-not$StateDirectory){$StateDirectory=Join-Path $root 'data/player-state'}
  elseif(-not[IO.Path]::IsPathRooted($StateDirectory)){$StateDirectory=Join-Path $root $StateDirectory}
  $identity=Get-PlayerStateIdentity -RomPath $Rom -McuPath $McuRom -MediaPath $StorageImage -PramPath $Pram
  $stateSession=Open-PlayerStateSession -StateDirectory $StateDirectory -Identity $identity
  $stateLoaded=$stateSession.Current
  if($stateLoaded){$effectiveMedia=$stateLoaded.Media;$effectivePram=$stateLoaded.Pram}
 }
 if($effectivePram){
  $pramInputSource=$effectivePram
  $pramInputHash=(Get-FileHash -LiteralPath $pramInputSource).Hash
  $effectivePram=Join-Path $work 'pram-input.bin'
  [IO.File]::Copy($pramInputSource,$effectivePram)
  if((Get-FileHash -LiteralPath $effectivePram).Hash-ne$pramInputHash){throw 'PRAM input copy changed.'}
  [ordered]@{source=$pramInputSource;copy=$effectivePram;sha256=$pramInputHash}|
   ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'execution-inputs.json')
 }
 Write-Host "PLAYER-WORK $work"
 $arguments=@{Sigma=$exe;Rom=$Rom;McuRom=$McuRom;Video=$true
  MaxInstructions=1;TimeoutSeconds=$TimeoutSeconds;TraceEntries=32;CaptureFrame=$true}
 if($null-ne$RtcSeconds){$arguments.RtcSeconds=$RtcSeconds}
 if($StorageImage){$arguments.StorageImage=$effectiveMedia;$arguments.Pram=$effectivePram;$arguments.ExportStorage=$true}
 $summary=(& $privateRunner @arguments|Out-String)|ConvertFrom-Json
 $report=Get-Content -LiteralPath $summary.report -Raw|ConvertFrom-Json
 $stdout=[IO.File]::ReadAllText($report.log)
 $resultMatch=[regex]::Match($stdout,'(?m)^PLAYER-RESULT ([^\r\n]+)')
 if(-not$resultMatch.Success){throw 'Player result missing.'}
 $values=@($resultMatch.Groups[1].Value.Trim()-split'\s+'|ForEach-Object{[long]$_})
 $secondaryMatch=[regex]::Match($stdout,'(?m)^PLAYER-SECONDARY (-?\d+) (-?\d+)\s*$')
 if(-not$secondaryMatch.Success){throw 'Player secondary error diagnostics missing.'}
 if($values.Count-ne7-or$values[1]-ne0-or$values[2]-ne0-or$report.state.error-ne0-or$report.frame.error-ne0-or
  [long]$secondaryMatch.Groups[1].Value-ne0-or[long]$secondaryMatch.Groups[2].Value-ne0-or-not$report.fingerprintsMatch){
  throw 'Player execution or cleanup failed.'
 }
 if(($before|ConvertTo-Json -Compress)-ne(@(Get-PlayerHashes)|ConvertTo-Json -Compress)-or
  ($privateBefore|ConvertTo-Json -Compress)-ne(@(Get-PlayerSnapshotHashes)|ConvertTo-Json -Compress)){
  throw 'Player source or private snapshot changed.'
 }
 if($pramInputSource-and((Get-FileHash -LiteralPath $pramInputSource).Hash-ne$pramInputHash-or
  (Get-FileHash -LiteralPath $effectivePram).Hash-ne$pramInputHash)){
  throw 'Selected PRAM input changed; previous generation retained.'
 }
 $pramOutput=Join-Path $work 'pram-output.bin'
 if($stateSession-and$values[0]-in@(0,1)){
  if($report.storage.state.error-ne0-or($report.storage.state.status-band128)){
   throw 'Media controller has an incomplete or failed command; previous generation retained.'
  }
  if(-not(Test-Path -LiteralPath $pramOutput)-or(Get-Item -LiteralPath $pramOutput).Length-ne256){
   throw 'Complete PRAM output missing; previous generation retained.'
  }
  if((Get-FileHash -LiteralPath $report.storage.media.Image).Hash-ne$report.storage.media.ImageSha256-or
   (Get-FileHash -LiteralPath $report.storage.export.Image).Hash-ne$report.storage.export.Sha256){
   throw 'Media base or export changed; previous generation retained.'
  }
  $statePublished=Publish-PlayerState -Session $stateSession -Media $report.storage.export.Image -Pram $pramOutput
 }
 $result=[ordered]@{success=$true;mode=$(if($RunWindow){'native-window'}else{'headless'})
  reason=$values[0];error=$values[1];cleanupError=$values[2];steps=$values[3]
  secondaryError=[long]$secondaryMatch.Groups[1].Value;detachError=[long]$secondaryMatch.Groups[2].Value
  opportunities=$values[4];idles=$values[5];slices=$values[6];maxSlices=$MaxSlices;sliceSize=$SliceSize
  fingerprintsMatch=$true;snapshotFingerprintsMatch=$true;report=$summary.report;work=$work
  persistence=[ordered]@{enabled=$persistenceEnabled;directory=$(if($stateSession){$stateSession.Directory}else{$null})
   loadedGeneration=$(if($stateLoaded){$stateLoaded.Generation}else{$null})
   savedGeneration=$(if($statePublished){$statePublished.Generation}else{$null})
   saved=[bool]$statePublished;pramOutput=$(if(Test-Path -LiteralPath $pramOutput){$pramOutput}else{$null})}}
 $json=$result|ConvertTo-Json
 [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json)
 $json
} catch {
 [ordered]@{success=$false;error=$_.Exception.Message;work=$work}|ConvertTo-Json|
  Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
} finally {
 try {if($stateSession){Close-PlayerStateSession -Session $stateSession}}
 finally {
  if($locked){$mutex.ReleaseMutex()}
  if($mutex){$mutex.Dispose()}
 }
}
