#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma = 'sigma', [ValidateRange(1,120)][int]$TimeoutSeconds = 30)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$logDirectory = Join-Path $root 'build/cpu-tests'
New-Item -ItemType Directory -Force $logDirectory | Out-Null
foreach ($case in @('semantics','arithmetic','optimization','bus-order')) {
$info = [System.Diagnostics.ProcessStartInfo]::new()
$info.FileName = (Get-Command $Sigma -ErrorAction Stop).Source
$info.WorkingDirectory = $root
$info.UseShellExecute = $false
$info.CreateNoWindow = $true
$info.RedirectStandardOutput = $true
$info.RedirectStandardError = $true
$info.ArgumentList.Add("tests/cpu/$case.fs")
$process = [System.Diagnostics.Process]::new()
$process.StartInfo = $info
try {
    [void]$process.Start()
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()
    $timedOut = -not $process.WaitForExit($TimeoutSeconds * 1000)
    if ($timedOut) { $process.Kill($true); $process.WaitForExit() }
    $stdout = $stdoutTask.GetAwaiter().GetResult()
    $stderr = $stderrTask.GetAwaiter().GetResult()
    $stdout | Set-Content -LiteralPath (Join-Path $logDirectory "$case.stdout.log") -Encoding utf8
    $stderr | Set-Content -LiteralPath (Join-Path $logDirectory "$case.stderr.log") -Encoding utf8
    $marker = "CPU-$($case.ToUpperInvariant())-PASS"
    if ($timedOut -or $process.ExitCode -ne 0 -or -not $stdout.Contains($marker) -or $stderr.Trim()) {
        throw "CPU tests failed (timeout=$timedOut exit=$($process.ExitCode)). Logs: $logDirectory`n$stdout`n$stderr"
    }
    $stdout
} finally { $process.Dispose() }
}
