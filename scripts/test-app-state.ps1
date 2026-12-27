#requires -Version 7.0
<#
.SYNOPSIS
Check that the standalone player goes on from its last end (--resume). No window is opened; every save is private.
.DESCRIPTION
One run goes on without a stop, one saves at the same point, and one starts from that save. The memory of the
first and the last must be the same after the same number of pictures. Then the files that must be refused.
.PARAMETER Disk
Hard disk image that starts a system; with it, runs also stop in the middle of transfers and with input held.
.PARAMETER Pictures
Guest pictures before the save, and again after it. 60 for each second.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Pram,[string]$Rom='roms/ROM',[string]$McuRom='roms/341s0345.bin',
 [string]$Disk='',[string]$Floppy35='',[string]$Floppy525='',[ValidateRange(1,20000)][int]$Pictures=300,[string]$Sigma='sigma')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$relative='build/app-state-'+[guid]::NewGuid().ToString('N')
$work=Join-Path $root $relative
[void][IO.Directory]::CreateDirectory($work)
. (Join-Path $PSScriptRoot 'app-parts.ps1')
function Resolve-Input([string]$Path){if(-not$Path){return ''};(Resolve-Path -LiteralPath $(if([IO.Path]::IsPathRooted($Path)){$Path}else{Join-Path $root $Path})).Path}
$Rom=Resolve-Input $Rom;$McuRom=Resolve-Input $McuRom;$Pram=Resolve-Input $Pram
$Disk=Resolve-Input $Disk;$Floppy35=Resolve-Input $Floppy35;$Floppy525=Resolve-Input $Floppy525
# T_MODE: 0 goes on without a save, 1 saves and ends, 2 goes on after BEGIN. T_UNTIL: go on in small steps until
# 1 a hard disk transfer or 2 a floppy transfer is under way. T_HOLD: hold two keys and the mouse button.
[IO.File]::WriteAllText((Join-Path $work 'state.fs'),@"
$head
ALSO EXTENSION ALSO GS
3849984000 CONSTANT T-SECONDS VARIABLE T-CRC VARIABLE T-USED
: T-WORD ( address length -- n ) GETENV DUP 0= IF 2DROP 0 EXIT THEN 0 0 2SWAP >NUMBER 2DROP DROP ;
: T-GO ( pictures -- ) ?DUP IF GS-PLAYER-RUN DROP THEN GS-PLAYER-ERROR @ THROW ;
: T-REACHED? ( n -- flag ) 1 = IF GS-STORAGE-BUSY @ ELSE GS-IWM-ACTIVE @ GS-IWM-READ-SHIFT @ AND THEN 0<> ;
: T-UNTIL { kind -- } kind 0= IF EXIT THEN
 2000 GS-PLAYER-FAST-TICKS ! 0 BEGIN kind T-REACHED? 0= WHILE 1 T-GO 1+ DUP 900000 > THROW REPEAT DROP
 238944 GS-PLAYER-FAST-TICKS ! ." REACHED " kind . CR ;
: T-HELD ( -- n ) 0 128 0 DO GS-ADB-KEYBOARD-HELD I + C@ 0<> 1 AND + LOOP ;
: T-SHOW-HELD ." HELD " T-HELD . GS-ADB-MOUSE-BUTTONS @ . GS-ADB-MODIFIERS @ . CR ;
: T-HOLD 4 TRUE GS-ADB-KEYBOARD-SCAN! 225 TRUE GS-ADB-KEYBOARD-SCAN! 0 0 1 GS-ADB-MOUSE-ENQUEUE 30 T-GO T-SHOW-HELD ;
\ The input part of GS-PLAYER-NATIVE-START, and one look at a host that holds nothing.
: T-FRESH-INPUT GS-INPUT-RESET GS-INPUT-HOST-RESET GS-INPUT-KEYBOARD-RESET GS-INPUT-MOUSE-RESET GS-INPUT-MOUSE-ATTACH GS-APP-INPUT-SYNC
 GS-INPUT-KEYBOARD-POLL DROP 200 GS-INPUT-HOST-POLL DROP GS-INPUT-MOUSE-DELIVER DROP 60 T-GO T-SHOW-HELD ;
\ CRC of the data and of every heap block in use; free blocks hold leftovers.
: T-SUM { | block top -- }
 GS-STATE-LARGE ALLOCATE THROW DUP FREE THROW 16 - TO top GS-STATE-HEAP TO block
 0 GS-STATE-LOW GS-STATE-HIGH OVER - CRC32 T-CRC !
 BEGIN block top < WHILE block CELL+ @ IF T-CRC @ block 16 + block @ CRC32 T-CRC ! block @ T-USED +! THEN block @ 16 + block + TO block REPEAT
 ." SUM " T-CRC @ . T-USED @ . GS-TICKS @ . GS-PLAYER-PC . GS-MEDIA-DIRTY @ . CR ;
: T-RUN ( -- failed? )
 GS-APP-LOAD T-SECONDS GS-APP-BEGIN 0 GS-PLAYER-WAIT-MS !
 S" T_MODE" T-WORD 2 <> IF
  S" T_FIRST" T-WORD T-GO S" T_UNTIL" T-WORD T-UNTIL S" T_HOLD" T-WORD IF T-HOLD THEN
  GS-PLAYER-STOP! 1 GS-PLAYER-RUN DROP
  S" T_MODE" T-WORD 1 = IF 0 GS-APP-ENDED EXIT THEN
  GS-PLAYER-DRAIN-STORAGE GS-RTC-SYNC GS-PLAYER-RESET T-SECONDS GS-RTC-SECONDS! THEN
 S" T_HOLD" T-WORD IF T-FRESH-INPUT THEN S" T_NEXT" T-WORD T-GO T-SUM FALSE ;
: T-MAIN GS-APP-ARGUMENTS GS-APP-START <> IF QUIT THEN
 ['] T-RUN CATCH GS-APP-GIVE-LOCK DUP GS-APP-FAILED = IF DROP QUIT THEN THROW IF QUIT THEN DEPTH IF ." DEPTH" CR QUIT THEN ;
' T-MAIN APP-ENTRY!
SAVESYS $relative/state.exe
BYE
"@)
$built=Wait-Program (Start-Program $exe @('-m256M',"$relative/state.fs")) 60000
if($built.Exit-ne0-or-not(Test-Path (Join-Path $work 'state.exe'))){throw "Building the player failed.`n$($built.Text)"}
$program=Join-Path $work 'state.exe'
$small=New-File 'small.2mg' (New-Image 32);$blank525=New-File 'blank.dsk' ([byte[]]::new(143360))
$base=@('--rom',$Rom,'--mcu-rom',$McuRom,'--pram',$Pram)
function Start-Player([string]$State,[string[]]$Options,[hashtable]$Settings){
 $all=@{T_MODE='0';T_FIRST='0';T_NEXT='0';T_UNTIL='0';T_HOLD='0'};foreach($key in $Settings.Keys){$all[$key]="$($Settings[$key])"}
 Start-Program $program ($base+$Options+@('--state-dir',$State)) $all
}
function Get-Line($Result,[string]$Name){[regex]::Match($Result.Text,"(?m)^$Name ([^\n]*)").Groups[1].Value.Trim()}

$cases=@(@{Name='blank disks';Options=@('--disk',$small,'--floppy525',$blank525);First=60})
if($Disk){
 $cases+=@{Name='hard disk';Options=@('--disk',$Disk);First=$Pictures}
 $cases+=@{Name='hard disk transfer';Options=@('--disk',$Disk);First=[int]($Pictures/2);Until=1}
 $cases+=@{Name='input held';Options=@('--disk',$Disk);First=$Pictures;Hold=1}
 if($Floppy35){
  $cases+=@{Name='3.5-inch';Options=@('--disk',$Disk,'--floppy35',$Floppy35);First=$Pictures}
  $cases+=@{Name='3.5-inch transfer';Options=@('--disk',$small,'--floppy35',$Floppy35);First=[int]($Pictures/2);Until=2}}
}
if($Floppy525){$cases+=@{Name='5.25-inch transfer';Options=@('--floppy525',$Floppy525);First=[int]($Pictures/2);Until=2}}
$number=0
$running=@(foreach($case in $cases){
 $number++;$state=Join-Path $work "case$number"
 $settings=@{T_FIRST=$case.First;T_NEXT=$case.First;T_UNTIL=[int]$case.Until;T_HOLD=[int]$case.Hold}
 [pscustomobject]@{Case=$case;State=$state;Settings=$settings
  Straight=(Start-Player (Join-Path $work "straight$number") $case.Options $settings);Save=(Start-Player $state $case.Options ($settings+@{T_MODE=1}))}
})
$running=@(foreach($item in $running){
 $saved=Wait-Program $item.Save 300000
 Assert-That ($saved.Exit-eq0-and$saved.Text.Contains('保存しました')) "$($item.Case.Name): saving, $($saved.Text)"
 if($item.Case.Until){Assert-That ((Get-Line $saved 'REACHED')-eq"$($item.Case.Until)") "$($item.Case.Name): the save is in the middle"}
 $item|Add-Member Resume (Start-Player $item.State ($item.Case.Options+'--resume') ($item.Settings+@{T_MODE=2})) -PassThru
})
$report=[ordered]@{}
foreach($item in $running){
 $straight=Wait-Program $item.Straight 300000;$resumed=Wait-Program $item.Resume 300000;$name=$item.Case.Name
 Assert-That ($straight.Exit-eq0-and$resumed.Exit-eq0) "$name`: $($straight.Text) / $($resumed.Text)"
 $sum=Get-Line $straight 'SUM'
 Assert-That ($sum-and$sum-ceq(Get-Line $resumed 'SUM')) "$name`: the same memory, $sum / $(Get-Line $resumed 'SUM')"
 $report[$name]=$sum
 if($item.Case.Hold){
  $held=@([regex]::Matches($straight.Text,'(?m)^HELD ([^\n]*)')|ForEach-Object {$_.Groups[1].Value.Trim()});$after=Get-Line $resumed 'HELD'
  Assert-That ($held[0]-match'^2 [1-9]') "$name`: held before the save, $held"
  Assert-That ($after-ceq'0 0 0') "$name`: nothing stays held after it, $after"
 }
}

# What is refused, and that the disks then still start as before.
$options=@('--disk',$small);$state=Join-Path $work 'refused';[void][IO.Directory]::CreateDirectory($state)
function Invoke-Player([string[]]$More,[int]$Mode){Wait-Program (Start-Player $state ($options+$More) @{T_MODE=$Mode;T_FIRST=2;T_NEXT=2})}
function Assert-Refused([string]$Name,[string]$Text){
 $before=@(Get-ChildItem -LiteralPath $state -Recurse -File|ForEach-Object {"$($_.FullName) $(Get-Hash $_.FullName)"})-join"`n"
 $result=Invoke-Player @('--resume') 2
 Assert-That ($result.Exit-eq1-and$result.Text.Contains($Text)-and$result.Text.Contains('--resumeを付けなければ')) "$Name`: exit $($result.Exit), $($result.Text)"
 $after=@(Get-ChildItem -LiteralPath $state -Recurse -File|ForEach-Object {"$($_.FullName) $(Get-Hash $_.FullName)"})-join"`n"
 Assert-That ($before-ceq$after) "$Name changes nothing"
}
Assert-Refused 'no save' '状態がありません'
Assert-That ((Invoke-Player @() 1).Exit-eq0) 'the first save'
$set=@(Get-ChildItem -LiteralPath $state -Directory)[0].FullName
Assert-That (Test-Path "$set/1/state.bin") 'the state is in slot 1'
Assert-That ((Invoke-Player @('--resume') 1).Exit-eq0) 'going on and saving again'
Assert-That ((Test-Path "$set/2/state.bin")-and-not(Test-Path "$set/1/state.bin")-and(Test-Path "$set/1/save.dat")) 'only the newest save has a state'
$file="$set/2/state.bin";$good=[IO.File]::ReadAllBytes($file)
function Set-Changed([int]$At){$bad=[byte[]]$good.Clone();$bad[$At]=$bad[$At]-bxor1;[IO.File]::WriteAllBytes($file,$bad)}
Set-Changed 0;Assert-Refused 'another mark' '壊れています'
Set-Changed 9;Assert-Refused 'another executable' '別の版'
Set-Changed 16;Assert-Refused 'the state of another save' '状態がありません'
Set-Changed 24;Assert-Refused 'another heap size' '壊れています'
Set-Changed 32;Assert-Refused 'another CRC' '壊れています'
Set-Changed 1000000;Assert-Refused 'one bit of the data' '壊れています'
Set-Changed ($good.Length-1);Assert-Refused 'the last bit' '壊れています'
[IO.File]::WriteAllBytes($file,$good[0..($good.Length-2)]);Assert-Refused 'cut short' '壊れています'
[IO.File]::WriteAllBytes($file,$good[0..20]);Assert-Refused 'only a part of the header' '壊れています'
[IO.File]::WriteAllBytes($file,($good+[byte[]](0)));Assert-Refused 'too long' '壊れています'
Remove-Item -LiteralPath $file;Assert-Refused 'no state' '状態がありません'
Assert-That ((Invoke-Player @() 0).Exit-eq0) 'without --resume the saved disks start'
$result=Wait-Program (Start-Program $program ($base+@('--no-save','--resume')))
Assert-That ($result.Exit-eq1-and$result.Text.Contains('一緒に使えません')) "--no-save with --resume: $($result.Text)"
# A state that cannot be written: the disks are saved all the same.
Remove-Item -LiteralPath "$set/1/state.bin" -ErrorAction Ignore;[void][IO.Directory]::CreateDirectory("$set/1/state.bin")
$record=Get-Hash "$set/1/save.dat";$result=Invoke-Player @() 1
Assert-That ($result.Exit-eq0-and$result.Text.Contains('状態は保存できませんでした')-and$result.Text.Contains('保存しました')-and(Get-Hash "$set/1/save.dat")-cne$record) "no room for the state: $($result.Text)"
Get-ChildItem -LiteralPath $work -Recurse -File -Filter 'state.bin'|Remove-Item
[ordered]@{success=$true;checks=$script:checks;runs=$report;work=$work}|ConvertTo-Json
