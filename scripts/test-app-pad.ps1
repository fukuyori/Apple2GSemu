#requires -Version 7.0
<#
.SYNOPSIS
Check the gamepad of the standalone player: its keys, the files of the keys, and the window. No gamepad is needed and no window appears.
#>
[CmdletBinding()]
param([string]$Rom='roms/ROM',[string]$McuRom='roms/341s0345.bin',[string]$Sigma='sigma')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$relative='build/app-pad-'+[guid]::NewGuid().ToString('N')
$work=Join-Path $root $relative
[void][IO.Directory]::CreateDirectory($work)
. (Join-Path $PSScriptRoot 'app-parts.ps1')
function Resolve-Input([string]$Path){(Resolve-Path -LiteralPath $(if([IO.Path]::IsPathRooted($Path)){$Path}else{Join-Path $root $Path})).Path}
$Rom=Resolve-Input $Rom;$McuRom=Resolve-Input $McuRom
# T_DO is a list of steps: m the parts held, k the usage held on the keyboard, f the focus (0 or 1), number: so many pictures,
# j axis value: the stick (j0-32768), J show the joystick of the guest, <3 out, >3=path in, ? show the held keys and the first key, T the disk window with the text of T_TCL.
[IO.File]::WriteAllText((Join-Path $work 'pad.fs'),@"
$head
ALSO GRAPHICS ALSO EXTENSION ALSO GS
VARIABLE T-MASK VARIABLE T-KEY VARIABLE T-SEEN CREATE T-AXES 0 , 0 ,
: T-LEAN ( axis -- value ) CELLS T-AXES + @ ;
: T-PAD ( -- mask ) T-MASK @ ;
: T-HELD? ( usage -- flag ) T-KEY @ = ;
: T-NUMBER ( address length -- n ) 0 0 2SWAP >NUMBER 2DROP DROP ;
: T-SHOW ." SHOW" 256 0 DO GS-ADB-KEYBOARD-HID I + C@ IF SPACE I 0 <# #S #> TYPE THEN LOOP ."  map " GS-PAD-MAP C@ . CR ;
: T-TK GS-DISK-SCRIPT GS-DISK-SCRIPT-LENGTH S" wm deiconify .disks" SEARCH 0= THROW DROP S" eval `$::env(T_TCL) " ROT SWAP MOVE GS-DISK-WINDOW ;
: T-PUT { address length role -- } address GS-DISK-FILE 3 CELLS + ! length GS-DISK-FILE 4 CELLS + ! role GS-DISK-CHOOSE ;
: T-STEP { address length -- }
 address C@ CASE
  [CHAR] m OF address length 1 /STRING T-NUMBER T-MASK ! ENDOF
  [CHAR] k OF address length 1 /STRING T-NUMBER T-KEY ! ENDOF
  [CHAR] f OF address length 1 /STRING T-NUMBER GS-INPUT-KEYBOARD-FOCUSED ! ENDOF
  [CHAR] j OF address 2 + length 2 - T-NUMBER 32768 - address 1+ C@ 48 - CELLS T-AXES + ! ENDOF
  [CHAR] J OF .`" SHOW joy `" GS-JOY-AT @ . GS-JOY-AT CELL+ @ . CR ENDOF
  [CHAR] < OF GS-DISK-EMPTY 3 GS-DISK-WANT ENDOF
  [CHAR] > OF address 3 + length 3 - 3 T-PUT ENDOF
  [CHAR] ? OF T-SHOW ENDOF
  [CHAR] T OF T-TK ENDOF
  address length T-NUMBER 0 ?DO 1 GS-PLAYER-RUN DROP GS-PLAYER-ERROR @ THROW LOOP ENDCASE ;
: T-STEPS { address length | at -- }
 BEGIN length WHILE address length [CHAR] | GS-APP-UNTIL TO at
  address at T-STEP at length < IF 1 +TO at THEN address at + TO address length at - TO length REPEAT ;
: T-RUN ( -- failed? )
 GS-APP-LOAD 3849984000 GS-APP-BEGIN 0 GS-PLAYER-WAIT-MS ! ['] GS-APP-HOST GS-PLAYER-INPUT-XT !
 ['] T-PAD GS-PAD-XT ! ['] T-LEAN GS-PAD-LEAN-XT ! ['] T-HELD? GS-INPUT-HOST-HELD-XT ! TRUE GS-INPUT-KEYBOARD-FOCUSED !
 S" T_DO" GETENV T-STEPS GS-PLAYER-STOP! 1 GS-PLAYER-RUN DROP 0 GS-APP-ENDED ;
: T-MAIN GS-APP-ARGUMENTS GS-APP-START <> IF QUIT THEN
 ." REAL " GS-PAD-READ . CR
 ['] T-RUN CATCH GS-APP-GIVE-LOCK DUP GS-APP-FAILED = IF DROP QUIT THEN THROW IF QUIT THEN DEPTH IF ." DEPTH" CR QUIT THEN ;
' T-MAIN APP-ENTRY!
SAVESYS $relative/pad.exe
BYE
"@)
$built=Wait-Program (Start-Program $exe @('-m256M',"$relative/pad.fs")) 60000
$program=Join-Path $work 'pad.exe'
if($built.Exit-ne0-or-not(Test-Path $program)){throw "Building the player failed.`n$($built.Text)"}
Add-Type -TypeDefinition 'public static class PadCrc{public static uint Of(byte[] b){uint c=0xFFFFFFFF;foreach(byte x in b){c^=x;for(int i=0;i<8;i++)c=(c&1)!=0?(c>>1)^0xEDB88320:c>>1;}return ~c;}}'
function New-Disk([string]$Name,[byte]$Mark){$bytes=[byte[]]::new(143360);$bytes[0]=$Mark;New-File $Name $bytes}
function Get-PadName([string]$Path){$bytes=[IO.File]::ReadAllBytes($Path);'{0:X8}-{1:X}' -f [PadCrc]::Of($bytes),$bytes.Length}
$a=New-Disk 'a.dsk' 1;$b=New-Disk 'b.dsk' 2;$hard=New-File 'hard.2mg' (New-Image 32)
# Each run has a settings file of its own, under the folder that stands for LOCALAPPDATA.
function Get-Settings([string]$State){Join-Path $work "$State/Apple2gs/settings.txt"}
function New-Pads([string]$State,[hashtable]$Files,[string]$End="`n"){
 $path=Get-Settings $State;[void][IO.Directory]::CreateDirectory((Split-Path $path))
 $lines=@('APPLE2GS-SETTINGS 1','# by hand','OTHER kept')+@(foreach($name in $Files.Keys|Sort-Object){$bytes=[byte[]]::new(40);foreach($part in $Files[$name].Keys){$bytes[$part]=$Files[$name][$part]};"PAD $name $([Convert]::ToHexString($bytes))"})
 [IO.File]::WriteAllText($path,($lines-join$End)+$End)
}
function Start-Pad([string]$State,[string[]]$Options,[string[]]$Steps,[hashtable]$More=@{}){
 Start-Program $program (@('--rom',$Rom,'--mcu-rom',$McuRom)+$Options) (@{T_DO=($Steps-join'|');LOCALAPPDATA=(Join-Path $work $State)}+$More)
}
function Assert-Shows($Started,[string[]]$Expected,[string]$Name){
 $result=Wait-Program $Started 120000;$shows=@([regex]::Matches($result.Text,'(?m)SHOW ([^\n]*)')|ForEach-Object {$_.Groups[1].Value.Trim()})
 Assert-That ($result.Exit-eq0-and($shows-join"`n")-ceq($Expected-join"`n")) "$Name`: exit $($result.Exit), $($shows-join' / ')`n$($result.Text)"
}
# Button 1: Space. Hat up: arrow. Stick up: the same arrow. Button 2: Command.
$common=@{'common'=@{0=44;1=231;32=82;38=82}}
New-Pads 'keys' $common
$keys=Start-Pad 'keys' @() @('5','?','m1','2','?','m3','2','?',"m$(1L-shl32)",'2','?',"m$((1L-shl32)-bor(1L-shl38))",'2','?',"m$(1L-shl38)",'2','?','m0','2','?',
 'm1','2','k44','m0','2','?','k0','2','?','m1','2','f0','m0','2','?','f1','2','?','m4','2','?')
# The keypad: two directions are the key between them, from the hat, the stick or both; Command beside it.
New-Pads 'keypad' @{'common'=@{0=231;32=96;33=94;34=90;35=92;36=92;37=94;38=96;39=90}}
function Get-Mask([int[]]$Parts){$m=0L;foreach($part in $Parts){$m=$m-bor(1L-shl$part)};"m$m"}
$keypad=Start-Pad 'keypad' @() (@('5')+@(foreach($parts in @(32),@(32,33),@(33),@(33,34),@(34,35),@(35,32),@(0,38,37),@(39,36),@(32,37),@()){Get-Mask $parts;'2';'?'})+
 @((Get-Mask 32,33),'2','k96','2','?','k97','m0','2','?','k0','2','?'))
# The joystick: the real position of the stick, all the way for the hat, the middle without focus, and it stays when its disk goes out.
New-Pads 'joystick' @{(Get-PadName $a)=@{0=231;4=4;32=240;33=241;34=242;35=243;36=243;37=241;38=240;39=242};'common'=@{4=5}}
$joystick=Start-Pad 'joystick' @('--floppy525',$a,'--state-dir',(Join-Path $work 'elsewhere')) (@('5','J','j00','j165535','2','J','j040000','j120000','2','J','j032768','j132768')+
 @(foreach($parts in @(32,33),@(34,35),@(37),@(0,4)){Get-Mask $parts;'2';'J'})+@('?','j00','2','J','f0','2','J','f1','2','J','<3','200','J','?'))
New-Pads 'disks' (@{'common'=@{0=4};(Get-PadName $a)=@{0=5};(Get-PadName $hard)=@{0=6}})
$disks=Start-Pad 'disks' @('--disk',$hard,'--floppy525',$a) @('2','m1','2','?','<3','200','?',">3=$b",'200','?',">3=$a",'400','?')
$only=Start-Pad 'disks' @('--floppy525',$b) @('2','m1','2','?')
New-Pads 'none' @{};$none=Start-Pad 'none' @() @('2','m1','2','?')
$hardKeys=Start-Pad 'disks' @('--disk',$hard) @('2','m1','2','?')
New-Pads 'short' @{'common'=@{0=44}};[IO.File]::WriteAllText((Get-Settings 'short'),[IO.File]::ReadAllText((Get-Settings 'short')).Substring(0,90)+"`n");$short=Start-Pad 'short' @() @('2','m1','2','?')
# The window: what it offers, a button that is pressed, a choice, the usual keys, save; then remove.
$texts=Join-Path $work 'texts.txt'
$tcl=@"
proc ::t-write {args} {set f [open {$($texts.Replace('\','/'))} a]; fconfigure `$f -encoding utf-8; puts `$f [join `$args |]; close `$f}
proc ::bgerror {message} {::t-write ERROR `$message; sigma_event c}
after 50 {rename ::gspad::start ::gspad::t-start
 proc ::gspad::start {} {rename ::toplevel ::t-top; proc ::toplevel {w} {::t-top `$w; wm withdraw `$w}; ::gspad::t-start; rename ::toplevel {}; rename ::t-top ::toplevel}}
after 100 {.disks.pad invoke}
after 700 {::t-write [llength `$::gspad::targets] [.pad.target get] [.pad.list selection] [.pad.e.now cget -text] [.pad.e.key get]
 .pad.e.key set Tab; ::gspad::assign; ::t-write [lindex `$::gspad::codes 2] [.pad.b.remove instate disabled]; .pad.b.save invoke}
after 900 {.disks.pad invoke; .pad.target current 0; ::gspad::choose; ::t-write [.pad.note cget -text]
 .pad.e.jkli invoke; ::t-write {*}[lrange `$::gspad::codes 0 4] {*}[lrange `$::gspad::codes 32 39]
 .pad.e.keypad invoke; ::t-write {*}[lrange `$::gspad::codes 0 4] {*}[lrange `$::gspad::codes 32 39]
 .pad.e.joystick invoke; ::t-write {*}[lrange `$::gspad::codes 0 4] {*}[lrange `$::gspad::codes 32 39] [.pad.list set 33 key]
 .pad.e.arrows invoke; ::t-write {*}[lrange `$::gspad::codes 0 4] {*}[lrange `$::gspad::codes 32 39]; .pad.b.save invoke}
after 1100 {.disks.pad invoke; ::t-write [.pad.target get] [.pad.b.remove instate disabled]; .pad.target current 1; ::gspad::choose; .pad.b.remove invoke}
after 1300 {.disks.pad invoke; ::t-write {*}[.pad.target cget -values]; .pad.b.cancel invoke}
after 1500 {.disks.close invoke}
"@
New-Pads 'window' $common "`r`n"
$window=Start-Pad 'window' @('--disk',$hard,'--floppy525',$a) @('2','m4','T','2','?','m1','2','?') @{T_TCL=$tcl}

Assert-Shows $keys @('map 44','44 map 44','44 231 map 44','82 map 44','82 map 44','82 map 44','map 44','44 map 44','map 44','44 map 44','map 44','map 44') 'the keys of the gamepad'
Assert-Shows $keypad @('96 map 231','97 map 231','94 map 231','91 map 231','89 map 231','95 map 231','97 231 map 231','89 map 231','97 map 231','map 231',
 '96 97 map 231','97 map 231','map 231') 'the corners of the keypad'
Assert-Shows $joystick @('joy 128 128','joy 0 255','joy 156 78','joy 255 0','joy 0 255','joy 128 128','joy 128 128','4 231 map 231','joy 0 128','joy 128 128','joy 0 128','joy 0 128','4 231 map 231') 'the joystick'
Assert-Shows $disks @('5 map 5','5 map 5','5 map 5','5 map 5') 'the keys of the disk at the start stay'
Assert-Shows $only @('4 map 4') 'a disk without keys of its own'
Assert-Shows $none @('map 0') 'no keys at all'
Assert-Shows $hardKeys @('6 map 6') 'the hard disk alone has its keys'
Assert-Shows $short @('map 0') 'a line cut short'
Assert-Shows $window @('44 map 231','231 map 231') 'the keys saved in the window are used at once'
$said=@([IO.File]::ReadAllLines($texts))-join"`n"
$own='起動ディスク: a.dsk'
Assert-That ($said-ceq"2|すべてのディスク（使用中）|2|ボタン 3|なし`n43|0`nこの対象には、まだ設定がありません。`n231|230|44|40|0|12|15|14|13|13|15|12|14`n231|230|44|40|0|96|94|90|92|92|94|96|90`n231|230|44|40|0|240|241|242|243|243|241|240|242|ジョイスティック→`n231|230|44|40|0|82|79|81|80|80|79|82|81`n${own}（使用中）|0`n${own}（使用中）|すべてのディスク") "what the window says: $said"
$file=[IO.File]::ReadAllText((Get-Settings 'window'))
$bytes=[byte[]]::new(40);$bytes[0]=231;$bytes[1]=230;$bytes[2]=44;$bytes[3]=40;$i=32;foreach($code in 82,79,81,80,80,79,82,81){$bytes[$i++]=$code}
Assert-That ($file.StartsWith("APPLE2GS-SETTINGS 1`n# by hand")-and$file.Contains("`nOTHER kept")-and$file.Contains("`nPAD $(Get-PadName $a) $([Convert]::ToHexString($bytes)) # a.dsk`n")-and-not$file.Contains('PAD common')) "the file of the window: $file"
Assert-That (-not(Test-Path (Join-Path $work 'elsewhere/gamepads'))) 'nothing of the keys in the folder of --state-dir'
Get-ChildItem -LiteralPath $work -Recurse -File -Include 'state.bin','pad.exe'|Remove-Item
[ordered]@{success=$true;checks=$script:checks;work=$work;output="APP-PAD-CHECKS $script:checks APP-PAD-PASS"}|ConvertTo-Json
