# Player media/PRAM generations. Dot-sourcing defines helpers only.
# No global StrictMode, working-directory or preference changes are made here.
#requires -Version 7.0

function ConvertTo-PlayerStatePathKey([string]$Path) {
    $full=[IO.Path]::GetFullPath($Path)
    if([OperatingSystem]::IsWindows()){return $full.ToUpperInvariant()}
    return $full
}

function Assert-PlayerStateNoReparse([string]$Path) {
    $probe=[IO.Path]::GetFullPath($Path)
    while($probe){
        try {
            $attributes=[IO.File]::GetAttributes($probe)
            if(($attributes-band[IO.FileAttributes]::ReparsePoint)-ne0){
                throw "Player state path contains a reparse point: $probe"
            }
        } catch [IO.FileNotFoundException] {
        } catch [IO.DirectoryNotFoundException] {
        }
        $next=[IO.Path]::GetDirectoryName($probe)
        if($next-eq$probe){break}
        $probe=$next
    }
}

function Get-PlayerStateChildPath([string]$Directory,[string]$Name) {
    $root=[IO.Path]::GetFullPath($Directory)
    $full=[IO.Path]::GetFullPath((Join-Path $root $Name))
    $relative=[IO.Path]::GetRelativePath($root,$full)
    if([IO.Path]::IsPathRooted($relative)-or$relative-in@('.','..')-or
       $relative.StartsWith('..'+[IO.Path]::DirectorySeparatorChar)){
        throw 'Player state output must stay inside its owned directory.'
    }
    Assert-PlayerStateNoReparse $full
    return $full
}

function Get-PlayerStateFingerprint([string]$Path) {
    $full=[IO.Path]::GetFullPath($Path)
    Assert-PlayerStateNoReparse $full
    $stream=[IO.File]::Open($full,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        $length=$stream.Length
        $sha=[Security.Cryptography.SHA256]::Create()
        try {$hash=[Convert]::ToHexString($sha.ComputeHash($stream))} finally {$sha.Dispose()}
    } finally {$stream.Dispose()}
    return [pscustomobject]@{Path=$full;Length=$length;Sha256=$hash}
}

function Get-PlayerStateSourceNames($Sources) {
    # A 5.25-inch image can be the only medium. Without one the names and keys are the original ones.
    $names=@('Rom','McuRom','Media','Pram')
    if($null-ne$Sources.PSObject.Properties['Floppy525']-and$null-eq$Sources.PSObject.Properties['Media']){$names=@('Rom','McuRom','Pram')}
    $floppy=$Sources.PSObject.Properties['Floppy35']
    if($null-ne$floppy){
        if($null-eq$floppy.Value){throw 'Invalid optional floppy identity source.'}
        $names+='Floppy35'
    }
    if($null-ne$Sources.PSObject.Properties['Floppy525']){$names+='Floppy525'}
    return $names
}

function Test-PlayerStateRole($Identity,[string]$Role) {
    return $null-ne$Identity.Sources.PSObject.Properties[$Role]
}

function Get-PlayerStateSchemaVersion($Identity) {
    if(Test-PlayerStateRole $Identity 'Floppy525'){return 3}
    if($null-ne$Identity.Sources.PSObject.Properties['Floppy35']){return 2}
    return 1
}

function Get-PlayerStateIdentityKey($Sources) {
    $canonical=[ordered]@{}
    foreach($name in (Get-PlayerStateSourceNames $Sources)){
        $property=$Sources.PSObject.Properties[$name]
        if($null-eq$property-or$null-eq$property.Value){throw 'Incomplete player state identity sources.'}
        $record=$property.Value
        if(-not$record.Path-or$null-eq$record.Length-or
           $record.Sha256-cnotmatch'^[a-fA-F0-9]{64}$'){
            throw 'Invalid player state identity source record.'
        }
        $canonical[$name]=[ordered]@{Path=(ConvertTo-PlayerStatePathKey $record.Path)
            Length=[long]$record.Length;Sha256=$record.Sha256.ToUpperInvariant()}
    }
    $bytes=[Text.UTF8Encoding]::new($false).GetBytes(($canonical|ConvertTo-Json -Depth 5 -Compress))
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
}

