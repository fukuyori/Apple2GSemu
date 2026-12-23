#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma = '', [ValidateRange(10,180)][int]$TimeoutSeconds = 120)
$ErrorActionPreference = 'Stop'
if (-not $IsWindows) { throw 'This acceptance runner requires Windows.' }
$root = Split-Path -Parent $PSScriptRoot
if (-not $Sigma) { $Sigma = Join-Path $root 'build/sigma-release/bin/sigma.exe' }
$work = Join-Path $root 'build/input-keyboard-native'
[void][IO.Directory]::CreateDirectory($work)
$control = Join-Path $work 'control'
$ready = Join-Path $work 'ready'
$mutex = [Threading.Mutex]::new($false, 'Local\Apple2gsKeyboardNativeAcceptance')
if (-not $mutex.WaitOne(0)) { $mutex.Dispose(); throw 'Another native keyboard acceptance is running.' }
$process = $null
$started = $false
try {
    foreach ($path in @($control,$ready)) { if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path } }
    Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class Apple2gsOwnKeyboardNative {
    delegate bool EnumCallback(IntPtr window, IntPtr data);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumCallback callback, IntPtr data);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr window, StringBuilder name, int length);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr window);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr window);
    [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr window);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll", SetLastError=true)] static extern bool PostMessage(IntPtr window, uint message, UIntPtr wparam, IntPtr lparam);
    static bool Matches(IntPtr window, int target) {
        uint process; GetWindowThreadProcessId(window, out process);
        var name = new StringBuilder(128); GetClassName(window, name, name.Capacity);
        return IsWindow(window) && process == (uint)target && name.ToString() == "SigmaGraphicsWindow";
    }
    public static IntPtr Find(int target) {
        IntPtr result = IntPtr.Zero;
        EnumWindows((window,data) => {
            if (Matches(window,target) && IsWindowVisible(window)) { result=window; return false; }
            return true;
        }, IntPtr.Zero);
        return result;
    }
    public static bool Focus(IntPtr window, int target) {
        if (!Matches(window,target)) throw new InvalidOperationException("Target is not the owned Sigma window.");
        BringWindowToTop(window); SetForegroundWindow(window);
        return GetForegroundWindow() == window;
    }
    public static bool IsForeground(IntPtr window, int target) {
        return Matches(window,target) && GetForegroundWindow() == window;
    }
    public static void Key(IntPtr window, int target, int key, int make, bool extended, bool up, bool system, bool repeat) {
        if (!Matches(window,target)) throw new InvalidOperationException("Refusing a message to a non-owned window.");
        long bits = 1L | ((long)make << 16);
        if (extended) bits |= 1L << 24;
        if (system && up) bits |= 1L << 29;
        if (up || repeat) bits |= 1L << 30;
        if (up) bits |= 1L << 31;
        uint message = (uint)(system ? (up ? 0x105 : 0x104) : (up ? 0x101 : 0x100));
        if (!PostMessage(window,message,new UIntPtr((uint)key),new IntPtr(bits)))
            throw new InvalidOperationException("PostMessage failed: " + Marshal.GetLastWin32Error());
    }
}
'@
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = (Get-Command $Sigma -ErrorAction Stop).Source
    $info.WorkingDirectory = $root
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.ArgumentList.Add('tests/input-keyboard-native.fs')
    $files = @(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
    $files += Get-Item (Join-Path $root 'tests/input-keyboard-native.fs'), $PSCommandPath, $info.FileName
    function Get-NativeKeyFingerprints {
        @($files | Sort-Object FullName | ForEach-Object {
            [ordered]@{ file=[IO.Path]::GetRelativePath($root,$_.FullName); sha256=(Get-FileHash -LiteralPath $_.FullName).Hash }
        })
    }
    $before = @(Get-NativeKeyFingerprints)
    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $info
    [void]$process.Start()
    $started = $true
    $outputTask = $process.StandardOutput.ReadToEndAsync()
    $errorTask = $process.StandardError.ReadToEndAsync()
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    function Wait-NativeMarker([string]$marker) {
        while ([DateTime]::UtcNow -lt $deadline) {
            if ($process.HasExited) { throw "Sigma exited before marker $marker.`n$($outputTask.GetAwaiter().GetResult())`n$($errorTask.GetAwaiter().GetResult())" }
            try { if ([IO.File]::ReadAllText($ready) -eq $marker) { return } } catch [IO.IOException] {}
            Start-Sleep -Milliseconds 5
        }
        throw "Timed out waiting for native marker $marker."
    }
    Wait-NativeMarker 'R'
    $window = [Apple2gsOwnKeyboardNative]::Find($process.Id)
    if ($window -eq [IntPtr]::Zero) { throw 'Owned visible Sigma window was not found.' }
    $focused = [Apple2gsOwnKeyboardNative]::Focus($window,$process.Id)
    if (-not $focused) {
        Write-Host "NATIVE-FOCUS-WAIT pid=$($process.Id) hwnd=$($window.ToInt64()) class=SigmaGraphicsWindow ready=$ready timeoutSeconds=60"
        $focusDeadline = [DateTime]::UtcNow.AddSeconds(60)
        while (-not $focused -and [DateTime]::UtcNow -lt $focusDeadline -and [DateTime]::UtcNow -lt $deadline) {
            if ($process.HasExited) { throw 'Owned Sigma child exited while waiting for foreground focus.' }
            Start-Sleep -Milliseconds 50
            $focused = [Apple2gsOwnKeyboardNative]::IsForeground($window,$process.Id)
        }
        if (-not $focused) { throw 'Owned Sigma window did not receive foreground focus within the finite wait.' }
    }
    [IO.File]::WriteAllText($control,'R')
    function Send-OwnedKey([int]$vk,[int]$scan,[bool]$ext,[bool]$up,[bool]$system=$false,[bool]$repeat=$false) {
        [Apple2gsOwnKeyboardNative]::Key($window,$process.Id,$vk,$scan,$ext,$up,$system,$repeat)
    }
    $steps = [ordered]@{
        A = { Send-OwnedKey 0x41 0x1E $false $false; Send-OwnedKey 0x41 0x1E $false $true }
        B = { Send-OwnedKey 0x11 0x1D $false $false; Send-OwnedKey 0x11 0x1D $true $false }
        C = { Send-OwnedKey 0x11 0x1D $false $true }
        D = { Send-OwnedKey 0x11 0x1D $true $true }
        E = { Send-OwnedKey 0x5B 0x5B $true $false; Send-OwnedKey 0x5C 0x5C $true $false }
        F = { Send-OwnedKey 0x5B 0x5B $true $true }
        G = { Send-OwnedKey 0x5C 0x5C $true $true }
        H = { Send-OwnedKey 0x12 0x38 $false $false $true; Send-OwnedKey 0x12 0x38 $true $false $true }
        I = { Send-OwnedKey 0x12 0x38 $false $true $true }
        J = { Send-OwnedKey 0x12 0x38 $true $true $true }
        K = { Send-OwnedKey 0x10 0x2A $false $false; Send-OwnedKey 0x10 0x2A $false $true; Send-OwnedKey 0x10 0x36 $false $false; Send-OwnedKey 0x10 0x36 $false $true }
        L = { Send-OwnedKey 0x14 0x3A $false $false; Send-OwnedKey 0x14 0x3A $false $false $false $true; Send-OwnedKey 0x14 0x3A $false $true }
        M = { Send-OwnedKey 0x14 0x3A $false $false; Send-OwnedKey 0x14 0x3A $false $true }
    }
    foreach ($step in $steps.GetEnumerator()) {
        Wait-NativeMarker $step.Key
        & $step.Value
        [IO.File]::WriteAllText($control,$step.Key)
    }
    $remaining = [Math]::Max(1,[int]($deadline-[DateTime]::UtcNow).TotalMilliseconds)
    if (-not $process.WaitForExit($remaining)) { throw 'Native keyboard child timed out.' }
    $stdout = $outputTask.GetAwaiter().GetResult()
    $stderr = $errorTask.GetAwaiter().GetResult()
    [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
    [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
    $after = @(Get-NativeKeyFingerprints)
    $match = ($before | ConvertTo-Json -Compress) -eq ($after | ConvertTo-Json -Compress)
    if (-not $match) { throw 'Native keyboard inputs changed during execution.' }
    if ($process.ExitCode -ne 0 -or -not $stdout.Contains('INPUT-KEYBOARD-NATIVE-PASS') -or $stderr.Trim()) {
        throw "Native keyboard acceptance failed (exit=$($process.ExitCode)).`n$stdout`n$stderr"
    }
    $result = [ordered]@{
        sigma=$info.FileName; sha256=(Get-FileHash -LiteralPath $info.FileName).Hash
        fingerprintsMatch=$match; targetPID=$process.Id; targetHwnd=$window.ToInt64()
        foregroundConfirmed=$focused; mechanism='PostMessage to owned SigmaGraphicsWindow only'
        physicalHumanInput=$false; output=$stdout.Trim()
    }
    $json = $result | ConvertTo-Json
    [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json)
    $json
} catch {
    $failure = $_
    if ($process -and $started) {
        if (-not $process.HasExited) { $process.Kill($true); [void]$process.WaitForExit(5000) }
        if ($outputTask) { [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$outputTask.GetAwaiter().GetResult()) }
        if ($errorTask) { [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$errorTask.GetAwaiter().GetResult()) }
        [ordered]@{ success=$false; error=$failure.Exception.Message; targetPID=$process.Id
            targetHwnd=if ($window) {$window.ToInt64()} else {0}; foregroundConfirmed=$false
            cleanup='owned child exited or was killed; no other process targeted'
        } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $work 'failure.json') -Encoding utf8
    }
    throw $failure
} finally {
    if ($process) {
        if ($started -and -not $process.HasExited) { $process.Kill($true); [void]$process.WaitForExit(5000) }
        $process.Dispose()
    }
    $mutex.ReleaseMutex(); $mutex.Dispose()
}
