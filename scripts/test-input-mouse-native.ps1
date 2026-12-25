#requires -Version 7.0

<#
.SYNOPSIS
Sigmaのnativeマウス入力と表示倍率を検査する。
.DESCRIPTION
既定では定義のコンパイルだけを行い、ウィンドウを開かない。
画面試験は操作説明と利用者の開始指示後にRunWindowで実行する。
.PARAMETER RunWindow
専用Sigmaを開いて検査する。
.PARAMETER CoordinatesOnly
ボタン合成を省き、座標・倍率を検査する。タイトル文字付近をクリックして離し、
実カーソルをその位置に置いたまま待つ。
.PARAMETER Sigma
既存のSigma実行ファイル。既定はPATH上のsigma。
.PARAMETER TimeoutSeconds
全体の制限秒数。既定120秒。
.EXAMPLE
./scripts/test-input-mouse-native.ps1 -CoordinatesOnly
.EXAMPLE
./scripts/test-input-mouse-native.ps1 -RunWindow -CoordinatesOnly -TimeoutSeconds 120
#>

[CmdletBinding()]
param([switch]$RunWindow, [switch]$CoordinatesOnly, [string]$Sigma = '', [ValidateRange(10,180)][int]$TimeoutSeconds = 120)
$ErrorActionPreference = 'Stop'
if (-not $IsWindows) { throw 'This acceptance runner requires Windows.' }
$root = Split-Path -Parent $PSScriptRoot
if (-not $Sigma) { $Sigma = 'sigma' }
$work = Join-Path $root 'build/input-mouse-native'
[void][IO.Directory]::CreateDirectory($work)
$control = Join-Path $work 'control'
$ready = Join-Path $work 'ready'
$wrapperName = if ($RunWindow) { 'run.fs' } else { 'compile.fs' }
$wrapper = Join-Path $work $wrapperName
$entry = if ($RunWindow) { 'NM-MAIN' } else { 'NM-COMPILE-CHECK' }
$coordinateFlag=if($CoordinatesOnly){"TRUE CONSTANT NM-COORDINATES-ONLY`n"}else{''}
$wrapperText="${coordinateFlag}INCLUDE tests/input-mouse-native.fs $entry BYE`n"
if (-not $RunWindow) {
    [IO.File]::WriteAllText($wrapper,$wrapperText)
    $program = (Get-Command $Sigma -ErrorAction Stop).Source
    $inputs = @(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
    $inputs += Get-Item (Join-Path $root 'tests/input-mouse-native.fs'), $PSCommandPath, $program, $wrapper
    $beforeCompile = @($inputs | Sort-Object FullName | ForEach-Object { (Get-FileHash -LiteralPath $_.FullName).Hash })
    $compileInfo = [Diagnostics.ProcessStartInfo]::new()
    $compileInfo.FileName=$program; $compileInfo.WorkingDirectory=$root
    $compileInfo.UseShellExecute=$false; $compileInfo.CreateNoWindow=$true
    $compileInfo.RedirectStandardOutput=$true; $compileInfo.RedirectStandardError=$true
    $compileInfo.ArgumentList.Add($wrapper)
    $compileProcess=[Diagnostics.Process]::new(); $compileProcess.StartInfo=$compileInfo
    try {
        [void]$compileProcess.Start()
        $compileOutput=$compileProcess.StandardOutput.ReadToEndAsync()
        $compileError=$compileProcess.StandardError.ReadToEndAsync()
        if (-not $compileProcess.WaitForExit($TimeoutSeconds*1000)) { $compileProcess.Kill($true); $compileProcess.WaitForExit(); throw 'Compile-only check timed out.' }
        $out=$compileOutput.GetAwaiter().GetResult(); $err=$compileError.GetAwaiter().GetResult()
        $afterCompile = @($inputs | Sort-Object FullName | ForEach-Object { (Get-FileHash -LiteralPath $_.FullName).Hash })
        if (($beforeCompile -join ',') -ne ($afterCompile -join ',')) { throw 'Compile-only inputs changed.' }
        if ($compileProcess.ExitCode -ne 0 -or -not $out.Contains('INPUT-MOUSE-NATIVE-COMPILE-PASS') -or $err.Trim()) { throw "Compile-only check failed.`n$out`n$err" }
        [ordered]@{ mode='compile-only'; coordinatesOnly=[bool]$CoordinatesOnly; openedWindow=$false; fingerprintsMatch=$true; output=$out.Trim() } | ConvertTo-Json
    } finally { $compileProcess.Dispose() }
    return
}
$mutex = [Threading.Mutex]::new($false, 'Local\Apple2gsGuiAcceptance')
if (-not $mutex.WaitOne(0)) { $mutex.Dispose(); throw 'Another native mouse acceptance is running.' }
$process = $null
$started = $false
try {
    [IO.File]::WriteAllText($wrapper,$wrapperText)
    foreach ($path in @($control,$ready)) { if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path } }
    Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class Apple2gsOwnMouseNative {
    [StructLayout(LayoutKind.Sequential)] struct Point { public int x,y; }
    [StructLayout(LayoutKind.Sequential)] struct Rect { public int left,top,right,bottom; }
    [DllImport("user32.dll")] static extern bool GetCursorPos(out Point point);
    [DllImport("user32.dll")] static extern bool ScreenToClient(IntPtr window,ref Point point);
    [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr window,out Rect rect);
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
    public static int[] CursorClient(IntPtr window,int target) {
        if (!Matches(window,target)) throw new InvalidOperationException("Not the owned Sigma window.");
        Point point;
        if (!GetCursorPos(out point) || !ScreenToClient(window,ref point))
            throw new InvalidOperationException("Cannot observe cursor position.");
        return new int[]{point.x,point.y};
    }
    public static bool CursorOutside(IntPtr window,int target) {
        var point=CursorClient(window,target);Rect rect;
        if(!GetClientRect(window,out rect))throw new InvalidOperationException("Cannot observe client rectangle.");
        return point[0]<0||point[1]<0||point[0]>=rect.right||point[1]>=rect.bottom;
    }
    public static void Mouse(IntPtr window, int target, int x, int y, int buttons, int kind) {
        if (!Matches(window,target)) throw new InvalidOperationException("Refusing a message to a non-owned window.");
        if (!IsForeground(window,target)) throw new InvalidOperationException("Owned Sigma window lost foreground before mouse message.");
        if (x < -32768 || x > 32767 || y < -32768 || y > 32767 || kind < 0 || kind > 2)
            throw new ArgumentOutOfRangeException("Mouse client coordinate or kind.");
        long bits = (ushort)(short)x | ((long)(ushort)(short)y << 16);
        if (!PostMessage(window,(uint)(0x200+kind),new UIntPtr((uint)(buttons&1)),new IntPtr(bits)))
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
    $info.ArgumentList.Add($wrapper)
    $files = @(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
    $files += Get-Item (Join-Path $root 'tests/input-mouse-native.fs'), $PSCommandPath, $info.FileName, (Get-Item $wrapper)
    function Get-NativeMouseFingerprints {
        @($files | Sort-Object FullName | ForEach-Object {
            [ordered]@{ file=[IO.Path]::GetRelativePath($root,$_.FullName); sha256=(Get-FileHash -LiteralPath $_.FullName).Hash }
        })
    }
    $before = @(Get-NativeMouseFingerprints)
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
    $window = [Apple2gsOwnMouseNative]::Find($process.Id)
    if ($window -eq [IntPtr]::Zero) { throw 'Owned visible Sigma window was not found.' }
    $focused = [Apple2gsOwnMouseNative]::Focus($window,$process.Id)
    if (-not $focused) {
        Write-Host "NATIVE-FOCUS-WAIT pid=$($process.Id) hwnd=$($window.ToInt64()) class=SigmaGraphicsWindow ready=$ready timeoutSeconds=60"
        $focusDeadline = [DateTime]::UtcNow.AddSeconds(60)
        while (-not $focused -and [DateTime]::UtcNow -lt $focusDeadline -and [DateTime]::UtcNow -lt $deadline) {
            if ($process.HasExited) { throw 'Owned Sigma child exited while waiting for foreground focus.' }
            Start-Sleep -Milliseconds 50
            $focused = [Apple2gsOwnMouseNative]::IsForeground($window,$process.Id)
        }
        if (-not $focused) { throw 'Owned Sigma window did not receive foreground focus within the finite wait.' }
    }
    Write-Host 'NATIVE-FOCUS-CONFIRMED: release the focus click and keep the mouse still; settling for 2 seconds.'
    Start-Sleep -Seconds 2
    if($CoordinatesOnly){
        # The window may become foreground by itself: start once the cursor has stayed outside for two seconds.
        $outsideDeadline=[DateTime]::UtcNow.AddSeconds(45); $outsideSince=[DateTime]::UtcNow
        while(([DateTime]::UtcNow-$outsideSince).TotalSeconds -lt 2){
            if($process.HasExited){throw 'Owned Sigma child exited while waiting for the cursor to leave the drawing area.'}
            if([DateTime]::UtcNow -ge $outsideDeadline){throw 'The cursor did not stay outside the drawing area within the finite wait.'}
            if(-not[Apple2gsOwnMouseNative]::CursorOutside($window,$process.Id)){$outsideSince=[DateTime]::UtcNow}
            Start-Sleep -Milliseconds 20
        }
    }
    [IO.File]::WriteAllText($control,'R')
    $observations = [Collections.Generic.List[object]]::new()
    function Get-MouseGeometry([int]$mode) {
        $bytes=[IO.File]::ReadAllBytes((Join-Path $work 'geometry.bin'))
        if ($bytes.Length -ne 28) { throw 'Incomplete geometry record.' }
        $values=0..6 | ForEach-Object { [BitConverter]::ToInt32($bytes,$_ * 4) }
        $cw=$values[0]; $ch=$values[1]
        if ($cw -lt 704 -or $ch -lt 464) { throw 'Client is too small for all fixed image points.' }
        $rw=$cw; $rh=$ch; $rx=0; $ry=0
        $factor=[Math]::Min([Math]::Floor($cw/704.0),[Math]::Floor($ch/464.0))
        if ($mode -eq 1 -and $factor -ge 1) { $rw=704*$factor; $rh=464*$factor }
        elseif ($mode -ne 2) {
            if ($cw*464 -le $ch*704) { $rh=[Math]::Floor(464.0*$cw/704) }
            else { $rw=[Math]::Floor(704.0*$ch/464) }
        }
        $rx=[Math]::Floor(($cw-$rw)/2); $ry=[Math]::Floor(($ch-$rh)/2)
        if ($values[2] -ne $rx -or $values[3] -ne $ry -or $values[4] -ne $rw -or $values[5] -ne $rh) {
            throw "WINDOW-IMAGE-RECT mismatch: observed=$($values[2..5] -join ',') expected=$rx,$ry,$rw,$rh"
        }
        return ,$values
    }
    $steps = [ordered]@{
        A=@(100,100,0,0); B=@(101,101,0,0); C=@(101,102,0,0)
        D=@(101,102,1,1); E=@(10,100,1,0); F=@(10,100,0,2)
        G=@(200,200,0,0); H=@(203,203,0,0); I=@(203,204,0,0)
        J=@(203,203,0,0); K=@(203,202,0,0); L=@(300,200,0,0)
        M=@(308,206,0,0); N=@(400,300,0,0); O=@(408,306,0,0)
        P=@(408,306,1,1); Q=@(-1,300,1,0); R=@(-1,300,0,2)
        S=@(500,350,0,0); T=@(501,351,0,0); U=@(300,200,0,0); V=@(308,206,0,0)
        W=@(500,420,0,0); X=@(500,410,0,0); Y=@(502,412,0,0); Z=@(500,420,0,0)
    }
    foreach ($step in $steps.GetEnumerator()) {
        if($CoordinatesOnly-and$step.Key-in@('D','E','F','P','R')){continue}
        Wait-NativeMarker $step.Key
        $mode=if ([int][char]$step.Key -ge [int][char]'U') {2} elseif ([int][char]$step.Key -ge [int][char]'N') {1} else {0}
        $g=Get-MouseGeometry $mode
        $x=$step.Value[0]; $y=$step.Value[1]
        $px=if ($x -lt 0) {$g[2]-1} else {$g[2]+[Math]::Ceiling($x*$g[4]/704.0)}
        $py=$g[3]+[Math]::Ceiling($y*$g[5]/464.0)
        $buttons=if($CoordinatesOnly){0}else{$step.Value[2]}
        $observations.Add([ordered]@{stage=$step.Key; time=[DateTimeOffset]::Now.ToString('o'); fit=$mode; clientWidth=$g[0]; clientHeight=$g[1]; imageRect=$g[2..5]; rawWindowChanges=$g[6]; clientPoint=@($px,$py); imagePoint=@($x,$y); cursorClientBefore=@([Apple2gsOwnMouseNative]::CursorClient($window,$process.Id)); buttons=$buttons; messageKind=$step.Value[3]})
        if($CoordinatesOnly-and-not[Apple2gsOwnMouseNative]::CursorOutside($window,$process.Id)){throw 'Physical cursor entered the drawing area during the coordinate test; keep it on the title bar.'}
        [Apple2gsOwnMouseNative]::Mouse($window,$process.Id,[int]$px,[int]$py,$buttons,$step.Value[3])
        $observations[$observations.Count-1]['cursorClientAfter']=@([Apple2gsOwnMouseNative]::CursorClient($window,$process.Id))
        if($CoordinatesOnly-and-not[Apple2gsOwnMouseNative]::CursorOutside($window,$process.Id)){throw 'Physical cursor entered the drawing area after the coordinate message.'}
        [IO.File]::WriteAllText($control,$step.Key)
    }
    $remaining = [Math]::Max(1,[int]($deadline-[DateTime]::UtcNow).TotalMilliseconds)
    if (-not $process.WaitForExit($remaining)) { throw 'Native mouse child timed out.' }
    $stdout = $outputTask.GetAwaiter().GetResult()
    $stderr = $errorTask.GetAwaiter().GetResult()
    [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
    [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
    $after = @(Get-NativeMouseFingerprints)
    $match = ($before | ConvertTo-Json -Compress) -eq ($after | ConvertTo-Json -Compress)
    if (-not $match) { throw 'Native mouse inputs changed during execution.' }
    $passMarker=if($CoordinatesOnly){'INPUT-MOUSE-COORDINATES-NATIVE-PASS'}else{'INPUT-MOUSE-NATIVE-PASS'}
    if ($process.ExitCode -ne 0 -or -not $stdout.Contains($passMarker) -or $stderr.Trim()) {
        throw "Native mouse acceptance failed (exit=$($process.ExitCode)).`n$stdout`n$stderr"
    }
    $result = [ordered]@{
        coordinatesOnly=[bool]$CoordinatesOnly
        sigma=$info.FileName; sha256=(Get-FileHash -LiteralPath $info.FileName).Hash
        fingerprintsMatch=$match; targetPID=$process.Id; targetHwnd=$window.ToInt64()
        foregroundConfirmed=$focused; mechanism='PostMessage to owned SigmaGraphicsWindow only'
        physicalHumanInput=$false; coordinateObservations=$observations; output=$stdout.Trim()
    }
    $json = $result | ConvertTo-Json -Depth 6
    [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json)
    $json
} catch {
    $failure = $_
    if ($process -and $started) {
        if (-not $process.HasExited) { $process.Kill($true); [void]$process.WaitForExit(5000) }
        if ($outputTask) { [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$outputTask.GetAwaiter().GetResult()) }
        if ($errorTask) { [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$errorTask.GetAwaiter().GetResult()) }
        $failureMatch=$null
        try { $failureMatch=(($before|ConvertTo-Json -Compress)-eq(@(Get-NativeMouseFingerprints)|ConvertTo-Json -Compress)) } catch {}
        [ordered]@{ success=$false; coordinatesOnly=[bool]$CoordinatesOnly; error=$failure.Exception.Message; targetPID=$process.Id; fingerprintsMatch=$failureMatch
            targetHwnd=if ($window) {$window.ToInt64()} else {0}; foregroundConfirmed=[bool]$focused; coordinateObservations=$observations
            cleanup='owned child exited or was killed; no other process targeted'
        } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $work 'failure.json') -Encoding utf8
    }
    throw $failure
} finally {
    if ($process) {
        if ($started -and -not $process.HasExited) { $process.Kill($true); [void]$process.WaitForExit(5000) }
        $process.Dispose()
    }
    $mutex.ReleaseMutex(); $mutex.Dispose()
}