function Get-PlayerStateIdentity {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RomPath,[Parameter(Mandatory)][string]$McuPath,
          [string]$MediaPath='',[Parameter(Mandatory)][string]$PramPath,
          [string]$Floppy35Path='',[string]$Floppy525Path='')
    if(-not$MediaPath-and(-not$Floppy525Path-or$Floppy35Path)){throw 'Player state requires its block media unless a 5.25-inch image is the only medium.'}
    $sources=[pscustomobject][ordered]@{
        Rom=(Get-PlayerStateFingerprint $RomPath)
        McuRom=(Get-PlayerStateFingerprint $McuPath)
        Media=$(if($MediaPath){Get-PlayerStateFingerprint $MediaPath})
        Pram=(Get-PlayerStateFingerprint $PramPath)
    }
    if(-not$MediaPath){$sources.PSObject.Properties.Remove('Media')}
    if($sources.Pram.Length-ne256){throw 'Player PRAM must be exactly 256 bytes.'}
    if($Floppy35Path){
        $sources|Add-Member -NotePropertyName Floppy35 -NotePropertyValue (Get-PlayerStateFingerprint $Floppy35Path)
    }
    if($Floppy525Path){
        $sources|Add-Member -NotePropertyName Floppy525 -NotePropertyValue (Get-PlayerStateFingerprint $Floppy525Path)
    }
    return [pscustomobject]@{Key=(Get-PlayerStateIdentityKey $sources);Sources=$sources}
}

function Assert-PlayerStateIdentity($Identity) {
    if($null-eq$Identity-or$Identity.Key-cnotmatch'^[a-fA-F0-9]{64}$'-or
       (Get-PlayerStateIdentityKey $Identity.Sources)-cne$Identity.Key.ToUpperInvariant()){
        throw 'Player state identity key does not match its source records.'
    }
}

function Assert-PlayerStateSession($Session) {
    if($null-eq$Session-or$null-eq$Session.Lock-or-not$Session.Lock.CanWrite){
        throw 'Player state session is closed or does not own its lock.'
    }
    Assert-PlayerStateIdentity $Session.Identity
    $lockedPath=[IO.Path]::GetFullPath($Session.Lock.Name)
    $directory=[IO.Path]::GetDirectoryName($lockedPath)
    if((ConvertTo-PlayerStatePathKey $Session.Directory)-cne(ConvertTo-PlayerStatePathKey $directory)-or
       [IO.Path]::GetFileName($lockedPath)-cne'store.lock'-or
       [IO.Path]::GetFileName($directory)-cne$Session.Identity.Key.ToUpperInvariant()){
        throw 'Player state session directory differs from its owned lock.'
    }
    Assert-PlayerStateNoReparse $directory
    Assert-PlayerStateNoReparse $lockedPath
}

function Read-PlayerStateJson([string]$Path) {
    Assert-PlayerStateNoReparse $Path
    $info=Get-Item -LiteralPath $Path -ErrorAction Stop
    if($info.PSIsContainer-or$info.Length-lt2-or$info.Length-gt1MB){throw 'Invalid player state JSON file size.'}
    $bytes=[IO.File]::ReadAllBytes($Path)
    $text=[Text.UTF8Encoding]::new($false,$true).GetString($bytes)
    return [pscustomobject]@{Value=($text|ConvertFrom-Json -ErrorAction Stop)
        Hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))}
}

function Assert-PlayerStateSchema($Value,[int]$ExpectedVersion=1) {
    if($null-eq$Value-or-not($Value.SchemaVersion-is[int]-or$Value.SchemaVersion-is[long])-or
       $Value.SchemaVersion-ne$ExpectedVersion){throw 'Unsupported player state schema.'}
}

