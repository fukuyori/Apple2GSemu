# Windows message driver for the dedicated GUI acceptance child only.
function Initialize-GuiOsNative {
    if ('Apple2gsGuiOsWindow' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class Apple2gsGuiOsWindow {
    delegate bool EnumCallback(IntPtr window, IntPtr data);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumCallback callback, IntPtr data);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr window,StringBuilder name,int length);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
    [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr window);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr window);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll",SetLastError=true)] static extern bool PostMessage(IntPtr window,uint message,UIntPtr wparam,IntPtr lparam);
    static bool Matches(IntPtr window,int target) {
        uint process; GetWindowThreadProcessId(window,out process);
        var name=new StringBuilder(128);GetClassName(window,name,name.Capacity);
        return process==(uint)target && name.ToString()=="SigmaGraphicsWindow" && IsWindowVisible(window);
    }
    public static IntPtr Find(int target) {
        var found=new List<IntPtr>();
        EnumWindows((window,data)=>{if(Matches(window,target))found.Add(window);return true;},IntPtr.Zero);
        if(found.Count!=1)throw new InvalidOperationException("Expected exactly one owned Sigma window, found "+found.Count);
        return found[0];
    }
    public static bool Foreground(IntPtr window,int target) {
        return Matches(window,target) && GetForegroundWindow()==window;
    }
    public static bool TryFocus(IntPtr window,int target) {
        if(!Matches(window,target))throw new InvalidOperationException("Not the owned Sigma window");
        BringWindowToTop(window);SetForegroundWindow(window);return Foreground(window,target);
    }
    public static void Mouse(IntPtr window,int target,int x,int y,uint message,uint buttons) {
        if(!Foreground(window,target))throw new InvalidOperationException("Owned Sigma window lost foreground before mouse message");
        if(x<short.MinValue||x>short.MaxValue||y<short.MinValue||y>short.MaxValue)
            throw new ArgumentOutOfRangeException("client coordinate");
        if(message!=0x200&&message!=0x201&&message!=0x202)throw new ArgumentOutOfRangeException("mouse message");
        uint packed=((uint)(ushort)(short)y<<16)|(ushort)(short)x;
        if(!PostMessage(window,message,new UIntPtr(buttons),new IntPtr((long)packed)))
            throw new InvalidOperationException("Owned mouse PostMessage failed: "+Marshal.GetLastWin32Error());
    }
    public static void Close(IntPtr window,int target) {
        if(!Foreground(window,target))throw new InvalidOperationException("Owned Sigma window lost foreground before close");
        if(!PostMessage(window,0x10,UIntPtr.Zero,IntPtr.Zero))throw new InvalidOperationException("Owned WM_CLOSE failed");
    }
}
'@
}

