#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma = '', [ValidateRange(1,180)][int]$TimeoutSeconds = 60)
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
$info.ArgumentList.Add('tests/adb-keyboard-state-independent.fs')
$files = @(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files += Get-Item (Join-Path $root 'tests/adb-keyboard-state-independent.fs'), $PSCommandPath, $info.FileName
function Get-AdbKeyboardStateIndependentFingerprints {
    @($files | Sort-Object FullName | ForEach-Object {
        [ordered]@{ file = [IO.Path]::GetRelativePath($root, $_.FullName); sha256 = (Get-FileHash -LiteralPath $_.FullName).Hash }
    })
}
$before = @(Get-AdbKeyboardStateIndependentFingerprints)
$process = [Diagnostics.Process]::new()
$process.StartInfo = $info
try {
    [void]$process.Start()
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()
    if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
        $process.Kill($true)
        $process.WaitForExit()
        throw 'AdbKeyboardStateIndependent test timed out.'
    }
    $stdout = $stdoutTask.GetAwaiter().GetResult()
    $stderr = $stderrTask.GetAwaiter().GetResult()
    $after = @(Get-AdbKeyboardStateIndependentFingerprints)
    if (($before | ConvertTo-Json -Compress) -ne ($after | ConvertTo-Json -Compress)) { throw 'AdbKeyboardStateIndependent test inputs changed during execution.' }
    if ($process.ExitCode -ne 0 -or -not $stdout.Contains('ADB-KEYBOARD-STATE-INDEPENDENT-PASS') -or $stderr.Trim()) {
        throw "AdbKeyboardStateIndependent test failed (exit=$($process.ExitCode)).`n$stdout`n$stderr"
    }
    [ordered]@{ sigma = $info.FileName; sha256 = (Get-FileHash -LiteralPath $info.FileName).Hash; fingerprintsMatch = $true; output = $stdout.Trim() } | ConvertTo-Json
} finally { $process.Dispose() }
