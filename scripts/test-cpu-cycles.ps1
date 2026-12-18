#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma='sigma',[ValidateRange(1,100)][int]$SamplesPerFile=20,[switch]$AllowMismatch,
 [string[]]$Files=@('69.n.json','e9.n.json','b2.e.json','b2.n.json','22.e.json','fc.e.json',
 'bd.n.json','9d.n.json','b5.e.json','b3.n.json','06.e.json','48.n.json','68.n.json',
 '20.e.json','40.n.json','d4.e.json','62.n.json','06.n.json','04.n.json','14.n.json'))
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$work=Join-Path $root 'build/cpu-cycles'
[void][IO.Directory]::CreateDirectory($work)
$revision='307c63f5673c8c6b861c52f71ddb89212a227480'
$base="https://raw.githubusercontent.com/SingleStepTests/65816/$revision"
function Get-CycleSources {
 @(Get-ChildItem (Join-Path $root 'src') -File -Recurse -Filter '*.fs' | Sort-Object FullName | ForEach-Object {
  [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash $_.FullName).Hash}
 })
}
$sourcesBefore=@(Get-CycleSources)
$binaryBefore=(Get-FileHash (Get-Command $Sigma).Source).Hash
$traceInfo=[Diagnostics.ProcessStartInfo]::new()
$traceInfo.FileName=(Get-Command $Sigma).Source;$traceInfo.WorkingDirectory=$root
$traceInfo.UseShellExecute=$false;$traceInfo.CreateNoWindow=$true
$traceInfo.RedirectStandardOutput=$true;$traceInfo.RedirectStandardError=$true
$traceInfo.ArgumentList.Add('tests/cpu/cycle-vectors/trace.fs')
$traceProcess=[Diagnostics.Process]::new();$traceProcess.StartInfo=$traceInfo
try {
 [void]$traceProcess.Start()
 $traceOutTask=$traceProcess.StandardOutput.ReadToEndAsync();$traceErrTask=$traceProcess.StandardError.ReadToEndAsync()
 if(-not $traceProcess.WaitForExit(10000)){$traceProcess.Kill($true);$traceProcess.WaitForExit();throw 'Trace tests timed out'}
 $traceOutput=$traceOutTask.GetAwaiter().GetResult();$traceError=$traceErrTask.GetAwaiter().GetResult()
 if($traceProcess.ExitCode -ne 0 -or $traceError.Trim() -or -not $traceOutput.Contains('BUS-TRACE-PASS')){
  throw "Trace diagnostic tests failed: $traceOutput $traceError"
 }
} finally {$traceProcess.Dispose()}
foreach($name in @('README.md','LICENCE')) {
 Invoke-WebRequest "$base/$name" -OutFile (Join-Path $work $name)
}
if((Get-Content (Join-Path $work 'LICENCE') -Raw) -notmatch 'The MIT License'){throw 'Unrecognized external license'}
$cacheManifestPath=Join-Path $root 'build/cpu-external/manifest.json'
$cacheManifest=if(Test-Path -LiteralPath $cacheManifestPath){
 Get-Content $cacheManifestPath -Raw | ConvertFrom-Json
}else{[pscustomobject]@{revision=$revision;files=@()}}
if($cacheManifest.revision -ne $revision){throw 'External cache revision mismatch'}
$code=[Text.StringBuilder]::new()
[void]$code.AppendLine('INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL')
[void]$code.AppendLine('INCLUDE tests/cpu/cycle-vectors/compare.fs')
[void]$code.AppendLine('GS-BUS-TEST-RAM CPU-POWER-ON')
$manifest=@();$caseMap=@();$cases=0
foreach($file in $Files){
 if($file -notmatch '^[0-9a-f]{2}\.[en]\.json$'){throw "Invalid vector name: $file"}
 $entry=$cacheManifest.files | Where-Object file -EQ $file
 if($entry){
  $path=Join-Path $root "build/cpu-external/$file"
  $hash=(Get-FileHash $path).Hash
  if($hash -ne $entry.sha256){throw "Cache fingerprint mismatch: $file"}
 } else {
  $path=Join-Path $work $file
  if(-not (Test-Path -LiteralPath $path)){Invoke-WebRequest "$base/v1/$file" -OutFile $path}
  $hash=(Get-FileHash $path).Hash
  $hashPath="$path.sha256"
  if(Test-Path -LiteralPath $hashPath){
   if((Get-Content $hashPath -Raw).Trim() -ne $hash){throw "Cached vector changed: $file"}
  }else{[IO.File]::WriteAllText($hashPath,$hash)}
 }
 $selected=@((Get-Content $path -Raw | ConvertFrom-Json) | Select-Object -First $SamplesPerFile)
 foreach($v in $selected){
  $cases++
  [void]$code.AppendLine("$cases CV-CASE ! 0 CV-CASE-FAIL ! 0 CV-ACT-N ! 0 GS-BUS-TRACE-XT ! 0 GS-WAIT ! 0 GS-STOP ! 0 GS-IRQ ! 0 GS-NMI ! 0 GS-ABORT !")
  foreach($reg in @('a','x','y','s','d','dbr','pbr','pc','p','e')){[void]$code.AppendLine("$($v.initial.$reg) GS-$($reg.ToUpperInvariant()) !")}
  [void]$code.AppendLine('CPU-NORMALIZE')
  foreach($pair in $v.initial.ram){[void]$code.AppendLine("$($pair[1]) $($pair[0]) GS-BUS-POKE")}
  $valid=0
  for($cycle=0;$cycle -lt $v.cycles.Count;$cycle++){
   $c=$v.cycles[$cycle];$signals=[string]$c[2]
   if($signals.Substring(0,3) -eq '---'){continue}
   if($valid -ge 64){throw "Vector exceeds the bounded trace capacity: $file case $cases"}
   if($null -eq $c[1]){throw "Valid cycle without data: $file case $cases cycle $cycle"}
   $write=if($signals[3] -eq 'w'){-1}else{0}
   $data=@($c[0],$c[1],$write,($cycle+1),($cycle+1))
   for($field=0;$field -lt 5;$field++){[void]$code.AppendLine("$($data[$field]) CV-EXP $($valid*5+$field) CELLS + !")}
   $valid++
  }
  $caseMap += [ordered]@{case=$cases;file=$file;name=$v.name;cycles=$v.cycles.Count;validTransfers=$valid}
  [void]$code.AppendLine("$valid CV-EXP-N ! GS-TIME-RESET ' CV-TRACE GS-BUS-TRACE-XT ! CPU-STEP 0 GS-BUS-TRACE-XT !")
  $field=0
  foreach($reg in @('a','x','y','s','d','dbr','pbr','pc','p','e')){[void]$code.AppendLine("GS-$($reg.ToUpperInvariant()) @ $($v.final.$reg) $field CV=");$field++}
  foreach($pair in $v.final.ram){[void]$code.AppendLine("$($pair[0]) GS-BUS-PEEK $($pair[1]) 20 CV=")}
  [void]$code.AppendLine("GS-CYCLES @ $($v.cycles.Count) 11 CV= CV-COMPARE CV-CASE-DONE")
 }
 $manifest += [ordered]@{file=$file;cases=$selected.Count;sha256=$hash}
}
[void]$code.AppendLine('CV-CASES-FAILED @ . CV-MISMATCHES @ . ." CPU-CYCLE-RESULT" CR BYE')
$forth=Join-Path $work 'vectors.fs'
[IO.File]::WriteAllText($forth,$code.ToString())
$programBefore=(Get-FileHash $forth).Hash
$info=[Diagnostics.ProcessStartInfo]::new()
$info.FileName=(Get-Command $Sigma).Source;$info.WorkingDirectory=$root
$info.UseShellExecute=$false;$info.CreateNoWindow=$true
$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true;$info.ArgumentList.Add($forth)
$p=[Diagnostics.Process]::new();$p.StartInfo=$info
try{
 [void]$p.Start();$outTask=$p.StandardOutput.ReadToEndAsync();$errTask=$p.StandardError.ReadToEndAsync()
 if(-not $p.WaitForExit(60000)){$p.Kill($true);$p.WaitForExit();throw 'Cycle comparison timed out'}
 $stdout=$outTask.GetAwaiter().GetResult();$stderr=$errTask.GetAwaiter().GetResult()
 $sourcesAfter=@(Get-CycleSources)
 if(($sourcesBefore|ConvertTo-Json -Depth 4 -Compress)-ne($sourcesAfter|ConvertTo-Json -Depth 4 -Compress) -or
    $binaryBefore-ne(Get-FileHash $info.FileName).Hash -or $programBefore-ne(Get-FileHash $forth).Hash){
  throw 'CPU source, binary or generated vectors changed during verification.'
 }
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
 [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
 $m=[regex]::Match($stdout,'(?m)^(\d+) (\d+) CPU-CYCLE-RESULT')
 $report=[ordered]@{revision=$revision;cases=$cases;files=$manifest;sigmaSha256=(Get-FileHash $info.FileName).Hash
  time=[DateTimeOffset]::Now.ToString('o')
  sourceHashes=$sourcesBefore;sourceHashesAfter=$sourcesAfter;sourceHashesMatch=$true
  programSha256=$programBefore
  traceTests=$traceOutput.Trim()
  caseMap=$caseMap
  exitCode=$p.ExitCode;failedCases=if($m.Success){[int]$m.Groups[1].Value}else{-1}
  mismatches=if($m.Success){[int]$m.Groups[2].Value}else{-1}}
 $report | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $work 'report.json')
 if($p.ExitCode -ne 0 -or $stderr.Trim() -or -not $m.Success){throw "Cycle harness failed: $stdout $stderr"}
 [ordered]@{revision=$revision;cases=$cases;traceTests=$traceOutput.Trim()
  failedCases=$report.failedCases;mismatches=$report.mismatches
  report=(Join-Path $work 'report.json')} | ConvertTo-Json
 if($report.failedCases -gt 0 -and -not $AllowMismatch){throw "Cycle mismatches found; see $work/stdout.log"}
}finally{$p.Dispose()}
