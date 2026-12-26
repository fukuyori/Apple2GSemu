#requires -Version 7.0
<#
.SYNOPSIS
Check how the standalone player loads its files and powers the machine on. No window is opened.
.DESCRIPTION
Builds two private executables: the player itself, made to stop where its window would open,
and one that runs a fixed number of pictures with the same words and writes the result.
With Disk (and Floppy35, Floppy525, CharacterRom) that result is compared with run-player.ps1.
.PARAMETER Pram
Existing 256-byte settings image; only read.
.PARAMETER Pictures
Guest pictures to run in the comparison, 60 for each second. Default 600.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Pram,[string]$Rom='roms/ROM',[string]$McuRom='roms/341s0345.bin',[string]$CharacterRom='',
 [string]$Disk='',[string]$Floppy35='',[string]$Floppy525='',[ValidateRange(1,20000)][int]$Pictures=600,
 [uint32]$RtcSeconds=3849984000,[string]$Sigma='sigma')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$relative='build/app-'+[guid]::NewGuid().ToString('N')
$work=Join-Path $root $relative
[void][IO.Directory]::CreateDirectory($work)
. (Join-Path $PSScriptRoot 'rtc-time.ps1')
function Resolve-Input([string]$Path){if(-not$Path){return ''};(Resolve-Path -LiteralPath $(if([IO.Path]::IsPathRooted($Path)){$Path}else{Join-Path $root $Path})).Path}
$Rom=Resolve-Input $Rom;$McuRom=Resolve-Input $McuRom;$Pram=Resolve-Input $Pram;$CharacterRom=Resolve-Input $CharacterRom
$Disk=Resolve-Input $Disk;$Floppy35=Resolve-Input $Floppy35;$Floppy525=Resolve-Input $Floppy525
$inputs=@($Rom,$McuRom,$Pram,$CharacterRom,$Disk,$Floppy35,$Floppy525|Where-Object {$_})
function Get-InputHashes {@($inputs|ForEach-Object {(Get-FileHash -LiteralPath $_).Hash})-join' '}
$inputsBefore=Get-InputHashes
$script:checks=0
function Assert-That([bool]$Condition,[string]$Message){$script:checks++;if(-not$Condition){throw "Failed: $Message"}}
function Start-Program([string]$Program,[string[]]$Arguments){
 $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$Program;$info.WorkingDirectory=$root
 $info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 $info.RedirectStandardInput=$true;$info.StandardOutputEncoding=[Text.Encoding]::UTF8
 foreach($argument in $Arguments){$info.ArgumentList.Add($argument)}
 $process=[Diagnostics.Process]::new();$process.StartInfo=$info
 [void]$process.Start();$process.StandardInput.Close()
 [pscustomobject]@{Process=$process;Out=$process.StandardOutput.ReadToEndAsync();Err=$process.StandardError.ReadToEndAsync()}
}
function Wait-Program($Started,[int]$Milliseconds=30000){
 try{
  if(-not$Started.Process.WaitForExit($Milliseconds)){$Started.Process.Kill($true);$Started.Process.WaitForExit();throw 'Player program timed out.'}
  [pscustomobject]@{Exit=$Started.Process.ExitCode;Text=($Started.Out.GetAwaiter().GetResult()+$Started.Err.GetAwaiter().GetResult())-replace"`r",''}
 }finally{$Started.Process.Dispose()}
}
# One file for the parts: Sigma accepts at most 64 source files.
$parts=@('floppy-track','gcr35','floppy35-drive','floppy35-media','floppy35','player-floppy35',
 'gcr525','floppy525-media','floppy525-drive','floppy525','player-floppy525','app-cli','app')
