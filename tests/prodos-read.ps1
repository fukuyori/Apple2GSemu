# Read-only ProDOS inspection. Dot-sourcing defines functions only.
# Layouts: ProDOS 8 Technical Reference Appendix B; pinned CiderPress ProDOS.cpp.
# Independent implementation; no filesystem repair or guest-file write API.
#requires -Version 7.0

function Get-ProDosU16([byte[]]$Bytes,[int]$At){[int]$Bytes[$At]+([int]$Bytes[$At+1]-shl8)}
function Get-ProDosU24([byte[]]$Bytes,[int]$At){[int]$Bytes[$At]+([int]$Bytes[$At+1]-shl8)+([int]$Bytes[$At+2]-shl16)}
function Get-ProDosU32([byte[]]$Bytes,[int]$At){[long](Get-ProDosU16 $Bytes $At)+([long](Get-ProDosU16 $Bytes ($At+2))-shl16)}
function Get-ProDosBytesHash([byte[]]$Bytes){[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes))}
function Assert-ProDosNoReparse([string]$Path){
    $probe=[IO.Path]::GetFullPath($Path)
    while($probe){
        if(([IO.File]::GetAttributes($probe)-band[IO.FileAttributes]::ReparsePoint)-ne0){throw 'ProDOS input paths cannot contain reparse points.'}
        $next=[IO.Path]::GetDirectoryName($probe);if($next-eq$probe){break};$probe=$next
    }
}
function Get-ProDosName([byte[]]$Bytes,[int]$At){
    $length=$Bytes[$At]-band15
    if($length-lt1-or$length-gt15){throw 'ProDOS name length is invalid.'}
    $name=[Text.Encoding]::ASCII.GetString($Bytes,$At+1,$length)
    if($name-cnotmatch'^[A-Z][A-Z0-9.]{0,14}$'){throw "Unsupported ProDOS on-disk name: $name"}
    $name
}
function Get-ProDosBlockOffset($Context,[int]$Block){
    if($Block-lt0-or$Block-ge$Context.BlockCount){throw "ProDOS block is outside the volume: $Block"}
    [int]($Context.DataOffset+[long]$Block*512)
}
function Add-ProDosBlockOwner($Context,[int]$Block,[string]$Owner){
    [void](Get-ProDosBlockOffset $Context $Block)
    if($Context.Owners[$Block]){throw "ProDOS block cross-link at $Block ($Owner / $($Context.Owners[$Block]))."}
    $Context.Owners[$Block]=$Owner
}
function Get-ProDosIndexPointer($Context,[int]$Block,[int]$Index){
    $at=Get-ProDosBlockOffset $Context $Block
    [int]$Context.Bytes[$at+$Index]+([int]$Context.Bytes[$at+256+$Index]-shl8)
}
function Read-ProDosForkInternal($Context,[int]$Kind,[int]$Key,[int]$BlocksUsed,[int]$Eof,[string]$Owner){
    if($Kind-notin@(1,2,3)){throw "Unsupported ProDOS fork storage type $Kind ($Owner)."}
    if($Key-lt2){throw "ProDOS fork has no allocated key block: $Owner"}
    $allocated=[Collections.Generic.List[int]]::new();$indices=[Collections.Generic.List[int]]::new()
    Add-ProDosBlockOwner $Context $Key ($Owner+':key');$allocated.Add($Key)
    $capacity=if($Kind-eq1){1}elseif($Kind-eq2){256}else{32768}
    if($Eof-gt$capacity*512){throw "ProDOS fork EOF exceeds its storage type capacity: $Owner"}
    $map=[int[]]::new($capacity)
    if($Kind-eq1){$map[0]=$Key}
    elseif($Kind-eq2){
        $indices.Add($Key)
        for($i=0;$i-lt256;$i++){
            $block=Get-ProDosIndexPointer $Context $Key $i;$map[$i]=$block
            if($block){Add-ProDosBlockOwner $Context $block ($Owner+':data');$allocated.Add($block)}
        }
    }else{
        $indices.Add($Key)
        for($i=0;$i-lt128;$i++){
            $index=Get-ProDosIndexPointer $Context $Key $i
            if(-not$index){continue}
            Add-ProDosBlockOwner $Context $index ($Owner+':index');$allocated.Add($index);$indices.Add($index)
            for($j=0;$j-lt256;$j++){
                $block=Get-ProDosIndexPointer $Context $index $j;$map[$i*256+$j]=$block
                if($block){Add-ProDosBlockOwner $Context $block ($Owner+':data');$allocated.Add($block)}
            }
        }
        for($i=128;$i-lt256;$i++){
            if((Get-ProDosIndexPointer $Context $Key $i)-ne0){throw "ProDOS tree has a pointer beyond the 24-bit EOF address space: $Owner"}
        }
    }
    if($map[0]-eq0){throw "ProDOS first data block is not allocated: $Owner"}
    if($allocated.Count-ne$BlocksUsed){throw "ProDOS blocks_used mismatch for $Owner (declared $BlocksUsed / actual $($allocated.Count))."}
    [pscustomobject]@{StorageType=$Kind;KeyBlock=$Key;BlocksUsed=$BlocksUsed;Eof=$Eof
        DataBlocks=$map;IndexBlocks=$indices.ToArray();AllocatedBlocks=$allocated.ToArray()}
}
function Read-ProDosDirectoryInternal($Context,[int]$Key,[string]$Path,[int]$Depth,$Parent){
    if($Depth-gt64){throw 'ProDOS directory depth limit exceeded.'}
    $bytes=$Context.Bytes;$firstAt=Get-ProDosBlockOffset $Context $Key
    $expectedKind=if($null-eq$Parent){15}else{14}
    if(($bytes[$firstAt+4]-shr4)-ne$expectedKind-or(Get-ProDosU16 $bytes $firstAt)-ne0-or
       $bytes[$firstAt+35]-ne39-or$bytes[$firstAt+36]-ne13){throw "Invalid ProDOS directory header: $Path"}
    $name=Get-ProDosName $bytes ($firstAt+4)
    if($name-cne$Path.Split('/')[-1]){throw "ProDOS directory header name differs from its parent: $Path"}
    if($null-ne$Parent){
        if((Get-ProDosU16 $bytes ($firstAt+39))-ne$Parent.Block-or
           $bytes[$firstAt+41]-ne$Parent.EntryNumber-or$bytes[$firstAt+42]-ne39){throw "ProDOS subdirectory parent link mismatch: $Path"}
    }
    $declaredCount=Get-ProDosU16 $bytes ($firstAt+37)
    $chain=[Collections.Generic.List[int]]::new();$active=0;$previous=0;$block=$Key;$first=$true
    while($block){
        Add-ProDosBlockOwner $Context $block ($Path+':directory');$chain.Add($block)
        $at=Get-ProDosBlockOffset $Context $block
        if((Get-ProDosU16 $bytes $at)-ne$previous){throw "ProDOS directory backward link mismatch: $Path"}
        for($slot=0;$slot-lt13;$slot++){
            if($first-and$slot-eq0){continue}
            $entryAt=$at+4+$slot*39;$kind=$bytes[$entryAt]-shr4
            if($kind-eq0){continue}
            if($kind-notin@(1,2,3,5,13)){throw "Unsupported ProDOS entry storage type $kind in $Path."}
            $entryName=Get-ProDosName $bytes $entryAt;$entryPath=$Path+'/'+$entryName
            if($Context.PathIndex.ContainsKey($entryPath)){throw "Duplicate ProDOS path: $entryPath"}
            if((Get-ProDosU16 $bytes ($entryAt+37))-ne$Key){throw "ProDOS file header_pointer mismatch: $entryPath"}
            $keyBlock=Get-ProDosU16 $bytes ($entryAt+17)
            $blocksUsed=Get-ProDosU16 $bytes ($entryAt+19);$eof=Get-ProDosU24 $bytes ($entryAt+21)
            $entry=[pscustomobject]@{Path=$entryPath;Name=$entryName;StorageType=[int]$kind
                FileType=[int]$bytes[$entryAt+16];AuxType=(Get-ProDosU16 $bytes ($entryAt+31))
                KeyBlock=$keyBlock;BlocksUsed=$blocksUsed;DirectoryEof=$eof;Access=[int]$bytes[$entryAt+30]
                Created=(Get-ProDosU32 $bytes ($entryAt+24));Modified=(Get-ProDosU32 $bytes ($entryAt+33))
                EntryBlock=$block;EntryNumber=($slot+1);IsDirectory=($kind-eq13)
                DataFork=$null;ResourceFork=$null;AllocatedBlocks=@()}
            $Context.PathIndex.Add($entryPath,$entry);$Context.Entries.Add($entry);$active++
            if($kind-eq13){
                $child=Read-ProDosDirectoryInternal $Context $keyBlock $entryPath ($Depth+1) ([pscustomobject]@{Block=$block;EntryNumber=($slot+1)})
                if($blocksUsed-ne$child.Blocks.Length-or$eof-ne$child.Blocks.Length*512){throw "ProDOS subdirectory blocks_used/EOF mismatch: $entryPath"}
                $entry.AllocatedBlocks=$child.Blocks
            }elseif($kind-eq5){
                if($eof-ne512){throw "ProDOS extended entry EOF is not its 512-byte key block: $entryPath"}
                Add-ProDosBlockOwner $Context $keyBlock ($entryPath+':extended-key')
                $extendedAt=Get-ProDosBlockOffset $Context $keyBlock
                $data=Read-ProDosForkInternal $Context ($bytes[$extendedAt]-band15) (Get-ProDosU16 $bytes ($extendedAt+1)) (Get-ProDosU16 $bytes ($extendedAt+3)) (Get-ProDosU24 $bytes ($extendedAt+5)) ($entryPath+':Data')
                $resource=Read-ProDosForkInternal $Context ($bytes[$extendedAt+256]-band15) (Get-ProDosU16 $bytes ($extendedAt+257)) (Get-ProDosU16 $bytes ($extendedAt+259)) (Get-ProDosU24 $bytes ($extendedAt+261)) ($entryPath+':Resource')
                if($blocksUsed-ne1+$data.BlocksUsed+$resource.BlocksUsed){throw "ProDOS extended combined blocks_used mismatch: $entryPath"}
                $entry.DataFork=$data;$entry.ResourceFork=$resource
                $entry.AllocatedBlocks=@($keyBlock)+$data.AllocatedBlocks+$resource.AllocatedBlocks
            }else{
                $fork=Read-ProDosForkInternal $Context $kind $keyBlock $blocksUsed $eof ($entryPath+':Data')
                $entry.DataFork=$fork;$entry.AllocatedBlocks=$fork.AllocatedBlocks
            }
        }
        $previous=$block;$block=Get-ProDosU16 $bytes ($at+2);$first=$false
    }
    if($active-ne$declaredCount){throw "ProDOS directory file_count mismatch: $Path (declared $declaredCount / actual $active)."}
    [pscustomobject]@{Blocks=$chain.ToArray();FileCount=$active}
}
function Open-ProDosImage {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $full=[IO.Path]::GetFullPath($Path);Assert-ProDosNoReparse $full
    $before=(Get-FileHash -LiteralPath $full).Hash
    $stream=[IO.File]::Open($full,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try{
        if($stream.Length-lt64-or$stream.Length-gt64MB){throw 'ProDOS 2IMG inspection size is outside 64 bytes through 64 MiB.'}
        $bytes=[byte[]]::new([int]$stream.Length);$read=0
        while($read-lt$bytes.Length){$got=$stream.Read($bytes,$read,$bytes.Length-$read);if($got-eq0){throw 'ProDOS 2IMG read was truncated.'};$read+=$got}
    }finally{$stream.Dispose()}
    $snapshotHash=Get-ProDosBytesHash $bytes;$after=(Get-FileHash -LiteralPath $full).Hash
    if($before-cne$after-or$snapshotHash-cne$before){throw 'ProDOS input changed during its read-only snapshot.'}
    if([Text.Encoding]::ASCII.GetString($bytes,0,4)-cne'2IMG'-or(Get-ProDosU16 $bytes 8)-ne64-or
       (Get-ProDosU16 $bytes 10)-gt1-or(Get-ProDosU32 $bytes 12)-ne1){throw 'ProDOS inspection requires standard ProDOS-order 2IMG.'}
    [long]$blocks=Get-ProDosU32 $bytes 20;[long]$dataOffset=Get-ProDosU32 $bytes 24;[long]$dataLength=Get-ProDosU32 $bytes 28
    if($blocks-lt7-or$blocks-gt65535-or$dataOffset-lt64-or$dataLength-ne$blocks*512-or$dataOffset+$dataLength-gt$bytes.Length){throw 'ProDOS 2IMG block/data bounds are invalid.'}
    $ranges=[Collections.Generic.List[object]]::new();$ranges.Add([pscustomobject]@{Offset=$dataOffset;Length=$dataLength})
    foreach($field in @(32,40)){
        [long]$offset=Get-ProDosU32 $bytes $field;[long]$length=Get-ProDosU32 $bytes ($field+4)
        if($length-eq0){if($offset-ne0){throw 'ProDOS 2IMG empty metadata has a nonzero offset.'};continue}
        if($offset-lt64-or$offset+$length-gt$bytes.Length){throw 'ProDOS 2IMG metadata is out of range.'}
        foreach($range in $ranges){if($offset-lt$range.Offset+$range.Length-and$range.Offset-lt$offset+$length){throw 'ProDOS 2IMG metadata overlaps another payload.'}}
        $ranges.Add([pscustomobject]@{Offset=$offset;Length=$length})
    }
    $rootAt=[int]$dataOffset+1024
    $name=Get-ProDosName $bytes ($rootAt+4);$total=Get-ProDosU16 $bytes ($rootAt+41)
    $bitmap=Get-ProDosU16 $bytes ($rootAt+39)
    if($total-ne$blocks){throw 'ProDOS volume and 2IMG block counts differ; no automatic repair is performed.'}
    $bitmapBlocks=[int][Math]::Ceiling($total/4096.0)
    if($bitmap-lt3-or$bitmap+$bitmapBlocks-gt$total){throw 'ProDOS bitmap range is invalid.'}
    $context=[pscustomobject]@{Bytes=$bytes;DataOffset=[int]$dataOffset;BlockCount=$total
        Owners=[string[]]::new($total);Entries=[Collections.Generic.List[object]]::new()
        PathIndex=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::OrdinalIgnoreCase)}
    Add-ProDosBlockOwner $context 0 'system:boot';Add-ProDosBlockOwner $context 1 'system:boot'
    for($i=0;$i-lt$bitmapBlocks;$i++){Add-ProDosBlockOwner $context ($bitmap+$i) 'system:bitmap'}
    $directory=Read-ProDosDirectoryInternal $context 2 ('/'+$name) 0 $null
    $used=0;$free=0
    for($block=0;$block-lt$total;$block++){
        $isFree=($bytes[$dataOffset+$bitmap*512+($block-shr3)]-band(128-shr($block-band7)))-ne0
        if($context.Owners[$block]){
            $used++;if($isFree){throw "ProDOS referenced block is marked free in the volume bitmap: $block"}
        }else{
            $free++;if(-not$isFree){throw "ProDOS allocated bitmap block has no directory/fork/system owner: $block"}
        }
    }
    [pscustomobject]@{PSTypeName='Apple2GS.ProDosImage';Path=$full;ImageSha256=$snapshotHash
        FingerprintsMatch=$true;Length=$bytes.Length;Bytes=$bytes;DataOffset=[int]$dataOffset;BlockCount=$total
        Volume=[pscustomobject]@{Name=$name;TotalBlocks=$total;BitmapStart=$bitmap;BitmapBlocks=$bitmapBlocks;RootBlocks=$directory.Blocks}
        Entries=$context.Entries.ToArray();PathIndex=$context.PathIndex
        Allocation=[pscustomobject]@{Valid=$true;OwnedBlocks=$used;FreeBlocks=$free;CrossLinks=0;UnownedAllocated=0;ReferencedFree=0}
        BlockOwners=$context.Owners}
}
function Get-ProDosEntryInternal($Image,[string]$Path){
    if($Image.PSTypeNames-notcontains'Apple2GS.ProDosImage'){throw 'Use a validated Open-ProDosImage snapshot.'}
    if(-not$Path.StartsWith('/')-or$Path.EndsWith('/')-or$Path.Contains('//')){throw 'Use an absolute ProDOS path such as /VOLUME/FILE.'}
    $parts=$Path.Substring(1).Split('/')
    foreach($part in $parts){if($part-cnotmatch'(?i)^[A-Z][A-Z0-9.]{0,14}$'){throw 'Invalid ProDOS path component.'}}
    if(-not$Image.PathIndex.ContainsKey($Path)){throw "ProDOS file does not exist: $Path"}
    $Image.PathIndex[$Path]
}
function Read-ProDosFile {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Image,[Parameter(Mandatory)][string]$Path,[ValidateSet('Data','Resource')][string]$Fork='Data')
    $entry=Get-ProDosEntryInternal $Image $Path
    if($entry.IsDirectory){throw 'Read-ProDosFile cannot treat a directory as a data fork.'}
    $descriptor=if($Fork-eq'Data'){$entry.DataFork}else{$entry.ResourceFork}
    if($null-eq$descriptor){throw "Requested ProDOS fork is absent: $Path / $Fork"}
    $result=[byte[]]::new($descriptor.Eof);$logicalBlocks=[int][Math]::Ceiling($descriptor.Eof/512.0)
    for($index=0;$index-lt$logicalBlocks;$index++){
        $block=if($index-lt$descriptor.DataBlocks.Length){$descriptor.DataBlocks[$index]}else{0}
        if($block){$count=[Math]::Min(512,$result.Length-$index*512);[Array]::Copy($Image.Bytes,[long]($Image.DataOffset+$block*512),$result,[long]($index*512),[long]$count)}
    }
    [pscustomobject]@{Path=$entry.Path;Fork=$Fork;StorageType=$entry.StorageType;ForkStorageType=$descriptor.StorageType
        FileType=$entry.FileType;AuxType=$entry.AuxType;Eof=$descriptor.Eof;Bytes=$result
        Sha256=(Get-ProDosBytesHash $result);BlocksUsed=$descriptor.BlocksUsed;AllocatedBlocks=$descriptor.AllocatedBlocks
        ImageSha256=$Image.ImageSha256}
}
function Assert-ProDosFile {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Image,[Parameter(Mandatory)][string]$Path,
          [Parameter(Mandatory)][AllowEmptyCollection()][byte[]]$ExpectedBytes,
          [Parameter(Mandatory)][ValidateRange(0,255)][int]$ExpectedFileType,
          [Parameter(Mandatory)][ValidateRange(0,65535)][int]$ExpectedAuxType)
    $file=Read-ProDosFile -Image $Image -Path $Path -Fork Data
    if($file.FileType-ne$ExpectedFileType-or$file.AuxType-ne$ExpectedAuxType){throw 'ProDOS target file type or aux type differs from the expected value.'}
    if($file.Eof-ne$ExpectedBytes.Length-or[Convert]::ToHexString($file.Bytes)-cne[Convert]::ToHexString($ExpectedBytes)){throw 'ProDOS target data-fork EOF or exact bytes differ from the expected value.'}
    [pscustomobject]@{Passed=$true;Path=$file.Path;FileType=$file.FileType;AuxType=$file.AuxType
        Eof=$file.Eof;Sha256=$file.Sha256;ContentExact=$true;TypeExact=$true;AllocationValid=$Image.Allocation.Valid;ImageSha256=$Image.ImageSha256}
}
function Get-ProDosManifest {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Image)
    if($Image.PSTypeNames-notcontains'Apple2GS.ProDosImage'){throw 'Use a validated Open-ProDosImage snapshot.'}
    $rows=@($Image.Entries|Sort-Object Path|ForEach-Object{
        $entry=$_;$data=$null;$resource=$null
        if(-not$entry.IsDirectory){$data=Read-ProDosFile -Image $Image -Path $entry.Path;if($null-ne$entry.ResourceFork){$resource=Read-ProDosFile -Image $Image -Path $entry.Path -Fork Resource}}
        [pscustomobject]@{Path=$entry.Path;IsDirectory=$entry.IsDirectory;StorageType=$entry.StorageType;FileType=$entry.FileType
            AuxType=$entry.AuxType;Access=$entry.Access;Created=$entry.Created;Modified=$entry.Modified;BlocksUsed=$entry.BlocksUsed
            DataEof=$(if($data){$data.Eof}else{$null});DataSha256=$(if($data){$data.Sha256}else{$null})
            ResourceEof=$(if($resource){$resource.Eof}else{$null});ResourceSha256=$(if($resource){$resource.Sha256}else{$null})}
    })
    [pscustomobject]@{ImagePath=$Image.Path;ImageSha256=$Image.ImageSha256;VolumeName=$Image.Volume.Name;Allocation=$Image.Allocation;Entries=$rows}
}
