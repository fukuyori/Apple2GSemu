#requires -Version 7.0

<#
.SYNOPSIS
Accept automatic save/load across two manually closed native player windows.
.DESCRIPTION
Default is preparation without a window. RunWindow needs the user's explained
start instruction. Click the title, wait about five seconds, and close each
window. The second opens after the first save completes. Originals and the
normal data store are preserved; this test uses a new private StateDirectory.
.PARAMETER RunWindow
Open two windows sequentially for the user's manual close actions.
.PARAMETER Headless
Run two short headless rounds to check the same save/load assertions.
.PARAMETER Floppy35Image
Optional 800KB 2MG/ZIP saved with the SmartPort image and PRAM.
.PARAMETER TimeoutSeconds
Deadline for each child, at most 120 seconds; default 120.
#>
[CmdletBinding()]
param([switch]$RunWindow,[switch]$Headless,[string]$Sigma='',[string]$Rom='roms/ROM',
 [string]$McuRom='roms/341s0345.bin',
 [string]$StorageImage='disks/System Software 6.0.1 Harddisk (1989)(Apple).zip',
 [string]$Pram='build/pram-probe-3635/PRAM-ROM01-tool-verified-20261223.bin',
 [string]$Floppy35Image='',
 [ValidateRange(10,120)][int]$TimeoutSeconds=120)
