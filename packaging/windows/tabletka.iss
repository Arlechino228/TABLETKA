[Setup]
AppId=TABLETKA
AppName=TABLETKA
AppVersion=1.0
DefaultDirName={localappdata}\Programs\TABLETKA
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
DisableProgramGroupPage=yes
UninstallDisplayIcon={app}\TABLETKA.exe
SetupIconFile=tabletka.ico
OutputDir={#OutputPath}
OutputBaseFilename=TABLETKA-Setup-x64
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"

[CustomMessages]
english.StartWithWindows=Start TABLETKA when I sign in
russian.StartWithWindows=Запускать TABLETKA при входе в Windows

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"
Name: "autostart"; Description: "{cm:StartWithWindows}"; Flags: unchecked

[Files]
Source: "{#Payload}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\TABLETKA"; Filename: "{app}\TABLETKA.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\TABLETKA"; Filename: "{app}\TABLETKA.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "TABLETKA"; ValueData: """{app}\TABLETKA.exe"""; Tasks: autostart

[Run]
Filename: "{app}\TABLETKA.exe"; Description: "{cm:LaunchProgram,TABLETKA}"; Flags: nowait postinstall skipifsilent

[Code]
procedure RemoveInstalledStartupEntry;
var
  Command: String;
  Key: String;
begin
  Key := 'Software\Microsoft\Windows\CurrentVersion\Run';
  if RegQueryStringValue(HKCU, Key, 'TABLETKA', Command) and
    (CompareText(Command, ExpandConstant('"{app}\TABLETKA.exe"')) = 0) then
    RegDeleteValue(HKCU, Key, 'TABLETKA');
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if (CurStep = ssPostInstall) and not WizardIsTaskSelected('autostart') then
    RemoveInstalledStartupEntry;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
    RemoveInstalledStartupEntry;
end;
