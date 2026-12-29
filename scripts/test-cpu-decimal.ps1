#requires -Version 7.0
# ADC and SBC with an immediate operand against all 40,000 cases of SingleStepTests/65816 (MIT): 8 and 16 bits,
# binary and decimal, with invalid decimal digits. The four files (about 18 MB) are downloaded once into
# build/cpu-vectors/full and are not part of the repository.
[CmdletBinding()]
param([string]$Sigma='sigma')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$work=Join-Path $root 'build/cpu-vectors/full'
[void][IO.Directory]::CreateDirectory($work)
$base='https://raw.githubusercontent.com/SingleStepTests/65816/307c63f5673c8c6b861c52f71ddb89212a227480/v1'
$files=[ordered]@{
 '69.e'='E5CE5587F641BB5D162AE5A009B494E51ED01F4CD8C85EF915E25DEF4E81065A'
 '69.n'='AEED02EA054A91E3A3668620943CABDE6B4F99281C0A4D5E4F092D7D556A3990'
 'e9.e'='8ACD107BAF2ACC923ECC26E934FE7871C717BD599C14C49051586889584C3B03'
 'e9.n'='55EB92ACC42395D54C9E6ECEFA1AA3D7B1E12994A85E6AACE47EB4D41E13D62F'
}
$sigmaPath=(Get-Command $Sigma).Source
$results=@($files.GetEnumerator() | ForEach-Object -ThrottleLimit 4 -Parallel {
 $name=$_.Key;$work=$using:work;$json=Join-Path $work "$name.json"
 if(-not(Test-Path -LiteralPath $json)){Invoke-WebRequest "$using:base/$name.json" -OutFile "$json.part" -TimeoutSec 60;Move-Item -LiteralPath "$json.part" $json}
 $hash=(Get-FileHash -LiteralPath $json).Hash
 if($_.Value -and $hash -ne $_.Value){throw "The vectors differ from the recorded ones: $json ($hash). Remove the file and run again."}
 $code=[Text.StringBuilder]::new()
 [void]$code.AppendLine(@"
INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL
VARIABLE T-CASES VARIABLE T-FAILED VARIABLE T-DECIMAL VARIABLE T-WIDE VARIABLE T-INVALID VARIABLE T-BAD
: T-DIGITS? ( n -- flag ) FALSE SWAP 4 0 DO DUP 15 AND 9 > ROT OR SWAP 4 RSHIFT LOOP DROP ;
: T= ( actual expected -- ) 2DUP <> IF -1 T-BAD ! T-FAILED @ 5 < IF ." MISMATCH case/actual/expected " T-CASES @ . SWAP . . CR ELSE 2DROP THEN ELSE 2DROP THEN ;
: T { a p e pc pbr op low high ra rp rpc | wide at -- }
 pbr 16 LSHIFT TO at
 op at pc OR GS-BUS-POKE low at pc 1+ 65535 AND OR GS-BUS-POKE high at pc 2 + 65535 AND OR GS-BUS-POKE
 e GS-E ! p GS-P ! pc GS-PC ! pbr GS-PBR ! a GS-A ! CPU-NORMALIZE
 e 0= p 32 AND 0= AND TO wide 0 T-BAD ! CPU-STEP
 GS-A @ ra T= GS-P @ rp T= GS-PC @ rpc T=
 1 T-CASES +! T-BAD @ IF 1 T-FAILED +! THEN
 p 8 AND IF 1 T-DECIMAL +! wide IF 1 T-WIDE +! THEN
  wide IF a T-DIGITS? high 8 LSHIFT low OR T-DIGITS? ELSE a 255 AND T-DIGITS? low T-DIGITS? THEN OR IF 1 T-INVALID +! THEN THEN ;
GS-BUS-TEST-RAM CPU-POWER-ON
"@)
 $op=[Convert]::ToInt32($name.Substring(0,2),16)
 foreach($v in ConvertFrom-Json ([IO.File]::ReadAllText($json)) -AsHashtable){
  $i=$v.initial;$f=$v.final;$m=@{};foreach($r in $i.ram){$m[[int]$r[0]]=$r[1]}
  $low=$m[[int](($i.pbr -shl 16) -bor (($i.pc+1) -band 65535))];$high=$m[[int](($i.pbr -shl 16) -bor (($i.pc+2) -band 65535))];if($null -eq $high){$high=0}
  if($null -eq $low){throw "No operand: $($v.name)"}
  [void]$code.AppendLine("$($i.a) $($i.p) $($i.e) $($i.pc) $($i.pbr) $op $low $high $($f.a) $($f.p) $($f.pc) T")
 }
 [void]$code.AppendLine('." CPU-DECIMAL cases/failed/decimal/wide/invalid " T-CASES @ . T-FAILED @ . T-DECIMAL @ . T-WIDE @ . T-INVALID @ . DEPTH . CR BYE')
 $file=Join-Path $work "$name.fs";[IO.File]::WriteAllText($file,$code.ToString())
 $info=[Diagnostics.ProcessStartInfo]::new($using:sigmaPath)
 $info.WorkingDirectory=$using:root;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
 $info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true;$info.ArgumentList.Add($file)
 $p=[Diagnostics.Process]::Start($info)
 try{
  $o=$p.StandardOutput.ReadToEndAsync();$e=$p.StandardError.ReadToEndAsync()
  if(-not $p.WaitForExit(120000)){$p.Kill($true);$p.WaitForExit();throw "CPU decimal test timed out: $name"}
  $m=[regex]::Match($o.Result,'(?m)^CPU-DECIMAL \S+ (\d+) (\d+) (\d+) (\d+) (\d+) 0 ')
  [pscustomobject]@{Name=$name;Hash=$hash;Ok=($m.Success -and $p.ExitCode -eq 0 -and -not $e.Result.Trim() -and $m.Groups[1].Value -eq '10000' -and $m.Groups[2].Value -eq '0')
   Decimal=[int]$m.Groups[3].Value;Wide=[int]$m.Groups[4].Value;Invalid=[int]$m.Groups[5].Value;Text=$o.Result+$e.Result}
 }finally{$p.Dispose()}
})
$bad=@($results|Where-Object {-not $_.Ok})
if($results.Count -ne 4 -or $bad){throw "CPU decimal test failed`n$(($bad|ForEach-Object {$_.Name+' '+$_.Text}) -join "`n")"}
foreach($r in $results|Sort-Object Name){"$($r.Name): 10000 cases, decimal $($r.Decimal), of them 16-bit $($r.Wide), with an invalid digit $($r.Invalid)"}
'CPU-DECIMAL-PASS 40000 cases'
