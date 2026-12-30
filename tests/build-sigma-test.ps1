#requires -Version 7.0
[CmdletBinding()]
param([string]$SigmaSource = 'D:\home\source\zig\forthz', [string]$Zig = 'zig')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$prefix = Join-Path $root 'build/sigma-release'
$localCache = Join-Path $root 'tmp/sigma-local-cache'
$globalCache = Join-Path $root 'tmp/sigma-global-cache'
$buildArgs = @('build','-Doptimize=fast','--prefix',$prefix,'--cache-dir',$localCache)
$previousCache = $env:ZIG_GLOBAL_CACHE_DIR
$env:ZIG_GLOBAL_CACHE_DIR = $globalCache
Push-Location $SigmaSource
try {
    & $Zig @buildArgs
    if ($LASTEXITCODE -ne 0) { throw 'Sigma ReleaseFast build failed.' }
} finally { Pop-Location; $env:ZIG_GLOBAL_CACHE_DIR = $previousCache }
$binary = Join-Path $prefix 'bin/sigma.exe'
& python (Join-Path $PSScriptRoot 'test.py') p0 --sigma $binary
