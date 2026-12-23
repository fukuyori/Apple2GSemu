#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma = '', [string]$Image = '',
      [ValidateRange(32,1024)][int]$MemoryMiB = 128,
      [ValidateRange(1,180)][int]$TimeoutSeconds = 60)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Sigma) { $Sigma = Join-Path $root 'build/sigma-release/bin/sigma.exe' }
$exe = (Get-Command $Sigma -ErrorAction Stop).Source
$work = Join-Path $root ('build/media-test/' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
function Set-U16([byte[]]$Bytes, [int]$Offset, [uint16]$Value) { [BitConverter]::GetBytes($Value).CopyTo($Bytes,$Offset) }
function Set-U32([byte[]]$Bytes, [int]$Offset, [uint32]$Value) { [BitConverter]::GetBytes($Value).CopyTo($Bytes,$Offset) }
function New-Image([int]$Blocks = 3, [int]$Offset = 64, [bool]$Locked = $false, [bool]$Metadata = $false) {
    $tail = if ($Metadata) { 12 } else { 0 }
    $bytes = [byte[]]::new($Offset + $Blocks * 512 + $tail)
    [Text.Encoding]::ASCII.GetBytes('2IMGTEST').CopyTo($bytes,0)
    Set-U16 $bytes 8 64; Set-U16 $bytes 10 1; Set-U32 $bytes 12 1
    Set-U32 $bytes 16 $(if ($Locked) { [uint32]2147483648 } else { [uint32]0 })
    Set-U32 $bytes 20 $Blocks; Set-U32 $bytes 24 $Offset; Set-U32 $bytes 28 ($Blocks*512)
    for ($block=0; $block -lt $Blocks; $block++) {
        for ($i=0; $i -lt 512; $i++) { $bytes[$Offset+$block*512+$i] = ($block*37+$i*7+3) -band 255 }
    }
    if ($Metadata) {
        Set-U32 $bytes 32 ($Offset+$Blocks*512); Set-U32 $bytes 36 5
        Set-U32 $bytes 40 ($Offset+$Blocks*512+5); Set-U32 $bytes 44 7
        [Text.Encoding]::ASCII.GetBytes('note!creator').CopyTo($bytes,$Offset+$Blocks*512)
    }
    return ,$bytes
}
$fixtures = [Collections.Generic.List[string]]::new()
function Save-Fixture([string]$Name, [byte[]]$Bytes) {
    $path=Join-Path $work $Name; [IO.File]::WriteAllBytes($path,$Bytes); $fixtures.Add($path); return $path.Replace('\','/')
}
$good = New-Image
$goodPath = Save-Fixture 'good.2mg' $good
$lockedPath = Save-Fixture 'locked.2mg' (New-Image -Locked $true)
$metadataPath = Save-Fixture 'metadata.2mg' (New-Image -Offset 128 -Metadata $true)
$v0 = New-Image -Offset 128 -Metadata $true; Set-U16 $v0 10 0
$version0Path = Save-Fixture 'version0.2mg' $v0
$invalidNames = [Collections.Generic.List[string]]::new()
$invalidNames.Add((Save-Fixture 'short-header.2mg' ([byte[]]::new(16))))
foreach ($case in @('magic','header52','version','format0','zero-blocks','count','before-header','past-eof','comment-before-data','comment-past-eof','creator-before-comment','reserved')) {
    $bytes = [byte[]]$good.Clone()
    switch ($case) {
        magic { $bytes[0]=0 }
        header52 { Set-U16 $bytes 8 52 }
        version { Set-U16 $bytes 10 2 }
        format0 { Set-U32 $bytes 12 0 }
        zero-blocks { Set-U32 $bytes 20 0 }
        count { Set-U32 $bytes 20 4 }
        before-header { Set-U32 $bytes 24 32 }
        past-eof { Set-U32 $bytes 24 128 }
        comment-before-data { Set-U32 $bytes 32 64; Set-U32 $bytes 36 1 }
        comment-past-eof { Set-U32 $bytes 32 $bytes.Length; Set-U32 $bytes 36 1 }
        creator-before-comment { Set-U32 $bytes 40 64; Set-U32 $bytes 44 1 }
        reserved { $bytes[63]=1 }
    }
    $invalidNames.Add((Save-Fixture ($case+'.2mg') $bytes))
}
$overlap=New-Image -Offset 128 -Metadata $true
Set-U32 $overlap 40 1668
$invalidNames.Add((Save-Fixture 'metadata-overlap.2mg' $overlap))
$oversizePath=Join-Path $work 'over-limit.2mg'
$oversize=[IO.File]::Open($oversizePath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
try { $oversize.Write($good,0,$good.Length); $oversize.SetLength(67108865) } finally { $oversize.Dispose() }
$fixtures.Add($oversizePath); $invalidNames.Add($oversizePath.Replace('\','/'))
$realSetup = ': MT-REAL ;' 
if ($Image) {
    $imagePath = (Resolve-Path -LiteralPath $Image).Path
    if ($imagePath -match '["\r\n]') { throw 'Media path cannot contain quotes or newlines.' }
    if ((Get-FileHash -LiteralPath $imagePath).Hash -ne '0987514DF50A66EDA2F9DCB1256FCDC9F49238F3A6CDDA0F1E703D6B85D500AF') { throw 'The optional image must be the selected original work copy.' }
    $real = [IO.File]::ReadAllBytes($imagePath)
    if ([BitConverter]::ToUInt32($real,20) -ne 65534) { throw 'Unexpected work-copy capacity.' }
    $first = Save-Fixture 'real-first.bin' $real[64..575]
    $lastOffset=64+65533*512
    $last = Save-Fixture 'real-last.bin' $real[$lastOffset..($lastOffset+511)]
    $fixtures.Add($imagePath)
    $realSetup = @"
: MT-REAL
 S" $($imagePath.Replace('\','/'))" GS-MEDIA-MOUNT GS-MEDIA-BLOCKS @ 65534 MT=
 S" $first" MT-EXPECTED-FILE 0 MT-BUFFER GS-MEDIA-READ 0 MT= MT-COMPARE-EXPECTED
 S" $last" MT-EXPECTED-FILE 65533 MT-BUFFER GS-MEDIA-READ 0 MT= MT-COMPARE-EXPECTED
 MT-PATTERN 65533 MT-WRITE-BUFFER GS-MEDIA-WRITE 0 MT= GS-MEDIA-DIRTY @ 1 MT=
 65533 MT-BUFFER GS-MEDIA-READ 0 MT= MT-COMPARE-PATTERN
 S" $first" MT-EXPECTED-FILE 0 MT-BUFFER GS-MEDIA-READ 0 MT= MT-COMPARE-EXPECTED
 S" $last" MT-EXPECTED-FILE
 512 0 DO GS-MEDIA-BASE @ 64 + 65533 512 * + I + C@ MT-EXPECTED I + C@ MT= LOOP
 65534 MT-BUFFER GS-MEDIA-READ 2 MT= GS-MEDIA-DIRTY @ 1 MT=
 GS-MEDIA-UNMOUNT ;
"@
}
$exportPath=Join-Path $work 'export.2mg'
$handle=[IO.File]::Open($exportPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None); $handle.Dispose()
$readonlyPath=Join-Path $work 'readonly-export-probe.2mg'
$probe=[IO.File]::Open($readonlyPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None); $probe.Dispose()
$fixtures.Add($readonlyPath)
$program=Join-Path $work 'run.fs'
$invalidCalls=($invalidNames | ForEach-Object { " S`" $_`" MT-BAD-MOUNT" }) -join "`n"
$forth=@"
INCLUDE src/apple2gs.fs ALSO GS DEFINITIONS DECIMAL
: MT-GOOD S" $goodPath" GS-MEDIA-MOUNT ;
: MT-LOCKED S" $lockedPath" GS-MEDIA-MOUNT ;
: MT-METADATA S" $metadataPath" GS-MEDIA-MOUNT ;
: MT-V0 S" $version0Path" GS-MEDIA-MOUNT ;
: MT-MISSING S" $($work.Replace('\','/'))/missing.2mg" GS-MEDIA-MOUNT ;
INCLUDE tests/media.fs
: MT-INVALIDS
$invalidCalls
 ;
: MT-EXPORT S" $($exportPath.Replace('\','/'))" W/O BIN OPEN-FILE THROW MT-FILE !
 MT-FILE @ GS-MEDIA-EXPORT-TO 0 MT= MT-FILE @ CLOSE-FILE THROW ;
: MT-EXPORT-READONLY S" $($readonlyPath.Replace('\','/'))" R/O BIN OPEN-FILE THROW MT-FILE !
 MT-FILE @ GS-MEDIA-EXPORT-TO 5 MT= MT-FILE @ CLOSE-FILE THROW
 GS-MEDIA-DIRTY @ 1 MT= GS-MEDIA-LAST-IOR @ 0<> TRUE MT= ;
$realSetup
: MT-RUN
 MT-NO-MEDIA MT-BASIC MT-COW MT-BOUNDS MT-LOCK MT-VERSION0 MT-FAILURES MT-INVALIDS
 MT-METADATA MT-EXPORT-PREP MT-V0 MT-EXPORT-PREP MT-EXPORT-READONLY MT-EXPORT MT-SNAPSHOT-CHECK
 GS-MEDIA-UNMOUNT MT-REAL
 DEPTH 0 MT= ." MEDIA-CHECKS " MT-CHECKS @ . CR ." MEDIA-PASS" CR ;
MT-RUN BYE
"@
[IO.File]::WriteAllText($program,$forth)
$oomProgram=$null
if ($Image) {
    $oomProgram=Join-Path $work 'oom.fs'
    $oomBody=@"
VARIABLE MT-BIG VARIABLE MT-FILL-COUNT VARIABLE MT-FILL-FAILED
CREATE MT-FILL-POINTERS 128 CELLS ALLOT
: MT-OOM-MOUNT S" $($imagePath.Replace('\','/'))" GS-MEDIA-MOUNT ;
: MT-OOM
 MT-GOOD MT-PATTERN 1 MT-WRITE-BUFFER GS-MEDIA-WRITE 0 MT=
 GS-MEDIA-BASE @ MT-OLD-BASE !
 ['] MT-OOM-MOUNT CATCH GS-MEDIA-NO-MEMORY MT= MT-PRESERVED
 33546240 ALLOCATE 0 MT= MT-BIG !
 0 MT-FILL-COUNT ! FALSE MT-FILL-FAILED !
 128 0 DO 512 ALLOCATE DUP IF 2DROP TRUE MT-FILL-FAILED ! LEAVE THEN DROP
  MT-FILL-POINTERS MT-FILL-COUNT @ CELLS + ! 1 MT-FILL-COUNT +! LOOP
 MT-FILL-FAILED @ TRUE MT=
 2 MT-WRITE-BUFFER GS-MEDIA-WRITE 4 MT= GS-MEDIA-DIRTY @ 1 MT=
 1 MT-BUFFER GS-MEDIA-READ 0 MT= MT-COMPARE-PATTERN
 MT-FILL-COUNT @ 0 DO MT-FILL-POINTERS I CELLS + @ FREE 0 MT= LOOP
 MT-BIG @ FREE 0 MT= GS-MEDIA-UNMOUNT
 DEPTH 0 MT= ." MEDIA-OOM-CHECKS " MT-CHECKS @ . CR ." MEDIA-OOM-PASS" CR ;
MT-OOM BYE
"@
    [IO.File]::WriteAllText($oomProgram,$forth.Replace('MT-RUN BYE',$oomBody))
}
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/media.fs'),$PSCommandPath,$program,$exe
$files+=@($fixtures | ForEach-Object {Get-Item -LiteralPath $_})
if ($oomProgram) { $files+=Get-Item $oomProgram }
function Get-MediaFingerprints {
    @($files | Sort-Object FullName | ForEach-Object { [ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash} })
}
$before=@(Get-MediaFingerprints)
$info=[Diagnostics.ProcessStartInfo]::new(); $info.FileName=$exe; $info.WorkingDirectory=$root
$info.UseShellExecute=$false; $info.CreateNoWindow=$true; $info.RedirectStandardOutput=$true; $info.RedirectStandardError=$true
$info.ArgumentList.Add("-m${MemoryMiB}M"); $info.ArgumentList.Add($program)
$p=[Diagnostics.Process]::new(); $p.StartInfo=$info
try {
    [void]$p.Start(); $outTask=$p.StandardOutput.ReadToEndAsync(); $errTask=$p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit($TimeoutSeconds*1000)) { $p.Kill($true); $p.WaitForExit(); throw 'Media test timed out.' }
    $stdout=$outTask.GetAwaiter().GetResult(); $stderr=$errTask.GetAwaiter().GetResult()
    [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
    $oomOutput=$null
    if ($oomProgram) {
        $oomInfo=[Diagnostics.ProcessStartInfo]::new(); $oomInfo.FileName=$exe; $oomInfo.WorkingDirectory=$root
        $oomInfo.UseShellExecute=$false; $oomInfo.CreateNoWindow=$true; $oomInfo.RedirectStandardOutput=$true; $oomInfo.RedirectStandardError=$true
        $oomInfo.ArgumentList.Add('-m32M'); $oomInfo.ArgumentList.Add($oomProgram)
        $oomProcess=[Diagnostics.Process]::new(); $oomProcess.StartInfo=$oomInfo
        try {
            [void]$oomProcess.Start(); $oomOut=$oomProcess.StandardOutput.ReadToEndAsync(); $oomErr=$oomProcess.StandardError.ReadToEndAsync()
            if (-not $oomProcess.WaitForExit($TimeoutSeconds*1000)) { $oomProcess.Kill($true); $oomProcess.WaitForExit(); throw 'Media allocation failure test timed out.' }
            $oomOutput=$oomOut.GetAwaiter().GetResult(); $oomErrors=$oomErr.GetAwaiter().GetResult()
            [IO.File]::WriteAllText((Join-Path $work 'oom.log'),$oomOutput)
            if ($oomProcess.ExitCode -ne 0 -or $oomErrors.Trim() -or -not $oomOutput.Contains('MEDIA-OOM-PASS')) { throw "Media allocation failure test failed: $oomOutput $oomErrors" }
        } finally { $oomProcess.Dispose() }
    }
    $after=@(Get-MediaFingerprints)
    if (($before|ConvertTo-Json -Depth 4 -Compress) -ne ($after|ConvertTo-Json -Depth 4 -Compress)) { throw 'Media test inputs changed during execution.' }
    if ($p.ExitCode -ne 0 -or $stderr.Trim() -or -not $stdout.Contains('MEDIA-PASS')) { throw "Media test failed: $stdout $stderr" }
    $exported=[IO.File]::ReadAllBytes($exportPath)
    $expected=New-Image -Offset 128 -Metadata $true; Set-U16 $expected 10 0
    for($i=0; $i -lt 512; $i++){ $expected[128+512+$i]=($i*11+85)-band 255 }
    if ($exported.Length -ne $expected.Length) { throw 'Wrong export length.' }
    for($i=0; $i -lt $expected.Length; $i++){ if($exported[$i] -ne $expected[$i]){ throw "Export differs at offset $i." } }
    [ordered]@{sigma=$exe;sigmaSha256=(Get-FileHash $exe).Hash;memoryMiB=$MemoryMiB;fingerprintsMatch=$true;optionalOriginalCopy=[bool]$Image;allocationFailureOutput=$oomOutput;output=$stdout.Trim();work=$work}|ConvertTo-Json
} finally { $p.Dispose() }
