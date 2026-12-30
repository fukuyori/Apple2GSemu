#requires -Version 7.0
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
$helper=Join-Path $PSScriptRoot 'prodos-read.ps1'
$before=@{};foreach($file in @($helper,$PSCommandPath)){$before[$file]=(Get-FileHash -LiteralPath $file).Hash}
. $helper
$work=Join-Path $repo ('build/prodos-read-test-'+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$checks=[Collections.Generic.List[string]]::new()
function Check([bool]$Condition,[string]$Name){if(-not$Condition){throw "Failed: $Name"};$checks.Add($Name)}
function U16([byte[]]$B,[int]$P,[int]$V){$B[$P]=$V-band255;$B[$P+1]=($V-shr8)-band255}
function U24([byte[]]$B,[int]$P,[int]$V){U16 $B $P ($V-band65535);$B[$P+2]=($V-shr16)-band255}
function U32([byte[]]$B,[int]$P,[int]$V){U16 $B $P ($V-band65535);U16 $B ($P+2) ($V-shr16)}
function Pos([int]$Block){64+$Block*512}
function Pointer([byte[]]$B,[int]$Block,[int]$Index,[int]$Value){$at=Pos $Block;$B[$at+$Index]=$Value-band255;$B[$at+256+$Index]=($Value-shr8)-band255}
function Name([byte[]]$B,[int]$P,[int]$Kind,[string]$Text){$B[$P]=($Kind-shl4)-bor$Text.Length;[Text.Encoding]::ASCII.GetBytes($Text).CopyTo($B,$P+1)}
function Entry([byte[]]$B,[int]$Block,[int]$Slot,[int]$Kind,[string]$Text,[int]$Key,[int]$Used,[int]$Eof,[int]$Header=2){
    $p=(Pos $Block)+4+$Slot*39;Name $B $p $Kind $Text;$B[$p+16]=4;U16 $B ($p+17) $Key;U16 $B ($p+19) $Used;U24 $B ($p+21) $Eof;$B[$p+30]=227;U16 $B ($p+37) $Header
}
function New-Fixture {
    $b=[byte[]]::new(64+64*512);[Text.Encoding]::ASCII.GetBytes('2IMGTEST').CopyTo($b,0)
    U16 $b 8 64;U16 $b 10 1;U32 $b 12 1;U32 $b 20 64;U32 $b 24 64;U32 $b 28 (64*512)
    $r=Pos 2;Name $b ($r+4) 15 'SYNTH';$b[$r+35]=39;$b[$r+36]=13;U16 $b ($r+37) 6;U16 $b ($r+39) 3;U16 $b ($r+41) 64
    Entry $b 2 1 1 'SEED' 4 1 5
    Entry $b 2 2 2 'SAP' 5 3 1025;Pointer $b 5 0 6;Pointer $b 5 2 7
    Entry $b 2 3 3 'TREE' 8 5 131073;Pointer $b 8 0 9;Pointer $b 8 1 11;Pointer $b 9 0 10;Pointer $b 11 0 12
    Entry $b 2 4 5 'EXT' 13 3 512
    $x=Pos 13;$b[$x]=1;U16 $b ($x+1) 14;U16 $b ($x+3) 1;U24 $b ($x+5) 3
    $b[$x+256]=1;U16 $b ($x+257) 15;U16 $b ($x+259) 1;U24 $b ($x+261) 4
    Entry $b 2 5 13 'SUB' 16 1 512
    $d=Pos 16;Name $b ($d+4) 14 'SUB';$b[$d+35]=39;$b[$d+36]=13;U16 $b ($d+37) 1;U16 $b ($d+39) 2;$b[$d+41]=6;$b[$d+42]=39
    Entry $b 16 1 1 'EMPTY' 17 1 0 16
    Entry $b 2 6 2 'SPARSE' 18 2 700;Pointer $b 18 0 19
    [Text.Encoding]::ASCII.GetBytes('HELLO').CopyTo($b,(Pos 4));$b[(Pos 6)]=65;$b[(Pos 7)]=66;$b[(Pos 10)]=67;$b[(Pos 12)]=68
    [Text.Encoding]::ASCII.GetBytes('DAT').CopyTo($b,(Pos 14));[Text.Encoding]::ASCII.GetBytes('RSRC').CopyTo($b,(Pos 15));$b[(Pos 19)]=69
    for($block=20;$block-lt64;$block++){$bp=(Pos 3)+($block-shr3);$b[$bp]=$b[$bp]-bor(128-shr($block-band7))}
    return ,$b
}
function Rejected([string]$Name,[scriptblock]$Mutation){
    $b=New-Fixture;& $Mutation $b;$path=Join-Path $work ($Name+'.2mg');[IO.File]::WriteAllBytes($path,$b)
    $hash=(Get-FileHash -LiteralPath $path).Hash;$failed=$false
    try{$null=Open-ProDosImage $path}catch{$failed=$true}
    Check $failed ('reject-'+$Name);Check ((Get-FileHash -LiteralPath $path).Hash-ceq$hash) ('readonly-'+$Name)
}
$failure=$null
try {
    $path=Join-Path $work 'synthetic-only-never-guest-mounted.2mg';[IO.File]::WriteAllBytes($path,(New-Fixture));$inputHash=(Get-FileHash $path).Hash
    $image=Open-ProDosImage $path;Check $image.Allocation.Valid 'whole-volume-valid';Check ($image.Allocation.OwnedBlocks-eq20) 'exact-ownership'
    $assert=Assert-ProDosFile $image '/SYNTH/SEED' ([Text.Encoding]::ASCII.GetBytes('HELLO')) 4 0;Check $assert.Passed 'exact-content-type'
    $sap=Read-ProDosFile $image '/SYNTH/SAP';Check ($sap.Eof-eq1025-and$sap.Bytes[0]-eq65-and$sap.Bytes[512]-eq0-and$sap.Bytes[1024]-eq66) 'sapling-sparse'
    $tree=Read-ProDosFile $image '/SYNTH/TREE';Check ($tree.Eof-eq131073-and$tree.Bytes[0]-eq67-and$tree.Bytes[512]-eq0-and$tree.Bytes[131072]-eq68) 'tree-sparse'
    $resource=Read-ProDosFile $image '/SYNTH/EXT' Resource;Check ([Text.Encoding]::ASCII.GetString($resource.Bytes)-ceq'RSRC') 'extended-resource'
    Check ((Read-ProDosFile $image '/SYNTH/SUB/EMPTY').Eof-eq0) 'empty-allocated-seedling'
    $sparse=Read-ProDosFile $image '/SYNTH/SPARSE';Check ($sparse.Eof-eq700-and$sparse.Bytes[0]-eq69-and$sparse.Bytes[699]-eq0) 'sapling-sparse-tail'
    Check ((Get-ProDosManifest $image).Entries.Count-eq7) 'recursive-manifest'
    foreach($case in @('type','aux','content','eof')){
        $failed=$false;try{
            $expected=[Text.Encoding]::ASCII.GetBytes('HELLO');$type=4;$aux=0
            switch($case){type{$type=6}aux{$aux=1}content{$expected[0]=88}eof{$expected=[Text.Encoding]::ASCII.GetBytes('HELLO'+[char]13)}}
            $null=Assert-ProDosFile $image '/SYNTH/SEED' $expected $type $aux
        }catch{$failed=$true};Check $failed ('assert-reject-'+$case)
    }
    Rejected crosslink {param($b) Pointer $b 5 2 4}
    Rejected free-reference {param($b) $b[(Pos 3)]=16}
    Rejected orphan-used {param($b) $b[(Pos 3)+2]=$b[(Pos 3)+2]-band247}
    Rejected seedling-capacity {param($b) U24 $b ((Pos 2)+4+39+21) 513}
    Rejected sapling-capacity {param($b) U24 $b ((Pos 2)+4+2*39+21) 131073}
    Rejected count {param($b) U16 $b ((Pos 2)+37) 5}
    Rejected blocks-used {param($b) U16 $b ((Pos 2)+4+39+19) 2}
    Rejected parent {param($b) $b[(Pos 16)+41]=5}
    Rejected header-pointer {param($b) U16 $b ((Pos 2)+4+39+37) 16}
    Rejected cycle {param($b) U16 $b ((Pos 2)+2) 2}
    Rejected tree-reserved {param($b) Pointer $b 8 128 20}
    Rejected range {param($b) Pointer $b 5 2 64}
    Rejected unknown-storage {param($b) $b[(Pos 2)+4+39]=0x44}
    Rejected extended-kind {param($b) $b[(Pos 13)+256]=0}
    Rejected extended-directory-eof {param($b) U24 $b ((Pos 2)+4+4*39+21) 0}
    Rejected extended-count {param($b) U16 $b ((Pos 2)+4+4*39+19) 2}
    Rejected container-length {param($b) U32 $b 28 0}
    Rejected metadata-overlap {param($b) U32 $b 32 64;U32 $b 36 1}
    Rejected root-backlink {param($b) U16 $b (Pos 2) 4}
    Rejected duplicate-name {param($b) Name $b ((Pos 2)+4+2*39) 2 'SEED'}
    Check ((Get-FileHash $path).Hash-ceq$inputHash) 'input-unchanged'
}catch{$failure=$_.Exception.ToString()}
foreach($file in $before.Keys){if((Get-FileHash -LiteralPath $file).Hash-cne$before[$file]){$failure="Source changed: $file"}}
$report=[ordered]@{Passed=($null-eq$failure);SyntheticOnly=$true;Directory=$work;Checks=$checks.ToArray();CheckCount=$checks.Count;SourceHashes=$before;Failure=$failure}
$report|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $work 'result.json') -Encoding utf8
if($failure){throw $failure}
$report|ConvertTo-Json -Depth 8
