#requires -Version 7.0

<#
.SYNOPSIS
既存Sigmaでマウス配送方式とnative終了時の復元をwindowなしで検証する。
.DESCRIPTION
ROM・媒体・windowを使わず、strict/集約の切替と終了・開始拒否時の状態を検査する。
入力指紋、stdout/stderr、専用process終了をbuild/player-mouse-policy-*へ保存する。
.PARAMETER Sigma
既存のSigma実行ファイル。省略時はPATH上のsigma。
.PARAMETER TimeoutSeconds
試験processの有限期限。既定120秒。
#>
[CmdletBinding()]
param([string]$Sigma='', [ValidateRange(1,180)][int]$TimeoutSeconds=120)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not$Sigma){$Sigma='sigma'};$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$fixture=Join-Path $root 'tests/player-mouse-policy.fs'
$work=Join-Path $root ('build/player-mouse-policy-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs'|ForEach-Object FullName)+@($exe,$fixture,$PSCommandPath)
$before=@($files|ForEach-Object {[pscustomobject]@{Path=$_;Sha256=(Get-FileHash -LiteralPath $_).Hash}})
$info=[Diagnostics.ProcessStartInfo]::new()
$info.FileName=$exe;$info.WorkingDirectory=$root;$info.UseShellExecute=$false
$info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.ArgumentList.Add('-m128M');$info.ArgumentList.Add($fixture)
$p=[Diagnostics.Process]::new();$p.StartInfo=$info
$watch=[Diagnostics.Stopwatch]::StartNew()
try {
 [void]$p.Start()
 [pscustomobject]@{Pid=$p.Id;Executable=$exe;Program=$fixture}|ConvertTo-Json|Set-Content "$work/process.json"
 $out=$p.StandardOutput.ReadToEndAsync();$err=$p.StandardError.ReadToEndAsync()
 $timeout=-not$p.WaitForExit($TimeoutSeconds*1000)
 if($timeout){$p.Kill($true);$p.WaitForExit()}
 $stdout=$out.GetAwaiter().GetResult();$stderr=$err.GetAwaiter().GetResult()
 [IO.File]::WriteAllText("$work/stdout.log",$stdout)
 [IO.File]::WriteAllText("$work/stderr.log",$stderr)
 foreach($g in $before){if((Get-FileHash -LiteralPath $g.Path).Hash-ne$g.Sha256){throw "Input changed: $($g.Path)"}}
 $ok=-not$timeout-and$p.ExitCode-eq0-and-not$stderr.Trim()-and$stdout.Contains('PLAYER-MOUSE-POLICY-PASS')
 $result=[pscustomobject]@{Passed=$ok;TimedOut=$timeout;ElapsedSeconds=$watch.Elapsed.TotalSeconds;ChildExited=$p.HasExited;ExitCode=$p.ExitCode;FingerprintsMatch=$true;Inputs=$before;Work=$work;Output=$stdout;Stderr=$stderr}
 $result|ConvertTo-Json -Depth 8|Set-Content "$work/result.json"
 $result|ConvertTo-Json -Depth 8
 if(-not$ok){throw 'Player mouse policy test failed; logs preserved'}
}finally{if(-not$p.HasExited){$p.Kill($true);$p.WaitForExit()};$p.Dispose()}
