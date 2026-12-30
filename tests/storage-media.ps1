# Private media preparation and publish-to-new-file helpers. No in-place writes.
#requires -Version 7.0
Set-StrictMode -Version Latest
function Assert-StorageChildPath([string]$Path, [string]$Directory) {
    $full = [IO.Path]::GetFullPath($Path)
    $root = [IO.Path]::GetFullPath($Directory)
    $relative = [IO.Path]::GetRelativePath($root, $full)
    if ([IO.Path]::IsPathRooted($relative) -or $relative -eq '.' -or $relative -eq '..' -or
        $relative.StartsWith('..' + [IO.Path]::DirectorySeparatorChar)) {
        throw 'Storage output must stay inside its work directory.'
    }
    $full
}
function New-StorageMediaCopy {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Source,
          [string]$WorkRoot = (Join-Path (Split-Path -Parent $PSScriptRoot) 'build/storage'),
          [string]$Entry = '', [string]$ExpectedSourceHash = '', [string]$ExpectedImageHash = '')
    $sourcePath = (Resolve-Path -LiteralPath $Source -ErrorAction Stop).Path
    $before = (Get-FileHash -LiteralPath $sourcePath -Algorithm SHA256).Hash
    if ($ExpectedSourceHash -and $before -ne $ExpectedSourceHash) { throw 'Source media fingerprint mismatch.' }
    $rootPath = [IO.Path]::GetFullPath($WorkRoot)
    [void][IO.Directory]::CreateDirectory($rootPath)
    $directory = Assert-StorageChildPath (Join-Path $rootPath ('run-' + [guid]::NewGuid().ToString('N'))) $rootPath
    [void][IO.Directory]::CreateDirectory($directory)
    $copyPath = Assert-StorageChildPath (Join-Path $directory 'base.2mg') $directory
    $archive = $null; $inputStream = $null; $outputStream = $null
    $entryName = $null
    try {
        if ([IO.Path]::GetExtension($sourcePath) -ieq '.zip') {
            $archive = [IO.Compression.ZipFile]::OpenRead($sourcePath)
            $entries = @($archive.Entries | Where-Object {
                if ($Entry) { $_.FullName -ceq $Entry } else { $_.FullName -match '(?i)\.2mg$' }
            })
            if ($entries.Count -ne 1) { throw 'Select exactly one 2IMG entry from the archive.' }
            if ($entries[0].Length -lt 64 -or $entries[0].Length -gt 64MB) { throw 'Media must be 64 bytes through 64 MiB.' }
            $expectedLength = $entries[0].Length
            $entryName = $entries[0].FullName
            $inputStream = $entries[0].Open()
        } else {
            $length = (Get-Item -LiteralPath $sourcePath).Length
            if ($length -lt 64 -or $length -gt 64MB) { throw 'Media must be 64 bytes through 64 MiB.' }
            $expectedLength = $length
            $inputStream = [IO.File]::OpenRead($sourcePath)
        }
        $outputStream = [IO.File]::Open($copyPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        $buffer = [byte[]]::new(81920)
        [long]$written = 0
        while (($read = $inputStream.Read($buffer, 0, $buffer.Length)) -gt 0) {
            $written += $read
            if ($written -gt 64MB) { throw 'Expanded media exceeds the supported size.' }
            $outputStream.Write($buffer, 0, $read)
        }
        if ($written -ne $expectedLength) { throw 'Media length changed during preparation.' }
    } finally {
        if ($outputStream) { $outputStream.Dispose() }
        if ($inputStream) { $inputStream.Dispose() }
        if ($archive) { $archive.Dispose() }
    }
    $after = (Get-FileHash -LiteralPath $sourcePath -Algorithm SHA256).Hash
    $imageHash = (Get-FileHash -LiteralPath $copyPath -Algorithm SHA256).Hash
    if ($before -ne $after) { throw 'Source media changed during preparation.' }
    if ($ExpectedImageHash -and $imageHash -ne $ExpectedImageHash) { throw 'Prepared image fingerprint mismatch.' }
    [pscustomobject]@{ Source=$sourcePath; SourceSha256=$before; Entry=$entryName;
        Image=$copyPath; ImageSha256=$imageHash; Length=(Get-Item -LiteralPath $copyPath).Length;
        WorkDirectory=$directory }
}
function New-StorageExportReservation {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$WorkDirectory, [string]$FileName = '')
    $directory = [IO.Path]::GetFullPath($WorkDirectory)
    [void][IO.Directory]::CreateDirectory($directory)
    if (-not $FileName) { $FileName = 'export-' + [guid]::NewGuid().ToString('N') + '.2mg' }
    $destination = Assert-StorageChildPath (Join-Path $directory $FileName) $directory
    if ([IO.File]::Exists($destination) -or [IO.Directory]::Exists($destination)) { throw 'Export destination already exists.' }
    $temporary = Assert-StorageChildPath (Join-Path $directory ('export-' + [guid]::NewGuid().ToString('N') + '.part')) $directory
    $stream = [IO.File]::Open($temporary, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
    $stream.Dispose()
    [pscustomobject]@{ WorkDirectory=$directory; Temporary=$temporary; Destination=$destination }
}
function Complete-StorageExport {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Reservation, [Parameter(Mandatory)][long]$ExpectedLength)
    $temporary = Assert-StorageChildPath $Reservation.Temporary $Reservation.WorkDirectory
    $destination = Assert-StorageChildPath $Reservation.Destination $Reservation.WorkDirectory
    if ([IO.Path]::GetFileName($temporary) -notmatch '^export-[a-f0-9]{32}\.part$') { throw 'Invalid export reservation.' }
    if ((Get-Item -LiteralPath $temporary -ErrorAction Stop).Length -ne $ExpectedLength) { throw 'Incomplete media export.' }
    # Two-argument Move never replaces an existing destination, including a race.
    [IO.File]::Move($temporary, $destination)
    [pscustomobject]@{ Image=$destination; Length=$ExpectedLength;
        Sha256=(Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash }
}
