#requires -Version 7.0
<#
.SYNOPSIS
SHRの行単位処理を、1行ごとにeventを入れる従来処理と照合する。
.DESCRIPTION
生成したmemoryと乱数操作だけを使う。part0はengine単体の全状態、part1はbus経由の操作だけで、IRQの時刻・読取り値・画面を比べる。part2は高速コアで画面へ書くプログラムを動かし、CPUの状態と時刻も比べる。
#>
[CmdletBinding()]
param([string]$Sigma='',[ValidateRange(1,10000)][int]$Cases=25,[ValidateRange(1,600)][int]$TimeoutSeconds=180)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not$Sigma){$Sigma='sigma'}
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$work=Join-Path $root ('build/shr-batch-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/shr-batch.fs'),$PSCommandPath,$exe
function Get-ShrBatchHashes {
 @($files|Sort-Object FullName|ForEach-Object{
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}})|ConvertTo-Json
}
$before=Get-ShrBatchHashes
[IO.File]::WriteAllText((Join-Path $work 'inputs-before.json'),$before)
$watch=[Diagnostics.Stopwatch]::StartNew();$jobs=@()
try {
 foreach($part in 0..7){
  $entry=Join-Path $work "part$part.fs"
  [IO.File]::WriteAllText($entry,": XB-PART $($part%3) ;`n: XB-SEED $($part+1) ;`n: XB-CASES $(if($part%3-eq2){[Math]::Max(1,[int]($Cases/5))}else{$Cases}) ;`nINCLUDE tests/shr-batch.fs`n")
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
  if(-not$job.process.WaitForExit($left)){throw "SHR batch test part $($job.part) timed out. See $work"}
  $stdout=$job.out.GetAwaiter().GetResult();$stderr=$job.err.GetAwaiter().GetResult()
  [IO.File]::WriteAllText((Join-Path $work "part$($job.part).stdout.log"),$stdout)
  [IO.File]::WriteAllText((Join-Path $work "part$($job.part).stderr.log"),$stderr)
  $match=[regex]::Match($stdout,'(?m)^SHR-BATCH-CHECKS (\d+)\s*$')
  if($job.process.ExitCode-ne0-or$stderr.Trim()-or-not$match.Success-or-not$stdout.Contains('SHR-BATCH-PASS')){
   throw "SHR batch test part $($job.part) failed (exit=$($job.process.ExitCode)). See $work"
  }
  $checks+=[long]$match.Groups[1].Value
 }
 $after=Get-ShrBatchHashes
 [IO.File]::WriteAllText((Join-Path $work 'inputs-after.json'),$after)
 if($before-cne$after){throw 'SHR batch test inputs changed.'}
 $json=[ordered]@{passed=$true;fingerprintsMatch=$true;checks=$checks;parts=$jobs.Count
  elapsedSeconds=$watch.Elapsed.TotalSeconds;sigma=$exe;sigmaSha256=(Get-FileHash -LiteralPath $exe).Hash;work=$work}|ConvertTo-Json
 [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json);$json
} catch {
 [ordered]@{passed=$false;error=$_.Exception.Message;work=$work}|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
} finally {
 foreach($job in $jobs){if(-not$job.process.HasExited){$job.process.Kill($true);$job.process.WaitForExit()};$job.process.Dispose()}
}