$ErrorActionPreference='Stop'
if($RunWindow-and$Headless){throw 'Choose RunWindow or Headless.'}
$root=Split-Path -Parent $PSScriptRoot
foreach($name in @('Rom','McuRom','StorageImage','Pram','Floppy35Image')){
 $value=Get-Variable -Name $name -ValueOnly
 if($value-and-not[IO.Path]::IsPathRooted($value)){Set-Variable -Name $name -Value (Join-Path $root $value)}
}
if(-not$Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$Sigma=(Get-Command $Sigma -ErrorAction Stop).Source
$playerScript=Join-Path $PSScriptRoot 'run-player.ps1'
$helper=Join-Path $PSScriptRoot 'player-state.ps1'
. $helper
$playerArguments=@{Sigma=$Sigma;Rom=$Rom;McuRom=$McuRom;StorageImage=$StorageImage;Pram=$Pram}
if($Floppy35Image){$playerArguments.Floppy35Image=$Floppy35Image}
if(-not$RunWindow-and-not$Headless){
 & $playerScript -PrepareOnly @playerArguments
 return
}
$work=Join-Path $root ('build/player-persistence-native-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$store=Join-Path $work 'store'
$files=@($PSCommandPath,$playerScript,$helper,$Rom,$McuRom,$StorageImage,$Pram,$Sigma)
if($Floppy35Image){$files+=$Floppy35Image}
$files+=@((Join-Path $PSScriptRoot 'trace-rom.ps1'),(Join-Path $PSScriptRoot 'rtc-time.ps1'),
 (Join-Path $PSScriptRoot 'storage-media.ps1'),(Join-Path $PSScriptRoot 'player-floppy35.ps1'),(Join-Path $root 'tests/rom/diagnostic.fs'))
$files+=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs'|ForEach-Object FullName)
function Get-NativePersistenceHashes {
 @($files|Sort-Object -Unique|ForEach-Object{
  [ordered]@{file=$_;sha256=(Get-FileHash -LiteralPath $_).Hash}
 })
}
$before=@(Get-NativePersistenceHashes)
$before|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs.json')
$runs=[Collections.Generic.List[object]]::new();$session=$null;$firstSelection=$null
Write-Host "NATIVE-PERSISTENCE-WORK $work"
try {
 for($round=1;$round-le2;$round++){
  if($RunWindow){Write-Host "NATIVE-PERSISTENCE-ROUND $round : click title, wait about five seconds, then close the window."}
  $execution=@{StateDirectory=$store;TimeoutSeconds=$TimeoutSeconds}
  if($RunWindow){$execution.RunWindow=$true}else{$execution.Headless=$true;$execution.MaxSlices=2;$execution.SliceSize=1000;$execution.WaitMilliseconds=0}
  $json=(& $playerScript @playerArguments @execution|Out-String)
  $run=$json|ConvertFrom-Json
  $runs.Add($run)
  $expectedReason=if($RunWindow){1}else{0}
  if(-not$run.success-or$run.reason-ne$expectedReason-or-not$run.persistence.saved-or
   $run.error-ne0-or$run.cleanupError-ne0-or$run.secondaryError-ne0-or$run.detachError-ne0-or
   -not$run.fingerprintsMatch-or-not$run.snapshotFingerprintsMatch){throw 'Native player did not complete a clean close and save.'}
  if($RunWindow-and-not(Test-Path -LiteralPath (Join-Path $run.work 'window-ready'))){throw 'Native window startup marker is missing.'}
  $identityArguments=@{RomPath=$Rom;McuPath=$McuRom;MediaPath=$StorageImage;PramPath=$Pram}
  if($Floppy35Image){$identityArguments.Floppy35Path=$Floppy35Image}
  $identity=Get-PlayerStateIdentity @identityArguments
  $session=Open-PlayerStateSession -StateDirectory $store -Identity $identity
  $current=$session.Current
  if($current.Generation-ne$run.persistence.savedGeneration){throw 'Native save did not become the current generation.'}
  if($round-eq1){
   if($run.persistence.loadedGeneration){throw 'Isolated first native run unexpectedly loaded a previous generation.'}
   $firstSelection=$current
  }else{
   if($run.persistence.loadedGeneration-ne$firstSelection.Generation-or$current.PreviousGeneration-ne$firstSelection.Generation-or
    $current.Generation-eq$firstSelection.Generation){throw 'Second native run did not inherit and retain the first generation.'}
   $report=Get-Content -LiteralPath $run.report -Raw|ConvertFrom-Json
   if($report.rtc.pramSha256-ne$firstSelection.PramSha256-or$report.storage.media.SourceSha256-ne$firstSelection.MediaSha256){
    throw 'Second native run did not consume the first saved PRAM and media.'
   }
   if((Get-FileHash -LiteralPath $firstSelection.Media).Hash-ne$firstSelection.MediaSha256-or
    (Get-FileHash -LiteralPath $firstSelection.Pram).Hash-ne$firstSelection.PramSha256){throw 'First native generation was modified.'}
   if($Floppy35Image){
    if($run.floppy35.input.Source-ne$firstSelection.Floppy35-or
     $run.floppy35.input.SourceSha256-ne$firstSelection.Floppy35Sha256-or
     (Get-FileHash -LiteralPath $firstSelection.Floppy35).Hash-ne$firstSelection.Floppy35Sha256){
     throw 'Second player run did not consume and retain the first Floppy35 payload.'
    }
   }
  }
  Close-PlayerStateSession $session;$session=$null
  $runs.ToArray()|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $work 'runs.json')
 }
 $after=@(Get-NativePersistenceHashes)
 if(($before|ConvertTo-Json -Compress)-ne($after|ConvertTo-Json -Compress)){throw 'Native persistence test inputs changed.'}
 $result=[ordered]@{passed=$true;mode=$(if($RunWindow){'native-manual-close-twice'}else{'headless-two-rounds'});fingerprintsMatch=$true
  originalInputsPreserved=$true;firstGenerationRetained=$true;store=$store;work=$work;runs=$runs.ToArray()}
 $result|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $work 'result.json')
 [ordered]@{passed=$true;firstGeneration=$runs[0].persistence.savedGeneration
  secondLoaded=$runs[1].persistence.loadedGeneration;secondSaved=$runs[1].persistence.savedGeneration;work=$work}|ConvertTo-Json
} catch {
 [ordered]@{passed=$false;error=$_.Exception.Message;work=$work}|ConvertTo-Json|
  Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
} finally {if($session){Close-PlayerStateSession $session}}
