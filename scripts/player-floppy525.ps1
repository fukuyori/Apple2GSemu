#requires -Version 7.0
# Optional 5.25-inch image for the player. Dot-sourcing defines functions only.
# Requires the private player-state.ps1 helper to have been loaded by the caller.

function Assert-PlayerFloppy525Image([string]$Path) {
    $fingerprint=Get-PlayerStateFingerprint $Path
    if($fingerprint.Length-ne143360){throw 'Floppy525 requires a 143360-byte DOS-order image.'}
    return $fingerprint
}

function Copy-PlayerFloppy525Input {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Source,[Parameter(Mandatory)][string]$Work)
    # ProDOS-order images have the same size; the extension is the only sign of the order.
    if([IO.Path]::GetExtension($Source)-notin@('.dsk','.do')){throw 'Floppy525 supports DOS-order .dsk and .do images only.'}
    $before=Assert-PlayerFloppy525Image $Source
    $image=Get-PlayerStateChildPath $Work 'floppy525-input.dsk'
    Copy-PlayerStateNewFile $before.Path $image $before
    [IO.File]::SetAttributes($image,([IO.File]::GetAttributes($image)-bor[IO.FileAttributes]::ReadOnly))
    return [pscustomobject]@{Source=$before.Path;Image=$image;Sha256=$before.Sha256;Length=$before.Length}
}

function Assert-PlayerFloppy525Inputs($InputRecord) {
    foreach($path in @($InputRecord.Source,$InputRecord.Image)){
        if((Get-PlayerStateFingerprint $path).Sha256-cne$InputRecord.Sha256){throw "Floppy525 input changed; previous generation retained: $path"}
    }
}

function New-PlayerFloppy525Outputs([string]$Work) {
    $image=Get-PlayerStateChildPath $Work 'floppy525-output.dsk'
    $raw=Get-PlayerStateChildPath $Work 'floppy525-raw'
    Write-PlayerStateNewFile $image ([byte[]]::new(0))
    [void][IO.Directory]::CreateDirectory($raw)
    for($track=0;$track-lt35;$track++){
        Write-PlayerStateNewFile (Get-PlayerStateChildPath $raw ('track-{0:D2}.gsft'-f$track)) ([byte[]]::new(0))
    }
    return [pscustomobject]@{Image=$image;RawDirectory=$raw}
}

# The Forth words that own the image during one run. $Relative is the work folder.
function Get-PlayerFloppy525Definitions([string]$Relative) {
    $lines=@('VARIABLE PR-F525-SAVE-ERROR VARIABLE PR-F525-RAW-ERROR VARIABLE PR-F525-END-ERROR VARIABLE PR-F525-STARTED',
     'CREATE PR-F525-RAW-XTS 35 CELLS ALLOT')
    for($i=0;$i-lt35;$i++){
        $n=$i.ToString('00')
        $lines+=": PR-F525-RAW-$n S`" $Relative/floppy525-raw/track-$n.gsft`" ;"
        $lines+="' PR-F525-RAW-$n PR-F525-RAW-XTS $i CELLS + !"
    }
    $lines+=@'
: PR-F525-RAW-PATH ( track -- address length ) CELLS PR-F525-RAW-XTS + @ EXECUTE ;
: PR-F525-MOUNT ['] PR-F525-RAW-PATH GS-PF525-RAW-PATH-XT ! S" @@WORK@@/floppy525-input.dsk" GS-PF525-MOUNT TRUE PR-F525-STARTED ! ;
: PR-F525-SAVE S" @@WORK@@/floppy525-output.dsk" GS-PF525-SAVE ;
: PR-F525-FINISH
 ." PLAYER-FLOPPY525 " PR-F525-STARTED @ . PR-F525-SAVE-ERROR @ .
 PR-F525-STARTED @ IF 1 GS-F525D-QUARTER@ . 1 GS-F525D-MOVES@ . GS-PF525-MEDIA @ GS-F525-CHANGED@ . ELSE 0 . 0 . 0 . THEN
 ['] GS-PF525-DUMP-RAW CATCH DUP PR-F525-RAW-ERROR ! . ['] GS-PF525-END CATCH DUP PR-F525-END-ERROR ! . CR ;
'@.Replace('@@WORK@@',$Relative)
    return $lines
}