function Assert-PlayerStateMedia([string]$Path) {
    $fingerprint=Get-PlayerStateFingerprint $Path
    if($fingerprint.Length-lt64-or$fingerprint.Length-gt64MB){throw 'Player media must be 64 bytes through 64 MiB.'}
    $stream=[IO.File]::Open($fingerprint.Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        $magic=[byte[]]::new(4)
        if($stream.Read($magic,0,4)-ne4-or[Text.Encoding]::ASCII.GetString($magic)-cne'2IMG'){
            throw 'Player state media must be a raw 2IMG container.'
        }
    } finally {$stream.Dispose()}
    return $fingerprint
}

function Assert-PlayerStateFloppy35([string]$Path) {
    $fingerprint=Get-PlayerStateFingerprint $Path
    if($fingerprint.Length-lt819264-or$fingerprint.Length-gt64MB){throw 'Player floppy35 must contain a complete 800KB 2IMG image.'}
    $header=[byte[]]::new(64)
    $stream=[IO.File]::Open($fingerprint.Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        $read=0
        while($read-lt64){
            $got=$stream.Read($header,$read,64-$read)
            if($got-eq0){throw 'Player floppy35 header is truncated.'}
            $read+=$got
        }
    } finally {$stream.Dispose()}
    if([Text.Encoding]::ASCII.GetString($header,0,4)-cne'2IMG'-or
       [BitConverter]::ToUInt16($header,8)-ne64-or[BitConverter]::ToUInt16($header,10)-gt1-or
       [BitConverter]::ToUInt32($header,12)-ne1-or[BitConverter]::ToUInt32($header,20)-ne1600-or
       [BitConverter]::ToUInt32($header,28)-ne819200){throw 'Player floppy35 requires standard 800KB ProDOS-order 2IMG.'}
    [long]$dataOffset=[BitConverter]::ToUInt32($header,24)
    if($dataOffset-lt64-or$dataOffset+819200-gt$fingerprint.Length){throw 'Player floppy35 data range is invalid.'}
    $ranges=[Collections.Generic.List[object]]::new()
    $ranges.Add([pscustomobject]@{Offset=$dataOffset;Length=819200L})
    foreach($field in @(32,40)){
        [long]$offset=[BitConverter]::ToUInt32($header,$field)
        [long]$length=[BitConverter]::ToUInt32($header,$field+4)
        if($length-eq0){if($offset-ne0){throw 'Player floppy35 empty metadata has a nonzero offset.'};continue}
        if($offset-lt64-or$offset+$length-gt$fingerprint.Length){throw 'Player floppy35 metadata is out of range.'}
        foreach($range in $ranges){
            if($offset-lt$range.Offset+$range.Length-and$range.Offset-lt$offset+$length){throw 'Player floppy35 metadata overlaps a payload.'}
        }
        $ranges.Add([pscustomobject]@{Offset=$offset;Length=$length})
    }
    return $fingerprint
}

function Assert-PlayerStateFloppy525([string]$Path) {
    $fingerprint=Get-PlayerStateFingerprint $Path
    if($fingerprint.Length-ne143360){throw 'Player floppy525 must be a 143360-byte image.'}
    return $fingerprint
}

