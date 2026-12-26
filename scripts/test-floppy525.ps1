#requires -Version 7.0
<#
.SYNOPSIS
Check the 5.25-inch drive through the IWM soft switches, alone and beside a 3.5-inch drive.
.DESCRIPTION
Generated data by default. -Image also checks a real image: it is copied first and never written.
#>
[CmdletBinding()]
param([string]$Sigma='', [string]$Image='', [ValidateRange(1,300)][int]$TimeoutSeconds=180)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not$Sigma){$Sigma='sigma'}
$Sigma=(Get-Command $Sigma -ErrorAction Stop).Source
$work=Join-Path $root ('build/floppy525-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$relative=[IO.Path]::GetRelativePath($root,$work).Replace('\','/')
$inputPath=Join-Path $work 'input.dsk'
$bytes=[byte[]]::new(143360)
if($Image){
 $Image=(Resolve-Path -LiteralPath $Image).Path
 $bytes=[IO.File]::ReadAllBytes($Image)
}else{for($i=0;$i-lt$bytes.Length;$i++){$bytes[$i]=($i+[Math]::Floor($i/256)*7)-band255}}
[IO.File]::WriteAllBytes($inputPath,$bytes)
foreach($name in 'output.dsk','damaged.dsk','raw.gsft'){[IO.File]::WriteAllBytes((Join-Path $work $name),[byte[]]::new(0))}
$big=[byte[]]::new(64+819200)
[Text.Encoding]::ASCII.GetBytes('2IMGTST1').CopyTo($big,0)
[BitConverter]::GetBytes([uint16]64).CopyTo($big,8);[BitConverter]::GetBytes([uint16]1).CopyTo($big,10)
[BitConverter]::GetBytes([uint32]1).CopyTo($big,12);[BitConverter]::GetBytes([uint32]1600).CopyTo($big,20)
[BitConverter]::GetBytes([uint32]64).CopyTo($big,24);[BitConverter]::GetBytes([uint32]819200).CopyTo($big,28)
$data=[byte[]]::new(819200);[Random]::new(3893).NextBytes($data);$data.CopyTo($big,64)
[IO.File]::WriteAllBytes((Join-Path $work 'synthetic.2mg'),$big)
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/floppy525.fs'),$PSCommandPath,$Sigma,$inputPath
if($Image){$files+=Get-Item -LiteralPath $Image}
function Get-Floppy525Hashes {
 @($files|Sort-Object FullName|ForEach-Object {
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
 })|ConvertTo-Json
}
$before=Get-Floppy525Hashes
[IO.File]::WriteAllText((Join-Path $work 'inputs.json'),$before)
$watch=[Diagnostics.Stopwatch]::StartNew();$jobs=@();$checks=0
try {
 # Part 0: reading, writing and saving. Part 1: beside a 3.5-inch drive. 2-4: whole intervals against single steps.
 foreach($part in 0..4){
  $entry=Join-Path $work "part$part.fs"
  [IO.File]::WriteAllText($entry,@"
: A5-INPUT-PATH S" $relative/input.dsk" ;
: A5-OUTPUT-PATH S" $relative/output.dsk" ;
: A5-DAMAGED-PATH S" $relative/damaged.dsk" ;
: A5-RAW-PATH S" $relative/raw.gsft" ;
: A5-35-PATH S" $relative/synthetic.2mg" ;
: A5-PART $part ;
INCLUDE tests/floppy525.fs
"@)
  $info=[Diagnostics.ProcessStartInfo]::new()
  $info.FileName=$Sigma;$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
  $info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
  $info.ArgumentList.Add('-m256M');$info.ArgumentList.Add("$relative/part$part.fs")
  $p=[Diagnostics.Process]::Start($info)
  $jobs+=[pscustomobject]@{part=$part;process=$p;out=$p.StandardOutput.ReadToEndAsync();err=$p.StandardError.ReadToEndAsync();seconds=0.0}
 }
 foreach($job in $jobs){
  $left=[Math]::Max(1,$TimeoutSeconds*1000-[int]$watch.ElapsedMilliseconds)
  if(-not$job.process.WaitForExit($left)){throw "FLOPPY525 part $($job.part) timed out. See $work"}
  $job.seconds=($job.process.ExitTime-$job.process.StartTime).TotalSeconds
  $stdout=$job.out.GetAwaiter().GetResult();$stderr=$job.err.GetAwaiter().GetResult()
  [IO.File]::WriteAllText((Join-Path $work "part$($job.part).stdout.log"),$stdout)
  [IO.File]::WriteAllText((Join-Path $work "part$($job.part).stderr.log"),$stderr)
  $count=[regex]::Match($stdout,'(?m)^FLOPPY525-CHECKS (\d+)\s*$')
  if($job.process.ExitCode-ne0-or$stderr.Trim()-or-not$count.Success-or-not$stdout.Contains('FLOPPY525-PASS')){
   $line=[regex]::Match($stdout,'(?m)^(F525 case.*|.*ERROR.*)$').Value.Trim()
   throw "FLOPPY525 part $($job.part) failed (exit=$($job.process.ExitCode)). $line See $work"
  }
  $checks+=[long]$count.Groups[1].Value
 }
 if((Get-Floppy525Hashes)-ne$before){throw 'FLOPPY525 inputs changed.'}
 # Track 17, sector 5 on the disk is position 5 of the DOS order: 35 mod 15.
 $want=[byte[]]$bytes.Clone();for($i=0;$i-lt256;$i++){$want[(17*16+5)*256+$i]=(($i*7)-bxor90)-band255}
 [IO.File]::WriteAllBytes((Join-Path $work 'expected.dsk'),$want)
 if((Get-FileHash -LiteralPath (Join-Path $work 'output.dsk')).Hash-ne(Get-FileHash -LiteralPath (Join-Path $work 'expected.dsk')).Hash){throw 'The saved image is wrong.'}
 if((Get-Item (Join-Path $work 'damaged.dsk')).Length){throw 'A damaged track was saved.'}
 $result=[ordered]@{passed=$true;image=$Image;imageSha256=(Get-FileHash -LiteralPath $inputPath).Hash;fingerprintsMatch=$true
  checks=$checks;elapsedSeconds=$watch.Elapsed.TotalSeconds;partSeconds=@($jobs.seconds)
  sigmaSha256=(Get-FileHash -LiteralPath $Sigma).Hash;work=$work}
 $json=$result|ConvertTo-Json
 [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json)
 $json
} catch {
 [ordered]@{passed=$false;error=$_.Exception.Message;work=$work}|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
} finally {
 foreach($job in $jobs){if(-not$job.process.HasExited){$job.process.Kill($true);$job.process.WaitForExit()};$job.process.Dispose()}
 $watch.Stop()
}
