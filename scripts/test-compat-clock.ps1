#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma = 'sigma', [ValidateRange(1,120)][int]$TimeoutSeconds = 15)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$outputs = @()
foreach ($case in @('compat-clock','timing-optimization')) {
$info = [Diagnostics.ProcessStartInfo]::new()
$info.FileName = (Get-Command $Sigma -ErrorAction Stop).Source
$info.WorkingDirectory = $root
$info.UseShellExecute = $false
$info.CreateNoWindow = $true
$info.RedirectStandardOutput = $true
$info.RedirectStandardError = $true
$info.ArgumentList.Add("tests/$case.fs")
$process = [Diagnostics.Process]::new()
$process.StartInfo = $info
try {
    [void]$process.Start()
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()
    if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
        $process.Kill($true)
        $process.WaitForExit()
        throw "Clock test $case timed out."
    }
    $stdout = $stdoutTask.GetAwaiter().GetResult()
    $stderr = $stderrTask.GetAwaiter().GetResult()
    $marker = "$($case.ToUpperInvariant())-PASS"
    if ($process.ExitCode -ne 0 -or -not $stdout.Contains($marker) -or $stderr.Trim()) {
        throw "Clock test $case failed (exit=$($process.ExitCode)).`n$stdout`n$stderr"
    }
    $outputs += $stdout.Trim()
} finally { $process.Dispose() }
}
[ordered]@{ sigma=$info.FileName; sha256=(Get-FileHash -LiteralPath $info.FileName).Hash; output=($outputs -join [Environment]::NewLine) } | ConvertTo-Json
