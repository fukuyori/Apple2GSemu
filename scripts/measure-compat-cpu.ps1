#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma = '', [ValidateRange(3,15)][int]$Trials = 5,
      [ValidateRange(1,120)][int]$TimeoutSeconds = 30,
      [ValidateSet('tests/perf/compat-cpu.fs','tests/perf/mmu-cpu.fs','tests/perf/video-cpu.fs')][string]$Program='tests/perf/compat-cpu.fs',
      [ValidatePattern('^[a-z0-9-]+$')][string]$ReportName='compat-cpu-performance')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Sigma) { $Sigma = Join-Path $root 'build/sigma-release/bin/sigma.exe' }
$exe = (Get-Command $Sigma -ErrorAction Stop).Source
$outDir = Join-Path $root "build/$ReportName"
New-Item -ItemType Directory -Force $outDir | Out-Null
function Get-Fingerprints {
    $files = @(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
    $files += Get-Item (Join-Path $root $Program), (Join-Path $root 'scripts/measure-compat-cpu.ps1')
    @($files | Sort-Object FullName | ForEach-Object {
        [ordered]@{ file=[IO.Path]::GetRelativePath($root,$_.FullName); sha256=(Get-FileHash -LiteralPath $_.FullName).Hash }
    })
}
$before = @(Get-Fingerprints)
$sigmaBefore = (Get-FileHash -LiteralPath $exe).Hash
$headBefore = (& git -C $root rev-parse HEAD)
$statusBefore = @(& git -C $root status --short)
$runs = @()
for ($trial = 0; $trial -le $Trials; $trial++) {
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName=$exe; $info.WorkingDirectory=$root
    $info.UseShellExecute=$false; $info.CreateNoWindow=$true
    $info.RedirectStandardOutput=$true; $info.RedirectStandardError=$true
    $info.ArgumentList.Add($Program)
    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $info
    try {
        [void]$process.Start()
        $outTask=$process.StandardOutput.ReadToEndAsync()
        $errTask=$process.StandardError.ReadToEndAsync()
        $timedOut = -not $process.WaitForExit($TimeoutSeconds*1000)
        if ($timedOut) { $process.Kill($true); $process.WaitForExit() }
        $stdout=$outTask.GetAwaiter().GetResult(); $stderr=$errTask.GetAwaiter().GetResult()
        $stdout | Set-Content -LiteralPath (Join-Path $outDir "trial-$trial.stdout.log")
        $stderr | Set-Content -LiteralPath (Join-Path $outDir "trial-$trial.stderr.log")
        if ($timedOut -or $process.ExitCode -ne 0 -or $stderr.Trim() -or -not $stdout.Contains('COMPAT-CPU-PERF-PASS')) {
            throw "Compatibility benchmark failed trial=$trial timeout=$timedOut exit=$($process.ExitCode). See $outDir`n$stdout`n$stderr"
        }
        $matches=[regex]::Matches($stdout,'(?m)^PERF ([\w-]+) (\d+) (\d+) (\d+) (\d+)')
        if ($matches.Count -ne 5) { throw 'Expected five benchmark results.' }
        if ($trial -eq 0) { continue }
        foreach ($m in $matches) {
            $us=[long]$m.Groups[5].Value
            if ($us -le 0) { throw 'Nonpositive measurement duration.' }
            $cycles=[long]$m.Groups[3].Value; $ticks=[long]$m.Groups[4].Value
            $virtualSeconds=$ticks/(28636363.0/2)
            $runs += [pscustomobject]@{ trial=$trial; name=$m.Groups[1].Value
                instructions=[long]$m.Groups[2].Value; logicalCycles=$cycles; ticks14M=$ticks
                elapsedUs=$us; elapsedSeconds=$us/1000000.0
                logicalCyclesPerSecond=$cycles*1000000.0/$us
                virtualSeconds=$virtualSeconds; virtualToRealRatio=$virtualSeconds*1000000.0/$us }
        }
    } finally { $process.Dispose() }
}
$after=@(Get-Fingerprints)
if (($before | ConvertTo-Json -Compress) -ne ($after | ConvertTo-Json -Compress) -or $sigmaBefore -ne (Get-FileHash -LiteralPath $exe).Hash) {
    throw 'Source, fixture, runner or Sigma binary changed during measurement; report rejected.'
}
function Get-Median($values) {
    $sorted=@($values | Sort-Object); $mid=[int][Math]::Floor($sorted.Count/2)
    if ($sorted.Count%2) { $sorted[$mid] } else { ($sorted[$mid-1]+$sorted[$mid])/2 }
}
$summary=@($runs | Group-Object name | ForEach-Object {
    [ordered]@{ name=$_.Name; medianLogicalCyclesPerSecond=(Get-Median $_.Group.logicalCyclesPerSecond)
        medianVirtualToRealRatio=(Get-Median $_.Group.virtualToRealRatio)
        minVirtualToRealRatio=($_.Group.virtualToRealRatio | Measure-Object -Minimum).Minimum
        maxVirtualToRealRatio=($_.Group.virtualToRealRatio | Measure-Object -Maximum).Maximum
        reachesNominalVirtualSpeed=$(if ($_.Group[0].instructions -gt 0) { (Get-Median $_.Group.virtualToRealRatio) -ge 1 } else { $null }) }
})
$report=[ordered]@{ time=[DateTimeOffset]::Now.ToString('o'); sigma=$exe; sigmaSha256=$sigmaBefore; program=$Program
    headBefore=$headBefore; headAfter=(& git -C $root rev-parse HEAD); statusBefore=$statusBefore; statusAfter=@(& git -C $root status --short)
    fingerprintsBefore=$before; fingerprintsAfter=$after; fingerprintsMatch=$true
    os=[Environment]::OSVersion.VersionString; cpu=(Get-CimInstance Win32_Processor | Select-Object -ExpandProperty Name)
    clock='MAME-reference nominal 28636363/2 Hz; not hardware measurement; no device events'
    excludedWarmupProcesses=1; trials=$Trials; timing='UTIME; setup and process startup excluded'
    runs=$runs; summary=$summary }
$json=$report | ConvertTo-Json -Depth 8
$json | Set-Content -LiteralPath (Join-Path $root "build/$ReportName.json")
$json
