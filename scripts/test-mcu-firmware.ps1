#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma='', [string]$Rom='roms/341s0345.bin',
      [ValidateRange(1,120)][int]$TimeoutSeconds=30)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not $Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$romPath=if([IO.Path]::IsPathRooted($Rom)){$Rom}else{Join-Path $root $Rom}
$romPath=(Resolve-Path -LiteralPath $romPath).Path
if($romPath -match '["\r\n]'){throw 'MCU ROM path cannot contain quotes or newlines.'}
$romHash=(Get-FileHash -LiteralPath $romPath).Hash
if((Get-Item -LiteralPath $romPath).Length -ne 3072 -or
   $romHash -ne '3AFBE899E4B4DE8013BAC5AF45CF5EE7ED7E3513F3D303FE4AD798E318964B7C'){
    throw 'This test requires the selected, fingerprinted 341S0345 MCU firmware.'
}
$work=Join-Path $root 'build/mcu-firmware'
[void][IO.Directory]::CreateDirectory($work)
$program=Join-Path $work 'run.fs'
$forth=@"
INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL
INCLUDE src/mcu/cpu.fs INCLUDE src/adb-glu.fs INCLUDE src/mcu/machine.fs
VARIABLE MF-FILE
: MF-LOAD
S" $($romPath.Replace('\','/'))" R/O OPEN-FILE THROW MF-FILE !
GS-MCU-ROM 3072 MF-FILE @ READ-FILE THROW 3072 <> IF -4641 THROW THEN
MF-FILE @ CLOSE-FILE THROW ; MF-LOAD
INCLUDE tests/mcu/firmware.fs
"@
[IO.File]::WriteAllText($program,$forth)
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/mcu/firmware.fs'),$PSCommandPath,$program,$romPath,$exe
function Get-FirmwareFingerprints {
    @($files | Sort-Object FullName | ForEach-Object {
        [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
    })
}
$before=@(Get-FirmwareFingerprints)
$info=[Diagnostics.ProcessStartInfo]::new()
$info.FileName=$exe;$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true;$info.ArgumentList.Add($program)
$p=[Diagnostics.Process]::new();$p.StartInfo=$info
try{
    [void]$p.Start();$outTask=$p.StandardOutput.ReadToEndAsync();$errTask=$p.StandardError.ReadToEndAsync()
    if(-not $p.WaitForExit($TimeoutSeconds*1000)){$p.Kill($true);$p.WaitForExit();throw 'MCU firmware test timed out.'}
    $stdout=$outTask.GetAwaiter().GetResult();$stderr=$errTask.GetAwaiter().GetResult()
    [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
    [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
    $after=@(Get-FirmwareFingerprints)
    if(($before|ConvertTo-Json -Compress)-ne($after|ConvertTo-Json -Compress)){throw 'MCU firmware test inputs changed during execution.'}
    if($p.ExitCode-ne 0 -or $stderr.Trim() -or -not $stdout.Contains('MCU-FIRMWARE-PASS')){
        throw "MCU firmware test failed (exit=$($p.ExitCode)).`n$stdout`n$stderr"
    }
    $report=[ordered]@{time=[DateTimeOffset]::Now.ToString('o');romSha256=$romHash;
        sigmaSha256=(Get-FileHash -LiteralPath $exe).Hash;fingerprintsMatch=$true;sourceHashes=$before;output=$stdout.Trim()}
    $report|ConvertTo-Json -Depth 5|Set-Content (Join-Path $work 'report.json')
    [ordered]@{romSha256=$romHash;fingerprintsMatch=$true;output=$stdout.Trim();report=(Join-Path $work 'report.json')}|ConvertTo-Json
}finally{$p.Dispose()}