function Read-PlayerStateGeneration($Session,[string]$Generation,[string]$ManifestHash) {
    if($Generation-cnotmatch'^generation-[a-f0-9]{32}$'-or$ManifestHash-cnotmatch'^[a-fA-F0-9]{64}$'){
        throw 'Invalid player state generation or manifest hash.'
    }
    $directory=Get-PlayerStateChildPath $Session.Directory $Generation
    if(-not[IO.Directory]::Exists($directory)){throw 'Player state generation directory is missing.'}
    $manifestPath=Get-PlayerStateChildPath $directory 'manifest.json'
    $json=Read-PlayerStateJson $manifestPath
    if($json.Hash-cne$ManifestHash.ToUpperInvariant()){throw 'Player state manifest hash mismatch.'}
    $manifest=$json.Value
    $schema=Get-PlayerStateSchemaVersion $Session.Identity
    Assert-PlayerStateSchema $manifest $schema
    if($manifest.IdentityKey-cne$Session.Identity.Key.ToUpperInvariant()-or$manifest.Generation-cne$Generation-or
       (Get-PlayerStateIdentityKey $manifest.Sources)-cne$Session.Identity.Key.ToUpperInvariant()){
        throw 'Player state manifest identity or generation mismatch.'
    }
    $hasMedia=Test-PlayerStateRole $Session.Identity 'Media'
    if($hasMedia-ne($null-ne$manifest.PSObject.Properties['Media'])){throw 'Player state manifest media differs from its identity.'}
    if(($hasMedia-and($manifest.Media.FileName-cne'media.2mg'-or
        $manifest.Media.Sha256-cnotmatch'^[a-fA-F0-9]{64}$'))-or$manifest.Pram.FileName-cne'pram.bin'-or
       $manifest.Pram.Sha256-cnotmatch'^[a-fA-F0-9]{64}$'-or$manifest.Pram.Length-ne256){
        throw 'Invalid player state payload metadata.'
    }
    $mediaPath=$null;$media=[pscustomobject]@{Sha256=$null}
    if($hasMedia){
        $mediaPath=Get-PlayerStateChildPath $directory 'media.2mg'
        $media=Assert-PlayerStateMedia $mediaPath
    }
    $pramPath=Get-PlayerStateChildPath $directory 'pram.bin'
    $pram=Get-PlayerStateFingerprint $pramPath
    if(($hasMedia-and($media.Length-ne$manifest.Media.Length-or$media.Sha256-cne$manifest.Media.Sha256.ToUpperInvariant()))-or
       $pram.Length-ne256-or$pram.Sha256-cne$manifest.Pram.Sha256.ToUpperInvariant()){
        throw 'Player state payload size or hash mismatch.'
    }
    $floppyProperty=$manifest.PSObject.Properties['Floppy35']
    $hasFloppy35=Test-PlayerStateRole $Session.Identity 'Floppy35'
    if($hasFloppy35-ne($null-ne$floppyProperty)){throw 'Player state manifest optional floppy payload differs from its identity.'}
    $floppy=$null;$floppyPath=$null
    if($hasFloppy35){
        $metadata=$floppyProperty.Value
        if($null-eq$metadata-or$metadata.FileName-cne'floppy35.2mg'-or
           $metadata.Sha256-cnotmatch'^[a-fA-F0-9]{64}$'){
            throw 'Invalid player state floppy35 metadata.'
        }
        $floppyPath=Get-PlayerStateChildPath $directory 'floppy35.2mg'
        $floppy=Assert-PlayerStateFloppy35 $floppyPath
        if($floppy.Length-ne$metadata.Length-or$floppy.Sha256-cne$metadata.Sha256.ToUpperInvariant()){
            throw 'Player state floppy35 payload size or hash mismatch.'
        }
    }
    $property525=$manifest.PSObject.Properties['Floppy525']
    if(($schema-eq3)-ne($null-ne$property525)){throw 'Player state manifest floppy525 payload differs from its identity.'}
    if($schema-eq3){
        $floppy525Path=Get-PlayerStateChildPath $directory 'floppy525.dsk'
        $floppy525=Assert-PlayerStateFloppy525 $floppy525Path
        if($property525.Value.FileName-cne'floppy525.dsk'-or$property525.Value.Length-ne$floppy525.Length-or
           $property525.Value.Sha256-cne$floppy525.Sha256){throw 'Player state floppy525 payload size or hash mismatch.'}
    }
    $selection=[pscustomobject]@{Generation=$Generation;PreviousGeneration=$null;Directory=$directory
        Media=$mediaPath;Pram=$pramPath;Manifest=$manifestPath
        MediaSha256=$media.Sha256;PramSha256=$pram.Sha256;ManifestSha256=$json.Hash}
    if($schema-eq3){
        $selection|Add-Member -NotePropertyName Floppy525 -NotePropertyValue $floppy525Path
        $selection|Add-Member -NotePropertyName Floppy525Sha256 -NotePropertyValue $floppy525.Sha256
    }
    if($hasFloppy35){
        $selection|Add-Member -NotePropertyName Floppy35 -NotePropertyValue $floppyPath
        $selection|Add-Member -NotePropertyName Floppy35Sha256 -NotePropertyValue $floppy.Sha256
    }
    return $selection
}

