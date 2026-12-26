#requires -Version 7.0
# Shared by test-app.ps1 and test-app-save.ps1; run-time variables: $root, $relative, $work. Defines functions,
# writes the parts of the standalone player as one file, and sets $head, the start of a program that uses them.
$script:checks=0
function Assert-That([bool]$Condition,[string]$Message){$script:checks++;if(-not$Condition){throw "Failed: $Message"}}
function Start-Program([string]$Program,[string[]]$Arguments,[hashtable]$Environment=@{}){
 $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$Program;$info.WorkingDirectory=$root
 $info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 $info.RedirectStandardInput=$true;$info.StandardOutputEncoding=[Text.Encoding]::UTF8
 foreach($argument in $Arguments){$info.ArgumentList.Add($argument)}
 $process=[Diagnostics.Process]::new();$process.StartInfo=$info
 foreach($name in $Environment.Keys){$info.Environment[$name]=$Environment[$name]}
 [void]$process.Start();$process.StandardInput.Close()
 [pscustomobject]@{Process=$process;Out=$process.StandardOutput.ReadToEndAsync();Err=$process.StandardError.ReadToEndAsync()}
}
function Wait-Program($Started,[int]$Milliseconds=30000){
 try{
  if(-not$Started.Process.WaitForExit($Milliseconds)){$Started.Process.Kill($true);$Started.Process.WaitForExit();throw 'Player program timed out.'}
  [pscustomobject]@{Exit=$Started.Process.ExitCode;Text=($Started.Out.GetAwaiter().GetResult()+$Started.Err.GetAwaiter().GetResult())-replace"`r",''}
 }finally{$Started.Process.Dispose()}
}
# One file for the parts: Sigma accepts at most 64 source files.
$parts=@('floppy-track','gcr35','floppy35-drive','floppy35-media','floppy35','player-floppy35',
 'gcr525','floppy525-media','floppy525-drive','floppy525','player-floppy525','app-cli','app-files','app-save','app')
$version=[IO.File]::ReadAllText((Join-Path $root 'VERSION')).Trim()
[IO.File]::WriteAllText((Join-Path $work 'parts.fs'),(@(": GS-APP-VERSION S`" $version`" ;")+
 @($parts|ForEach-Object {[IO.File]::ReadAllText((Join-Path $root "src/$_.fs"))}))-join"`n")
$head=@"
INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL
INCLUDE src/mcu.fs
INCLUDE src/player.fs
INCLUDE src/player-native.fs
INCLUDE $relative/parts.fs
"@
function New-File([string]$Name,[byte[]]$Bytes){$path=Join-Path $work $Name;[IO.File]::WriteAllBytes($path,$Bytes);$path}
function New-Image([int]$Blocks){
 $bytes=[byte[]]::new(64+$Blocks*512);[Text.Encoding]::ASCII.GetBytes('2IMGTEST').CopyTo($bytes,0)
 $bytes[8]=64;$bytes[10]=1;$bytes[12]=1;[BitConverter]::GetBytes([uint32]$Blocks).CopyTo($bytes,20)
 [BitConverter]::GetBytes([uint32]64).CopyTo($bytes,24);[BitConverter]::GetBytes([uint32]($Blocks*512)).CopyTo($bytes,28);,$bytes
}
function Get-Hash([string]$Path){(Get-FileHash -LiteralPath $Path).Hash}
