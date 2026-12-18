#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma = '', [ValidateRange(3,15)][int]$Trials = 5,
      [ValidateRange(1,120)][int]$TimeoutSeconds = 30)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Sigma) { $Sigma = Join-Path $root 'build/sigma-release/bin/sigma.exe' }
$exe = (Get-Command $Sigma -ErrorAction Stop).Source
function Get-SourceHashes {
    Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs' |
        Sort-Object FullName | ForEach-Object {
            [ordered]@{ file = [IO.Path]::GetRelativePath($root,$_.FullName); sha256 = (Get-FileHash $_.FullName).Hash }
        }
}
$sourceBefore = @(Get-SourceHashes)
$runs = @()
for ($trial = 0; $trial -le $Trials; $trial++) {
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $exe
    $info.WorkingDirectory = $root
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.ArgumentList.Add('tests/perf/cpu.fs')
    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $info
    try {
        [void]$process.Start()
        $outTask = $process.StandardOutput.ReadToEndAsync()
        $errTask = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            $process.Kill($true); $process.WaitForExit(); throw 'CPU measurement timeout.'
        }
        $stdout = $outTask.GetAwaiter().GetResult()
        $stderr = $errTask.GetAwaiter().GetResult()
        if ($process.ExitCode -ne 0 -or $stderr.Trim() -or -not $stdout.Contains('CPU-PERF-PASS')) {
            throw "CPU benchmark failed: $stdout`n$stderr"
        }
        $matches = [regex]::Matches($stdout, '(?m)^PERF ([\w-]+) (\d+) (\d+) (\d+)')
        if ($matches.Count -ne 4) { throw "Expected 4 benchmark results: $stdout" }
        if ($trial -eq 0) { continue } # excluded warmup process
        foreach ($m in $matches) {
            $us = [long]$m.Groups[4].Value
            if ($us -le 0) { throw 'Invalid elapsed time.' }
            $runs += [pscustomobject]@{ trial = $trial; name = $m.Groups[1].Value
                instructions = [long]$m.Groups[2].Value; logicalCycles = [long]$m.Groups[3].Value
                elapsedUs = $us; elapsedSeconds = $us / 1000000.0
                cyclesPerSecond = [long]$m.Groups[3].Value * 1000000.0 / $us }
        }
    } finally { $process.Dispose() }
}
$sourceAfter = @(Get-SourceHashes)
if (($sourceBefore | ConvertTo-Json -Compress) -ne ($sourceAfter | ConvertTo-Json -Compress)) {
    throw 'CPU source changed during measurement; retry after implementation stabilizes.'
}
$summary = @($runs | Group-Object name | ForEach-Object {
    $values = @($_.Group.cyclesPerSecond | Sort-Object)
    $mid = [int][Math]::Floor($values.Count / 2)
    $median = if ($values.Count % 2) { $values[$mid] } else { ($values[$mid-1] + $values[$mid]) / 2 }
    [ordered]@{ name = $_.Name; medianCyclesPerSecond = $median
        minCyclesPerSecond = $values[0]; maxCyclesPerSecond = $values[-1]
        reachesLogicalLowerBound = $(if ($_.Group[0].instructions -gt 0) { $median -ge 2800000 } else { $null }) }
})
$report = [ordered]@{
    time = [DateTimeOffset]::Now.ToString('o'); sigma = $exe
    sigmaSha256 = (Get-FileHash $exe).Hash
    gitHead = (& git -C $root rev-parse HEAD)
    gitStatus = @(& git -C $root status --short)
    sourceHashes = $sourceBefore
    os = [Environment]::OSVersion.VersionString
    cpu = (Get-CimInstance Win32_Processor | Select-Object -ExpandProperty Name)
    excludedWarmupProcesses = 1; trials = $Trials; logicalLowerBound = 2800000
    timing = 'Forth UTIME elapsed; setup/startup excluded; no scheduled device events; injected tick cost=1'
    runs = $runs; summary = $summary
}
$outputDir = Join-Path $root 'build'
[void][IO.Directory]::CreateDirectory($outputDir)
$json = $report | ConvertTo-Json -Depth 8
[IO.File]::WriteAllText((Join-Path $outputDir 'cpu-performance.json'), $json)
$json
