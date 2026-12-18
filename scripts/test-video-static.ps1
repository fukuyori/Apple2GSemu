#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma = 'sigma', [ValidateRange(1,120)][int]$TimeoutSeconds = 30)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$logDir = Join-Path $root 'build/video-static-test'
[void][IO.Directory]::CreateDirectory($logDir)
$info = [Diagnostics.ProcessStartInfo]::new()
$info.FileName = (Get-Command $Sigma -ErrorAction Stop).Source
$info.WorkingDirectory = $root
$info.UseShellExecute = $false
$info.CreateNoWindow = $true
$info.RedirectStandardOutput = $true
$info.RedirectStandardError = $true
$info.ArgumentList.Add('tests/video-static.fs')
$process = [Diagnostics.Process]::new()
$process.StartInfo = $info
try {
    [void]$process.Start()
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()
    $timedOut = -not $process.WaitForExit($TimeoutSeconds * 1000)
    if ($timedOut) { $process.Kill($true); $process.WaitForExit() }
    $stdout = $stdoutTask.GetAwaiter().GetResult()
    $stderr = $stderrTask.GetAwaiter().GetResult()
    [IO.File]::WriteAllText((Join-Path $logDir 'stdout.log'), $stdout)
    [IO.File]::WriteAllText((Join-Path $logDir 'stderr.log'), $stderr)
    if ($timedOut) { throw 'Video static test timed out.' }
    if ($process.ExitCode -ne 0 -or -not $stdout.Contains('VIDEO-STATIC-PASS') -or $stderr.Trim()) {
        throw "Video static test failed (exit=$($process.ExitCode)).`n$stdout`n$stderr"
    }
    [ordered]@{ sigma=$info.FileName; sha256=(Get-FileHash -LiteralPath $info.FileName).Hash; output=$stdout.Trim() } | ConvertTo-Json
} finally { $process.Dispose() }