function Read-PlayerStatePointer($Session) {
    $path=Get-PlayerStateChildPath $Session.Directory 'current.json'
    if(-not[IO.File]::Exists($path)){
        if([IO.Directory]::Exists($path)){throw 'Player state pointer is a directory.'}
        return [pscustomobject]@{Hash=$null;Selection=$null}
    }
    $json=Read-PlayerStateJson $path
    $pointer=$json.Value
    Assert-PlayerStateSchema $pointer (Get-PlayerStateSchemaVersion $Session.Identity)
    if($pointer.IdentityKey-cne$Session.Identity.Key.ToUpperInvariant()-or
       $pointer.CurrentGeneration-cnotmatch'^generation-[a-f0-9]{32}$'-or
       $pointer.ManifestSha256-cnotmatch'^[a-fA-F0-9]{64}$'-or
       ($null-ne$pointer.PreviousGeneration-and
        ($pointer.PreviousGeneration-cnotmatch'^generation-[a-f0-9]{32}$'-or
         $pointer.PreviousGeneration-ceq$pointer.CurrentGeneration))){
        throw 'Invalid player state current pointer.'
    }
    $selection=Read-PlayerStateGeneration $Session $pointer.CurrentGeneration $pointer.ManifestSha256
    $selection.PreviousGeneration=$pointer.PreviousGeneration
    return [pscustomobject]@{Hash=$json.Hash;Selection=$selection}
}

function Assert-PlayerStatePointerUnchanged($Session) {
    $pointer=Get-PlayerStateChildPath $Session.Directory 'current.json'
    $actual=$null
    if([IO.File]::Exists($pointer)){$actual=(Get-PlayerStateFingerprint $pointer).Sha256}
    elseif([IO.Directory]::Exists($pointer)){throw 'Player state pointer is a directory.'}
    if($actual-cne$Session.ExpectedPointerHash){throw 'Player state current pointer changed during the session.'}
}

function Open-PlayerStateSession {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StateDirectory,[Parameter(Mandatory)]$Identity)
    Assert-PlayerStateIdentity $Identity
    foreach($name in (Get-PlayerStateSourceNames $Identity.Sources)){
        $expected=$Identity.Sources.PSObject.Properties[$name].Value
        $actual=Get-PlayerStateFingerprint $expected.Path
        if($actual.Length-ne$expected.Length-or$actual.Sha256-cne$expected.Sha256.ToUpperInvariant()){
            throw 'Player state identity source changed before opening the session.'
        }
    }
    $root=[IO.Path]::GetFullPath($StateDirectory)
    Assert-PlayerStateNoReparse $root
    [void][IO.Directory]::CreateDirectory($root)
    $directory=Get-PlayerStateChildPath $root $Identity.Key.ToUpperInvariant()
    [void][IO.Directory]::CreateDirectory($directory)
    $lockPath=Get-PlayerStateChildPath $directory 'store.lock'
    $lock=$null
    try {
        $lock=[IO.File]::Open($lockPath,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
        $session=[pscustomobject]@{Directory=$directory;Identity=$Identity;Lock=$lock
            ExpectedPointerHash=$null;Current=$null}
        Assert-PlayerStateSession $session
        $current=Read-PlayerStatePointer $session
        $session.ExpectedPointerHash=$current.Hash
        $session.Current=$current.Selection
        return $session
    } catch {
        if($null-ne$lock){$lock.Dispose()}
        throw
    }
}

function Read-PlayerState {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Session)
    Assert-PlayerStateSession $Session
    $current=Read-PlayerStatePointer $Session
    if($current.Hash-cne$Session.ExpectedPointerHash){throw 'Player state current pointer changed during the session.'}
    return $current.Selection
}

