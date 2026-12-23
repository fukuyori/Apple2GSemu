#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma = '', [ValidateRange(1,180)][int]$TimeoutSeconds = 90)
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
$info.ArgumentList.Add('tests/mcu/machine.fs')
$files = @('src/mcu/cpu.fs','src/adb-glu.fs','src/mcu/machine.fs', 'tests/mcu/machine.fs')
$before = @($files | ForEach-Object { (Get-FileHash (Join-Path $root $_)).Hash })
$process = [Diagnostics.Process]::new()
$process.StartInfo = $info
try {
    [void]$process.Start()
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()
    if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
        $process.Kill($true)
        $process.WaitForExit()
        throw 'M50740 device test timed out.'
    }
    $stdout = $stdoutTask.GetAwaiter().GetResult()
    $stderr = $stderrTask.GetAwaiter().GetResult()
    $after = @($files | ForEach-Object { (Get-FileHash (Join-Path $root $_)).Hash })
    if (($before -join ',') -ne ($after -join ',')) { throw 'CPU/fixture changed during execution.' }
    if ($process.ExitCode -ne 0 -or -not $stdout.Contains('MCU-DEVICE-PASS') -or $stderr.Trim()) {
        throw "M50740 device test failed (exit=$($process.ExitCode)).`n$stdout`n$stderr"
    }
    [ordered]@{ sigma=$info.FileName; sha256=(Get-FileHash -LiteralPath $info.FileName).Hash; output=$stdout.Trim() } | ConvertTo-Json
} finally { $process.Dispose() }
