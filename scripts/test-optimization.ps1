#requires -Version 7.0
[CmdletBinding()]
param([string]$Baseline = '', [string]$Candidate = '', [string]$Sigma = '', [ValidateRange(1,120)][int]$TimeoutSeconds=60)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if (-not $Baseline) { $Baseline=Join-Path $root 'tmp/3151-baseline-42ef93c' }
if (-not $Candidate) { $Candidate=$root }
if (-not $Sigma) { $Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe' }
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$fixture=Join-Path $root 'tests/optimization/equivalence.fs'
$binaryBefore=(Get-FileHash -LiteralPath $exe).Hash
$fixtureBefore=(Get-FileHash -LiteralPath $fixture).Hash
$logRoot=Join-Path $root 'build/optimization-equivalence'
New-Item -ItemType Directory -Force $logRoot|Out-Null
function Get-Sources([string]$Directory) {
    @(Get-ChildItem (Join-Path $Directory 'src') -Recurse -File -Filter '*.fs' | Sort-Object FullName | ForEach-Object {
        [ordered]@{file=[IO.Path]::GetRelativePath($Directory,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
    })
}
$outputs=@{}
$metadata=@()
foreach($case in @(@('baseline',$Baseline),@('candidate',$Candidate))) {
    $label=$case[0];$directory=$case[1];$before=@(Get-Sources $directory)
    $info=[Diagnostics.ProcessStartInfo]::new()
    $info.FileName=$exe;$info.WorkingDirectory=$directory
    $info.UseShellExecute=$false;$info.CreateNoWindow=$true
    $info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
    $info.ArgumentList.Add($fixture)
    $process=[Diagnostics.Process]::new();$process.StartInfo=$info
    try {
        [void]$process.Start();$outTask=$process.StandardOutput.ReadToEndAsync();$errTask=$process.StandardError.ReadToEndAsync()
        $timedOut=-not $process.WaitForExit($TimeoutSeconds*1000)
        if($timedOut){$process.Kill($true);$process.WaitForExit()}
        $stdout=$outTask.GetAwaiter().GetResult();$stderr=$errTask.GetAwaiter().GetResult()
        $stdout|Set-Content -LiteralPath (Join-Path $logRoot "$label.stdout.log")
        $stderr|Set-Content -LiteralPath (Join-Path $logRoot "$label.stderr.log")
        if($timedOut -or $process.ExitCode -ne 0 -or $stderr.Trim() -or -not $stdout.Contains('OPTIMIZATION-EQUIVALENCE-PASS')){throw "$label execution failed. Logs: $logRoot`n$($stdout.Substring([Math]::Max(0,$stdout.Length-1500)))`n$stderr"}
        $after=@(Get-Sources $directory)
        if(($before|ConvertTo-Json -Compress)-ne($after|ConvertTo-Json -Compress)){throw "$label source changed during comparison."}
        $outputs[$label]=$stdout
        $metadata+=[ordered]@{label=$label;directory=$directory;sourceHashes=$before;outputSha256=(Get-FileHash (Join-Path $logRoot "$label.stdout.log")).Hash}
    }finally{$process.Dispose()}
}
if($binaryBefore-ne(Get-FileHash -LiteralPath $exe).Hash -or $fixtureBefore-ne(Get-FileHash -LiteralPath $fixture).Hash){throw 'Binary or comparison fixture changed during execution.'}
if($outputs.baseline -ne $outputs.candidate){
    $oldLines=$outputs.baseline -split '\r?\n';$newLines=$outputs.candidate -split '\r?\n'
    for($line=0;$line-lt[Math]::Max($oldLines.Count,$newLines.Count);$line++){
        if($oldLines[$line]-ne$newLines[$line]){throw "Optimization mismatch line=$($line+1).`nBaseline: $($oldLines[$line])`nCandidate: $($newLines[$line])`nLogs: $logRoot"}
    }
}
[ordered]@{time=[DateTimeOffset]::Now.ToString('o');sigma=$exe;sigmaSha256=(Get-FileHash $exe).Hash;fixtureSha256=(Get-FileHash $fixture).Hash;head=(& git -C $root rev-parse HEAD);status=@(& git -C $root status --short);equal=$true;runs=$metadata}|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $logRoot 'result.json')
'OPTIMIZATION-COMPARISON-PASS'
