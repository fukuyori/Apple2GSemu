#requires -Version 7.0

<#
.SYNOPSIS
Run the bounded Apple IIgs player with an optional native window.
.DESCRIPTION
The default compiles private source snapshots without starting the ROM or a window.
Native mode displays from startup. Closing its window ends the run.
Original ROM, PRAM and media remain read-only; exports use new private files.
Media-backed runs save settings and media together after a normal exit and
automatically load the last complete generation on the next matching run.
.PARAMETER RunWindow
Start a native window and deliver physical keyboard/mouse input through ADB.
Ctrl+F11 (Option+F11 on macOS) is Control-Reset and F12 ends the run normally.
F9 switches fast-forward on and off: no waiting and no sound, marked in the upper right border.
Except on macOS, left Alt is Command and right Alt is Option.
.PARAMETER Headless
Run without a window for the specified finite slice budget.
.PARAMETER PrepareOnly
Compile definitions and validate the composed runner without starting the guest.
.PARAMETER MaxSlices
Maximum number of finite CPU slices. Default 1000000.
.PARAMETER SliceSize
Boundary opportunities per slice, between 1 and 10000. Default 1000.
.PARAMETER WaitMilliseconds
Finite host sleep between slices, between 0 and 1000. Default 1.
.PARAMETER TimeoutSeconds
Host process deadline in seconds, at most 900. Default 900.
.PARAMETER StorageImage
Optional 2IMG/ZIP media copied into private storage; requires Pram as well.
.PARAMETER Pram
Optional existing 256-byte PRAM used with StorageImage; never overwritten.
.PARAMETER Floppy35Image
Optional 800KB 2MG/ZIP in drive1, alongside StorageImage and Pram.
All three saved payloads are published in one generation after a normal exit.
.PARAMETER Floppy525Image
Optional 140KB DOS-order .dsk/.do in slot 6 drive 1; requires Pram. Without StorageImage
the guest starts from it. The original is never written; changes are saved with the generation.
.PARAMETER CharacterRom
Mega II character ROM (344s0047.bin) for the text glyphs. Without the default file the built-in font is used.
.PARAMETER RtcSeconds
Optional fixed local-1904 epoch seconds for repeatable diagnostics.
Omit to use the PC local calendar once at startup, then advance in guest time.
.PARAMETER StateDirectory
Parent directory for private persistent sessions. Default data/player-state.
Original media and seed PRAM identify a session; generations are retained.
.PARAMETER NoPersistence
Use the original inputs without reading or writing the persistent store.
Private diagnostic exports are still produced.
.PARAMETER ExactMouseMotion
Keep each accepted motion sample in native mode. By default native input
coalesces compatible unsent motion while preserving button edges and the head.
.PARAMETER RelativeMouse
Send plain host mouse motion and keep the host cursor visible. By default the guest
cursor follows the host pointer and the host cursor is hidden over the picture.
.PARAMETER FastTicks
Run each slice for this many 14M ticks on the fast 65C816 core. 0 keeps one opcode
for each opportunity. SliceSize is then ignored, and executed steps are not counted.
The default is one video frame, 238944, with RunWindow, and 0 without a window.
A window with FastTicks also plays sound and keeps the guest at real speed.
.PARAMETER NoSound
With RunWindow and FastTicks, play no sound; the host clock sets the speed.
.PARAMETER StraightSound
音量registerを直線で扱い、どの声も1倍にする。省略時はMAMEが示すApple IIgsの測定値の曲線で、最高有効の声は3倍。
.PARAMETER ReferenceCore
With FastTicks, run the same slices on the reference core, to compare the results.
#>
[CmdletBinding()]
param([switch]$RunWindow,[switch]$Headless,[switch]$PrepareOnly,[string]$Sigma='',
 [string]$Rom='roms/ROM',[string]$McuRom='roms/341s0345.bin',[string]$CharacterRom='roms/344s0047.bin',
 [string]$StorageImage='',[string]$Pram='',[string]$Floppy35Image='',[string]$Floppy525Image='',
 [string]$StateDirectory='',[switch]$NoPersistence,[switch]$ExactMouseMotion,[switch]$RelativeMouse,
 [ValidateRange(0,143181815)][int]$FastTicks=0,[switch]$ReferenceCore,[switch]$NoSound,[switch]$StraightSound,
 [Nullable[uint32]]$RtcSeconds=$null,
 [ValidateRange(1,1000000)][int]$MaxSlices=1000000,
 [ValidateRange(1,10000)][int]$SliceSize=1000,
 [ValidateRange(0,1000)][int]$WaitMilliseconds=1,
 [ValidateRange(1,900)][int]$TimeoutSeconds=900)
$ErrorActionPreference='Stop'
if(([int][bool]$RunWindow+[int][bool]$Headless+[int][bool]$PrepareOnly)-gt1){throw 'Choose only one execution mode.'}
if([bool]($StorageImage-or$Floppy525Image)-ne[bool]$Pram){throw 'Specify Pram together with StorageImage or Floppy525Image.'}
if($Floppy35Image-and-not$StorageImage){throw 'Floppy35Image requires StorageImage and Pram; block boot is retained.'}
if($RunWindow-and-not$PSBoundParameters.ContainsKey('FastTicks')){$FastTicks=238944}
if($ReferenceCore-and-not$FastTicks){throw 'ReferenceCore requires FastTicks.'}
$root=Split-Path -Parent $PSScriptRoot
foreach($assetName in @('Rom','McuRom','CharacterRom','StorageImage','Pram','Floppy35Image','Floppy525Image')){
 $assetValue=Get-Variable -Name $assetName -ValueOnly
 if($assetValue-and-not[IO.Path]::IsPathRooted($assetValue)){
  Set-Variable -Name $assetName -Value (Join-Path $root $assetValue)
 }
}
if(-not$PSBoundParameters.ContainsKey('CharacterRom')-and-not(Test-Path -LiteralPath $CharacterRom)){$CharacterRom=''}
if($CharacterRom){
 $CharacterRom=(Resolve-Path -LiteralPath $CharacterRom).Path
 if($CharacterRom-match'["\r\n]'){throw 'Character ROM path cannot contain quotes or newlines.'}
 if((Get-FileHash -LiteralPath $CharacterRom).Hash-ne'3B5FD244527DA93EF66E17F61DBE9465CE5174651B82D8E7B2AB19F75815E390'){throw 'CharacterRom requires the fingerprinted Mega II image 344S0047.'}
}
if(-not$Sigma){$Sigma='sigma'}
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$relative='build/player-'+[guid]::NewGuid().ToString('N')
$work=Join-Path $root $relative
[void][IO.Directory]::CreateDirectory((Join-Path $work 'src'))
$source=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files=@($source.FullName)+@($PSCommandPath,(Join-Path $PSScriptRoot 'trace-rom.ps1'),
 (Join-Path $PSScriptRoot 'player-state.ps1'),(Join-Path $PSScriptRoot 'player-floppy35.ps1'),(Join-Path $PSScriptRoot 'player-floppy525.ps1'),
 (Join-Path $PSScriptRoot 'rtc-time.ps1'),(Join-Path $PSScriptRoot 'storage-media.ps1'),
 (Join-Path $root 'tests/rom/diagnostic.fs'),$exe)
