#requires -Version 7.0

<#
.SYNOPSIS
既存Sigmaで移動集約・button境界・wire送信とpacket数を検証する。
.DESCRIPTION
ROM・OS・windowを使わず、strict方式と集約方式を独立復号したwire出力で比較する。
入力指紋、stdout/stderr、終了状態をbuild/adb-mouse-coalescing-*へ保存する。
.PARAMETER Sigma
既存Sigma。省略時はPATH上のsigma。
.PARAMETER TimeoutSeconds
試験processの上限秒数。既定120秒。
#>
[CmdletBinding()]
param([string]$Sigma='', [ValidateRange(1,180)][int]$TimeoutSeconds=120)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not$Sigma){$Sigma='sigma'}
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$fixture=Join-Path $root 'tests/adb-mouse-coalescing.fs'
$work=Join-Path $root ('build/adb-mouse-coalescing-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs'|ForEach-Object FullName)+@($exe,$fixture,$PSCommandPath)
$before=@($files|Sort-Object -Unique|ForEach-Object {[ordered]@{Path=$_;Sha256=(Get-FileHash -LiteralPath $_).Hash}})
$before|ConvertTo-Json|Set-Content (Join-Path $work 'input-guards.json')
$info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$exe;$info.WorkingDirectory=$root
$info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.ArgumentList.Add('-m128M');$info.ArgumentList.Add($fixture)
$p=[Diagnostics.Process]::new();$p.StartInfo=$info;$watch=[Diagnostics.Stopwatch]::StartNew()
try {
 [void]$p.Start()
 [ordered]@{pid=$p.Id;executable=$exe;program=$fixture}|ConvertTo-Json|Set-Content (Join-Path $work 'process.json')
 $out=$p.StandardOutput.ReadToEndAsync();$err=$p.StandardError.ReadToEndAsync()
 $timeout=-not$p.WaitForExit($TimeoutSeconds*1000)
 if($timeout){$p.Kill($true);$p.WaitForExit()}
 $stdout=$out.GetAwaiter().GetResult();$stderr=$err.GetAwaiter().GetResult()
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
 [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
 foreach($g in $before){if((Get-FileHash -LiteralPath $g.Path).Hash-ne$g.Sha256){throw "Input changed: $($g.Path)"}}
 if($timeout-or$p.ExitCode-ne0-or$stderr.Trim()-or-not$stdout.Contains('MOUSE-COALESCING-PASS')){throw 'Mouse coalescing test did not pass.'}
 $match=[regex]::Match($stdout,'(?m)^MOUSE-COALESCING-SUMMARY ([^\r\n]+)')
 $v=@($match.Groups[1].Value.Trim()-split'\s+'|ForEach-Object{[long]$_})
 if(-not$match.Success-or$v.Count-ne26-or$v[0]-ne1){throw 'Unexpected coalescing summary schema.'}
 $names=@('peakQueue','packets','firstPressPacket','firstReleasePacket','dxButton0','dyButton0','dxButton1','dyButton1','coalescedInputs','talk0Starts','repliesPrepared','commits')
 $strict=[ordered]@{};$coalesced=[ordered]@{}
 for($i=0;$i-lt12;$i++){$strict[$names[$i]]=$v[$i+2];$coalesced[$names[$i]]=$v[$i+14]}
 $result=[ordered]@{passed=$true;checks=$v[1];schema=1;strict=$strict;coalesced=$coalesced;elapsedSeconds=$watch.Elapsed.TotalSeconds;exitCode=$p.ExitCode;childExited=$p.HasExited;fingerprintsMatch=$true;sigmaSha256=(Get-FileHash $exe).Hash;work=$work}
 $json=$result|ConvertTo-Json -Depth 6;[IO.File]::WriteAllText((Join-Path $work 'result.json'),$json);$json
}catch{
 [ordered]@{passed=$false;error=$_.Exception.Message;work=$work}|ConvertTo-Json|Set-Content (Join-Path $work 'failure.json')
 throw
}finally{if(-not$p.HasExited){$p.Kill($true);$p.WaitForExit()};$p.Dispose()}