$version=[IO.File]::ReadAllText((Join-Path $root 'VERSION')).Trim()
[IO.File]::WriteAllText((Join-Path $work 'parts.fs'),(@(": GS-APP-VERSION S`" $version`" ;")+
 @($parts|ForEach-Object {[IO.File]::ReadAllText((Join-Path $root "src/$_.fs"))}))-join"`n")
$head=@"
INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL
INCLUDE src/mcu.fs
INCLUDE src/player.fs
INCLUDE src/player-native.fs
INCLUDE $relative/parts.fs
"@
$dates=@(@(1904,1,1,0,0,0),@(1904,2,29,23,59,59),@(1999,12,31,23,59,59),@(2000,2,29,12,0,0),@(2000,3,1,0,0,1),
 @(2026,12,26,16,45,30),@(2040,2,6,6,28,15),@(2040,2,6,6,28,16),@(2100,3,1,1,2,3))
$dateWords=@($dates|ForEach-Object {"$($_[5]) $($_[4]) $($_[3]) $($_[2]) $($_[1]) $($_[0]) GS-APP-RTC-SECONDS U."})-join' '
$player=Join-Path $work 'player.exe';$bounded=Join-Path $work 'bounded.exe'
# This one stops with -4873 where the window would open: the native part is marked as in use.
[IO.File]::WriteAllText((Join-Path $work 'player.fs'),"$head`n: T-MAIN TRUE GS-PLAYER-NATIVE-BOUND ! GS-APP-MAIN ;`n' T-MAIN APP-ENTRY!`nSAVESYS $relative/player.exe`nBYE`n")
# --state-dir names the folder for the results here.
[IO.File]::WriteAllText((Join-Path $work 'bounded.fs'),@"
$head
CREATE T-NAME 1024 ALLOT VARIABLE T-LENGTH VARIABLE T-FILE
: T-ADD ( address length -- ) DUP >R T-NAME T-LENGTH @ + SWAP MOVE R> T-LENGTH +! ;
: T-PATH ( address length -- address length ) 0 T-LENGTH ! GS-APP-STATE-DIR GS-APP-VALUE T-ADD S" /" T-ADD T-ADD T-NAME T-LENGTH @ ;
: T-CREATE ( address length -- ) T-PATH W/O BIN CREATE-FILE THROW T-FILE ! ;
: T-CLOSE T-FILE @ CLOSE-FILE THROW ;
: T-RUN
 GS-APP-LOAD $RtcSeconds GS-APP-POWER-ON 0 GS-PLAYER-WAIT-MS ! $Pictures GS-PLAYER-RUN DROP GS-PLAYER-CAPTURE
 ." SNAPSHOT " 16 0 DO GS-PLAYER-SNAPSHOT I CELLS + @ . LOOP CR GS-PLAYER-ERROR @ THROW
 GS-PLAYER-DRAIN-STORAGE GS-RTC-SYNC
 GS-APP-FLOPPY35 GS-APP-GIVEN? IF S" floppy35" T-CREATE T-CLOSE S" floppy35" T-PATH GS-PF35-SAVE THEN
 GS-APP-FLOPPY525 GS-APP-GIVEN? IF S" floppy525" T-CREATE T-CLOSE S" floppy525" T-PATH GS-PF525-SAVE THEN
 S" pram" T-CREATE GS-RTC-PRAM 256 T-FILE @ WRITE-FILE THROW T-CLOSE
 GS-APP-DISK GS-APP-GIVEN? IF S" disk" T-CREATE T-FILE @ GS-MEDIA-EXPORT-TO THROW T-CLOSE THEN
 GS-TICKS @ GS-VIDEO-TO GS-BORDER-COMPOSE
 S" frame" T-CREATE GS-BORDER-VIEW GS-BORDER-WIDTH GS-BORDER-HEIGHT * 4 * T-FILE @ WRITE-FILE THROW T-CLOSE ;
: T-MAIN GS-APP-ARGUMENTS GS-APP-START <> IF ." DATES " $dateWords CR EXIT THEN
 ['] T-RUN CATCH ?DUP IF ." ERROR " . CR QUIT THEN DEPTH IF ." DEPTH" CR QUIT THEN ;
' T-MAIN APP-ENTRY!
SAVESYS $relative/bounded.exe
BYE
"@)
$builds=@('player','bounded'|ForEach-Object {Start-Program $exe @('-m256M',"$relative/$_.fs")})
foreach($build in $builds){$built=Wait-Program $build 60000;if($built.Exit-ne0){throw "Building the player failed.`n$($built.Text)"}}
Assert-That ((Test-Path -LiteralPath $player)-and(Test-Path -LiteralPath $bounded)) 'both programs are built'

# The guest clock starts from the host's local time.
$expected=@($dates|ForEach-Object {ConvertTo-RtcSeconds ([datetime]::new($_[0],$_[1],$_[2],$_[3],$_[4],$_[5]))})-join' '
$text=(Wait-Program (Start-Program $bounded @('--help'))).Text
Assert-That ($text.Contains("DATES $expected ")) "clock seconds: expected $expected in $text"

# Files that must be refused, each with the reason, exit code 1 and no window.
function New-File([string]$Name,[byte[]]$Bytes){$path=Join-Path $work $Name;[IO.File]::WriteAllBytes($path,$Bytes);$path}
function New-Image([int]$Blocks){
 $bytes=[byte[]]::new(64+$Blocks*512);[Text.Encoding]::ASCII.GetBytes('2IMGTEST').CopyTo($bytes,0)
 $bytes[8]=64;$bytes[10]=1;$bytes[12]=1;[BitConverter]::GetBytes([uint32]$Blocks).CopyTo($bytes,20)
 [BitConverter]::GetBytes([uint32]64).CopyTo($bytes,24);[BitConverter]::GetBytes([uint32]($Blocks*512)).CopyTo($bytes,28);,$bytes
}
function New-Zip([string]$Name,[hashtable]$Entries){
 $path=Join-Path $work $Name;$archive=[IO.Compression.ZipFile]::Open($path,'Create')
 try{foreach($key in $Entries.Keys){$stream=$archive.CreateEntry($key).Open();try{$stream.Write($Entries[$key],0,$Entries[$key].Length)}finally{$stream.Dispose()}}}finally{$archive.Dispose()}
 $path
}
$small=New-Image 32
$badRom=[IO.File]::ReadAllBytes($Rom);$badRom[100]=$badRom[100]-bxor1
$badMcu=[IO.File]::ReadAllBytes($McuRom);$badMcu[100]=$badMcu[100]-bxor1
$missing=Join-Path $work 'ありません.2mg'
$short=New-File 'short.2mg' ([byte[]]::new(63));$zero=New-File 'zero.2mg' ([byte[]]::new(4096))
$good=New-File 'small.2mg' $small;$cut=New-File 'cut.2mg' $small[0..8000]
$goodZip=New-Zip 'good.ZIP' @{'readme.txt'=[byte[]](1,2);'folder/A.2MG'=$small}
$noneZip=New-Zip 'none.zip' @{'readme.txt'=[byte[]](1,2)};$twoZip=New-Zip 'two.zip' @{'a.2mg'=$small;'b.2mg'=$small}
$random=[byte[]]::new(20000);[Random]::new(1).NextBytes($random);$noise=New-Image 64;[Array]::Copy($random,0,$noise,64,20000)
$damaged=[IO.File]::ReadAllBytes((New-Zip 'source.zip' @{'a.2mg'=$noise}));$damaged[5000]=$damaged[5000]-bxor255
$badZip=New-File 'damaged.zip' $damaged;
# The directory ends the file: signature, sizes and the place of the entry can be changed one by one.
function New-ChangedZip([string]$Name,[int]$Offset,[uint32]$Value,[int]$Bytes){
 $copy=[IO.File]::ReadAllBytes((Join-Path $work 'source.zip'));$directory=[BitConverter]::ToUInt32($copy,$copy.Length-6)
 $value4=[BitConverter]::GetBytes($Value);for($i=0;$i-lt$Bytes;$i++){$copy[$directory+$Offset+$i]=$value4[$i]};New-File $Name $copy
}
# Four more bytes after the packed data, as many ZIPs of Apple IIgs disks have; and five, which are refused.
function New-LongZip([string]$Name,[string]$Source,[int]$Extra){
 $old=[IO.File]::ReadAllBytes($Source);$directory=[int][BitConverter]::ToUInt32($old,$old.Length-6)
 $new=[byte[]]::new($old.Length+$Extra);[Array]::Copy($old,0,$new,0,$directory);[Array]::Copy($old,$directory,$new,$directory+$Extra,$old.Length-$directory)
 [BitConverter]::GetBytes([uint32]([BitConverter]::ToUInt32($old,$directory+20)+$Extra)).CopyTo($new,$directory+$Extra+20)
 [BitConverter]::GetBytes([uint32]($directory+$Extra)).CopyTo($new,$new.Length-6);New-File $Name $new
}
$oneZip=New-Zip 'one.zip' @{'a.2mg'=$small};$longZip=New-LongZip 'long.zip' $oneZip 4;$longerZip=New-LongZip 'longer.zip' $oneZip 5
$stored=Join-Path $work 'stored.zip';$archive=[IO.Compression.ZipFile]::Open($stored,'Create')
try{$stream=$archive.CreateEntry('a.2mg','NoCompression').Open();try{$stream.Write($small,0,$small.Length)}finally{$stream.Dispose()}}finally{$archive.Dispose()}
$textZip=New-File 'text.zip' ([byte[]]::new(300))
$disk525=New-File 'blank.dsk' ([byte[]]::new(143360));$short525=New-File 'short.dsk' ([byte[]]::new(143359));$po=New-File 'blank.po' ([byte[]]::new(143360))
$base=@{'--rom'=$Rom;'--mcu-rom'=$McuRom;'--pram'=$Pram}
$cases=@(
 @{Name='ROM missing';Set=@{'--rom'=$missing};Text='ファイルを開けません'},
 @{Name='ROM folder';Set=@{'--rom'=$work};Text='ファイルを開けません'},
 @{Name='ROM size';Set=@{'--rom'=$good};Text='ファイルの大きさが違います'},
 @{Name='ROM content';Set=@{'--rom'=(New-File 'bad.rom' $badRom)};Text='対応しているROMではありません'},
 @{Name='MCU ROM size';Set=@{'--mcu-rom'=$Rom};Text='ファイルの大きさが違います'},
 @{Name='MCU ROM content';Set=@{'--mcu-rom'=(New-File 'bad.mcu' $badMcu)};Text='対応しているROMではありません'},
 @{Name='PRAM size';Set=@{'--pram'=$short};Text='ファイルの大きさが違います'},
 @{Name='character ROM';Set=@{'--char-rom'=(New-File 'bad.chr' ([byte[]]::new(16384)))};Text='対応しているROMではありません'},
 @{Name='disk missing';Set=@{'--disk'=$missing};Text='ファイルを開けません'},
 @{Name='disk size';Set=@{'--disk'=$short};Text='ファイルの大きさが違います'},
 @{Name='disk header';Set=@{'--disk'=$zero};Text='使えるディスクイメージではありません'},
 @{Name='disk cut short';Set=@{'--disk'=$cut};Text='使えるディスクイメージではありません'},
 @{Name='ZIP missing';Set=@{'--disk'=(Join-Path $work 'none-here.zip')};Text='ファイルを開けません'},
 @{Name='not a ZIP';Set=@{'--disk'=$textZip};Text='ZIPを読めません'},
 @{Name='ZIP without 2IMG';Set=@{'--disk'=$noneZip};Text='2IMGがありません'},
 @{Name='ZIP with two';Set=@{'--disk'=$twoZip};Text='2IMGが2つ以上'},
 @{Name='damaged ZIP';Set=@{'--disk'=$badZip};Text='壊れています'},
 @{Name='ZIP too long';Set=@{'--disk'=$longerZip};Text='壊れています'},
 @{Name='ZIP CRC';Set=@{'--disk'=(New-ChangedZip 'crc.zip' 16 1 4)};Text='壊れています'},
 @{Name='ZIP size';Set=@{'--disk'=(New-ChangedZip 'size.zip' 24 32831 4)};Text='壊れています'},
 @{Name='ZIP large size';Set=@{'--disk'=(New-ChangedZip 'large.zip' 24 4294967295 4)};Text='ファイルの大きさが違います'},
 @{Name='ZIP packed size';Set=@{'--disk'=(New-ChangedZip 'packed.zip' 20 4294967295 4)};Text='ZIPを読めません'},
 @{Name='ZIP place';Set=@{'--disk'=(New-ChangedZip 'place.zip' 42 4294967295 4)};Text='ZIPを読めません'},
 @{Name='ZIP wrong place';Set=@{'--disk'=(New-ChangedZip 'wrong.zip' 42 1 4)};Text='ZIPを読めません'},
 @{Name='ZIP name length';Set=@{'--disk'=(New-ChangedZip 'name.zip' 28 65535 2)};Text='ZIPを読めません'},
 @{Name='ZIP directory';Set=@{'--disk'=(New-ChangedZip 'directory.zip' 0 0 4)};Text='ZIPを読めません'},
 @{Name='ZIP method';Set=@{'--disk'=(New-ChangedZip 'method.zip' 10 12 2)};Text='ZIPを読めません'},
 @{Name='ZIP encrypted';Set=@{'--disk'=(New-ChangedZip 'encrypted.zip' 8 1 2)};Text='ZIPを読めません'},
 @{Name='3.5-inch size';Set=@{'--disk'=$good;'--floppy35'=$good};Text='使えるディスクイメージではありません';Shown='--floppy35'},
 @{Name='5.25-inch order';Set=@{'--floppy525'=$po};Text='.dskと.doだけ'},
 @{Name='5.25-inch size';Set=@{'--floppy525'=$short525};Text='ファイルの大きさが違います'})
$cases+=@{Name='good files';Set=@{'--disk'=$goodZip;'--floppy525'=$disk525};Text='番号 -4873';Shown='none'}
$running=@($cases|ForEach-Object {
 $merged=$base.Clone();foreach($key in $_.Set.Keys){$merged[$key]=$_.Set[$key]}
 $list=@(foreach($key in $merged.Keys){$key;$merged[$key]})
 $shown=if($_.Shown){$_.Shown}else{@($_.Set.Keys)[0]}
 [pscustomobject]@{Case=$_;Shown=$(if($shown-eq'none'){'エラーで終了しました'}else{"($shown $($_.Set[$shown]))"});Run=(Start-Program $player $list)}
 Start-Sleep -Milliseconds 50
})
foreach($item in $running){
 $result=Wait-Program $item.Run
 Assert-That ($result.Exit-eq1) "$($item.Case.Name): exit $($result.Exit), $($result.Text)"
 Assert-That ($result.Text.Contains($item.Case.Text)-and$result.Text.Contains($item.Shown)) "$($item.Case.Name): $($result.Text)"
 Assert-That (@($result.Text.Trim()-split"`n").Count-eq1) "$($item.Case.Name): one line, $($result.Text)"
}

function Start-Bounded([string]$Name,[hashtable]$Options){
 $out=Join-Path $work $Name;[void][IO.Directory]::CreateDirectory($out)
 $list=@(foreach($key in $base.Keys){$key;$base[$key]})+@(foreach($key in $Options.Keys){$key;$Options[$key]})+@('--state-dir',$out)
 [pscustomobject]@{Out=$out;Run=(Start-Program $bounded $list)}
}
function Get-Hash([string]$Path){(Get-FileHash -LiteralPath $Path).Hash}
$failure="the player with these files ended with an error"
# The same small disk, plain and in a ZIP; a blank disk does not start, but every part is connected.
$plain=Start-Bounded 'plain' @{'--disk'=$good;'--floppy525'=$disk525}
$zipped=Start-Bounded 'zipped' @{'--disk'=$goodZip;'--floppy525'=$disk525}
$long=Start-Bounded 'long' @{'--disk'=$longZip;'--floppy525'=$disk525};$storedRun=Start-Bounded 'stored' @{'--disk'=$stored;'--floppy525'=$disk525}
$plainResult=Wait-Program $plain.Run 300000;$zippedResult=Wait-Program $zipped.Run 300000
Assert-That ($plainResult.Exit-eq0) "$failure`: $($plainResult.Text)"
Assert-That ($zippedResult.Exit-eq0-and$zippedResult.Text-ceq$plainResult.Text) "the ZIP gives the same run: $($zippedResult.Text)"
foreach($item in $long,$storedRun){
 $result=Wait-Program $item.Run 300000
 Assert-That ($result.Exit-eq0-and$result.Text-ceq$plainResult.Text-and(Get-Hash (Join-Path $item.Out 'disk'))-eq(Get-Hash $good)) "the same run from $($item.Out): $($result.Text)"
}
Assert-That ((Get-Hash (Join-Path $plain.Out 'disk'))-eq(Get-Hash $good)) 'the unused disk is written back unchanged'
Assert-That ((Get-Hash (Join-Path $plain.Out 'floppy525'))-eq(Get-Hash $disk525)) 'the unused 5.25-inch disk is written back unchanged'
foreach($name in 'disk','floppy525','pram','frame'){Assert-That ((Get-Hash (Join-Path $plain.Out $name))-eq(Get-Hash (Join-Path $zipped.Out $name))) "the ZIP gives the same $name"}

$compared=$false
if($Disk){
 $options=@{'--disk'=$Disk};$runner=@{Headless=$true;NoPersistence=$true;FastTicks=238944;WaitMilliseconds=0;MaxSlices=$Pictures
  RtcSeconds=$RtcSeconds;Rom=$Rom;McuRom=$McuRom;Pram=$Pram;StorageImage=$Disk;CharacterRom=$CharacterRom;Sigma=$Sigma}
 if($Floppy35){$options['--floppy35']=$Floppy35;$runner.Floppy35Image=$Floppy35}
 if($Floppy525){$options['--floppy525']=$Floppy525;$runner.Floppy525Image=$Floppy525}
 if($CharacterRom){$options['--char-rom']=$CharacterRom}
 $app=Start-Bounded 'compare' $options
 $reference=(& (Join-Path $PSScriptRoot 'run-player.ps1') @runner|Out-String)|ConvertFrom-Json
 $result=Wait-Program $app.Run 600000
 Assert-That ($result.Exit-eq0) "$failure`: $($result.Text)"
 $report=Get-Content -LiteralPath $reference.report -Raw|ConvertFrom-Json
 $snapshot=[regex]::Match([IO.File]::ReadAllText($report.log),'(?m)^PLAYER-SNAPSHOT ([^\r\n]+)').Groups[1].Value.Trim()
 $appSnapshot=[regex]::Match($result.Text,'(?m)^SNAPSHOT ([^\n]+)').Groups[1].Value.Trim()
 Assert-That ($snapshot-and$appSnapshot-ceq$snapshot) "CPU state: $appSnapshot / $snapshot"
 $pairs=[ordered]@{pram=$reference.persistence.pramOutput;disk=$report.storage.export.Image;frame=@(Get-ChildItem (Join-Path $reference.work 'diagnostic') -Filter 'frame-*.raw')[0].FullName}
 if($Floppy35){$pairs.floppy35=$reference.floppy35.export};if($Floppy525){$pairs.floppy525=$reference.floppy525.export}
 foreach($name in $pairs.Keys){Assert-That ((Get-Hash (Join-Path $app.Out $name))-eq(Get-Hash $pairs[$name])) "$name is the same as with run-player.ps1"}
 $compared=$true
}
Assert-That ((Get-InputHashes)-ceq$inputsBefore) 'the input files are unchanged'
[ordered]@{success=$true;checks=$script:checks;compared=$compared;pictures=$Pictures;work=$work}|ConvertTo-Json
