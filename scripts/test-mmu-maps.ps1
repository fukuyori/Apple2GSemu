#requires -Version 7.0
<#
.SYNOPSIS
設定ごとに保存したメモリ配置を、毎回の作り直しと照合する。
.DESCRIPTION
乱数で切替えを操作し、配置表の全内容を4つの子processで同時に比べる。
#>
[CmdletBinding()]
param([string]$Sigma='',[ValidateRange(1,100000)][int]$Cases=2000,[ValidateRange(1,600)][int]$TimeoutSeconds=180)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not$Sigma){$Sigma='sigma'}
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$work=Join-Path $root ('build/mmu-maps-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/mmu-maps.fs'),$PSCommandPath,$exe
function Get-InputHashes {
 @($files|Sort-Object FullName|ForEach-Object{
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}})|ConvertTo-Json
}
$before=Get-InputHashes
[IO.File]::WriteAllText((Join-Path $work 'inputs-before.json'),$before)
$watch=[Diagnostics.Stopwatch]::StartNew();$jobs=@()
try {
 foreach($part in 1..4){
  $entry=Join-Path $work "part$part.fs"
  $local=if($part%2){'FALSE'}else{'TRUE'}
  [IO.File]::WriteAllText($entry,": MM-SEED $part ;`n: MM-CASES $Cases ;`n: MM-LOCAL $local ;`nINCLUDE tests/mmu-maps.fs`n")
  $info=[Diagnostics.ProcessStartInfo]::new()
  $info.FileName=$exe;$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
  $info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
  $info.ArgumentList.Add('-m256M');$info.ArgumentList.Add($entry)
  $p=[Diagnostics.Process]::Start($info)
  $jobs+=[pscustomobject]@{part=$part;process=$p;out=$p.StandardOutput.ReadToEndAsync();err=$p.StandardError.ReadToEndAsync()}
 }
 $checks=0
 foreach($job in $jobs){
  $left=[Math]::Max(1,$TimeoutSeconds*1000-[int]$watch.ElapsedMilliseconds)
  if(-not$job.process.WaitForExit($left)){throw "MMU maps test part $($job.part) timed out. See $work"}
  $stdout=$job.out.GetAwaiter().GetResult();$stderr=$job.err.GetAwaiter().GetResult()
  [IO.File]::WriteAllText((Join-Path $work "part$($job.part).stdout.log"),$stdout)
  [IO.File]::WriteAllText((Join-Path $work "part$($job.part).stderr.log"),$stderr)
  $match=[regex]::Match($stdout,'(?m)^MMU-MAPS-CHECKS (\d+)\s*$')
  if($job.process.ExitCode-ne0-or$stderr.Trim()-or-not$match.Success-or-not$stdout.Contains('MMU-MAPS-PASS')){
   throw "MMU maps test part $($job.part) failed (exit=$($job.process.ExitCode)). See $work"
  }
  $checks+=[long]$match.Groups[1].Value
 }
 $after=Get-InputHashes
 [IO.File]::WriteAllText((Join-Path $work 'inputs-after.json'),$after)
 if($before-cne$after){throw 'MMU maps test inputs changed.'}
 $json=[ordered]@{passed=$true;fingerprintsMatch=$true;checks=$checks;parts=$jobs.Count
  elapsedSeconds=$watch.Elapsed.TotalSeconds;sigma=$exe;sigmaSha256=(Get-FileHash -LiteralPath $exe).Hash;work=$work}|ConvertTo-Json
 [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json);$json
} catch {
 [ordered]@{passed=$false;error=$_.Exception.Message;work=$work}|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
} finally {
 foreach($job in $jobs){if(-not$job.process.HasExited){$job.process.Kill($true);$job.process.WaitForExit()};$job.process.Dispose()}
}
