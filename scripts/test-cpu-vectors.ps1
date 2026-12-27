#requires -Version 7.0
# Every opcode in both modes against SingleStepTests/65816 (MIT): the first cases of all 512 files.
# The samples are downloaded once into build/cpu-vectors (about 14 MB) and are not part of the repository.
[CmdletBinding()]
param([string]$Sigma='sigma',[ValidateRange(1,16)][int]$Jobs=6)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$work=Join-Path $root 'build/cpu-vectors'
$data=Join-Path $work 'data'
[void][IO.Directory]::CreateDirectory($data)
$revision='307c63f5673c8c6b861c52f71ddb89212a227480'
$expectedSha256='26916392284D4EE160EC60FF6CE1CE27DAD08DC05FA9A3B4F4752B5B355C8C3F'
$base="https://raw.githubusercontent.com/SingleStepTests/65816/$revision/v1"
$names=@(foreach($op in 0..255){foreach($mode in 'e','n'){'{0:x2}.{1}' -f $op,$mode}})
# One case per line. MVN and MVP run up to 65536 bytes a case, so a larger part of their files is read.
$names | Where-Object {-not(Test-Path -LiteralPath (Join-Path $data "$_.txt"))} | ForEach-Object -ThrottleLimit 12 -Parallel {
 $move=$_ -match '^[45]4';$size=if($move){1MB}else{64KB}
 $r=Invoke-WebRequest "$using:base/$_.json" -Headers @{Range="bytes=0-$($size-1)";'Accept-Encoding'='identity'} -TimeoutSec 60
 $text=if($r.Content -is [byte[]]){[Text.Encoding]::UTF8.GetString($r.Content)}else{[string]$r.Content}
 $lines=@($text.Split("`n"));$lines=@($lines[0..($lines.Count-2)] | Select-Object -First 20 | ForEach-Object {$_.Trim().TrimStart('[').TrimEnd(',')})
 if(-not $move -and $lines.Count -ne 20){throw "Too few cases: $_"}
 $path=Join-Path $using:data "$_.txt"
 [IO.File]::WriteAllText("$path.part",($lines -join "`n"));Move-Item -LiteralPath "$path.part" $path
}
$sha=[Security.Cryptography.IncrementalHash]::CreateHash('SHA256')
foreach($n in $names){$sha.AppendData([IO.File]::ReadAllBytes((Join-Path $data "$n.txt")))}
$actual=[Convert]::ToHexString($sha.GetHashAndReset())
if($actual -ne $expectedSha256){throw "The vector samples differ from the recorded ones ($actual). Remove $data and run again."}
$sigmaPath=(Get-Command $Sigma).Source
$results=@(0..($Jobs-1) | ForEach-Object -ThrottleLimit $Jobs -Parallel {
 $job=$_;$names=$using:names;$data=$using:data;$work=$using:work;$case=$job*100000
 $code=[Text.StringBuilder]::new()
 [void]$code.AppendLine("INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL`nINCLUDE tests/cpu/cycle-vectors/all.fs`nGS-BUS-TEST-RAM CPU-POWER-ON")
 for($i=$job;$i -lt $names.Count;$i+=$using:Jobs){
  $name=$names[$i];$op=$name.Substring(0,2)
  foreach($line in [IO.File]::ReadAllLines((Join-Path $data "$name.txt"))){
   $v=ConvertFrom-Json $line -AsHashtable;$cycles=$v.cycles;$count=$cycles.Count;$steps=1
   if($op -in '44','54'){if($count % 7){continue};$steps=$count/7} # a case cut off inside a byte has no whole step
   # Stated differences. WDM: this core reads the reserved second byte, the vectors call that cycle invalid.
   # WAI and STP: the vectors add one cycle of the stopped state to the three of the instruction.
   if($op -in 'cb','db'){$count=3}
   $case++;[void]$code.AppendLine("$case AV-START \ $($v.name)")
   $regs={param($s)"$($s.a) $($s.x) $($s.y) $($s.s) $($s.d) $($s.dbr) $($s.pbr) $($s.pc) $($s.p) $($s.e)"}
   [void]$code.AppendLine((& $regs $v.initial)+' AV-REGS')
   foreach($m in $v.initial.ram){[void]$code.AppendLine("$($m[1]) $($m[0]) GS-BUS-POKE")}
   if($op -eq '42'){[void]$code.AppendLine("$($cycles[1][0]) DUP GS-BUS-PEEK 0 2 $($cycles[0][0]) $($cycles[0][1]) 0 1 E+ E+")}
   else{for($c=0;$c -lt $cycles.Count;$c++){$x=$cycles[$c];$pins=[string]$x[2]
    if($pins.StartsWith('---')){continue}
    if($null -eq $x[1]){throw "A valid cycle without data: $($v.name)"}
    [void]$code.AppendLine("$($x[0]) $($x[1]) $(if($pins[3] -eq 'w'){-1}else{0}) $($c+1) E+")}}
   [void]$code.AppendLine(": AV-RUN$case $count $steps AV-GO ; AV-RUN$case")
   [void]$code.AppendLine((& $regs $v.final)+' AV-FINAL')
   foreach($m in $v.final.ram){[void]$code.AppendLine("$($m[1]) $($m[0]) M=")}
   [void]$code.AppendLine('AV-END')
  }
 }
 [void]$code.AppendLine('AV-REPORT BYE')
 $file=Join-Path $work "vectors$job.fs";[IO.File]::WriteAllText($file,$code.ToString())
 $info=[Diagnostics.ProcessStartInfo]::new($using:sigmaPath)
 $info.WorkingDirectory=$using:root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
 $info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true;$info.ArgumentList.Add($file)
 $p=[Diagnostics.Process]::Start($info)
 try{
  $o=$p.StandardOutput.ReadToEndAsync();$e=$p.StandardError.ReadToEndAsync()
  if(-not $p.WaitForExit(150000)){$p.Kill($true);$p.WaitForExit();throw "Vector job $job timed out"}
  $out=$o.Result;[IO.File]::WriteAllText((Join-Path $work "result$job.log"),$out+$e.Result)
  $m=[regex]::Match($out,'(?m)^CPU-VECTORS \S+ (\d+) (\d+) (\d+) (\d+)')
  [pscustomobject]@{Job=$job;Exit=$p.ExitCode;Ok=($m.Success -and $p.ExitCode -eq 0 -and -not $e.Result.Trim())
   Cases=[int]$m.Groups[1].Value;Transfers=[int]$m.Groups[2].Value;Failed=[int]$m.Groups[3].Value
   Text=(($out -split "`n" | Where-Object {$_ -match 'VECTOR-MISMATCH|ERROR'} | Select-Object -First 5) -join "`n")}
 }finally{$p.Dispose()}
})
$cases=($results|Measure-Object Cases -Sum).Sum;$transfers=($results|Measure-Object Transfers -Sum).Sum;$failed=($results|Measure-Object Failed -Sum).Sum
$bad=@($results|Where-Object {-not $_.Ok -or $_.Failed})
if($results.Count -ne $Jobs -or $bad -or $cases -ne 10240){throw "CPU vectors failed: $cases cases, $failed failed`n$(($bad|ForEach-Object Text) -join "`n")"}
"CPU-VECTORS-PASS $cases cases, $transfers transfers, 512 files"
