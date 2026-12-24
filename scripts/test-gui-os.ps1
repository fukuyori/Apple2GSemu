#requires -Version 7.0

<#
.SYNOPSIS
固定ROM01とSystem 6.0.1でnative入力から実OSまでを検査する。
.DESCRIPTION
既定はwindowを開かない定義compile。実行前に操作内容を説明し、開始指示を受ける。
.PARAMETER RunWindow
headless boot後に専用windowを開き、File menuを検査する。
.PARAMETER PhysicalMouse
Fileの実押下を使う。titleの案内がreleaseへ変わるまで押したまま待つ。
.PARAMETER PrepareOnly
合成runnerの構文まで検査し、ROM実行やwindowは開始しない。
.PARAMETER WaitForUiGate
headless boot後に専用allow-uiファイルを待ち、window表示を保留する。
.PARAMETER Sigma
再buildせず既存のSigmaを使う。
.PARAMETER Rom
選定済みROM01のパス。
.PARAMETER McuRom
選定済みM50740 firmwareのパス。
.PARAMETER StorageImage
選定済みSystem 6.0.1 ZIP。実行時は新規私有コピーとRAM COWを使う。
.PARAMETER Pram
選定済み256byte PRAMのパス。
.PARAMETER BootInstructions
window表示前に実行する命令数。既定30000000。
.PARAMETER TimeoutSeconds
Sigma起動から終了までの上限秒数。既定900秒。
#>

[CmdletBinding()]
param([switch]$RunWindow,[switch]$PrepareOnly,[switch]$WaitForUiGate,[switch]$PhysicalMouse,[string]$Sigma='',
      [string]$Rom='roms/ROM',[string]$McuRom='roms/341s0345.bin',
      [string]$StorageImage='',[string]$Pram='',
      [ValidateRange(1,100000000)][int]$BootInstructions=30000000,
      [ValidateRange(30,900)][int]$TimeoutSeconds=900)
$ErrorActionPreference='Stop'
if($RunWindow-and$PrepareOnly){throw 'Choose either -RunWindow or -PrepareOnly.'}
$validateAssets=[bool]($RunWindow-or$StorageImage-or$Pram)
if($validateAssets-and(-not$StorageImage-or-not$Pram)){throw 'Specify both -StorageImage and -Pram for asset validation.'}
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
$fixtureText=[IO.File]::ReadAllText($fixtureOriginal).
    Replace('@@WORK@@',$workRelative).Replace('INCLUDE src/','INCLUDE '+$sourcePrefix)
