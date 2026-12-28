#requires -Version 7.0
<#
.SYNOPSIS
Check the start script of the standalone player: settings, mistakes, and commands run by the real ROM. No window.
#>
[CmdletBinding()]
param([string]$Rom='roms/ROM',[string]$McuRom='roms/341s0345.bin',[string]$Sigma='sigma')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$relative='build/app-script-'+[guid]::NewGuid().ToString('N')
$work=Join-Path $root $relative
[void][IO.Directory]::CreateDirectory($work)
. (Join-Path $PSScriptRoot 'app-parts.ps1')
function Resolve-Input([string]$Path){(Resolve-Path -LiteralPath $(if([IO.Path]::IsPathRooted($Path)){$Path}else{Join-Path $root $Path})).Path}
$Rom=Resolve-Input $Rom;$McuRom=Resolve-Input $McuRom
# T_DO: "show" prints the options and ends; a number runs so many pictures at most, until the script has ended.
[IO.File]::WriteAllText((Join-Path $work 'script.fs'),@"
$head
ALSO GRAPHICS ALSO EXTENSION ALSO GS
: T-OPTION ( option -- ) DUP GS-APP-GIVEN? IF DUP GS-APP-NAME TYPE ." =[" GS-APP-VALUE TYPE ." ]" CR ELSE DROP THEN ;
: T-SHOW GS-APP-ROM T-OPTION GS-APP-MCU-ROM T-OPTION GS-APP-PRAM T-OPTION GS-APP-DISK T-OPTION GS-APP-FLOPPY35 T-OPTION
 GS-APP-FLOPPY525 T-OPTION GS-APP-CHAR-ROM T-OPTION GS-APP-STATE-DIR T-OPTION GS-APP-RESUME T-OPTION GS-APP-NO-SAVE T-OPTION
 GS-APP-NO-SOUND T-OPTION GS-APP-INTERLEAVE3 T-OPTION ." COMMANDS " GS-SCRIPT-ON @ . CR ;
: T-SCREEN 192 0 DO ." | " 40 0 DO J I GS-VIDEO-TEXT-ADDRESS GS-SLOW +
  GS-MMU-80COL @ IF DUP 65536 + C@ GS-SCRIPT-ASCII EMIT THEN C@ GS-SCRIPT-ASCII EMIT LOOP CR 8 +LOOP ;
: T-HELD ( -- n ) 0 128 0 DO GS-ADB-KEYBOARD-HELD I + C@ IF 1+ THEN LOOP ;
: T-RUN ( -- failed? )
 GS-APP-LOAD 3849984000 GS-APP-BEGIN 0 GS-PLAYER-WAIT-MS ! ['] GS-APP-HOST GS-PLAYER-INPUT-XT ! GS-SCRIPT-START
 S" T_DO" GETENV 0 0 2SWAP >NUMBER 2DROP DROP
 0 DO GS-SCRIPT-ON @ 0= IF LEAVE THEN 1 GS-PLAYER-RUN DROP GS-PLAYER-ERROR @ THROW LOOP
 T-SCREEN ." HELD " T-HELD . ." ON " GS-SCRIPT-ON @ . ." FRONT " GS-INPUT-KEYBOARD-FOCUS-XT @ ['] WINDOW-FOCUSED? = . CR
 ." DRIVES " 4 2 DO I GS-DISK-IN? IF I GS-DISK-NOW @ GS-DISK GS-DISK-NAME DUP 5 - 0 MAX /STRING TYPE SPACE ELSE ." none " THEN LOOP CR
 GS-PLAYER-STOP! 1 GS-PLAYER-RUN DROP 0 GS-APP-ENDED ;
: T-MAIN GS-APP-ARGUMENTS GS-APP-START <> IF QUIT THEN
 S" T_DO" GETENV S" show" COMPARE 0= IF T-SHOW DEPTH IF ." DEPTH" CR QUIT THEN EXIT THEN
 ['] T-RUN CATCH GS-APP-GIVE-LOCK DUP GS-APP-FAILED = IF DROP QUIT THEN THROW IF QUIT THEN DEPTH IF ." DEPTH" CR QUIT THEN ;
' T-MAIN APP-ENTRY!
SAVESYS $relative/script.exe
BYE
"@)
$built=Wait-Program (Start-Program $exe @('-m256M',"$relative/script.fs")) 60000
$program=Join-Path $work 'script.exe'
if($built.Exit-ne0-or-not(Test-Path $program)){throw "Building the player failed.`n$($built.Text)"}
$count=0
function New-Script([string]$Text){$script:count++;New-File "s$($script:count).boot" ([Text.UTF8Encoding]::new($false).GetBytes($Text))}
function Start-Script([string]$Text,[string[]]$Options=@(),[string]$Do='show'){Start-Program $program (@('--script',(New-Script $Text))+$Options) @{T_DO=$Do}}

# The long runs with the ROM go on while the short ones are checked.
[void](New-File 'a.dsk' ([byte[]]::new(143360)));$bytes=[byte[]]::new(143360);$bytes[0]=1;[void](New-File 'b.dsk' $bytes)
$machine="ROM `"$Rom`"`nMCU-ROM `"$McuRom`"`nNO-SAVE`n"
$basic="WAIT `"Check startup device`"`nRESET`nTIMEOUT 30000`nWAIT `"]`"`n"
$typed=Start-Script ($machine+$basic+"TYPE `"PRINT 6*7`"`nWAIT `"42`"`nTYPE `"PR#3`"`nSLEEP 1000`nTYPE `"PRINT `"a+B`";CHR`$(33)`"`nWAIT `"a+B!`"`nKEY SHIFT+1`nKEY z`nKEY +`nKEY RETURN`nWAIT `"ERROR`"") @() '9000'
$late=Start-Script ($machine+"TIMEOUT 2000`nWAIT `"no such text`"`nRESET") @() '1000'
$swap=Start-Script ($machine+"FLOPPY525 `"a.dsk`"`nSLEEP 100`nINSERT 525 `"b.dsk`"`nEJECT 35`nKEY COMMAND+OPTION+A 200") @() '1000'
$out=Start-Script ($machine+"FLOPPY525 `"a.dsk`"`nEJECT 525") @() '1000'
$gone=Start-Script ($machine+"SLEEP 0`nINSERT 525 `"none.dsk`"") @() '1000'

function Assert-Script([string]$Text,[string[]]$Options,[int]$Exit,[string[]]$Contains,[string[]]$Excludes=@()){
 $result=Wait-Program (Start-Script $Text $Options)
 $what="$($Text.Replace("`n",' / ')) $($Options-join' ')`n$($result.Text)"
 Assert-That ($result.Exit-eq$Exit) "exit $($result.Exit): $what"
 foreach($part in $Contains){Assert-That $result.Text.Contains($part) "missing '$part': $what"}
 foreach($part in $Excludes+'DEPTH'){Assert-That (-not$result.Text.Contains($part)) "unexpected '$part': $what"}
}
$least="ROM `"r`"`nMCU-ROM `"m`"`n";$here="$work\"
# Settings; names are relative to the folder of the script.
Assert-Script $least @() 0 @("--rom=[${here}r]","--mcu-rom=[${here}m]",'COMMANDS 0') @('--disk=')
Assert-Script ([string][char]0xFEFF+"# x`r`n`r`n  ROM   `"日 本/r`"  `r`nMCU-ROM `"C:\m`"`r`nDISK `"/d`"`r`nFLOPPY35 `"\f`"`r`nCHAR-ROM `"..\c`"`r`nNO-SOUND`r`nINTERLEAVE3`r`nPRAM `"p`"`r`nRESUME") @() 0 @(
 "--rom=[${here}日 本/r]",'--mcu-rom=[C:\m]','--disk=[/d]','--floppy35=[\f]',"--char-rom=[${here}..\c]",'--no-sound=[]','--interleave3=[]',"--pram=[${here}p]",'--resume=[]')
Assert-Script $least @('--rom','other','--disk','d') 0 @('--rom=[other]',"--mcu-rom=[${here}m]",'--disk=[d]')
Assert-Script ($least+"FLOPPY525 `"f`"`nSTATE-DIR `"s`"`nWAIT `"x`"") @() 0 @("--floppy525=[${here}f]","--state-dir=[${here}s]",'COMMANDS -1')
Assert-Script '' @('--rom','r','--mcu-rom','m') 0 @('--rom=[r]')
# Mistakes name the line, before anything starts.
Assert-Script "ROM `"r`"" @() 1 @('必要な指定がありません: --mcu-rom') @('COMMANDS')
Assert-Script ($least+'FLOPPY35 "f"') @() 1 @('--floppy35には--diskも必要です。')
Assert-Script ($least+"RESUME`nRESET") @() 1 @('--resumeと、スクリプトの操作は一緒に使えません。')
Assert-Script ($least+'RESET') @('--resume') 1 @('一緒に使えません')
$bad=[ordered]@{'MCU-ROM "x"'='同じ設定が2回あります';'NO-SAVE x'='書き方が違います';'DISK d'='書き方が違います';'DISK ""'='書き方が違います';'DISK "'='書き方が違います'
 'rom "x"'='不明な命令です';'SCRIPT "x"'='不明な命令です';'HELP'='不明な命令です';'JUMP 1'='不明な命令です';'WAIT "a'='書き方が違います';'WAIT ""'='書き方が違います'
 'SLEEP'='書き方が違います';'SLEEP 1x'='書き方が違います';'SLEEP -1'='書き方が違います';'SLEEP 12345678'='書き方が違います';'RESET 1'='書き方が違います'
 'KEY'='入力できない文字かキーです';'KEY F1'='入力できない文字かキーです';'KEY COMMAND+'='入力できない文字かキーです';'KEY A x'='書き方が違います';'TYPE "あ"'='入力できない文字かキーです'
 'INSERT 3 "a"'='書き方が違います';'INSERT 35'='書き方が違います';'EJECT 35 "a"'='書き方が違います'}
$bad["WAIT `"$('a'*81)`""]='書き方が違います'
foreach($line in $bad.Keys){Assert-Script ($least+"`n# x`n$line") @() 1 @("スクリプトの5 行目: $($bad[$line])") @('COMMANDS')}
Assert-Script ($least+"RESET`nDISK `"d`"") @() 1 @('スクリプトの4 行目: 設定は、最初の操作より前に書きます')
Assert-Script ($least+"KEY +`nKEY COMMAND++ 100`nKEY SHIFT+CONTROL+ESC`nTYPE `"`"`nTYPE `"a`"b \~|`"`nTIMEOUT 9999999`nEJECT 525`nWAIT `"$('a'*80)`"") @() 0 @('COMMANDS -1')
Assert-Script ('#'*16385) @() 1 @('ファイルの大きさが違います')
$result=Wait-Program (Start-Program $program @('--script',(Join-Path $work 'none')) @{T_DO='show'})
Assert-That ($result.Exit-eq1-and$result.Text.Contains('ファイルを開けません')) "no script: $($result.Text)"

# The commands.
$ended='スクリプトが終わりました。'
$result=Wait-Program $typed 170000
Assert-That ($result.Exit-eq0-and$result.Text.Contains($ended)-and$result.Text.Contains('HELD 0 ON 0 FRONT -1')) "typing: $($result.Text)"
foreach($part in 'a+B!',']!z+'){Assert-That $result.Text.Contains($part) "typing, $part`: $($result.Text)"}
$result=Wait-Program $late 120000
Assert-That ($result.Exit-eq0-and$result.Text.Contains('スクリプトの5 行目: 時間内に文字が表示されませんでした')-and$result.Text.Contains('このまま操作できます')-and-not$result.Text.Contains($ended)) "timeout: $($result.Text)"
$result=Wait-Program $swap 120000
Assert-That ($result.Exit-eq0-and$result.Text.Contains($ended)-and$result.Text.Contains('DRIVES none b.dsk')-and$result.Text.Contains('HELD 0')) "insert: $($result.Text)"
$result=Wait-Program $out 120000
Assert-That ($result.Exit-eq0-and$result.Text.Contains($ended)-and$result.Text.Contains('DRIVES none none')) "eject: $($result.Text)"
$result=Wait-Program $gone 120000
Assert-That ($result.Exit-eq0-and$result.Text.Contains('スクリプトの5 行目: ディスクを入れられません')) "no disk: $($result.Text)"
Remove-Item -LiteralPath $program
[ordered]@{success=$true;checks=$script:checks;work=$work;output="APP-SCRIPT-CHECKS $script:checks APP-SCRIPT-PASS"}|ConvertTo-Json
