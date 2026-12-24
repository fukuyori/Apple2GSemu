#requires -Version 7.0
<#
.SYNOPSIS
Check 4-and-4 / 6-and-2 codecs with synthetic independent sector vectors.
.DESCRIPTION
Uses the existing Sigma and private logs only. No ROM, media or window is used.
#>
[CmdletBinding()]
param([string]$Sigma='', [ValidateRange(1,180)][int]$TimeoutSeconds=90)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not$Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$Sigma=(Get-Command $Sigma -ErrorAction Stop).Source
$work=Join-Path $root ('build/gcr-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/gcr.fs'),$PSCommandPath,$Sigma
function Get-GcrHashes {
 @($files|Sort-Object FullName|ForEach-Object {
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
 })
}
$before=@(Get-GcrHashes)
$before|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs.json')
$info=[Diagnostics.ProcessStartInfo]::new()
$info.FileName=$Sigma;$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.ArgumentList.Add('-m128M');$info.ArgumentList.Add('tests/gcr.fs')
$p=[Diagnostics.Process]::new();$p.StartInfo=$info
$started=$false;$out=$null;$err=$null;$watch=[Diagnostics.Stopwatch]::StartNew()
try {
 [void]$p.Start();$started=$true
 [ordered]@{pid=$p.Id;executable=$Sigma;arguments=@('-m128M','tests/gcr.fs')}|
  ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'process.json')
 $out=$p.StandardOutput.ReadToEndAsync();$err=$p.StandardError.ReadToEndAsync()
 if(-not$p.WaitForExit($TimeoutSeconds*1000)){$p.Kill($true);$p.WaitForExit();throw 'GCR codec test timed out.'}
 $stdout=$out.GetAwaiter().GetResult();$stderr=$err.GetAwaiter().GetResult()
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
 [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
 $after=@(Get-GcrHashes)
 $after|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs-after.json')
 if(($before|ConvertTo-Json -Compress)-ne($after|ConvertTo-Json -Compress)){throw 'GCR codec inputs changed.'}
 $count=[regex]::Match($stdout,'(?m)^GCR-CHECKS (\d+)\s*$')
 if($p.ExitCode-ne0-or$stderr.Trim()-or-not$count.Success-or-not$stdout.Contains('GCR-PASS')-or$stdout.Contains('GCR-ERROR')){
  throw "GCR codec failed (exit=$($p.ExitCode)); see $work"
 }
 $result=[ordered]@{passed=$true;fingerprintsMatch=$true;checks=[long]$count.Groups[1].Value
  childExited=$p.HasExited;elapsedSeconds=$watch.Elapsed.TotalSeconds
  sigmaSha256=(Get-FileHash -LiteralPath $Sigma).Hash;work=$work;output=$stdout.Trim()}
 $json=$result|ConvertTo-Json
 [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json)
 $json
} catch {
 if($started-and-not$p.HasExited){$p.Kill($true);$p.WaitForExit()}
 if($out){[IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$out.GetAwaiter().GetResult())}
 if($err){[IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$err.GetAwaiter().GetResult())}
 [ordered]@{passed=$false;error=$_.Exception.Message;work=$work}|ConvertTo-Json|
  Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
} finally {
 if($started-and-not$p.HasExited){$p.Kill($true);$p.WaitForExit()}
 $watch.Stop();$p.Dispose()
}
