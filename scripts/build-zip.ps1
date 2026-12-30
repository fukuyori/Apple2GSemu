#requires -Version 7.0
<#
.SYNOPSIS
Build the Windows ZIP package from the executable of build-release.ps1.
.DESCRIPTION
Builds no executable: run build-release.ps1 first. Writes dist/apple2gs-VERSION-windows-x64.zip with the
same files as the installer. When the executable is not signed the name ends in -unsigned.zip, for tests only.
.PARAMETER Sign
Sign the executable, if it is not signed yet. CODESIGN_CERT is the subject of the certificate;
CODESIGN_TIMESTAMP_URL is optional.
#>
[CmdletBinding()]
param([switch]$Sign,[string]$Sigma='sigma')
$ErrorActionPreference='Stop'
if(-not$IsWindows){throw 'This script builds the Windows ZIP. Use build-zip.sh on Linux and macOS.'}
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'app-source.ps1')
. (Join-Path $PSScriptRoot 'release-parts.ps1')
$version=Get-PlayerAppVersion $root
$signTool=if($Sign){Get-SignTool}else{$null}
$program=Get-ReleaseProgram $root $version $signTool
$signed=(Get-AuthenticodeSignature -LiteralPath $program).Status-eq'Valid'
$files=Get-PackageFiles $root (Get-Command $Sigma -ErrorAction Stop).Source $program
$dist=Join-Path $root 'dist';[void][IO.Directory]::CreateDirectory($dist)
$package=Join-Path $dist "apple2gs-$version-windows-x64$(if(-not$signed){'-unsigned'}).zip";$part="$package.part"
if(Test-Path -LiteralPath $part){Remove-Item -LiteralPath $part}
$archive=[IO.Compression.ZipFile]::Open($part,'Create')
try{foreach($name in $files.Keys){[void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,$files[$name],$name)}}finally{$archive.Dispose()}
[IO.File]::Move($part,$package,$true)
[ordered]@{success=$true;version=$version;signed=$signed;package=$package;files=@($files.Keys)
 sha256=(Get-FileHash -LiteralPath $package).Hash}|ConvertTo-Json
