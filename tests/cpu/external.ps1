#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma = 'sigma', [ValidateRange(1,100)][int]$SamplesPerFile = 20,
      [ValidatePattern('^[0-9a-f]{40}$')][string]$Revision = '307c63f5673c8c6b861c52f71ddb89212a227480')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$work = Join-Path $root 'build/cpu-external'
New-Item -ItemType Directory -Force $work | Out-Null
$repo = 'https://raw.githubusercontent.com/SingleStepTests/65816'
$revision = $Revision
$licensePath = Join-Path $work 'LICENCE'
Invoke-WebRequest "$repo/$revision/LICENCE" -OutFile $licensePath
if ((Get-Content -LiteralPath $licensePath -Raw) -notmatch 'The MIT License') { throw 'External test license was not recognized.' }
$code = [Text.StringBuilder]::new()
[void]$code.AppendLine('INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL')
[void]$code.AppendLine('VARIABLE EXT-FAIL VARIABLE EXT-CASE')
[void]$code.AppendLine(': EXT= 2DUP <> IF ." EXTERNAL mismatch case/actual/expected " EXT-CASE @ . SWAP . . CR 1 EXT-FAIL +! ELSE 2DROP THEN ;')
[void]$code.AppendLine('GS-BUS-TEST-RAM CPU-POWER-ON')
$manifest = @()
$caseNumber = 0
foreach ($file in @('69.n.json','e9.n.json','b2.e.json','b2.n.json','22.e.json','fc.e.json')) {
    $target = Join-Path $work $file
    Invoke-WebRequest "$repo/$revision/v1/$file" -OutFile $target
    $vectors = Get-Content -LiteralPath $target -Raw | ConvertFrom-Json
    $selected = @($vectors | Select-Object -First $SamplesPerFile)
    foreach ($vector in $selected) {
        $caseNumber++
        [void]$code.AppendLine("$caseNumber EXT-CASE ! 0 GS-WAIT ! 0 GS-STOP ! 0 GS-IRQ ! 0 GS-NMI ! 0 GS-ABORT !")
        foreach ($register in @('a','x','y','s','d','dbr','pbr','pc','p','e')) {
            [void]$code.AppendLine("$($vector.initial.$register) GS-$($register.ToUpperInvariant()) !")
        }
        # The generator permits garbage in the physically forced emulation S high byte.
        [void]$code.AppendLine('CPU-NORMALIZE')
        foreach ($pair in $vector.initial.ram) { [void]$code.AppendLine("$($pair[1]) $($pair[0]) GS-BUS-POKE") }
        [void]$code.AppendLine('CPU-STEP')
        foreach ($register in @('a','x','y','s','d','dbr','pbr','pc','p','e')) {
            [void]$code.AppendLine("GS-$($register.ToUpperInvariant()) @ $($vector.final.$register) EXT=")
        }
        foreach ($pair in $vector.final.ram) { [void]$code.AppendLine("$($pair[0]) GS-BUS-PEEK $($pair[1]) EXT=") }
    }
    $manifest += [ordered]@{ file=$file; samples=$selected.Count; sha256=(Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash }
}
[void]$code.AppendLine(': EXT-DONE EXT-FAIL @ 0= IF ." CPU-EXTERNAL-PASS" CR ELSE ." CPU-EXTERNAL-FAIL " EXT-FAIL @ . CR THEN ; EXT-DONE BYE')
$forthPath = Join-Path $work 'vectors.fs'
$code.ToString() | Set-Content -LiteralPath $forthPath -Encoding utf8
[ordered]@{ revision=$revision; license='MIT, Thomas Harte et al'; cases=$caseNumber; files=$manifest } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $work 'manifest.json')
$info = [Diagnostics.ProcessStartInfo]::new()
$info.FileName = (Get-Command $Sigma -ErrorAction Stop).Source
$info.WorkingDirectory = $root
$info.UseShellExecute = $false
$info.CreateNoWindow = $true
$info.RedirectStandardOutput = $true
$info.RedirectStandardError = $true
$info.ArgumentList.Add($forthPath)
$process = [Diagnostics.Process]::new()
$process.StartInfo = $info
try {
    [void]$process.Start()
    $outTask = $process.StandardOutput.ReadToEndAsync()
    $errTask = $process.StandardError.ReadToEndAsync()
    $timedOut = -not $process.WaitForExit(60000)
    if ($timedOut) { $process.Kill($true); $process.WaitForExit() }
    $stdout = $outTask.GetAwaiter().GetResult()
    $stderr = $errTask.GetAwaiter().GetResult()
    $stdout | Set-Content -LiteralPath (Join-Path $work 'stdout.log')
    $stderr | Set-Content -LiteralPath (Join-Path $work 'stderr.log')
    if ($timedOut -or $process.ExitCode -ne 0 -or $stderr.Trim() -or -not $stdout.Contains('CPU-EXTERNAL-PASS')) { throw "External CPU vectors failed. See $work`n$stdout`n$stderr" }
    "External CPU vectors passed: $caseNumber cases; revision=$revision"
} finally { $process.Dispose() }
