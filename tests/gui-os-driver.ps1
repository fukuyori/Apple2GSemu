# Windows message driver for the dedicated GUI acceptance child only.
function Initialize-GuiOsNative {
    if ('Apple2gsGuiOsWindow' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class Apple2gsGuiOsWindow {
    [StructLayout(LayoutKind.Sequential)] struct Point {public int x,y;}
    [StructLayout(LayoutKind.Sequential)] struct Rect {public int left,top,right,bottom;}
    delegate bool EnumCallback(IntPtr window, IntPtr data);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumCallback callback, IntPtr data);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr window,StringBuilder name,int length);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
    [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr window);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr window);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll",SetLastError=true)] static extern bool PostMessage(IntPtr window,uint message,UIntPtr wparam,IntPtr lparam);
    [DllImport("user32.dll")] static extern bool GetCursorPos(out Point point);
    [DllImport("user32.dll")] static extern bool ScreenToClient(IntPtr window,ref Point point);
    [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr window,out Rect rect);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr window,out Rect rect);
    [DllImport("user32.dll")] static extern short GetAsyncKeyState(int key);
    [DllImport("user32.dll")] static extern IntPtr GetWindowDpiAwarenessContext(IntPtr window);
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern IntPtr SendMessageTimeout(IntPtr window,uint message,UIntPtr wparam,string text,uint flags,uint timeout,out UIntPtr result);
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
    // Process id and class only: the title of another program's window is not recorded.
    public static string ForegroundOwner() {
        var window=GetForegroundWindow();uint process;GetWindowThreadProcessId(window,out process);
        var name=new StringBuilder(128);GetClassName(window,name,name.Capacity);
        return process+" "+name;
    }
    public static bool TryFocus(IntPtr window,int target) {
        if(!Matches(window,target))throw new InvalidOperationException("Not the owned Sigma window");
        BringWindowToTop(window);SetForegroundWindow(window);return Foreground(window,target);
    }
    public static bool PhysicalLeftDown() {return GetAsyncKeyState(1)<0;}
    public static int[] CursorClient(IntPtr window,int target) {
        if(!Matches(window,target))throw new InvalidOperationException("Not the owned Sigma window");
        var context=GetWindowDpiAwarenessContext(window);
        if(context==IntPtr.Zero)throw new InvalidOperationException("Cannot observe the owned window DPI context");
        var previous=SetThreadDpiAwarenessContext(context);
        if(previous==IntPtr.Zero)throw new InvalidOperationException("Cannot observe cursor in the window DPI context");
        try {
            Point point;Rect client,outer;
            if(!GetCursorPos(out point)||!ScreenToClient(window,ref point)||!GetClientRect(window,out client)||!GetWindowRect(window,out outer))
                throw new InvalidOperationException("Cannot observe owned window cursor geometry");
            var top=new Point{x=outer.left,y=outer.top};
            if(!ScreenToClient(window,ref top))throw new InvalidOperationException("Cannot observe title bar bounds");
            return new int[]{point.x,point.y,client.right,client.bottom,top.y};
        } finally {SetThreadDpiAwarenessContext(previous);}
    }
    public static bool CursorOutside(IntPtr window,int target) {
        var point=CursorClient(window,target);
        return point[0]<0||point[1]<0||point[0]>=point[2]||point[1]>=point[3];
    }
    public static bool CursorOnTitle(IntPtr window,int target) {
        var point=CursorClient(window,target);
        return point[0]>=0&&point[0]<point[2]&&point[1]<0&&point[1]>=point[4];
    }
    public static void Title(IntPtr window,int target,string text) {
        if(!Matches(window,target))throw new InvalidOperationException("Not the owned Sigma title target");
        UIntPtr result;
        if(SendMessageTimeout(window,0x000C,UIntPtr.Zero,text,2,1000,out result)==IntPtr.Zero||result==UIntPtr.Zero)
            throw new InvalidOperationException("Owned title update failed or timed out");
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
    param([Diagnostics.Process]$Process,[string]$Work,[int]$TimeoutSeconds=900,[switch]$WaitForUiGate,[switch]$PhysicalMouse)
    Initialize-GuiOsNative
    $ready=Join-Path $Work 'ready'
    $control=Join-Path $Work 'control'
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $mutex=$null
    $locked=$false
    $window=[IntPtr]::Zero
    $monitorForeground=$false
    $monitorHold=$false
    $requireCursorOutside=$false
    $observations=[Collections.Generic.List[object]]::new()
    function Assert-GuiDeadline {
        if($clock.Elapsed.TotalSeconds -ge $TimeoutSeconds){throw 'GUI OS acceptance timed out.'}
    }
    function Wait-GuiMarker([string]$marker) {
        while(-not $Process.HasExited) {
            Assert-GuiDeadline
            Assert-GuiInteraction
            try {if([IO.File]::ReadAllText($ready)-eq$marker){return $true}} catch [IO.IOException] {}
            Start-Sleep -Milliseconds 10
        }
        return $false
    }
    function Assert-GuiInteraction {
        if($monitorForeground-and-not[Apple2gsGuiOsWindow]::Foreground($window,$Process.Id)){
            $owner=[Apple2gsGuiOsWindow]::ForegroundOwner()
            $name=(Get-Process -Id ([int]($owner-split' ')[0]) -ErrorAction SilentlyContinue).ProcessName
            throw "Owned Sigma lost foreground during the GUI test. Foreground: $name $owner"
        }
        if($monitorHold-and-not[Apple2gsGuiOsWindow]::PhysicalLeftDown()){throw 'File was released before the release cue; the gesture was interrupted.'}
        if($requireCursorOutside-and-not[Apple2gsGuiOsWindow]::CursorOutside($window,$Process.Id)){throw 'Keep the physical cursor on the title bar until the File cue.'}
    }
    function Record-GuiInteraction([string]$stage) {
        $observations.Add([ordered]@{time=[DateTimeOffset]::Now.ToString('o');stage=$stage
            foreground=[Apple2gsGuiOsWindow]::Foreground($window,$Process.Id)
            physicalLeftDown=[Apple2gsGuiOsWindow]::PhysicalLeftDown()
            cursorClient=@([Apple2gsGuiOsWindow]::CursorClient($window,$Process.Id))})
        $observations.ToArray()|ConvertTo-Json -Depth 5|Set-Content -LiteralPath (Join-Path $Work 'native-interactions.json')
    }
    try {
        [ordered]@{targetPID=$Process.Id;executable=$Process.StartInfo.FileName;work=$Work
            physicalMouse=[bool]$PhysicalMouse;timeoutSeconds=$TimeoutSeconds;started=[DateTimeOffset]::Now.ToString('o')}|
            ConvertTo-Json|Set-Content -LiteralPath (Join-Path $Work 'controller-process.json')
        Write-Host "GUI-BOOT-RUNNING pid=$($Process.Id) work=$Work"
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
        $titleArmed=$PhysicalMouse-and-not[Apple2gsGuiOsWindow]::PhysicalLeftDown()
        if($PhysicalMouse){[Apple2gsGuiOsWindow]::Title($window,$Process.Id,'Apple IIgs試験：タイトル文字をクリックして待つ')}
        $focused=[Apple2gsGuiOsWindow]::TryFocus($window,$Process.Id)
        if(-not $focused-and-not$PhysicalMouse) {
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
        if($PhysicalMouse){
            $titleStart=$clock.Elapsed.TotalSeconds;$titlePressed=$false;$titleReleased=$false
            Write-Host 'GUI-TITLE-CLICK: click the title text once, release, and keep the cursor there.'
            while(($clock.Elapsed.TotalSeconds-$titleStart)-lt60){
                if($Process.HasExited){return};Assert-GuiDeadline
                $foreground=[Apple2gsGuiOsWindow]::Foreground($window,$Process.Id)
                $down=[Apple2gsGuiOsWindow]::PhysicalLeftDown()
                if(-not$down){$titleArmed=$true}
                if($titleArmed-and$foreground-and$down-and[Apple2gsGuiOsWindow]::CursorOnTitle($window,$Process.Id)){$titlePressed=$true}
                if($titlePressed-and$foreground-and-not$down){$titleReleased=$true;break}
                Start-Sleep -Milliseconds 5
            }
            if(-not$titleReleased){throw 'Owned Sigma did not receive a title-bar click and release.'}
            Record-GuiInteraction 'title-click-released'
            [Apple2gsGuiOsWindow]::Title($window,$Process.Id,'Apple IIgs試験：受付済み。カーソルをここに置いたまま待つ')
            $requireCursorOutside=$true
        }
        $monitorForeground=$true
        $viewBytes=[IO.File]::ReadAllBytes((Join-Path $Work 'view.bin'))
        $cellBytes=$viewBytes.Length/4
        if($cellBytes-notin@(4,8)){throw 'Invalid view cell width.'}
        $view=@(0..3|ForEach-Object {if($cellBytes-eq8){[BitConverter]::ToInt64($viewBytes,$_ * 8)}else{[BitConverter]::ToInt32($viewBytes,$_ * 4)}})
        if($view[2]-le0-or$view[3]-le0){throw 'Invalid native image rectangle.'}
        [ordered]@{targetPID=$Process.Id;targetHwnd=$window.ToInt64();view=$view;physicalMouse=[bool]$PhysicalMouse;mechanism='owned window setup and optional human File press'}|
            ConvertTo-Json|Set-Content -LiteralPath (Join-Path $Work 'native-target.json')
        [IO.File]::WriteAllText($control,'R')
        foreach($stage in @('A','B','C','D','E','F')) {
            if(-not (Wait-GuiMarker $stage)){return}
            Assert-GuiInteraction
            if($PhysicalMouse-and$stage-eq'D'){
                $requireCursorOutside=$false
                [Apple2gsGuiOsWindow]::Title($window,$Process.Id,'Apple IIgs試験：Fileを押したまま待つ')
                Write-Host 'GUI-FILE-HOLD: press File and hold until the title says to release.'
                $pressStart=$clock.Elapsed.TotalSeconds;$pressed=$false
                while(($clock.Elapsed.TotalSeconds-$pressStart)-lt60){
                    if($Process.HasExited){return};Assert-GuiDeadline;Assert-GuiInteraction
                    if([Apple2gsGuiOsWindow]::PhysicalLeftDown()){
                        $point=[Apple2gsGuiOsWindow]::CursorClient($window,$Process.Id)
                        $imageX=[int][Math]::Floor(($point[0]-$view[0])*704.0/$view[2])
                        $imageY=[int][Math]::Floor(($point[1]-$view[1])*464.0/$view[3])
                        if($imageX-lt70-or$imageX-gt115-or$imageY-lt32-or$imageY-gt60){throw 'The File press landed outside the expected menu-title region.'}
                        $pressed=$true;break
                    }
                    Start-Sleep -Milliseconds 5
                }
                if(-not$pressed){throw 'Timed out waiting for the physical File press.'}
                Record-GuiInteraction 'physical-File-down';$monitorHold=$true
            }
            elseif($PhysicalMouse-and$stage-eq'E'){
                [Apple2gsGuiOsWindow]::Title($window,$Process.Id,'Apple IIgs試験：ボタンを離してください')
                Assert-GuiInteraction
                Record-GuiInteraction 'release-cue-issued'
                $monitorHold=$false
                Write-Host 'GUI-FILE-RELEASE: release the left button, then keep the cursor still.'
                $releaseStart=$clock.Elapsed.TotalSeconds
                while([Apple2gsGuiOsWindow]::PhysicalLeftDown()){
                    if($Process.HasExited){return};Assert-GuiDeadline;Assert-GuiInteraction
                    if(($clock.Elapsed.TotalSeconds-$releaseStart)-ge60){throw 'Timed out waiting for the physical File release.'}
                    Start-Sleep -Milliseconds 5
                }
                Record-GuiInteraction 'physical-File-up'
            }
            elseif($stage-eq'F'){[Apple2gsGuiOsWindow]::Close($window,$Process.Id);$monitorForeground=$false}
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
