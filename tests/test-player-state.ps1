#requires -Version 7.0
<#
.SYNOPSIS
合成媒体とPRAMでplayer保存世代・復元・失敗時保全を検査する。
.DESCRIPTION
原本ROMや実OSは使わず、build内の新規専用ディレクトリだけで検査する。
#>
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path -Parent $PSScriptRoot
$helper=Join-Path $PSScriptRoot 'player-state.ps1'
$work=Join-Path $root ('build/player-state-test-'+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$checks=0;$currentCase='initialization'
$observations=[Collections.Generic.List[object]]::new()
$sessions=[Collections.Generic.List[object]]::new()
$watch=[Diagnostics.Stopwatch]::StartNew()
function Assert-PSCheck([bool]$Condition,[string]$Message) {
 if(-not $Condition){throw "$script:currentCase : $Message"}
 $script:checks++
}
function Assert-PSReject([scriptblock]$Action,[string]$Message) {
 $rejected=$false;$detail=''
 try {& $Action|Out-Null} catch {$rejected=$true;$detail=$_.Exception.Message}
 Assert-PSCheck $rejected $Message
 $script:observations.Add([ordered]@{case=$script:currentCase;rejected=$rejected;detail=$detail})
}
function Get-PSHash([string]$Path){(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash}
function Get-PSFingerprints([string[]]$Paths) {
 @($Paths|Sort-Object|ForEach-Object {
  [ordered]@{path=[IO.Path]::GetFullPath($_);length=(Get-Item -LiteralPath $_).Length;sha256=(Get-PSHash $_)}
 })
}
function Write-PSJson([string]$Path,$Value) {
 [IO.File]::WriteAllText($Path,($Value|ConvertTo-Json -Depth 12),[Text.UTF8Encoding]::new($false))
}
function New-PSMedia([string]$Path,[int]$Seed=3) {
 $bytes=[byte[]]::new(1600)
 [Text.Encoding]::ASCII.GetBytes('2IMGTST1').CopyTo($bytes,0)
 [BitConverter]::GetBytes([uint16]64).CopyTo($bytes,8)
 [BitConverter]::GetBytes([uint16]1).CopyTo($bytes,10)
 [BitConverter]::GetBytes([uint32]1).CopyTo($bytes,12)
 [BitConverter]::GetBytes([uint32]3).CopyTo($bytes,20)
 [BitConverter]::GetBytes([uint32]64).CopyTo($bytes,24)
 [BitConverter]::GetBytes([uint32]1536).CopyTo($bytes,28)
 for($i=64;$i-lt$bytes.Length;$i++){$bytes[$i]=[byte](($i*7+$Seed)-band255)}
 [IO.File]::WriteAllBytes($Path,$bytes)
}
function New-PSPram([string]$Path,[int]$Seed=17) {
 $bytes=[byte[]]::new(256)
 for($i=0;$i-lt256;$i++){$bytes[$i]=[byte](($i*11+$Seed)-band255)}
 [IO.File]::WriteAllBytes($Path,$bytes)
}
function Open-PSCase([string]$Name) {
 $stateRoot=Join-Path $script:work $Name
 $opened=Open-PlayerStateSession -StateDirectory $stateRoot -Identity $script:identity
 $script:sessions.Add($opened)
 $opened
}
function New-PSPublishedCase([string]$Name) {
 $opened=Open-PSCase $Name
 $selected=Publish-PlayerState -Session $opened -Media $script:mediaA -Pram $script:pramA
 $case=[pscustomobject]@{Session=$opened;Selection=$selected;Root=(Join-Path $script:work $Name)
  Pointer=(Join-Path $opened.Directory 'current.json')}
 Close-PlayerStateSession -Session $opened
 $case
}
function Assert-PSOriginals {
 $after=@(Get-PSFingerprints $script:originalPaths)
 Assert-PSCheck (($script:originalBefore|ConvertTo-Json -Compress)-ceq($after|ConvertTo-Json -Compress)) 'Original identity inputs changed.'
}
function Assert-PSChild([string]$Path) {
 $relative=[IO.Path]::GetRelativePath($script:work,[IO.Path]::GetFullPath($Path))
 Assert-PSCheck (-not[IO.Path]::IsPathRooted($relative)-and$relative-ne'..'-and-not$relative.StartsWith('..'+[IO.Path]::DirectorySeparatorChar)) 'Test path escaped its generated directory.'
}
$sourceRoot=Join-Path $work 'originals';[void][IO.Directory]::CreateDirectory($sourceRoot)
$rom=Join-Path $sourceRoot 'rom.bin';$mcu=Join-Path $sourceRoot 'mcu.bin'
$originalMedia=Join-Path $sourceRoot 'original.2mg';$originalPram=Join-Path $sourceRoot 'original-pram.bin'
[IO.File]::WriteAllBytes($rom,[byte[]]::new(131072))
[IO.File]::WriteAllBytes($mcu,[byte[]]::new(3072))
New-PSMedia $originalMedia 3;New-PSPram $originalPram 17
$originalPaths=@($rom,$mcu,$originalMedia,$originalPram)
foreach($path in $originalPaths){[IO.File]::SetAttributes($path,[IO.FileAttributes]::ReadOnly)}
$originalBefore=@(Get-PSFingerprints $originalPaths)
Write-PSJson (Join-Path $work 'originals-before.json') $originalBefore
$toolPaths=@($helper,$PSCommandPath)
$toolBefore=@(Get-PSFingerprints $toolPaths)
Write-PSJson (Join-Path $work 'tools-before.json') $toolBefore
$mediaA=Join-Path $work 'working-A.2mg';$mediaB=Join-Path $work 'working-B.2mg'
$pramA=Join-Path $work 'working-A-pram.bin';$pramB=Join-Path $work 'working-B-pram.bin'
New-PSMedia $mediaA 31;New-PSMedia $mediaB 47;New-PSPram $pramA 23;New-PSPram $pramB 59
try {
 . $helper
 $currentCase='identity and empty store'
 $identity=Get-PlayerStateIdentity -RomPath $rom -McuPath $mcu -MediaPath $originalMedia -PramPath $originalPram
 $repeatIdentity=Get-PlayerStateIdentity -RomPath $rom -McuPath $mcu -MediaPath $originalMedia -PramPath $originalPram
 Assert-PSCheck ($identity.Key-match'^[A-Fa-f0-9]{64}$') 'Identity key is not a SHA256 hexadecimal value.'
 Assert-PSCheck ($identity.Key-ceq$repeatIdentity.Key) 'Identical inputs changed the identity key.'
 foreach($pair in @(@('Rom',$rom),@('McuRom',$mcu),@('Media',$originalMedia),@('Pram',$originalPram))){
  $entry=$identity.Sources.($pair[0]);$source=$pair[1]
  Assert-PSCheck ($entry.Path-eq[IO.Path]::GetFullPath($source)) 'Identity source path mismatch.'
  Assert-PSCheck ($entry.Length-eq(Get-Item -LiteralPath $source).Length) 'Identity source length mismatch.'
  Assert-PSCheck ($entry.Sha256-eq(Get-PSHash $source)) 'Identity source hash mismatch.'
 }
 $changedIdentity=Get-PlayerStateIdentity -RomPath $rom -McuPath $mcu -MediaPath $mediaB -PramPath $originalPram
 Assert-PSCheck ($changedIdentity.Key-ne$identity.Key) 'Different media content reused an identity key.'
 $session=Open-PSCase 'roundtrip'
 Assert-PSCheck ($null-eq$session.Current) 'New store had a current generation.'
 Assert-PSCheck ($null-eq(Read-PlayerState -Session $session)) 'Empty store returned a selection.'
 Assert-PSCheck ([IO.Path]::GetFileName($session.Directory)-eq$identity.Key) 'Store directory is not keyed by identity.'

 $currentCase='exclusive lock and idempotent close'
 $lockWatch=[Diagnostics.Stopwatch]::StartNew()
 Assert-PSReject {Open-PlayerStateSession -StateDirectory (Join-Path $work 'roundtrip') -Identity $identity} 'Concurrent owner acquired an occupied store lock.'
 $lockWatch.Stop();$observations.Add([ordered]@{case=$currentCase;lockRejectMilliseconds=$lockWatch.Elapsed.TotalMilliseconds})
 Assert-PSCheck ($lockWatch.Elapsed.TotalSeconds-lt5) 'Lock rejection did not fail promptly.'

 $currentCase='generation A then B and reopen'
 $a=Publish-PlayerState -Session $session -Media $mediaA -Pram $pramA
 $pointerPath=Join-Path $session.Directory 'current.json'
 $pointerA=Get-Content -LiteralPath $pointerPath -Raw|ConvertFrom-Json
 Assert-PSCheck ($a.Generation-match'^generation-[a-f0-9]{32}$') 'Generation A has an invalid name.'
 Assert-PSCheck ($a.Media-ne$mediaA-and$a.Pram-ne$pramA) 'Publish reused an input path.'
 Assert-PSCheck ($a.MediaSha256-eq(Get-PSHash $mediaA)-and$a.PramSha256-eq(Get-PSHash $pramA)) 'Generation A hashes differ from save inputs.'
 Assert-PSCheck ((Get-PSHash $a.Media)-eq$a.MediaSha256-and(Get-PSHash $a.Pram)-eq$a.PramSha256) 'Generation A output hashes do not match the selection.'
 Assert-PSCheck ($pointerA.SchemaVersion-eq1-and$pointerA.IdentityKey-eq$identity.Key-and$pointerA.CurrentGeneration-eq$a.Generation) 'Generation A pointer fields mismatch.'
 Assert-PSCheck ($pointerA.ManifestSha256-eq(Get-PSHash $a.Manifest)) 'Generation A pointer manifest fingerprint mismatch.'
 $aBefore=@(Get-PSFingerprints @($a.Media,$a.Pram,$a.Manifest))
 $b=Publish-PlayerState -Session $session -Media $mediaB -Pram $pramB
 Assert-PSCheck ($b.Generation-ne$a.Generation-and$b.PreviousGeneration-eq$a.Generation) 'Repeated publish did not retain generation A as previous.'
 Assert-PSCheck ($session.Current.Generation-eq$b.Generation) 'Session current selection was not updated after publish.'
 $pointerB=Get-Content -LiteralPath $pointerPath -Raw|ConvertFrom-Json
 Assert-PSCheck ($pointerB.CurrentGeneration-eq$b.Generation-and$pointerB.PreviousGeneration-eq$a.Generation) 'Generation B pointer did not retain the previous generation.'
 Assert-PSCheck ($session.ExpectedPointerHash-eq(Get-PSHash $pointerPath)) 'Session pointer fingerprint was not updated.'
 Close-PlayerStateSession -Session $session;Close-PlayerStateSession -Session $session
 $resumed=Open-PSCase 'roundtrip';$selection=Read-PlayerState -Session $resumed
 Assert-PSCheck ($selection.Generation-eq$b.Generation) 'Reopen selected the wrong generation.'
 Assert-PSCheck ($selection.MediaSha256-eq(Get-PSHash $mediaB)-and$selection.PramSha256-eq(Get-PSHash $pramB)) 'Reopen did not restore saved media and PRAM bytes.'
 $savedPramBytes=[IO.File]::ReadAllBytes($selection.Pram)
 $damagedPramBytes=[byte[]]$savedPramBytes.Clone();$damagedPramBytes[100]=$damagedPramBytes[100] -bxor 255
 [IO.File]::WriteAllBytes($selection.Pram,$damagedPramBytes)
 Assert-PSReject {Read-PlayerState -Session $resumed} 'Live read returned a payload that changed after opening.'
 [IO.File]::WriteAllBytes($selection.Pram,$savedPramBytes)
 Assert-PSCheck ((Read-PlayerState -Session $resumed).Generation-eq$b.Generation) 'Restored payload could not be read again.'
 Assert-PSCheck (($aBefore|ConvertTo-Json -Compress)-ceq(@(Get-PSFingerprints @($a.Media,$a.Pram,$a.Manifest))|ConvertTo-Json -Compress)) 'Generation A was modified by publishing B.'
 Assert-PSOriginals
 Close-PlayerStateSession -Session $resumed
 Assert-PSReject {Publish-PlayerState -Session $resumed -Media $mediaB -Pram $pramB} 'Closed session published a generation.'
 Assert-PSReject {Read-PlayerState -Session $resumed} 'Closed session read a generation.'

 $currentCase='save failure preserves pointer and selected generation'
 $session=Open-PSCase 'failed-save'
 $saved=Publish-PlayerState -Session $session -Media $mediaA -Pram $pramA
 $savedPointer=Join-Path $session.Directory 'current.json';$savedPointerHash=Get-PSHash $savedPointer
 $savedGenerationHashes=@(Get-PSFingerprints @($saved.Media,$saved.Pram,$saved.Manifest))
 Assert-PSReject {Publish-PlayerState -Session $session -Media $mediaB -Pram $pramB -BeforePublish {param($candidate) throw 'Injected pre-publication failure.'}} 'Injected callback failure committed a generation.'
 Assert-PSCheck ((Get-PSHash $savedPointer)-eq$savedPointerHash) 'Failed save changed the current pointer.'
 Assert-PSCheck ((Read-PlayerState -Session $session).Generation-eq$saved.Generation) 'Failed save changed the selected generation.'
 Assert-PSCheck (($savedGenerationHashes|ConvertTo-Json -Compress)-ceq(@(Get-PSFingerprints @($saved.Media,$saved.Pram,$saved.Manifest))|ConvertTo-Json -Compress)) 'Failed save changed existing generation files.'
 Assert-PSReject {Publish-PlayerState -Session $session -Media $mediaB -Pram $pramB -BeforePublish {param($candidate)
  $damaged=[IO.File]::ReadAllBytes($candidate.Media);$damaged[100]=$damaged[100] -bxor 255;[IO.File]::WriteAllBytes($candidate.Media,$damaged)
 }} 'Payload corruption after staging was published.'
 Assert-PSCheck ((Get-PSHash $savedPointer)-eq$savedPointerHash) 'Post-copy corruption replaced the pointer.'
 Assert-PSReject {Publish-PlayerState -Session $session -Media $mediaB -Pram $pramB -BeforePublish {param($candidate)
  $bad=Get-Content -LiteralPath $candidate.Manifest -Raw|ConvertFrom-Json
  $bad.Media.FileName='../../originals/original.2mg';Write-PSJson $candidate.Manifest $bad
 }} 'Callback manifest path traversal was published.'
 Assert-PSCheck ((Get-PSHash $savedPointer)-eq$savedPointerHash) 'Manifest corruption replaced the pointer.'
 $mutatingMedia=Join-Path $work 'mutating-save-input.2mg';New-PSMedia $mutatingMedia 71
 Assert-PSReject {Publish-PlayerState -Session $session -Media $mutatingMedia -Pram $pramB -BeforePublish {param($candidate)
  $damaged=[IO.File]::ReadAllBytes($mutatingMedia);$damaged[100]=$damaged[100] -bxor 255;[IO.File]::WriteAllBytes($mutatingMedia,$damaged)
 }} 'Save input mutation after staging was published.'
 Assert-PSCheck ((Get-PSHash $savedPointer)-eq$savedPointerHash) 'Changed save input replaced the pointer.'
 $expectedBefore=$session.ExpectedPointerHash
 Assert-PSReject {Publish-PlayerState -Session $session -Media $mediaB -Pram $pramB -BeforePublish {param($candidate)
  $session.ExpectedPointerHash='0'*64
 }} 'Callback changed the expected pointer fingerprint and committed.'
 Assert-PSCheck ((Get-PSHash $savedPointer)-eq$savedPointerHash) 'Changed session expectation replaced the pointer.'
 $session.ExpectedPointerHash=$expectedBefore
 $afterFailure=Publish-PlayerState -Session $session -Media $mediaB -Pram $pramB
 Assert-PSCheck ($afterFailure.PreviousGeneration-eq$saved.Generation) 'Session could not publish after a failed attempt.'
 Close-PlayerStateSession -Session $session

 $currentCase='compare and swap protects a changed pointer'
 $cas=New-PSPublishedCase 'cas';$session=Open-PSCase 'cas'
 $casOriginalText=[IO.File]::ReadAllText($cas.Pointer)
 $casChangedText=$casOriginalText+[Environment]::NewLine
 $casChangedHash=$null
 Assert-PSReject {Publish-PlayerState -Session $session -Media $mediaB -Pram $pramB -BeforePublish {param($candidate)
  [IO.File]::WriteAllText($cas.Pointer,$casChangedText,[Text.UTF8Encoding]::new($false))
 }} 'Pointer compare and swap accepted an external change.'
 $casChangedHash=Get-PSHash $cas.Pointer
 Assert-PSCheck ([IO.File]::ReadAllText($cas.Pointer)-ceq$casChangedText) 'Failed compare and swap overwrote the external pointer.'
 Assert-PSCheck ($casChangedHash-ne$session.ExpectedPointerHash) 'CAS fixture did not change the pointer fingerprint.'
 Close-PlayerStateSession -Session $session

 $currentCase='bad save input length and magic'
 $session=Open-PSCase 'invalid-inputs'
 $badPram=Join-Path $work 'short-pram.bin';[IO.File]::WriteAllBytes($badPram,[byte[]]::new(255))
 $longPram=Join-Path $work 'long-pram.bin';[IO.File]::WriteAllBytes($longPram,[byte[]]::new(257))
 $shortMedia=Join-Path $work 'short.2mg';[IO.File]::WriteAllBytes($shortMedia,[byte[]]::new(63))
 $magicMedia=Join-Path $work 'wrong-magic.2mg';[IO.File]::WriteAllBytes($magicMedia,[byte[]]::new(1600))
 $largeMedia=Join-Path $work 'oversize.2mg'
 $largeStream=[IO.File]::Open($largeMedia,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
 try {$magic=[Text.Encoding]::ASCII.GetBytes('2IMG');$largeStream.Write($magic,0,$magic.Length);$largeStream.SetLength(64MB+1)} finally {$largeStream.Dispose()}
 foreach($bad in @($badPram,$longPram)){
  Assert-PSReject {Publish-PlayerState -Session $session -Media $mediaA -Pram $bad} 'PRAM length outside 256 bytes was accepted.'
  Assert-PSReject {Get-PlayerStateIdentity -RomPath $rom -McuPath $mcu -MediaPath $originalMedia -PramPath $bad} 'Identity accepted a PRAM length outside 256 bytes.'
 }
 foreach($bad in @($shortMedia,$magicMedia,$largeMedia)){
  Assert-PSReject {Publish-PlayerState -Session $session -Media $bad -Pram $pramA} 'Invalid media length or magic was accepted.'
 }
 Assert-PSCheck (-not(Test-Path -LiteralPath (Join-Path $session.Directory 'current.json'))) 'Invalid first save created a current pointer.'
 Close-PlayerStateSession -Session $session

 $currentCase='upper media size boundary'
 $upperMedia=Join-Path $work 'upper-boundary.2mg'
 $upperHeader=[byte[]]::new(64)
 [Text.Encoding]::ASCII.GetBytes('2IMGTST1').CopyTo($upperHeader,0)
 [BitConverter]::GetBytes([uint16]64).CopyTo($upperHeader,8)
 [BitConverter]::GetBytes([uint16]1).CopyTo($upperHeader,10)
 [BitConverter]::GetBytes([uint32]1).CopyTo($upperHeader,12)
 [BitConverter]::GetBytes([uint32]131071).CopyTo($upperHeader,20)
 [BitConverter]::GetBytes([uint32]512).CopyTo($upperHeader,24)
 [BitConverter]::GetBytes([uint32](131071*512)).CopyTo($upperHeader,28)
 $upperStream=[IO.File]::Open($upperMedia,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
 try {$upperStream.Write($upperHeader,0,$upperHeader.Length);$upperStream.SetLength(64MB)} finally {$upperStream.Dispose()}
 $session=Open-PSCase 'upper-boundary'
 $upper=Publish-PlayerState -Session $session -Media $upperMedia -Pram $pramA
 Assert-PSCheck ((Get-Item -LiteralPath $upper.Media).Length-eq64MB) '64 MiB media boundary changed size.'
 Assert-PSCheck ($upper.MediaSha256-eq(Get-PSHash $upperMedia)) '64 MiB media boundary changed content.'
 Close-PlayerStateSession -Session $session

 $currentCase='corrupt pointer variants'
 foreach($kind in @('malformed','schema','identity','traversal','absolute','previous-traversal','manifest-hash')){
  $case=New-PSPublishedCase ('bad-pointer-'+$kind)
  $pointerText=[IO.File]::ReadAllText($case.Pointer)
  $pointer=$pointerText|ConvertFrom-Json
  switch($kind){
   'malformed' {[IO.File]::WriteAllText($case.Pointer,'{broken')}
   'schema' {$pointer.SchemaVersion=99;Write-PSJson $case.Pointer $pointer}
   'identity' {$pointer.IdentityKey='0'*64;Write-PSJson $case.Pointer $pointer}
   'traversal' {$pointer.CurrentGeneration='../originals';Write-PSJson $case.Pointer $pointer}
   'absolute' {$pointer.CurrentGeneration=$sourceRoot;Write-PSJson $case.Pointer $pointer}
   'previous-traversal' {$pointer.PreviousGeneration='../originals';Write-PSJson $case.Pointer $pointer}
   'manifest-hash' {$pointer.ManifestSha256='0'*64;Write-PSJson $case.Pointer $pointer}
  }
  Assert-PSReject {Open-PlayerStateSession -StateDirectory $case.Root -Identity $identity} "Corrupt pointer accepted: $kind"
  [IO.File]::WriteAllText($case.Pointer,$pointerText,[Text.UTF8Encoding]::new($false))
  $recovery=Open-PlayerStateSession -StateDirectory $case.Root -Identity $identity
  Assert-PSCheck ($recovery.Current.Generation-eq$case.Selection.Generation) 'Rejected open retained a lock or prevented recovery.'
  Close-PlayerStateSession -Session $recovery
 }

 $currentCase='corrupt generation manifest and payload'
 foreach($kind in @('manifest-json','manifest-schema','manifest-identity','manifest-generation','manifest-sources','media-path','pram-path','media-hash','pram-length','payload-media','payload-media-magic','payload-pram','payload-pram-size')){
  $case=New-PSPublishedCase ('bad-generation-'+$kind)
  $manifest=Get-Content -LiteralPath $case.Selection.Manifest -Raw|ConvertFrom-Json
  switch($kind){
   'manifest-json' {[IO.File]::WriteAllText($case.Selection.Manifest,'[]')}
   'manifest-schema' {$manifest.SchemaVersion=99;Write-PSJson $case.Selection.Manifest $manifest}
   'manifest-identity' {$manifest.IdentityKey='0'*64;Write-PSJson $case.Selection.Manifest $manifest}
   'manifest-generation' {$manifest.Generation='generation-'+('0'*32);Write-PSJson $case.Selection.Manifest $manifest}
   'manifest-sources' {$manifest.Sources.Rom.Sha256='0'*64;Write-PSJson $case.Selection.Manifest $manifest}
   'media-path' {$manifest.Media.FileName='../../originals/original.2mg';Write-PSJson $case.Selection.Manifest $manifest}
   'pram-path' {$manifest.Pram.FileName=$originalPram;Write-PSJson $case.Selection.Manifest $manifest}
   'media-hash' {$manifest.Media.Sha256='0'*64;Write-PSJson $case.Selection.Manifest $manifest}
   'pram-length' {$manifest.Pram.Length=255;Write-PSJson $case.Selection.Manifest $manifest}
   'payload-media' {$bytes=[IO.File]::ReadAllBytes($case.Selection.Media);$bytes[100]=$bytes[100] -bxor 255;[IO.File]::WriteAllBytes($case.Selection.Media,$bytes)}
   'payload-media-magic' {
    $bytes=[IO.File]::ReadAllBytes($case.Selection.Media);$bytes[0]=0;[IO.File]::WriteAllBytes($case.Selection.Media,$bytes)
    $manifest.Media.Sha256=Get-PSHash $case.Selection.Media;Write-PSJson $case.Selection.Manifest $manifest
   }
   'payload-pram' {$bytes=[IO.File]::ReadAllBytes($case.Selection.Pram);$bytes[100]=$bytes[100] -bxor 255;[IO.File]::WriteAllBytes($case.Selection.Pram,$bytes)}
   'payload-pram-size' {[IO.File]::WriteAllBytes($case.Selection.Pram,[byte[]]::new(255))}
  }
  # Recompute the manifest hash so the manifest structure/payload checks must run.
  $pointer=Get-Content -LiteralPath $case.Pointer -Raw|ConvertFrom-Json
  $pointer.ManifestSha256=Get-PSHash $case.Selection.Manifest;Write-PSJson $case.Pointer $pointer
  Assert-PSReject {Open-PlayerStateSession -StateDirectory $case.Root -Identity $identity} "Corrupt generation accepted: $kind"
 }

 $currentCase='reparse store and generation rejection'
 $validRoot=Join-Path $work 'real-root';[void][IO.Directory]::CreateDirectory($validRoot)
 $linkedRoot=Join-Path $work 'linked-root'
 Assert-PSChild $linkedRoot;Assert-PSChild $validRoot
 $linkType=if($IsWindows){'Junction'}else{'SymbolicLink'}
 New-Item -ItemType $linkType -Path $linkedRoot -Target $validRoot|Out-Null
 Assert-PSReject {Open-PlayerStateSession -StateDirectory $linkedRoot -Identity $identity} 'Reparse state root was accepted.'
 $case=New-PSPublishedCase 'reparse-generation'
 $generationDirectory=Split-Path -Parent $case.Selection.Manifest
 $movedGeneration=Join-Path $work ('generation-target-'+[Guid]::NewGuid().ToString('N'))
 Assert-PSChild $generationDirectory;Assert-PSChild $movedGeneration
 [IO.Directory]::Move($generationDirectory,$movedGeneration)
 New-Item -ItemType $linkType -Path $generationDirectory -Target $movedGeneration|Out-Null
 Assert-PSReject {Open-PlayerStateSession -StateDirectory $case.Root -Identity $identity} 'Reparse generation directory was accepted.'

 $currentCase='session directory cannot redirect output to identity originals'
 $session=Open-PSCase 'redirect';$genuineDirectory=$session.Directory
 $session.Directory=$sourceRoot
 Assert-PSReject {Publish-PlayerState -Session $session -Media $mediaB -Pram $pramB} 'Modified session directory redirected save output.'
 Assert-PSOriginals
 Assert-PSCheck (@(Get-ChildItem -LiteralPath $sourceRoot -Force).Count-eq$originalPaths.Count) 'Redirect attempt created output beside identity originals.'
 $session.Directory=$genuineDirectory
 Close-PlayerStateSession -Session $session;Close-PlayerStateSession -Session $session

 $currentCase='final fingerprints'
 Assert-PSOriginals
 $toolAfter=@(Get-PSFingerprints $toolPaths)
 Write-PSJson (Join-Path $work 'tools-after.json') $toolAfter
 Assert-PSCheck (($toolBefore|ConvertTo-Json -Compress)-ceq($toolAfter|ConvertTo-Json -Compress)) 'Helper or test script changed during execution.'
 Write-PSJson (Join-Path $work 'observations.json') @($observations.ToArray())
 $result=[ordered]@{passed=$true;checks=$checks;originalsUnchanged=$true;fingerprintsMatch=$true
  elapsedSeconds=$watch.Elapsed.TotalSeconds;work=$work;helperSha256=(Get-PSHash $helper)
  scriptSha256=(Get-PSHash $PSCommandPath);powerShellVersion=$PSVersionTable.PSVersion.ToString();result='PLAYER-STATE-PASS'}
 Write-PSJson (Join-Path $work 'result.json') $result
 $result|ConvertTo-Json
} catch {
 $failureMessage=$_.Exception.Message
 $originalsMatch=$false;$toolsMatch=$false
 try {$originalsMatch=(($originalBefore|ConvertTo-Json -Compress)-ceq(@(Get-PSFingerprints $originalPaths)|ConvertTo-Json -Compress))} catch {}
 try {$toolsMatch=(($toolBefore|ConvertTo-Json -Compress)-ceq(@(Get-PSFingerprints $toolPaths)|ConvertTo-Json -Compress))} catch {}
 Write-PSJson (Join-Path $work 'observations.json') @($observations.ToArray())
 [ordered]@{passed=$false;checks=$checks;case=$currentCase;error=$failureMessage
  originalsUnchanged=$originalsMatch;fingerprintsMatch=$toolsMatch;work=$work}|
  ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
} finally {
 foreach($opened in $sessions){Close-PlayerStateSession -Session $opened}
 $watch.Stop()
}