foreach($asset in @($Rom,$McuRom,$CharacterRom,$StorageImage,$Pram,$Floppy35Image,$Floppy525Image)){
 if($asset){$files+=if([IO.Path]::IsPathRooted($asset)){$asset}else{Join-Path $root $asset}}
}
function Get-PlayerHashes {
 @($files|Sort-Object -Unique|ForEach-Object {
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_);sha256=(Get-FileHash -LiteralPath $_).Hash}
 })
}
$before=@(Get-PlayerHashes)
$before|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs.json')
$privateStateHelper=Join-Path $work 'player-state.ps1'
[IO.File]::Copy((Join-Path $PSScriptRoot 'player-state.ps1'),$privateStateHelper)
. $privateStateHelper
foreach($helperName in @('player-floppy35.ps1','player-floppy525.ps1','rtc-time.ps1','storage-media.ps1')){
 [IO.File]::Copy((Join-Path $PSScriptRoot $helperName),(Join-Path $work $helperName))
}
. (Join-Path $work 'player-floppy35.ps1')
. (Join-Path $work 'player-floppy525.ps1')
foreach($file in $source){
 $part=[IO.Path]::GetRelativePath((Join-Path $root 'src'),$file.FullName)
 $destination=Join-Path (Join-Path $work 'src') $part
 [void][IO.Directory]::CreateDirectory((Split-Path -Parent $destination))
 [IO.File]::WriteAllText($destination,[IO.File]::ReadAllText($file.FullName).Replace('INCLUDE src/','INCLUDE '+$relative+'/src/'))
}
[IO.File]::Copy((Join-Path $root 'tests/rom/diagnostic.fs'),(Join-Path $work 'diagnostic.fs'))
$windowLiteral=if($RunWindow){'TRUE'}else{'FALSE'}
$mouseMotionPolicy=if($ExactMouseMotion){'exact'}else{'coalesced'}
$floppyIncludes=@();$floppyDefinitions=@()
if($Floppy35Image-or$Floppy525Image){$floppyIncludes=@([IO.File]::ReadAllText((Join-Path $work 'src/floppy-track.fs')))}
if($Floppy35Image){
 $floppyIncludes+=@('gcr35.fs','floppy35-drive.fs','floppy35-media.fs','floppy35.fs','player-floppy35.fs')|
  ForEach-Object {[IO.File]::ReadAllText((Join-Path $work "src/$_"))}
 $floppyDefinitions=@('VARIABLE PR-F35-SAVE-ERROR VARIABLE PR-F35-QUIESCE-ERROR',
  'VARIABLE PR-F35-RAW-ERROR VARIABLE PR-F35-END-ERROR VARIABLE PR-F35-STARTED',
  'CREATE PR-F35-RAW-XTS 160 CELLS ALLOT')
 for($i=0;$i-lt160;$i++){
  $pathWord='PR-F35-RAW-'+$i.ToString('000')
  $floppyDefinitions+=(': '+$pathWord+' S" '+$relative+'/floppy35-raw/track-'+$i.ToString('000')+'.gsft" ;')
  $floppyDefinitions+=("' "+$pathWord+' PR-F35-RAW-XTS '+$i+' CELLS + !')
 }
 $floppyBody=@'
: PR-F35-RAW-PATH DUP 0< OVER 160 >= OR IF DROP -4970 THROW THEN CELLS PR-F35-RAW-XTS + @ EXECUTE ;
: PR-F35-MOUNT ['] PR-F35-RAW-PATH GS-PF35-RAW-PATH-XT ! S" @@WORK@@/floppy35-input.2mg" GS-PF35-MOUNT TRUE PR-F35-STARTED !
 ['] GS-F35A-PREBUILD GS-PLAYER-IDLE-XT ! ;
: PR-F35-SAVE GS-PF35-QUIESCE S" @@WORK@@/floppy35-output.2mg" GS-PF35-SAVE ;
: PR-F35-END TRUE GS-PF35-END ;
: PR-F35-FINISH
 ['] GS-PF35-QUIESCE CATCH PR-F35-QUIESCE-ERROR !
 ['] GS-PF35-DUMP-RAW CATCH PR-F35-RAW-ERROR !
 ['] PR-F35-END CATCH PR-F35-END-ERROR !
 ." PLAYER-FLOPPY35 " PR-F35-STARTED @ . PR-F35-SAVE-ERROR @ . PR-F35-QUIESCE-ERROR @ . PR-F35-RAW-ERROR @ . PR-F35-END-ERROR @ . CR ;
'@
 $floppyDefinitions+=$floppyBody.Replace('@@WORK@@',$relative)
}
if($Floppy525Image){
 $floppyIncludes+=@('gcr525.fs','floppy525-media.fs','floppy525-drive.fs','floppy525.fs','player-floppy525.fs')|
  ForEach-Object {[IO.File]::ReadAllText((Join-Path $work "src/$_"))}
 $floppyDefinitions+=Get-PlayerFloppy525Definitions $relative
}
if($floppyIncludes.Count){
 # One file: Sigma accepts at most 64 source files, and the full player is close to that.
 [IO.File]::WriteAllText((Join-Path $work 'floppy35-run.fs'),(($floppyIncludes+$floppyDefinitions)-join[Environment]::NewLine))
 $floppyIncludes=@('INCLUDE '+$relative+'/floppy35-run.fs')
}
$charsetWord=if($CharacterRom){@"
CREATE PR-CHARSET-BYTES 2048 ALLOT
: PR-CHARSET { | file -- }
 S" $($CharacterRom.Replace('\','/'))" R/O BIN OPEN-FILE THROW TO file
 PR-CHARSET-BYTES 2048 file READ-FILE THROW 2048 <> IF -4511 THROW THEN file CLOSE-FILE THROW
 PR-CHARSET-BYTES GS-VIDEO-CHARSET! ;
"@}else{': PR-CHARSET ;'}
$fixture=@'
VARIABLE PR-CLEANUP-ERROR VARIABLE PR-OUTER-ERROR VARIABLE PR-DETACH-ERROR
\ Passive timing/queue observations; never pump input or advance guest time.
VARIABLE PR-OBS-NEXT VARIABLE PR-OBS-INPUT-XT VARIABLE PR-OBS-PRESENT-XT VARIABLE PR-OBS-WAIT-XT
2VARIABLE PR-OBS-I-START 2VARIABLE PR-OBS-P-START 2VARIABLE PR-OBS-W-START
2VARIABLE PR-OBS-I-US 2VARIABLE PR-OBS-P-US 2VARIABLE PR-OBS-W-US
VARIABLE PR-OBS-I-MAX VARIABLE PR-OBS-P-MAX VARIABLE PR-OBS-W-MAX
VARIABLE PR-OBS-POINTER-MAX VARIABLE PR-OBS-MOUSE-MAX VARIABLE PR-OBS-KEY-MAX
: PR-OBS-ADD { start total maximum | elapsed -- }
 UTIME start 2@ D- 2DUP D0< IF 2DROP -4874 THROW THEN
 2DUP total 2@ D+ total 2! D>S TO elapsed
 maximum @ elapsed MAX maximum ! ;
: PR-OBS-QUEUES
 GS-INPUT-POINTER-COUNT @ PR-OBS-POINTER-MAX @ MAX PR-OBS-POINTER-MAX !
 GS-ADB-MOUSE-QUEUE-COUNT @ PR-OBS-MOUSE-MAX @ MAX PR-OBS-MOUSE-MAX !
 GS-ADB-KEYBOARD-COUNT @ PR-OBS-KEY-MAX @ MAX PR-OBS-KEY-MAX ! ;
: PR-MOUSE-OBSERVE
 ." PLAYER-MOUSE-OBSERVE 1 " UTIME D.
 GS-PLAYER-OPPORTUNITIES @ . GS-PLAYER-PC . GS-TICKS @ .
 GS-AM-COMMAND @ . GS-ADB-MOUSE-ADDRESS @ . GS-ADB-MOUSE-SRQ-ENABLE @ .
 GS-AM-TX-REG @ . GS-AM-ACTION @ . GS-ADB-MOUSE-STATE @ . GS-AM-TX-PHASE @ .
 GS-ADB-WIRE-OWNER @ . GS-ADB-WIRE-TX-COLLIDED @ .
 GS-ADB-MOUSE-QUEUE-COUNT @ . GS-ADB-MOUSE-BUTTONS @ . GS-AM-COMMITTED-BUTTON @ .
 GS-AM-SNAP-DX @ . GS-AM-SNAP-DY @ . GS-AM-SNAP-BUTTON @ .
 GS-ADB-MOUSE-TALK0-STARTS @ . GS-ADB-MOUSE-TALK0-REPLIES @ . GS-ADB-MOUSE-TALK0-COMMITS @ .
 GS-ADB-MOUSE-ABORTS @ . GS-ADB-MOUSE-RESETS @ . GS-ADB-MOUSE-COALESCED @ .
 GS-INPUT-MOUSE-COALESCE @ . GS-ADB-STATUS @ . GS-IRQ @ . GS-P @ . CR ;
: PR-OBSERVE
 ." PLAYER-OBSERVE " UTIME D.
 GS-PLAYER-OPPORTUNITIES @ . GS-PLAYER-STEPS @ . GS-PLAYER-PC . GS-TICKS @ .
 GS-INPUT-POINTER-COUNT @ . GS-ADB-MOUSE-QUEUE-COUNT @ . GS-ADB-KEYBOARD-COUNT @ .
 GS-ADB-MOUSE-TX-COUNT @ . GS-ADB-KEYBOARD-TX-COUNT @ .
 PR-OBS-POINTER-MAX @ . PR-OBS-MOUSE-MAX @ . PR-OBS-KEY-MAX @ .
 PR-OBS-I-US 2@ D. PR-OBS-P-US 2@ D. PR-OBS-W-US 2@ D.
 PR-OBS-I-MAX @ . PR-OBS-P-MAX @ . PR-OBS-W-MAX @ . CR PR-MOUSE-OBSERVE ;
: PR-OBS-INPUT
 PR-OBS-QUEUES UTIME PR-OBS-I-START 2!
 PR-OBS-INPUT-XT @ ?DUP IF EXECUTE THEN
 PR-OBS-I-START PR-OBS-I-US PR-OBS-I-MAX PR-OBS-ADD PR-OBS-QUEUES ;
: PR-OBS-PRESENT
 UTIME PR-OBS-P-START 2!
 PR-OBS-PRESENT-XT @ ?DUP IF EXECUTE THEN
 PR-OBS-P-START PR-OBS-P-US PR-OBS-P-MAX PR-OBS-ADD
 GS-PLAYER-OPPORTUNITIES @ PR-OBS-NEXT @ >= IF
  PR-OBSERVE GS-PLAYER-OPPORTUNITIES @ 100000 + PR-OBS-NEXT !
 THEN ;
: PR-OBS-WAIT
 UTIME PR-OBS-W-START 2!
 PR-OBS-WAIT-XT @ ?DUP IF EXECUTE ELSE MS THEN
 PR-OBS-W-START PR-OBS-W-US PR-OBS-W-MAX PR-OBS-ADD ;
: PR-OBS-START
 100000 PR-OBS-NEXT !
 GS-PLAYER-INPUT-XT @ PR-OBS-INPUT-XT ! ['] PR-OBS-INPUT GS-PLAYER-INPUT-XT !
 GS-PLAYER-PRESENT-XT @ PR-OBS-PRESENT-XT ! ['] PR-OBS-PRESENT GS-PLAYER-PRESENT-XT !
 GS-PLAYER-WAIT-XT @ PR-OBS-WAIT-XT ! ['] PR-OBS-WAIT GS-PLAYER-WAIT-XT ! ;
: PR-SAVE-PRAM { | file -- }
 GS-PLAYER-DRAIN-STORAGE
 GS-RTC-SYNC
 @@F35SAVE@@
 @@F525SAVE@@
 S" @@WORK@@/pram-output.bin" W/O BIN CREATE-FILE THROW TO file
 GS-RTC-PRAM 256 file WRITE-FILE THROW file CLOSE-FILE THROW ;
: PR-READY
 S" @@WORK@@/window-ready" W/O BIN CREATE-FILE THROW CLOSE-FILE THROW ;
: PR-CLEANUP { | error -- }
 ['] GS-PLAYER-NATIVE-END CATCH TO error
 ['] GS-PLAYER-DETACH CATCH DUP PR-DETACH-ERROR !
 error IF DROP ELSE TO error THEN error THROW ;
@@CHARSET@@
: PR-RUN
 PR-CHARSET
 @@F35MOUNT@@
 @@F525MOUNT@@
 GS-PLAYER-RESET GS-PLAYER-ATTACH
 @@FAST@@ GS-PLAYER-FAST-TICKS ! @@FASTCORE@@ N.ON !
 @@SLICE@@ GS-PLAYER-SLICE-SIZE ! @@WAIT@@ GS-PLAYER-WAIT-MS !
 @@TRACK@@ GS-PLAYER-NATIVE-TRACK ! @@MAC@@ GS-INPUT-KEYBOARD-MAC ! @@SOUND@@ GS-PLAYER-NATIVE-SOUND ! @@LEVELS@@ GS-DOC-MEASURED! @@WINDOW@@ IF GS-PLAYER-NATIVE-START @@MOUSEPOLICY@@ PR-READY THEN
 PR-OBS-START
 @@SLICES@@ GS-PLAYER-RUN DROP ;
: PR-EXECUTE { | error -- }
 ['] PR-RUN CATCH DUP PR-OUTER-ERROR ! TO error
 PR-OBS-QUEUES PR-OBSERVE
 error IF error GS-PLAYER-ERROR ! GS-PLAYER-FAILED GS-PLAYER-REASON ! THEN
 GS-PLAYER-CAPTURE
 ['] PR-CLEANUP CATCH PR-CLEANUP-ERROR !
 GS-PLAYER-STEPS @ RD-COUNT !
 GS-PLAYER-OPPORTUNITIES @ RD-OPPORTUNITIES !
 GS-PLAYER-SNAPSHOT CELL+ @ RD-START-PC !
 GS-PLAYER-ERROR @ ?DUP IF RD-ERROR ! 1 RD-REASON !
 ELSE PR-CLEANUP-ERROR @ ?DUP IF RD-ERROR ! 1 RD-REASON !
 ELSE GS-PLAYER-REASON @ GS-PLAYER-STP = IF 2 ELSE 0 THEN RD-REASON ! THEN THEN
 ." PLAYER-RESULT " GS-PLAYER-REASON @ . GS-PLAYER-ERROR @ . PR-CLEANUP-ERROR @ .
 GS-PLAYER-STEPS @ . GS-PLAYER-OPPORTUNITIES @ . GS-PLAYER-IDLES @ . GS-PLAYER-SLICES @ . CR
 ." PLAYER-SOUND " GS-PN-SOUND-ERROR @ . GS-PN-UNDERRUNS @ . GS-PN-DROPPED @ . GS-PN-PEAK @ . GS-PN-REBASES @ . GS-PN-SKIPPED @ . GS-PN-STALL-MAX @ . GS-PN-QUEUE-LOW @ . GS-PN-QUEUE-HIGH @ . CR
 ." PLAYER-SECONDARY " GS-PLAYER-SECONDARY-ERROR @ . PR-DETACH-ERROR @ . CR
 ." PLAYER-SNAPSHOT " 16 0 DO GS-PLAYER-SNAPSHOT I CELLS + @ . LOOP CR
 GS-PLAYER-ERROR @ PR-CLEANUP-ERROR @ OR GS-PLAYER-SECONDARY-ERROR @ OR 0=
 GS-PLAYER-REASON @ GS-PLAYER-BUDGET = GS-PLAYER-REASON @ GS-PLAYER-CLOSED = OR AND IF
  @@SAVEPRAM@@
  GS-PLAYER-CAPTURE
 THEN ;
'@
$fixture=$fixture.Replace('@@WORK@@',$relative).Replace('@@SLICE@@',[string]$SliceSize).
 Replace('@@FAST@@',[string]$FastTicks).Replace('@@FASTCORE@@',$(if($ReferenceCore){'FALSE'}else{'TRUE'})).
 Replace('@@WAIT@@',[string]$WaitMilliseconds).Replace('@@SLICES@@',[string]$MaxSlices).
 Replace('@@WINDOW@@',$windowLiteral).Replace('@@TRACK@@',$(if($RelativeMouse){'FALSE'}else{'TRUE'})).Replace('@@MAC@@',$(if($IsMacOS){'TRUE'}else{'FALSE'})).Replace('@@SOUND@@',$(if($NoSound){'FALSE'}else{'TRUE'})).Replace('@@LEVELS@@',$(if($StraightSound){'FALSE'}else{'TRUE'})).
 Replace('@@MOUSEPOLICY@@',$(if($ExactMouseMotion){'FALSE GS-INPUT-MOUSE-COALESCE !'}else{''})).
 Replace('@@CHARSET@@',$charsetWord).
 Replace('@@F525MOUNT@@',$(if($Floppy525Image){'PR-F525-MOUNT'}else{''})).
 Replace('@@F525SAVE@@',$(if($Floppy525Image){"['] PR-F525-SAVE CATCH PR-F525-SAVE-ERROR !"}else{''})).
 Replace('@@F35MOUNT@@',$(if($Floppy35Image){'PR-F35-MOUNT'}else{''})).
 Replace('@@F35SAVE@@',$(if($Floppy35Image){"['] PR-F35-SAVE CATCH PR-F35-SAVE-ERROR !"}else{''})).
 Replace('@@SAVEPRAM@@',$(if($floppyIncludes.Count){"['] PR-SAVE-PRAM CATCH ?DUP IF DUP PR-CLEANUP-ERROR ! RD-ERROR ! 1 RD-REASON ! THEN"}else{'PR-SAVE-PRAM'}))
[IO.File]::WriteAllText((Join-Path $work 'player-run.fs'),$fixture)
$includes=@('INCLUDE '+$relative+'/src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL',
 'INCLUDE '+$relative+'/src/mcu.fs', 'INCLUDE '+$relative+'/diagnostic.fs',
 'INCLUDE '+$relative+'/src/player.fs','INCLUDE '+$relative+'/src/player-native.fs')+
 $floppyIncludes+@('INCLUDE '+$relative+'/player-run.fs')
$compile=Join-Path $work 'compile.fs'
[IO.File]::WriteAllText($compile,($includes-join[Environment]::NewLine)+
 [Environment]::NewLine+': PR-COMPILE DEPTH IF -4870 THROW THEN ." PLAYER-COMPILE-PASS" CR ; PR-COMPILE BYE')
$compileInfo=[Diagnostics.ProcessStartInfo]::new()
$compileInfo.FileName=$exe;$compileInfo.WorkingDirectory=$root;$compileInfo.UseShellExecute=$false
$compileInfo.CreateNoWindow=$true;$compileInfo.RedirectStandardOutput=$true;$compileInfo.RedirectStandardError=$true
$heapArgument=if($floppyIncludes.Count){'-m256M'}else{'-m128M'}
$compileInfo.ArgumentList.Add($heapArgument);$compileInfo.ArgumentList.Add($compile)
$compiler=[Diagnostics.Process]::new();$compiler.StartInfo=$compileInfo
try {
 [void]$compiler.Start();$out=$compiler.StandardOutput.ReadToEndAsync();$err=$compiler.StandardError.ReadToEndAsync()
 if(-not$compiler.WaitForExit(30000)){$compiler.Kill($true);$compiler.WaitForExit();throw 'Player compile timed out.'}
 $compileOutput=$out.GetAwaiter().GetResult();$compileError=$err.GetAwaiter().GetResult()
 if($compiler.ExitCode-ne0-or$compileError.Trim()-or-not$compileOutput.Contains('PLAYER-COMPILE-PASS')){
  throw "Player compile failed: $compileOutput $compileError"
 }
} finally {$compiler.Dispose()}
$runner=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'trace-rom.ps1'))
function Replace-PlayerOnce([string]$text,[string]$old,[string]$new){
 if(([regex]::Matches($text,[regex]::Escape($old))).Count-ne1){throw "Player composition marker missing or ambiguous: $old"}
 $text.Replace($old,$new)
}
$extra='INCLUDE tests/rom/diagnostic.fs'+[Environment]::NewLine+
 'INCLUDE '+$relative+'/src/player.fs'+[Environment]::NewLine+
 'INCLUDE '+$relative+'/src/player-native.fs'+[Environment]::NewLine+
 $(if($floppyIncludes.Count){($floppyIncludes-join[Environment]::NewLine)+[Environment]::NewLine}else{''})+
 'INCLUDE '+$relative+'/player-run.fs'
$runner=Replace-PlayerOnce $runner 'INCLUDE tests/rom/diagnostic.fs' $extra
$runner=Replace-PlayerOnce $runner 'GS-MCU-MACHINE-POWER-ON GS-GLU-ATTACH GS-MCU-SCHEDULER-START' 'GS-MCU-MACHINE-POWER-ON GS-GLU-ATTACH GS-ADB-BUS-ATTACH GS-INPUT-MOUSE-ATTACH GS-MCU-SCHEDULER-START'
$runner=Replace-PlayerOnce $runner 'GS-MACHINE-IRQ-SYNC $MaxInstructions RD-RUN THEN' ('GS-MACHINE-IRQ-SYNC 0 RD-COUNT ! 0 RD-REASON ! THEN'+[Environment]::NewLine+'RD-ERROR @ 0= IF PR-EXECUTE THEN')
if($floppyIncludes.Count){
 $finish=@($(if($Floppy35Image){'PR-F35-FINISH'}),$(if($Floppy525Image){'PR-F525-FINISH'})|Where-Object {$_})-join' '
 $drives=@($(if($Floppy35Image){'explicit unit1 MFD51W 800K'}),$(if($Floppy525Image){'explicit unit1 5.25-inch 140K'})|Where-Object {$_})
 $runner=Replace-PlayerOnce $runner 'GS-RTC-SYNC GS-IWM-SYNC' ('GS-RTC-SYNC'+[Environment]::NewLine+$finish)
 $runner=Replace-PlayerOnce $runner "if(`$StorageImage){`$info.ArgumentList.Add('-m128M')}" "`$info.ArgumentList.Add('-m256M')"
 $runner=Replace-PlayerOnce $runner "drives=0;sense=1;flux='no transitions'" "drives=$($drives.Count);sense=`$null;flux='$($drives-join', '); detached after export'"
}
$waitMarker='if(-not $p.WaitForExit($TimeoutSeconds*1000)){$p.Kill($true);$p.WaitForExit();throw ''ROM diagnostic timed out.''}'
$processRecord=@'
 [ordered]@{pid=$p.Id;executable=$p.StartInfo.FileName;work='@@WORK@@';program=$program;started=[DateTimeOffset]::Now.ToString('o')}|
 ConvertTo-Json|Set-Content -LiteralPath '@@WORK@@/controller-process.json'
 Write-Host "PLAYER-RUNNING pid=$($p.Id) work=@@WORK@@"
'@
$processRecord=$processRecord.Replace('@@WORK@@',$work.Replace("'","''"))
$timeoutHandled=@'
if(-not $p.WaitForExit($TimeoutSeconds*1000)){
 $p.Kill($true);$p.WaitForExit()
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$outTask.GetAwaiter().GetResult())
 [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$errTask.GetAwaiter().GetResult())
 throw 'ROM diagnostic timed out.'
}
'@
$runner=Replace-PlayerOnce $runner $waitMarker ($processRecord+[Environment]::NewLine+$timeoutHandled)
foreach($helperName in @('rtc-time.ps1','storage-media.ps1')){
 $oldHelper='. (Join-Path $PSScriptRoot '+"'"+$helperName+"')"
 $newHelper=". (Join-Path '"+$work.Replace("'","''")+"' '"+$helperName+"')"
 $runner=Replace-PlayerOnce $runner $oldHelper $newHelper
}
$runner=$runner.Replace('$PSScriptRoot',("'"+$PSScriptRoot.Replace("'","''")+"'"))
$runner=$runner.Replace("'build/rom-diagnostic'",("'"+$relative+"/diagnostic'"))
$runner=$runner.Replace('INCLUDE src/','INCLUDE '+$relative+'/src/')
$runner=$runner.Replace('INCLUDE tests/rom/diagnostic.fs','INCLUDE '+$relative+'/diagnostic.fs')
$runner=$runner.Replace("Join-Path "+'$root '+"'src'",("Join-Path "+'$root '+"'"+$relative+"/src'"))
$runner=$runner.Replace("'tests/rom/diagnostic.fs'",("'"+$relative+"/diagnostic.fs'"))
$runner=Replace-PlayerOnce $runner 'maxInstructions=$MaxInstructions;initialBoundaryBudget=$MaxInstructions' ('maxInstructions=$null;initialBoundaryBudget=0;playerMaxSlices='+$MaxSlices+';playerSliceSize='+$SliceSize)
$runner=Replace-PlayerOnce $runner "budgetPolicy='bounded boundary opportunities; reset/hold opportunities do not count as CPU steps'" "budgetPolicy='player slice budget; reset/hold opportunities do not count as CPU steps'"
$privateRunner=Join-Path $work 'trace-player.ps1'
[IO.File]::WriteAllText($privateRunner,$runner)
$tokens=$null;$parseErrors=$null
[void][Management.Automation.Language.Parser]::ParseFile($privateRunner,[ref]$tokens,[ref]$parseErrors)
if($parseErrors.Count){throw 'Composed player runner syntax failed.'}
$privateFiles=@(Get-ChildItem $work -Recurse -File|Where-Object Name -ne 'inputs.json')
function Get-PlayerSnapshotHashes {
 @($privateFiles|Sort-Object FullName|ForEach-Object {
  [ordered]@{file=[IO.Path]::GetRelativePath($work,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
 })
}
$privateBefore=@(Get-PlayerSnapshotHashes)
$privateBefore|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'snapshot-inputs.json')
if(-not$RunWindow-and-not$Headless){
 if(($before|ConvertTo-Json -Compress)-ne(@(Get-PlayerHashes)|ConvertTo-Json -Compress)){throw 'Player inputs changed.'}
 [ordered]@{mode='prepare-only';windowOpened=$false;nativeMouseMotion=$mouseMotionPolicy;fingerprintsMatch=$true;output=$compileOutput.Trim();work=$work}|ConvertTo-Json
 return
}
$mutex=$null;$locked=$false;$stateSession=$null
$persistenceEnabled=[bool]($StorageImage-or$Floppy525Image)-and-not$NoPersistence
$stateLoaded=$null;$statePublished=$null;$pramInputSource=$null;$pramInputHash=$null
$floppyInput=$null;$floppyOutputs=$null;$floppyResult=$null
$floppy525Input=$null;$floppy525Outputs=$null;$floppy525Result=$null
try {
 if($RunWindow){
  $mutex=[Threading.Mutex]::new($false,'Local\Apple2gsGuiAcceptance')
  $locked=$mutex.WaitOne(0)
  if(-not$locked){throw 'Another native acceptance owns the UI gate.'}
 }
 $effectiveMedia=$StorageImage;$effectivePram=$Pram;$effectiveFloppy35=$Floppy35Image;$effectiveFloppy525=$Floppy525Image
 if($persistenceEnabled){
  if(-not$StateDirectory){$StateDirectory=Join-Path $root 'data/player-state'}
  elseif(-not[IO.Path]::IsPathRooted($StateDirectory)){$StateDirectory=Join-Path $root $StateDirectory}
  $identityArguments=@{RomPath=$Rom;McuPath=$McuRom;MediaPath=$StorageImage;PramPath=$Pram}
  if($Floppy35Image){$identityArguments.Floppy35Path=$Floppy35Image}
  if($Floppy525Image){$identityArguments.Floppy525Path=$Floppy525Image}
  $identity=Get-PlayerStateIdentity @identityArguments
  $stateSession=Open-PlayerStateSession -StateDirectory $StateDirectory -Identity $identity
  $stateLoaded=$stateSession.Current
  if($stateLoaded){
   $effectiveMedia=$stateLoaded.Media;$effectivePram=$stateLoaded.Pram
   if($Floppy35Image){
    if(-not$stateLoaded.Floppy35){throw 'Complete saved Floppy35 payload missing; previous generation retained.'}
    $effectiveFloppy35=$stateLoaded.Floppy35
   }
   if($Floppy525Image){$effectiveFloppy525=$stateLoaded.Floppy525}
  }
 }
 if($effectivePram){
  $pramInputSource=$effectivePram
  $pramInputHash=(Get-FileHash -LiteralPath $pramInputSource).Hash
  $effectivePram=Join-Path $work 'pram-input.bin'
  [IO.File]::Copy($pramInputSource,$effectivePram)
  if((Get-FileHash -LiteralPath $effectivePram).Hash-ne$pramInputHash){throw 'PRAM input copy changed.'}
  [ordered]@{source=$pramInputSource;copy=$effectivePram;sha256=$pramInputHash}|
   ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'execution-inputs.json')
 }
 if($Floppy35Image){
  $floppyInput=Copy-PlayerFloppy35Input -Source $effectiveFloppy35 -Work $work
  $floppyOutputs=New-PlayerFloppy35Outputs -Work $work
 }
 if($Floppy525Image){
  $floppy525Input=Copy-PlayerFloppy525Input -Source $effectiveFloppy525 -Work $work
  $floppy525Outputs=New-PlayerFloppy525Outputs $work
 }
 Write-Host "PLAYER-WORK $work"
 $arguments=@{Sigma=$exe;Rom=$Rom;McuRom=$McuRom;Video=$true
  MaxInstructions=1;TimeoutSeconds=$TimeoutSeconds;TraceEntries=32;CaptureFrame=$true}
 if($null-ne$RtcSeconds){$arguments.RtcSeconds=$RtcSeconds}
 if($effectivePram){$arguments.Pram=$effectivePram}
 if($StorageImage){$arguments.StorageImage=$effectiveMedia;$arguments.ExportStorage=$true}
 $summary=(& $privateRunner @arguments|Out-String)|ConvertFrom-Json
 $report=Get-Content -LiteralPath $summary.report -Raw|ConvertFrom-Json
 $stdout=[IO.File]::ReadAllText($report.log)
 $resultMatch=[regex]::Match($stdout,'(?m)^PLAYER-RESULT ([^\r\n]+)')
 if(-not$resultMatch.Success){throw 'Player result missing.'}
 $values=@($resultMatch.Groups[1].Value.Trim()-split'\s+'|ForEach-Object{[long]$_})
 $secondaryMatch=[regex]::Match($stdout,'(?m)^PLAYER-SECONDARY (-?\d+) (-?\d+)\s*$')
 if(-not$secondaryMatch.Success){throw 'Player secondary error diagnostics missing.'}
 if($values.Count-ne7-or$values[1]-ne0-or$values[2]-ne0-or$report.state.error-ne0-or$report.frame.error-ne0-or
  [long]$secondaryMatch.Groups[1].Value-ne0-or[long]$secondaryMatch.Groups[2].Value-ne0-or-not$report.fingerprintsMatch){
  throw 'Player execution or cleanup failed.'
 }
 $mouseMatches=[regex]::Matches($stdout,'(?m)^PLAYER-MOUSE-OBSERVE ([^\r\n]+)')
 if(-not$mouseMatches.Count){throw 'Player mouse observations missing.'}
 $mouseValues=@($mouseMatches[$mouseMatches.Count-1].Groups[1].Value.Trim()-split'\s+'|ForEach-Object{[long]$_})
 if($mouseValues.Count-ne30-or$mouseValues[0]-ne1){throw 'Unexpected player mouse observation schema.'}
 $mouseNames=@('version','hostMicroseconds','opportunities','pc','ticks','command','address','srqEnabled',
  'txRegister','action','state','txPhase','wireOwner','txCollided','queueCount','hostButton','committedButton',
  'snapshotDx','snapshotDy','snapshotButton','talk0Starts','talk0RepliesPrepared','talk0Commits','aborts','resets',
  'coalescedInputs','coalescingEnabled','gluStatus','cpuIrq','cpuP')
 $mouseObservation=[ordered]@{}
 for($i=0;$i-lt$mouseNames.Count;$i++){$mouseObservation[$mouseNames[$i]]=$mouseValues[$i]}
 $mouseObservation.coalescingEnabled=($mouseValues[26]-ne0)
 if($RunWindow-and$mouseObservation.coalescingEnabled-ne(-not$ExactMouseMotion)){
  throw 'Native mouse policy differs from the requested mode.'
 }
 $report|Add-Member -NotePropertyName mouseObservation -NotePropertyValue $mouseObservation
 $report|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $summary.report
 if($Floppy35Image){
  Assert-PlayerFloppy35Inputs $floppyInput
  $floppyMatch=[regex]::Match($stdout,'(?m)^PLAYER-FLOPPY35 (-?\d+) (-?\d+) (-?\d+) (-?\d+) (-?\d+)\s*$')
  if(-not$floppyMatch.Success-or[long]$floppyMatch.Groups[1].Value-eq0){throw 'Player Floppy35 mount/result missing; previous generation retained.'}
  $floppyErrors=@(2..5|ForEach-Object{[long]$floppyMatch.Groups[$_].Value})
  $rawOutputs=@(Get-ChildItem -LiteralPath $floppyOutputs.RawDirectory -File|Where-Object Length -gt 0|ForEach-Object{
   $raw=[IO.File]::ReadAllBytes($_.FullName)
   if($raw.Length-lt24-or[Text.Encoding]::ASCII.GetString($raw,0,8)-cne"GSFT1LE`0"){throw 'Player Floppy35 raw header is invalid.'}
   $period=[BitConverter]::ToInt64($raw,8);$count=[BitConverter]::ToInt64($raw,16)
   if($period-le0-or$period-ge4611686018427387904L-or$count-lt0-or$count-gt131072-or$raw.Length-ne24+$count*8){throw 'Player Floppy35 raw bounds are invalid.'}
   $previous=-1L
   for($i=0;$i-lt$count;$i++){
    $offset=[BitConverter]::ToInt64($raw,24+$i*8)
    if($offset-le$previous-or$offset-ge$period){throw 'Player Floppy35 raw offsets are invalid.'};$previous=$offset
   }
   [ordered]@{path=$_.FullName;period=$period;transitions=$count;sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
  })
  $floppyResult=[ordered]@{attachedDuringRun=$true;input=$floppyInput;export=$floppyOutputs.Image
   saveError=$floppyErrors[0];quiesceError=$floppyErrors[1];rawError=$floppyErrors[2];endError=$floppyErrors[3]
   rawTracks=$rawOutputs;timeoutPolicy='previous saved generation retained; forced termination cannot dump RAM overlays'}
  $floppyFailed=@($floppyErrors|Where-Object {$_-ne0}).Count-gt0
  if(-not$floppyFailed){
   $floppyExport=Assert-PlayerFloppy35Image $floppyOutputs.Image
   if($floppyExport.Length-ne$floppyInput.Length){throw 'Player Floppy35 complete export missing; previous generation retained.'}
   $floppyResult.exportSha256=(Get-FileHash -LiteralPath $floppyOutputs.Image).Hash
  }
  $floppyResult|ConvertTo-Json -Depth 6|Set-Content -LiteralPath (Join-Path $work 'floppy35-result.json')
  $report|Add-Member -NotePropertyName floppy35 -NotePropertyValue $floppyResult
  $report|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $summary.report
  if($floppyFailed){throw "Player Floppy35 save or cleanup failed; previous generation retained. See $work"}
 }
 if($Floppy525Image){
  Assert-PlayerFloppy525Inputs $floppy525Input
  $floppyMatch=[regex]::Match($stdout,'(?m)^PLAYER-FLOPPY525 (-?\d+) (-?\d+) (\d+) (\d+) (\d+) (-?\d+) (-?\d+)\s*$')
  if(-not$floppyMatch.Success-or[long]$floppyMatch.Groups[1].Value-eq0){throw 'Player Floppy525 mount/result missing; previous generation retained.'}
  $v=@(1..7|ForEach-Object{[long]$floppyMatch.Groups[$_].Value})
  $floppy525Result=[ordered]@{input=$floppy525Input;export=$floppy525Outputs.Image;exportSha256=$null
   saveError=$v[1];headQuarterTrack=$v[2];headMoves=$v[3];changedSectors=$v[4];rawError=$v[5];endError=$v[6]
   rawTracks=@(Get-ChildItem -LiteralPath $floppy525Outputs.RawDirectory -File|Where-Object Length -gt 0|ForEach-Object Name)}
  $floppyFailed=($v[1]-ne0-or$v[5]-ne0-or$v[6]-ne0)
  if(-not$floppyFailed){$floppy525Result.exportSha256=(Assert-PlayerFloppy525Image $floppy525Outputs.Image).Sha256}
  $report|Add-Member -NotePropertyName floppy525 -NotePropertyValue $floppy525Result
  $report|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $summary.report
  if($floppyFailed){throw "Player Floppy525 save or cleanup failed; previous generation retained. See $work"}
 }
 if(($before|ConvertTo-Json -Compress)-ne(@(Get-PlayerHashes)|ConvertTo-Json -Compress)-or
  ($privateBefore|ConvertTo-Json -Compress)-ne(@(Get-PlayerSnapshotHashes)|ConvertTo-Json -Compress)){
  throw 'Player source or private snapshot changed.'
 }
 if($pramInputSource-and((Get-FileHash -LiteralPath $pramInputSource).Hash-ne$pramInputHash-or
  (Get-FileHash -LiteralPath $effectivePram).Hash-ne$pramInputHash)){
  throw 'Selected PRAM input changed; previous generation retained.'
 }
 $pramOutput=Join-Path $work 'pram-output.bin'
 if($stateSession-and$values[0]-in@(0,1)){
  if($StorageImage-and($report.storage.state.error-ne0-or($report.storage.state.status-band128))){
   throw 'Media controller has an incomplete or failed command; previous generation retained.'
  }
  if(-not(Test-Path -LiteralPath $pramOutput)-or(Get-Item -LiteralPath $pramOutput).Length-ne256){
   throw 'Complete PRAM output missing; previous generation retained.'
  }
  if($StorageImage-and((Get-FileHash -LiteralPath $report.storage.media.Image).Hash-ne$report.storage.media.ImageSha256-or
   (Get-FileHash -LiteralPath $report.storage.export.Image).Hash-ne$report.storage.export.Sha256)){
   throw 'Media base or export changed; previous generation retained.'
  }
  $publishArguments=@{Session=$stateSession;Pram=$pramOutput}
  if($StorageImage){$publishArguments.Media=$report.storage.export.Image}
  if($Floppy35Image){$publishArguments.Floppy35=$floppyOutputs.Image}
  if($Floppy525Image){$publishArguments.Floppy525=$floppy525Outputs.Image}
  $statePublished=Publish-PlayerState @publishArguments
 }
 $soundMatch=[regex]::Match($stdout,'(?m)^PLAYER-SOUND (-?\d+) (\d+) (\d+) (\d+) (\d+) (\d+) (\d+) (-?\d+) (\d+)\s*$')
 if(-not$soundMatch.Success){throw 'Player sound result missing.'}
 $soundValues=@(1..9|ForEach-Object{[long]$soundMatch.Groups[$_].Value})
 $sound=[ordered]@{enabled=[bool]($RunWindow-and$FastTicks-and-not$NoSound);levels=$(if($StraightSound){'straight'}else{'measured'});error=$soundValues[0];underruns=$soundValues[1]
  droppedFrames=$soundValues[2];peak=$soundValues[3];clockRestarts=$soundValues[4]
  queuedMinimum=$(if($soundValues[7]-ge0){$soundValues[7]}else{$null});queuedMaximum=$(if($soundValues[7]-ge0){$soundValues[8]}else{$null})}
 $display=[ordered]@{skippedFrames=$soundValues[5];longestStallMicroseconds=$soundValues[6]}
 $result=[ordered]@{success=$true;mode=$(if($RunWindow){'native-window'}else{'headless'})
  mouseMotionPolicy=$(if($RunWindow){$mouseMotionPolicy}else{'not-polled'})
  mouseObservation=$mouseObservation
  reason=$values[0];error=$values[1];cleanupError=$values[2];steps=$values[3]
  secondaryError=[long]$secondaryMatch.Groups[1].Value;detachError=[long]$secondaryMatch.Groups[2].Value
  opportunities=$values[4];idles=$values[5];slices=$values[6];maxSlices=$MaxSlices;sliceSize=$SliceSize
  fastTicks=$FastTicks;sound=$sound;display=$display
  fingerprintsMatch=$true;snapshotFingerprintsMatch=$true;report=$summary.report;work=$work;floppy35=$floppyResult;floppy525=$floppy525Result
 characterRom=$(if($CharacterRom){$CharacterRom}else{$null})
  persistence=[ordered]@{enabled=$persistenceEnabled;directory=$(if($stateSession){$stateSession.Directory}else{$null})
   loadedGeneration=$(if($stateLoaded){$stateLoaded.Generation}else{$null})
   savedGeneration=$(if($statePublished){$statePublished.Generation}else{$null})
   saved=[bool]$statePublished;pramOutput=$(if(Test-Path -LiteralPath $pramOutput){$pramOutput}else{$null})}}
 $json=$result|ConvertTo-Json -Depth 10
 [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json)
 $json
} catch {
 [ordered]@{success=$false;error=$_.Exception.Message;work=$work}|ConvertTo-Json|
  Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
} finally {
 try {if($stateSession){Close-PlayerStateSession -Session $stateSession}}
 finally {
  if($locked){$mutex.ReleaseMutex()}
  if($mutex){$mutex.Dispose()}
 }
}
