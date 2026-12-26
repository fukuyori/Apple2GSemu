#requires -Version 7.0
<#
.SYNOPSIS
Check the 5.25-inch drive mechanics: head, spindle and write-protect switch.
.DESCRIPTION
Uses the existing Sigma with private logs. No ROM, disk image or window is used.
#>
[CmdletBinding()]
param([string]$Sigma='', [ValidateRange(1,300)][int]$TimeoutSeconds=180)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not$Sigma){$Sigma='sigma'}
$Sigma=(Get-Command $Sigma -ErrorAction Stop).Source
$work=Join-Path $root ('build/floppy525-drive-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/floppy525-drive.fs'),$PSCommandPath,$Sigma
function Get-Floppy525DriveHashes {
 @($files|Sort-Object FullName|ForEach-Object {
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
 })
}
$before=@(Get-Floppy525DriveHashes)
$before|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs.json')
$info=[Diagnostics.ProcessStartInfo]::new()
$info.FileName=$Sigma;$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.ArgumentList.Add('-m128M');$info.ArgumentList.Add('tests/floppy525-drive.fs')
$p=[Diagnostics.Process]::new();$p.StartInfo=$info
$started=$false;$out=$null;$err=$null;$watch=[Diagnostics.Stopwatch]::StartNew()
try {
 [void]$p.Start();$started=$true
 [ordered]@{pid=$p.Id;executable=$Sigma;arguments=@('-m128M','tests/floppy525-drive.fs')}|
  ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'process.json')
 $out=$p.StandardOutput.ReadToEndAsync();$err=$p.StandardError.ReadToEndAsync()
 if(-not$p.WaitForExit($TimeoutSeconds*1000)){$p.Kill($true);$p.WaitForExit();throw 'FLOPPY525 drive test timed out.'}
 $stdout=$out.GetAwaiter().GetResult();$stderr=$err.GetAwaiter().GetResult()
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
 [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
 $after=@(Get-Floppy525DriveHashes)
 $after|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs-after.json')
 if(($before|ConvertTo-Json -Compress)-ne($after|ConvertTo-Json -Compress)){throw 'FLOPPY525 drive inputs changed.'}
 $count=[regex]::Match($stdout,'(?m)^FLOPPY525-DRIVE-CHECKS (\d+)\s*$')
 if($p.ExitCode-ne0-or$stderr.Trim()-or-not$count.Success-or-not$stdout.Contains('FLOPPY525-DRIVE-PASS')-or$stdout.Contains('FLOPPY525-DRIVE-ERROR')){
  throw "FLOPPY525 drive failed (exit=$($p.ExitCode)); see $work"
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
