#requires -Version 7.0
<#
.SYNOPSIS
SmartPort・PRAM・optional 3.5インチ媒体の同一世代保存とschema1互換を検査する。
#>
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path -Parent $PSScriptRoot
$helper=Join-Path $PSScriptRoot 'player-state.ps1'
$work=Join-Path $root ('build/player-state-floppy35-'+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$checks=0;$stage='preparation';$sessions=[Collections.Generic.List[object]]::new()
$observations=[Collections.Generic.List[object]]::new();$watch=[Diagnostics.Stopwatch]::StartNew()
function Assert-PF([bool]$Condition,[string]$Message){
 if(-not$Condition){throw "$script:stage : $Message"};$script:checks++
}
function Reject-PF([scriptblock]$Action,[string]$Message){
 $rejected=$false;$detail=''
 try{&$Action|Out-Null}catch{$rejected=$true;$detail=$_.Exception.Message}
 Assert-PF $rejected $Message
 $script:observations.Add([ordered]@{stage=$script:stage;rejected=$rejected;detail=$detail})
}
function Get-PFHash([string]$Path){(Get-FileHash -LiteralPath $Path).Hash}
function Get-PFFingerprints([string[]]$Paths){
 @($Paths|Sort-Object|ForEach-Object {[ordered]@{path=[IO.Path]::GetFullPath($_);length=(Get-Item -LiteralPath $_).Length;sha256=(Get-PFHash $_)}})
}
function Write-PFJson([string]$Path,$Value){[IO.File]::WriteAllText($Path,($Value|ConvertTo-Json -Depth 12),[Text.UTF8Encoding]::new($false))}
function New-PFMedia([string]$Path,[int]$Blocks,[int]$Seed){
 $bytes=[byte[]]::new(64+$Blocks*512)
 [Text.Encoding]::ASCII.GetBytes('2IMGTST1').CopyTo($bytes,0)
 [BitConverter]::GetBytes([uint16]64).CopyTo($bytes,8)
 [BitConverter]::GetBytes([uint16]1).CopyTo($bytes,10)
 [BitConverter]::GetBytes([uint32]1).CopyTo($bytes,12)
 [BitConverter]::GetBytes([uint32]$Blocks).CopyTo($bytes,20)
 [BitConverter]::GetBytes([uint32]64).CopyTo($bytes,24)
 [BitConverter]::GetBytes([uint32]($Blocks*512)).CopyTo($bytes,28)
 for($i=64;$i-lt$bytes.Length;$i++){$bytes[$i]=[byte](($i*7+$Seed)-band255)}
 [IO.File]::WriteAllBytes($Path,$bytes)
}
function New-PFPram([string]$Path,[int]$Seed){
 $bytes=[byte[]]::new(256);for($i=0;$i-lt256;$i++){$bytes[$i]=[byte](($i*11+$Seed)-band255)}
 [IO.File]::WriteAllBytes($Path,$bytes)
}
function Get-PFExpectedKey($Sources,[bool]$WithFloppy){
 # Fixed pre-extension canonical order is the schema1 compatibility oracle.
 $roles=@('Rom','McuRom','Media','Pram');if($WithFloppy){$roles+='Floppy35'}
 $canonical=[ordered]@{}
 foreach($role in $roles){
  $source=$Sources.PSObject.Properties[$role].Value
  $path=[IO.Path]::GetFullPath($source.Path);if($IsWindows){$path=$path.ToUpperInvariant()}
  $canonical[$role]=[ordered]@{Path=$path;Length=[long]$source.Length;Sha256=$source.Sha256.ToUpperInvariant()}
 }
 $bytes=[Text.UTF8Encoding]::new($false).GetBytes(($canonical|ConvertTo-Json -Depth 5 -Compress))
 [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
}
function Open-PF([string]$Name,$Identity){
 $opened=Open-PlayerStateSession -StateDirectory (Join-Path $script:work $Name) -Identity $Identity
 $script:sessions.Add($opened);$opened
}
function New-PFDamagedCase([string]$Name){
 $opened=Open-PF $Name $script:withFloppy
 $a=Publish-PlayerState -Session $opened -Media $script:mediaA -Pram $script:pramA -Floppy35 $script:floppyA
 $b=Publish-PlayerState -Session $opened -Media $script:mediaB -Pram $script:pramB -Floppy35 $script:floppyB
 $case=[pscustomobject]@{Root=(Join-Path $script:work $Name);Session=$opened;A=$a;B=$b;Pointer=(Join-Path $opened.Directory 'current.json')}
 Close-PlayerStateSession -Session $opened;$case
}
$rom=Join-Path $work 'seed-rom.bin';$mcu=Join-Path $work 'seed-mcu.bin'
$seedMedia=Join-Path $work 'seed-smartport.2mg';$seedPram=Join-Path $work 'seed-pram.bin'
$seedFloppy=Join-Path $work 'seed-floppy35.2mg';$seedZip=Join-Path $work 'seed-floppy35.zip'
[IO.File]::WriteAllBytes($rom,[byte[]]::new(131072));[IO.File]::WriteAllBytes($mcu,[byte[]]::new(3072))
New-PFMedia $seedMedia 3 5;New-PFPram $seedPram 7;New-PFMedia $seedFloppy 1600 11
$zip=[IO.Compression.ZipFile]::Open($seedZip,[IO.Compression.ZipArchiveMode]::Create)
try{
 $entry=$zip.CreateEntry('synthetic-floppy35.2mg');$stream=$entry.Open();$bytes=[IO.File]::ReadAllBytes($seedFloppy)
 try{$stream.Write($bytes,0,$bytes.Length)}finally{$stream.Dispose()}
}finally{$zip.Dispose()}
$seedPaths=@($rom,$mcu,$seedMedia,$seedPram,$seedFloppy,$seedZip)
foreach($path in $seedPaths){[IO.File]::SetAttributes($path,[IO.FileAttributes]::ReadOnly)}
$seedBefore=@(Get-PFFingerprints $seedPaths);Write-PFJson (Join-Path $work 'seeds-before.json') $seedBefore
$tools=@($helper,$PSCommandPath);$toolsBefore=@(Get-PFFingerprints $tools)
Write-PFJson (Join-Path $work 'tools-before.json') $toolsBefore
$mediaA=Join-Path $work 'smartport-A.2mg';$mediaB=Join-Path $work 'smartport-B.2mg'
$pramA=Join-Path $work 'pram-A.bin';$pramB=Join-Path $work 'pram-B.bin'
$floppyA=Join-Path $work 'floppy35-A.2mg';$floppyB=Join-Path $work 'floppy35-B.2mg'
New-PFMedia $mediaA 3 17;New-PFMedia $mediaB 3 23;New-PFPram $pramA 31;New-PFPram $pramB 43
New-PFMedia $floppyA 1600 59;New-PFMedia $floppyB 1600 71
try{
 . $helper
 $stage='legacy key, schema and return shape'
 $legacy=Get-PlayerStateIdentity -RomPath $rom -McuPath $mcu -MediaPath $seedMedia -PramPath $seedPram
 Assert-PF ($legacy.Key-ceq(Get-PFExpectedKey $legacy.Sources $false)) 'Schema1 key differs from the fixed original four-role algorithm.'
 Assert-PF ($null-eq$legacy.Sources.PSObject.Properties['Floppy35']) 'Legacy identity acquired an optional source.'
 $legacySession=Open-PF 'legacy' $legacy
 $old=Publish-PlayerState -Session $legacySession -Media $mediaA -Pram $pramA
 $oldPointer=Join-Path $legacySession.Directory 'current.json'
 $oldManifest=Get-Content -LiteralPath $old.Manifest -Raw|ConvertFrom-Json
 Assert-PF ($oldManifest.SchemaVersion-eq1-and(Get-Content -LiteralPath $oldPointer -Raw|ConvertFrom-Json).SchemaVersion-eq1) 'Legacy pointer or manifest is not schema1.'
 Assert-PF ($null-eq$old.PSObject.Properties['Floppy35']-and$null-eq$old.PSObject.Properties['Floppy35Sha256']) 'Legacy selection return shape changed.'
 Assert-PF ($null-eq$oldManifest.PSObject.Properties['Floppy35']) 'Legacy manifest acquired an optional payload.'
 $oldPointerHash=Get-PFHash $oldPointer
 Reject-PF {Publish-PlayerState -Session $legacySession -Media $mediaB -Pram $pramB -Floppy35 $floppyB} 'Legacy identity accepted an undeclared floppy payload.'
 Assert-PF ((Get-PFHash $oldPointer)-eq$oldPointerHash) 'Rejected legacy save changed the pointer.'
 Close-PlayerStateSession -Session $legacySession
 $legacySession=Open-PF 'legacy' $legacy
 Assert-PF ((Read-PlayerState -Session $legacySession).Generation-eq$old.Generation) 'Schema1 generation cannot be reopened.'
 Close-PlayerStateSession -Session $legacySession

 $stage='optional source key, ZIP source and three-asset roundtrip'
 $withFloppy=Get-PlayerStateIdentity -RomPath $rom -McuPath $mcu -MediaPath $seedMedia -PramPath $seedPram -Floppy35Path $seedZip
 Assert-PF ($withFloppy.Key-ceq(Get-PFExpectedKey $withFloppy.Sources $true)) 'Schema2 key does not contain the optional role/path/length/hash.'
 Assert-PF ($withFloppy.Key-ne$legacy.Key-and$withFloppy.Sources.Floppy35.Sha256-eq(Get-PFHash $seedZip)) 'Optional ZIP identity was dropped or did not separate the store.'
 $same=Get-PlayerStateIdentity -RomPath $rom -McuPath $mcu -MediaPath $seedMedia -PramPath $seedPram -Floppy35Path $seedZip
 Assert-PF ($same.Key-eq$withFloppy.Key) 'Optional identity key is not stable for identical inputs.'
 $session=Open-PF 'roundtrip' $withFloppy
 Assert-PF ($null-eq(Read-PlayerState -Session $session)) 'New optional store did not start empty.'
 $a=Publish-PlayerState -Session $session -Media $mediaA -Pram $pramA -Floppy35 $floppyA
 $pointerPath=Join-Path $session.Directory 'current.json'
 $manifest=Get-Content -LiteralPath $a.Manifest -Raw|ConvertFrom-Json
 Assert-PF ($manifest.SchemaVersion-eq2-and(Get-Content -LiteralPath $pointerPath -Raw|ConvertFrom-Json).SchemaVersion-eq2) 'Optional generation is not schema2.'
 Assert-PF ($manifest.Floppy35.FileName-ceq'floppy35.2mg'-and$manifest.Floppy35.Length-eq819264) 'Optional payload metadata mismatch.'
 Assert-PF ($a.Floppy35Sha256-eq(Get-PFHash $floppyA)-and(Get-PFHash $a.Floppy35)-eq$a.Floppy35Sha256) 'Saved floppy bytes or returned hash mismatch.'
 Assert-PF ((Split-Path -Parent $a.Media)-eq$a.Directory-and(Split-Path -Parent $a.Pram)-eq$a.Directory-and(Split-Path -Parent $a.Floppy35)-eq$a.Directory) 'The three payloads were not saved into the same generation.'
 $aHashes=@(Get-PFFingerprints @($a.Media,$a.Pram,$a.Floppy35,$a.Manifest))
 $b=Publish-PlayerState -Session $session -Media $mediaB -Pram $pramB -Floppy35 $floppyB
 Assert-PF ($b.PreviousGeneration-eq$a.Generation-and$session.Current.Floppy35-eq$b.Floppy35) 'Session did not advance all three assets together.'
 Close-PlayerStateSession -Session $session
 $session=Open-PF 'roundtrip' $withFloppy;$restored=Read-PlayerState -Session $session
 Assert-PF ($restored.Generation-eq$b.Generation-and$restored.MediaSha256-eq(Get-PFHash $mediaB)-and$restored.PramSha256-eq(Get-PFHash $pramB)-and$restored.Floppy35Sha256-eq(Get-PFHash $floppyB)) 'Reopen did not restore all three saved assets.'
 Assert-PF (($aHashes|ConvertTo-Json -Compress)-ceq(@(Get-PFFingerprints @($a.Media,$a.Pram,$a.Floppy35,$a.Manifest))|ConvertTo-Json -Compress)) 'Generation A changed while publishing B.'
 $pointerBefore=Get-PFHash $pointerPath
 Reject-PF {Publish-PlayerState -Session $session -Media $mediaA -Pram $pramA} 'Declared optional payload was allowed to be omitted.'
 Reject-PF {Publish-PlayerState -Session $session -Media $mediaA -Pram $pramA -Floppy35 $mediaA} 'A small SmartPort image was accepted as an 800KB floppy.'
 Assert-PF ((Get-PFHash $pointerPath)-eq$pointerBefore) 'Invalid optional input changed the old generation pointer.'

 $stage='interruption and post-copy optional payload/source verification'
 $script:callbackSawAllThree=$false
 Reject-PF {Publish-PlayerState -Session $session -Media $mediaA -Pram $pramA -Floppy35 $floppyA -BeforePublish {param($candidate)
  $script:callbackSawAllThree=[IO.File]::Exists($candidate.Media)-and[IO.File]::Exists($candidate.Pram)-and[IO.File]::Exists($candidate.Floppy35)
  throw 'Injected interruption with all three candidate files present.'
 }} 'Injected interruption committed a generation.'
 Assert-PF $callbackSawAllThree 'BeforePublish was not reached with all three staged payloads.'
 Assert-PF ((Get-PFHash $pointerPath)-eq$pointerBefore) 'Interrupted save changed the pointer.'
 Reject-PF {Publish-PlayerState -Session $session -Media $mediaA -Pram $pramA -Floppy35 $floppyA -BeforePublish {param($candidate)
  $damaged=[IO.File]::ReadAllBytes($candidate.Floppy35);$damaged[100]=$damaged[100] -bxor 255;[IO.File]::WriteAllBytes($candidate.Floppy35,$damaged)
 }} 'Post-copy floppy corruption was committed.'
 Assert-PF ((Get-PFHash $pointerPath)-eq$pointerBefore) 'Corrupt candidate changed the pointer.'
 $mutableFloppy=Join-Path $work 'mutable-save-source.2mg';[IO.File]::Copy($floppyA,$mutableFloppy,$false)
 Reject-PF {Publish-PlayerState -Session $session -Media $mediaA -Pram $pramA -Floppy35 $mutableFloppy -BeforePublish {param($candidate)
  $damaged=[IO.File]::ReadAllBytes($mutableFloppy);$damaged[100]=$damaged[100] -bxor 255;[IO.File]::WriteAllBytes($mutableFloppy,$damaged)
 }} 'Post-copy floppy save-source change was committed.'
 Assert-PF ((Get-PFHash $pointerPath)-eq$pointerBefore) 'Changed floppy source replaced the pointer.'

 $stage='three-asset pointer compare and swap'
 $externalText=[IO.File]::ReadAllText($pointerPath)+[Environment]::NewLine
 Reject-PF {Publish-PlayerState -Session $session -Media $mediaA -Pram $pramA -Floppy35 $floppyA -BeforePublish {param($candidate)
  [IO.File]::WriteAllText($pointerPath,$externalText,[Text.UTF8Encoding]::new($false))
 }} 'Three-asset CAS accepted an externally changed pointer.'
 Assert-PF ([IO.File]::ReadAllText($pointerPath)-ceq$externalText) 'Rejected CAS overwrote the external pointer.'
 Close-PlayerStateSession -Session $session
 $session=Open-PF 'roundtrip' $withFloppy
 Assert-PF ((Read-PlayerState -Session $session).Generation-eq$b.Generation) 'Rejected CAS selected a partial new generation.'
 Close-PlayerStateSession -Session $session

 $stage='optional seed-source verification'
 $badIdentity=$withFloppy|ConvertTo-Json -Depth 10|ConvertFrom-Json
 $badIdentity.Sources.Floppy35.Sha256='0'*64;$badIdentity.Key=Get-PFExpectedKey $badIdentity.Sources $true
 Reject-PF {Open-PlayerStateSession -StateDirectory (Join-Path $work 'bad-seed-source') -Identity $badIdentity} 'Opening omitted the optional original source fingerprint check.'

 $stage='strict floppy header verification'
 foreach($kind in @('version','blocks','range','metadata-overlap')){
  $badPath=Join-Path $work ('invalid-floppy-'+$kind+'.2mg');$bad=[IO.File]::ReadAllBytes($floppyA)
  switch($kind){
   'version' {[BitConverter]::GetBytes([uint16]2).CopyTo($bad,10)}
   'blocks' {[BitConverter]::GetBytes([uint32]1599).CopyTo($bad,20)}
   'range' {[BitConverter]::GetBytes([uint32]128).CopyTo($bad,24)}
   'metadata-overlap' {[BitConverter]::GetBytes([uint32]64).CopyTo($bad,32);[BitConverter]::GetBytes([uint32]1).CopyTo($bad,36)}
  }
  [IO.File]::WriteAllBytes($badPath,$bad)
  $opened=Open-PF ('invalid-floppy-'+$kind) $withFloppy
  Reject-PF {Publish-PlayerState -Session $opened -Media $mediaA -Pram $pramA -Floppy35 $badPath} "Invalid floppy header accepted: $kind"
  Assert-PF ($null-eq(Read-PlayerState -Session $opened)) 'Invalid first save created a current generation.'
  Close-PlayerStateSession -Session $opened
 }

 $stage='missing, corrupt or downgraded current floppy must not fall back'
 foreach($kind in @('missing','payload-hash','payload-size','manifest-payload','manifest-source','manifest-path','manifest-hash','schema-downgrade')){
  $case=New-PFDamagedCase ('broken-'+$kind)
  $manifest=Get-Content -LiteralPath $case.B.Manifest -Raw|ConvertFrom-Json
  switch($kind){
   'missing' {[IO.File]::Move($case.B.Floppy35,($case.B.Floppy35+'.retained'))}
   'payload-hash' {$damaged=[IO.File]::ReadAllBytes($case.B.Floppy35);$damaged[100]=$damaged[100] -bxor 255;[IO.File]::WriteAllBytes($case.B.Floppy35,$damaged)}
   'payload-size' {[IO.File]::WriteAllBytes($case.B.Floppy35,[byte[]]::new(100))}
   'manifest-payload' {$manifest.PSObject.Properties.Remove('Floppy35');Write-PFJson $case.B.Manifest $manifest}
   'manifest-source' {$manifest.Sources.PSObject.Properties.Remove('Floppy35');Write-PFJson $case.B.Manifest $manifest}
   'manifest-path' {$manifest.Floppy35.FileName='../floppy35.2mg';Write-PFJson $case.B.Manifest $manifest}
   'manifest-hash' {$manifest.Floppy35.Sha256='0'*64;Write-PFJson $case.B.Manifest $manifest}
   'schema-downgrade' {$manifest.SchemaVersion=1;Write-PFJson $case.B.Manifest $manifest}
  }
  $pointer=Get-Content -LiteralPath $case.Pointer -Raw|ConvertFrom-Json
  $pointer.ManifestSha256=Get-PFHash $case.B.Manifest
  if($kind-eq'schema-downgrade'){$pointer.SchemaVersion=1}
  Write-PFJson $case.Pointer $pointer
  Reject-PF {Open-PlayerStateSession -StateDirectory $case.Root -Identity $withFloppy} "Broken current floppy selected an old generation or original seed: $kind"
 }

 $stage='original and controller fingerprints'
 $seedsAfter=@(Get-PFFingerprints $seedPaths);Write-PFJson (Join-Path $work 'seeds-after.json') $seedsAfter
 Assert-PF (($seedBefore|ConvertTo-Json -Compress)-ceq($seedsAfter|ConvertTo-Json -Compress)) 'Original seed inputs changed.'
 $toolsAfter=@(Get-PFFingerprints $tools);Write-PFJson (Join-Path $work 'tools-after.json') $toolsAfter
 Assert-PF (($toolsBefore|ConvertTo-Json -Compress)-ceq($toolsAfter|ConvertTo-Json -Compress)) 'Helper or test script changed while testing.'
 Write-PFJson (Join-Path $work 'observations.json') @($observations.ToArray())
 $result=[ordered]@{passed=$true;checks=$checks;legacySchema1KeyCompatible=$true;legacySelectionShapeCompatible=$true
  optionalZipIdentity=$true;threeAssetsRestored=$true;atomicPointerPreserved=$true;corruptCurrentRejected=$true
  originalsUnchanged=$true;fingerprintsMatch=$true;elapsedSeconds=$watch.Elapsed.TotalSeconds;work=$work;result='PLAYER-STATE-FLOPPY35-PASS'}
 Write-PFJson (Join-Path $work 'result.json') $result;$result|ConvertTo-Json
}catch{
 $failure=$_.Exception.Message
 Write-PFJson (Join-Path $work 'observations.json') @($observations.ToArray())
 [ordered]@{passed=$false;checks=$checks;stage=$stage;error=$failure;work=$work}|ConvertTo-Json|
  Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
}finally{
 foreach($opened in $sessions){Close-PlayerStateSession -Session $opened}
 $watch.Stop()
}
