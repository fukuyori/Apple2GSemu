#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma = '', [ValidateRange(1,120)][int]$TimeoutSeconds = 15)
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
$info.ArgumentList.Add('tests/langsel.fs')
$process = [Diagnostics.Process]::new()
$process.StartInfo = $info
try {
    [void]$process.Start()
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()
    if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
        $process.Kill($true)
        $process.WaitForExit()
        throw 'LANGSEL test timed out.'
    }
    $stdout = $stdoutTask.GetAwaiter().GetResult()
    $stderr = $stderrTask.GetAwaiter().GetResult()
    if ($process.ExitCode -ne 0 -or -not $stdout.Contains('LANGSEL-PASS') -or $stderr.Trim()) {
        throw "LANGSEL test failed (exit=$($process.ExitCode)).`n$stdout`n$stderr"
    }
    [ordered]@{ sigma=$info.FileName; sha256=(Get-FileHash -LiteralPath $info.FileName).Hash; output=$stdout.Trim() } | ConvertTo-Json
} finally { $process.Dispose() }
