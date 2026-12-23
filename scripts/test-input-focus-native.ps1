#requires -Version 7.0
[CmdletBinding()]
param([string]$Sigma='', [switch]$Run, [switch]$HeldOnly, [switch]$PhysicalMouse, [switch]$MinimizeAfterHold, [switch]$RestoreAfterMinimize, [ValidateRange(30,600)][int]$TimeoutSeconds=240)
$ErrorActionPreference='Stop'
if($HeldOnly-and-not$Run){throw '-HeldOnly requires -Run.'}
if($PhysicalMouse-and-not$HeldOnly){throw '-PhysicalMouse requires -Run -HeldOnly.'}
if($MinimizeAfterHold-and-not$PhysicalMouse){throw '-MinimizeAfterHold requires -Run -HeldOnly -PhysicalMouse.'}
if($RestoreAfterMinimize-and-not$MinimizeAfterHold){throw '-RestoreAfterMinimize requires -Run -HeldOnly -PhysicalMouse -MinimizeAfterHold.'}
if(-not $IsWindows){throw 'Windows native acceptance only.'}
$root=Split-Path -Parent $PSScriptRoot
if(-not $Sigma){$Sigma=Join-Path $root 'build/sigma-release/bin/sigma.exe'}
$work=Join-Path $root 'build/input-focus-native'
[void][IO.Directory]::CreateDirectory($work)
$control=Join-Path $work 'control'; $ready=Join-Path $work 'ready'
Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Threading;
using System.Runtime.InteropServices;
public static class Apple2gsFocusPair {
 delegate bool EnumCallback(IntPtr window,IntPtr data);
 [UnmanagedFunctionPointer(CallingConvention.Winapi)] delegate IntPtr SinkProcedure(IntPtr w,uint m,UIntPtr wp,IntPtr lp);
 [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)] struct WindowClass {public uint size,style;public IntPtr procedure;public int classExtra,windowExtra;public IntPtr instance,icon,cursor,background;public string menuName,className;public IntPtr smallIcon;}
 const string SinkClass="Apple2gsFocusSinkWindow";
 static readonly SinkProcedure sinkProcedure=(w,m,wp,lp)=>DefWindowProc(w,m,wp,lp);
 [StructLayout(LayoutKind.Sequential)] struct Rect { public int left,top,right,bottom; }
 [StructLayout(LayoutKind.Sequential)] struct Point { public int x,y; }
 [StructLayout(LayoutKind.Sequential)] struct Msg { public IntPtr hwnd; public uint message; public UIntPtr wp; public IntPtr lp; public uint time; public Point pt; public uint privateData; }
 [StructLayout(LayoutKind.Sequential)] struct Gui { public uint size,flags; public IntPtr active,focus,capture,menu,move,caret; public Rect caretRect; }
 [DllImport("user32.dll")] static extern bool EnumWindows(EnumCallback callback,IntPtr data);
 [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window,out uint pid);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr window,StringBuilder name,int n);
 [DllImport("user32.dll")] static extern bool IsWindow(IntPtr window);
 [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
 [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr window);
 [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll",SetLastError=true)] static extern bool PostMessage(IntPtr window,uint message,UIntPtr wp,IntPtr lp);
 [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr window,out Rect rect);
 [DllImport("user32.dll")] static extern bool GetCursorPos(out Point point);
 [DllImport("user32.dll")] static extern bool ScreenToClient(IntPtr window,ref Point point);
 [DllImport("user32.dll")] static extern bool GetGUIThreadInfo(uint thread,ref Gui gui);
 [DllImport("user32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern IntPtr CreateWindowEx(uint ex,string cls,string title,uint style,int x,int y,int w,int h,IntPtr parent,IntPtr menu,IntPtr instance,IntPtr data);
 [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr window,int command);
 [DllImport("user32.dll")] static extern bool ShowWindowAsync(IntPtr window,int command);
 [DllImport("user32.dll")] static extern bool IsIconic(IntPtr window);
 [DllImport("user32.dll")] static extern short GetAsyncKeyState(int key);
 [DllImport("user32.dll")] static extern int GetMessage(out Msg message,IntPtr window,uint min,uint max);
 [DllImport("user32.dll")] static extern bool TranslateMessage(ref Msg message);
 [DllImport("user32.dll")] static extern IntPtr DispatchMessage(ref Msg message);
 [DllImport("user32.dll")] static extern bool DestroyWindow(IntPtr window);
 [DllImport("user32.dll")] static extern bool PostThreadMessage(uint thread,uint message,UIntPtr wp,IntPtr lp);
 [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
 [DllImport("user32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern ushort RegisterClassEx(ref WindowClass cls);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern bool UnregisterClass(string cls,IntPtr instance);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern IntPtr DefWindowProc(IntPtr w,uint m,UIntPtr wp,IntPtr lp);
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode)] static extern IntPtr GetModuleHandle(string name);
 static IntPtr sink; static Thread thread; static uint sinkThread; static string failure;
 static readonly ManualResetEventSlim started=new ManualResetEventSlim(false);
 static string Class(IntPtr w){var s=new StringBuilder(128);GetClassName(w,s,s.Capacity);return s.ToString();}
 static bool Native(IntPtr w,int pid){uint p;GetWindowThreadProcessId(w,out p);return IsWindow(w)&&p==(uint)pid&&Class(w)=="SigmaGraphicsWindow";}
 static bool Sink(IntPtr w){uint p;GetWindowThreadProcessId(w,out p);return w==sink&&IsWindow(w)&&p==(uint)System.Diagnostics.Process.GetCurrentProcess().Id&&Class(w)==SinkClass;}
 public static IntPtr Find(int pid){IntPtr result=IntPtr.Zero;EnumWindows((w,d)=>{if(Native(w,pid)&&IsWindowVisible(w)){result=w;return false;}return true;},IntPtr.Zero);return result;}
 public static IntPtr StartSink(){thread=new Thread(()=>{try{sinkThread=GetCurrentThreadId();var instance=GetModuleHandle(null);var cls=new WindowClass();cls.size=(uint)Marshal.SizeOf<WindowClass>();cls.procedure=Marshal.GetFunctionPointerForDelegate(sinkProcedure);cls.instance=instance;cls.background=new IntPtr(6);cls.className=SinkClass;if(RegisterClassEx(ref cls)==0)throw new Exception("RegisterClassEx failed "+Marshal.GetLastWin32Error());sink=CreateWindowEx(0,SinkClass,"Apple2gs Focus Sink (test only)",0x00CF0000,80,80,360,180,IntPtr.Zero,IntPtr.Zero,instance,IntPtr.Zero);if(sink==IntPtr.Zero)throw new Exception("CreateWindowEx failed "+Marshal.GetLastWin32Error());ShowWindow(sink,4);}catch(Exception e){failure=e.Message;}finally{started.Set();}if(sink!=IntPtr.Zero){Msg m;while(GetMessage(out m,IntPtr.Zero,0,0)>0){TranslateMessage(ref m);DispatchMessage(ref m);}if(IsWindow(sink))DestroyWindow(sink);UnregisterClass(SinkClass,GetModuleHandle(null));}});thread.SetApartmentState(ApartmentState.STA);thread.IsBackground=true;thread.Start();if(!started.Wait(5000)||failure!=null||sink==IntPtr.Zero)throw new Exception(failure??"Sink creation timeout");return sink;}
 public static void CloseSink(){if(thread!=null){PostThreadMessage(sinkThread,0x12,UIntPtr.Zero,IntPtr.Zero);if(!thread.Join(5000))throw new Exception("Sink thread did not exit");thread=null;sink=IntPtr.Zero;}}
 public static bool Focus(IntPtr w,int pid,bool second){if(!(second?Sink(w):Native(w,pid)))throw new Exception("Focus target is not the owned test pair");SetForegroundWindow(w);return GetForegroundWindow()==w;}
 public static bool Foreground(IntPtr w,int pid,bool second){return(second?Sink(w):Native(w,pid))&&GetForegroundWindow()==w;}
 public static void Minimize(IntPtr w,int pid){CheckNative(w,pid);if(!ShowWindowAsync(w,6))throw new Exception("Owned window minimize request failed");}
 public static bool Minimized(IntPtr w,int pid){return Native(w,pid)&&IsIconic(w);}
 public static bool PhysicalLeftDown(){return GetAsyncKeyState(1)<0;}
 public static void Restore(IntPtr w,int pid){if(!Native(w,pid)||!IsIconic(w))throw new Exception("Restore target is not the owned minimized window");if(!ShowWindowAsync(w,9))throw new Exception("Owned window restore request failed");}
 public static bool CursorInside(IntPtr w,int pid){if(!Native(w,pid))return false;Point q;Rect r;return GetCursorPos(out q)&&ScreenToClient(w,ref q)&&GetClientRect(w,out r)&&q.x>=0&&q.y>=0&&q.x<r.right&&q.y<r.bottom;}
 public static string Observe(IntPtr w,int pid){if(!Native(w,pid))return"native-gone";uint p;uint t=GetWindowThreadProcessId(w,out p);Gui g=new Gui();g.size=(uint)Marshal.SizeOf<Gui>();bool ok=GetGUIThreadInfo(t,ref g);Point q;GetCursorPos(out q);ScreenToClient(w,ref q);Rect r;GetClientRect(w,out r);IntPtr f=GetForegroundWindow();return "foreground="+(f==w?"sigma":f==sink?"sink":"other")+";nativeFocus="+(ok&&g.focus==w)+";nativeCapture="+(ok&&g.capture==w)+";cursorInside="+(q.x>=0&&q.y>=0&&q.x<r.right&&q.y<r.bottom)+";cursor="+q.x+","+q.y;}
 static void CheckNative(IntPtr w,int pid){if(!Native(w,pid)||GetForegroundWindow()!=w)throw new Exception("Message target is not the owned foreground Sigma window");}
 public static void Key(IntPtr w,int pid,int key,int make,bool ext,bool up,bool system){CheckNative(w,pid);long bits=1L|((long)make<<16);if(ext)bits|=1L<<24;if(system&&up)bits|=1L<<29;if(up)bits|=(1L<<30)|(1L<<31);if(!PostMessage(w,(uint)(system?(up?0x105:0x104):(up?0x101:0x100)),new UIntPtr((uint)key),new IntPtr(bits)))throw new Exception("PostMessage key failed");}
 public static void Mouse(IntPtr w,int pid,int which,bool far,bool moved){CheckNative(w,pid);Rect r;GetClientRect(w,out r);int x=far?r.right*3/4:r.right/2,y=far?r.bottom*3/4:r.bottom/2;if(moved){x+=8;y+=8;}int packed=(x&65535)|((y&65535)<<16);uint msg=(uint)(which==1?0x201:which==2?0x202:0x200);if(!PostMessage(w,msg,new UIntPtr((uint)(which==1?1:0)),new IntPtr(packed)))throw new Exception("PostMessage mouse failed");}
}
'@
$program=Join-Path $work 'compile.fs'
if(-not $Run){[IO.File]::WriteAllText($program,"TRUE CONSTANT FN-COMPILE-ONLY`nINCLUDE tests/input-focus-native.fs`n")}
if($HeldOnly){$program=Join-Path $work 'held-only.fs';$mouseFlag=if($PhysicalMouse){"TRUE CONSTANT FN-PHYSICAL-MOUSE`n"}else{''};$lossFlag=if($MinimizeAfterHold){"TRUE CONSTANT FN-FOCUS-LOSS-ONLY`n"}else{''};$restoreFlag=if($RestoreAfterMinimize){"TRUE CONSTANT FN-RESTORE-ONLY`n"}else{''};[IO.File]::WriteAllText($program,"TRUE CONSTANT FN-HELD-ONLY`n${mouseFlag}${lossFlag}${restoreFlag}INCLUDE tests/input-focus-native.fs`n")}
$info=[Diagnostics.ProcessStartInfo]::new()
$info.FileName=(Get-Command $Sigma -ErrorAction Stop).Source;$info.WorkingDirectory=$root
$info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
$info.ArgumentList.Add($(if($Run-and-not$HeldOnly){'tests/input-focus-native.fs'}else{$program}))
$files=@(Get-ChildItem (Join-Path $root 'src') -Recurse -File -Filter '*.fs')
$files+=Get-Item (Join-Path $root 'tests/input-focus-native.fs'),$PSCommandPath,$info.FileName
if(-not $Run-or$HeldOnly){$files+=Get-Item $program}
function Get-FocusFingerprints {@($files|Sort-Object FullName|ForEach-Object{[ordered]@{file=[IO.Path]::GetRelativePath($root,$_.FullName);sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}})}
$before=@(Get-FocusFingerprints)
$process=[Diagnostics.Process]::new();$process.StartInfo=$info
$mutex=$null;$locked=$false;$started=$false;$observations=[Collections.Generic.List[object]]::new();$focusWaits=[Collections.Generic.List[string]]::new();$window=[IntPtr]::Zero;$sink=[IntPtr]::Zero
try{
 if($Run){$mutex=[Threading.Mutex]::new($false,'Local\Apple2gsGuiAcceptance');$locked=$mutex.WaitOne(0);if(-not $locked){throw 'Another GUI acceptance is running.'};foreach($path in @($ready,$control)){if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path}}}
 [void]$process.Start();$started=$true;$outTask=$process.StandardOutput.ReadToEndAsync();$errTask=$process.StandardError.ReadToEndAsync()
 $deadline=[DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
 function Observe-Focus([string]$stage){$observations.Add([ordered]@{time=[DateTimeOffset]::Now.ToString('o');stage=$stage;state=[Apple2gsFocusPair]::Observe($window,$process.Id)})}
 function Wait-Marker([string]$marker){
  $lastState='';$nextObservation=[DateTime]::UtcNow
  while([DateTime]::UtcNow-lt $deadline){
   if($Run-and$window-ne[IntPtr]::Zero-and[DateTime]::UtcNow-ge$nextObservation){
    $state=[Apple2gsFocusPair]::Observe($window,$process.Id)
    if($state-ne$lastState){$observations.Add([ordered]@{time=[DateTimeOffset]::Now.ToString('o');stage="waiting-$marker";state=$state});$lastState=$state}
    $nextObservation=[DateTime]::UtcNow.AddMilliseconds(100)
   }
   if($process.HasExited){throw "Sigma exited before $marker"}
   try{if([IO.File]::ReadAllText($ready)-eq $marker){return}}catch [IO.IOException] {}
   Start-Sleep -Milliseconds 5
  };throw "Marker timeout $marker"
 }
 function Ack([string]$stage){[IO.File]::WriteAllText($control,$stage)}
 function Focus-Owned([IntPtr]$target,[bool]$second,[string]$label){Observe-Focus "before-$label";$ok=[Apple2gsFocusPair]::Focus($target,$process.Id,$second);if(-not $ok){$focusWaits.Add($label);Write-Host "FOCUS-NATIVE-WAIT target=$label pid=$(if($second){$PID}else{$process.Id}) hwnd=$($target.ToInt64()) seconds=60"};$end=[DateTime]::UtcNow.AddSeconds(60);$last='';while(-not $ok-and [DateTime]::UtcNow-lt $end-and [DateTime]::UtcNow-lt $deadline){if($process.HasExited){throw 'Owned Sigma exited during focus wait'};$s=[Apple2gsFocusPair]::Observe($window,$process.Id);if($s-ne $last){Observe-Focus "waiting-$label";$last=$s};Start-Sleep -Milliseconds 20;$ok=[Apple2gsFocusPair]::Foreground($target,$process.Id,$second)};Observe-Focus "after-$label";if(-not $ok){throw "Normal focus to $label requires a click; finite wait expired"}}
 if($Run){
  Wait-Marker 'R';$window=[Apple2gsFocusPair]::Find($process.Id);if($window-eq[IntPtr]::Zero){throw 'Owned SigmaGraphicsWindow not found'}
  Focus-Owned $window $false 'sigma-initial';Ack 'R'
  if(-not$PhysicalMouse){Wait-Marker 'A';[Apple2gsFocusPair]::Mouse($window,$process.Id,0,$false,$false);Start-Sleep -Milliseconds 30;Ack 'A'}
  Wait-Marker 'H';[Apple2gsFocusPair]::Key($window,$process.Id,0x5B,0x5B,$true,$false,$false);[Apple2gsFocusPair]::Key($window,$process.Id,0x12,0x38,$false,$false,$true);if(-not$PhysicalMouse){[Apple2gsFocusPair]::Mouse($window,$process.Id,1,$false,$false)};Start-Sleep -Milliseconds 30;Observe-Focus 'held-messages';Ack 'H'
  if($MinimizeAfterHold){
   Wait-Marker 'L';[Apple2gsFocusPair]::Key($window,$process.Id,0x41,0x1E,$false,$false,$false);[Apple2gsFocusPair]::Key($window,$process.Id,0x41,0x1E,$false,$true,$false);Start-Sleep -Milliseconds 30
   Observe-Focus 'before-minimize'
   $physicalBefore=[Apple2gsFocusPair]::PhysicalLeftDown()
   [Apple2gsFocusPair]::Minimize($window,$process.Id)
   $minimizeDeadline=[DateTime]::UtcNow.AddSeconds(2)
   while(-not[Apple2gsFocusPair]::Minimized($window,$process.Id)){
    if($process.HasExited-or[DateTime]::UtcNow-ge$minimizeDeadline-or[DateTime]::UtcNow-ge$deadline){throw 'Owned window did not minimize within the finite wait'}
    Start-Sleep -Milliseconds 5
   }
   Observe-Focus 'after-minimize'
   $observations.Add([ordered]@{time=[DateTimeOffset]::Now.ToString('o');stage='minimize-physical-button';before=$physicalBefore;after=[Apple2gsFocusPair]::PhysicalLeftDown();minimized=$true})
   Ack 'L'
  }
  if($RestoreAfterMinimize){
   Wait-Marker 'B'
   $releaseDeadline=[DateTime]::UtcNow.AddSeconds(10)
   while([Apple2gsFocusPair]::PhysicalLeftDown()){
    if($process.HasExited-or[DateTime]::UtcNow-ge$releaseDeadline-or[DateTime]::UtcNow-ge$deadline){throw 'Initial physical mouse button was not released within the finite wait'}
    Start-Sleep -Milliseconds 5
   }
   Observe-Focus 'before-restore';[Apple2gsFocusPair]::Restore($window,$process.Id)
   $restoreDeadline=[DateTime]::UtcNow.AddSeconds(2)
   while([Apple2gsFocusPair]::Minimized($window,$process.Id)){
    if($process.HasExited-or[DateTime]::UtcNow-ge$restoreDeadline-or[DateTime]::UtcNow-ge$deadline){throw 'Owned window did not restore within the finite wait'}
    Start-Sleep -Milliseconds 5
   }
   [void][Apple2gsFocusPair]::Focus($window,$process.Id,$false)
   Write-Host "FOCUS-RETURN-CLICK: click the centre of the restored Sigma and release; pid=$($process.Id)"
   $returnDeadline=[DateTime]::UtcNow.AddSeconds(60);$returnPressed=$false;$returnDone=$false
   while([DateTime]::UtcNow-lt$returnDeadline-and[DateTime]::UtcNow-lt$deadline){
    if($process.HasExited){throw 'Owned child exited before the return click'}
    $foreground=[Apple2gsFocusPair]::Foreground($window,$process.Id,$false)
    $down=[Apple2gsFocusPair]::PhysicalLeftDown()
    if($foreground-and$down-and[Apple2gsFocusPair]::CursorInside($window,$process.Id)){$returnPressed=$true}
    if($returnPressed-and$foreground-and-not$down){$returnDone=$true;break}
    Start-Sleep -Milliseconds 5
   }
   if(-not$returnDone){throw 'Restored Sigma did not receive a click and release within the finite wait'}
   Observe-Focus 'return-click-released';Ack 'B'
   Wait-Marker 'T';[Apple2gsFocusPair]::Key($window,$process.Id,0x41,0x1E,$false,$false,$false);[Apple2gsFocusPair]::Key($window,$process.Id,0x41,0x1E,$false,$true,$false);Start-Sleep -Milliseconds 30;Ack 'T'
  }
  if(-not $HeldOnly){
  Wait-Marker 'L';[Apple2gsFocusPair]::Key($window,$process.Id,0x41,0x1E,$false,$false,$false);[Apple2gsFocusPair]::Key($window,$process.Id,0x41,0x1E,$false,$true,$false);Start-Sleep -Milliseconds 30;Observe-Focus 'before-sink-create';$sink=[Apple2gsFocusPair]::StartSink();Observe-Focus 'after-sink-create';Focus-Owned $sink $true 'sink-loss';Ack 'L'
  Wait-Marker 'B';Focus-Owned $window $false 'sigma-return';[Apple2gsFocusPair]::Mouse($window,$process.Id,0,$true,$false);Start-Sleep -Milliseconds 30;Ack 'B'
  Wait-Marker 'M';[Apple2gsFocusPair]::Mouse($window,$process.Id,0,$true,$true);Start-Sleep -Milliseconds 30;Ack 'M'
  Wait-Marker 'T';[Apple2gsFocusPair]::Key($window,$process.Id,0x41,0x1E,$false,$false,$false);[Apple2gsFocusPair]::Key($window,$process.Id,0x41,0x1E,$false,$true,$false);[Apple2gsFocusPair]::Mouse($window,$process.Id,1,$true,$true);[Apple2gsFocusPair]::Mouse($window,$process.Id,2,$true,$true);Start-Sleep -Milliseconds 30;Ack 'T'
  }
  if($HeldOnly){while(-not$process.HasExited-and[DateTime]::UtcNow-lt$deadline){Observe-Focus 'waiting-held-exit';Start-Sleep -Milliseconds 100}}
 }
 $remaining=[Math]::Max(1,[int]($deadline-[DateTime]::UtcNow).TotalMilliseconds)
 if(-not $process.WaitForExit($remaining)){throw 'Owned focus child timed out'}
 $stdout=$outTask.GetAwaiter().GetResult();$stderr=$errTask.GetAwaiter().GetResult()
 [IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$stdout);[IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$stderr)
 $after=@(Get-FocusFingerprints);$match=($before|ConvertTo-Json -Compress)-eq($after|ConvertTo-Json -Compress)
 if(-not $match){throw 'Focus test inputs changed during execution'}
 $marker=if($RestoreAfterMinimize){'INPUT-FOCUS-RESTORE-NATIVE-PASS'}elseif($MinimizeAfterHold){'INPUT-FOCUS-LOSS-NATIVE-PASS'}elseif($HeldOnly){'INPUT-HELD-NATIVE-PASS'}elseif($Run){'INPUT-FOCUS-NATIVE-PASS'}else{'INPUT-FOCUS-NATIVE-COMPILED'}
 if($process.ExitCode-ne 0-or $stderr.Trim()-or -not $stdout.Contains($marker)){throw "Focus test failed (exit=$($process.ExitCode)).`n$stdout`n$stderr"}
 $result=[ordered]@{compileOnly=(-not $Run);heldOnly=[bool]$HeldOnly;physicalMouse=[bool]$PhysicalMouse;sigma=$info.FileName;sha256=(Get-FileHash $info.FileName).Hash;fingerprintsMatch=$match;targetPID=$process.Id;targetHwnd=$window.ToInt64();sinkPID=$(if($sink-ne[IntPtr]::Zero){$PID}else{0});sinkHwnd=$sink.ToInt64();mechanism=$(if($PhysicalMouse){'Human mouse hold and owned key PostMessage; no pointer injection'}else{'Owned native PostMessage and normal SetForegroundWindow; no fake focus messages'});physicalHumanKeyAcceptance=$false;focusWaits=$focusWaits.ToArray();observations=$observations.ToArray();output=$stdout.Trim()}
 $result['minimizeAfterHold']=[bool]$MinimizeAfterHold
 $result['restoreAfterMinimize']=[bool]$RestoreAfterMinimize
 $json=$result|ConvertTo-Json -Depth 6;[IO.File]::WriteAllText((Join-Path $work $(if($Run){'result.json'}else{'compile-result.json'})),$json);$json
}catch{
 $failure=$_
 if($Run-and$started-and-not$process.HasExited-and$window-ne[IntPtr]::Zero){try{Observe-Focus 'failure-before-cleanup'}catch{}}
 if($started){if(-not $process.HasExited){$process.Kill($true);[void]$process.WaitForExit(5000)};if($outTask){[IO.File]::WriteAllText((Join-Path $work 'stdout.log'),$outTask.GetAwaiter().GetResult())};if($errTask){[IO.File]::WriteAllText((Join-Path $work 'stderr.log'),$errTask.GetAwaiter().GetResult())}}
 $failureMatch=$null;try{$failureMatch=(($before|ConvertTo-Json -Compress)-eq(@(Get-FocusFingerprints)|ConvertTo-Json -Compress))}catch{}
 [ordered]@{success=$false;compileOnly=(-not $Run);heldOnly=[bool]$HeldOnly;physicalMouse=[bool]$PhysicalMouse;fingerprintsMatch=$failureMatch;targetPID=$(if($started){$process.Id}else{0});targetHwnd=$window.ToInt64();sinkPID=$(if($sink-ne[IntPtr]::Zero){$PID}else{0});sinkHwnd=$sink.ToInt64();error=$failure.Exception.Message;observations=$observations.ToArray();cleanup='Only the owned child and dedicated sink targeted'}|ConvertTo-Json -Depth 6|Set-Content (Join-Path $work 'failure.json')
 throw $failure
}finally{
 try{[Apple2gsFocusPair]::CloseSink()}finally{if($started-and -not $process.HasExited){$process.Kill($true);[void]$process.WaitForExit(5000)};$process.Dispose();if($mutex){if($locked){$mutex.ReleaseMutex()};$mutex.Dispose()}}
}
