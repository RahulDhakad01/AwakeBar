; Per-user installer: no administrator prompt.
#define Version "1.0.0"
[Setup]
AppId={{7C1B7E7D-5D0F-4E2B-9C0B-5B6A2B7F3A41}
AppName=AwakeBar
AppVersion={#Version}
AppPublisher=Rahul Dhakad
AppPublisherURL=https://github.com/RahulDhakad01/AwakeBar
DefaultDirName={localappdata}\Programs\AwakeBar
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
DisableDirPage=yes
OutputDir=..\..\out
OutputBaseFilename=AwakeBar-Setup-{#Version}
SetupIconFile=..\assets\awakebar.ico
UninstallDisplayIcon={app}\AwakeBar.exe
Compression=lzma2/max
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
LicenseFile=..\..\LICENSE
WizardStyle=modern

[Files]
Source: "..\..\out\app\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{autoprograms}\AwakeBar"; Filename: "{app}\AwakeBar.exe"

[Run]
Filename: "{app}\AwakeBar.exe"; Description: "Open AwakeBar"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{app}\AwakeBar.exe"; Parameters: "--restore"; Flags: runhidden waituntilterminated; RunOnceId: "restore"

[UninstallDelete]
Type: filesandordirs; Name: "{localappdata}\AwakeBar"

[Code]
function PrepareToInstall(var NeedsRestart: Boolean): String;
var Code: Integer;
begin
  // Close a running copy cleanly before upgrading.
  if FileExists(ExpandConstant('{app}\AwakeBar.exe')) then
    Exec(ExpandConstant('{app}\AwakeBar.exe'), '--quit', '', SW_HIDE, ewWaitUntilTerminated, Code);
  Result := '';
end;
