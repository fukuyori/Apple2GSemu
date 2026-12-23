#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma='', [ValidateRange(1,60)][int]$TimeoutSeconds=30)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not $Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$info=[Diagnostics.ProcessStartInfo]::new()
$info.FileName=(Get-Command $Sigma -ErrorAction Stop).Source
$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.ArgumentList.Add('tests/adb-mouse.fs')
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/adb-mouse.fs'),$PSCommandPath,$info.FileName
function Get-MouseFingerprints {
 @($files|Sort-Object FullName|ForEach-Object {
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
 })
}
$before=@(Get-MouseFingerprints)
$process=[Diagnostics.Process]::new();$process.StartInfo=$info
try {
 [void]$process.Start()
 $outTask=$process.StandardOutput.ReadToEndAsync();$errTask=$process.StandardError.ReadToEndAsync()
 if(-not $process.WaitForExit($TimeoutSeconds*1000)){
  $process.Kill($true);$process.WaitForExit();throw 'ADB mouse test timed out.'
 }
 $stdout=$outTask.GetAwaiter().GetResult();$stderr=$errTask.GetAwaiter().GetResult()
 $after=@(Get-MouseFingerprints)
 if(($before|ConvertTo-Json -Compress)-ne($after|ConvertTo-Json -Compress)){throw 'ADB mouse test inputs changed.'}
 if($process.ExitCode-ne 0 -or -not $stdout.Contains('ADB-MOUSE-PASS') -or $stderr.Trim()){
  throw "ADB mouse test failed (exit=$($process.ExitCode)).`n$stdout`n$stderr"
 }
 [ordered]@{sigma=$info.FileName;fingerprintsMatch=$true;output=$stdout.Trim();fingerprints=$before}|ConvertTo-Json -Depth 4
} finally {$process.Dispose()}
