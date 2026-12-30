#requires -Version 7.0
<#
.SYNOPSIS
Build the Windows installer with Inno Setup 6, from the executable of build-release.ps1.
.DESCRIPTION
Builds no executable: run build-release.ps1 first. Writes dist/apple2gs-VERSION-windows-x64-setup.exe
with the same files as the ZIP. Without Sign the name ends in -setup-unsigned.exe, for tests on this computer only.
.PARAMETER Sign
Sign the executable, if it is not signed yet, the installer and the uninstaller. CODESIGN_CERT is the subject of the certificate.
.PARAMETER Check
Compile the installer definition only. Nothing is built or written.
#>
[CmdletBinding()]
param([switch]$Sign,[switch]$Check,[string]$Sigma='sigma')
$ErrorActionPreference='Stop'
if(-not$IsWindows){throw 'This script builds the Windows installer.'}
if($Check-and$Sign){throw 'Check writes nothing: use it without -Sign.'}
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'release-parts.ps1')
. (Join-Path $PSScriptRoot 'app-source.ps1')
$compiler=(Get-Command 'ISCC.exe' -ErrorAction SilentlyContinue)?.Source
if(-not$compiler){$compiler=@("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe","$env:ProgramFiles\Inno Setup 6\ISCC.exe")|Where-Object {Test-Path -LiteralPath $_}|Select-Object -First 1}
if(-not$compiler){throw 'ISCC.exe was not found. Install Inno Setup 6.'}
$signTool=if($Sign){Get-SignTool}else{$null}
$version=Get-PlayerAppVersion $root
# Check needs no executable: any file stands for it.
$program=if($Check){$PSCommandPath}else{Get-ReleaseProgram $root $version $signTool}
$work=Join-Path $root ('build/installer-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
try{
 $files=Get-PackageFiles $root (Get-Command $Sigma).Source $program
 foreach($name in $files.Keys){
  $target=Join-Path $work "payload/$name";[void][IO.Directory]::CreateDirectory((Split-Path -Parent $target))
  Copy-Item -LiteralPath $files[$name] -Destination $target
 }
 $name="apple2gs-$version-windows-x64-setup"+$(if($Sign){''}else{'-unsigned'})
 $list=@('/Qp',"/DAppVersion=$version","/DPayload=$(Join-Path $work 'payload')","/F$name")
 $list+=if($Check){'/O-'}else{"/O$work"}
 if($Sign){
  # $q is the quote of Inno Setup; $f is the file to sign.
  $list+='/Splayer=$q{0}$q sign /n $q{1}$q /fd SHA256 /tr {2} /td SHA256 $f'-f$signTool,$env:CODESIGN_CERT,(Get-SignTimestamp)
  $list+='/DEnableSigning'
 }
 & $compiler @list (Join-Path $root 'installer/apple2gs.iss')|Out-Host
 if($LASTEXITCODE){throw "Inno Setup failed with exit code $LASTEXITCODE."}
 $setup=$null
 if(-not$Check){
  $new=Join-Path $work "$name.exe";if($Sign){Assert-Signature $new}
  $dist=Join-Path $root 'dist';[void][IO.Directory]::CreateDirectory($dist)
  $setup=Join-Path $dist "$name.exe";[IO.File]::Move($new,$setup,$true)
 }
}finally{Remove-Item -LiteralPath $work -Recurse -Force}
[ordered]@{success=$true;version=$version;signed=[bool]$Sign;checkOnly=[bool]$Check;executable=$(if(-not$Check){$program});installer=$setup
 sha256=$(if($setup){(Get-FileHash -LiteralPath $setup).Hash})}|ConvertTo-Json
