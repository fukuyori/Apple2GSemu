#requires -Version 7.0
<#
.SYNOPSIS
Prepare and accept Finder/Teach file operations using private media generations.
.DESCRIPTION
Prepare is the default and never opens a window. CopyTeach, SaveText and ReadBack
also compile only unless RunWindow is explicit. Guest files are changed only by
the user in Finder/Teach. ReadBack acceptance includes the user's reading the
opened document before closing the window; the host scanner verifies its bytes.
Inputs, complete backups and private executable sources are fingerprinted.
.PARAMETER Context
The context.json printed by Prepare. Later stages use its fixed private inputs.
.PARAMETER GuardManifest
Optional JSON array of objects with Path and Sha256 (and optional Length).
Relative guard paths are resolved relative to this manifest.
#>
[CmdletBinding()]
param(
 [ValidateSet('Prepare','CopyTeach','SaveText','ReadBack')][string]$Stage='Prepare',
 [string]$Context='', [switch]$RunWindow,
 [string]$StorageImage='', [string]$ToolsImage='', [string]$TargetImage='',
 [string]$Pram='', [string]$Rom='roms/ROM', [string]$McuRom='roms/341s0345.bin',
 [string]$Sigma='', [string]$GuardManifest='')
$ErrorActionPreference='Stop'
$work=$null; $safeWork=$false; $run=$null; $ctx=$null; $plan=$null

