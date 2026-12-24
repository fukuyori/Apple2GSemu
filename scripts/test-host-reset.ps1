#requires -Version 7.0
<#
.SYNOPSIS
既存Sigmaで本体リセットの合成状態遷移と保持契約を検査する。
.DESCRIPTION
ROM・OS・windowは使わない。実行前後のsource・fixture・runner・Sigma指紋と終了状態を記録する。
#>
[CmdletBinding()]
param([string]$Sigma='', [ValidateRange(1,180)][int]$TimeoutSeconds=90)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not $Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$Sigma=(Get-Command $Sigma -ErrorAction Stop).Source
$work=Join-Path $root ('build/host-reset-'+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/host-reset.fs'),$PSCommandPath,$Sigma
function Get-HostResetHashes {
 @($files|Sort-Object FullName|ForEach-Object {
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
 })
}
$before=@(Get-HostResetHashes)
$before|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs-before.json')
$info=[Diagnostics.ProcessStartInfo]::new()
$info.FileName=$Sigma;$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.ArgumentList.Add('-m128M');$info.ArgumentList.Add('tests/host-reset.fs')
$p=[Diagnostics.Process]::new();$p.StartInfo=$info
$watch=[Diagnostics.Stopwatch]::StartNew()
$stdoutTask=$null;$stderrTask=$null;$started=$false
try {
 [void]$p.Start();$started=$true
 [ordered]@{pid=$p.Id;executable=$Sigma;arguments=@('-m128M','tests/host-reset.fs')}|
  ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'process.json')
 $stdoutTask=$p.StandardOutput.ReadToEndAsync();$stderrTask=$p.StandardError.ReadToEndAsync()
 if(-not $p.WaitForExit($TimeoutSeconds*1000)){
  $p.Kill($true);$p.WaitForExit();throw 'Host reset test timed out.'
 }
 $stdout=$stdoutTask.GetAwaiter().GetResult();$stderr=$stderrTask.GetAwaiter().GetResult()
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
 [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
 $after=@(Get-HostResetHashes)
 $after|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs-after.json')
 if(($before|ConvertTo-Json -Compress)-ne($after|ConvertTo-Json -Compress)){throw 'Host reset test inputs changed.'}
 $checks=[regex]::Match($stdout,'(?m)^HOST-RESET-CHECKS (\d+)\s*$')
 if($p.ExitCode-ne0-or$stderr.Trim()-or-not$stdout.Contains('HOST-RESET-PASS')-or-not$checks.Success-or$stdout.Contains('HOST-RESET-ERROR')){
  throw "Host reset test failed (exit=$($p.ExitCode)). See $work"
 }
 $result=[ordered]@{passed=$true;fingerprintsMatch=$true;checks=[long]$checks.Groups[1].Value
  exitCode=$p.ExitCode;childExited=$p.HasExited;elapsedSeconds=$watch.Elapsed.TotalSeconds
  sigma=$Sigma;sigmaSha256=(Get-FileHash -LiteralPath $Sigma).Hash;work=$work;output=$stdout.Trim()}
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
