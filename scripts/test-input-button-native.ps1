#requires -Version 7.0

<#
.SYNOPSIS
実マウスclickと領域外解放を検査する。既定はheadless parser検査。
.PARAMETER RunWindow
mainの開始案内後に専用windowを開く。緑をclick、青から赤へheld drag、黄でrelease。
.PARAMETER Sigma
既存Sigmaのパス。既定はbuild/sigma-release/bin/sigma.exe。
.PARAMETER TimeoutSeconds
全体の制限秒数。既定は120秒。
#>

[CmdletBinding()]
param([switch]$RunWindow,[string]$Sigma='',[ValidateRange(10,180)][int]$TimeoutSeconds=120)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if(-not $Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$program=(Get-Command $Sigma -ErrorAction Stop).Source
$work=Join-Path $root 'build/input-button-native'
[void][IO.Directory]::CreateDirectory($work)
$mutex=$null; $locked=$false; $process=$null; $started=$false; $window=[IntPtr]::Zero; $focused=$false
try {
    if($RunWindow){
        if(-not $IsWindows){throw 'Native button acceptance requires Windows.'}
        $mutex=[Threading.Mutex]::new($false,'Local\Apple2gsGuiAcceptance')
        $locked=$mutex.WaitOne(0)
        if(-not $locked){throw 'Another GUI acceptance is running.'}
    }
    $wrapper=Join-Path $work $(if($RunWindow){'run.fs'}else{'compile.fs'})
    $entry=if($RunWindow){'NB-MAIN'}else{'NB-HEADLESS'}
    [IO.File]::WriteAllText($wrapper,"INCLUDE tests/input-button-native.fs $entry BYE`n")
    if($RunWindow){
        foreach($name in @('control','phase')){
            $path=Join-Path $work $name
            if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path}
        }
        Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class Apple2gsOwnButtonNative {
 delegate bool Callback(IntPtr w,IntPtr d);
 [DllImport("user32.dll")] static extern bool EnumWindows(Callback c,IntPtr d);
 [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr w,out uint p);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr w,StringBuilder s,int n);
 [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr w);
 [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr w);
 static bool Own(IntPtr w,int target){uint p;GetWindowThreadProcessId(w,out p);var s=new StringBuilder(128);GetClassName(w,s,s.Capacity);return p==(uint)target&&s.ToString()=="SigmaGraphicsWindow"&&IsWindowVisible(w);}
 public static IntPtr Find(int target){IntPtr found=IntPtr.Zero;EnumWindows((w,d)=>{if(Own(w,target)){found=w;return false;}return true;},IntPtr.Zero);return found;}
 public static bool FocusOnce(IntPtr w,int target){if(!Own(w,target))throw new InvalidOperationException("Not the owned Sigma window.");SetForegroundWindow(w);return Foreground(w,target);}
 public static bool Foreground(IntPtr w,int target){return Own(w,target)&&GetForegroundWindow()==w;}
}
'@
    }
    $files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
    $files+=Get-Item (Join-Path $root 'tests/input-button-native.fs'),$PSCommandPath,$program,$wrapper
    function Get-ButtonHashes {
        @($files|Sort-Object FullName|ForEach-Object{[ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}})
    }
    $before=@(Get-ButtonHashes)
    [IO.File]::WriteAllText((Join-Path $work 'hashes-before.json'),($before|ConvertTo-Json -Depth 6))
    $info=[Diagnostics.ProcessStartInfo]::new()
    $info.FileName=$program; $info.WorkingDirectory=$root; $info.UseShellExecute=$false; $info.CreateNoWindow=$true
    $info.RedirectStandardOutput=$true; $info.RedirectStandardError=$true; $info.ArgumentList.Add($wrapper)
    $process=[Diagnostics.Process]::new();$process.StartInfo=$info;[void]$process.Start();$started=$true
    $outTask=$process.StandardOutput.ReadToEndAsync();$errTask=$process.StandardError.ReadToEndAsync()
    $deadline=[DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    if($RunWindow){
        $phase=Join-Path $work 'phase'
        $readyFound=$false
        while([DateTime]::UtcNow-lt$deadline){
            if($process.HasExited){throw 'Child exited before green/focus readiness.'}
            try{if([IO.File]::ReadAllText($phase)-eq'R'){$readyFound=$true;break}}catch [IO.IOException]{}
            Start-Sleep -Milliseconds 10
        }
        if(-not$readyFound){throw 'Green/focus readiness timed out before window activation.'}
        $window=[Apple2gsOwnButtonNative]::Find($process.Id)
        if($window-eq[IntPtr]::Zero){throw 'Owned visible Sigma window was not found.'}
        $focused=[Apple2gsOwnButtonNative]::FocusOnce($window,$process.Id)
        Write-Host "BUTTON-GREEN pid=$($process.Id) hwnd=$($window.ToInt64()): click central green once and release."
        $focusLimit=[DateTime]::UtcNow.AddSeconds(60)
        while(-not$focused-and[DateTime]::UtcNow-lt$focusLimit-and[DateTime]::UtcNow-lt$deadline){
            if($process.HasExited){throw 'Child exited while waiting for the initial click/focus.'}
            Start-Sleep -Milliseconds 20
            $focused=[Apple2gsOwnButtonNative]::Foreground($window,$process.Id)
        }
        if(-not$focused){throw 'Initial foreground focus timed out.'}
        [IO.File]::WriteAllText((Join-Path $work 'control'),'R')
        $last='R'
        while(-not$process.HasExited-and[DateTime]::UtcNow-lt$deadline){
            try{if([IO.File]::ReadAllText($phase)-eq'D'){break}}catch [IO.IOException]{}
            if(-not[Apple2gsOwnButtonNative]::Foreground($window,$process.Id)){
                try{if([IO.File]::ReadAllText($phase)-eq'D'){break}}catch [IO.IOException]{}
                if($process.WaitForExit(50)){break}
                throw 'Owned Sigma window lost foreground during the button acceptance.'
            }
            try{
                $now=[IO.File]::ReadAllText($phase)
                if($now-ne$last){
                    if($now-eq'B'){Write-Host 'BUTTON-BLUE: press centrally and drag left held into the red strip.'}
                    if($now-eq'Y'){Write-Host 'BUTTON-YELLOW: release left now.'}
                    $last=$now
                }
            }catch [IO.IOException]{}
            Start-Sleep -Milliseconds 10
        }
    }
    $remaining=[Math]::Max(1,[int]($deadline-[DateTime]::UtcNow).TotalMilliseconds)
    if(-not$process.WaitForExit($remaining)){throw 'Button acceptance child timed out.'}
    $stdout=$outTask.GetAwaiter().GetResult();$stderr=$errTask.GetAwaiter().GetResult()
    [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout)
    [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
    $after=@(Get-ButtonHashes)
    [IO.File]::WriteAllText((Join-Path $work 'hashes-after.json'),($after|ConvertTo-Json -Depth 6))
    $match=($before|ConvertTo-Json -Compress)-eq($after|ConvertTo-Json -Compress)
    if(-not$match){throw 'Button acceptance inputs changed.'}
    $marker=if($RunWindow){'INPUT-BUTTON-NATIVE-PASS'}else{'INPUT-BUTTON-HEADLESS-PASS'}
    if($process.ExitCode-ne0-or-not$stdout.Contains($marker)-or$stderr.Trim()){throw "Button acceptance failed (exit=$($process.ExitCode)).`n$stdout`n$stderr"}
    $result=[ordered]@{mode=if($RunWindow){'human-native'}else{'headless-parser'};openedWindow=[bool]$RunWindow
        fingerprintsMatch=$match;sigmaSHA256=(Get-FileHash -LiteralPath $program).Hash
        targetPID=$process.Id;targetHwnd=$window.ToInt64();foregroundConfirmed=$focused
        pointerOrKeyInjection=$false;output=$stdout.Trim()}
    $json=$result|ConvertTo-Json -Depth 6
    [IO.File]::WriteAllText((Join-Path $work 'result.json'),$json);$json
} catch {
    $failure=$_
    if($process-and$started){
        if(-not$process.HasExited){$process.Kill($true);[void]$process.WaitForExit(5000)}
        [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$outTask.GetAwaiter().GetResult())
        [IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$errTask.GetAwaiter().GetResult())
        $match=$null;try{
            $after=@(Get-ButtonHashes)
            [IO.File]::WriteAllText((Join-Path $work 'hashes-after.json'),($after|ConvertTo-Json -Depth 6))
            $match=($before|ConvertTo-Json -Compress)-eq($after|ConvertTo-Json -Compress)
        }catch{}
        [ordered]@{success=$false;error=$failure.Exception.Message;targetPID=$process.Id
            targetHwnd=$window.ToInt64();foregroundConfirmed=$focused;fingerprintsMatch=$match
            cleanup='owned child exited or was killed; no other process targeted'}|ConvertTo-Json -Depth 6|
            Set-Content -LiteralPath (Join-Path $work 'failure.json') -Encoding utf8
    }
    throw $failure
} finally {
    if($process){if($started-and-not$process.HasExited){$process.Kill($true);[void]$process.WaitForExit(5000)};$process.Dispose()}
    if($locked){$mutex.ReleaseMutex()};if($mutex){$mutex.Dispose()}
}
