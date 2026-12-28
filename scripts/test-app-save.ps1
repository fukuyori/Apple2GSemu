#requires -Version 7.0
<#
.SYNOPSIS
Check what the standalone player keeps between runs. No window is opened; every save is in a private folder.
.PARAMETER Pram
Existing 256-byte settings image; only read.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Pram,[string]$Rom='roms/ROM',[string]$McuRom='roms/341s0345.bin',[string]$Sigma='sigma')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$relative='build/app-save-'+[guid]::NewGuid().ToString('N')
$work=Join-Path $root $relative
[void][IO.Directory]::CreateDirectory($work)
. (Join-Path $PSScriptRoot 'app-parts.ps1')
function Resolve-Input([string]$Path){(Resolve-Path -LiteralPath $(if([IO.Path]::IsPathRooted($Path)){$Path}else{Join-Path $root $Path})).Path}
$Rom=Resolve-Input $Rom;$McuRom=Resolve-Input $McuRom;$Pram=Resolve-Input $Pram
# T_VALUE: the byte to write into every medium and the settings. T_END: how the run ends.
[IO.File]::WriteAllText((Join-Path $work 'keeper.fs'),@"
$head
CREATE T-BUFFER 4096 ALLOT
: T-SECTOR ( -- address ) 1500 GS-PF35-MEDIA @ GS-F35M-RECORD GS-F35M-SECTOR ;
: T-WORD ( address length -- n ) GETENV DUP 0= IF 2DROP 0 EXIT THEN 0 0 2SWAP >NUMBER 2DROP DROP ;
: T-SHOW ." SET " GS-RTC-PRAM 200 + C@ . ." FOUND "
 GS-APP-DISK GS-APP-GIVEN? IF 5 T-BUFFER GS-MEDIA-READ THROW T-BUFFER C@ . THEN
 GS-APP-FLOPPY35 GS-APP-GIVEN? IF T-SECTOR C@ . THEN
 GS-APP-FLOPPY525 GS-APP-GIVEN? IF 20 T-BUFFER GS-PF525-MEDIA @ GS-F525-TRACK-LOAD T-BUFFER C@ . THEN CR ;
: T-WRITE { value -- } value 0= IF EXIT THEN T-BUFFER 4096 value FILL value GS-RTC-PRAM 200 + C!
 GS-APP-DISK GS-APP-GIVEN? IF 5 T-BUFFER GS-MEDIA-WRITE THROW THEN
 GS-APP-FLOPPY35 GS-APP-GIVEN? IF 512 GS-F35M-ALLOC DUP 512 value FILL 1500 GS-PF35-MEDIA @ GS-F35M-RECORD GS-F35M-PUBLISH THEN
 GS-APP-FLOPPY525 GS-APP-GIVEN? IF T-BUFFER 20 GS-PF525-MEDIA @ GS-F525-TRACK-STORE THEN ;
\ T_AT: a time in microseconds. From then on, for 3 s, take the lock as often as possible, each time for 2 ms.
\ T_STEP: try only at every multiple of this time, so that all programs try in the same microsecond.
: T-RACE { at -- } GS-APP-LOAD GS-APP-GIVE-LOCK BEGIN UTIME DROP at < WHILE REPEAT
 BEGIN UTIME DROP at 3000000 + < WHILE
  S" T_STEP" T-WORD ?DUP IF UTIME DROP OVER / 1+ * BEGIN UTIME DROP OVER < WHILE REPEAT DROP THEN
  ['] GS-APP-TAKE-LOCK CATCH 0= IF ." TOOK " UTIME DROP . 2 MS UTIME DROP . CR GS-APP-GIVE-LOCK THEN REPEAT ;
: T-RUN ( -- failed? )
 S" T_AT" T-WORD ?DUP IF T-RACE FALSE EXIT THEN
 GS-APP-LOAD 0 GS-APP-BEGIN 0 GS-PLAYER-WAIT-MS ! T-SHOW S" T_VALUE" T-WORD T-WRITE 2 GS-PLAYER-RUN DROP
 S" T_END" T-WORD CASE
  0 OF GS-PLAYER-STOP! 1 GS-PLAYER-RUN DROP 0 GS-APP-ENDED ENDOF
  1 OF S" T_READY" GETENV W/O CREATE-FILE THROW CLOSE-FILE THROW 20000 MS TRUE ENDOF
  2 OF -4999 GS-APP-ENDED ENDOF
  5 OF ['] GS-APP-HOST GS-PLAYER-INPUT-XT ! 100 GS-PLAYER-RUN DROP S" T_VALUE" T-WORD GS-RTC-PRAM 200 + C! 70 GS-PLAYER-RUN DROP
   S" T_READY" GETENV W/O CREATE-FILE THROW CLOSE-FILE THROW 20000 MS TRUE ENDOF
  3 OF GS-PLAYER-STP GS-PLAYER-REASON ! 0 GS-APP-ENDED ENDOF
  4 OF TRUE GS-STORAGE-ERROR ! GS-PLAYER-STOP! 1 GS-PLAYER-RUN DROP 0 GS-APP-ENDED ENDOF ENDCASE ;
\ As GS-APP-MAIN, with this run in place of the window.
: T-MAIN GS-APP-ARGUMENTS GS-APP-START <> IF QUIT THEN
 ['] T-RUN CATCH GS-APP-GIVE-LOCK DUP GS-APP-FAILED = IF DROP QUIT THEN THROW IF QUIT THEN DEPTH IF ." DEPTH" CR QUIT THEN ;
' T-MAIN APP-ENTRY!
SAVESYS $relative/keeper.exe
BYE
"@)
$built=Wait-Program (Start-Program $exe @('-m256M',"$relative/keeper.fs")) 60000
if($built.Exit-ne0){throw "Building the player failed.`n$($built.Text)"}
$program=Join-Path $work 'keeper.exe'
$disk=New-File 'disk.2mg' (New-Image 32);$other=New-File 'other.2mg' (New-Image 33)
$floppy35=New-File 'floppy35.2mg' (New-Image 1600);$floppy525=New-File 'floppy525.dsk' ([byte[]]::new(143360))
$first=[IO.File]::ReadAllBytes($Pram)[200]
$base=@('--rom',$Rom,'--mcu-rom',$McuRom,'--pram',$Pram);$media=@('--disk',$disk,'--floppy35',$floppy35,'--floppy525',$floppy525)
function Start-Keeper([string]$State,[string[]]$Options,[int]$Value=0,[int]$End=0,[string]$Ready='',[string[]]$First=$base){
 Start-Program $program ($First+$Options+$(if($State){@('--state-dir',$State)}else{@()})) @{T_VALUE="$Value";T_END="$End";T_READY=$Ready}
}
function Invoke-Keeper([string]$State,[string[]]$Options,[int]$Value=0,[int]$End=0){Wait-Program (Start-Keeper $State $Options $Value $End)}
function Assert-Run($Result,[int]$Exit,[string]$Text,[string]$Message){
 Assert-That ($Result.Exit-eq$Exit-and$Result.Text.Contains($Text)-and-not$Result.Text.Contains('DEPTH')) "$Message`: exit $($Result.Exit), $($Result.Text)"
}
function Get-Set([string]$State){@(Get-ChildItem -LiteralPath $State -Directory)}
function Get-Listing([string]$Path){@(Get-ChildItem -LiteralPath $Path -Recurse -File|Sort-Object FullName|ForEach-Object {"$($_.FullName) $((Get-FileHash -LiteralPath $_.FullName).Hash)"})-join"`n"}

# Each run finds what the last one wrote; the two slots take turns.
$state=Join-Path $work 'state 保存'
Assert-Run (Invoke-Keeper $state $media 11) 0 "FOUND 0 0 0 " 'the first run starts from the files'
$set=(Get-Set $state)[0].FullName;$one=Join-Path $set '1';$two=Join-Path $set '2'
Assert-That ((Test-Path "$one/save.dat")-and-not(Test-Path $two)-and-not(Test-Path "$set/lock")) 'the first save is in slot 1 and the lock is gone'
Assert-Run (Invoke-Keeper $state $media 22) 0 'FOUND 11 11 11 ' 'the second run'
Assert-That ((Test-Path "$two/save.dat")-and-not(Test-Path "$two/save.new")) 'the second save is in slot 2'
$oneBefore=Get-Listing $one
Assert-Run (Invoke-Keeper $state $media 0) 0 'FOUND 22 22 22 ' 'the third run'
Assert-That ((Get-Listing $one)-cne$oneBefore) 'the third save is in slot 1 again'
Assert-Run (Invoke-Keeper $state $media 33) 0 'FOUND 22 22 22 ' 'a run without changes keeps the state'
# The saved files are ordinary images: the original with only the written part changed.
$expected=[IO.File]::ReadAllBytes($disk);for($i=0;$i-lt512;$i++){$expected[64+5*512+$i]=33}
Assert-That ([Convert]::ToHexString([IO.File]::ReadAllBytes("$two/disk.2mg"))-ceq[Convert]::ToHexString($expected)) 'the saved disk is a complete 2IMG'
$expected=[IO.File]::ReadAllBytes($floppy35);for($i=0;$i-lt512;$i++){$expected[64+1500*512+$i]=33}
Assert-That ([Convert]::ToHexString([IO.File]::ReadAllBytes("$two/floppy35.2mg"))-ceq[Convert]::ToHexString($expected)) 'the saved 3.5-inch disk is a complete 2IMG'
$expected=[IO.File]::ReadAllBytes($floppy525);for($i=0;$i-lt4096;$i++){$expected[20*4096+$i]=33}
Assert-That ([Convert]::ToHexString([IO.File]::ReadAllBytes("$two/floppy525.dsk"))-ceq[Convert]::ToHexString($expected)) 'the saved 5.25-inch disk is a complete image'

# Which save belongs to which files: the content decides, not the name.
$copy=New-File 'copy.2mg' ([IO.File]::ReadAllBytes($disk));$renamed=@('--disk',$copy)+$media[2..5]
Assert-Run (Invoke-Keeper $state $renamed) 0 'FOUND 33 33 33 ' 'the same content under another name'
Assert-Run (Invoke-Keeper $state (@('--disk',$other)+$media[2..5]) 44) 0 "FOUND 0 0 0 " 'another disk has a save of its own'
Assert-Run (Invoke-Keeper $state @('--disk',$disk) 55) 0 "FOUND 0 " 'the disk alone has a save of its own'
Assert-Run (Invoke-Keeper $state @() 66) 0 "SET $first FOUND " 'no disk at all'
Assert-That ((Get-Set $state).Count-eq4) 'four sets of files, four folders'
Assert-Run (Invoke-Keeper $state $media) 0 'FOUND 33 33 33 ' 'the first set is unchanged by the others'

# The settings are one text file for every run, whatever the disks and --state-dir are.
$local=Join-Path $work 'settings 設定';$least=$base[0..3];$settings=Join-Path $local 'Apple2gs/settings.txt'
function Start-Setter([string[]]$Options,[int]$Value=0,[int]$End=0,[string]$Ready=''){
 Start-Program $program ($least+$Options) @{T_VALUE="$Value";T_END="$End";T_READY=$Ready;LOCALAPPDATA=$local}
}
function Assert-Set([string[]]$Options,[int]$Value,[int]$End,[int]$Exit,[string]$Text,[string]$Message){
 $script:last=Wait-Program (Start-Setter $Options $Value $End);Assert-Run $script:last $Exit $Text $Message
}
function Get-Pram{$line=[regex]::Match([IO.File]::ReadAllText($settings),'(?m)^PRAM ([0-9A-F]{512}) ');if(-not$line.Success){return -1};[Convert]::FromHexString($line.Groups[1].Value)[200]}
Assert-Set $media 71 0 0 'SET 0 FOUND 0 0 0 ' 'no settings yet'
Assert-That ((Get-Pram)-eq71) 'the settings are written'
Assert-Set $media 72 0 0 'SET 71 FOUND 71 71 71 ' 'the settings are read, and changing them does not lose the disks'
Assert-That (@(Get-ChildItem -LiteralPath (Join-Path $local 'Apple2gs') -Directory).Count-eq1) 'one folder for one set of disks'
Assert-That (@(Get-ChildItem -LiteralPath (Join-Path $local 'Apple2gs') -Recurse -File -Filter 'pram.bin').Count-eq0) 'no settings among the saved disks'
Assert-Set ($media+@('--pram',$Pram)) 80 0 0 "SET $first FOUND 72 72 72 " '--pram is for this run, with the same disks'
Assert-Set ($media+'--no-save') 81 0 0 'SET 72 FOUND 0 0 0 ' '--no-save reads the settings'
Assert-That ((Get-Pram)-eq72) 'neither of them wrote the settings'
Assert-Set @('--disk',$other,'--state-dir',(Join-Path $work 'state4')) 73 2 1 'SET 72 FOUND 0 ' 'other disks and another folder have the same settings'
Assert-That ((Get-Pram)-eq73) 'the settings are kept after an error'
# Killed programs: what was set is in the file already. Two at the same time leave one good file.
$ready1=Join-Path $work 'ready1';$ready2=Join-Path $work 'ready2'
[IO.File]::AppendAllText($settings,"PAD common $('2C'*40)`r`n# note`r`n")
$pair=@((Start-Setter @('--disk',$disk) 74 5 $ready1),(Start-Setter @('--disk',$other) 74 5 $ready2))
try{for($i=0;$i-lt300-and-not((Test-Path $ready1)-and(Test-Path $ready2));$i++){Start-Sleep -Milliseconds 50}
 Assert-That ((Test-Path $ready1)-and(Test-Path $ready2)) 'two programs have changed the settings'
}finally{foreach($one1 in $pair){if(-not$one1.Process.HasExited){$one1.Process.Kill($true)};$one1.Process.WaitForExit();$one1.Process.Dispose()}}
$text=[IO.File]::ReadAllText($settings)
Assert-That ((Get-Pram)-eq74-and$text.Contains("PAD common $('2C'*40)")-and$text.Contains('# note')-and[regex]::Matches($text,'(?m)^PRAM ').Count-eq1) "written before the end: $text"
# Damage: the usual values, a message, and the old file under another name.
$bad=Join-Path $local 'Apple2gs/settings.bad'
$broken=$text-replace'(?m)^PRAM ..','PRAM G0';[IO.File]::WriteAllText($settings,$broken)
Assert-Set $media 75 0 0 'SET 0 FOUND ' 'a damaged line'
Assert-That ($script:last.Text.Contains('設定を読めない')-and(Get-Pram)-eq75-and[IO.File]::ReadAllText($settings).Contains('PAD common')-and[IO.File]::ReadAllText($bad)-ceq$broken) "only that line is lost: $($script:last.Text)"
[IO.File]::WriteAllText($settings,'something else')
Assert-Set $media 76 0 0 'SET 0 FOUND ' 'another file in its place'
Assert-That ($script:last.Text.Contains('設定を読めない')-and(Get-Pram)-eq76-and[IO.File]::ReadAllText($bad)-ceq'something else') 'the usual values in a new file'
[IO.File]::WriteAllBytes($settings,[byte[]](0xEF,0xBB,0xBF)+[IO.File]::ReadAllBytes($settings));Assert-Set $media 0 0 0 'SET 76 FOUND ' 'a file saved with the mark of UTF-8'
[IO.File]::WriteAllBytes($settings,[byte[]](0xEF));Assert-Set $media 0 0 0 'SET 0 FOUND ' 'a file of one byte'
Remove-Item -LiteralPath $settings;[void][IO.Directory]::CreateDirectory($settings)
Assert-Set $media 77 0 0 'SET 0 FOUND ' 'a folder in place of the file'
Assert-That ($script:last.Text.Contains('設定を保存できませんでした')) "the reason is shown: $($script:last.Text)"

# No save: neither read nor written.
$before=Get-Listing $state
Assert-Run (Invoke-Keeper '' ($media+'--no-save') 77) 0 "FOUND 0 0 0 " '--no-save starts from the files'
# After an error, or when the guest stops the CPU, the last save stays.
Assert-Run (Invoke-Keeper $state $media 77 2) 1 '番号 -4999' 'an error'
Assert-Run (Invoke-Keeper $state $media 77 3) 1 '保存していません' 'a stopped CPU'
Assert-Run (Invoke-Keeper $state $media 77 4) 1 '保存できませんでした' 'a disk command that failed'
Assert-That ((Get-Listing $state)-ceq$before) 'none of these runs changed a save'

# Only one run at a time for one set of files; a run that was killed leaves nothing to clean up.
$ready=Join-Path $work 'ready';$holder=Start-Keeper $state $media 0 1 $ready
try{
 for($i=0;$i-lt200-and-not(Test-Path $ready);$i++){Start-Sleep -Milliseconds 50}
 Assert-That (Test-Path $ready) 'the first of two runs is going'
 Assert-Run (Invoke-Keeper $state $media 88) 1 '別のapple2gsで使用中' 'the second run with the same files'
 Assert-Run (Invoke-Keeper $state @('--disk',$disk)) 0 'FOUND 55 ' 'a run with other files at the same time'
 Assert-That (-not$holder.Process.HasExited) 'the first run goes on'
}finally{if(-not$holder.Process.HasExited){$holder.Process.Kill($true)};$holder.Process.WaitForExit();$holder.Process.Dispose()}
Assert-That (Test-Path "$set/lock") 'the killed run left its lock'
Assert-Run (Invoke-Keeper $state $media) 0 'FOUND 33 33 33 ' 'the next run after a killed one'
# Four programs take the lock again and again: no two may have it at the same time.
# Then the same with every attempt of the four in the same microsecond.
foreach($step in 0,10000){
 $at=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()*1000+1500000
 $many=@(1..4|ForEach-Object {Start-Program $program ($base+$media+@('--state-dir',(Join-Path $work "race"))) @{T_AT="$at";T_STEP="$step"}})
 $took=@($many|ForEach-Object {[regex]::Matches((Wait-Program $_).Text,'TOOK (\d+) (\d+)')|ForEach-Object {
  [pscustomobject]@{From=[long]$_.Groups[1].Value;To=[long]$_.Groups[2].Value}}}|Sort-Object From)
 # One that comes late may take the lock after another gave it back; only times that overlap are wrong.
 $twice=0;$last=0L;foreach($item in $took){if($item.From-lt$last){$twice++};$last=[Math]::Max($last,$item.To)}
 Assert-That ($took.Count-ge50-and$twice-eq0) "the lock has one owner (step $step): $($took.Count) taken, $twice while another had it"
}

# A save that did not finish has no record: the one before it is used, and its slot is written again.
$state2=Join-Path $work 'state2'
[void](Invoke-Keeper $state2 $media 1);[void](Invoke-Keeper $state2 $media 2)
$set=(Get-Set $state2)[0].FullName;$one=Join-Path $set '1';$two=Join-Path $set '2'
Remove-Item -LiteralPath "$two/save.dat";[IO.File]::WriteAllBytes("$two/disk.2mg",[byte[]](1,2,3));[IO.File]::WriteAllBytes("$two/save.new",[byte[]](1,2,3))
Assert-Run (Invoke-Keeper $state2 $media 3) 0 'FOUND 1 1 1 ' 'after a save that did not finish'
Assert-Run (Invoke-Keeper $state2 $media) 0 'FOUND 3 3 3 ' 'the slot was written again'
# A save that cannot be written: the last one stays.
$newer=if([BitConverter]::ToInt64([IO.File]::ReadAllBytes("$one/save.dat"),8)-gt[BitConverter]::ToInt64([IO.File]::ReadAllBytes("$two/save.dat"),8)){$one}else{$two}
$older=if($newer-eq$one){$two}else{$one}
Remove-Item -LiteralPath "$older/floppy35.2mg";[void][IO.Directory]::CreateDirectory("$older/floppy35.2mg")
Assert-Run (Invoke-Keeper $state2 $media 4) 1 '保存できませんでした。前回の保存は残っています' 'a save that fails'
Assert-Run (Invoke-Keeper $state2 $media 0 3) 1 'FOUND 3 3 3 ' 'the save before the failed one'
Remove-Item -LiteralPath "$older/floppy35.2mg"
Assert-Run (Invoke-Keeper $state2 $media 5) 0 'FOUND 3 3 3 ' 'saving works again'

# Damage is reported, never passed over in silence, and nothing is changed.
$newer,$older=$older,$newer
function Assert-Damage([string]$Name,[string]$File,[scriptblock]$Change){
 $path=Join-Path $newer $File;$good=[IO.File]::ReadAllBytes($path)
 try{
  $bad=[byte[]]$good.Clone();$bad=[byte[]](& $Change $bad);[IO.File]::WriteAllBytes($path,$bad);$before=Get-Listing $set
  $result=Invoke-Keeper $state2 $media 9
  Assert-Run $result 1 '保存データを読めません' $Name
  Assert-That ($result.Text.Replace('\','/').Contains($newer.Replace('\','/'))) "$Name names the folder: $($result.Text)"
  Assert-That ((Get-Listing $set)-ceq$before) "$Name changes nothing"
 }finally{[IO.File]::WriteAllBytes($path,$good)}
}
foreach($file in 'disk.2mg','floppy35.2mg','floppy525.dsk','save.dat'){
 Assert-Damage "$file with one bit changed" $file {param($b)$b[100]=$b[100]-bxor1;,$b}
 Assert-Damage "$file cut short" $file {param($b),$b[0..($b.Length-2)]}
 Assert-Damage "$file too long" $file {param($b),($b+[byte[]](0))}
}
Move-Item -LiteralPath $newer -Destination (Join-Path $work 'moved')
Assert-Run (Invoke-Keeper $state2 $media) 0 'FOUND 3 3 3 ' 'the other save, after the damaged folder is moved away'
# A folder that cannot be made.
$blocked=New-File 'blocked' ([byte[]](1));Assert-Run (Invoke-Keeper $blocked $media) 1 '保存先のフォルダーを作れません' 'a file in place of the folder'
[ordered]@{success=$true;checks=$script:checks;work=$work}|ConvertTo-Json
