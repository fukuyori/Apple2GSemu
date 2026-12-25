#requires -Version 7.0
<#
.SYNOPSIS
800KBの高速読取りとトラック組立てを、1段ずつ進める従来処理と照合する。
.DESCRIPTION
合成2IMGだけを使う。全160トラックと、IWMの16モードの乱数操作を5つの子processに分けて同時に実行する。
#>
[CmdletBinding()]
param([string]$Sigma='',[ValidateRange(1,600)][int]$TimeoutSeconds=180)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not$Sigma){$Sigma='sigma'}
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$work=Join-Path $root ('build/floppy35-read-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$bytes=[byte[]]::new(64+819200)
[Text.Encoding]::ASCII.GetBytes('2IMGTST1').CopyTo($bytes,0)
[BitConverter]::GetBytes([uint16]64).CopyTo($bytes,8)
[BitConverter]::GetBytes([uint16]1).CopyTo($bytes,10)
[BitConverter]::GetBytes([uint32]1).CopyTo($bytes,12)
[BitConverter]::GetBytes([uint32]1600).CopyTo($bytes,20)
[BitConverter]::GetBytes([uint32]64).CopyTo($bytes,24)
[BitConverter]::GetBytes([uint32]819200).CopyTo($bytes,28)
$random=[Random]::new(3847);$data=[byte[]]::new(819200);$random.NextBytes($data);$data.CopyTo($bytes,64)
$media=Join-Path $work 'synthetic.2mg';[IO.File]::WriteAllBytes($media,$bytes)
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/floppy35-read.fs'),$PSCommandPath,$exe,$media
function Get-ReadHashes {
 @($files|Sort-Object FullName|ForEach-Object{
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}})|ConvertTo-Json
}
$before=Get-ReadHashes
[IO.File]::WriteAllText((Join-Path $work 'inputs-before.json'),$before)
$watch=[Diagnostics.Stopwatch]::StartNew();$jobs=@()
try {
 foreach($part in 0..4){
  $entry=Join-Path $work "part$part.fs"
  [IO.File]::WriteAllText($entry,": FR-MEDIA-PATH S`" $($media.Replace('\','/'))`" ;`n: FR-PART $part ;`nINCLUDE tests/floppy35-read.fs`n")
  $info=[Diagnostics.ProcessStartInfo]::new()
  $info.FileName=$exe;$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
  $info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
  $info.ArgumentList.Add('-m256M');$info.ArgumentList.Add($entry)
  $p=[Diagnostics.Process]::Start($info)
  $jobs+=[pscustomobject]@{part=$part;process=$p;out=$p.StandardOutput.ReadToEndAsync();err=$p.StandardError.ReadToEndAsync()}
 }
 $checks=0
 foreach($job in $jobs){
  $left=[Math]::Max(1,$TimeoutSeconds*1000-[int]$watch.ElapsedMilliseconds)
  if(-not$job.process.WaitForExit($left)){throw "800K read test part $($job.part) timed out. See $work"}
  $stdout=$job.out.GetAwaiter().GetResult();$stderr=$job.err.GetAwaiter().GetResult()
  [IO.File]::WriteAllText((Join-Path $work "part$($job.part).stdout.log"),$stdout)
  [IO.File]::WriteAllText((Join-Path $work "part$($job.part).stderr.log"),$stderr)
  $match=[regex]::Match($stdout,'(?m)^F35-READ-CHECKS (\d+)\s*$')
  if($job.process.ExitCode-ne0-or$stderr.Trim()-or-not$match.Success-or-not$stdout.Contains('F35-READ-PASS')){
   throw "800K read test part $($job.part) failed (exit=$($job.process.ExitCode)). See $work"
  }
  $checks+=[long]$match.Groups[1].Value
 }
 $after=Get-ReadHashes
 [IO.File]::WriteAllText((Join-Path $work 'inputs-after.json'),$after)
 if($before-cne$after){throw '800K read test inputs changed.'}
 $json=[ordered]@{passed=$true;fingerprintsMatch=$true;checks=$checks;parts=$jobs.Count
  elapsedSeconds=$watch.Elapsed.TotalSeconds;sigma=$exe;sigmaSha256=(Get-FileHash -LiteralPath $exe).Hash;work=$work}|ConvertTo-Json
 [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json);$json
} catch {
 [ordered]@{passed=$false;error=$_.Exception.Message;work=$work}|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
} finally {
 foreach($job in $jobs){if(-not$job.process.HasExited){$job.process.Kill($true);$job.process.WaitForExit()};$job.process.Dispose()}
}
