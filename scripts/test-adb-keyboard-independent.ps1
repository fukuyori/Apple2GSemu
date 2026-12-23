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
$info.ArgumentList.Add('tests/adb-keyboard-independent.fs')
$files = @(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files += Get-Item (Join-Path $root 'tests/adb-keyboard-independent.fs'), $PSCommandPath, $info.FileName
function Get-AdbKeyboardIndependentFingerprints {
    @($files | Sort-Object FullName | ForEach-Object {
        [ordered]@{ file = [IO.Path]::GetRelativePath($root, $_.FullName); sha256 = (Get-FileHash -LiteralPath $_.FullName).Hash }
    })
}
$romPath = Join-Path $root 'roms/341s0345.bin'
$romHash = (Get-FileHash -LiteralPath $romPath).Hash
if ((Get-Item -LiteralPath $romPath).Length -ne 3072 -or $romHash -ne '3AFBE899E4B4DE8013BAC5AF45CF5EE7ED7E3513F3D303FE4AD798E318964B7C') { throw 'Selected MCU firmware fingerprint mismatch.' }
$files += Get-Item -LiteralPath $romPath
$before = @(Get-AdbKeyboardIndependentFingerprints)
$process = [Diagnostics.Process]::new()
$process.StartInfo = $info
try {
    [void]$process.Start()
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()
    if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
        $process.Kill($true)
        $process.WaitForExit()
        throw 'AdbKeyboardIndependent test timed out.'
    }
    $stdout = $stdoutTask.GetAwaiter().GetResult()
    $stderr = $stderrTask.GetAwaiter().GetResult()
    $after = @(Get-AdbKeyboardIndependentFingerprints)
    if (($before | ConvertTo-Json -Compress) -ne ($after | ConvertTo-Json -Compress)) { throw 'AdbKeyboardIndependent test inputs changed during execution.' }
    if ($process.ExitCode -ne 0 -or -not $stdout.Contains('ADB-KEYBOARD-INDEPENDENT-PASS') -or $stderr.Trim()) {
        throw "AdbKeyboardIndependent test failed (exit=$($process.ExitCode)).`n$stdout`n$stderr"
    }
    [ordered]@{ romSha256 = $romHash; sigma = $info.FileName; sha256 = (Get-FileHash -LiteralPath $info.FileName).Hash; fingerprintsMatch = $true; output = $stdout.Trim() } | ConvertTo-Json
} finally { $process.Dispose() }
