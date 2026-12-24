#requires -Version 7.0
<#
.SYNOPSIS
合成循環トラックの時刻列・書込みoverlay・専用形式の保存復元を検査する。
.DESCRIPTION
ROM・実媒体・windowは使わない。生成ファイルは専用buildディレクトリ内だけに作る。
#>
[CmdletBinding()]
param([string]$Sigma='', [ValidateRange(1,180)][int]$TimeoutSeconds=90)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not $Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$Sigma=(Get-Command $Sigma -ErrorAction Stop).Source
$work=Join-Path $root ('build/floppy-track-'+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
function New-FloppyTrackBinary([long]$Period,[long[]]$Offsets,[long]$Count=-1) {
 if($Count-lt0){$Count=$Offsets.Length}
 $stream=[IO.MemoryStream]::new()
 try {
  $magic=[byte[]]::new(8);[Text.Encoding]::ASCII.GetBytes('GSFT1LE').CopyTo($magic,0)
  $stream.Write($magic,0,8)
  foreach($value in @($Period,$Count)+$Offsets){
   $bytes=[BitConverter]::GetBytes([long]$value)
   if(-not[BitConverter]::IsLittleEndian){[Array]::Reverse($bytes)}
   $stream.Write($bytes,0,8)
  }
  return ,$stream.ToArray()
 } finally {$stream.Dispose()}
}
$export=Join-Path $work 'roundtrip.gsft'
# Backend writes only a caller-owned handle to this fresh reservation.
$reservation=[IO.File]::Open($export,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
$reservation.Dispose()
$empty=Join-Path $work 'empty.gsft'
[IO.File]::WriteAllBytes($empty,(New-FloppyTrackBinary 17 @()))
$never=[long]::Parse('4611686018427387904')
$valid=[byte[]](New-FloppyTrackBinary 20 @(3))
$badMagic=[byte[]]$valid.Clone();$badMagic[0]=0
$shortHeader=[byte[]]$valid[0..22]
$shortOffsets=[byte[]](New-FloppyTrackBinary 20 @(3) 2)
$trailing=[byte[]]($valid+[byte]255)
$badVectors=@(
 [pscustomobject]@{name='magic';bytes=$badMagic},
 [pscustomobject]@{name='short-header';bytes=$shortHeader},
 [pscustomobject]@{name='short-offsets';bytes=$shortOffsets},
 [pscustomobject]@{name='period-zero';bytes=(New-FloppyTrackBinary 0 @())},
 [pscustomobject]@{name='period-negative';bytes=(New-FloppyTrackBinary -1 @())},
 [pscustomobject]@{name='period-never';bytes=(New-FloppyTrackBinary $never @())},
 [pscustomobject]@{name='count-capacity';bytes=(New-FloppyTrackBinary 20 @() 131073)},
 [pscustomobject]@{name='unsorted';bytes=(New-FloppyTrackBinary 20 @(11,3))},
 [pscustomobject]@{name='duplicate';bytes=(New-FloppyTrackBinary 20 @(3,3))},
 [pscustomobject]@{name='offset-negative';bytes=(New-FloppyTrackBinary 20 @(-1))},
 [pscustomobject]@{name='offset-period';bytes=(New-FloppyTrackBinary 20 @(20))},
 [pscustomobject]@{name='trailing';bytes=$trailing}
)
$badPaths=@()
foreach($vector in $badVectors){
 $path=Join-Path $work ('bad-'+$vector.name+'.gsft')
 [IO.File]::WriteAllBytes($path,[byte[]]$vector.bytes)
 $badPaths+=$path
}
$program=Join-Path $work 'run.fs'
$lines=[Collections.Generic.List[string]]::new()
$lines.Add(': FTT-EXPORT-PATH S" '+$export.Replace('\','/')+'" ;')
$lines.Add(': FTT-EMPTY-PATH S" '+$empty.Replace('\','/')+'" ;')
$lines.Add($badPaths.Count.ToString()+' CONSTANT FTT-BAD-COUNT')
$lines.Add(': FTT-BAD-PATH CASE')
for($i=0;$i-lt$badPaths.Count;$i++){$lines.Add($i.ToString()+' OF S" '+$badPaths[$i].Replace('\','/')+'" ENDOF')}
$lines.Add('-4919 THROW ENDCASE ;')
$lines.Add('INCLUDE tests/floppy-track.fs')
[IO.File]::WriteAllText($program,($lines-join[Environment]::NewLine))
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/floppy-track.fs'),$PSCommandPath,$Sigma,$program,$empty
$files+=@($badPaths|ForEach-Object {Get-Item -LiteralPath $_})
function Get-FloppyTrackHashes {
 @($files|Sort-Object FullName|ForEach-Object {
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
 })
}
$before=@(Get-FloppyTrackHashes)
$before|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs-before.json')
$info=[Diagnostics.ProcessStartInfo]::new()
$info.FileName=$Sigma;$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.ArgumentList.Add('-m128M');$info.ArgumentList.Add($program)
$p=[Diagnostics.Process]::new();$p.StartInfo=$info
$watch=[Diagnostics.Stopwatch]::StartNew()
$stdoutTask=$null;$stderrTask=$null;$started=$false
try {
 [void]$p.Start();$started=$true
 [ordered]@{pid=$p.Id;executable=$Sigma;arguments=@('-m128M',$program)}|
  ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'process.json')
 $stdoutTask=$p.StandardOutput.ReadToEndAsync();$stderrTask=$p.StandardError.ReadToEndAsync()
 if(-not $p.WaitForExit($TimeoutSeconds*1000)){
  $p.Kill($true);$p.WaitForExit();throw 'Synthetic floppy track test timed out.'
 }
 $stdout=$stdoutTask.GetAwaiter().GetResult();$stderr=$stderrTask.GetAwaiter().GetResult()
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
 [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
 $after=@(Get-FloppyTrackHashes)
 $after|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs-after.json')
 if(($before|ConvertTo-Json -Compress)-ne($after|ConvertTo-Json -Compress)){throw 'Synthetic floppy track test inputs changed.'}
 $checks=[regex]::Match($stdout,'(?m)^FLOPPY-TRACK-CHECKS (\d+)\s*$')
 if($p.ExitCode-ne0-or$stderr.Trim()-or-not$stdout.Contains('FLOPPY-TRACK-PASS')-or-not$checks.Success-or$stdout.Contains('FLOPPY-TRACK-ERROR')){
  throw "Synthetic floppy track test failed (exit=$($p.ExitCode)). See $work"
 }
 $expected=[byte[]](New-FloppyTrackBinary 20 @(0,4,11,18))
 $actual=[IO.File]::ReadAllBytes($export)
 if([Convert]::ToHexString($actual)-cne[Convert]::ToHexString($expected)){throw 'Exported bytes differ from the independent little-endian vector.'}
 $result=[ordered]@{passed=$true;fingerprintsMatch=$true;checks=[long]$checks.Groups[1].Value
  exitCode=$p.ExitCode;childExited=$p.HasExited;elapsedSeconds=$watch.Elapsed.TotalSeconds
  sigma=$Sigma;sigmaSha256=(Get-FileHash -LiteralPath $Sigma).Hash;syntheticFormat='GSFT1LE'
  export=$export;exportSha256=(Get-FileHash -LiteralPath $export).Hash;work=$work;output=$stdout.Trim()}
 $json=$result|ConvertTo-Json
 [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json)
 $json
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
