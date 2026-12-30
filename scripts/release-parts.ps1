#requires -Version 7.0
# Shared by build-zip.ps1 and build-installer.ps1: the files of a package, and signing. Defines functions only.

# Name in the package, and file. The executable holds the Sigma runtime, so its notices go along.
# SDL3.dll is the unchanged file that comes with Sigma; the executable reads gamepads with it, from its own folder.
function Get-PackageFiles([string]$Root,[string]$SigmaProgram,[string]$Program) {
 $files=[ordered]@{'apple2gs.exe'=$Program;'README.txt'=(Join-Path $Root 'packaging/README.txt');'LICENSE.txt'=(Join-Path $Root 'LICENSE')}
 foreach($file in Get-ChildItem (Join-Path $Root 'licenses') -File|Sort-Object Name){$files["licenses/$($file.Name)"]=$file.FullName}
 $sigmaFolder=Split-Path -Parent $SigmaProgram
 $files['SDL3.dll']=Join-Path $sigmaFolder 'SDL3.dll';$files['licenses/SDL3-LICENSE.txt']=Join-Path $sigmaFolder 'SDL3-LICENSE.txt'
 foreach($name in 'LICENSE','THIRD_PARTY_NOTICES.md'){$files["licenses/FORTH-Sigma-$name"]=Join-Path $sigmaFolder $name}
 foreach($name in $files.Keys){if($name-ne'apple2gs.exe'-and-not(Test-Path -LiteralPath $files[$name] -PathType Leaf)){throw "A file of the package is missing: $($files[$name])"}}
 $files
}
function Get-SignTool {
 if([string]::IsNullOrWhiteSpace($env:CODESIGN_CERT)){throw 'Set CODESIGN_CERT to the subject of the signing certificate before using -Sign.'}
 $tool=(Get-Command 'signtool.exe' -ErrorAction SilentlyContinue)?.Source
 if(-not$tool){
  $tool=Get-ChildItem -Path "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\signtool.exe" -ErrorAction SilentlyContinue|
   Sort-Object {[version]$_.Directory.Parent.Name}|Select-Object -Last 1 -ExpandProperty FullName
 }
 if(-not$tool){throw 'signtool.exe was not found in PATH or the Windows SDK.'}
 $tool
}
# The timestamp keeps the signature valid after the certificate expires.
function Get-SignTimestamp {if([string]::IsNullOrWhiteSpace($env:CODESIGN_TIMESTAMP_URL)){'http://timestamp.digicert.com'}else{$env:CODESIGN_TIMESTAMP_URL}}
function Get-SignArguments {'/n',$env:CODESIGN_CERT,'/fd','SHA256','/tr',(Get-SignTimestamp),'/td','SHA256'}
function Assert-Signature([string]$Path) {
 $signature=Get-AuthenticodeSignature -LiteralPath $Path
 if($signature.Status-ne'Valid'){throw "The signature is not valid: $Path, $($signature.StatusMessage)"}
 if(-not$signature.TimeStamperCertificate){throw "The signature has no timestamp: $Path"}
}
# The executable of build-release.ps1. The packages do not build it. With a sign tool it is signed in its place, once
# for all the packages.
function Get-ReleaseProgram([string]$Root,[string]$Version,[string]$SignTool) {
 $program=Join-Path $Root 'build/release/apple2gs.exe'
 if(-not(Test-Path -LiteralPath $program -PathType Leaf)){throw 'build/release/apple2gs.exe was not found. Build it first: scripts/build-release.ps1'}
 $shown=(& $program '-V'|Out-String).Trim()
 if($LASTEXITCODE-or-not$shown.EndsWith(" $Version")){throw "The executable is not version ${Version}: $shown. Build it again: scripts/build-release.ps1"}
 if($SignTool){
  if((Get-AuthenticodeSignature -LiteralPath $program).Status-ne'Valid'){
   & $SignTool sign @(Get-SignArguments) $program|Out-Host
   if($LASTEXITCODE){throw 'Signing the executable failed.'}
  }
  Assert-Signature $program
 }
 $program
}
