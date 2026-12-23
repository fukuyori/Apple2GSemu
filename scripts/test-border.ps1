#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma = '', [ValidateRange(1,60)][int]$TimeoutSeconds = 30)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Sigma) { $Sigma = Join-Path $root 'build/sigma-release/bin/sigma.exe' }
$info = [Diagnostics.ProcessStartInfo]::new()
$info.FileName = (Get-Command $Sigma -ErrorAction Stop).Source
$info.WorkingDirectory = $root
$info.UseShellExecute = $false
$info.CreateNoWindow = $true
$info.RedirectStandardOutput = $true
$info.RedirectStandardError = $true
$info.ArgumentList.Add('tests/border.fs')
$files = @(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files += Get-Item (Join-Path $root 'tests/border.fs'), $PSCommandPath, $info.FileName
function Get-BorderFingerprints {
 @($files | Sort-Object FullName | ForEach-Object {
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
 })
}
$before = @(Get-BorderFingerprints)
$process = [Diagnostics.Process]::new()
$process.StartInfo = $info
try {
 [void]$process.Start()
 $stdoutTask=$process.StandardOutput.ReadToEndAsync()
 $stderrTask=$process.StandardError.ReadToEndAsync()
 if (-not $process.WaitForExit($TimeoutSeconds*1000)) {
  $process.Kill($true); $process.WaitForExit(); throw 'Border test timed out.'
 }
 $stdout=$stdoutTask.GetAwaiter().GetResult()
 $stderr=$stderrTask.GetAwaiter().GetResult()
 $after=@(Get-BorderFingerprints)
 if (($before|ConvertTo-Json -Compress) -ne ($after|ConvertTo-Json -Compress)) {throw 'Border test inputs changed during execution.'}
 if ($process.ExitCode -ne 0 -or -not $stdout.Contains('BORDER-PASS') -or $stderr.Trim()) {
  throw "Border test failed (exit=$($process.ExitCode)).`n$stdout`n$stderr"
 }
 [ordered]@{sigma=$info.FileName;sha256=(Get-FileHash -LiteralPath $info.FileName).Hash;fingerprintsMatch=$true;output=$stdout.Trim()}|ConvertTo-Json
} finally { $process.Dispose() }
