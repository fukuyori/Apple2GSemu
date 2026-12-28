#requires -Version 7.0
<#
.SYNOPSIS
Check the five saved states of the standalone player (src/app-slots.fs): F1 saves, F2 and F3 choose, F4 goes back.
.DESCRIPTION
After going back, the machine must do the same as it did after the save: in the same run, in a later one, and after
disks were changed. Then the files that must be refused. No window is opened; every save is private.
.PARAMETER Disk
Hard disk image that starts a system; with it, one more case goes back in the middle of the start.
#>
[CmdletBinding()]
param([string]$Rom='roms/ROM',[string]$McuRom='roms/341s0345.bin',[string]$Disk='',[string]$Sigma='sigma')
$ErrorActionPreference='Stop';Set-StrictMode -Version Latest
$root=Split-Path -Parent $PSScriptRoot
$exe=(Get-Command $Sigma -CommandType Application -ErrorAction Stop|Select-Object -First 1).Source
$relative='build/app-slots-'+[guid]::NewGuid().ToString('N');$work=Join-Path $root $relative
[void][IO.Directory]::CreateDirectory($work)
. (Join-Path $PSScriptRoot 'app-parts.ps1')
function Resolve-Input([string]$Path){if(-not$Path){return ''};(Resolve-Path -LiteralPath $(if([IO.Path]::IsPathRooted($Path)){$Path}else{Join-Path $root $Path})).Path}
$Rom=Resolve-Input $Rom;$McuRom=Resolve-Input $McuRom;$Disk=Resolve-Input $Disk
# T_DO is a list of steps: >role=path put in, <role out, number: so many pictures, w role=value write into the disk,
# ? show the disks, kUSAGE press a key and let it go, t the title, s what the guest is like.
[IO.File]::WriteAllText((Join-Path $work 'slots.fs'),@"
$head
ALSO GRAPHICS ALSO EXTENSION ALSO GS
CREATE T-BUFFER 4096 ALLOT
: T-GO ( pictures -- ) 0 ?DO 1 GS-PLAYER-RUN DROP GS-PLAYER-ERROR @ THROW LOOP ;
: T-BYTE ( role -- n ) DUP GS-DISK-IN? 0= IF DROP -1 EXIT THEN
 2 = IF 1500 GS-PF35-MEDIA @ GS-F35M-RECORD GS-F35M-SECTOR C@ ELSE 20 T-BUFFER GS-PF525-MEDIA @ GS-F525-TRACK-LOAD T-BUFFER C@ THEN ;
: T-KEPT ( -- n ) 0 GS-DISK-LIMIT 0 DO I GS-DISK GS-DISK-MEDIA @ IF 1+ THEN LOOP ;
: T-LISTED ( -- n ) 0 GS-DISK-LIMIT 0 DO I GS-DISK @ IF 1+ THEN LOOP ;
: T-NAMED ( role -- ) DUP GS-DISK-IN? IF GS-DISK-NOW @ GS-DISK GS-DISK-NAME DUP 5 - 0 MAX /STRING TYPE ELSE DROP ." none" THEN SPACE ;
: T-SHOW ." SHOW " 2 T-BYTE . 2 T-NAMED 3 T-BYTE . 3 T-NAMED ." kept " T-KEPT . ." listed " T-LISTED . CR ;
: T-WRITE { role value -- } role 2 = IF
  512 GS-F35M-ALLOC DUP 512 value FILL 1500 GS-PF35-MEDIA @ GS-F35M-RECORD GS-F35M-PUBLISH ELSE
  T-BUFFER 4096 value FILL T-BUFFER 20 GS-PF525-MEDIA @ GS-F525-TRACK-STORE THEN ;
: T-PUT { address length role -- } address GS-DISK-FILE 3 CELLS + ! length GS-DISK-FILE 4 CELLS + !
 role ['] GS-DISK-CHOOSE CATCH IF DROP ." REFUSED " THEN ;
: T-NUMBER ( address length -- n ) 0 0 2SWAP >NUMBER 2DROP DROP ;
: T-SUM ." SUM " 0 GS-FAST 131072 CRC32 GS-SLOW 131072 CRC32 . GS-TICKS @ . GS-PLAYER-PC .
 GS-TICKS @ GS-VIDEO-TO GS-BORDER-COMPOSE 0 GS-BORDER-VIEW GS-BORDER-WIDTH GS-BORDER-HEIGHT * 4 * CRC32 . CR ;
: T-KEY { usage -- } usage TRUE GS-INPUT-KEYBOARD-EDGE usage TRUE GS-INPUT-KEYBOARD-EDGE GS-SLOT-HOST usage FALSE GS-INPUT-KEYBOARD-EDGE ;
: T-STEP { address length | role -- }
 length 1 > IF address 1+ C@ 48 - TO role THEN
 address C@ CASE
  [CHAR] > OF address 3 + length 3 - role T-PUT ENDOF
  [CHAR] < OF GS-DISK-EMPTY role GS-DISK-WANT ENDOF
  [CHAR] w OF role address 3 + length 3 - T-NUMBER T-WRITE ENDOF
  [CHAR] ? OF T-SHOW ENDOF
  [CHAR] k OF address 1+ length 1- T-NUMBER T-KEY ENDOF
  [CHAR] t OF ." TITLE " GS-DISK-TEXT GS-DISK-TEXT-LENGTH @ TYPE CR ENDOF
  [CHAR] s OF T-SUM ENDOF
  address length T-NUMBER T-GO ENDCASE ;
: T-STEPS { address length | at -- }
 BEGIN length WHILE 0 TO at BEGIN at length < IF address at + C@ 124 <> ELSE FALSE THEN WHILE 1 +TO at REPEAT
  address at T-STEP at length < IF 1 +TO at THEN address at + TO address length at - TO length REPEAT ;
: T-RUN ( -- failed? )
 GS-APP-LOAD 3849984000 GS-APP-BEGIN 0 GS-PLAYER-WAIT-MS ! FALSE GS-PLAYER-NATIVE-SOUND !
 ['] GS-APP-HOST GS-PLAYER-INPUT-XT ! S" T_DO" GETENV T-STEPS GS-PLAYER-STOP! 1 GS-PLAYER-RUN DROP 0 GS-APP-ENDED ;
: T-MAIN GS-APP-ARGUMENTS GS-APP-START <> IF QUIT THEN
 ['] T-RUN CATCH GS-APP-GIVE-LOCK DUP GS-APP-FAILED = IF DROP QUIT THEN THROW IF QUIT THEN DEPTH IF ." DEPTH" CR QUIT THEN ;
' T-MAIN APP-ENTRY!
SAVESYS $relative/slots.exe
BYE
"@)
$built=Wait-Program (Start-Program $exe @('-m256M',"$relative/slots.fs")) 60000
$program=Join-Path $work 'slots.exe'
if($built.Exit-ne0-or-not(Test-Path $program)){throw "Building the player failed.`n$($built.Text)"}
function New-Marked([string]$Name,[byte[]]$Bytes,[int]$At,[byte]$Value){$Bytes[$At]=$Value;New-File $Name $Bytes}
$hard=New-File 'hard.2mg' (New-Image 32)
$a=New-Marked 'a.2mg' (New-Image 1600) (64+1500*512) 1;$b=New-Marked 'b.2mg' (New-Image 1600) (64+1500*512) 2
$d=New-Marked 'd.dsk' ([byte[]]::new(143360)) (20*4096) 4;$f=New-Marked 'f.dsk' ([byte[]]::new(143360)) (20*4096) 5
$disks=@('--disk',$hard,'--floppy35',$a,'--floppy525',$d)
function Start-Slots([string]$State,[string[]]$Steps,[string[]]$Options=$disks){
 $keep=if($State){@('--state-dir',(Join-Path $work $State))}else{@('--no-save')}
 Start-Program $program (@('--rom',$Rom,'--mcu-rom',$McuRom)+$Options+$keep) @{T_DO=($Steps-join'|')}
}
function Wait-Slots($Started,[string]$Name){
 $result=Wait-Program $Started 120000;Assert-That ($result.Exit-eq0) "$Name`: exit $($result.Exit), $($result.Text)";$result.Text
}
function Get-All([string]$Text,[string]$Word){,@([regex]::Matches($Text,"(?m)$Word ([^\n]*)")|ForEach-Object {$_.Groups[1].Value.Trim()})}
function Assert-List($Found,[string[]]$Expected,[string]$Name){Assert-That (($Found-join"`n")-ceq($Expected-join"`n")) "$Name`: $($Found-join' / ')"}
$say='Apple IIgs Emulator - スロット '
# First runs, independent of each other.
$one=Start-Slots 'one' @('60','w2=9','k58','t','60','s','?',">2=$b",'400','w2=7','?','k61','t','?','60','s')
$two=Start-Slots 'two' @('w2=6',">2=$b",">3=$f",'400','w2=7','w3=8','?','k58','60','s')
$pending=Start-Slots 'pending' @('60',">2=$b",'100','k58','300','?','s','<2','400','k61','300','?','s')
$ring=Start-Slots 'ring' @('k59','t','k58','k59','k59','k59','t','k59','t','k60','t','k60','k60','k60','t','k61','t','k60','t','s','k61','t','s')
$off=Start-Slots '' @('k58','t','k61','t')
$system=if($Disk){Start-Slots 'system' @('600','k58','300','s','500','k61','300','s') @('--disk',$Disk)}else{$null}
$text=Wait-Slots $one 'one run';$sums=Get-All $text 'SUM';$first=$sums[0]
Assert-That ($sums.Count-eq2-and$first-and$sums[1]-ceq$first) "the same after going back: $($sums-join' / ')"
Assert-List (Get-All $text 'SHOW') @('9 a.2mg 4 d.dsk kept 2 listed 2','7 b.2mg 4 d.dsk kept 3 listed 3','9 a.2mg 4 d.dsk kept 2 listed 2') 'the disks go back too'
Assert-List (Get-All $text 'TITLE') @("${say}1: 保存しました","${say}1: 戻しました") 'what the title says'
$text=Wait-Slots $two 'changed disks';$second=(Get-All $text 'SUM')[0]
Assert-List (Get-All $text 'SHOW') @('7 b.2mg 8 f.dsk kept 4 listed 4') 'changed disks'
$text=Wait-Slots $pending 'a change under way';$sums=Get-All $text 'SUM'
Assert-List (Get-All $text 'SHOW') @('2 b.2mg 4 d.dsk kept 3 listed 3','2 b.2mg 4 d.dsk kept 3 listed 3') 'a disk that was on its way'
Assert-That ($sums[0]-ceq$sums[1]) "a change under way: $($sums-join' / ')"
$text=Wait-Slots $ring 'the slots';$sums=Get-All $text 'SUM'
Assert-List (Get-All $text 'TITLE') @("${say}2: 空","${say}5: 空","${say}1: 空","${say}5: 空","${say}2: 保存あり","${say}2: 戻しました","${say}1: 空","${say}1: 保存がありません") 'the slots go round'
Assert-That ($sums[0]-ceq$sums[1]) 'an empty slot changes nothing'
Assert-List (Get-All (Wait-Slots $off 'without saves') 'TITLE') @("${say}1: --no-saveの時は使えません","${say}1: --no-saveの時は使えません") 'without saves'
if($system){$sums=Get-All (Wait-Slots $system 'a system') 'SUM';Assert-That ($sums[0]-and$sums[0]-ceq$sums[1]) "a system: $($sums-join' / ')"}
# Later runs. The save at the end of a run has changed the disks in between.
$between=Start-Slots 'two' @('?','w2=3','?')
$later=Start-Slots 'one' @('w2=5','k61','?','60','s')
Assert-List (Get-All (Wait-Slots $between 'between') 'SHOW') @('6 a.2mg 4 d.dsk kept 2 listed 4','3 a.2mg 4 d.dsk kept 2 listed 4') 'the run between'
$text=Wait-Slots $later 'a later run';Assert-List (Get-All $text 'SHOW') @('9 a.2mg 4 d.dsk kept 2 listed 2') 'a later run';Assert-List (Get-All $text 'SUM') @($first) 'a later run'
$text=Wait-Slots (Start-Slots 'two' @('k61','?','60','s',">2=$a",">3=$d",'400','?',">2=$b",'400','?')) 'disks in no drive'
Assert-List (Get-All $text 'SUM') @($second) 'changed disks in a later run'
Assert-List (Get-All $text 'SHOW') @('7 b.2mg 8 f.dsk kept 4 listed 4','6 a.2mg 4 d.dsk kept 4 listed 4','7 b.2mg 4 d.dsk kept 4 listed 4') 'the other disks are as they were at the save'
Assert-List (Get-All (Wait-Slots (Start-Slots 'two' @('?',">3=$f",">2=$b",'400','?')) 'the save after it') 'SHOW') @('6 a.2mg 4 d.dsk kept 2 listed 4','7 b.2mg 8 f.dsk kept 2 listed 4') 'the save after it'
# Files that cannot be used change nothing; a save that fails keeps the one before. Each case has its own folder.
$file=@(Get-ChildItem (Join-Path $work 'one') -Recurse -File -Filter 'slot-1.bin')[0];$good=[IO.File]::ReadAllBytes($file.FullName);$set=$file.Directory.Name
$cases=foreach($case in @(@('mark',0,'保存した状態が壊れています'),@('build',9,'別の版のapple2gsで保存したものです'),@('data',1000000,'保存した状態が壊れています'),@('short',-1,'保存した状態が壊れています'))){
 $folder=Join-Path $work "$($case[0])/$set";[void][IO.Directory]::CreateDirectory($folder)
 $bytes=[byte[]]$good.Clone();if($case[1]-ge0){$bytes[$case[1]]=$bytes[$case[1]]-bxor1}else{$bytes=$bytes[0..($bytes.Length-2)]}
 [IO.File]::WriteAllBytes((Join-Path $folder 'slot-1.bin'),$bytes)
 @{Name=$case[0];Text=$case[2];Run=(Start-Slots $case[0] @('5','s','k61','t','s'))}
}
$full=Join-Path $work "full/$set";[void][IO.Directory]::CreateDirectory("$full/slot-1.new/x");[IO.File]::WriteAllBytes("$full/slot-1.bin",$good)
$failed=Start-Slots 'full' @('5','k58','t','5')
foreach($case in $cases){
 $text=Wait-Slots $case.Run $case.Name;$sums=Get-All $text 'SUM'
 Assert-List (Get-All $text 'TITLE') @("${say}1: $($case.Text)") $case.Name;Assert-That ($sums[0]-ceq$sums[1]) "$($case.Name) changes nothing"
}
Assert-List (Get-All (Wait-Slots $failed 'no room') 'TITLE') @("${say}1: 保存できませんでした") 'no room'
Assert-That ((Get-Hash "$full/slot-1.bin")-ceq(Get-Hash $file.FullName)) 'the state of before is still there'
Assert-That (@(Get-ChildItem (Join-Path $work 'one') -Recurse -File -Filter '*.new').Count-eq0) 'nothing is left over'
$size=$good.Length;Get-ChildItem -LiteralPath $work -Recurse -File -Include 'slot-*.bin','state.bin'|Remove-Item
[ordered]@{success=$true;checks=$script:checks;bytes=$size;work=$work}|ConvertTo-Json
