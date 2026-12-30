#requires -Version 7.0
<#
.SYNOPSIS
Build the Windows release executable, with the version in its file properties.
.DESCRIPTION
Writes build/release/apple2gs.exe. The version comes from the VERSION file. The installed Sigma is only
read: the file properties go into a private copy of it, and that copy saves the player. The executable holds
no ROM and no disk. One that is in use is not replaced.
The SDL3.dll of Sigma is put beside it: without that file no gamepad is found.
This script only builds. build-zip.ps1 and build-installer.ps1 sign the executable and make the packages.
#>
[CmdletBinding()]
param([string]$Sigma='sigma')
$ErrorActionPreference='Stop'
if(-not$IsWindows){throw 'This script builds the Windows release.'}
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'app-source.ps1')
$version=Get-PlayerAppVersion $root
$source=(Get-Command $Sigma -ErrorAction Stop).Source
$release=Join-Path $root 'build/release'
$program=Join-Path $release 'apple2gs.exe'

# A copy without its signature: the copy is changed, so the signature would be wrong.
function Copy-Unsigned([string]$From,[string]$To) {
 $bytes=[IO.File]::ReadAllBytes($From);$header=[BitConverter]::ToInt32($bytes,60)
 if([BitConverter]::ToUInt32($bytes,$header)-ne0x4550-or[BitConverter]::ToUInt16($bytes,$header+24)-ne0x20b){throw 'Sigma is not a 64-bit Windows program.'}
 $entry=$header+24+112+4*8;$at=[BitConverter]::ToUInt32($bytes,$entry);$size=[BitConverter]::ToUInt32($bytes,$entry+4)
 if($at){
  if($at+$size-ne$bytes.Length){throw 'The signature is not at the end of Sigma.'}
  [Array]::Clear($bytes,$entry,8);[Array]::Clear($bytes,$header+24+64,4);$bytes=$bytes[0..($at-1)]
 }
 [IO.File]::WriteAllBytes($To,$bytes)
}
# The version resource: nested blocks of length, value length, type, name, value, each on 4 bytes.
function New-VersionBlock([string]$Name,[byte[]]$Value,[int]$ValueLength,[int]$Type,[object[]]$Children=@()) {
 $stream=[IO.MemoryStream]::new();$writer=[IO.BinaryWriter]::new($stream)
 $align={while($stream.Length%4){$writer.Write([byte]0)}}
 $writer.Write([uint16]0);$writer.Write([uint16]$ValueLength);$writer.Write([uint16]$Type)
 $writer.Write([Text.Encoding]::Unicode.GetBytes("$Name`0"));& $align
 if($Value){$writer.Write($Value)}
 foreach($child in $Children){& $align;$writer.Write([byte[]]$child)}
 $bytes=$stream.ToArray();[BitConverter]::GetBytes([uint16]$bytes.Length).CopyTo($bytes,0);,$bytes
}
function New-VersionResource([hashtable]$Text) {
 $n=@($version.Split('.')|ForEach-Object {[uint32]$_});$high=[uint32]($n[0]*65536+$n[1]);$low=[uint32]($n[2]*65536)
 $fixed=[byte[]]@(foreach($value in [uint32[]](0xFEEF04BDL,0x10000,$high,$low,$high,$low,0x3F,0,0x40004,1,0,0,0)){[BitConverter]::GetBytes($value)})
 $strings=@(foreach($key in $Text.Keys|Sort-Object){,(New-VersionBlock $key ([Text.Encoding]::Unicode.GetBytes("$($Text[$key])`0")) ($Text[$key].Length+1) 1)})
 $table=New-VersionBlock '041104B0' $null 0 1 $strings
 $translation=New-VersionBlock 'Translation' ([byte[]](0x11,4,0xB0,4)) 4 0
 New-VersionBlock 'VS_VERSION_INFO' $fixed 52 0 @((New-VersionBlock 'StringFileInfo' $null 0 1 @(,$table)),(New-VersionBlock 'VarFileInfo' $null 0 1 @(,$translation)))
}
if(-not('PlayerResource' -as [type])){Add-Type @'
using System; using System.ComponentModel; using System.Runtime.InteropServices;
public static class PlayerResource {
 [DllImport("kernel32",CharSet=CharSet.Unicode,SetLastError=true)] static extern IntPtr BeginUpdateResource(string file,bool delete);
 [DllImport("kernel32",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool UpdateResource(IntPtr h,IntPtr type,IntPtr name,ushort language,byte[] data,uint size);
 [DllImport("kernel32",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool EndUpdateResource(IntPtr h,bool discard);
 public static void SetVersion(string file,byte[] data) {
  IntPtr h=BeginUpdateResource(file,false); if(h==IntPtr.Zero) throw new Win32Exception();
  bool ok=UpdateResource(h,(IntPtr)16,(IntPtr)1,0x411,data,(uint)data.Length); int error=Marshal.GetLastWin32Error();
  if(!EndUpdateResource(h,!ok)||!ok) throw new Win32Exception(ok?Marshal.GetLastWin32Error():error);
 }
}
'@}

$relative='build/release-'+[guid]::NewGuid().ToString('N')
$work=Join-Path $root $relative
[void][IO.Directory]::CreateDirectory($work)
try{
 $private=Join-Path $work 'sigma.exe'
 Copy-Unsigned $source $private
 [PlayerResource]::SetVersion($private,(New-VersionResource @{ProductName='Apple IIgs Emulator';FileDescription='Apple IIgs Emulator'
  ProductVersion=$version;FileVersion=$version;OriginalFilename='apple2gs.exe';InternalName='apple2gs'}))
 $new=Join-Path $work 'apple2gs.exe'
 $head=New-PlayerAppSource $root $relative
 [IO.File]::WriteAllText((Join-Path $work 'build.fs'),"$head`n' GS-APP-MAIN APP-ENTRY!`nSAVESYS $relative/apple2gs.exe`nBYE`n")
 $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$private;$info.WorkingDirectory=$root;$info.UseShellExecute=$false
 $info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 # The executable starts with the memory size it was saved with.
 $info.ArgumentList.Add('-m256M');$info.ArgumentList.Add("$relative/build.fs")
 $process=[Diagnostics.Process]::new();$process.StartInfo=$info
 try{
  [void]$process.Start();$out=$process.StandardOutput.ReadToEndAsync();$err=$process.StandardError.ReadToEndAsync()
  if(-not$process.WaitForExit(60000)){$process.Kill($true);$process.WaitForExit();throw 'Building the player timed out.'}
  if($process.ExitCode-ne0-or-not(Test-Path -LiteralPath $new)){throw "Building the player failed.`n$($out.GetAwaiter().GetResult())$($err.GetAwaiter().GetResult())"}
 }finally{$process.Dispose()}
 # The finished file must still start, and must say the same version in both places.
 $shown=(& $new '-V'|Out-String).Trim()
 if($LASTEXITCODE-or-not$shown.EndsWith(" $version")){throw "The executable does not start or shows another version: $shown"}
 $information=(Get-Item -LiteralPath $new).VersionInfo
 if($information.FileVersion-ne$version-or$information.ProductVersion-ne$version){throw "The file properties show another version: $($information.FileVersion)"}
 [void][IO.Directory]::CreateDirectory($release)
 [IO.File]::Move($new,$program,$true)
 # A copy that is the same may be in use, so it is left alone.
 $sdl=Join-Path (Split-Path -Parent $source) 'SDL3.dll';$beside=Join-Path $release 'SDL3.dll'
 if((Test-Path -LiteralPath $sdl)-and-not((Test-Path -LiteralPath $beside)-and(Get-FileHash -LiteralPath $sdl).Hash-eq(Get-FileHash -LiteralPath $beside).Hash)){
  Copy-Item -LiteralPath $sdl -Destination $beside -Force
 }
}finally{Remove-Item -LiteralPath $work -Recurse -Force}

[ordered]@{success=$true;version=$version;file=$program;bytes=(Get-Item -LiteralPath $program).Length
 sha256=(Get-FileHash -LiteralPath $program).Hash}|ConvertTo-Json