if($PhysicalMouse){$fixtureText='TRUE CONSTANT GO-PHYSICAL-MOUSE'+[Environment]::NewLine+$fixtureText}
[IO.File]::WriteAllText($fixturePrivate,$fixtureText)
[IO.File]::WriteAllText((Join-Path $work 'source-commit.txt'),$commit)
$inputs=@($PSCommandPath,$fixtureOriginal,$fixturePrivate,(Join-Path $PSScriptRoot 'gui-os-driver.ps1'),(Join-Path $PSScriptRoot 'trace-rom.ps1'),$Sigma)
if($validateAssets){foreach($asset in @($Rom,$McuRom,$StorageImage,$Pram)){if($asset){$inputs+=if([IO.Path]::IsPathRooted($asset)){$asset}else{Join-Path $root $asset}}}}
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
    $expectedPhysical=if($PhysicalMouse){'TRUE'}else{'FALSE'}
    $lines[-1]=': GO-COMPILE-CHECK DEPTH 0 <> IF -4820 THROW THEN GO-PHYSICAL? '+$expectedPhysical+' <> IF -4820 THROW THEN ." GUI-OS-COMPILE-PASS" CR ; GO-COMPILE-CHECK BYE'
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
    [ordered]@{mode='compile-only';physicalMouse=[bool]$PhysicalMouse;windowOpened=$false;sourceCommit=$commit;fingerprintsMatch=$true;output=$compileOutput;work=$work}|ConvertTo-Json
    return
}
if($validateAssets) {
    $romAssetPath=if([IO.Path]::IsPathRooted($Rom)){$Rom}else{Join-Path $root $Rom}
    $mcuAssetPath=if([IO.Path]::IsPathRooted($McuRom)){$McuRom}else{Join-Path $root $McuRom}
    if((Get-FileHash -LiteralPath $romAssetPath).Hash-ne'34CD454C6201BFD26839D6ACE2FF6B1231E09D6279E49B4890311756DC3825FB'){
        throw 'Menu assertions require the selected ROM01 image.'
    }
    if((Get-FileHash -LiteralPath $mcuAssetPath).Hash-ne'3AFBE899E4B4DE8013BAC5AF45CF5EE7ED7E3513F3D303FE4AD798E318964B7C'){
        throw 'Menu assertions require the selected M50740 firmware.'
    }
    $mediaPath=if([IO.Path]::IsPathRooted($StorageImage)){$StorageImage}else{Join-Path $root $StorageImage}
    if((Get-FileHash -LiteralPath $mediaPath).Hash-ne'D6CCE08A10E70AAD3611ADAFB054C38E338F84A0D55D0E2E53ED9707674119A2'){
        throw 'Menu assertions require the selected System Software 6.0.1 archive.'
    }
    if(-not[IO.Path]::IsPathRooted($Pram)){$Pram=Join-Path $root $Pram}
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
$physicalLiteral=if($PhysicalMouse){'$true'}else{'$false'}
$driverCall=@'
try {
 Invoke-GuiOsController -Process $p -Work 'GUI_WORK' -TimeoutSeconds $TimeoutSeconds -WaitForUiGate:GUI_GATE -PhysicalMouse:GUI_PHYSICAL
} catch {
 if(-not $p.HasExited){$p.Kill($true);$p.WaitForExit()}
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$outTask.GetAwaiter().GetResult())
 [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$errTask.GetAwaiter().GetResult())
 throw
}
'@
$driverCall=$driverCall.Replace('GUI_WORK',$work.Replace("'","''")).Replace('GUI_GATE',$gateLiteral).Replace('GUI_PHYSICAL',$physicalLiteral)
$runner=Replace-GuiOnce $runner $waitMarker $driverCall
$runner=$runner.Replace('$PSScriptRoot',("'"+$PSScriptRoot.Replace("'","''")+"'"))
$runner=$runner.Replace("'build/rom-diagnostic'",("'"+$workRelative+"/diagnostic'"))
$runner=$runner.Replace('INCLUDE src/','INCLUDE '+$sourcePrefix)
$runner=$runner.Replace("Join-Path " + '$root ' + "'src'",("Join-Path "+'$root '+"'"+$workRelative+"/src'"))
$runner=$runner.Replace('0=bounded opportunity limit,1=guest/core exception,2=STP,3=WAI; none proves successful boot','0=bounded boot followed by GUI close,1=fixture/core exception,2=STP,3=WAI')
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
    [ordered]@{mode='prepare-only';physicalMouse=[bool]$PhysicalMouse;windowOpened=$false;sourceCommit=$commit;fingerprintsMatch=$true;output=$compileOutput;runner=$privateRunner;work=$work}|ConvertTo-Json
    return
}
Write-Host "GUI-WORK $work"
try {
    $summaryText=(& $privateRunner -Sigma $Sigma -Rom $Rom -McuRom $McuRom -StorageImage $StorageImage -Pram $Pram -Video -CaptureFrame -ExportStorage -RtcSeconds 3880865506 -MaxInstructions $BootInstructions -TimeoutSeconds $TimeoutSeconds -TraceEntries 32|Out-String)
    $summary=$summaryText|ConvertFrom-Json
    $report=Get-Content -LiteralPath $summary.report -Raw|ConvertFrom-Json
    if(-not$report.fingerprintsMatch-or$report.state.reason-ne0-or$report.state.error-ne0-or$report.frame.error-ne0){throw "ROM diagnostic failed. Report: $($summary.report)"}
    $stdout=[IO.File]::ReadAllText($report.log)
    $expectedMode=if($PhysicalMouse){'GUI-MODE PHYSICAL-MOUSE'}else{'GUI-MODE SYNTHETIC-MOUSE'}
    if(-not$stdout.Contains($expectedMode)){throw 'GUI input mode did not match the selected controller mode.'}
    $gui=[regex]::Match($stdout,'(?m)^GUI-RESULT ([^\r\n]+)')
    if(-not$gui.Success){throw "GUI result missing. Report: $($summary.report)"}
    $values=@($gui.Groups[1].Value.Trim()-split'\s+'|ForEach-Object {[long]$_})
    if($values.Count-ne7-or$values[0]-ne0-or$values[1]-ne0-or$values[4]-ne9-or$values[5]-ne0-or$values[6]-ne0){throw "GUI assertions failed. Report: $($summary.report)"}
    $after=@(Get-GuiControllerHashes)
    if(($before|ConvertTo-Json -Compress)-ne($after|ConvertTo-Json -Compress)){throw 'GUI controller inputs changed.'}
    $result=[ordered]@{
        mode='native-window';physicalMouse=[bool]$PhysicalMouse;passed=$true;sourceCommit=$commit;fingerprintsMatch=[bool]$report.fingerprintsMatch
        controllerFingerprintsMatch=$true;bootInstructions=$BootInstructions;totalInstructions=$values[2]
        slices=$values[3];menuPixelChecks=$values[4];nativeWindowClosed=$true;report=$summary.report
        stages=@([regex]::Matches($stdout,'(?m)^GUI-STAGE [^\r\n]+')|ForEach-Object {$_.Value});work=$work
    }
    $json=$result|ConvertTo-Json -Depth 5
    [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json)
    $json
} catch {
    $failureMatch=$null;try{$failureMatch=(($before|ConvertTo-Json -Compress)-eq(@(Get-GuiControllerHashes)|ConvertTo-Json -Compress))}catch{}
    [ordered]@{passed=$false;physicalMouse=[bool]$PhysicalMouse;fingerprintsMatch=$failureMatch;error=$_.Exception.Message;sourceCommit=$commit;work=$work}|ConvertTo-Json|
        Set-Content -LiteralPath (Join-Path $work 'failure.json')
    throw
}
