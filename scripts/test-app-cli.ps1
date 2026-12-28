#requires -Version 7.0
<#
.SYNOPSIS
Check the command line of the standalone player with a small saved executable. No window.
#>
[CmdletBinding()]
param([string]$Sigma='sigma')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$exe=(Get-Command $Sigma -ErrorAction Stop).Source
$relative='build/app-cli-'+[guid]::NewGuid().ToString('N')
$work=Join-Path $root $relative
[void][IO.Directory]::CreateDirectory($work)
$version=[IO.File]::ReadAllText((Join-Path $root 'VERSION')).Trim()
if($version-notmatch'^\d+\.\d+\.\d+$'){throw 'VERSION is not a version number.'}
[IO.File]::WriteAllText((Join-Path $work 'build.fs'),@"
: GS-APP-VERSION S" $version" ;
INCLUDE src/app-cli.fs
: SHOW ( option -- ) DUP GS-APP-GIVEN? IF DUP GS-APP-NAME TYPE ." =[" GS-APP-VALUE TYPE ." ]" CR ELSE DROP THEN ;
: MAIN GS-APP-ARGUMENTS CASE
 GS-APP-START OF ." START" CR GS-APP-ROM SHOW GS-APP-MCU-ROM SHOW GS-APP-PRAM SHOW GS-APP-DISK SHOW GS-APP-FLOPPY35 SHOW
  GS-APP-FLOPPY525 SHOW GS-APP-CHAR-ROM SHOW GS-APP-STATE-DIR SHOW GS-APP-RESUME SHOW GS-APP-NO-SAVE SHOW GS-APP-NO-SOUND SHOW
  GS-APP-INTERLEAVE3 SHOW ENDOF
 GS-APP-REFUSED OF DEPTH IF ." DEPTH" CR THEN QUIT ENDOF ENDCASE DEPTH IF ." DEPTH" CR QUIT THEN ;
' MAIN APP-ENTRY!
SAVESYS $relative/cli.exe
BYE
"@)
function Invoke-Cli([string]$Program,[string[]]$Arguments){
 $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$Program;$info.WorkingDirectory=$root
 $info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 $info.RedirectStandardInput=$true;$info.StandardOutputEncoding=[Text.Encoding]::UTF8
 foreach($argument in $Arguments){$info.ArgumentList.Add($argument)}
 $process=[Diagnostics.Process]::new();$process.StartInfo=$info
 try{
  [void]$process.Start();$process.StandardInput.Close();$out=$process.StandardOutput.ReadToEndAsync();$err=$process.StandardError.ReadToEndAsync()
  if(-not$process.WaitForExit(20000)){$process.Kill($true);$process.WaitForExit();throw 'Command line test timed out.'}
  return [pscustomobject]@{Exit=$process.ExitCode;Text=($out.GetAwaiter().GetResult()+$err.GetAwaiter().GetResult())-replace"`r",''}
 }finally{$process.Dispose()}
}
$built=Invoke-Cli $exe @("$relative/build.fs")
$program=Join-Path $work 'cli.exe'
if($built.Exit-ne0-or-not(Test-Path -LiteralPath $program)){throw "Building the test program failed.`n$($built.Text)"}
$script:checks=0
function Assert-Cli([string[]]$Arguments,[int]$Exit,[string[]]$Contains,[string[]]$Excludes=@()){
 $result=Invoke-Cli $program $Arguments
 $script:checks++
 if($result.Exit-ne$Exit){throw "exit $($result.Exit), expected ${Exit}: $($Arguments-join' ')`n$($result.Text)"}
 foreach($text in $Contains){$script:checks++;if(-not$result.Text.Contains($text)){throw "missing '$text': $($Arguments-join' ')`n$($result.Text)"}}
 foreach($text in $Excludes+'DEPTH'){$script:checks++;if($result.Text.Contains($text)){throw "unexpected '$text': $($Arguments-join' ')`n$($result.Text)"}}
}
$least=@('--rom','r.bin','--mcu-rom','m.bin');$need=$least+@('--pram','p.bin')
$options=@('--rom','--mcu-rom','--pram','--disk','--floppy35','--floppy525','--char-rom','--state-dir','--script','--resume','--no-save','--no-sound','--interleave3','--help','-V')
# The help lists every option the program knows, and wins over errors.
Assert-Cli @('--help') 0 ($options+@("Apple IIgs Emulator $version")) @('START','apple2gs: ')
Assert-Cli @('--bad','--help') 0 @('使い方') @('不明')
Assert-Cli @('-V') 0 @("Apple IIgs Emulator $version`n") @('使い方')
Assert-Cli ($need+'-V') 0 @("Apple IIgs Emulator $version`n") @('使い方','START')
Assert-Cli ($need+'--version') 1 @('不明な指定です: --version') @('START')
$source=[IO.File]::ReadAllText((Join-Path $root 'src/app-cli.fs'))
$known=@([regex]::Matches($source,'S" (-[A-Za-z0-9-]+)" GS-APP-OPTION:')|ForEach-Object{$_.Groups[1].Value})
$checks++;if(($known-join' ')-cne($options-join' ')){throw 'This test does not cover the same options as src/app-cli.fs.'}
# What is missing is named.
Assert-Cli @() 1 @('必要な指定がありません: --rom','必要な指定がありません: --mcu-rom','使い方: apple2gs') @('必要な指定がありません: --pram')
Assert-Cli @('--rom','r.bin','--pram','p.bin') 1 @('必要な指定がありません: --mcu-rom') @('必要な指定がありません: --rom','必要な指定がありません: --pram')
# The settings may be left out.
Assert-Cli $least 0 @('START',"--rom=[r.bin]`n","--mcu-rom=[m.bin]`n") @('--pram=','必要')
Assert-Cli ($least+'--pram') 1 @('値がありません: --pram') @('START')
# Values arrive unchanged, in any order.
Assert-Cli $need 0 @('START',"--rom=[r.bin]`n","--mcu-rom=[m.bin]`n","--pram=[p.bin]`n") @('--disk=','--no-save=')
Assert-Cli @('--no-sound','--floppy525','a b.dsk','--pram','日本語 フォルダー/設 定.bin','--mcu-rom','C:\x y\m.bin','--rom','-r') 0 @(
 'START',"--floppy525=[a b.dsk]`n","--pram=[日本語 フォルダー/設 定.bin]`n","--mcu-rom=[C:\x y\m.bin]`n","--rom=[-r]`n",'--no-sound=[]')
Assert-Cli ($need+@('--disk','h.zip','--floppy35','f.2mg','--char-rom','c.bin','--state-dir','s','--resume','--interleave3')) 0 @(
 "--disk=[h.zip]`n","--floppy35=[f.2mg]`n","--char-rom=[c.bin]`n","--state-dir=[s]`n",'--resume=[]','--interleave3=[]')
# Without the reader of the script the program only takes its name.
Assert-Cli ($need+@('--script','s.boot')) 0 @('START') @('不明')
Assert-Cli ($need+'--script') 1 @('値がありません: --script') @('START')
# Mistakes.
Assert-Cli ($need+'--bad') 1 @('不明な指定です: --bad','--help') @('START')
Assert-Cli ($need+'game.2mg') 1 @('不明な指定です: game.2mg') @('START')
Assert-Cli ($need+'') 1 @('不明な指定です: ') @('START')
Assert-Cli ($need+'--ROM') 1 @('不明な指定です: --ROM') @('START')
Assert-Cli ($need+'--disk') 1 @('値がありません: --disk') @('START')
Assert-Cli ($need+@('--disk','')) 1 @('値がありません: --disk') @('START')
Assert-Cli ($need+@('--disk','--no-save')) 1 @('値がありません: --disk') @('START')
Assert-Cli ($need+@('--rom','r2.bin')) 1 @('同じ指定が2回あります: --rom') @('START')
Assert-Cli ($need+@('--floppy35','f.2mg')) 1 @('--floppy35には--diskも必要です。') @('START')
Assert-Cli ($need+@('--no-save','--state-dir','s')) 1 @('--no-saveと--state-dirは一緒に使えません。') @('START')
Assert-Cli ($need+@('--no-save','--resume')) 1 @('--no-saveと--resumeは一緒に使えません。') @('START')
[ordered]@{success=$true;checks=$checks;version=$version;output="APP-CLI-CHECKS $checks APP-CLI-PASS"}|ConvertTo-Json
