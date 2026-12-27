#requires -Version 7.0
<#
.SYNOPSIS
Check changing the floppy disks of the standalone player while it runs. No window is opened; every save is private.
.DESCRIPTION
The disk window runs in Tk but stays hidden; without wish that part fails.
.PARAMETER Disk
Hard disk image of System 6. With it and two 3.5-inch disks, check that the system reads the new disk.
#>
[CmdletBinding()]
param([string]$Rom='roms/ROM',[string]$McuRom='roms/341s0345.bin',[string]$Disk='',[string]$First='',[string]$Second='',
 [string]$Sigma='sigma')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$relative='build/app-disks-'+[guid]::NewGuid().ToString('N')
$work=Join-Path $root $relative
[void][IO.Directory]::CreateDirectory($work)
. (Join-Path $PSScriptRoot 'app-parts.ps1')
function Resolve-Input([string]$Path){if(-not$Path){return ''};(Resolve-Path -LiteralPath $(if([IO.Path]::IsPathRooted($Path)){$Path}else{Join-Path $root $Path})).Path}
$Rom=Resolve-Input $Rom;$McuRom=Resolve-Input $McuRom;$Disk=Resolve-Input $Disk;$First=Resolve-Input $First;$Second=Resolve-Input $Second
# T_DO is a list of steps: >role=path put in, <role out, number: so many pictures, w role=value write into the disk,
# ? show, b try the change of the 3.5-inch disk during a write,
# e the guest puts the 3.5-inch disk out, T the disk window. Every run ends with a save, unless --no-save.
[IO.File]::WriteAllText((Join-Path $work 'swap.fs'),@"
$head
ALSO GRAPHICS ALSO EXTENSION ALSO GS
CREATE T-BUFFER 4096 ALLOT
: T-GO ( pictures -- ) 0 ?DO 1 GS-PLAYER-RUN DROP GS-PLAYER-ERROR @ THROW
 4 2 DO I ['] GS-DISK-CHANGE CATCH IF DROP ." CHANGE-FAILED " THEN LOOP LOOP ;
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
: T-TK ( -- ) \ the window as it is, except that it runs the text in T_TCL and does not appear
 GS-DISK-SCRIPT GS-DISK-SCRIPT-LENGTH S" wm deiconify .disks" SEARCH 0= THROW DROP S" eval `$::env(T_TCL) " ROT SWAP MOVE
 GS-DISK-WINDOW ;
: T-STEP { address length | role -- }
 length 1 > IF address 1+ C@ 48 - TO role THEN
 address C@ CASE
  [CHAR] > OF address 3 + length 3 - role T-PUT ENDOF
  [CHAR] < OF GS-DISK-EMPTY role GS-DISK-WANT ENDOF
  [CHAR] w OF role address 3 + length 3 - T-NUMBER T-WRITE ENDOF
  [CHAR] ? OF T-SHOW ENDOF
  [CHAR] b OF TRUE GS-F35A-GATE ! -99999999 2 GS-DISK-TIME ! 2 GS-DISK-CHANGE FALSE GS-F35A-GATE ! ENDOF
  [CHAR] T OF T-TK ENDOF
  [CHAR] e OF 1 GS-F35-RECORD GS-F35-EJECT ENDOF
  address length T-NUMBER T-GO ENDCASE ;
: T-STEPS { address length | at -- }
 BEGIN length WHILE 0 TO at BEGIN at length < IF address at + C@ 124 <> ELSE FALSE THEN WHILE 1 +TO at REPEAT
  address at T-STEP at length < IF 1 +TO at THEN address at + TO address length at - TO length REPEAT ;
: T-PICTURE GS-TICKS @ GS-VIDEO-TO GS-BORDER-COMPOSE
 ." PICTURE " 0 GS-BORDER-VIEW GS-BORDER-WIDTH GS-BORDER-HEIGHT * 4 * CRC32 . ." cylinder " 1 GS-F35-CYLINDER@ . CR ;
: T-RUN ( -- failed? )
 GS-APP-LOAD 3849984000 GS-APP-BEGIN 0 GS-PLAYER-WAIT-MS !
 S" T_DO" GETENV T-STEPS T-PICTURE
 GS-PLAYER-STOP! 1 GS-PLAYER-RUN DROP 0 GS-APP-ENDED ;
: T-MAIN GS-APP-ARGUMENTS GS-APP-START <> IF QUIT THEN
 ['] T-RUN CATCH GS-APP-GIVE-LOCK DUP GS-APP-FAILED = IF DROP QUIT THEN THROW IF QUIT THEN DEPTH IF ." DEPTH" CR QUIT THEN ;
' T-MAIN APP-ENTRY!
SAVESYS $relative/swap.exe
BYE
"@)
$built=Wait-Program (Start-Program $exe @('-m256M',"$relative/swap.fs")) 60000
$program=Join-Path $work 'swap.exe'
if($built.Exit-ne0-or-not(Test-Path $program)){throw "Building the player failed.`n$($built.Text)"}
function New-Marked([string]$Name,[byte[]]$Bytes,[int]$At,[byte]$Value){$copy=[byte[]]$Bytes.Clone();$copy[$At]=$Value;New-File $Name $copy}
$hard=New-File 'hard.2mg' (New-Image 32)
$a=New-Marked 'a.2mg' (New-Image 1600) (64+1500*512) 1;$b=New-Marked 'b.2mg' (New-Image 1600) (64+1500*512) 2;$c=New-Marked 'c.2mg' (New-Image 1600) (64+1500*512) 3
$d=New-Marked 'd.dsk' ([byte[]]::new(143360)) (20*4096) 4;$f=New-Marked 'f.dsk' ([byte[]]::new(143360)) (20*4096) 5
$bad=New-File 'bad.2mg' (New-Image 32);$po=New-File 'x.po' ([byte[]]::new(143360));$short=New-File 'y.dsk' ([byte[]]::new(1000))
$base=@('--rom',$Rom,'--mcu-rom',$McuRom)
function Start-Swap([string]$State,[string[]]$Options,[string[]]$Steps,[hashtable]$More=@{}){
 $keep=if($State){@('--state-dir',(Join-Path $work $State))}else{@('--no-save')}
 Start-Program $program ($base+$Options+$keep) (@{T_DO=($Steps-join'|')}+$More)
}
function Get-Shows($Result){@([regex]::Matches($Result.Text,'(?m)^(?:.*)SHOW ([^\n]*)')|ForEach-Object {$_.Groups[1].Value.Trim()})}
function Assert-Shows($Started,[string[]]$Expected,[string]$Name){
 $result=Wait-Program $Started 120000;$shows=Get-Shows $result
 Assert-That ($result.Exit-eq0-and($shows-join"`n")-ceq($Expected-join"`n")) "$Name`: exit $($result.Exit), $($shows-join' / ')`n$($result.Text)"
 $result
}
$disks=@('--disk',$hard,'--floppy35',$a,'--floppy525',$d)
# Independent of each other: at the same time.
$changes=Start-Swap '' $disks @('?',">2=$b",'?','100','?','400','?',">3=$f",'400','?',"<2",'190','?','400','?')
$kept=Start-Swap '' $disks @('w2=9','w3=8',">2=$b",">3=$f",'400','?',">2=$a",">3=$d",'400','?')
$empty=Start-Swap '' @('--disk',$hard) @('?',">2=$b",">3=$f",'400','?')
$refused=Start-Swap '' $disks @(">2=$bad",">3=$po",">3=$short",">2=$(Join-Path $work 'none.2mg')",'400','?')
$late=Start-Swap '' $disks @(">2=$b",'b','?','400','?')
$back=Start-Swap '' $disks @(">2=$b",'<2',">2=$a",'400','?','e','?',">2=$a",'400','?')
[void](Assert-Shows $changes @('1 a.2mg 4 d.dsk kept 2 listed 2','1 a.2mg 4 d.dsk kept 3 listed 3','-1 none 4 d.dsk kept 3 listed 3',
 '2 b.2mg 4 d.dsk kept 3 listed 3','2 b.2mg 5 f.dsk kept 4 listed 4','-1 none 5 f.dsk kept 3 listed 3','-1 none 5 f.dsk kept 3 listed 3') 'a change takes three seconds without a disk')
[void](Assert-Shows $kept @('2 b.2mg 5 f.dsk kept 4 listed 4','9 a.2mg 8 d.dsk kept 2 listed 2') 'the changes of a disk come back with it')
[void](Assert-Shows $empty @('-1 none -1 none kept 0 listed 0','2 b.2mg 5 f.dsk kept 2 listed 2') 'drives that were empty at the start')
$result=Assert-Shows $refused @('1 a.2mg 4 d.dsk kept 2 listed 2') 'files that cannot be used'
Assert-That ([regex]::Matches($result.Text,'REFUSED').Count-eq4) "four refusals: $($result.Text)"
[void](Assert-Shows $late @('1 a.2mg 4 d.dsk kept 3 listed 3','2 b.2mg 4 d.dsk kept 3 listed 3') 'no change while the guest writes')
[void](Assert-Shows $back @('1 a.2mg 4 d.dsk kept 2 listed 2','-1 none 4 d.dsk kept 2 listed 2','1 a.2mg 4 d.dsk kept 2 listed 2') 'the disk that is in, and one that the guest put out')

# The guest system reads the disk by itself. These runs are long: look at them last.
$started=$null
if($Disk-and$First-and$Second){
 $options=@('--disk',$Disk,'--floppy35',$First)
 $started=[ordered]@{stay=(Start-Swap '' $options @('5000','1200'));change=(Start-Swap '' $options @('5000',">2=$Second",'1200'))
  later=(Start-Swap '' @('--disk',$Disk) @('5000',">2=$Second",'1200'));none=(Start-Swap '' @('--disk',$Disk) @('5000','1200'))}
}
# The window: choose files in it, look at what it says, put a disk out, close it. Then without wish.
$texts=Join-Path $work 'texts.txt';$named=New-File 'ディスク 2.2mg' ([IO.File]::ReadAllBytes($b))
function Get-TclPath([string]$Path){'{'+$Path.Replace('\','/')+'}'}
$tcl=@"
proc ::t-line {role} {string cat [.disks.d`$role.now cget -text] | [.disks.d`$role.next cget -text] | [.disks.d`$role.b.eject instate disabled]}
proc ::t-write {} {set f [open $(Get-TclPath $texts) a]; fconfigure `$f -encoding utf-8; puts `$f [::t-line 2]; puts `$f [::t-line 3]; close `$f}
proc ::t-choose {role path} {set ::gsdisk::ask [list ::t-answer `$path]; .disks.d`$role.b.choose invoke}
proc ::t-answer {path args} {return `$path}
after 100 {::t-write; ::t-choose 2 $(Get-TclPath $named)}
after 600 {::t-write; ::t-choose 3 $(Get-TclPath $short)}
after 1100 {::t-write; ::t-choose 3 {}; .disks.d3.b.eject invoke}
after 1600 {::t-write; .disks.close invoke}
"@
$result=Assert-Shows (Start-Swap '' $disks @('T','?','400','?') @{T_TCL=$tcl}) @('1 a.2mg 4 d.dsk kept 3 listed 3','2 2.2mg -1 none kept 3 listed 3') 'files chosen in the window'
$expected=@('a.2mg||0','d.dsk||0','a.2mg|この画面を閉じると交換します: ディスク 2.2mg|0','d.dsk||0',
 'a.2mg|この画面を閉じると交換します: ディスク 2.2mg|0','d.dsk|ファイルの大きさが違います|0',
 'a.2mg|この画面を閉じると交換します: ディスク 2.2mg|0','d.dsk|この画面を閉じると取り出します|0')
$said=@([IO.File]::ReadAllLines($texts));Assert-That (($said-join"`n")-ceq($expected-join"`n")) "what the window says: $($said-join' / ')"
$result=Assert-Shows (Start-Swap '' $disks @('T','5','?') @{PATH="$env:SystemRoot\System32"}) @('1 a.2mg 4 d.dsk kept 2 listed 2') 'no wish: the machine goes on'
Assert-That ($result.Text.Contains('Tcl/Tk (wish) が必要です')) "no wish: a message, $($result.Text)"

# What the save keeps, over several runs.
function Invoke-Kept([string[]]$Options,[string[]]$Steps,[string[]]$Expected,[string]$Name){Assert-Shows (Start-Swap 'kept' ($disks+$Options) $Steps) $Expected $Name}
[void](Invoke-Kept @() @('w2=11',">2=$b",'400','w2=12',">2=$c",">3=$f",'400','w3=13','?') @('3 c.2mg 13 f.dsk kept 5 listed 5') 'the first run')
$set=@(Get-ChildItem -LiteralPath (Join-Path $work 'kept') -Directory)[0].FullName
$names=@(Get-ChildItem -LiteralPath "$set/1" -File|ForEach-Object Name|Sort-Object)-join' '
Assert-That ($names-ceq'disk.2mg disks.dat floppy35.2mg floppy525.dsk pram.bin save.dat state.bin swap-2.2mg swap-3.2mg swap-4.dsk') "the files of the save: $names"
$expected=[IO.File]::ReadAllBytes($b);for($i=0;$i-lt512;$i++){$expected[64+1500*512+$i]=12}
Assert-That ([Convert]::ToHexString([IO.File]::ReadAllBytes("$set/1/swap-2.2mg"))-ceq[Convert]::ToHexString($expected)) 'a disk that was changed is a complete 2IMG'
[void](Invoke-Kept @('--resume') @('?',">2=$b",'400','?') @('3 c.2mg 13 f.dsk kept 2 listed 5','12 b.2mg 13 f.dsk kept 2 listed 5') '--resume goes on with the disks of the end')
[void](Invoke-Kept @() @('?',">2=$b",">3=$f",'400','?',">2=$a",'400','?') @('11 a.2mg 4 d.dsk kept 2 listed 5','12 b.2mg 13 f.dsk kept 2 listed 5','11 a.2mg 13 f.dsk kept 2 listed 5') 'a normal start uses the disks of the command line, with their changes')
[void](Invoke-Kept @() @('<2','400','?') @('-1 none 4 d.dsk kept 1 listed 5') 'ending with an empty drive')
[void](Invoke-Kept @('--resume') @('?',">2=$b",'400','?') @('-1 none 4 d.dsk kept 1 listed 5','12 b.2mg 4 d.dsk kept 2 listed 5') '--resume with an empty drive')
foreach($original in @($a,1),@($b,2),@($c,3)){Assert-That ([IO.File]::ReadAllBytes($original[0])[64+1500*512]-eq$original[1]) 'the original file is never written'}
# Damage of the list and of a kept disk; a save without a list, from an older version.
$slot=@(1,2|Sort-Object {-[BitConverter]::ToInt64([IO.File]::ReadAllBytes("$set/$_/save.dat"),8)})[0]
$file="$set/$slot/disks.dat";$good=[IO.File]::ReadAllBytes($file);$changed=[byte[]]$good.Clone();$changed[100]=$changed[100]-bxor1;[IO.File]::WriteAllBytes($file,$changed)
$result=Wait-Program (Start-Swap 'kept' $disks @('?'));Assert-That ($result.Exit-eq1-and$result.Text.Contains('保存データを読めません')) "a damaged list: $($result.Text)"
[IO.File]::WriteAllBytes($file,$good)
$file="$set/$slot/swap-2.2mg";$goodDisk=[IO.File]::ReadAllBytes($file);$changed=[byte[]]$goodDisk.Clone();$changed[5000]=9;[IO.File]::WriteAllBytes($file,$changed)
$result=Wait-Program (Start-Swap 'kept' $disks @(">2=$b",'400','?'))
Assert-That ($result.Exit-eq1-and$result.Text.Contains('REFUSED')-and$result.Text.Contains('保存できませんでした')-and@(Get-Shows $result)[0].StartsWith('11 a.2mg')) "a damaged disk: $($result.Text)"
[IO.File]::WriteAllBytes($file,$goodDisk);Remove-Item -LiteralPath "$set/$slot/disks.dat"
[void](Invoke-Kept @() @('?') @('11 a.2mg 4 d.dsk kept 2 listed 2') 'a save without a list')

if($started){
 $pictures=@{}
 foreach($name in $started.Keys){$result=Wait-Program $started[$name] 300000;Assert-That ($result.Exit-eq0) "$name`: $($result.Text)"
  $pictures[$name]=[regex]::Match($result.Text,'(?m)PICTURE (.*)$').Groups[1].Value}
 Assert-That ($pictures.stay-cne$pictures.change) "System 6 shows the new disk: $($pictures.stay) / $($pictures.change)"
 Assert-That ($pictures.none-cne$pictures.later) "System 6 shows a disk in a drive that was empty: $($pictures.none) / $($pictures.later)"
}
Get-ChildItem -LiteralPath $work -Recurse -File -Filter 'state.bin'|Remove-Item
[ordered]@{success=$true;checks=$script:checks;work=$work}|ConvertTo-Json
