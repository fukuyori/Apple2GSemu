#requires -Version 7.0
<#
Checks the list of start scripts (src/app-pick.fs): what it shows, what it remembers, how it starts a script and what it
says after a failure. The window runs in Tk but stays hidden. The second process is a stand-in that shows its arguments;
no ROM is needed.
#>
[CmdletBinding()]
param([string]$Sigma='sigma')
$ErrorActionPreference='Stop';Set-StrictMode -Version Latest
$root=Split-Path -Parent $PSScriptRoot
$exe=(Get-Command $Sigma -CommandType Application -ErrorAction Stop|Select-Object -First 1).Source
$relative="build/app-pick-$([guid]::NewGuid().ToString('N'))";$work=Join-Path $root $relative
[void][IO.Directory]::CreateDirectory($work)
. (Join-Path $PSScriptRoot 'app-parts.ps1')
[IO.File]::WriteAllText((Join-Path $work 'pick.fs'),@"
$head
ALSO GRAPHICS ALSO EXTENSION ALSO GS
\ Tk runs the text of T_TCL in place of showing the window.
: T-HIDE GS-PICK-SCRIPT GS-PICK-SCRIPT-LENGTH S" wm deiconify .pick" SEARCH 0= THROW DROP S" eval `$::env(T_TCL)" ROT SWAP MOVE ;
: T-CHILD ( -- ) \ says its arguments; fails for a script named bad
 ." CHILD" ARGC @ 1 ?DO ."  <" I ARG TYPE ." >" LOOP CR
 2 ARG S" bad" SEARCH NIP NIP IF ." apple2gs: 理由はこれです" CR QUIT THEN 2 ARG S" quiet" SEARCH NIP NIP IF QUIT THEN ;
: T-MAIN ARGC @ 1 > IF T-CHILD EXIT THEN T-HIDE GS-PICK IF ." SHOWN" ELSE ." NO WINDOW" THEN CR DEPTH IF ." DEPTH" CR QUIT THEN ;
' T-MAIN APP-ENTRY!
SAVESYS $relative/pick.exe
BYE
"@)
$built=Wait-Program (Start-Program $exe @('-m256M',"$relative/pick.fs")) 60000
$program=Join-Path $work 'pick.exe'
if($built.Exit-ne0-or-not(Test-Path $program)){throw "Building the player failed.`n$($built.Text)"}
function New-Script([string]$Name,[string]$Text){$path=Join-Path $work $Name;[void][IO.Directory]::CreateDirectory((Split-Path $path));[IO.File]::WriteAllText($path,$Text)}
New-Script 'ゲーム [1] {a}/a.boot' "# 最初の説明`r`n# 2行目`r`nROM `"x`"`r`n"
New-Script 'ゲーム [1] {a}/b keys.boot' "`n# 操作つき`nROM `"x`"`nTYPE `"RUN`"`n"
New-Script 'ゲーム [1] {a}/c.boot' "ROM `"x`"`nRESUME`n"
New-Script 'ゲーム [1] {a}/d bad.boot' "`u{FEFF}# 失敗する`nROM `"x`"`n"
New-Script 'ゲーム [1] {a}/e quiet.boot' "ROM `"x`"`n"
New-Script 'ゲーム [1] {a}/note.txt' 'no'
New-Script 'other/z.boot' "# 別`nNO-SAVE`n"
[void][IO.Directory]::CreateDirectory((Join-Path $work 'empty'))
$games=(Join-Path $work 'ゲーム [1] {a}')-replace'\\','/';$other=(Join-Path $work 'other')-replace'\\','/';$empty=(Join-Path $work 'empty')-replace'\\','/'
$common=@'
proc ::t {args} {set f [open $::env(T_OUT) a]; fconfigure $f -encoding utf-8; puts $f [join $args |]; close $f}
proc ::rows {} {set r {}; foreach i [.pick.list children {}] {lappend r [join [.pick.list item $i -values] =]}; join $r ,}
proc ::state {} {list [file tail [lindex [.pick.list selection] 0]] $::gspick::resume [.pick.resume instate disabled] [.pick.b.run instate disabled] [.pick.note cget -text]}
proc ::pick {name} {.pick.list selection set [list [file join $::gspick::folder $name]]; update}
set ::turn [expr {[file exists $::env(T_OUT)] ? [llength [split [string trim [read [set f [open $::env(T_OUT)]]][close $f]] \n]] : 0}]
update
'@
# Each start has a settings folder and an output of its own.
function Start-Pick([string]$State,[string]$Tcl,[hashtable]$More=@{},[string]$Out=$State){
 Start-Program $program @() (@{LOCALAPPDATA=(Join-Path $work $State);T_OUT=(Join-Path $work "$Out.txt");T_TCL="$common`n$Tcl"}+$More)
}
function Get-Said([string]$Out){$path=Join-Path $work "$Out.txt";if(Test-Path $path){[IO.File]::ReadAllText($path).Replace("`r",'').Trim()}else{''}}
function Get-Settings([string]$State){$path=Join-Path $work "$State/Apple2gs/settings.txt";if(Test-Path $path){[IO.File]::ReadAllText($path)}else{''}}
$change="proc ::ask {args} {return {$games}}; set ::gspick::ask ::ask; ::gspick::change; update"
$first=Start-Pick 'first' "$change; ::t {*}[::state] [::rows]; ::pick a.boot; ::t {*}[::state]; ::pick {b keys.boot}; ::t {*}[::state]; ::pick c.boot; ::t {*}[::state]; sigma_event c"
$blank=Start-Pick 'blank' "proc ::ask {args} {return {$empty}}; set ::gspick::ask ::ask; ::gspick::change; update; ::t {*}[::state]; ::gspick::run; proc ::ask {args} {return {}}; ::gspick::change; sigma_event c"
$resume=Start-Pick 'resume' "$change; ::pick a.boot; .pick.resume invoke; ::gspick::run"
$keys=Start-Pick 'keys' "$change; ::pick a.boot; .pick.resume invoke; ::pick {b keys.boot}; ::gspick::run; ::gspick::run"
$always=Start-Pick 'always' "$change; ::pick c.boot; ::gspick::run"
# After a failure the list comes back with the reason and the same script; then another one runs.
$failed=Start-Pick 'failed' "if {`$::turn == 0} {$change; ::pick {d bad.boot}; ::t first; ::gspick::run} elseif {`$::turn == 1} {::t {*}[::state]; ::pick {e quiet.boot}; ::gspick::run} else {::t {*}[::state]; ::pick a.boot; ::gspick::run}"
$none=Start-Pick 'none' '' @{PATH="$env:SystemRoot\System32";SIGMA_WISH='no-such-wish'}
$bad=Join-Path $work 'broken/Apple2gs/settings.txt';[void][IO.Directory]::CreateDirectory((Split-Path $bad));[IO.File]::WriteAllText($bad,"APPLE2GS-SETTINGS 1`nSTART zz}{[exit]`nOTHER kept`n")
$broken=Start-Pick 'broken' "::t ok; $change; sigma_event c"
$result=Wait-Program $first;Assert-That ($result.Exit-eq0-and$result.Text.Trim()-ceq'SHOWN') "closing the list: $($result.Exit) $($result.Text)"
$said=Get-Said 'first'
Assert-That ($said-ceq"a.boot|0|0|0||最初の説明=a.boot,操作つき=b keys.boot,c=c.boot,失敗する=d bad.boot,e quiet=e quiet.boot`na.boot|0|0|0|`nb keys.boot|0|1|0|`nc.boot|1|1|0|") "the list: $said"
$hex=[Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes($games))
Assert-That ((Get-Settings 'first')-ceq"APPLE2GS-SETTINGS 1`nSTART $hex # $games`n") "the folder is kept: $(Get-Settings 'first')"
$result=Wait-Program $blank;Assert-That ($result.Exit-eq0-and(Get-Said 'blank')-ceq'|0|1|1|このフォルダーに起動スクリプト(.boot)がありません。「変更…」で選んでください。') "an empty folder: $(Get-Said 'blank') $($result.Text)"
$result=Wait-Program $resume;Assert-That ($result.Exit-eq0-and$result.Text.Trim()-ceq"CHILD <--script> <$games/a.boot> <--resume>`nSHOWN") "with --resume: $($result.Text)"
$result=Wait-Program $keys;Assert-That ($result.Exit-eq0-and$result.Text.Trim()-ceq"CHILD <--script> <$games/b keys.boot>`nSHOWN") "a script with keys, never with --resume, once: $($result.Text)"
$result=Wait-Program $always;Assert-That ($result.Exit-eq0-and$result.Text.Trim()-ceq"CHILD <--script> <$games/c.boot>`nSHOWN") "RESUME is in the script: $($result.Text)"
$result=Wait-Program $failed;$said=Get-Said 'failed'
Assert-That ($result.Exit-eq0-and$said-ceq"first`nd bad.boot|0|0|0|CHILD <--script> <$games/d bad.boot>`n理由はこれです`ne quiet.boot|0|0|0|CHILD <--script> <$games/e quiet.boot>") "back to the list: $said / $($result.Text)"
Assert-That ($result.Text.Contains("<$games/a.boot>")-and(Get-Settings 'failed').Contains(" # $games/a.boot`n")) 'another script after the failures'
$result=Wait-Program $none;Assert-That ($result.Exit-eq0-and$result.Text.Trim()-ceq'NO WINDOW') "without wish: $($result.Text)"
$result=Wait-Program $broken;Assert-That ($result.Exit-eq0-and(Get-Said 'broken')-ceq'ok'-and(Get-Settings 'broken')-ceq"APPLE2GS-SETTINGS 1`nOTHER kept`nSTART $hex # $games`n") "a damaged line: $($result.Text) $(Get-Settings 'broken')"
# The next start opens where the last one was; found through the PATH as well.
$again=Start-Pick 'failed' '::t {*}[::state]; sigma_event c' @{} 'again'
[void](Wait-Program $again);Assert-That ((Get-Said 'again')-ceq'a.boot|0|0|0|') "the last script is chosen: $(Get-Said 'again')"
$shell=Start-Program "$env:SystemRoot\System32\cmd.exe" @('/d','/c','pick') @{PATH="$work;$env:PATH";LOCALAPPDATA=(Join-Path $work 'path');T_OUT=(Join-Path $work 'path.txt');T_TCL="$common`n$change; ::pick a.boot; ::gspick::run"}
$result=Wait-Program $shell;Assert-That ($result.Exit-eq0-and$result.Text.Contains('CHILD <--script>')) "started by name: $($result.Text)"
[ordered]@{success=$true;checks=$script:checks;work=$work}|ConvertTo-Json
