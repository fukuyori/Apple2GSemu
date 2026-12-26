#requires -Version 7.0
<#
.SYNOPSIS
Check the player's optional 5.25-inch image: ownership, saved generations and refused inputs.
.DESCRIPTION
Uses generated media only and one-slice headless runs of the selected ROM. No window is opened.
#>
[CmdletBinding()]
param([string]$Sigma='',[string]$Rom='roms/ROM',[string]$McuRom='roms/341s0345.bin')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'player-state.ps1')
. (Join-Path $PSScriptRoot 'player-floppy35.ps1')
if(-not$Sigma){$Sigma='sigma'}
$Sigma=(Get-Command $Sigma -ErrorAction Stop).Source
$relative='build/player-floppy525-'+[guid]::NewGuid().ToString('N')
$work=Join-Path $root $relative
[void][IO.Directory]::CreateDirectory($work)
$script:checks=0
function Assert-P5([bool]$Condition,[string]$Message){if(-not$Condition){throw $Message};$script:checks++}
function Reject-P5([scriptblock]$Action,[string]$Pattern){
 $message=''
 try{$null=& $Action}catch{$message=$_.Exception.Message}
 Assert-P5 ($message-match$Pattern) "Expected refusal '$Pattern', got '$message'."
}
function Get-P5Hash([string]$Path){(Get-FileHash -LiteralPath $Path).Hash}
$random=[Random]::new(3894)
function New-P5File([string]$Name,[int]$Length){
 $bytes=[byte[]]::new($Length);$random.NextBytes($bytes);$path=Join-Path $work $Name;[IO.File]::WriteAllBytes($path,$bytes);$path
}
function New-P5Block([string]$Name){
 $path=New-P5File $Name (64+819200);$bytes=[IO.File]::ReadAllBytes($path);[Array]::Clear($bytes,0,64)
 [Text.Encoding]::ASCII.GetBytes('2IMGTST1').CopyTo($bytes,0);[BitConverter]::GetBytes([uint16]64).CopyTo($bytes,8)
 [BitConverter]::GetBytes([uint16]1).CopyTo($bytes,10);[BitConverter]::GetBytes([uint32]1).CopyTo($bytes,12)
 [BitConverter]::GetBytes([uint32]1600).CopyTo($bytes,20);[BitConverter]::GetBytes([uint32]64).CopyTo($bytes,24)
 [BitConverter]::GetBytes([uint32]819200).CopyTo($bytes,28);[IO.File]::WriteAllBytes($path,$bytes);$path
}
$disk=New-P5File 'disk.dsk' 143360;$changed=New-P5File 'changed.dsk' 143360;$short=New-P5File 'short.dsk' 143359
$prodosOrder=New-P5File 'order.po' 143360;$pram=New-P5File 'seed-pram.bin' 256
$hard=New-P5Block 'hard.2mg';$small=New-P5Block 'small.2mg'
$originals=@($disk,$hard,$small,$pram);$before=@($originals|ForEach-Object{Get-P5Hash $_})
foreach($name in 'save.dsk','damaged.dsk','raw.gsft'){[IO.File]::WriteAllBytes((Join-Path $work $name),[byte[]]::new(0))}
$entry=Join-Path $work 'entry.fs'
[IO.File]::WriteAllText($entry,@"
: P5-INPUT-PATH S" $relative/disk.dsk" ;
: P5-SHORT-PATH S" $relative/short.dsk" ;
: P5-SAVE-PATH S" $relative/save.dsk" ;
: P5-DAMAGED-PATH S" $relative/damaged.dsk" ;
: P5-RAW-PATH S" $relative/raw.gsft" ;
INCLUDE tests/player-floppy525.fs
"@)
Push-Location $root
try{$output=(& $Sigma '-m256M' "$relative/entry.fs" 2>&1|Out-String)}finally{Pop-Location}
[IO.File]::WriteAllText((Join-Path $work 'ownership.log'),$output)
$count=[regex]::Match($output,'(?m)^PLAYER-FLOPPY525-CHECKS (\d+)')
if(-not$output.Contains('PLAYER-FLOPPY525-PASS')-or-not$count.Success){throw "Ownership test failed. See $work"}
$script:checks+=[int]$count.Groups[1].Value
Assert-P5 ((Get-P5Hash (Join-Path $work 'save.dsk'))-eq(Get-P5Hash $disk)) 'An unchanged disk was not saved as it was.'
Assert-P5 ((Get-Item (Join-Path $work 'damaged.dsk')).Length-eq0-and(Get-Item (Join-Path $work 'raw.gsft')).Length-gt24) 'A damaged track was saved, or its flux was lost.'
# The names of the raw track files, as the player gives them to the emulator.
$names=@(Get-PlayerRawPathDefinitions 'N35' "$relative/floppy35-raw" 3 160)+@(Get-PlayerRawPathDefinitions 'N525' "$relative/floppy525-raw" 2 35)
$names+=': NAMES 160 0 DO I N35 TYPE CR LOOP 35 0 DO I N525 TYPE CR LOOP 160 [''] N35 CATCH . -1 [''] N525 CATCH . 35 [''] N525 CATCH . CR ;','NAMES BYE'
[IO.File]::WriteAllText((Join-Path $work 'names.fs'),($names-join"`n"))
Push-Location $root
try{$output=(& $Sigma "$relative/names.fs" 2>&1|Out-String)}finally{Pop-Location}
$expected=@(0..159|ForEach-Object{"$relative/floppy35-raw/track-{0:D3}.gsft"-f$_})+@(0..34|ForEach-Object{"$relative/floppy525-raw/track-{0:D2}.gsft"-f$_})
$listed=@($output-split'\r?\n'|Where-Object{$_-match'gsft\s*$'}|ForEach-Object{$_.Trim()})
Assert-P5 (($listed-join'|')-ceq($expected-join'|')) 'The raw track names are wrong.'
Assert-P5 ([regex]::Matches($output,'-4970').Count-eq3) 'A track outside the disk was given a name.'
$player=Join-Path $PSScriptRoot 'run-player.ps1';$store=Join-Path $work 'store'
$common=@{Headless=$true;Sigma=$Sigma;Rom=$Rom;McuRom=$McuRom;Pram=$pram;StateDirectory=$store
 MaxSlices=1;SliceSize=1;WaitMilliseconds=0;TimeoutSeconds=30;RtcSeconds=[uint32]3880865506}
function Invoke-P5([hashtable]$Extra){$a=$common.Clone();foreach($k in $Extra.Keys){$a[$k]=$Extra[$k]};(& $player @a|Out-String)|ConvertFrom-Json}
$romPath=if([IO.Path]::IsPathRooted($Rom)){$Rom}else{Join-Path $root $Rom}
$mcuPath=if([IO.Path]::IsPathRooted($McuRom)){$McuRom}else{Join-Path $root $McuRom}
$session=$null
try{
 # The floppy is the only medium.
 $first=Invoke-P5 @{Floppy525Image=$disk}
 Assert-P5 ($first.success-and$first.persistence.saved-and$first.floppy525.exportSha256-eq(Get-P5Hash $disk)-and$first.floppy525.changedSectors-eq0) 'First run did not save the disk.'
 $identity=Get-PlayerStateIdentity -RomPath $romPath -McuPath $mcuPath -PramPath $pram -Floppy525Path $disk
 $other=Get-PlayerStateIdentity -RomPath $romPath -McuPath $mcuPath -PramPath $pram -Floppy525Path $changed
 Assert-P5 ($other.Key-ne$identity.Key) 'Two different disks share one saved state.'
 $session=Open-PlayerStateSession -StateDirectory $store -Identity $identity
 $a=$session.Current;$manifest=Get-Content -LiteralPath $a.Manifest -Raw|ConvertFrom-Json
 Assert-P5 ($manifest.SchemaVersion-eq3-and$null-eq$manifest.PSObject.Properties['Media']-and$null-eq$a.Media) 'Floppy-only generation has the wrong shape.'
 Reject-P5 {Publish-PlayerState -Session $session -Pram $a.Pram} 'exactly the media'
 Reject-P5 {Publish-PlayerState -Session $session -Pram $a.Pram -Media $hard -Floppy525 $changed} 'exactly the media'
 Reject-P5 {Publish-PlayerState -Session $session -Pram $a.Pram -Floppy525 $short} '143360'
 $b=Publish-PlayerState -Session $session -Pram $a.Pram -Floppy525 $changed
 Close-PlayerStateSession $session;$session=$null
 $second=Invoke-P5 @{Floppy525Image=$disk}
 Assert-P5 ($second.persistence.loadedGeneration-eq$b.Generation-and$second.floppy525.input.Sha256-eq(Get-P5Hash $changed)-and$second.floppy525.exportSha256-eq(Get-P5Hash $changed)) 'The saved disk was not used by the next run.'
 $apart=Invoke-P5 @{Floppy525Image=$disk;NoPersistence=$true}
 Assert-P5 ($apart.floppy525.input.Sha256-eq(Get-P5Hash $disk)-and-not$apart.persistence.saved) 'NoPersistence used the store.'
 # All three media at once.
 $all=Invoke-P5 @{Floppy525Image=$disk;StorageImage=$hard;Floppy35Image=$small}
 Assert-P5 ($all.success-and$all.persistence.saved-and$all.floppy35.exportSha256-eq(Get-P5Hash $small)-and$all.floppy525.exportSha256-eq(Get-P5Hash $disk)) 'Three media did not run and save together.'
 $identity=Get-PlayerStateIdentity -RomPath $romPath -McuPath $mcuPath -PramPath $pram -MediaPath $hard -Floppy35Path $small -Floppy525Path $disk
 $session=Open-PlayerStateSession -StateDirectory $store -Identity $identity;$c=$session.Current
 Assert-P5 ($c.MediaSha256-eq(Get-P5Hash $hard)-and$c.Floppy35Sha256-eq(Get-P5Hash $small)-and$c.Floppy525Sha256-eq(Get-P5Hash $disk)) 'One generation does not hold all three media.'
 # A damaged saved disk stops the start instead of being replaced.
 $bytes=[IO.File]::ReadAllBytes($c.Floppy525);$bytes[0]=$bytes[0]-bxor1;[IO.File]::WriteAllBytes($c.Floppy525,$bytes)
 Close-PlayerStateSession $session;$session=$null
 Reject-P5 {Invoke-P5 @{Floppy525Image=$disk;StorageImage=$hard;Floppy35Image=$small}} 'floppy525 payload'
 Reject-P5 {Invoke-P5 @{Floppy525Image=$prodosOrder;NoPersistence=$true}} 'DOS-order'
 Reject-P5 {Invoke-P5 @{Floppy525Image=$short;NoPersistence=$true}} '143360'
 Reject-P5 {& $player -PrepareOnly -Sigma $Sigma -Rom $Rom -McuRom $McuRom -Floppy525Image $disk} 'Specify Pram'
 Reject-P5 {Get-PlayerStateIdentity -RomPath $romPath -McuPath $mcuPath -PramPath $pram} 'block media'
 Assert-P5 (($before-join',')-ceq(@($originals|ForEach-Object{Get-P5Hash $_})-join',')) 'An original file changed.'
}finally{if($session){Close-PlayerStateSession $session}}
$result=[ordered]@{passed=$true;checks=$script:checks;originalsUnchanged=$true;work=$work;result='PLAYER-FLOPPY525-IMAGE-PASS'}
$result|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'result.json');$result|ConvertTo-Json
