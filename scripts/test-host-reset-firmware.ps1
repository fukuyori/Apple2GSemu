#requires -Version 7.0
<#
.SYNOPSIS
実MCUのresetSysを通常GLU経路へ送り、本体resetの保持・解除を画面なしで検査する。
.DESCRIPTION
選定ROM01とMCU firmwareを読み取り専用でロードする。MCU RAMやportをパッチしない。
既存Sigmaを使用し、主CPUの通常命令は実行せずreset vectorのfetchを確認する。
.PARAMETER TimeoutSeconds
専用子processの実時間上限。仮想時間のphase上限はfixture側でも検査する。
#>
[CmdletBinding()]
param([string]$Sigma='', [string]$Rom='roms/ROM',
      [string]$McuRom='roms/341s0345.bin',
      [ValidateRange(1,180)][int]$TimeoutSeconds=60)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not $Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
function Resolve-ResetAsset([string]$Path,[long]$Size,[string]$Hash) {
    $full=if([IO.Path]::IsPathRooted($Path)){$Path}else{Join-Path $root $Path}
    $full=(Resolve-Path -LiteralPath $full).Path
    if($full -match '["\r\n]'){throw 'ROM path cannot contain quotes or newlines.'}
    if((Get-Item -LiteralPath $full).Length-ne$Size-or(Get-FileHash -LiteralPath $full).Hash-ne$Hash){
        throw 'Host reset firmware test requires the selected ROM01 and MCU images.'
    }
    return $full
}
$romPath=Resolve-ResetAsset $Rom 131072 '34CD454C6201BFD26839D6ACE2FF6B1231E09D6279E49B4890311756DC3825FB'
$mcuPath=Resolve-ResetAsset $McuRom 3072 '3AFBE899E4B4DE8013BAC5AF45CF5EE7ED7E3513F3D303FE4AD798E318964B7C'
$work=Join-Path $root ('build/host-reset-firmware-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$program=Join-Path $work 'run.fs'
$forth=@"
INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL
INCLUDE src/mcu.fs
VARIABLE HF-FILE
: HF-LOAD
S" $($romPath.Replace('\','/'))" R/O BIN OPEN-FILE THROW HF-FILE !
GS-ROM 131072 HF-FILE @ READ-FILE THROW 131072 <> IF -4863 THROW THEN
HF-FILE @ CLOSE-FILE THROW
S" $($mcuPath.Replace('\','/'))" R/O BIN OPEN-FILE THROW HF-FILE !
GS-MCU-ROM 3072 HF-FILE @ READ-FILE THROW 3072 <> IF -4863 THROW THEN
HF-FILE @ CLOSE-FILE THROW ; HF-LOAD
INCLUDE tests/host-reset-firmware.fs
"@
[IO.File]::WriteAllText($program,$forth)
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/host-reset-firmware.fs'),$PSCommandPath,$program,$romPath,$mcuPath,$exe
function Get-ResetFirmwareHashes {
    @($files|Sort-Object FullName|ForEach-Object{
        [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
    })
}
$before=@(Get-ResetFirmwareHashes)
$before|ConvertTo-Json -Depth 4|Set-Content -LiteralPath (Join-Path $work 'inputs.json')
$info=[Diagnostics.ProcessStartInfo]::new()
$info.FileName=$exe;$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.ArgumentList.Add('-m128M');$info.ArgumentList.Add($program)
$p=[Diagnostics.Process]::new();$p.StartInfo=$info
$stdout='';$stderr='';$failure=$null;$matched=$false
try {
    [void]$p.Start()
    [ordered]@{pid=$p.Id;executable=$exe;program=$program;started=[DateTimeOffset]::Now.ToString('o')}|
        ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'process.json')
    $outTask=$p.StandardOutput.ReadToEndAsync();$errTask=$p.StandardError.ReadToEndAsync()
    if(-not $p.WaitForExit($TimeoutSeconds*1000)){
        $p.Kill($true);$p.WaitForExit();$failure='Host reset firmware test timed out.'
    }
    $stdout=$outTask.GetAwaiter().GetResult();$stderr=$errTask.GetAwaiter().GetResult()
    [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
    [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
    $after=@(Get-ResetFirmwareHashes)
    $matched=($before|ConvertTo-Json -Compress)-eq($after|ConvertTo-Json -Compress)
    if(-not$matched){$failure='Host reset firmware inputs changed during execution.'}
    if(-not$failure-and($p.ExitCode-ne0-or$stderr.Trim()-or-not$stdout.Contains('HOST-RESET-FIRMWARE-PASS'))){
        $failure="Host reset firmware test failed (exit=$($p.ExitCode)). $stdout $stderr"
    }
    $report=[ordered]@{time=[DateTimeOffset]::Now.ToString('o');passed=(-not[bool]$failure)
        fingerprintsMatch=$matched;windowOpened=$false;romSha256=(Get-FileHash -LiteralPath $romPath).Hash
        mcuRomSha256=(Get-FileHash -LiteralPath $mcuPath).Hash;sigmaSha256=(Get-FileHash -LiteralPath $exe).Hash
        error=$failure;output=$stdout.Trim();sourceHashes=$before;work=$work}
    $report|ConvertTo-Json -Depth 5|Set-Content -LiteralPath (Join-Path $work 'result.json')
    if($failure){throw "$failure Work: $work"}
    [ordered]@{passed=$true;fingerprintsMatch=$matched;output=$stdout.Trim();report=(Join-Path $work 'result.json')}|ConvertTo-Json
} finally {
    if($p.Id-and-not$p.HasExited){$p.Kill($true);$p.WaitForExit()}
    $p.Dispose()
}
