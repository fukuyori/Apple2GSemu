#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma = '', [ValidateRange(1,180)][int]$TimeoutSeconds = 60)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Sigma) { $Sigma = 'sigma' }
$info = [Diagnostics.ProcessStartInfo]::new()
$info.FileName = (Get-Command $Sigma -ErrorAction Stop).Source
$info.WorkingDirectory = $root
$info.UseShellExecute = $false
$info.CreateNoWindow = $true
$info.RedirectStandardOutput = $true
$info.RedirectStandardError = $true
$info.ArgumentList.Add('tests/doc-mix.fs')
$files = @(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files += Get-Item (Join-Path $root 'tests/doc-mix.fs'), $PSCommandPath, $info.FileName
function Get-DocMixFingerprints {
    @($files | Sort-Object FullName | ForEach-Object {
        [ordered]@{ file = [IO.Path]::GetRelativePath($root, $_.FullName); sha256 = (Get-FileHash -LiteralPath $_.FullName).Hash }
    })
}
$before = @(Get-DocMixFingerprints)
$process = [Diagnostics.Process]::new()
$process.StartInfo = $info
try {
    [void]$process.Start()
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()
    if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
        $process.Kill($true)
        $process.WaitForExit()
        throw 'DOC mix test timed out.'
    }
    $stdout = $stdoutTask.GetAwaiter().GetResult()
    $stderr = $stderrTask.GetAwaiter().GetResult()
    $after = @(Get-DocMixFingerprints)
    if (($before | ConvertTo-Json -Compress) -ne ($after | ConvertTo-Json -Compress)) { throw 'DOC mix test inputs changed during execution.' }
    if ($process.ExitCode -ne 0 -or -not $stdout.Contains('DOC-MIX-PASS') -or $stderr.Trim()) {
        throw "DOC mix test failed (exit=$($process.ExitCode)).`n$stdout`n$stderr"
    }
    # The table in the source against the formula it was made from.
    $match = [regex]::Match($stdout, '(?m)^DOC-LEVELS\s*(.+?)\s*$')
    if (-not $match.Success) { throw 'DOC level table missing.' }
    $table = @($match.Groups[1].Value -split '\s+' | ForEach-Object { [long]$_ })
    if ($table.Count -ne 256 -or $table[0] -ne 0) { throw 'DOC level table has a wrong size or start.' }
    function Get-Conductance([double]$volume) { [Math]::Pow(2.77 * [Math]::Log(1 + [Math]::Exp(($volume - 22.1) / 2.77)), 1.104) }
    foreach ($volume in 1..255) {
        $level = ((Get-Conductance $volume) * 1.0042 / (Get-Conductance 255) - 0.0042) * 65280
        if ([Math]::Abs($table[$volume] - $level) -gt 0.5001) { throw "DOC level $volume is $($table[$volume]), expected $level." }
    }
    $stdout = $stdout.Remove($match.Index, $match.Length)
    [ordered]@{ sigma = $info.FileName; sha256 = (Get-FileHash -LiteralPath $info.FileName).Hash; fingerprintsMatch = $true; output = $stdout.Trim() } | ConvertTo-Json
} finally { $process.Dispose() }
