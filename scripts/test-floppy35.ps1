#requires -Version 7.0
<#
.SYNOPSIS
正常な私有800KB媒体を使い、IWM経路の読書き・復元・raw差分保持を検査する。
.DESCRIPTION
元ZIPをCRC検査して全体をバックアップし、entryを専用buildへコピーする。
アプリ、ROM、OS、GUIの起動は行わない。
#>
[CmdletBinding()]
param(
 [string]$MediaZip='disks/Apple II GS [TOSEC]/Apple IIGS - Applications (TOSEC-v2011-03-25_CM)/Copy II Plus v9.1 (1989)(Central Point Software).zip',
 [string]$Entry='', [string]$Sigma='', [ValidateRange(1,300)][int]$TimeoutSeconds=300
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$work=Join-Path $root ('build/floppy35-'+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$stage='preparation';$p=$null;$started=$false;$stdoutTask=$null;$stderrTask=$null
$sourceZip='';$sourceBefore='';$private='';$privateBefore='';$backup='';$backupBefore=''
$watch=[Diagnostics.Stopwatch]::StartNew()
function Get-FAWorkspacePath([string]$Path) {
 $full=if([IO.Path]::IsPathRooted($Path)){[IO.Path]::GetFullPath($Path)}else{[IO.Path]::GetFullPath((Join-Path $root $Path))}
 $relative=[IO.Path]::GetRelativePath($root,$full)
 if([IO.Path]::IsPathRooted($relative)-or$relative-eq'..'-or$relative.StartsWith('..'+[IO.Path]::DirectorySeparatorChar)){
  throw 'Floppy35 acceptance inputs must remain inside the repository.'
 }
 $full
}
function Get-FAHash([string]$Path){(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash}
function New-FAReservation([string]$Name) {
 $path=Join-Path $work $Name
 $stream=[IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
 $stream.Dispose();$path
}
function Assert-FAContainer([byte[]]$Bytes) {
 if($Bytes.Length-lt819264-or$Bytes.Length-gt64MB-or
    [Text.Encoding]::ASCII.GetString($Bytes,0,4)-cne'2IMG'-or
    [BitConverter]::ToUInt16($Bytes,8)-ne64-or[BitConverter]::ToUInt16($Bytes,10)-gt1-or
    [BitConverter]::ToUInt32($Bytes,12)-ne1-or[BitConverter]::ToUInt32($Bytes,20)-ne1600-or
    [BitConverter]::ToUInt32($Bytes,28)-ne819200-or
    ([BitConverter]::ToUInt32($Bytes,16)-band[uint32]2147483648)-ne0){
  throw 'Acceptance requires an unlocked standard 800KB ProDOS-order 2IMG container.'
 }
 [long]$offset=[BitConverter]::ToUInt32($Bytes,24)
 if($offset-lt64-or$offset+819200-gt$Bytes.Length){throw 'Acceptance input has an invalid data range.'}
 $ranges=[Collections.Generic.List[object]]::new()
 $ranges.Add([pscustomobject]@{offset=$offset;length=819200L})
 foreach($field in @(32,40)){
  [long]$metaOffset=[BitConverter]::ToUInt32($Bytes,$field)
  [long]$metaLength=[BitConverter]::ToUInt32($Bytes,$field+4)
  if($metaLength-eq0){if($metaOffset-ne0){throw 'Zero-length metadata has a nonzero offset.'};continue}
  if($metaOffset-lt64-or$metaOffset+$metaLength-gt$Bytes.Length){throw 'Acceptance input metadata is out of range.'}
  foreach($range in $ranges){
   if($metaOffset-lt$range.offset+$range.length-and$range.offset-lt$metaOffset+$metaLength){throw 'Acceptance input metadata overlaps another payload.'}
  }
  $ranges.Add([pscustomobject]@{offset=$metaOffset;length=$metaLength})
 }
 return $offset
}
function Read-FARaw([string]$Path) {
 $bytes=[IO.File]::ReadAllBytes($Path)
 if($bytes.Length-lt24-or[Text.Encoding]::ASCII.GetString($bytes,0,7)-cne'GSFT1LE'-or$bytes[7]-ne0){throw "Raw flux header missing: $Path"}
 [long]$period=[BitConverter]::ToInt64($bytes,8)
 [long]$count=[BitConverter]::ToInt64($bytes,16)
 if($period-le0-or$period-ge[long]::Parse('4611686018427387904')-or$count-le0-or$count-gt131072-or
    $bytes.LongLength-ne24+$count*8){throw "Raw flux payload size or period is invalid: $Path"}
 [long]$previous=-1
 for([long]$i=0;$i-lt$count;$i++){
  [long]$offset=[BitConverter]::ToInt64($bytes,[int](24+$i*8))
  if($offset-le$previous-or$offset-lt0-or$offset-ge$period){throw "Raw flux offsets are not retained as a sorted unique in-range payload: $Path"}
  $previous=$offset
 }
 [ordered]@{path=$Path;format='GSFT1LE';period=$period;offsets=$count;length=$bytes.LongLength;sha256=(Get-FAHash $Path);payloadRetained=$true}
}
try {
 $sourceZip=Get-FAWorkspacePath $MediaZip
 $sourceBefore=Get-FAHash $sourceZip
 $stage='ZIP CRC'
 $crcText=&7z t -y -- $sourceZip 2>&1|Out-String
 $crcExit=$LASTEXITCODE
 [IO.File]::WriteAllText((Join-Path $work 'zip-crc.log'),$crcText)
 if($crcExit-ne0){throw 'Acceptance ZIP failed its complete CRC test.'}
 $stage='complete ZIP backup and private entry copy'
 $backup=Join-Path $work 'source-backup.zip';[IO.File]::Copy($sourceZip,$backup,$false)
 $backupBefore=Get-FAHash $backup
 if($backupBefore-ne$sourceBefore){throw 'Complete ZIP backup differs from the original.'}
 [IO.File]::SetAttributes($backup,[IO.FileAttributes]::ReadOnly)
 $private=Join-Path $work 'private.2mg';$archive=[IO.Compression.ZipFile]::OpenRead($sourceZip)
 try {
  $entries=@($archive.Entries|Where-Object {if($Entry){$_.FullName-ceq$Entry}else{$_.FullName-match'(?i)\.2mg$'}})
  if($entries.Count-ne1){throw 'Select exactly one 2IMG entry for acceptance.'}
  $selectedEntry=$entries[0].FullName
  if($entries[0].Length-lt819264-or$entries[0].Length-gt64MB){throw 'Selected entry is outside the supported 800KB container range.'}
  $inputStream=$entries[0].Open()
  $outputStream=[IO.File]::Open($private,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
  try {$inputStream.CopyTo($outputStream);$outputStream.Flush($true)} finally {$outputStream.Dispose();$inputStream.Dispose()}
  if((Get-Item -LiteralPath $private).Length-ne$entries[0].Length){throw 'Private entry copy has the wrong length.'}
 } finally {$archive.Dispose()}
 $privateBytes=[IO.File]::ReadAllBytes($private)
 $dataOffset=Assert-FAContainer $privateBytes
 $privateBefore=Get-FAHash $private
 [IO.File]::SetAttributes($private,[IO.FileAttributes]::ReadOnly)
 if((Get-FAHash $sourceZip)-ne$sourceBefore){throw 'Original ZIP changed during preparation.'}
 $asset=[ordered]@{sourceZip=$sourceZip;entry=$selectedEntry;zipCrcExitCode=$crcExit
  sourceZipSha256Before=$sourceBefore;backup=$backup;backupSha256=$backupBefore
  private=$private;privateSha256Before=$privateBefore;length=$privateBytes.Length
  headerLength=[BitConverter]::ToUInt16($privateBytes,8);version=[BitConverter]::ToUInt16($privateBytes,10)
  format=[BitConverter]::ToUInt32($privateBytes,12);flags=[BitConverter]::ToUInt32($privateBytes,16)
  blocks=1600;dataOffset=$dataOffset;dataLength=819200}
 $asset|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'asset-before.json')
 $export=New-FAReservation 'changed.2mg';$raw=New-FAReservation 'changed.gsft'
 $failed=New-FAReservation 'rejected.2mg';$invalidRaw=New-FAReservation 'invalid.gsft'
 $restored=New-FAReservation 'restored.2mg';$redone=New-FAReservation 'redone.2mg'
 $program=Join-Path $work 'run.fs';$lines=[Collections.Generic.List[string]]::new()
 foreach($definition in @(
  @('FA-INPUT-PATH',$private),@('FA-EXPORT-PATH',$export),@('FA-RAW-PATH',$raw),
  @('FA-FAILED-PATH',$failed),@('FA-INVALID-RAW-PATH',$invalidRaw),
  @('FA-RESTORED-PATH',$restored),@('FA-REDONE-PATH',$redone))){
  $lines.Add(': '+$definition[0]+' S" '+$definition[1].Replace('\','/')+'" ;')
 }
 $lines.Add('INCLUDE tests/floppy35.fs')
 [IO.File]::WriteAllText($program,($lines-join[Environment]::NewLine))
 if(-not$Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
 $Sigma=(Get-Command $Sigma -ErrorAction Stop).Source
 $files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
 $files+=Get-Item (Join-Path $root 'tests/floppy35.fs'),$PSCommandPath,$Sigma,$program,$sourceZip,$backup,$private
 function Get-FAFingerprints {
  @($files|Sort-Object FullName -Unique|ForEach-Object {
   [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FAHash $_.FullName)}
  })
 }
 $before=@(Get-FAFingerprints);$before|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs-before.json')
 $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$Sigma;$info.WorkingDirectory=$root
 $info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 $info.ArgumentList.Add('-m128M');$info.ArgumentList.Add($program)
 $p=[Diagnostics.Process]::new();$p.StartInfo=$info
 $stage='IWM media acceptance'
 [void]$p.Start();$started=$true
 [ordered]@{pid=$p.Id;executable=$Sigma;arguments=@('-m128M',$program)}|
  ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'process.json')
 $stdoutTask=$p.StandardOutput.ReadToEndAsync();$stderrTask=$p.StandardError.ReadToEndAsync()
 if(-not$p.WaitForExit($TimeoutSeconds*1000)){$p.Kill($true);$p.WaitForExit();throw 'Floppy35 IWM acceptance timed out.'}
 $stdout=$stdoutTask.GetAwaiter().GetResult();$stderr=$stderrTask.GetAwaiter().GetResult()
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout);[IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
 $after=@(Get-FAFingerprints);$after|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs-after.json')
 if(($before|ConvertTo-Json -Compress)-cne($after|ConvertTo-Json -Compress)){throw 'Source ZIP, complete backup, private input, controller or test inputs changed.'}
 $checks=[regex]::Match($stdout,'(?m)^FLOPPY35-CHECKS (\d+)\s*$')
 if($p.ExitCode-ne0-or$stderr.Trim()-or-not$stdout.Contains('FLOPPY35-PASS')-or-not$checks.Success){throw "Floppy35 IWM acceptance failed (exit=$($p.ExitCode)). See $work"}
 $stage='independent exported-byte and retained-flux checks'
 $expected=[byte[]]$privateBytes.Clone()
 for($i=0;$i-lt512;$i++){$expected[$dataOffset+$i]=[byte](($i*37+83)-band255)}
 $expectedHex=[Convert]::ToHexString($expected);$originalHex=[Convert]::ToHexString($privateBytes)
 if([Convert]::ToHexString([IO.File]::ReadAllBytes($export))-cne$expectedHex){throw 'Changed media differs outside the independent LBA0 write.'}
 if([Convert]::ToHexString([IO.File]::ReadAllBytes($restored))-cne$originalHex){throw 'Restoring the original track did not restore all input container bytes.'}
 if([Convert]::ToHexString([IO.File]::ReadAllBytes($redone))-cne$expectedHex){throw 'Redo did not reproduce the independent changed-media bytes.'}
 if((Get-Item -LiteralPath $failed).Length-ne0){throw 'Rejected media export wrote or published partial container bytes.'}
 $rawEvidence=Read-FARaw $raw;$invalidRawEvidence=Read-FARaw $invalidRaw
 $originals=[ordered]@{sourceZipSha256After=(Get-FAHash $sourceZip);backupSha256After=(Get-FAHash $backup);privateSha256After=(Get-FAHash $private)}
 if($originals.sourceZipSha256After-ne$sourceBefore-or$originals.backupSha256After-ne$backupBefore-or$originals.privateSha256After-ne$privateBefore){throw 'Final original, backup or private input fingerprint changed.'}
 $originals|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'asset-after.json')
 $result=[ordered]@{passed=$true;checks=[long]$checks.Groups[1].Value;fingerprintsMatch=$true
  zipCrcExitCode=$crcExit;completeZipBackupMatches=$true;sourceAndPrivateUnchanged=$true
  sourceZip=$sourceZip;sourceZipSha256=$sourceBefore;backup=$backup;backupSha256=$backupBefore
  private=$private;privateSha256=$privateBefore;export=$export;exportSha256=(Get-FAHash $export)
  restored=$restored;restoredSha256=(Get-FAHash $restored);redone=$redone;redoneSha256=(Get-FAHash $redone)
  changedMatchesIndependentBytes=$true;restoredMatchesOriginal=$true;redoneMatchesChanged=$true
  rejectedExportEmpty=$true;rawFlux=$rawEvidence;invalidRawFlux=$invalidRawEvidence
  childExited=$p.HasExited;exitCode=$p.ExitCode;elapsedSeconds=$watch.Elapsed.TotalSeconds;work=$work;output=$stdout.Trim()}
 $json=$result|ConvertTo-Json -Depth 6;[IO.File]::WriteAllText((Join-Path $work 'result.json'),$json);$json
} catch {
 $failure=$_.Exception.Message
 if($started-and-not$p.HasExited){$p.Kill($true);$p.WaitForExit()}
 if($stdoutTask){[IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdoutTask.GetAwaiter().GetResult())}
 if($stderrTask){[IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderrTask.GetAwaiter().GetResult())}
 $sourceUnchanged=$null;$backupMatches=$null;$privateUnchanged=$null
 if($sourceBefore){try{$sourceUnchanged=((Get-FAHash $sourceZip)-eq$sourceBefore)}catch{$sourceUnchanged=$false}}
 if($backupBefore){try{$backupMatches=((Get-FAHash $backup)-eq$backupBefore)}catch{$backupMatches=$false}}
 if($privateBefore){try{$privateUnchanged=((Get-FAHash $private)-eq$privateBefore)}catch{$privateUnchanged=$false}}
 [ordered]@{passed=$false;stage=$stage;error=$failure;sourceUnchanged=$sourceUnchanged
  backupMatches=$backupMatches;privateUnchanged=$privateUnchanged;work=$work}|ConvertTo-Json|
  Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
} finally {
 if($p){if($started-and-not$p.HasExited){$p.Kill($true);$p.WaitForExit()};$p.Dispose()}
 $watch.Stop()
}
