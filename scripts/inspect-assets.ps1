[CmdletBinding()]
param([string]$Root = (Split-Path -Parent $PSScriptRoot))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
function Get-Digest([byte[]]$Bytes, [string]$Algorithm) {
    $hasher = [System.Security.Cryptography.HashAlgorithm]::Create($Algorithm)
    try { return ([BitConverter]::ToString($hasher.ComputeHash($Bytes))).Replace('-', '') }
    finally { $hasher.Dispose() }
}
function Read-ProDosDirectory([byte[]]$Image, [int]$DataOffset, [int]$BlockCount, [int]$FirstBlock, [string]$Path, [int]$Depth, [System.Collections.Generic.HashSet[int]]$Seen) {
    if ($Depth -gt 12) { throw 'Directory depth limit exceeded.' }
    $directoryHeader = $DataOffset + $FirstBlock * 512 + 4
    if ($FirstBlock -ge $BlockCount -or $Image[$directoryHeader + 31] -ne 39 -or $Image[$directoryHeader + 32] -ne 13) { throw 'Unsupported directory layout.' }
    $block = $FirstBlock
    $first = $true
    while ($block -ne 0) {
        if ($block -ge $BlockCount -or -not $Seen.Add($block)) { throw 'Invalid or repeated directory block.' }
        $base = $DataOffset + $block * 512
        for ($slot = 0; $slot -lt 13; $slot++) {
            if ($first -and $slot -eq 0) { continue }
            $pos = $base + 4 + $slot * 39
            $kind = $Image[$pos] -shr 4
            $nameLength = $Image[$pos] -band 15
            if ($kind -eq 0) { continue }
            $name = [Text.Encoding]::ASCII.GetString($Image, $pos + 1, $nameLength)
            $filePath = "$Path/$name"
            $key = [BitConverter]::ToUInt16($Image, $pos + 17)
            $eof = [int]$Image[$pos + 21] + ([int]$Image[$pos + 22] -shl 8) + ([int]$Image[$pos + 23] -shl 16)
            [pscustomobject]@{ Path=$filePath; StorageType=$kind; FileType=('{0:X2}' -f $Image[$pos + 16]); KeyBlock=$key; Length=$eof }
            if ($kind -eq 13) { Read-ProDosDirectory $Image $DataOffset $BlockCount $key $filePath ($Depth + 1) $Seen }
        }
        $block = [BitConverter]::ToUInt16($Image, $base + 2)
        $first = $false
    }
}
$roms = @(Get-ChildItem -LiteralPath (Join-Path $Root 'roms') -File | ForEach-Object {
    $bytes = [IO.File]::ReadAllBytes($_.FullName)
    $sha1 = Get-Digest $bytes 'SHA1'
    [pscustomobject]@{ Name=$_.Name; Length=$bytes.Length; SHA1=$sha1; SHA256=(Get-Digest $bytes 'SHA256'); Identification=$(if ($sha1 -eq 'E4FC7560B69D062CB2DA5B1FFBE11CD1CA03CC37') { 'ROM 01 / 342-0077-B (MAME SHA1 match)' } else { 'Not identified by this script' }) }
})
$media = @(Get-ChildItem -LiteralPath (Join-Path $Root 'disks') -File -Filter '*.zip' | Where-Object { $_.Name -match '^System |^gs-os\.zip$' } | ForEach-Object {
    $archiveFile = $_
    $archive = [IO.Compression.ZipFile]::OpenRead($_.FullName)
    try {
        foreach ($entry in $archive.Entries) {
            if ($entry.FullName -notmatch '\.2mg$') { continue }
            if ($entry.Length -gt 64MB) { throw 'Image exceeds inspection size limit.' }
            $stream = $entry.Open()
            $memory = New-Object IO.MemoryStream
            try { $stream.CopyTo($memory); $image = $memory.ToArray() } finally { $stream.Dispose(); $memory.Dispose() }
            if ($image.Length -lt 64 -or [Text.Encoding]::ASCII.GetString($image,0,4) -ne '2IMG') { throw 'Invalid 2IMG header.' }
            $offset = [BitConverter]::ToUInt32($image,24)
            $length = [BitConverter]::ToUInt32($image,28)
            $blocks = [BitConverter]::ToUInt32($image,20)
            $format = [BitConverter]::ToUInt32($image,12)
            if ($offset -lt 64 -or $blocks -lt 5 -or [long]$offset + $length -gt $image.Length -or $length -ne [long]$blocks * 512) { throw 'Invalid 2IMG data bounds.' }
            $files = @()
            $volume = $null
            $directoryError = $null
            if ($format -eq 1) {
                $header = [int]$offset + 1028
                if (($image[$header] -shr 4) -eq 15) {
                    $volume = [Text.Encoding]::ASCII.GetString($image,$header+1,($image[$header] -band 15))
                    try { $files = @(Read-ProDosDirectory $image $offset $blocks 2 $volume 0 (New-Object 'System.Collections.Generic.HashSet[int]')) }
                    catch { $directoryError = $_.Exception.Message }
                }
            }
            [pscustomobject]@{ Archive=$archiveFile.Name; ArchiveSHA256=(Get-FileHash -LiteralPath $archiveFile.FullName -Algorithm SHA256).Hash; Entry=$entry.FullName; Length=$image.Length; SHA256=(Get-Digest $image 'SHA256'); Format=$format; Blocks=$blocks; DataOffset=$offset; DataLength=$length; Volume=$volume; DirectoryError=$directoryError; Files=$files }
        }
    } finally { $archive.Dispose() }
})
[pscustomobject]@{ ROMs=$roms; Media=$media } | ConvertTo-Json -Depth 8
