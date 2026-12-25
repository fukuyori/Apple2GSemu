#requires -Version 7.0
<#
.SYNOPSIS
先へまとめて進めるMCU処理を、1命令ずつの従来処理と照合する。
.DESCRIPTION
乱数で作ったMCUプログラムとGLU accessだけを使う。65C816から見える値を各時点で、MCUの全状態を区切りごとに、4つの子processで同時に比べる。
#>
[CmdletBinding()]
param([string]$Sigma='',[ValidateRange(1,100000)][int]$Cases=600,[ValidateRange(1,600)][int]$TimeoutSeconds=180)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not$Sigma){$Sigma='sigma'}
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$work=Join-Path $root ('build/mcu-fast-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/mcu-fast.fs'),$PSCommandPath,$exe
function Get-InputHashes {
 @($files|Sort-Object FullName|ForEach-Object{
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}})|ConvertTo-Json
}
$before=Get-InputHashes
[IO.File]::WriteAllText((Join-Path $work 'inputs-before.json'),$before)
$watch=[Diagnostics.Stopwatch]::StartNew();$jobs=@()
try {
 # 乱数のプログラムを続けて実行できるように、例外の箇所だけを置き換えた私有の写しを使う。
 function Edit-McuCopy([string]$name,[object[]]$edits){
  $text=[IO.File]::ReadAllText((Join-Path $root ('src/'+$name))).Replace("`r`n","`n")
  foreach($edit in $edits){
   if($text.Split([string[]]@($edit[0]),[StringSplitOptions]::None).Count-ne2){throw "Unexpected source text in ${name}: $($edit[0])"}
   $text=$text.Replace($edit[0],$edit[1])
  }
  $copy=Join-Path $work $name;[void][IO.Directory]::CreateDirectory((Split-Path -Parent $copy));[IO.File]::WriteAllText($copy,$text)
 }
 $copyRoot=[IO.Path]::GetRelativePath($root,$work).Replace('\','/')
 Edit-McuCopy 'mcu/cpu.fs' @(@('IF DROP GS-MCU-ILLEGAL THROW THEN','IF THEN'),@("ENDOF`n  GS-MCU-ILLEGAL THROW`n ENDCASE ;","ENDOF`n ENDCASE ;"))
 Edit-McuCopy 'mcu/machine.fs' @(@('8 = AND IF GS-MCU-DEVICE-UNSUPPORTED THROW THEN','8 = AND IF 1 GS-MCU-RESET-ASSERTIONS +! THEN'),
  @("- + C@ EXIT THEN`n GS-MCU-DEVICE-UNSUPPORTED THROW ;","- + C@ EXIT THEN`n address 90 XOR 255 AND ;"),
  @('GS-MCU-DEVICE-IRQS EXIT THEN GS-MCU-DEVICE-UNSUPPORTED THROW ;','GS-MCU-DEVICE-IRQS EXIT THEN ;'))
 Edit-McuCopy 'mcu.fs' @(@('INCLUDE src/mcu/cpu.fs',"INCLUDE $copyRoot/mcu/cpu.fs"),@('INCLUDE src/mcu/machine.fs',"INCLUDE $copyRoot/mcu/machine.fs"))
 $program=[IO.File]::ReadAllText((Join-Path $root 'tests/mcu-fast.fs')).Replace('INCLUDE src/mcu.fs',"INCLUDE $copyRoot/mcu.fs")
 foreach($part in 1..4){
  $entry=Join-Path $work "part$part.fs"
  [IO.File]::WriteAllText($entry,": MF-SEED $part ;`n: MF-CASES $Cases ;`n"+$program)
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
  if(-not$job.process.WaitForExit($left)){throw "MCU fast test part $($job.part) timed out. See $work"}
  $stdout=$job.out.GetAwaiter().GetResult();$stderr=$job.err.GetAwaiter().GetResult()
  [IO.File]::WriteAllText((Join-Path $work "part$($job.part).stdout.log"),$stdout)
  [IO.File]::WriteAllText((Join-Path $work "part$($job.part).stderr.log"),$stderr)
  $match=[regex]::Match($stdout,'(?m)^MCU-FAST-CHECKS (\d+)\s*$')
  if($job.process.ExitCode-ne0-or$stderr.Trim()-or-not$match.Success-or-not$stdout.Contains('MCU-FAST-PASS')){
   throw "MCU fast test part $($job.part) failed (exit=$($job.process.ExitCode)). See $work"
  }
  $checks+=[long]$match.Groups[1].Value
 }
 $after=Get-InputHashes
 [IO.File]::WriteAllText((Join-Path $work 'inputs-after.json'),$after)
 if($before-cne$after){throw 'MCU fast test inputs changed.'}
 $json=[ordered]@{passed=$true;fingerprintsMatch=$true;checks=$checks;parts=$jobs.Count
  elapsedSeconds=$watch.Elapsed.TotalSeconds;sigma=$exe;sigmaSha256=(Get-FileHash -LiteralPath $exe).Hash;work=$work}|ConvertTo-Json
 [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json);$json
} catch {
 [ordered]@{passed=$false;error=$_.Exception.Message;work=$work}|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $work 'failure.json')
 throw
} finally {
 foreach($job in $jobs){if(-not$job.process.HasExited){$job.process.Kill($true);$job.process.WaitForExit()};$job.process.Dispose()}
}