function Invoke-GuiOsController {
    param([Diagnostics.Process]$Process,[string]$Work,[int]$TimeoutSeconds=900,[switch]$WaitForUiGate)
    Initialize-GuiOsNative
    $ready=Join-Path $Work 'ready'
    $control=Join-Path $Work 'control'
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $mutex=$null
    $locked=$false
    $window=[IntPtr]::Zero
    function Assert-GuiDeadline {
        if($clock.Elapsed.TotalSeconds -ge $TimeoutSeconds){throw 'GUI OS acceptance timed out.'}
    }
    function Wait-GuiMarker([string]$marker) {
        while(-not $Process.HasExited) {
            Assert-GuiDeadline
            try {if([IO.File]::ReadAllText($ready)-eq$marker){return $true}} catch [IO.IOException] {}
            Start-Sleep -Milliseconds 10
        }
        return $false
    }
    try {
        if(-not (Wait-GuiMarker '0')){return}
        Write-Host "GUI-BOOT-READY pid=$($Process.Id) work=$Work"
        if($WaitForUiGate) {
            $gate=Join-Path $Work 'allow-ui'
            Write-Host "GUI-UI-GATE $gate"
            while(-not(Test-Path -LiteralPath $gate)) {
                if($Process.HasExited){return}
                Assert-GuiDeadline
                Start-Sleep -Milliseconds 50
            }
        }
        $mutex=[Threading.Mutex]::new($false,'Local\Apple2gsGuiAcceptance')
        while(-not $locked) {
            if($Process.HasExited){return}
            Assert-GuiDeadline
            $locked=$mutex.WaitOne(0)
            if(-not $locked){Start-Sleep -Milliseconds 50}
        }
        Write-Host "GUI-OPENING pid=$($Process.Id)"
        [IO.File]::WriteAllText($control,'0')
        if(-not (Wait-GuiMarker 'R')){return}
        $window=[Apple2gsGuiOsWindow]::Find($Process.Id)
        $focused=[Apple2gsGuiOsWindow]::TryFocus($window,$Process.Id)
        if(-not $focused) {
            Write-Host "GUI-FOCUS-WAIT pid=$($Process.Id) hwnd=$($window.ToInt64()) timeoutSeconds=60"
            $focusStart=$clock.Elapsed.TotalSeconds
            while(-not $focused -and ($clock.Elapsed.TotalSeconds-$focusStart)-lt60) {
                if($Process.HasExited){return}
                Assert-GuiDeadline
                Start-Sleep -Milliseconds 50
                $focused=[Apple2gsGuiOsWindow]::Foreground($window,$Process.Id)
            }
            if(-not $focused){throw 'GUI OS window did not receive foreground focus.'}
        }
        $viewBytes=[IO.File]::ReadAllBytes((Join-Path $Work 'view.bin'))
        $cellBytes=$viewBytes.Length/4
        if($cellBytes-notin@(4,8)){throw 'Invalid view cell width.'}
        $view=@(0..3|ForEach-Object {if($cellBytes-eq8){[BitConverter]::ToInt64($viewBytes,$_ * 8)}else{[BitConverter]::ToInt32($viewBytes,$_ * 4)}})
        if($view[2]-le0-or$view[3]-le0){throw 'Invalid native image rectangle.'}
        [ordered]@{targetPID=$Process.Id;targetHwnd=$window.ToInt64();view=$view;mechanism='owned window PostMessage only'}|
            ConvertTo-Json|Set-Content -LiteralPath (Join-Path $Work 'native-target.json')
        [IO.File]::WriteAllText($control,'R')
        foreach($stage in @('A','B','C','D','E','F')) {
            if(-not (Wait-GuiMarker $stage)){return}
            if($stage-eq'F'){[Apple2gsGuiOsWindow]::Close($window,$Process.Id)}
            elseif($stage-eq'A'){[Apple2gsGuiOsWindow]::Mouse($window,$Process.Id,-1,-1,0x200,0)}
            else {
                $imageX=if($stage-eq'B'){60}else{90}
                $imageY=if($stage-eq'B'){64}else{46}
                $clientX=[int][Math]::Floor($view[0]+($imageX+0.5)*$view[2]/704.0)
                $clientY=[int][Math]::Floor($view[1]+($imageY+0.5)*$view[3]/464.0)
                $message=if($stage-eq'D'){0x201}elseif($stage-eq'E'){0x202}else{0x200}
                $buttons=if($stage-eq'D'){1}else{0}
                [Apple2gsGuiOsWindow]::Mouse($window,$Process.Id,$clientX,$clientY,$message,$buttons)
            }
            [IO.File]::WriteAllText($control,$stage)
        }
        while(-not $Process.HasExited){Assert-GuiDeadline;Start-Sleep -Milliseconds 10}
    } catch {
        if(-not $Process.HasExited){$Process.Kill($true);[void]$Process.WaitForExit(5000)}
        [ordered]@{success=$false;error=$_.Exception.Message;targetPID=$Process.Id;targetHwnd=$window.ToInt64()}|
            ConvertTo-Json|Set-Content -LiteralPath (Join-Path $Work 'controller-failure.json')
        throw
    } finally {
        if($locked){$mutex.ReleaseMutex()}
        if($mutex){$mutex.Dispose()}
    }
}
