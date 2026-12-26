; The Windows installer. Compile it with scripts/build-installer.ps1, which supplies the version and the files.
#ifndef AppVersion
  #error AppVersion must be supplied by scripts/build-installer.ps1
#endif
#ifndef Payload
  #error Payload must be supplied by scripts/build-installer.ps1
#endif

[Setup]
AppId={{0AAE2497-2996-4C17-9298-0A7A53EA7882}
AppName=Apple IIgs Emulator
AppVersion={#AppVersion}
AppPublisher=fukuyori
VersionInfoVersion={#AppVersion}
; For the current user, without administrator rights.
PrivilegesRequired=lowest
DefaultDirName={autopf}\Apple IIgs Emulator
DefaultGroupName=Apple IIgs Emulator
DisableProgramGroupPage=yes
UninstallDisplayName=Apple IIgs Emulator
UninstallDisplayIcon={app}\apple2gs.exe
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
LicenseFile={#Payload}\LICENSE.txt
WizardStyle=modern
Compression=lzma2
SolidCompression=yes
; A running emulator must not be closed for the user: it would end without saving.
CloseApplications=no
ChangesEnvironment=yes
#ifdef EnableSigning
SignTool=player
SignedUninstaller=yes
#endif

[Languages]
Name: "japanese"; MessagesFile: "compiler:Languages\Japanese.isl"

[Tasks]
Name: "addtopath"; Description: "apple2gs をどのフォルダーからでも実行できるようにする(PATHに追加)"

[Files]
Source: "{#Payload}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Icons]
; The program needs the names of the ROM files, so the shortcut opens a prompt that shows its help.
Name: "{group}\Apple IIgs Emulator"; Filename: "{cmd}"; Parameters: "/k """"{app}\apple2gs.exe"" --help"""; WorkingDir: "{userdocs}"; IconFilename: "{app}\apple2gs.exe"
Name: "{group}\使い方"; Filename: "{app}\README.txt"
Name: "{group}\アンインストール"; Filename: "{uninstallexe}"

[Run]
Filename: "{app}\README.txt"; Description: "使い方を表示する"; Flags: postinstall shellexec skipifsilent nowait

; The saved settings and disks in %LOCALAPPDATA%\Apple2gs stay after an uninstall: nothing here names them.

[Code]
// The PATH of the current user, without the entries equal to the folder.
// Found is also true when there is a PATH that cannot be read: it is then left alone.
function PathWithout(Folder: string; var Found: Boolean): string;
var
  Paths, Entry: string;
  P: Integer;
begin
  Result := '';
  Found := False;
  if not RegQueryStringValue(HKEY_CURRENT_USER, 'Environment', 'Path', Paths) then
  begin
    Found := RegValueExists(HKEY_CURRENT_USER, 'Environment', 'Path');
    exit;
  end;
  Paths := Paths + ';';
  while Paths <> '' do
  begin
    P := Pos(';', Paths);
    Entry := Copy(Paths, 1, P - 1);
    Delete(Paths, 1, P);
    if CompareText(Entry, Folder) = 0 then
      Found := True
    else if Entry <> '' then
    begin
      if Result <> '' then
        Result := Result + ';';
      Result := Result + Entry;
    end;
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Paths: string;
  Found: Boolean;
begin
  if (CurStep <> ssPostInstall) or not WizardIsTaskSelected('addtopath') then
    exit;
  Paths := PathWithout(ExpandConstant('{app}'), Found);
  if Found then
    exit;
  if Paths <> '' then
    Paths := Paths + ';';
  if not RegWriteExpandStringValue(HKEY_CURRENT_USER, 'Environment', 'Path', Paths + ExpandConstant('{app}')) then
    MsgBox('PATHに追加できませんでした。', mbError, MB_OK);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Paths: string;
  Found: Boolean;
begin
  if CurUninstallStep <> usPostUninstall then
    exit;
  Paths := PathWithout(ExpandConstant('{app}'), Found);
  if Found and (Paths <> '') then
    RegWriteExpandStringValue(HKEY_CURRENT_USER, 'Environment', 'Path', Paths);
end;