function Write-PlayerStateNewFile([string]$Path,[byte[]]$Bytes) {
    Assert-PlayerStateNoReparse $Path
    $stream=[IO.File]::Open($Path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try {$stream.Write($Bytes,0,$Bytes.Length);$stream.Flush($true)} finally {$stream.Dispose()}
}

function Copy-PlayerStateNewFile([string]$Source,[string]$Destination,$Expected) {
    Assert-PlayerStateNoReparse $Source
    Assert-PlayerStateNoReparse $Destination
    $inputStream=$null;$outputStream=$null
    try {
        $inputStream=[IO.File]::Open($Source,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
        if($inputStream.Length-ne$Expected.Length){throw 'Player state copy source length changed.'}
        $outputStream=[IO.File]::Open($Destination,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        $inputStream.CopyTo($outputStream);$outputStream.Flush($true)
    } finally {
        if($null-ne$outputStream){$outputStream.Dispose()}
        if($null-ne$inputStream){$inputStream.Dispose()}
    }
    $after=Get-PlayerStateFingerprint $Source
    $copy=Get-PlayerStateFingerprint $Destination
    if($after.Length-ne$Expected.Length-or$after.Sha256-cne$Expected.Sha256-or
       $copy.Length-ne$Expected.Length-or$copy.Sha256-cne$Expected.Sha256){
        throw 'Player state copy source changed or destination hash differs.'
    }
}

function Publish-PlayerState {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Session,[string]$Media='',
          [Parameter(Mandatory)][string]$Pram,[scriptblock]$BeforePublish,[string]$Floppy35='',[string]$Floppy525='')
    Assert-PlayerStateSession $Session
    $schema=Get-PlayerStateSchemaVersion $Session.Identity
    $hasMedia=Test-PlayerStateRole $Session.Identity 'Media'
    $hasFloppy35=Test-PlayerStateRole $Session.Identity 'Floppy35'
    if($hasMedia-ne[bool]$Media-or($schema-eq3)-ne[bool]$Floppy525){throw 'Player state save must provide exactly the media declared by its identity.'}
    if($hasFloppy35-ne[bool]$Floppy35){throw 'Player state save must provide exactly the floppy35 payload declared by its identity.'}
    $expectedPointerHash=$Session.ExpectedPointerHash
    Assert-PlayerStatePointerUnchanged $Session
    $current=Read-PlayerStatePointer $Session
    if($current.Hash-cne$Session.ExpectedPointerHash){throw 'Player state pointer changed before saving.'}
    $mediaSource=$null
    if($hasMedia){$mediaSource=Assert-PlayerStateMedia $Media}
    $pramSource=Get-PlayerStateFingerprint $Pram
    if($pramSource.Length-ne256){throw 'Player PRAM must be exactly 256 bytes.'}
    $floppySource=$null
    if($hasFloppy35){$floppySource=Assert-PlayerStateFloppy35 $Floppy35}
    $floppy525Source=$null
    if($schema-eq3){$floppy525Source=Assert-PlayerStateFloppy525 $Floppy525}
    $generation='generation-'+[guid]::NewGuid().ToString('N')
    $directory=Get-PlayerStateChildPath $Session.Directory $generation
    if([IO.Directory]::Exists($directory)-or[IO.File]::Exists($directory)){throw 'Player generation already exists.'}
    [void][IO.Directory]::CreateDirectory($directory)
    $pramPath=Get-PlayerStateChildPath $directory 'pram.bin'
    $manifestPath=Get-PlayerStateChildPath $directory 'manifest.json'
    if($hasMedia){Copy-PlayerStateNewFile $mediaSource.Path (Get-PlayerStateChildPath $directory 'media.2mg') $mediaSource}
    if($schema-eq3){Copy-PlayerStateNewFile $floppy525Source.Path (Get-PlayerStateChildPath $directory 'floppy525.dsk') $floppy525Source}
    Copy-PlayerStateNewFile $pramSource.Path $pramPath $pramSource
    if($hasFloppy35){
        $floppyPath=Get-PlayerStateChildPath $directory 'floppy35.2mg'
        Copy-PlayerStateNewFile $floppySource.Path $floppyPath $floppySource
    }
    $manifest=[ordered]@{SchemaVersion=$schema;IdentityKey=$Session.Identity.Key.ToUpperInvariant()
        Generation=$generation;CreatedAt=[DateTimeOffset]::Now.ToString('o');Sources=$Session.Identity.Sources
        Media=$(if($hasMedia){[ordered]@{FileName='media.2mg';Length=$mediaSource.Length;Sha256=$mediaSource.Sha256}})
        Pram=[ordered]@{FileName='pram.bin';Length=256;Sha256=$pramSource.Sha256}}
    if(-not$hasMedia){$manifest.Remove('Media')}
    if($schema-eq3){$manifest['Floppy525']=[ordered]@{FileName='floppy525.dsk';Length=$floppy525Source.Length;Sha256=$floppy525Source.Sha256}}
    if($hasFloppy35){$manifest['Floppy35']=[ordered]@{FileName='floppy35.2mg';Length=$floppySource.Length;Sha256=$floppySource.Sha256}}
    $manifestBytes=[Text.UTF8Encoding]::new($false).GetBytes(($manifest|ConvertTo-Json -Depth 8))
    Write-PlayerStateNewFile $manifestPath $manifestBytes
    $manifestHash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($manifestBytes))
    $previousGeneration=$null
    if($null-ne$current.Selection){$previousGeneration=$current.Selection.Generation}
    $candidate=Read-PlayerStateGeneration $Session $generation $manifestHash
    $candidate.PreviousGeneration=$previousGeneration
    if($null-ne$BeforePublish){[void](& $BeforePublish $candidate)}
    # Do not trust a callback, stale caller state, or a changed publication pointer.
    Assert-PlayerStateSession $Session
    if($Session.ExpectedPointerHash-cne$expectedPointerHash){throw 'Player session publication expectation changed.'}
    $candidate=Read-PlayerStateGeneration $Session $generation $manifestHash
    $candidate.PreviousGeneration=$previousGeneration
    $saveSources=@(@($mediaSource,$pramSource,$floppySource,$floppy525Source)|Where-Object {$null-ne$_})
    foreach($source in $saveSources){
        $after=Get-PlayerStateFingerprint $source.Path
        if($after.Length-ne$source.Length-or$after.Sha256-cne$source.Sha256){throw 'Player save source changed before publication.'}
    }
    Assert-PlayerStatePointerUnchanged $Session
    $pointer=[ordered]@{SchemaVersion=$schema;IdentityKey=$Session.Identity.Key.ToUpperInvariant()
        CurrentGeneration=$generation;PreviousGeneration=$candidate.PreviousGeneration;ManifestSha256=$manifestHash}
    $pointerBytes=[Text.UTF8Encoding]::new($false).GetBytes(($pointer|ConvertTo-Json -Depth 4))
    $temporary=Get-PlayerStateChildPath $Session.Directory ('current-'+[guid]::NewGuid().ToString('N')+'.tmp')
    Write-PlayerStateNewFile $temporary $pointerBytes
    Assert-PlayerStateSession $Session
    Assert-PlayerStatePointerUnchanged $Session
    $pointerPath=Get-PlayerStateChildPath $Session.Directory 'current.json'
    if($null-eq$Session.ExpectedPointerHash){[IO.File]::Move($temporary,$pointerPath)}
    else {[IO.File]::Replace($temporary,$pointerPath,[NullString]::Value)}
    $Session.ExpectedPointerHash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($pointerBytes))
    $Session.Current=$candidate
    return $candidate
}

function Close-PlayerStateSession {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Session)
    if($null-ne$Session.Lock){$Session.Lock.Dispose();$Session.Lock=$null}
}
