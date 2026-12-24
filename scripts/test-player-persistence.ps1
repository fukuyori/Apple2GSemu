#requires -Version 7.0

<#
.SYNOPSIS
Check automatic player persistence through isolated, headless real-ROM runs.
.DESCRIPTION
Uses private copies only. It deliberately modifies saved test copies to verify
loading, checks a timed-out run cannot publish, and never opens a window.
#>
[CmdletBinding()]
param([string]$Sigma='', [string]$Rom='roms/ROM',[string]$McuRom='roms/341s0345.bin',
 [string]$StorageImage='disks/System Software 6.0.1 Harddisk (1989)(Apple).zip',
 [string]$Pram='build/pram-probe-3635/PRAM-ROM01-tool-verified-20261223.bin')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'player-state.ps1')
foreach($name in @('Rom','McuRom','StorageImage','Pram')){
 $value=Get-Variable -Name $name -ValueOnly
 if(-not[IO.Path]::IsPathRooted($value)){Set-Variable -Name $name -Value (Join-Path $root $value)}
}
if(-not$Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$Sigma=(Get-Command $Sigma -ErrorAction Stop).Source
$work=Join-Path $root ('build/player-persistence-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$store=Join-Path $work 'store'
$tracked=@($Rom,$McuRom,$StorageImage,$Pram,$Sigma,$PSCommandPath,
 (Join-Path $PSScriptRoot 'run-player.ps1'),(Join-Path $PSScriptRoot 'player-state.ps1'))
$tracked+=@((Join-Path $PSScriptRoot 'trace-rom.ps1'),(Join-Path $PSScriptRoot 'rtc-time.ps1'),
 (Join-Path $PSScriptRoot 'storage-media.ps1'),(Join-Path $root 'tests/rom/diagnostic.fs'))
$tracked+=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs'|ForEach-Object FullName)
function Get-PersistenceTestHashes {
 @($tracked|Sort-Object -Unique|ForEach-Object {
  [ordered]@{path=$_;hash=(Get-FileHash -LiteralPath $_).Hash}
 })
}
function Get-TestStoreHashes {
 @(Get-ChildItem -LiteralPath $store -Recurse -File|Sort-Object FullName|ForEach-Object {
  [ordered]@{path=[IO.Path]::GetRelativePath($store,$_.FullName);hash=(Get-FileHash -LiteralPath $_.FullName).Hash}
 })
}
$before=@(Get-PersistenceTestHashes);$checks=0;$runs=[Collections.Generic.List[object]]::new()
function Assert-Persistence([bool]$Condition,[string]$Message){
 if(-not$Condition){throw $Message}
 $script:checks++
}
function Invoke-TestPlayer([hashtable]$Extra=@{}){
 $arguments=@{Headless=$true;Sigma=$Sigma;Rom=$Rom;McuRom=$McuRom;StorageImage=$StorageImage;Pram=$Pram
  StateDirectory=$store;MaxSlices=1;SliceSize=1;WaitMilliseconds=0;TimeoutSeconds=30;RtcSeconds=[uint32]3880865506}
 foreach($key in $Extra.Keys){$arguments[$key]=$Extra[$key]}
 $text=(& (Join-Path $PSScriptRoot 'run-player.ps1') @arguments|Out-String)
 return ($text|ConvertFrom-Json)
}
$session=$null
try {
 $first=Invoke-TestPlayer
 $runs.Add($first)
 Assert-Persistence ($first.success-and$first.persistence.saved-and-not$first.persistence.loadedGeneration) 'First run did not create a fresh generation.'
 $identity=Get-PlayerStateIdentity -RomPath $Rom -McuPath $McuRom -MediaPath $StorageImage -PramPath $Pram
 $session=Open-PlayerStateSession -StateDirectory $store -Identity $identity
 $a=$session.Current
 Assert-Persistence ($a.Generation-eq$first.persistence.savedGeneration) 'First committed generation differs.'
 $aMediaHash=$a.MediaSha256;$aPramHash=$a.PramSha256
 # Modify copies of a test generation, never the source media or seed PRAM.
 $changedMedia=Join-Path $work 'changed-test-media.2mg';$changedPram=Join-Path $work 'changed-test-pram.bin'
 [IO.File]::Copy($a.Media,$changedMedia);[IO.File]::Copy($a.Pram,$changedPram)
 $stream=[IO.File]::Open($changedMedia,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
 try {
  $header=[byte[]]::new(64)
  if($stream.Read($header,0,64)-ne64){throw 'Test media header is incomplete.'}
  $dataOffset=[BitConverter]::ToUInt32($header,24);$dataLength=[BitConverter]::ToUInt32($header,28)
  $position=[long]$dataOffset+$dataLength-1
  if($dataLength-lt512-or$position-lt64-or$position-ge$stream.Length){throw 'Test media data range is invalid.'}
  [void]$stream.Seek($position,[IO.SeekOrigin]::Begin);$old=$stream.ReadByte()
  [void]$stream.Seek($position,[IO.SeekOrigin]::Begin);$stream.WriteByte([byte]($old-bxor90));$stream.Flush($true)
 } finally {$stream.Dispose()}
 $pramBytes=[IO.File]::ReadAllBytes($changedPram);$pramBytes[255]=$pramBytes[255]-bxor165
 [IO.File]::WriteAllBytes($changedPram,$pramBytes)
 $b=Publish-PlayerState -Session $session -Media $changedMedia -Pram $changedPram
 Assert-Persistence ($b.PreviousGeneration-eq$a.Generation) 'Previous generation was not retained.'
 Assert-Persistence ((Get-FileHash -LiteralPath $a.Media).Hash-eq$aMediaHash) 'Old media generation changed.'
 Assert-Persistence ((Get-FileHash -LiteralPath $a.Pram).Hash-eq$aPramHash) 'Old PRAM generation changed.'
 Close-PlayerStateSession $session;$session=$null
 $second=Invoke-TestPlayer
 $runs.Add($second)
 Assert-Persistence ($second.success-and$second.persistence.loadedGeneration-eq$b.Generation-and$second.persistence.saved) 'Next run did not load and save the selected generation.'
 $secondReport=Get-Content -LiteralPath $second.report -Raw|ConvertFrom-Json
 Assert-Persistence ($secondReport.rtc.pramSha256-eq$b.PramSha256) 'Player did not load changed saved PRAM.'
 Assert-Persistence ($secondReport.storage.media.SourceSha256-eq$b.MediaSha256) 'Player did not load changed saved media.'
 Assert-Persistence ($secondReport.rtc.transferCount-eq0-and$secondReport.storage.state.writes-eq0) 'The one-step load check unexpectedly changed guest settings or media.'
 $session=Open-PlayerStateSession -StateDirectory $store -Identity $identity
 $c=$session.Current
 Assert-Persistence ($c.Generation-eq$second.persistence.savedGeneration-and$c.PreviousGeneration-eq$b.Generation) 'Second run did not publish a new generation.'
 Assert-Persistence ($c.MediaSha256-eq$b.MediaSha256-and$c.PramSha256-eq$b.PramSha256) 'Changed test payloads were not retained after restart.'
 $pointer=Join-Path $session.Directory 'current.json';$pointerHash=(Get-FileHash -LiteralPath $pointer).Hash
 Close-PlayerStateSession $session;$session=$null
 $storeBefore=Get-TestStoreHashes|ConvertTo-Json -Compress
 $independent=Invoke-TestPlayer @{NoPersistence=$true}
 $runs.Add($independent)
 Assert-Persistence ($independent.success-and-not$independent.persistence.enabled-and-not$independent.persistence.saved) 'NoPersistence unexpectedly used the store.'
 Assert-Persistence (($storeBefore)-eq(Get-TestStoreHashes|ConvertTo-Json -Compress)) 'NoPersistence changed the store.'
 $preparePath=Join-Path $work 'prepare-must-not-create'
 $prepared=Invoke-TestPlayer @{Headless=$false;PrepareOnly=$true;StateDirectory=$preparePath}
 Assert-Persistence ($prepared.mode-eq'prepare-only'-and-not(Test-Path -LiteralPath $preparePath)) 'PrepareOnly wrote its persistent store.'
 $timedOut=$false
 try {$null=Invoke-TestPlayer @{MaxSlices=1000000;SliceSize=1000;TimeoutSeconds=1}}catch{$timedOut=$true}
 Assert-Persistence $timedOut 'Timeout test did not time out.'
 Assert-Persistence ((Get-FileHash -LiteralPath $pointer).Hash-eq$pointerHash) 'Timed-out run changed the current pointer.'
 $session=Open-PlayerStateSession -StateDirectory $store -Identity $identity
 Assert-Persistence ($session.Current.Generation-eq$c.Generation) 'Store lock was not released or the previous generation was lost after timeout.'
 Close-PlayerStateSession $session;$session=$null
 # Corrupt a private payload, ensure startup fails rather than silently resetting.
 $backup=[IO.File]::ReadAllBytes($c.Pram)
 try {
  $damaged=[byte[]]$backup.Clone();$damaged[0]=$damaged[0]-bxor1
  [IO.File]::WriteAllBytes($c.Pram,$damaged)
  $rejected=$false
  try {$null=Invoke-TestPlayer}catch{$rejected=$true}
  Assert-Persistence $rejected 'Corrupt saved PRAM was accepted.'
  Assert-Persistence ((Get-FileHash -LiteralPath $pointer).Hash-eq$pointerHash) 'Corruption caused the current pointer to be overwritten.'
 } finally {[IO.File]::WriteAllBytes($c.Pram,$backup)}
 $session=Open-PlayerStateSession -StateDirectory $store -Identity $identity
 Assert-Persistence ($session.Current.Generation-eq$c.Generation) 'Restoring the private test backup did not recover the original generation.'
 Close-PlayerStateSession $session;$session=$null
 $after=@(Get-PersistenceTestHashes)
 Assert-Persistence (($before|ConvertTo-Json -Compress)-eq($after|ConvertTo-Json -Compress)) 'Original assets or runtime/test inputs changed.'
 $result=[ordered]@{passed=$true;checks=$checks;originalsUnchanged=$true;fingerprintsMatch=$true
  store=$store;work=$work;firstGeneration=$a.Generation;changedGeneration=$b.Generation;restartedGeneration=$c.Generation
  timeoutPreservedGeneration=$true;corruptStateRejected=$true;runs=$runs.ToArray();sourceHashes=$before}
 $result|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $work 'result.json')
 [ordered]@{passed=$true;checks=$checks;originalsUnchanged=$true;fingerprintsMatch=$true;work=$work;result='PLAYER-PERSISTENCE-PASS'}|ConvertTo-Json
} catch {
 [ordered]@{passed=$false;error=$_.Exception.Message;work=$work}|ConvertTo-Json|
  Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
} finally {if($session){Close-PlayerStateSession $session}}
