#requires -Version 7.0
<#
.SYNOPSIS
Build the standalone player as one executable, for use on this computer.
.DESCRIPTION
Writes build/app/apple2gs.exe with the version from the VERSION file. It holds no ROM and no disk.
The executable is not signed and this is not a package for others.
An executable that is in use is not replaced.
On Windows the SDL3.dll of Sigma is put beside it: without that file no gamepad is found.
.PARAMETER Output
Another name for the executable, inside the repository.
#>
[CmdletBinding()]
param([string]$Output='',[string]$Sigma='sigma')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'app-source.ps1')
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
if(-not$Output){$Output=if($IsWindows){'build/app/apple2gs.exe'}else{'build/app/apple2gs'}}
$target=[IO.Path]::GetFullPath($(if([IO.Path]::IsPathRooted($Output)){$Output}else{Join-Path $root $Output}))
$relativeTarget=[IO.Path]::GetRelativePath($root,$target)
if([IO.Path]::IsPathRooted($relativeTarget)-or$relativeTarget.StartsWith('..')){throw 'Output must be inside the repository.'}
$relative='build/app-build-'+[guid]::NewGuid().ToString('N')
$work=Join-Path $root $relative
[void][IO.Directory]::CreateDirectory($work)
try{
 $head=New-PlayerAppSource $root $relative
 [IO.File]::WriteAllText((Join-Path $work 'build.fs'),"$head`n' GS-APP-MAIN APP-ENTRY!`nSAVESYS $relative/new.exe`nBYE`n")
 $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$exe;$info.WorkingDirectory=$root;$info.UseShellExecute=$false
 $info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 # The executable starts with the memory size it was saved with.
 $info.ArgumentList.Add('-m256M');$info.ArgumentList.Add("$relative/build.fs")
 $process=[Diagnostics.Process]::new();$process.StartInfo=$info
 try{
  [void]$process.Start();$out=$process.StandardOutput.ReadToEndAsync();$err=$process.StandardError.ReadToEndAsync()
  if(-not$process.WaitForExit(60000)){$process.Kill($true);$process.WaitForExit();throw 'Building the player timed out.'}
  $new=Join-Path $work 'new.exe'
  if($process.ExitCode-ne0-or-not(Test-Path -LiteralPath $new)){throw "Building the player failed.`n$($out.GetAwaiter().GetResult())$($err.GetAwaiter().GetResult())"}
 }finally{$process.Dispose()}
 if(-not$IsWindows){& chmod +x $new}
 [void][IO.Directory]::CreateDirectory((Split-Path -Parent $target))
 [IO.File]::Move($new,$target,$true)
 # The executable looks for it in its own folder. A copy that is the same may be in use, so it is left alone.
 $sdl=Join-Path (Split-Path -Parent $exe) 'SDL3.dll';$beside=Join-Path (Split-Path -Parent $target) 'SDL3.dll'
 if($IsWindows-and(Test-Path -LiteralPath $sdl)-and-not((Test-Path -LiteralPath $beside)-and(Get-FileHash -LiteralPath $sdl).Hash-eq(Get-FileHash -LiteralPath $beside).Hash)){
  Copy-Item -LiteralPath $sdl -Destination $beside -Force
 }
 [ordered]@{success=$true;version=(Get-PlayerAppVersion $root);file=$target;bytes=(Get-Item -LiteralPath $target).Length;sha256=(Get-FileHash -LiteralPath $target).Hash}|ConvertTo-Json
}finally{Remove-Item -LiteralPath $work -Recurse -Force}
