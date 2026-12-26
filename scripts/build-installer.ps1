#requires -Version 7.0
<#
.SYNOPSIS
Build the Windows installer with Inno Setup 6, from a new release executable.
.DESCRIPTION
Runs build-release.ps1 first, then writes build/release/apple2gs-VERSION-windows-x64-setup.exe with the same
files as the ZIP. Without Sign the name ends in -setup-unsigned.exe, for tests on this computer only.
.PARAMETER Sign
Sign the executable, the installer and the uninstaller. CODESIGN_CERT is the subject of the certificate.
.PARAMETER Zip
Also write the ZIP. Requires Sign.
.PARAMETER Check
Compile the installer definition only. Nothing is built or written.
#>
[CmdletBinding()]
param([switch]$Sign,[switch]$Zip,[switch]$Check,[string]$Sigma='sigma')
$ErrorActionPreference='Stop'
if(-not$IsWindows){throw 'This script builds the Windows installer.'}
if($Check-and($Sign-or$Zip)){throw 'Check writes nothing: use it without -Sign and -Zip.'}
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'release-parts.ps1')
. (Join-Path $PSScriptRoot 'app-source.ps1')
$compiler=(Get-Command 'ISCC.exe' -ErrorAction SilentlyContinue)?.Source
if(-not$compiler){$compiler=@("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe","$env:ProgramFiles\Inno Setup 6\ISCC.exe")|Where-Object {Test-Path -LiteralPath $_}|Select-Object -First 1}
if(-not$compiler){throw 'ISCC.exe was not found. Install Inno Setup 6.'}
$signTool=if($Sign){Get-SignTool}else{$null}
# Check does not build the player: it must not replace a signed executable.
$made=if($Check){[pscustomobject]@{version=(Get-PlayerAppVersion $root);file=$PSCommandPath;package=$null}}
 else{(& (Join-Path $PSScriptRoot 'build-release.ps1') -Sign:$Sign -Zip:$Zip -Sigma $Sigma|Out-String)|ConvertFrom-Json}
$release=Split-Path -Parent $made.file
$work=Join-Path $root ('build/installer-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
try{
 $files=Get-PackageFiles $root (Get-Command $Sigma).Source $made.file
 foreach($name in $files.Keys){
  $target=Join-Path $work "payload/$name";[void][IO.Directory]::CreateDirectory((Split-Path -Parent $target))
  Copy-Item -LiteralPath $files[$name] -Destination $target
 }
 $name="apple2gs-$($made.version)-windows-x64-setup"+$(if($Sign){''}else{'-unsigned'})
 $list=@('/Qp',"/DAppVersion=$($made.version)","/DPayload=$(Join-Path $work 'payload')","/F$name")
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
  $setup=Join-Path $release "$name.exe";[IO.File]::Move($new,$setup,$true)
 }
}finally{Remove-Item -LiteralPath $work -Recurse -Force}
[ordered]@{success=$true;version=$made.version;signed=[bool]$Sign;checkOnly=[bool]$Check;executable=$(if(-not$Check){$made.file});package=$made.package;installer=$setup
 sha256=$(if($setup){(Get-FileHash -LiteralPath $setup).Hash})}|ConvertTo-Json
