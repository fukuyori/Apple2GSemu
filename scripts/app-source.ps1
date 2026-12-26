#requires -Version 7.0
# The Forth source of the standalone player, for build-app.ps1 and its tests. Defines functions only.
function Get-PlayerAppVersion([string]$Root) {
    $version=[IO.File]::ReadAllText((Join-Path $Root 'VERSION')).Trim()
    if($version-notmatch'^\d+\.\d+\.\d+$'){throw 'VERSION must hold one version number, such as 0.1.0.'}
    $version
}
# Writes parts.fs into the folder $Relative under $Root and returns the lines that load the whole player.
function New-PlayerAppSource([string]$Root,[string]$Relative) {
    $names=@('floppy-track','gcr35','floppy35-drive','floppy35-media','floppy35','player-floppy35',
     'gcr525','floppy525-media','floppy525-drive','floppy525','player-floppy525','app-cli','app-files','app-save','app')
    # One file for these: Sigma accepts at most 64 source files.
    $text=@(": GS-APP-VERSION S`" $(Get-PlayerAppVersion $Root)`" ;")+
     @($names|ForEach-Object {[IO.File]::ReadAllText((Join-Path $Root "src/$_.fs"))})
    [IO.File]::WriteAllText((Join-Path (Join-Path $Root $Relative) 'parts.fs'),($text-join"`n"))
    @('INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL','INCLUDE src/mcu.fs','INCLUDE src/player.fs',
     'INCLUDE src/player-native.fs',"INCLUDE $Relative/parts.fs")-join"`n"
}
