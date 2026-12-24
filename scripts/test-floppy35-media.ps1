#requires -Version 7.0
<#
.SYNOPSIS
800KB 2IMGのsector COW・batch保存・metadata保全を合成媒体と私有実媒体で検査する。
.PARAMETER Media
CRC照合・全ZIPバックアップ済みの書込み可能な私有800KB 2IMGコピー。
.PARAMETER ProtectedMedia
保護flag付きの私有800KB 2IMGコピー。省略時は合成保護媒体を使う。
.PARAMETER AssetRecord
Mediaのasset-protection.json。指定時はZIP原本・全バックアップ・私有コピーを再照合する。
.PARAMETER ProtectedAssetRecord
ProtectedMediaのasset-protection.json。
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Media,[string]$ProtectedMedia='',
      [string]$AssetRecord='',[string]$ProtectedAssetRecord='',[string]$Sigma='',
      [ValidateRange(1,180)][int]$TimeoutSeconds=180)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$work=Join-Path $root ('build/floppy35-media-'+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
function Get-F35LocalPath([string]$Path) {
 $full=if([IO.Path]::IsPathRooted($Path)){[IO.Path]::GetFullPath($Path)}else{[IO.Path]::GetFullPath((Join-Path $root $Path))}
 $relative=[IO.Path]::GetRelativePath($root,$full)
 if([IO.Path]::IsPathRooted($relative)-or$relative-eq'..'-or$relative.StartsWith('..'+[IO.Path]::DirectorySeparatorChar)){
  throw 'Floppy35 media tests accept repository-local inputs only.'
 }
 $full
}
function New-F35Synthetic {
 $dataOffset=256;$dataLength=819200;$bytes=[byte[]]::new($dataOffset+$dataLength+73)
 for($i=0;$i-lt$bytes.Length;$i++){$bytes[$i]=[byte](($i*19+71)-band255)}
 [Text.Encoding]::ASCII.GetBytes('2IMGTST1').CopyTo($bytes,0)
 [BitConverter]::GetBytes([uint16]64).CopyTo($bytes,8)
 [BitConverter]::GetBytes([uint16]1).CopyTo($bytes,10)
 [BitConverter]::GetBytes([uint32]1).CopyTo($bytes,12)
 [BitConverter]::GetBytes([uint32]0x15A).CopyTo($bytes,16)
 [BitConverter]::GetBytes([uint32]1600).CopyTo($bytes,20)
 [BitConverter]::GetBytes([uint32]$dataOffset).CopyTo($bytes,24)
 [BitConverter]::GetBytes([uint32]$dataLength).CopyTo($bytes,28)
 [BitConverter]::GetBytes([uint32]64).CopyTo($bytes,32)
 [BitConverter]::GetBytes([uint32]17).CopyTo($bytes,36)
 [BitConverter]::GetBytes([uint32]128).CopyTo($bytes,40)
 [BitConverter]::GetBytes([uint32]11).CopyTo($bytes,44)
 for($block=0;$block-lt1600;$block++){
  for($i=0;$i-lt512;$i++){$bytes[$dataOffset+$block*512+$i]=[byte](($block*37+$i*7+3)-band255)}
 }
 return ,$bytes
}
function New-F35Output([string]$Name) {
 $path=Join-Path $work $Name
 $stream=[IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
 $stream.Dispose();$path
}
$mediaSource=Get-F35LocalPath $Media
$protectedSource=if($ProtectedMedia){Get-F35LocalPath $ProtectedMedia}else{''}
$assetInputs=[Collections.Generic.List[string]]::new()
function Add-F35AssetEvidence([string]$RecordPath,[string]$PrivatePath) {
 if(-not$RecordPath){return}
 $path=Get-F35LocalPath $RecordPath
 $record=Get-Content -LiteralPath $path -Raw|ConvertFrom-Json
 if($record.zipCrcExitCode-ne0-or(Get-F35LocalPath $record.private)-ine$PrivatePath){throw 'Asset record does not identify the CRC-clean selected private media.'}
 $archive=Get-F35LocalPath $record.selectedArchive;$backup=Get-F35LocalPath $record.backup
 $archiveHash=(Get-FileHash -LiteralPath $archive).Hash;$backupHash=(Get-FileHash -LiteralPath $backup).Hash
 $privateHash=(Get-FileHash -LiteralPath $PrivatePath).Hash
 if($archiveHash-ne$record.sourceZipSha256Before-or$archiveHash-ne$record.sourceZipSha256After-or
    $backupHash-ne$archiveHash-or$backupHash-ne$record.backupZipSha256-or
    $privateHash-ne$record.privateSha256Before-or$privateHash-ne$record.privateSha256After){
  throw 'Asset original, complete ZIP backup or private entry fingerprint mismatch.'
 }
 foreach($item in @($path,$archive,$backup,$PrivatePath)){$assetInputs.Add($item)}
}
Add-F35AssetEvidence $AssetRecord $mediaSource
if($ProtectedAssetRecord-and-not$protectedSource){throw 'ProtectedAssetRecord requires ProtectedMedia.'}
if($protectedSource){Add-F35AssetEvidence $ProtectedAssetRecord $protectedSource}
$realBytes=[IO.File]::ReadAllBytes($mediaSource)
if($realBytes.Length-lt819264-or[Text.Encoding]::ASCII.GetString($realBytes,0,4)-cne'2IMG'-or
   [BitConverter]::ToUInt32($realBytes,20)-ne1600-or[BitConverter]::ToUInt32($realBytes,28)-ne819200-or
   ([BitConverter]::ToUInt32($realBytes,16)-band[uint32]2147483648)-ne0){
 throw 'Specify a writable, standard 800KB 2IMG private copy using -Media.'
}
$realDataOffset=[BitConverter]::ToUInt32($realBytes,24)
if([long]$realDataOffset+819200-gt$realBytes.Length){throw 'Selected private media data range is truncated.'}
$realCopy=Join-Path $work 'real-private.2mg';[IO.File]::Copy($mediaSource,$realCopy,$false)
$expectedPayload=Join-Path $work 'real-expected-payload.bin'
$payload=[byte[]]::new(819200);[Array]::Copy($realBytes,[long]$realDataOffset,$payload,0,819200)
[IO.File]::WriteAllBytes($expectedPayload,$payload)
$syntheticBytes=[byte[]](New-F35Synthetic)
$synthetic=Join-Path $work 'synthetic.2mg';[IO.File]::WriteAllBytes($synthetic,$syntheticBytes)
$protectedCopy=Join-Path $work 'protected-private.2mg'
if($protectedSource){[IO.File]::Copy($protectedSource,$protectedCopy,$false)}else{
 $protectedBytes=[byte[]]$syntheticBytes.Clone()
 [BitConverter]::GetBytes([uint32]2147483648).CopyTo($protectedBytes,16)
 [IO.File]::WriteAllBytes($protectedCopy,$protectedBytes)
}
foreach($path in @($realCopy,$synthetic,$protectedCopy,$expectedPayload)){
 [IO.File]::SetAttributes($path,[IO.FileAttributes]::ReadOnly)
}
$syntheticExport=New-F35Output 'synthetic-export.2mg';$realExport=New-F35Output 'real-export.2mg'
$badVectors=[Collections.Generic.List[object]]::new()
foreach($kind in @('magic','header','version','format','blocks','data-length','data-offset','data-overflow','comment-overlap','creator-overlap','metadata-outside','empty-offset')){
 $bad=[byte[]]$syntheticBytes.Clone()
 switch($kind){
  'magic' {$bad[0]=0}
  'header' {[BitConverter]::GetBytes([uint16]63).CopyTo($bad,8)}
  'version' {[BitConverter]::GetBytes([uint16]2).CopyTo($bad,10)}
  'format' {[BitConverter]::GetBytes([uint32]0).CopyTo($bad,12)}
  'blocks' {[BitConverter]::GetBytes([uint32]1599).CopyTo($bad,20)}
  'data-length' {[BitConverter]::GetBytes([uint32]819199).CopyTo($bad,28)}
  'data-offset' {[BitConverter]::GetBytes([uint32]63).CopyTo($bad,24)}
  'data-overflow' {[BitConverter]::GetBytes([uint32]4294967295).CopyTo($bad,24)}
  'comment-overlap' {[BitConverter]::GetBytes([uint32]256).CopyTo($bad,32)}
  'creator-overlap' {[BitConverter]::GetBytes([uint32]70).CopyTo($bad,40)}
  'metadata-outside' {[BitConverter]::GetBytes([uint32]2147483648).CopyTo($bad,32)}
  'empty-offset' {[BitConverter]::GetBytes([uint32]0).CopyTo($bad,36)}
 }
 $path=Join-Path $work ('bad-'+$kind+'.2mg');[IO.File]::WriteAllBytes($path,$bad)
 $badVectors.Add([pscustomobject]@{kind=$kind;path=$path})
}
$short=Join-Path $work 'bad-short.2mg';[IO.File]::WriteAllBytes($short,[byte[]]::new(819263))
$badVectors.Add([pscustomobject]@{kind='short';path=$short})
$large=Join-Path $work 'bad-oversize.2mg'
$largeStream=[IO.File]::Open($large,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
try{$largeStream.Write($syntheticBytes,0,64);$largeStream.SetLength(64MB+1)}finally{$largeStream.Dispose()}
$badVectors.Add([pscustomobject]@{kind='oversize';path=$large})
$program=Join-Path $work 'run.fs'
$lines=[Collections.Generic.List[string]]::new()
foreach($definition in @(
 @('F35T-INPUT-PATH',$synthetic),@('F35T-REAL-PATH',$realCopy),@('F35T-PROTECTED-PATH',$protectedCopy),
 @('F35T-EXPECT-PATH',$expectedPayload),@('F35T-EXPORT-PATH',$syntheticExport),@('F35T-REAL-EXPORT-PATH',$realExport))){
 $lines.Add(': '+$definition[0]+' S" '+$definition[1].Replace('\','/')+'" ;')
}
$lines.Add($syntheticBytes.Length.ToString()+' CONSTANT F35T-INPUT-SIZE')
$lines.Add($badVectors.Count.ToString()+' CONSTANT F35T-BAD-COUNT')
$lines.Add(': F35T-BAD-PATH CASE')
for($i=0;$i-lt$badVectors.Count;$i++){$lines.Add($i.ToString()+' OF S" '+$badVectors[$i].path.Replace('\','/')+'" ENDOF')}
$lines.Add('-4959 THROW ENDCASE ;');$lines.Add('INCLUDE tests/floppy35-media.fs')
[IO.File]::WriteAllText($program,($lines-join[Environment]::NewLine))
if(-not$Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$Sigma=(Get-Command $Sigma -ErrorAction Stop).Source
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/floppy35-media.fs'),$PSCommandPath,$Sigma,$program,$synthetic,$realCopy,$protectedCopy,$expectedPayload,$mediaSource
if($protectedSource){$files+=Get-Item -LiteralPath $protectedSource}
$files+=@($badVectors|ForEach-Object {Get-Item -LiteralPath $_.path})
$files+=@($assetInputs.ToArray()|ForEach-Object {Get-Item -LiteralPath $_})
function Get-F35MediaHashes {
 @($files|Sort-Object FullName -Unique|ForEach-Object {
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
 })
}
$before=@(Get-F35MediaHashes);$before|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs-before.json')
$info=[Diagnostics.ProcessStartInfo]::new()
$info.FileName=$Sigma;$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.ArgumentList.Add('-m128M');$info.ArgumentList.Add($program)
$p=[Diagnostics.Process]::new();$p.StartInfo=$info;$watch=[Diagnostics.Stopwatch]::StartNew()
$stdoutTask=$null;$stderrTask=$null;$started=$false
try {
 [void]$p.Start();$started=$true
 [ordered]@{pid=$p.Id;executable=$Sigma;arguments=@('-m128M',$program)}|
  ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'process.json')
 $stdoutTask=$p.StandardOutput.ReadToEndAsync();$stderrTask=$p.StandardError.ReadToEndAsync()
 if(-not$p.WaitForExit($TimeoutSeconds*1000)){$p.Kill($true);$p.WaitForExit();throw 'Floppy35 media test timed out.'}
 $stdout=$stdoutTask.GetAwaiter().GetResult();$stderr=$stderrTask.GetAwaiter().GetResult()
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout);[IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
 $after=@(Get-F35MediaHashes);$after|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs-after.json')
 if(($before|ConvertTo-Json -Compress)-cne($after|ConvertTo-Json -Compress)){throw 'Floppy35 media inputs, originals, ZIP backups or source files changed.'}
 $checks=[regex]::Match($stdout,'(?m)^FLOPPY35-MEDIA-CHECKS (\d+)\s*$')
 if($p.ExitCode-ne0-or$stderr.Trim()-or-not$stdout.Contains('FLOPPY35-MEDIA-PASS')-or-not$checks.Success-or$stdout.Contains('FLOPPY35-MEDIA-ERROR')){
  throw "Floppy35 media test failed (exit=$($p.ExitCode)). See $work"
 }
 $expectedSynthetic=[byte[]]$syntheticBytes.Clone()
 foreach($change in @(@(0,165),@(12,90),@(1599,60))){
  for($i=0;$i-lt512;$i++){$expectedSynthetic[256+$change[0]*512+$i]=[byte]$change[1]}
 }
 $expectedReal=[byte[]]$realBytes.Clone()
 for($i=0;$i-lt512;$i++){$address=[long]$realDataOffset+13*512+$i;$expectedReal[$address]=$expectedReal[$address] -bxor 165}
 if([Convert]::ToHexString([IO.File]::ReadAllBytes($syntheticExport))-cne[Convert]::ToHexString($expectedSynthetic)){
  throw 'Synthetic export changed a sector, header, metadata, padding or trailer outside the independent expected edits.'
 }
 if([Convert]::ToHexString([IO.File]::ReadAllBytes($realExport))-cne[Convert]::ToHexString($expectedReal)){
  throw 'Real-media export differs from the independent single-sector edit.'
 }
 $completeArchiveEvidence=[bool]($AssetRecord-and(-not$protectedSource-or$ProtectedAssetRecord))
 $result=[ordered]@{passed=$true;checks=[long]$checks.Groups[1].Value;fingerprintsMatch=$true
  originalInputsUnchanged=$true;archiveEvidenceChecked=$completeArchiveEvidence
  originalAndZipBackupsUnchanged=$(if($completeArchiveEvidence){$true}else{$null})
  metadataPreserved=$true;realMediaReadWrite=$true
  realSource=$mediaSource;realSourceSha256=(Get-FileHash -LiteralPath $mediaSource).Hash
  protectedSource=$protectedSource;syntheticExport=$syntheticExport;realExport=$realExport
  childExited=$p.HasExited;exitCode=$p.ExitCode;elapsedSeconds=$watch.Elapsed.TotalSeconds
  work=$work;output=$stdout.Trim()}
 $json=$result|ConvertTo-Json;[IO.File]::WriteAllText((Join-Path $work 'result.json'),$json);$json
} catch {
 if($started-and-not$p.HasExited){$p.Kill($true);$p.WaitForExit()}
 if($stdoutTask){[IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdoutTask.GetAwaiter().GetResult())}
 if($stderrTask){[IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderrTask.GetAwaiter().GetResult())}
 [ordered]@{passed=$false;error=$_.Exception.Message;work=$work}|ConvertTo-Json|
  Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
} finally {
 if($started-and-not$p.HasExited){$p.Kill($true);$p.WaitForExit()}
 $watch.Stop();$p.Dispose()
}
