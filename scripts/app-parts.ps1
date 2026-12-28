#requires -Version 7.0
# Shared by test-app.ps1 and test-app-save.ps1; run-time variables: $root, $relative, $work. Defines functions,
# writes the parts of the standalone player as one file, and sets $head, the start of a program that uses them.
$script:checks=0
$script:startedPrograms=[Collections.Generic.List[object]]::new()
function Assert-That([bool]$Condition,[string]$Message){
 $script:checks++;if($Condition){return}
 # Without this a failure would wait for the other runs, which hold the same output.
 foreach($process in $script:startedPrograms){try{if(-not$process.HasExited){$process.Kill($true)}}catch{}}
 throw "Failed: $Message"
}
function Start-Program([string]$Program,[string[]]$Arguments,[hashtable]$Environment=@{}){
 $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$Program;$info.WorkingDirectory=$root
 $info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 $info.RedirectStandardInput=$true;$info.StandardOutputEncoding=[Text.Encoding]::UTF8
 foreach($argument in $Arguments){$info.ArgumentList.Add($argument)}
 $process=[Diagnostics.Process]::new();$process.StartInfo=$info
 $info.Environment['LOCALAPPDATA']=Join-Path $work 'local' # never the settings of the user
 foreach($name in $Environment.Keys){$info.Environment[$name]=$Environment[$name]}
 [void]$process.Start();$process.StandardInput.Close();$script:startedPrograms.Add($process)
 [pscustomobject]@{Process=$process;Out=$process.StandardOutput.ReadToEndAsync();Err=$process.StandardError.ReadToEndAsync()}
}
function Wait-Program($Started,[int]$Milliseconds=30000){
 try{
  if(-not$Started.Process.WaitForExit($Milliseconds)){$Started.Process.Kill($true);$Started.Process.WaitForExit();throw 'Player program timed out.'}
  [pscustomobject]@{Exit=$Started.Process.ExitCode;Text=($Started.Out.GetAwaiter().GetResult()+$Started.Err.GetAwaiter().GetResult())-replace"`r",''}
 }finally{$Started.Process.Dispose()}
}
. (Join-Path $PSScriptRoot 'app-source.ps1')
$head=New-PlayerAppSource $root $relative
function New-File([string]$Name,[byte[]]$Bytes){$path=Join-Path $work $Name;[IO.File]::WriteAllBytes($path,$Bytes);$path}
function New-Image([int]$Blocks){
 $bytes=[byte[]]::new(64+$Blocks*512);[Text.Encoding]::ASCII.GetBytes('2IMGTEST').CopyTo($bytes,0)
 $bytes[8]=64;$bytes[10]=1;$bytes[12]=1;[BitConverter]::GetBytes([uint32]$Blocks).CopyTo($bytes,20)
 [BitConverter]::GetBytes([uint32]64).CopyTo($bytes,24);[BitConverter]::GetBytes([uint32]($Blocks*512)).CopyTo($bytes,28);,$bytes
}
function Get-Hash([string]$Path){(Get-FileHash -LiteralPath $Path).Hash}
