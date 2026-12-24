#requires -Version 7.0
<#
.SYNOPSIS
合成800KB媒体でplayerの3.5インチ所有・保存・raw退避・終了を検査する。
.DESCRIPTION
ROM・OS・windowは使わず、既存Sigmaを有限実行する。原本指紋、空の新規予約先、
全入力指紋、専用子process終了、失敗時のログを保存する。
#>
[CmdletBinding()]
param([string]$Sigma='', [ValidateRange(1,180)][int]$TimeoutSeconds=90)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not$Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$work=Join-Path $root ('build/player-floppy35-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
function Write-PlayerFloppy35New([string]$Path,[byte[]]$Bytes) {
 $stream=[IO.File]::Open($Path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
 try {if($Bytes.Length){$stream.Write($Bytes,0,$Bytes.Length)};$stream.Flush($true)}finally{$stream.Dispose()}
}
if(-not[BitConverter]::IsLittleEndian){throw 'Synthetic fixture generator requires little-endian host.'}
$image=[byte[]]::new(819264)
[Text.Encoding]::ASCII.GetBytes('2IMGRoku').CopyTo($image,0)
$image[8]=64;$image[10]=1
[BitConverter]::GetBytes([uint32]1).CopyTo($image,12)
[BitConverter]::GetBytes([uint32]1600).CopyTo($image,20)
[BitConverter]::GetBytes([uint32]64).CopyTo($image,24)
[BitConverter]::GetBytes([uint32]819200).CopyTo($image,28)
for($i=0;$i-lt819200;$i++){$image[64+$i]=($i*13+3)-band255}
$inputPath=Join-Path $work 'input.2mg'
Write-PlayerFloppy35New $inputPath $image
$inputHash=(Get-FileHash -LiteralPath $inputPath).Hash
$save1=Join-Path $work 'normal.2mg';$save2=Join-Path $work 'close-error.2mg'
$failurePath=Join-Path $work 'invalid.2mg'
foreach($path in @($save1,$save2,$failurePath)){Write-PlayerFloppy35New $path ([byte[]]::new(0))}
$rawPaths=[Collections.Generic.List[object]]::new()
for($set=0;$set-lt2;$set++){
 $paths=[string[]]::new(160)
 for($index=0;$index-lt160;$index++){
  $paths[$index]=Join-Path $work ('raw-'+$set+'-'+$index.ToString('D3')+'.gsft')
  Write-PlayerFloppy35New $paths[$index] ([byte[]]::new(0))
 }
 $rawPaths.Add($paths)
}
$lines=[Collections.Generic.List[string]]::new()
foreach($entry in @(@('INPUT',$inputPath),@('SAVE1',$save1),@('SAVE2',$save2),@('FAILURE',$failurePath))){
 $lines.Add(': PFT-'+$entry[0]+'-PATH S" '+$entry[1].Replace('\','/')+'" ;')
}
$lines.Add('VARIABLE PFT-RAW-SET')
$lines.Add('CREATE PFT-RAW-XTS 320 CELLS ALLOT')
for($set=0;$set-lt2;$set++){
 for($index=0;$index-lt160;$index++){
  $slot=$set*160+$index
  $word='PFT-RAW-'+$slot.ToString('D3')
  $lines.Add(': '+$word+' S" '+$rawPaths[$set][$index].Replace('\','/')+'" ;')
  $lines.Add("' "+$word+' PFT-RAW-XTS '+$slot.ToString()+' CELLS + !')
 }
}
$lines.Add(': PFT-RAW-PATH { index | bank -- address length }')
$lines.Add('index 0< index 160 >= OR IF -4972 THROW THEN')
$lines.Add('PFT-RAW-SET @ TO bank bank 0< bank 1 > OR IF -4972 THROW THEN')
$lines.Add('PFT-RAW-XTS bank 160 * index + CELLS + @ EXECUTE ;')
$lines.Add('INCLUDE tests/player-floppy35.fs')
$program=Join-Path $work 'run.fs'
[IO.File]::WriteAllText($program,($lines-join[Environment]::NewLine))
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/player-floppy35.fs'),$PSCommandPath,$exe,$program,$inputPath
function Get-PlayerFloppy35Hashes {
 @($files|Sort-Object FullName|ForEach-Object{
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
 })
}
$before=@(Get-PlayerFloppy35Hashes)
$before|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs-before.json')
$info=[Diagnostics.ProcessStartInfo]::new()
$info.FileName=$exe;$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.ArgumentList.Add('-m128M');$info.ArgumentList.Add($program)
$p=[Diagnostics.Process]::new();$p.StartInfo=$info
$watch=[Diagnostics.Stopwatch]::StartNew()
$stdoutTask=$null;$stderrTask=$null;$started=$false
try {
 [void]$p.Start();$started=$true
 [ordered]@{pid=$p.Id;executable=$exe;arguments=@('-m128M',$program)}|
  ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'process.json')
 $stdoutTask=$p.StandardOutput.ReadToEndAsync();$stderrTask=$p.StandardError.ReadToEndAsync()
 if(-not$p.WaitForExit($TimeoutSeconds*1000)){
  $p.Kill($true);$p.WaitForExit();throw 'Player floppy35 test timed out.'
 }
 $stdout=$stdoutTask.GetAwaiter().GetResult();$stderr=$stderrTask.GetAwaiter().GetResult()
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
 [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
 $after=@(Get-PlayerFloppy35Hashes)
 $after|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs-after.json')
 if(($before|ConvertTo-Json -Compress)-ne($after|ConvertTo-Json -Compress)){throw 'Player floppy35 inputs changed.'}
 $checks=[regex]::Match($stdout,'(?m)^PLAYER-FLOPPY35-CHECKS (\d+)\s*$')
 if($p.ExitCode-ne0-or$stderr.Trim()-or-not$checks.Success-or-not$stdout.Contains('PLAYER-FLOPPY35-PASS')){
  throw "Player floppy35 test failed (exit=$($p.ExitCode)). See $work"
 }
 foreach($saved in @($save1,$save2)){
  if((Get-FileHash -LiteralPath $saved).Hash-ne$inputHash){throw 'Normal or close-error private export differs from the generated original.'}
 }
 if((Get-Item -LiteralPath $failurePath).Length-ne0){throw 'Invalid GCR data reached the block export.'}
 foreach($raw in @($rawPaths[0][159],$rawPaths[1][0],$rawPaths[1][159])){
  $bytes=[IO.File]::ReadAllBytes($raw)
  if($bytes.Length-ne24-or[Text.Encoding]::ASCII.GetString($bytes,0,7)-cne'GSFT1LE'-or
     [BitConverter]::ToInt64($bytes,16)-ne0){throw 'Blank dirty track raw recovery file is invalid.'}
 }
 if((Get-FileHash -LiteralPath $inputPath).Hash-ne$inputHash){throw 'Generated original image changed.'}
 $result=[ordered]@{passed=$true;fingerprintsMatch=$true;checks=[long]$checks.Groups[1].Value
  originalImageUnchanged=$true;privateExportsMatchOriginal=$true;invalidBlockExportEmpty=$true
  rawRecoveryFiles=3;childExited=$p.HasExited;exitCode=$p.ExitCode;elapsedSeconds=$watch.Elapsed.TotalSeconds
  sigma=$exe;sigmaSha256=(Get-FileHash -LiteralPath $exe).Hash;work=$work;output=$stdout.Trim()}
 $json=$result|ConvertTo-Json
 [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json)
 $json
} catch {
 if($started-and-not$p.HasExited){$p.Kill($true);$p.WaitForExit()}
 if($stdoutTask){[IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdoutTask.GetAwaiter().GetResult())}
 if($stderrTask){[IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderrTask.GetAwaiter().GetResult())}
 [ordered]@{passed=$false;error=$_.Exception.Message;work=$work}|ConvertTo-Json|
  Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
} finally {
 if($started-and-not$p.HasExited){$p.Kill($true);$p.WaitForExit()}
 $watch.Stop();$p.Dispose()
}
