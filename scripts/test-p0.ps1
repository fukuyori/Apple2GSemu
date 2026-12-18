#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma = 'sigma', [ValidateRange(1,60)][int]$TimeoutSeconds = 10)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$exe = (Get-Command $Sigma -ErrorAction Stop).Source
$results = @()
foreach ($case in @('capabilities','tasks')) {
    $info = [System.Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $exe
    $info.WorkingDirectory = $root
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.ArgumentList.Add("tests/p0/$case.fs")
    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $info
    try {
        [void]$process.Start()
        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            $process.Kill($true)
            $process.WaitForExit()
            throw "P0 $case exceeded ${TimeoutSeconds}s."
        }
        $stdout = $stdoutTask.GetAwaiter().GetResult()
        $stderr = $stderrTask.GetAwaiter().GetResult()
        $marker = "P0-$($case.ToUpperInvariant())-PASS"
        if ($process.ExitCode -ne 0 -or -not $stdout.Contains($marker) -or $stderr.Trim()) {
            throw "P0 $case failed (exit=$($process.ExitCode)).`n$stdout`n$stderr"
        }
        $results += [ordered]@{ case = $case; exitCode = $process.ExitCode; output = $stdout.Trim() }
    } finally { $process.Dispose() }
}
[ordered]@{
    time = [DateTimeOffset]::Now.ToString('o')
    sigma = $exe
    sha256 = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
    tests = $results
} | ConvertTo-Json -Depth 5
