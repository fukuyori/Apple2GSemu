#requires -Version 7.0
# Optional player floppy preparation. Dot-sourcing defines functions only.
# Requires the private player-state.ps1 helper to have been loaded by the caller.

# One Forth word that puts the track number into one stored name: ( track -- address length ).
function Get-PlayerRawPathDefinitions([string]$Word,[string]$Directory,[int]$Digits,[int]$Tracks) {
    $name="$Directory/track-"+('0'*$Digits)+'.gsft';$last=$name.Length-6
    $body=@(for($i=0;$i-lt$Digits;$i++){"10 /MOD SWAP 48 + $Word-NAME $($last-$i) + C!"})-join' '
    return @("CREATE $Word-NAME $($name.Length) ALLOT S`" $name`" $Word-NAME SWAP MOVE",
     ": $Word DUP 0< OVER $Tracks >= OR IF DROP -4970 THROW THEN $body DROP $Word-NAME $($name.Length) ;")
}

function Assert-PlayerFloppy35Image([string]$Path) {
    $fingerprint=Get-PlayerStateFingerprint $Path
    if($fingerprint.Length-lt819264-or$fingerprint.Length-gt64MB){throw 'Floppy35 requires a complete 800KB 2IMG container, at most 64 MiB.'}
    $header=[byte[]]::new(64)
    $stream=[IO.File]::Open($fingerprint.Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        $read=0
        while($read-lt64){
            $got=$stream.Read($header,$read,64-$read)
            if($got-eq0){throw 'Floppy35 header is truncated.'}
            $read+=$got
        }
    } finally {$stream.Dispose()}
    if([Text.Encoding]::ASCII.GetString($header,0,4)-cne'2IMG'-or
       [BitConverter]::ToUInt16($header,8)-ne64-or[BitConverter]::ToUInt16($header,10)-gt1-or
       [BitConverter]::ToUInt32($header,12)-ne1-or[BitConverter]::ToUInt32($header,20)-ne1600-or
       [BitConverter]::ToUInt32($header,28)-ne819200){throw 'Floppy35 requires standard 800KB ProDOS-order 2IMG.'}
    [long]$dataOffset=[BitConverter]::ToUInt32($header,24)
    if($dataOffset-lt64-or$dataOffset+819200-gt$fingerprint.Length){throw 'Floppy35 data range is invalid.'}
    $ranges=[Collections.Generic.List[object]]::new()
    $ranges.Add([pscustomobject]@{Offset=$dataOffset;Length=819200L})
    foreach($field in @(32,40)){
        [long]$offset=[BitConverter]::ToUInt32($header,$field)
        [long]$length=[BitConverter]::ToUInt32($header,$field+4)
        if($length-eq0){if($offset-ne0){throw 'Floppy35 empty metadata has a nonzero offset.'};continue}
        if($offset-lt64-or$offset+$length-gt$fingerprint.Length){throw 'Floppy35 metadata is out of range.'}
        foreach($range in $ranges){
            if($offset-lt$range.Offset+$range.Length-and$range.Offset-lt$offset+$length){throw 'Floppy35 metadata overlaps a payload.'}
        }
        $ranges.Add([pscustomobject]@{Offset=$offset;Length=$length})
    }
    return [pscustomobject]@{Length=$fingerprint.Length;DataOffset=$dataOffset
        Protected=([BitConverter]::ToUInt32($header,16)-band[uint32]2147483648)-ne0}
}

function Copy-PlayerFloppy35NewStream($InputStream,[string]$Destination,[long]$ExpectedLength) {
    Assert-PlayerStateNoReparse $Destination
    $output=$null
    try {
        $output=[IO.File]::Open($Destination,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        $buffer=[byte[]]::new(81920)
        [long]$written=0
        while(($count=$InputStream.Read($buffer,0,$buffer.Length))-gt0){
            $written+=$count
            if($written-gt$ExpectedLength){throw 'Floppy35 copy exceeds its declared source length.'}
            $output.Write($buffer,0,$count)
        }
        if($written-ne$ExpectedLength){throw 'Floppy35 copy length differs from its source.'}
        $output.Flush($true)
    } finally {if($null-ne$output){$output.Dispose()}}
}

function Write-PlayerFloppy35NewText([string]$Path,[string]$Text) {
    $bytes=[Text.UTF8Encoding]::new($false).GetBytes($Text)
    Write-PlayerStateNewFile $Path $bytes
}

function Copy-PlayerFloppy35Input {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Source,[Parameter(Mandatory)][string]$Work)
    $workPath=[IO.Path]::GetFullPath($Work)
    Assert-PlayerStateNoReparse $workPath
    if(-not[IO.Directory]::Exists($workPath)){throw 'Floppy35 work directory must already exist.'}
    $sourceBefore=Get-PlayerStateFingerprint $Source
    $zip=[IO.Path]::GetExtension($sourceBefore.Path)-ieq'.zip'
    $backup=Get-PlayerStateChildPath $workPath $(if($zip){'floppy35-source-backup.zip'}else{'floppy35-source-backup.2mg'})
    $image=Get-PlayerStateChildPath $workPath 'floppy35-input.2mg'
    $sourceStream=$null
    try {
        $sourceStream=[IO.File]::Open($sourceBefore.Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
        if($sourceStream.Length-ne$sourceBefore.Length){throw 'Floppy35 source length changed before backup.'}
        Copy-PlayerFloppy35NewStream $sourceStream $backup $sourceBefore.Length
    } finally {if($null-ne$sourceStream){$sourceStream.Dispose()}}
    $backupBefore=Get-PlayerStateFingerprint $backup
    $sourceAfter=Get-PlayerStateFingerprint $sourceBefore.Path
    if($backupBefore.Sha256-cne$sourceBefore.Sha256-or$sourceAfter.Sha256-cne$sourceBefore.Sha256-or
       $sourceAfter.Length-ne$sourceBefore.Length){throw 'Floppy35 complete backup differs from the original.'}
    [IO.File]::SetAttributes($backup,([IO.File]::GetAttributes($backup)-bor[IO.FileAttributes]::ReadOnly))
    $entryName=$null;$crcExit=$null
    if($zip){
        $crcLog=Get-PlayerStateChildPath $workPath 'floppy35-zip-crc.log'
        $crcExe=(Get-Command 7z -ErrorAction Stop).Source
        $info=[Diagnostics.ProcessStartInfo]::new()
        $info.FileName=$crcExe;$info.UseShellExecute=$false;$info.CreateNoWindow=$true
        $info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
        foreach($argument in @('t','-y','--',$backup)){$info.ArgumentList.Add($argument)}
        $process=[Diagnostics.Process]::new();$process.StartInfo=$info
        try {
            [void]$process.Start()
            $stdout=$process.StandardOutput.ReadToEndAsync();$stderr=$process.StandardError.ReadToEndAsync()
            $finished=$process.WaitForExit(120000)
            if(-not$finished){$process.Kill($true);$process.WaitForExit()}
            $crcExit=$process.ExitCode
            Write-PlayerFloppy35NewText $crcLog ($stdout.GetAwaiter().GetResult()+[Environment]::NewLine+$stderr.GetAwaiter().GetResult())
            if(-not$finished){throw 'Floppy35 backup CRC test timed out.'}
            if($crcExit-ne0){throw 'Floppy35 complete backup failed its CRC test.'}
        } finally {$process.Dispose()}
        $archive=[IO.Compression.ZipFile]::OpenRead($backup)
        try {
            $entries=@($archive.Entries|Where-Object {$_.FullName-match'(?i)\.2mg$'})
            if($entries.Count-ne1){throw 'Floppy35 ZIP must contain exactly one 2IMG entry.'}
            $entry=$entries[0];$entryName=$entry.FullName
            if($entry.Length-lt819264-or$entry.Length-gt64MB){throw 'Floppy35 ZIP entry is outside the supported container range.'}
            $inputStream=$entry.Open()
            try {Copy-PlayerFloppy35NewStream $inputStream $image $entry.Length} finally {$inputStream.Dispose()}
        } finally {$archive.Dispose()}
    } else {
        $inputStream=[IO.File]::Open($backup,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
        try {Copy-PlayerFloppy35NewStream $inputStream $image $backupBefore.Length} finally {$inputStream.Dispose()}
    }
    $container=Assert-PlayerFloppy35Image $image
    $imageBefore=Get-PlayerStateFingerprint $image
    if(-not$zip-and$imageBefore.Sha256-cne$backupBefore.Sha256){throw 'Floppy35 raw image copy differs from its complete backup.'}
    [IO.File]::SetAttributes($image,([IO.File]::GetAttributes($image)-bor[IO.FileAttributes]::ReadOnly))
    $record=[pscustomobject]@{Source=$sourceBefore.Path;SourceSha256=$sourceBefore.Sha256
        Backup=$backup;BackupSha256=$backupBefore.Sha256;Image=$image;ImageSha256=$imageBefore.Sha256
        Length=$imageBefore.Length;Protected=$container.Protected;Entry=$entryName;ZipCrcExitCode=$crcExit}
    Assert-PlayerFloppy35Inputs $record
    Write-PlayerFloppy35NewText (Get-PlayerStateChildPath $workPath 'floppy35-inputs.json') ($record|ConvertTo-Json -Depth 4)
    return $record
}

function Assert-PlayerFloppy35Inputs($InputRecord) {
    foreach($name in @('Source','Backup','Image')){
        $actual=Get-PlayerStateFingerprint $InputRecord.$name
        $expected=$InputRecord.($name+'Sha256')
        if($expected-cnotmatch'^[a-fA-F0-9]{64}$'-or$actual.Sha256-cne$expected.ToUpperInvariant()){
            throw "Floppy35 $name changed; previous generation retained."
        }
        if($name-eq'Image'-and$actual.Length-ne$InputRecord.Length){throw 'Floppy35 private image length changed.'}
    }
}

function New-PlayerFloppy35Outputs {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Work)
    $workPath=[IO.Path]::GetFullPath($Work)
    Assert-PlayerStateNoReparse $workPath
    if(-not[IO.Directory]::Exists($workPath)){throw 'Floppy35 work directory must already exist.'}
    $image=Get-PlayerStateChildPath $workPath 'floppy35-output.2mg'
    $raw=Get-PlayerStateChildPath $workPath 'floppy35-raw'
    if([IO.Directory]::Exists($raw)-or[IO.File]::Exists($raw)){throw 'Floppy35 raw output directory already exists.'}
    Write-PlayerStateNewFile $image ([byte[]]::new(0))
    [void][IO.Directory]::CreateDirectory($raw)
    for($track=0;$track-lt160;$track++){
        $path=Get-PlayerStateChildPath $raw ('track-{0:D3}.gsft'-f$track)
        Write-PlayerStateNewFile $path ([byte[]]::new(0))
    }
    return [pscustomobject]@{Image=$image;RawDirectory=$raw}
}
