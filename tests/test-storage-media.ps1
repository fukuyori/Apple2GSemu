#requires -Version 7.0
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'storage-media.ps1')
$workspace = Split-Path -Parent $PSScriptRoot
$work = Join-Path $workspace ('build/storage-helper-test/' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$checks = 0
function Check([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
    $script:checks++
}
function Reject([scriptblock]$Action, [string]$Message) {
    $failed = $false
    try { & $Action | Out-Null } catch { $failed = $true }
    Check $failed $Message
}
$source = Join-Path $work 'input.2mg'
$bytes = [byte[]]::new(576)
[Text.Encoding]::ASCII.GetBytes('2IMG').CopyTo($bytes, 0)
[BitConverter]::GetBytes([uint16]64).CopyTo($bytes, 8)
[BitConverter]::GetBytes([uint16]1).CopyTo($bytes, 10)
[BitConverter]::GetBytes([uint32]1).CopyTo($bytes, 12)
[BitConverter]::GetBytes([uint32]1).CopyTo($bytes, 20)
[BitConverter]::GetBytes([uint32]64).CopyTo($bytes, 24)
[BitConverter]::GetBytes([uint32]512).CopyTo($bytes, 28)
for ($i=64; $i-lt$bytes.Length; $i++) { $bytes[$i]=[byte]($i-band255) }
[IO.File]::WriteAllBytes($source, $bytes)
$hash = (Get-FileHash -LiteralPath $source).Hash
$copy = New-StorageMediaCopy -Source $source -WorkRoot (Join-Path $work 'copies') -ExpectedImageHash $hash
Check ($copy.ImageSha256 -eq $hash) 'Raw copy changed bytes.'
Check ($copy.SourceSha256 -eq $hash) 'Wrong original fingerprint.'
Check ($copy.Image -ne $source) 'Copy reused original path.'
Reject { New-StorageMediaCopy -Source $source -WorkRoot $work -ExpectedSourceHash ('0'*64) } 'Wrong source hash accepted.'
$archivePath = Join-Path $work 'traversal.zip'
$archive = [IO.Compression.ZipFile]::Open($archivePath, [IO.Compression.ZipArchiveMode]::Create)
try {
    $entry = $archive.CreateEntry('../../escape.2mg')
    $stream = $entry.Open()
    try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Dispose() }
} finally { $archive.Dispose() }
$zipCopy = New-StorageMediaCopy -Source $archivePath -WorkRoot (Join-Path $work 'zip-copies')
Check ($zipCopy.ImageSha256 -eq $hash) 'ZIP copy changed payload.'
Check ([IO.Path]::GetFileName($zipCopy.Image) -eq 'base.2mg') 'ZIP entry controlled output path.'
Check (-not (Test-Path -LiteralPath (Join-Path $work 'escape.2mg'))) 'ZIP entry escaped work directory.'
$reservation = New-StorageExportReservation -WorkDirectory $work -FileName 'saved.2mg'
Check ((Get-Item -LiteralPath $reservation.Temporary).Length -eq 0) 'New export is not empty.'
[IO.File]::WriteAllBytes($reservation.Temporary, $bytes)
$export = Complete-StorageExport -Reservation $reservation -ExpectedLength $bytes.Length
Check ($export.Sha256 -eq $hash) 'Published export changed bytes.'
Check (-not (Test-Path -LiteralPath $reservation.Temporary)) 'Published temporary still exists.'
Reject { New-StorageExportReservation -WorkDirectory $work -FileName 'saved.2mg' } 'Existing export accepted.'
Reject { New-StorageExportReservation -WorkDirectory $work -FileName '../escape.2mg' } 'Export path escaped work directory.'
$collision = New-StorageExportReservation -WorkDirectory $work -FileName 'collision.2mg'
[IO.File]::WriteAllBytes($collision.Temporary, $bytes)
[IO.File]::WriteAllBytes($collision.Destination, [byte[]](1,2,3))
$collisionHash = (Get-FileHash -LiteralPath $collision.Destination).Hash
Reject { Complete-StorageExport -Reservation $collision -ExpectedLength $bytes.Length } 'Export race replaced a file.'
Check ((Get-FileHash -LiteralPath $collision.Destination).Hash -eq $collisionHash) 'Existing file changed during collision.'
$short = New-StorageExportReservation -WorkDirectory $work
Reject { Complete-StorageExport -Reservation $short -ExpectedLength $bytes.Length } 'Incomplete export published.'
Check ((Get-FileHash -LiteralPath $source).Hash -eq $hash) 'Original media changed.'
[ordered]@{checks=$checks;result='STORAGE-MEDIA-HELPER-PASS';work=$work}|ConvertTo-Json
