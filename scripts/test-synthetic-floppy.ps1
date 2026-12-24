#requires -Version 7.0
<#
.SYNOPSIS
合成媒体で、IWMの磁束読取りと書込み・route・保全を検査する。
.DESCRIPTION
ROM・OS・windowは使わない。既存Sigmaと全入力の指紋、専用子process終了を記録する。
#>
[CmdletBinding()]
param([string]$Sigma='', [ValidateRange(1,180)][int]$TimeoutSeconds=60)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not$Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$work=Join-Path $root ('build/synthetic-floppy-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/synthetic-floppy.fs'),$PSCommandPath,$exe
function Get-SyntheticFloppyHashes {
 @($files|Sort-Object FullName|ForEach-Object{
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
 })
}
$before=@(Get-SyntheticFloppyHashes)
$before|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs-before.json')
$info=[Diagnostics.ProcessStartInfo]::new()
$info.FileName=$exe;$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.ArgumentList.Add('-m128M');$info.ArgumentList.Add('tests/synthetic-floppy.fs')
$p=[Diagnostics.Process]::new();$p.StartInfo=$info
$watch=[Diagnostics.Stopwatch]::StartNew()
$stdoutTask=$null;$stderrTask=$null;$started=$false
try {
 [void]$p.Start();$started=$true
 [ordered]@{pid=$p.Id;executable=$exe;arguments=@('-m128M','tests/synthetic-floppy.fs')}|
  ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'process.json')
 $stdoutTask=$p.StandardOutput.ReadToEndAsync();$stderrTask=$p.StandardError.ReadToEndAsync()
 if(-not$p.WaitForExit($TimeoutSeconds*1000)){
  $p.Kill($true);$p.WaitForExit();throw 'Synthetic floppy test timed out.'
 }
 $stdout=$stdoutTask.GetAwaiter().GetResult();$stderr=$stderrTask.GetAwaiter().GetResult()
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
 [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
 $after=@(Get-SyntheticFloppyHashes)
 $after|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs-after.json')
 if(($before|ConvertTo-Json -Compress)-ne($after|ConvertTo-Json -Compress)){throw 'Synthetic floppy test inputs changed.'}
 $checks=[regex]::Match($stdout,'(?m)^SYNTHETIC-FLOPPY-CHECKS (\d+)\s*$')
 if($p.ExitCode-ne0-or$stderr.Trim()-or-not$checks.Success-or-not$stdout.Contains('SYNTHETIC-FLOPPY-PASS')){
  throw "Synthetic floppy test failed (exit=$($p.ExitCode)). See $work"
 }
 $result=[ordered]@{passed=$true;fingerprintsMatch=$true;checks=[long]$checks.Groups[1].Value
  childExited=$p.HasExited;exitCode=$p.ExitCode;elapsedSeconds=$watch.Elapsed.TotalSeconds
  sigma=$exe;sigmaSha256=(Get-FileHash -LiteralPath $exe).Hash;work=$work;output=$stdout.Trim()}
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