function Assert-OF($Condition,[string]$Message) { if(-not$Condition){throw $Message} }
function Get-OFPath([string]$Path,[string]$Base) {
 if(-not[IO.Path]::IsPathRooted($Path)){$Path=Join-Path $Base $Path}
 [IO.Path]::GetFullPath($Path)
}
function Assert-OFNoReparse([string]$Path) {
 $item=Get-Item -LiteralPath $Path -Force
 while($null-ne$item){
  Assert-OF (($item.Attributes-band[IO.FileAttributes]::ReparsePoint)-eq0) "Reparse path refused: $($item.FullName)"
  $item=if($item.PSIsContainer){$item.Parent}else{$item.Directory}
 }
}
function Get-OFFingerprint([string]$Path) {
 $Path=[IO.Path]::GetFullPath($Path); Assert-OFNoReparse $Path
 $f=Get-Item -LiteralPath $Path
 Assert-OF (-not$f.PSIsContainer) "File required: $Path"
 [pscustomobject]@{Path=$Path;Length=[long]$f.Length;Sha256=(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash}
}
function Assert-OFGuards($Records) {
 foreach($record in $Records){
  $now=Get-OFFingerprint $record.Path
  Assert-OF ($now.Sha256-eq$record.Sha256-and$now.Length-eq$record.Length) "Input changed: $($record.Path)"
 }
}
function Write-OFNewBytes([string]$Path,[byte[]]$Bytes) {
 [void][IO.Directory]::CreateDirectory((Split-Path -Parent $Path))
 Assert-OFNoReparse (Split-Path -Parent $Path)
 $stream=[IO.File]::Open($Path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
 try{$stream.Write($Bytes,0,$Bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
}
function Write-OFNewJson([string]$Path,$Value) {
 Write-OFNewBytes $Path ([Text.UTF8Encoding]::new($false).GetBytes(($Value|ConvertTo-Json -Depth 35)))
}
function Set-OFReadOnly([string]$Path){(Get-Item -LiteralPath $Path).IsReadOnly=$true}
function Copy-OFNew([string]$Source,[string]$Destination) {
 $before=Get-OFFingerprint $Source
 [void][IO.Directory]::CreateDirectory((Split-Path -Parent $Destination))
 Assert-OFNoReparse (Split-Path -Parent $Destination)
 $inputFile=[IO.File]::Open($before.Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
 $outputFile=$null
 try{
  $outputFile=[IO.File]::Open($Destination,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
  $inputFile.CopyTo($outputFile);$outputFile.Flush($true)
 }finally{if($outputFile){$outputFile.Dispose()};$inputFile.Dispose()}
 Assert-OFGuards @($before)
 $copy=Get-OFFingerprint $Destination
 Assert-OF ($copy.Length-eq$before.Length-and$copy.Sha256-eq$before.Sha256) "Copy mismatch: $Destination"
 Set-OFReadOnly $Destination
 $copy
}
function Save-OFContext {
 $destination=Join-Path $work 'context.json'
 $temp=Join-Path $work ('context-'+[guid]::NewGuid().ToString('N')+'.tmp')
 Write-OFNewJson $temp $ctx
 if(Test-Path -LiteralPath $destination){Assert-OFNoReparse $destination;[IO.File]::Replace($temp,$destination,[NullString]::Value)}
 else{[IO.File]::Move($temp,$destination)}
}
function Read-OFJson([string]$Path){Get-Content -LiteralPath $Path -Raw|ConvertFrom-Json}
function Get-OFFileProof($Image,[string]$Path) {
 Assert-OF ($Image.PathIndex.ContainsKey($Path)) "Guest file absent: $Path"
 $entry=$Image.PathIndex[$Path]
 Assert-OF (-not$entry.IsDirectory) "Guest regular file required: $Path"
 $data=Read-ProDosFile -Image $Image -Path $Path -Fork Data
 $resource=$null
 if($null-ne$entry.ResourceFork){
  $fork=Read-ProDosFile -Image $Image -Path $Path -Fork Resource
  $resource=[pscustomobject]@{Eof=$fork.Eof;Sha256=$fork.Sha256}
 }
 [pscustomobject]@{Path=$Path;FileType=$data.FileType;AuxType=$data.AuxType;
  Data=[pscustomobject]@{Eof=$data.Eof;Sha256=$data.Sha256};Resource=$resource}
}
function Assert-OFTeach($Proof) {
 Assert-OF ($Proof.FileType-eq179-and$Proof.AuxType-eq56071) 'Teach type/aux mismatch.'
 Assert-OF ($Proof.Data.Eof-eq41628-and$Proof.Data.Sha256-eq'F45DABF7CE345BAC3A6CCCB2356ED1AC0F9B043B36421FD72AC37BBE3C9CE807') 'Teach data fork mismatch.'
 Assert-OF ($null-ne$Proof.Resource-and$Proof.Resource.Eof-eq7333-and$Proof.Resource.Sha256-eq'259BF1AF12982D65881B48D33F9ACC584DA99CBE55E79ACAF88B601C0B087924') 'Teach resource fork mismatch.'
}
function Assert-OFProofEqual($A,$B) {
 Assert-OF ($A.FileType-eq$B.FileType-and$A.AuxType-eq$B.AuxType-and$A.Data.Eof-eq$B.Data.Eof-and$A.Data.Sha256-eq$B.Data.Sha256) 'Document metadata/data changed on reopening.'
 Assert-OF (($null-eq$A.Resource)-eq($null-eq$B.Resource)) 'Document resource presence changed.'
 if($null-ne$A.Resource){Assert-OF ($A.Resource.Eof-eq$B.Resource.Eof-and$A.Resource.Sha256-eq$B.Resource.Sha256) 'Document resource fork changed.'}
}
function Get-OFSelection($Arguments) {
 $identity=Get-PlayerStateIdentity -RomPath $Arguments.Rom -McuPath $Arguments.McuRom -MediaPath $Arguments.StorageImage -PramPath $Arguments.Pram -Floppy35Path $Arguments.Floppy35Image
 $session=$null
 try{$session=Open-PlayerStateSession -StateDirectory $Arguments.StateDirectory -Identity $identity;$session.Current}
 finally{if($session){Close-PlayerStateSession -Session $session}}
}
function Get-OFSelectionGuards($Selection) {
 if($null-ne$Selection){foreach($name in @('Media','Pram','Floppy35','Manifest')){Get-OFFingerprint $Selection.$name}}
}
function Invoke-OFPlayer($Arguments,[bool]$Native) {
 Assert-OFGuards $script:guards
 $argumentsCopy=@{};foreach($key in $Arguments.Keys){$argumentsCopy[$key]=$Arguments[$key]}
 if($Native){$argumentsCopy.RunWindow=$true}else{$argumentsCopy.PrepareOnly=$true}
 $raw=(& $plan.Runner @argumentsCopy|Out-String)
 $result=$raw|ConvertFrom-Json
 Assert-OFGuards $script:guards
 if(-not$Native){
  Assert-OF ($result.mode-eq'prepare-only'-and$result.windowOpened-eq$false-and$result.fingerprintsMatch) 'Prepare-only compilation failed.'
  return $result
 }
 Assert-OF ($result.success-and$result.mode-eq'native-window'-and$result.reason-eq1-and
  $result.error-eq0-and$result.cleanupError-eq0-and$result.secondaryError-eq0-and$result.detachError-eq0-and
  $result.fingerprintsMatch-and$result.snapshotFingerprintsMatch-and$result.persistence.saved) 'Native run did not close and save cleanly.'
 Assert-OF ($result.mouseMotionPolicy-eq'coalesced'-and$result.mouseObservation.coalescingEnabled) 'Native mouse coalescing policy was not active.'
 Assert-OF (Test-Path -LiteralPath (Join-Path $result.work 'window-ready')) 'Window-ready marker absent.'
 Assert-OF ($result.floppy35.saveError-eq0-and$result.floppy35.quiesceError-eq0-and$result.floppy35.rawError-eq0-and$result.floppy35.endError-eq0) 'Floppy lifecycle failed.'
 $processPath=Join-Path $result.work 'controller-process.json'
 Assert-OF (Test-Path -LiteralPath $processPath) 'Child process record absent.'
 $child=Read-OFJson $processPath
 $live=Get-Process -Id $child.pid -ErrorAction SilentlyContinue
 if($live){
  # A reused PID is harmless; an unchanged executable/start time is not.
  try{$sameExe=[IO.Path]::GetFullPath($live.Path)-eq[IO.Path]::GetFullPath($child.executable);$liveStarted=$live.StartTime.ToUniversalTime()}
  catch{throw 'Cannot verify whether the recorded child process has exited.'}
  Assert-OF (-not($sameExe-and$liveStarted-le[DateTimeOffset]::Parse($child.started).UtcDateTime)) 'Owned child is still running.'
 }
 $result
}
function Get-OFArguments($Seed,[string]$Store) {
 @{Sigma=$plan.Sigma;Rom=$plan.Assets.Rom;McuRom=$plan.Assets.McuRom;
  StorageImage=$Seed.Media;Pram=$Seed.Pram;Floppy35Image=$Seed.Floppy35;
  StateDirectory=$Store;MaxSlices=1000000;SliceSize=1000;WaitMilliseconds=0;TimeoutSeconds=900}
}

try {
 if($Stage-eq'Prepare'){
  Assert-OF (-not$Context) 'Prepare takes source paths, not Context.'
  Assert-OF (-not$RunWindow) 'Prepare never opens a window; use CopyTeach -RunWindow after preparation.'
  $repo=Split-Path -Parent $PSScriptRoot
  foreach($required in @('StorageImage','ToolsImage','TargetImage','Pram')){Assert-OF ([bool](Get-Variable $required -ValueOnly)) "Prepare requires -$required."}
  $sources=[ordered]@{}
  foreach($role in @('StorageImage','ToolsImage','TargetImage','Pram','Rom','McuRom')){$sources[$role]=Get-OFPath (Get-Variable $role -ValueOnly) $repo}
  if(-not$Sigma){$Sigma='sigma'}
  $Sigma=(Get-Command $(if($Sigma-match'[\\/]'){Get-OFPath $Sigma $repo}else{$Sigma}) -ErrorAction Stop).Source
  $work=Join-Path $repo ('build/os-file-acceptance-'+[guid]::NewGuid().ToString('N'))
  [void][IO.Directory]::CreateDirectory($work);Assert-OFNoReparse $work;$safeWork=$true
  Write-Host "OS-FILE-WORK $work"
  $guardList=[Collections.Generic.List[object]]::new()
  if($GuardManifest){
   $guardPath=Get-OFPath $GuardManifest $repo;$external=Read-OFJson $guardPath
   $guardList.Add((Get-OFFingerprint $guardPath))
   foreach($record in @($external)){
    Assert-OF ([bool]$record.Path-and$record.Sha256-match'^[a-fA-F0-9]{64}$') 'Invalid guard manifest record.'
    $actual=Get-OFFingerprint (Get-OFPath $record.Path (Split-Path -Parent $guardPath))
    Assert-OF ($actual.Sha256-eq$record.Sha256) "External guard mismatch: $($actual.Path)"
    if($record.PSObject.Properties['Length']){Assert-OF ($actual.Length-eq$record.Length) "External guard length mismatch: $($actual.Path)"}
    $guardList.Add($actual)
   }
  }
  $assets=[ordered]@{}
  foreach($role in $sources.Keys){
   $source=$sources[$role];$guardList.Add((Get-OFFingerprint $source))
   $assetDirectory=Join-Path $work "assets/$role"
   $backup=Copy-OFNew $source (Join-Path $assetDirectory 'backup.bin');$guardList.Add($backup)
   $extension=if($role-in@('StorageImage','ToolsImage','TargetImage')){'.2mg'}else{'.bin'}
   $private=Copy-OFNew $source (Join-Path $assetDirectory ('input'+$extension));$guardList.Add($private)
   $assets[$role]=$private.Path
  }
  $guardList.Add((Get-OFFingerprint $Sigma))
  $snapshot=Join-Path $work 'project'
  $snapshotFiles=@(Get-ChildItem (Join-Path $repo 'src') -Recurse -File -Filter '*.fs'|ForEach-Object FullName)
  $snapshotFiles+=@('run-player.ps1','trace-rom.ps1','player-state.ps1','player-floppy35.ps1','rtc-time.ps1','storage-media.ps1','prodos-read.ps1'|ForEach-Object{Join-Path $repo "scripts/$_"})
  $snapshotFiles+=Join-Path $repo 'tests/rom/diagnostic.fs'
  foreach($file in $snapshotFiles){
   $guardList.Add((Get-OFFingerprint $file))
   $relative=[IO.Path]::GetRelativePath($repo,$file)
   $guardList.Add((Copy-OFNew $file (Join-Path $snapshot $relative)))
  }
  $guardList.Add((Get-OFFingerprint $PSCommandPath))
  $controller=Join-Path $work 'controller.ps1';$guardList.Add((Copy-OFNew $PSCommandPath $controller))
  . (Join-Path $snapshot 'scripts/prodos-read.ps1')
  $hd=Open-ProDosImage -Path $assets.StorageImage
  $tools=Open-ProDosImage -Path $assets.ToolsImage
  $target=Open-ProDosImage -Path $assets.TargetImage
  foreach($image in @($hd,$tools,$target)){Assert-OF ($image.Allocation.Valid-and$image.FingerprintsMatch) 'Baseline image/allocation validation failed.'}
  $teachPath='/'+$tools.Volume.Name+'/TEACH';$hdTeach='/'+$hd.Volume.Name+'/TEACH';$document='/'+$target.Volume.Name+'/LEMON.TEST'
  Assert-OF (-not$hd.PathIndex.ContainsKey($hdTeach)) 'HD already contains TEACH.'
  Assert-OF (-not$target.PathIndex.ContainsKey($document)) 'Target already contains LEMON.TEST.'
  $teach=Get-OFFileProof $tools $teachPath;Assert-OFTeach $teach
  foreach($pair in @(@('hd',$hd),@('tools',$tools),@('target',$target))){
   $manifestPath=Join-Path $work ($pair[0]+'-baseline.json')
   Write-OFNewJson $manifestPath (Get-ProDosManifest -Image $pair[1]);Set-OFReadOnly $manifestPath
   $guardList.Add((Get-OFFingerprint $manifestPath))
  }
  $plan=[pscustomobject]@{SchemaVersion=1;Work=$work;Repo=$repo;Sigma=$Sigma;Assets=$assets;MouseMotionPolicy='coalesced';
   Runner=(Join-Path $snapshot 'scripts/run-player.ps1');Checker=(Join-Path $snapshot 'scripts/prodos-read.ps1');
   StateHelper=(Join-Path $snapshot 'scripts/player-state.ps1');Controller=$controller;
   HdTeachPath=$hdTeach;DocumentPath=$document;Teach=$teach;Text='LEMON3119-SAVE-RESTART';
   TextAcceptedForms=@('ASCII 22 bytes','ASCII 22 bytes followed by one CR');TargetVolume=$target.Volume.Name}
  $planPath=Join-Path $work 'plan.json';Write-OFNewJson $planPath $plan;Set-OFReadOnly $planPath
  $guardList.Add((Get-OFFingerprint $planPath))
  $guards=@($guardList|Sort-Object Path -Unique)
  $ledger=Join-Path $work 'inputguards.json';Write-OFNewJson $ledger $guards;Set-OFReadOnly $ledger
  $ctx=[pscustomobject]@{SchemaVersion=1;Work=$work;Guards=(Get-OFFingerprint $ledger);Prepared=$null;CopyTeach=$null;SaveText=$null;ReadBack=$null;LastFailure=$null}
  Save-OFContext
  $argsForPlayer=Get-OFArguments ([pscustomobject]@{Media=$assets.StorageImage;Pram=$assets.Pram;Floppy35=$assets.ToolsImage}) (Join-Path $work 'copy-store')
  $run=Invoke-OFPlayer $argsForPlayer $false
  $ctx.Prepared=[pscustomobject]@{Accepted=$true;Run=$run;Time=[DateTimeOffset]::Now.ToString('o')};Save-OFContext
  $result=[ordered]@{Success=$true;Stage=$Stage;WindowOpened=$false;ContextPath=(Join-Path $work 'context.json');Controller=$controller;Work=$work;Run=$run}
 }else{
  Assert-OF ([bool]$Context) 'Later stages require -Context.'
  foreach($name in @('StorageImage','ToolsImage','TargetImage','Pram','Sigma','GuardManifest','Rom','McuRom')){Assert-OF (-not$PSBoundParameters.ContainsKey($name)) "Later stages use Context; do not supply -$name."}
  $contextPath=[IO.Path]::GetFullPath($Context);Assert-OFNoReparse $contextPath
  $work=Split-Path -Parent $contextPath
  Assert-OF ((Split-Path -Leaf $contextPath)-eq'context.json'-and(Split-Path -Leaf $work)-match'^os-file-acceptance-[a-f0-9]{32}$'-and(Split-Path -Leaf (Split-Path -Parent $work))-eq'build') 'Context is not an acceptance work directory.'
  $safeWork=$true
  $ctx=Read-OFJson $contextPath
  Assert-OF ($ctx.SchemaVersion-eq1-and$ctx.Work-eq$work-and$ctx.Prepared.Accepted) 'Context preparation incomplete.'
  $ledger=Join-Path $work 'inputguards.json'
  Assert-OF ($ctx.Guards.Path-eq$ledger) 'Guard ledger redirected.'
  Assert-OFGuards @($ctx.Guards);$guards=@(Read-OFJson $ledger);Assert-OFGuards $guards
  $plan=Read-OFJson (Join-Path $work 'plan.json')
  Assert-OF ($plan.Work-eq$work-and$plan.Repo-eq(Split-Path -Parent (Split-Path -Parent $work))) 'Plan directory mismatch.'
  . $plan.Checker
  . $plan.StateHelper
  $seed=$null;$previous=$null;$oldGuards=@()
  if($Stage-eq'CopyTeach'){
   Assert-OF (-not$ctx.CopyTeach.Accepted) 'CopyTeach already accepted; continue with SaveText.'
   $seed=[pscustomobject]@{Media=$plan.Assets.StorageImage;Pram=$plan.Assets.Pram;Floppy35=$plan.Assets.ToolsImage}
   $store=Join-Path $work 'copy-store'
   Write-Host "FinderでTools2のTEACHをハードディスクのルートへコピーし、完了後にウィンドウを閉じてください。"
  }else{
   Assert-OF ($ctx.CopyTeach.Accepted) 'CopyTeach acceptance is required.'
   Assert-OFGuards $ctx.CopyTeach.GenerationGuards
   Assert-OFGuards $ctx.CopyTeach.EvidenceGuards
   $expectedSeed=[pscustomobject]@{Media=$ctx.CopyTeach.Selection.Media;Pram=$ctx.CopyTeach.Selection.Pram;Floppy35=$plan.Assets.TargetImage}
   $seedPath=Join-Path $work 'doc-seed.json'
   if(-not(Test-Path -LiteralPath $seedPath)){
    Assert-OF ($Stage-eq'SaveText') 'ReadBack requires an existing document seed.'
    Write-OFNewJson $seedPath $expectedSeed;Set-OFReadOnly $seedPath
    $ctx|Add-Member -Force -NotePropertyName DocSeedGuard -NotePropertyValue (Get-OFFingerprint $seedPath);Save-OFContext
   }
   Assert-OF ($ctx.DocSeedGuard.Path-eq$seedPath) 'Document seed redirected.'
   Assert-OFGuards @($ctx.DocSeedGuard);$seed=Read-OFJson $seedPath
   Assert-OF ($seed.Media-eq$expectedSeed.Media-and$seed.Pram-eq$expectedSeed.Pram-and$seed.Floppy35-eq$expectedSeed.Floppy35) 'Document seed differs from CopyTeach generation.'
   $store=Join-Path $work 'doc-store'
   if($Stage-eq'SaveText'){
    Assert-OF (-not$ctx.SaveText.Accepted) 'SaveText already accepted; continue with ReadBack.'
    Write-Host "ハードディスクのTeachで新規文書に $($plan.Text) を入力し、Fileメニューの「Save Copy as...」でText Onlyを選び、$($plan.DocumentPath) へ保存してからウィンドウを閉じてください。"
   }else{
    Assert-OF ($ctx.SaveText.Accepted) 'SaveText acceptance is required.'
    Assert-OF (-not$ctx.ReadBack.Accepted) 'ReadBack already accepted.'
    Assert-OFGuards $ctx.SaveText.GenerationGuards
    Assert-OFGuards $ctx.SaveText.EvidenceGuards
    Write-Host "Teachで $($plan.DocumentPath) を開き、$($plan.Text) と読めることを確認してからウィンドウを閉じてください。閉じる操作を画面確認の受け入れとして記録します。"
   }
  }
  $argsForPlayer=Get-OFArguments $seed $store
  $previous=Get-OFSelection $argsForPlayer;$oldGuards=@(Get-OFSelectionGuards $previous)
  if($Stage-eq'ReadBack'){Assert-OF ($null-ne$previous-and$previous.Generation-eq$ctx.SaveText.Selection.Generation) 'ReadBack must load exactly the accepted document generation.'}
  if(-not$RunWindow){
   $run=Invoke-OFPlayer $argsForPlayer $false
   Assert-OFGuards $oldGuards
   $result=[ordered]@{Success=$true;Stage=$Stage;Accepted=$false;WindowOpened=$false;ContextPath=$contextPath;Run=$run;CurrentGeneration=$(if($previous){$previous.Generation}else{$null})}
  }else{
   $run=Invoke-OFPlayer $argsForPlayer $true
   Assert-OFGuards $oldGuards
   if($Stage-ne'CopyTeach'){Assert-OFGuards $ctx.CopyTeach.GenerationGuards}
   if($Stage-eq'ReadBack'){Assert-OFGuards $ctx.SaveText.GenerationGuards}
   $selection=Get-OFSelection $argsForPlayer
   Assert-OF ($null-ne$selection-and$selection.Generation-eq$run.persistence.savedGeneration) 'Published generation does not match current pointer.'
   $previousId=if($previous){$previous.Generation}else{$null}
   Assert-OF ($run.persistence.loadedGeneration-eq$previousId-and$selection.PreviousGeneration-eq$previousId) 'Generation lineage mismatch.'
   if($previous){Assert-OF ($selection.Generation-ne$previous.Generation) 'Generation was not advanced.'}
   $loadedSeed=if($previous){$previous}else{$seed}
   $diagnostic=Read-OFJson $run.report
   Assert-OF ([bool]$diagnostic.frame.png) 'Final frame evidence absent.'
   $frame=Get-OFFingerprint $diagnostic.frame.png
   $evidenceGuards=@((Get-OFFingerprint $run.report),$frame,(Get-OFFingerprint (Join-Path $run.work 'controller-process.json')))
   $seedMedia=Get-OFFingerprint $loadedSeed.Media
   $seedPram=Get-OFFingerprint $loadedSeed.Pram
   $seedFloppy=Get-OFFingerprint $loadedSeed.Floppy35
   Assert-OF ($diagnostic.storage.media.SourceSha256-eq$seedMedia.Sha256-and$diagnostic.rtc.pramSha256-eq$seedPram.Sha256-and$run.floppy35.input.SourceSha256-eq$seedFloppy.Sha256) 'Loaded media/PRAM/floppy fingerprints do not match the selected generation.'
   $proof=$null
   if($Stage-eq'CopyTeach'){
    $image=Open-ProDosImage -Path $selection.Media
    Assert-OF ($image.Allocation.Valid) 'Copied HD allocation invalid.'
    $proof=Get-OFFileProof $image $plan.HdTeachPath;Assert-OFTeach $proof
   }else{
    $image=Open-ProDosImage -Path $selection.Floppy35
    Assert-OF ($image.Allocation.Valid) 'Saved floppy allocation invalid.'
    $proof=Get-OFFileProof $image $plan.DocumentPath
    Assert-OF ($proof.FileType-eq4-and$proof.AuxType-eq0) 'Document must be TXT with auxiliary type zero.'
    $data=Read-ProDosFile -Image $image -Path $plan.DocumentPath -Fork Data
    $text=[Text.Encoding]::ASCII.GetBytes($plan.Text)
    $actual=[Convert]::ToHexString($data.Bytes);$expected=[Convert]::ToHexString($text)
    Assert-OF ($actual-eq$expected-or$actual-eq($expected+'0D')) 'Document bytes are neither the fixed text nor that text plus one CR.'
    if($Stage-eq'ReadBack'){
     Assert-OFProofEqual $ctx.SaveText.Proof $proof
     Assert-OF ($run.persistence.loadedGeneration-eq$ctx.SaveText.Selection.Generation) 'Accepted document generation was not loaded.'
    }
   }
   Assert-OFGuards $guards
   Assert-OFGuards $oldGuards
   $acceptance=[pscustomobject]@{Accepted=$true;Time=[DateTimeOffset]::Now.ToString('o');Run=$run;Selection=$selection;Proof=$proof;
    GenerationGuards=@(Get-OFSelectionGuards $selection);EvidenceGuards=$evidenceGuards;FramePath=$frame.Path;FrameSha256=$frame.Sha256;
    ManualAcceptance=$(if($Stage-eq'ReadBack'){'User read opened document, then closed native window; host scanner does not inspect visible text.'}else{'User performed requested guest operation, then closed native window.'})}
   $ctx.$Stage=$acceptance;$ctx.LastFailure=$null;Save-OFContext
   $result=[ordered]@{Success=$true;Stage=$Stage;Accepted=$true;WindowOpened=$true;ContextPath=$contextPath;Run=$run;Selection=$selection;Proof=$proof;FramePath=$frame.Path;FrameSha256=$frame.Sha256}
  }
 }
 $resultPath=Join-Path $work ($Stage.ToLowerInvariant()+'-success-'+[guid]::NewGuid().ToString('N')+'.json')
 Write-OFNewJson $resultPath $result
 Set-OFReadOnly $resultPath
 $result|ConvertTo-Json -Depth 25
}catch{
 $message=$_.Exception.Message
 if($safeWork-and$work-and(Test-Path -LiteralPath $work)){
  $guardFailures=[Collections.Generic.List[string]]::new()
  foreach($records in @($guards,$oldGuards)){
   if($records){try{Assert-OFGuards $records}catch{$guardFailures.Add($_.Exception.Message)}}
  }
  $failure=[ordered]@{Success=$false;Stage=$Stage;Accepted=$false;Error=$message;GuardFailures=@($guardFailures);Run=$run;Work=$work;Time=[DateTimeOffset]::Now.ToString('o')}
  $failurePath=Join-Path $work ($Stage.ToLowerInvariant()+'-failure-'+[guid]::NewGuid().ToString('N')+'.json')
  try{Write-OFNewJson $failurePath $failure}catch{}
  if($ctx){try{$ctx.LastFailure=$failurePath;Save-OFContext}catch{}}
  Write-Host "OS-FILE-FAILURE $failurePath"
 }
 throw
}
