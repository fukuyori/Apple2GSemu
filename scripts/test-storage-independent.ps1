#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma = '', [ValidateRange(1,180)][int]$TimeoutSeconds = 60)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$work=Join-Path $root ('build/storage-independent/'+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$image=Join-Path $work 'replacement.2mg'
$bytes=[byte[]]::new(1600)
[Text.Encoding]::ASCII.GetBytes('2IMGSIT1').CopyTo($bytes,0)
[BitConverter]::GetBytes([uint16]64).CopyTo($bytes,8)
[BitConverter]::GetBytes([uint16]1).CopyTo($bytes,10)
[BitConverter]::GetBytes([uint32]1).CopyTo($bytes,12)
[BitConverter]::GetBytes([uint32]3).CopyTo($bytes,20)
[BitConverter]::GetBytes([uint32]64).CopyTo($bytes,24)
[BitConverter]::GetBytes([uint32]1536).CopyTo($bytes,28)
for($block=0;$block -lt 3;$block++){for($i=0;$i -lt 512;$i++){$bytes[64+$block*512+$i]=(41+$block*61+$i*13+($i -shr 8)*19)-band 255}}
[IO.File]::WriteAllBytes($image,$bytes)
$program=Join-Path $work 'run.fs'
$forth=@"
: SI-REPLACEMENT-PATH S" $($image.Replace('\','/'))" ;
INCLUDE tests/storage-independent.fs
"@
[IO.File]::WriteAllText($program,$forth)
if (-not $Sigma) { $Sigma = Join-Path $root 'build/sigma-release/bin/sigma.exe' }
$info = [Diagnostics.ProcessStartInfo]::new()
$info.FileName = (Get-Command $Sigma -ErrorAction Stop).Source
$info.WorkingDirectory = $root
$info.UseShellExecute = $false
$info.CreateNoWindow = $true
$info.RedirectStandardOutput = $true
$info.RedirectStandardError = $true
$info.ArgumentList.Add($program)
$files = @(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files += Get-Item (Join-Path $root 'tests/storage-independent.fs'), $PSCommandPath, $info.FileName, $program, $image
function Get-StorageIndependentFingerprints {
    @($files | Sort-Object FullName | ForEach-Object {
        [ordered]@{ file = [IO.Path]::GetRelativePath($root, $_.FullName); sha256 = (Get-FileHash -LiteralPath $_.FullName).Hash }
    })
}
$before = @(Get-StorageIndependentFingerprints)
$process = [Diagnostics.Process]::new()
$process.StartInfo = $info
try {
    [void]$process.Start()
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()
    if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
        $process.Kill($true)
        $process.WaitForExit()
        throw 'Storage independent test timed out.'
    }
    $stdout = $stdoutTask.GetAwaiter().GetResult()
    $stderr = $stderrTask.GetAwaiter().GetResult()
    $after = @(Get-StorageIndependentFingerprints)
    if (($before | ConvertTo-Json -Compress) -ne ($after | ConvertTo-Json -Compress)) { throw 'Storage independent test inputs changed during execution.' }
    if ($process.ExitCode -ne 0 -or -not $stdout.Contains('STORAGE-INDEPENDENT-PASS') -or $stderr.Trim()) {
        throw "Storage independent test failed (exit=$($process.ExitCode)).`n$stdout`n$stderr"
    }
    [ordered]@{ sigma = $info.FileName; sha256 = (Get-FileHash -LiteralPath $info.FileName).Hash; fingerprintsMatch = $true; output = $stdout.Trim(); work = $work } | ConvertTo-Json
} finally { $process.Dispose() }
