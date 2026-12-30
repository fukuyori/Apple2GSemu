#requires -Version 7.0
# The Forth source of the standalone player, for build-release.ps1, build-release.sh and the tests. Defines functions only.
function Get-PlayerAppVersion([string]$Root) {
    $version=[IO.File]::ReadAllText((Join-Path $Root 'VERSION')).Trim()
    if($version-notmatch'^\d+\.\d+\.\d+$'){throw 'VERSION must hold one version number, such as 0.1.0.'}
    $version
}
# Words of src that only run-player.ps1, tests and diagnosis use. The code area is limited, so the player goes
# without them. A word that is needed after all makes the build fail; a word that is gone from src does too.
$script:playerAppUnused=@'
GS-BUS-PEEK GS-BUS-POKE GS-BUS-TEST-RAM GS-ABSTRACT-CLOCK CPU-BAD CPU-MEMORY-M? CPU-RUN GS-MEDIA-FILE-CHECK
GS-MEDIA-STAGE-MOUNT GS-MEDIA-MOUNT GS-MEDIA-SNAPSHOT GS-SCC-SET-PINS GS-SCC-ACK GS-ADB-ASCII! GS-DOC-CATCH-UP
GS-DOC-REG@ GS-DOC-REG! GS-VIDEO-RENDER GS-SHR-CATCH-UP GS-SHR-SCB-FETCHES GS-SHR-PIXEL-GROUPS GS-MCU-HOST-GUARD
GS-MCU-HOST-STEP GS-PLAYER-DETACH GS-PLAYER-SLICE GS-INPUT-MODIFIERS@ GS-RGB-HOST-WAIT!
GS-RGB-HOST-FRAMES GS-FT-CHECK-NEW GS-FT-NEW GS-FT-ABORT GS-FT-IO-CHECK GS-FT-LE64! GS-FT-LE64@
GS-FT-EXPORT GS-FT-READ-EXACT GS-FT-READ-ARRAY GS-FT-IMPORT GS-GCR35-DATA-BIT GS-GCR35-HEADER-BIT GS-GCR35-PUT-BITS
GS-GCR35-SYNC48 GS-GCR35-BUILD-TRACK GS-F35-PROTECTED? GS-F35-MEDIA-SIDES@ GS-F35-MEDIA-GENERATION@ GS-F35-PERIOD@
GS-F35-COMMANDS@ GS-F35-STEPS@ GS-F35-REVOLUTIONS@ GS-F35-READY? GS-F35-NEXT-DEADLINE GS-F35M-READ-ALL GS-F35-IMPORT
GS-F35-WRITE-PROTECT! GS-F35M-CHECK-BLOCK GS-F35-READ-SECTOR GS-F35-WRITE-SECTOR GS-F35-DIRTY-COUNT@ GS-F35-SIZE@
GS-F35A-RAW-EXPORT GS-F35A-DISCARD GS-F35A-DETACH GS-PF35-IMPORT-BODY GS-PF35-FROM-FILE GS-PF35-MOUNT
GS-PF35-QUIESCE-BODY GS-PF35-QUIESCE GS-PF35-RAW-BODY GS-PF35-RAW-ONE GS-PF35-DUMP-BODY GS-PF35-DUMP-RAW
GS-PF35-END-BODY GS-PF35-END GS-F525-READ-ALL GS-F525-IMPORT GS-F525-PROTECTED! GS-F525D-GENERATION@
GS-F525D-MOVES@ GS-F525A-RAW-EXPORT GS-F525A-DISCARD GS-F525A-DETACH GS-PF525-IMPORT GS-PF525-MOUNT GS-PF525-RAW
GS-PF525-DUMP-RAW GS-PF525-END
'@.Trim()-split'\s+'
# The text without the definition of one word.
function Remove-ForthWord([string]$Text,[string]$Name) {
    $found=[regex]::Matches($Text,"(?m)(?<=^|\s): $([regex]::Escape($Name))(?=\s)")
    if($found.Count-ne1){throw "$Name must be defined once in the player source, not $($found.Count) times."}
    # Only the text near the definition: each match takes time in proportion to the whole string.
    $start=$found[0].Index;$at=$found[0].Length;$token=[regex]'\G\s*(\S+)'
    $near=$Text.Substring($start,[Math]::Min(20000,$Text.Length-$start))
    while($true){
        $match=$token.Match($near,$at);if(-not$match.Success){throw "The definition of $Name has no end."}
        $at=$match.Index+$match.Length;$word=$match.Groups[1].Value.ToUpperInvariant()
        if($word-ceq';'){return $Text.Remove($start,$at)}
        $end=switch -CaseSensitive ($word){'\'{"`n"} '('{')'} 'S"'{'"'} '."'{'"'} 'ABORT"'{'"'} default{''}}
        if($end){$at=$near.IndexOf($end,$at);if($at-lt0){throw "The definition of $Name has no end."};$at++}
    }
}
# The text of a source file with the files it includes in their places.
function Expand-ForthSource([string]$Root,[string]$Path) {
    foreach($line in [IO.File]::ReadAllText((Join-Path $Root $Path))-split"`r?`n"){
        if($line-match'^INCLUDE (\S+)(.*)$'){$rest=$Matches[2];Expand-ForthSource $Root $Matches[1];if($rest.Trim()){$rest}}else{$line}
    }
}
# Writes parts.fs into the folder $Relative under $Root and returns the line that loads the whole player.
# One file for all: Sigma accepts at most 64 source files.
function New-PlayerAppSource([string]$Root,[string]$Relative) {
    $machine=@('apple2gs','mcu','player','player-native','floppy-track','gcr35','floppy35-drive','floppy35-media','floppy35',
     'player-floppy35','gcr525','floppy525-media','floppy525-drive','floppy525','player-floppy525')
    $app=@('app-cli','app-files','state','app-disks','app-save','app-settings','app-pad','app-disk-window','app-script','app-slots','app-pick','app')
    # state.fs saves the data between LOW and HIGH. The parts of Sigma are loaded before, the app itself after.
    # FORGET takes out the end of two libraries of Sigma: the graphs, and all of ZIP. CRC32 and INFLATE are built in.
    $lines=@('REQUIRE-GRAPHICS ALSO GRAPHICS FORGET (CHECK-RANGE) PREVIOUS REQUIRE-AUDIO',
     'REQUIRE-EXTENSION ALSO EXTENSION FORGET (ZIP-SIGN) PREVIOUS HERE CONSTANT GS-STATE-LOW')
    foreach($name in $machine){
        $lines+=@(Expand-ForthSource $Root "src/$name.fs")
        if($name-ceq'apple2gs'){$lines+='ALSO GS DEFINITIONS DECIMAL'}
    }
    $lines+='CREATE GS-STATE-EXTRA 4352 ALLOT HERE CONSTANT GS-STATE-HIGH' # room for what app-slots.fs adds
    $lines+=": GS-APP-VERSION S`" $(Get-PlayerAppVersion $Root)`" ;"
    foreach($name in $app){$lines+=@(Expand-ForthSource $Root "src/$name.fs")}
    $text=$lines-join"`n"
    foreach($name in $script:playerAppUnused){$text=Remove-ForthWord $text $name}
    [IO.File]::WriteAllText((Join-Path (Join-Path $Root $Relative) 'parts.fs'),$text+"`n")
    "INCLUDE $Relative/parts.fs"
}
