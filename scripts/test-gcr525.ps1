#requires -Version 7.0
<#
.SYNOPSIS
Check 5.25-inch 16-sector track cells and 140K DOS-order images.
.DESCRIPTION
Generated data by default. -Image also checks a real image: it is copied first and never written.
#>
[CmdletBinding()]
param([string]$Sigma='', [string]$Image='', [ValidateRange(1,300)][int]$TimeoutSeconds=180)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not$Sigma){$Sigma='sigma'}
$Sigma=(Get-Command $Sigma -ErrorAction Stop).Source
$work=Join-Path $root ('build/gcr525-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$relative=[IO.Path]::GetRelativePath($root,$work).Replace('\','/')
$inputPath=Join-Path $work 'input.dsk'
$bytes=[byte[]]::new(143360)
if($Image){
 $Image=(Resolve-Path -LiteralPath $Image).Path
 $bytes=[IO.File]::ReadAllBytes($Image)
}else{for($i=0;$i-lt$bytes.Length;$i++){$bytes[$i]=($i+[Math]::Floor($i/256)*7)-band255}}
[IO.File]::WriteAllBytes($inputPath,$bytes)
[IO.File]::WriteAllBytes((Join-Path $work 'short.dsk'),[byte[]]::new(143359))
foreach($name in 'same.dsk','changed.dsk'){[IO.File]::WriteAllBytes((Join-Path $work $name),[byte[]]::new(0))}
$entry=Join-Path $work 'entry.fs'
[IO.File]::WriteAllText($entry,@"
: G5-INPUT-PATH S" $relative/input.dsk" ;
: G5-SHORT-PATH S" $relative/short.dsk" ;
: G5-SAME-PATH S" $relative/same.dsk" ;
: G5-CHANGED-PATH S" $relative/changed.dsk" ;
VARIABLE G5-RAMP $(if($Image){'FALSE'}else{'TRUE'}) G5-RAMP !
INCLUDE tests/gcr525.fs
"@)
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/gcr525.fs'),$PSCommandPath,$Sigma,$inputPath
if($Image){$files+=Get-Item -LiteralPath $Image}
function Get-Gcr525Hashes {
 @($files|Sort-Object FullName|ForEach-Object {
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
 })
}
$before=@(Get-Gcr525Hashes)
$before|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs.json')
$info=[Diagnostics.ProcessStartInfo]::new()
$info.FileName=$Sigma;$info.WorkingDirectory=$root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.ArgumentList.Add('-m128M');$info.ArgumentList.Add("$relative/entry.fs")
$p=[Diagnostics.Process]::new();$p.StartInfo=$info
$started=$false;$out=$null;$err=$null;$watch=[Diagnostics.Stopwatch]::StartNew()
try {
 [void]$p.Start();$started=$true
 [ordered]@{pid=$p.Id;executable=$Sigma;arguments=@('-m128M',"$relative/entry.fs")}|
  ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'process.json')
 $out=$p.StandardOutput.ReadToEndAsync();$err=$p.StandardError.ReadToEndAsync()
 if(-not$p.WaitForExit($TimeoutSeconds*1000)){$p.Kill($true);$p.WaitForExit();throw 'GCR525 test timed out.'}
 $stdout=$out.GetAwaiter().GetResult();$stderr=$err.GetAwaiter().GetResult()
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
 [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
 $after=@(Get-Gcr525Hashes)
 $after|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'inputs-after.json')
 if(($before|ConvertTo-Json -Compress)-ne($after|ConvertTo-Json -Compress)){throw 'GCR525 inputs changed.'}
 $count=[regex]::Match($stdout,'(?m)^GCR525-CHECKS (\d+)\s*$')
 if($p.ExitCode-ne0-or$stderr.Trim()-or-not$count.Success-or-not$stdout.Contains('GCR525-PASS')-or$stdout.Contains('GCR525-ERROR')){
  throw "GCR525 failed (exit=$($p.ExitCode)); see $work"
 }
 $changed=[IO.File]::ReadAllBytes((Join-Path $work 'changed.dsk'))
 if((Get-FileHash -LiteralPath (Join-Path $work 'same.dsk')).Hash-ne(Get-FileHash -LiteralPath $inputPath).Hash){throw 'The image changed on its way through the tracks.'}
 if($changed.Length-ne143360-or@($changed[139264..143359]|Where-Object{$_-ne90}).Count-or
  [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([byte[]]$changed[0..139263]))-ne[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([byte[]]$bytes[0..139263]))){throw 'The saved change is wrong.'}
 $result=[ordered]@{passed=$true;image=$Image;imageSha256=(Get-FileHash -LiteralPath $inputPath).Hash;fingerprintsMatch=$true;checks=[long]$count.Groups[1].Value
  childExited=$p.HasExited;elapsedSeconds=$watch.Elapsed.TotalSeconds
  sigmaSha256=(Get-FileHash -LiteralPath $Sigma).Hash;work=$work;output=$stdout.Trim()}
 $json=$result|ConvertTo-Json
 [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json)
 $json
} catch {
 if($started-and-not$p.HasExited){$p.Kill($true);$p.WaitForExit()}
 if($out){[IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$out.GetAwaiter().GetResult())}
 if($err){[IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$err.GetAwaiter().GetResult())}
 [ordered]@{passed=$false;error=$_.Exception.Message;work=$work}|ConvertTo-Json|
  Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
} finally {
 if($started-and-not$p.HasExited){$p.Kill($true);$p.WaitForExit()}
 $watch.Stop();$p.Dispose()
}
