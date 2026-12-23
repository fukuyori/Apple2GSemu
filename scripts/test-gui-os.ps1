#requires -Version 7.0
[CmdletBinding()]
param([switch]$RunWindow,[switch]$PrepareOnly,[switch]$WaitForUiGate,[string]$Sigma='',
      [string]$Rom='roms/ROM',[string]$McuRom='roms/341s0345.bin',
      [string]$StorageImage='',[string]$Pram='',
      [ValidateRange(1,100000000)][int]$BootInstructions=30000000,
      [ValidateRange(30,900)][int]$TimeoutSeconds=900)
$ErrorActionPreference='Stop'
if(-not $IsWindows){throw 'This GUI acceptance requires Windows.'}
$root=Split-Path -Parent $PSScriptRoot
if(-not $Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$Sigma=(Get-Command $Sigma -ErrorAction Stop).Source
. (Join-Path $PSScriptRoot 'gui-os-driver.ps1')
Initialize-GuiOsNative
$workRelative='build/gui-os-'+[guid]::NewGuid().ToString('N')
$work=Join-Path $root $workRelative
[void][IO.Directory]::CreateDirectory($work)
$commit=(git -C $root rev-parse HEAD)
if($LASTEXITCODE){throw 'Cannot identify source commit.'}
$archive=Join-Path $work 'source.zip'
git -C $root archive --format=zip --output=$archive $commit src
if($LASTEXITCODE){throw 'Cannot create fixed source archive.'}
[IO.Compression.ZipFile]::ExtractToDirectory($archive,$work)
$sourcePrefix=$workRelative+'/src/'
foreach($file in @(Get-ChildItem (Join-Path $work 'src') -Recurse -File -Filter '*.fs')) {
    [IO.File]::WriteAllText($file.FullName,[IO.File]::ReadAllText($file.FullName).Replace('INCLUDE src/','INCLUDE '+$sourcePrefix))
}
$fixtureOriginal=Join-Path $root 'tests/gui-os.fs'
$fixturePrivate=Join-Path $work 'gui-os.fs'
[IO.File]::WriteAllText($fixturePrivate,[IO.File]::ReadAllText($fixtureOriginal).
    Replace('@@WORK@@',$workRelative).Replace('INCLUDE src/','INCLUDE '+$sourcePrefix))
[IO.File]::WriteAllText((Join-Path $work 'source-commit.txt'),$commit)
$inputs=@($PSCommandPath,$fixtureOriginal,$fixturePrivate,(Join-Path $PSScriptRoot 'gui-os-driver.ps1'),(Join-Path $PSScriptRoot 'trace-rom.ps1'),$Sigma)
function Get-GuiControllerHashes {
    @($inputs|ForEach-Object {[ordered]@{file=[IO.Path]::GetRelativePath($root,$_);sha256=(Get-FileHash -LiteralPath $_).Hash}})
}
$before=@(Get-GuiControllerHashes)
$before|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'controller-inputs.json')
function Invoke-GuiCompile {
    $program=Join-Path $work 'compile.fs'
    $lines=@(
        'INCLUDE '+$sourcePrefix+'apple2gs.fs ALSO GS DEFINITIONS DECIMAL'
        'INCLUDE '+$sourcePrefix+'mcu.fs'
        'INCLUDE tests/rom/diagnostic.fs'
        'INCLUDE '+$workRelative+'/gui-os.fs'
        'DEPTH 0 <> IF -4820 THROW THEN ." GUI-OS-COMPILE-PASS" CR BYE'
    )
    # IF is compile-only: wrap the final check rather than relying on an interpreter extension.
    $lines[-1]=': GO-COMPILE-CHECK DEPTH 0 <> IF -4820 THROW THEN ." GUI-OS-COMPILE-PASS" CR ; GO-COMPILE-CHECK BYE'
    [IO.File]::WriteAllText($program,($lines-join[Environment]::NewLine))
    $info=[Diagnostics.ProcessStartInfo]::new()
    $info.FileName=$Sigma;$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
    $info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
    $info.ArgumentList.Add('-m128M');$info.ArgumentList.Add($program)
    $p=[Diagnostics.Process]::new();$p.StartInfo=$info
    try {
        [void]$p.Start();$stdout=$p.StandardOutput.ReadToEndAsync();$stderr=$p.StandardError.ReadToEndAsync()
        if(-not $p.WaitForExit(30000)){$p.Kill($true);[void]$p.WaitForExit();throw 'GUI fixture compile timed out.'}
        $out=$stdout.GetAwaiter().GetResult();$err=$stderr.GetAwaiter().GetResult()
        if($p.ExitCode-ne0-or$err.Trim()-or-not$out.Contains('GUI-OS-COMPILE-PASS')){throw "GUI fixture compile failed: $out $err"}
        return $out.Trim()
    } finally {$p.Dispose()}
}
$compileOutput=Invoke-GuiCompile
if(-not $RunWindow -and -not $PrepareOnly) {
    $after=@(Get-GuiControllerHashes)
    if(($before|ConvertTo-Json -Compress)-ne($after|ConvertTo-Json -Compress)){throw 'GUI controller inputs changed.'}
    [ordered]@{mode='compile-only';windowOpened=$false;sourceCommit=$commit;fingerprintsMatch=$true;output=$compileOutput;work=$work}|ConvertTo-Json
    return
}
if($RunWindow -and $PrepareOnly){throw 'Choose either -RunWindow or -PrepareOnly.'}
if($RunWindow) {
    if(-not$StorageImage-or-not$Pram){throw '-RunWindow requires explicit -StorageImage and -Pram.'}
    $mediaPath=if([IO.Path]::IsPathRooted($StorageImage)){$StorageImage}else{Join-Path $root $StorageImage}
    if((Get-FileHash -LiteralPath $mediaPath).Hash-ne'D6CCE08A10E70AAD3611ADAFB054C38E338F84A0D55D0E2E53ED9707674119A2'){
        throw 'Menu assertions require the selected System Software 6.0.1 archive.'
    }
    if((Get-FileHash -LiteralPath $Pram).Hash-ne'99026725FDAECABE5364E0B5F47D23535B7CAD60638A3E09235F14A0E763E849'){
        throw 'Menu assertions require the selected tool-verified ROM01 PRAM.'
    }
    if((Get-FileHash -LiteralPath $Sigma).Hash-ne'46F3A203F252163F7CC81562CC7E7CCA529BB10A5241C2B5246F39A2D5F16C82'){
        throw 'Native assertions require the selected Sigma binary.'
    }
}
$runner=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'trace-rom.ps1'))
function Replace-GuiOnce([string]$text,[string]$old,[string]$new) {
    $count=([regex]::Matches($text,[regex]::Escape($old))).Count
    if($count-ne1){throw "Trace composition marker count $count for: $old"}
    return $text.Replace($old,$new)
}
$runner=Replace-GuiOnce $runner 'INCLUDE tests/rom/diagnostic.fs' ('INCLUDE tests/rom/diagnostic.fs'+[Environment]::NewLine+'INCLUDE '+$workRelative+'/gui-os.fs')
$runner=Replace-GuiOnce $runner 'GS-MCU-MACHINE-POWER-ON GS-GLU-ATTACH GS-MCU-SCHEDULER-START' 'GS-MCU-MACHINE-POWER-ON GS-GLU-ATTACH GS-ADB-BUS-ATTACH GS-INPUT-MOUSE-ATTACH GS-MCU-SCHEDULER-START'
$runner=Replace-GuiOnce $runner 'GS-MACHINE-IRQ-SYNC $MaxInstructions RD-RUN THEN' ('GS-MACHINE-IRQ-SYNC $MaxInstructions RD-RUN THEN'+[Environment]::NewLine+'RD-REASON @ 0= IF GO-POST-BOOT THEN')
$waitMarker="if(-not " + '$p.WaitForExit($TimeoutSeconds*1000)){$p.Kill($true);$p.WaitForExit();throw ' + "'ROM diagnostic timed out.'}"
$helper=Join-Path $PSScriptRoot 'gui-os-driver.ps1'
$gateLiteral=if($WaitForUiGate){'$true'}else{'$false'}
$driverCall=@'
try {
 Invoke-GuiOsController -Process $p -Work 'GUI_WORK' -TimeoutSeconds $TimeoutSeconds -WaitForUiGate:GUI_GATE
} catch {
 if(-not $p.HasExited){$p.Kill($true);$p.WaitForExit()}
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$outTask.GetAwaiter().GetResult())
 [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$errTask.GetAwaiter().GetResult())
 throw
}
'@
$driverCall=$driverCall.Replace('GUI_WORK',$work.Replace("'","''")).Replace('GUI_GATE',$gateLiteral)
$runner=Replace-GuiOnce $runner $waitMarker $driverCall
$runner=$runner.Replace('$PSScriptRoot',("'"+$PSScriptRoot.Replace("'","''")+"'"))
$runner=$runner.Replace("'build/rom-diagnostic'",("'"+$workRelative+"/diagnostic'"))
$runner=$runner.Replace('INCLUDE src/','INCLUDE '+$sourcePrefix)
$runner=$runner.Replace("Join-Path " + '$root ' + "'src'",("Join-Path "+'$root '+"'"+$workRelative+"/src'"))
$runner=$runner.Replace('0=instruction limit,1=guest/core exception,2=STP,3=WAI; none proves successful boot','0=bounded boot followed by GUI close,1=fixture/core exception,2=STP,3=WAI')
$runner=Replace-GuiOnce $runner 'No ADB peripherals; IIe keyboard disconnected; external ADB line high; disconnected R-port input=00 (MAME compatibility)' 'Virtual ADB mouse/keyboard attached before boot; owned native window input via public host poll and device delivery; IIe keyboard disconnected'
$runner=Replace-GuiOnce $runner '$ErrorActionPreference=''Stop''' ('$ErrorActionPreference=''Stop'''+[Environment]::NewLine+". '"+$helper.Replace("'","''")+"'")
$privateRunner=Join-Path $work 'trace-gui.ps1'
[IO.File]::WriteAllText($privateRunner,$runner)
$tokens=$null;$parseErrors=$null
[void][Management.Automation.Language.Parser]::ParseFile($privateRunner,[ref]$tokens,[ref]$parseErrors)
if($parseErrors.Count){throw "Composed runner syntax error: $($parseErrors.Message -join '; ')"}
if($PrepareOnly) {
    $after=@(Get-GuiControllerHashes)
    if(($before|ConvertTo-Json -Compress)-ne($after|ConvertTo-Json -Compress)){throw 'GUI controller inputs changed.'}
    [ordered]@{mode='prepare-only';windowOpened=$false;sourceCommit=$commit;fingerprintsMatch=$true;output=$compileOutput;runner=$privateRunner;work=$work}|ConvertTo-Json
    return
}
Write-Host "GUI-WORK $work"
try {
    $summaryText=(& $privateRunner -Sigma $Sigma -Rom $Rom -McuRom $McuRom -StorageImage $StorageImage -Pram $Pram -Video -CaptureFrame -ExportStorage -RtcSeconds 3880865506 -MaxInstructions $BootInstructions -TimeoutSeconds $TimeoutSeconds -TraceEntries 32|Out-String)
    $summary=$summaryText|ConvertFrom-Json
    $report=Get-Content -LiteralPath $summary.report -Raw|ConvertFrom-Json
    if(-not$report.fingerprintsMatch-or$report.state.reason-ne0-or$report.state.error-ne0-or$report.frame.error-ne0){throw "ROM diagnostic failed. Report: $($summary.report)"}
    $stdout=[IO.File]::ReadAllText($report.log)
    $gui=[regex]::Match($stdout,'(?m)^GUI-RESULT ([^\r\n]+)')
    if(-not$gui.Success){throw "GUI result missing. Report: $($summary.report)"}
    $values=@($gui.Groups[1].Value.Trim()-split'\s+'|ForEach-Object {[long]$_})
    if($values.Count-ne7-or$values[0]-ne0-or$values[1]-ne0-or$values[4]-ne9-or$values[5]-ne0-or$values[6]-ne0){throw "GUI assertions failed. Report: $($summary.report)"}
    $after=@(Get-GuiControllerHashes)
    if(($before|ConvertTo-Json -Compress)-ne($after|ConvertTo-Json -Compress)){throw 'GUI controller inputs changed.'}
    $result=[ordered]@{
        mode='native-window';passed=$true;sourceCommit=$commit;fingerprintsMatch=[bool]$report.fingerprintsMatch
        controllerFingerprintsMatch=$true;bootInstructions=$BootInstructions;totalInstructions=$values[2]
        slices=$values[3];menuPixelChecks=$values[4];nativeWindowClosed=$true;report=$summary.report
        stages=@([regex]::Matches($stdout,'(?m)^GUI-STAGE [^\r\n]+')|ForEach-Object {$_.Value});work=$work
    }
    $json=$result|ConvertTo-Json -Depth 5
    [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json)
    $json
} catch {
    [ordered]@{passed=$false;error=$_.Exception.Message;sourceCommit=$commit;work=$work}|ConvertTo-Json|
        Set-Content -LiteralPath (Join-Path $work 'failure.json')
    throw
}
