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

function Get-PlayerStateIdentityKey($Sources) {
    $canonical=[ordered]@{}
    foreach($name in @('Rom','McuRom','Media','Pram')){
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
          [Parameter(Mandatory)][string]$MediaPath,[Parameter(Mandatory)][string]$PramPath)
    $sources=[pscustomobject][ordered]@{
        Rom=(Get-PlayerStateFingerprint $RomPath)
        McuRom=(Get-PlayerStateFingerprint $McuPath)
        Media=(Get-PlayerStateFingerprint $MediaPath)
        Pram=(Get-PlayerStateFingerprint $PramPath)
    }
    if($sources.Pram.Length-ne256){throw 'Player PRAM must be exactly 256 bytes.'}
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

function Assert-PlayerStateSchema($Value) {
    if($null-eq$Value-or-not($Value.SchemaVersion-is[int]-or$Value.SchemaVersion-is[long])-or
       $Value.SchemaVersion-ne1){throw 'Unsupported player state schema.'}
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
    Assert-PlayerStateSchema $manifest
    if($manifest.IdentityKey-cne$Session.Identity.Key.ToUpperInvariant()-or$manifest.Generation-cne$Generation-or
       (Get-PlayerStateIdentityKey $manifest.Sources)-cne$Session.Identity.Key.ToUpperInvariant()){
        throw 'Player state manifest identity or generation mismatch.'
    }
    if($manifest.Media.FileName-cne'media.2mg'-or$manifest.Pram.FileName-cne'pram.bin'-or
       $manifest.Media.Sha256-cnotmatch'^[a-fA-F0-9]{64}$'-or
       $manifest.Pram.Sha256-cnotmatch'^[a-fA-F0-9]{64}$'-or$manifest.Pram.Length-ne256){
        throw 'Invalid player state payload metadata.'
    }
    $mediaPath=Get-PlayerStateChildPath $directory 'media.2mg'
    $pramPath=Get-PlayerStateChildPath $directory 'pram.bin'
    $media=Assert-PlayerStateMedia $mediaPath
    $pram=Get-PlayerStateFingerprint $pramPath
    if($media.Length-ne$manifest.Media.Length-or$media.Sha256-cne$manifest.Media.Sha256.ToUpperInvariant()-or
       $pram.Length-ne256-or$pram.Sha256-cne$manifest.Pram.Sha256.ToUpperInvariant()){
        throw 'Player state payload size or hash mismatch.'
    }
    return [pscustomobject]@{Generation=$Generation;PreviousGeneration=$null;Directory=$directory
        Media=$mediaPath;Pram=$pramPath;Manifest=$manifestPath
        MediaSha256=$media.Sha256;PramSha256=$pram.Sha256;ManifestSha256=$json.Hash}
}

function Read-PlayerStatePointer($Session) {
    $path=Get-PlayerStateChildPath $Session.Directory 'current.json'
    if(-not[IO.File]::Exists($path)){
        if([IO.Directory]::Exists($path)){throw 'Player state pointer is a directory.'}
        return [pscustomobject]@{Hash=$null;Selection=$null}
    }
    $json=Read-PlayerStateJson $path
    $pointer=$json.Value
    Assert-PlayerStateSchema $pointer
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
    foreach($name in @('Rom','McuRom','Media','Pram')){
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
    param([Parameter(Mandatory)]$Session,[Parameter(Mandatory)][string]$Media,
          [Parameter(Mandatory)][string]$Pram,[scriptblock]$BeforePublish)
    Assert-PlayerStateSession $Session
    $expectedPointerHash=$Session.ExpectedPointerHash
    Assert-PlayerStatePointerUnchanged $Session
    $current=Read-PlayerStatePointer $Session
    if($current.Hash-cne$Session.ExpectedPointerHash){throw 'Player state pointer changed before saving.'}
    $mediaSource=Assert-PlayerStateMedia $Media
    $pramSource=Get-PlayerStateFingerprint $Pram
    if($pramSource.Length-ne256){throw 'Player PRAM must be exactly 256 bytes.'}
    $generation='generation-'+[guid]::NewGuid().ToString('N')
    $directory=Get-PlayerStateChildPath $Session.Directory $generation
    if([IO.Directory]::Exists($directory)-or[IO.File]::Exists($directory)){throw 'Player generation already exists.'}
    [void][IO.Directory]::CreateDirectory($directory)
    $mediaPath=Get-PlayerStateChildPath $directory 'media.2mg'
    $pramPath=Get-PlayerStateChildPath $directory 'pram.bin'
    $manifestPath=Get-PlayerStateChildPath $directory 'manifest.json'
    Copy-PlayerStateNewFile $mediaSource.Path $mediaPath $mediaSource
    Copy-PlayerStateNewFile $pramSource.Path $pramPath $pramSource
    $manifest=[ordered]@{SchemaVersion=1;IdentityKey=$Session.Identity.Key.ToUpperInvariant()
        Generation=$generation;CreatedAt=[DateTimeOffset]::Now.ToString('o');Sources=$Session.Identity.Sources
        Media=[ordered]@{FileName='media.2mg';Length=$mediaSource.Length;Sha256=$mediaSource.Sha256}
        Pram=[ordered]@{FileName='pram.bin';Length=256;Sha256=$pramSource.Sha256}}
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
    foreach($source in @($mediaSource,$pramSource)){
        $after=Get-PlayerStateFingerprint $source.Path
        if($after.Length-ne$source.Length-or$after.Sha256-cne$source.Sha256){throw 'Player save source changed before publication.'}
    }
    Assert-PlayerStatePointerUnchanged $Session
    $pointer=[ordered]@{SchemaVersion=1;IdentityKey=$Session.Identity.Key.ToUpperInvariant()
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
