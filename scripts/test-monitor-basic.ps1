#requires -Version 7.0

<#
.SYNOPSIS
選定ROMのBASICとMonitorを、仮想ADBキーボードの打鍵で操作して検査する。窓は開かない。
.DESCRIPTION
媒体なしで起動し、Control-Reset、BASICの計算・プログラム実行、CALL -151、Monitorの書込み・表示・
逆アセンブル・実行、Control-CでのBASIC復帰を順に行い、画面の文字を照合する。
ROMは読み取り専用。sourceの私有コピーと画面記録はbuild/monitor-basic-*へ残す。
.PARAMETER Sigma
既存のSigma実行ファイル。省略時はPATH上のsigma。
.PARAMETER Rom
選定済みROM01のパス。
.PARAMETER McuRom
選定済みM50740 firmwareのパス。
.PARAMETER ReferenceCore
従来の65C816コアで同じ操作を行う。
.PARAMETER TimeoutSeconds
試験processの有限期限。既定120秒。
#>
[CmdletBinding()]
param([string]$Sigma='',[string]$Rom='roms/ROM',[string]$McuRom='roms/341s0345.bin',[switch]$ReferenceCore,
 [ValidateRange(10,600)][int]$TimeoutSeconds=120)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$assets=@($Rom,$McuRom|ForEach-Object{(Resolve-Path -LiteralPath $(if([IO.Path]::IsPathRooted($_)){$_}else{Join-Path $root $_})).Path})
if(-not$Sigma){$Sigma='sigma'};$Sigma=(Get-Command $Sigma -ErrorAction Stop).Source
$work=Join-Path $root ('build/monitor-basic-'+[guid]::NewGuid().ToString('N'));$project=Join-Path $work 'project'
[void][IO.Directory]::CreateDirectory((Join-Path $project 'tests/rom'))
Copy-Item -LiteralPath (Join-Path $root 'src'),(Join-Path $root 'scripts') -Destination $project -Recurse
Copy-Item -LiteralPath (Join-Path $root 'tests/rom/diagnostic.fs') -Destination (Join-Path $project 'tests/rom')
$player=Join-Path $project 'scripts/run-player.ps1';$text=[IO.File]::ReadAllText($player)-replace"`r`n","`n"
$typing=[IO.File]::ReadAllText((Join-Path $root 'tests/monitor-basic.fs'))-replace"`r`n","`n"
foreach($change in @(@(": PR-RUN`n",($typing+": PR-RUN`n")),@(" PR-OBS-START`n @@SLICES@@"," ['] MB-INPUT GS-PLAYER-INPUT-XT !`n PR-OBS-START`n @@SLICES@@"))){
 if($text.Split($change[0]).Count-ne2){throw 'run-player.ps1 no longer has the expected hook.'}
 $text=$text.Replace($change[0],$change[1])
}
[IO.File]::WriteAllText($player,$text)
$json=& $player -Sigma $Sigma -Rom $assets[0] -McuRom $assets[1] -Headless -FastTicks 238944 -ReferenceCore:$ReferenceCore `
 -MaxSlices 5000 -WaitMilliseconds 0 -TimeoutSeconds $TimeoutSeconds
$run=($json|Out-String)|ConvertFrom-Json;$report=Get-Content -LiteralPath $run.report -Raw|ConvertFrom-Json
$log=(Get-Content -LiteralPath $report.log -Raw)-replace"`r",''
if($run.error-ne0-or$run.reason-ne1){throw "Player ended unexpectedly: reason=$($run.reason) error=$($run.error)"}
$screens=@{};$step=-1
foreach($line in $log-split"`n"){
 if($line-match'^MB-STEP (\d+) '){$step=[int]$Matches[1];$screens[$step]=@()}
 elseif($line-match'^MB\| (.*)\|$'){$screens[$step]+=$Matches[1].TrimEnd()}
}
$screens.GetEnumerator()|Sort-Object Key|ForEach-Object{"== $($_.Key)";$_.Value}|Set-Content -LiteralPath (Join-Path $work 'screens.txt')
# step whose screen shows it, what it proves, the lines expected in this order (a line may hold other text around them)
$expected=@(
 @(0,'startup screen',@('Check startup device!')),
 @(4,'Control-Reset reaches BASIC',@('^\]')),
 @(5,'BASIC calculates',@('^\]print 6\*7$','^42$','^\]')),
 @(7,'BASIC runs a program',@('^\]10 print 123\*1000$','^\]run$','^123000$','^\]')),
 @(8,'CALL -151 enters the Monitor',@('^\]call -151$','^\*')),
 @(10,'the Monitor stores and shows memory',@('^\*300:a9 c1 20 ed fd 60$','^\*300\.305$','^00/0300:A9 C1 20 ED FD 60','^\*')),
 @(11,'the Monitor disassembles',@('00/0300: A9 C1 +LDA +#C1','00/0302: 20 ED FD +JSR +FDED','00/0305: 60 +RTS','^\*')),
 @(12,'the Monitor runs code',@('^\*300g$','^A$','^\*')),
 @(14,'Control-C returns to BASIC with the program kept',@('^\]list$','10 +PRINT 123 \* 1000','^\]')),
 @(15,'the Monitor is entered again',@('^\]call -151$','^\*')),
 @(20,'the macOS chord is Control-Reset too',@('^\*','^\]list$','10 +PRINT 123 \* 1000','^\]')),
 @(21,'an empty game port reads 255',@('^\]print pdl\(0\) - 5$','^250$','^\]')))
$failed=@()
# step, then what the 65C816 reads just before the step's key change: Command (C061), Option (C062), a key is held (C010)
$switches='21 0 0 0','22 0 0 1','23 1 0 1','24 1 1 1','25 0 1 1','26 0 0 1','27 0 0 0','28 1 0 0','29 1 0 1','30 0 0 1'
$seen=@($log-split"`n"|Where-Object{$_-match'^MB-SWITCHES '}|ForEach-Object{($_-replace'^MB-SWITCHES ').Trim()})
if(($seen-join',')-ne($switches-join',')){$failed+='Command and Option with another key held: '+($seen-join', ')}
foreach($check in $expected){
 $at=0;$ok=$screens.ContainsKey($check[0])
 if($ok){foreach($pattern in $check[2]){while($at-lt$screens[$check[0]].Count-and$screens[$check[0]][$at]-notmatch$pattern){$at++};if($at-ge$screens[$check[0]].Count){$ok=$false;break};$at++}}
 if(-not$ok){$failed+=$check[1]}
}
[ordered]@{passed=($failed.Count-eq0);failed=$failed;checks=($expected.Count+$switches.Count);core=$(if($ReferenceCore){'reference'}else{'fast'})
 romSha256=(Get-FileHash -LiteralPath $assets[0]).Hash;frame=$report.frame.raw;screens=(Join-Path $work 'screens.txt');work=$work}|ConvertTo-Json
if($failed.Count){throw "MONITOR-BASIC failed: $($failed-join'; '). See $work"}
'MONITOR-BASIC-PASS'
