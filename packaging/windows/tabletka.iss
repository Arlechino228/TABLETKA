[Setup]
AppId=TABLETKA
AppName=TABLETKA
AppVersion={#Version}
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
english.RemoveProfile=Also delete TABLETKA settings, notes, clipboard history and notification history from your Windows profile? This affects portable copies too.
russian.RemoveProfile=Удалить также настройки TABLETKA, заметки, историю буфера обмена и уведомлений из профиля Windows? Это затронет и портативные копии.
english.RemoveProfileFailed=Some TABLETKA user data could not be removed.
russian.RemoveProfileFailed=Не удалось удалить часть пользовательских данных TABLETKA.

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"
Name: "autostart"; Description: "{cm:StartWithWindows}"; Flags: unchecked

[Files]
Source: "{#Payload}\*"; DestDir: "{app}"; Excludes: "tabletka.portable"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#Payload}\tabletka.portable"; DestDir: "{app}"; DestName: "tabletka.inno"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\TABLETKA"; Filename: "{app}\TABLETKA.exe"; WorkingDir: "{app}"; Check: not IsUpdater
Name: "{autodesktop}\TABLETKA"; Filename: "{app}\TABLETKA.exe"; WorkingDir: "{app}"; Tasks: desktopicon; Check: not IsUpdater

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "TABLETKA"; ValueData: """{app}\TABLETKA.exe"""; Tasks: autostart; Check: not IsUpdater

[Run]
Filename: "{app}\TABLETKA.exe"; Description: "{cm:LaunchProgram,TABLETKA}"; Flags: nowait postinstall skipifsilent

[Code]
function IsUpdater: Boolean;
begin
  Result := ExpandConstant('{param:TABLETKAUPDATE|0}') = '1';
end;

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
  if (CurStep = ssPostInstall) and not IsUpdater and not WizardIsTaskSelected('autostart') then
    RemoveInstalledStartupEntry;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  SettingsDir, DataDir: String;
  Removed: Boolean;
begin
  if CurUninstallStep = usUninstall then
    RemoveInstalledStartupEntry;
  if CurUninstallStep <> usPostUninstall then
    Exit;
  SettingsDir := ExpandConstant('{localappdata}\TABLETKA');
  DataDir := ExpandConstant('{localappdata}\dynamic-island');
  if not (DirExists(SettingsDir) or DirExists(DataDir)) or UninstallSilent then
    Exit;
  if MsgBox(CustomMessage('RemoveProfile'), mbConfirmation, MB_YESNO or MB_DEFBUTTON2) <> IDYES then
    Exit;
  Removed := True;
  if DirExists(SettingsDir) and not DelTree(SettingsDir, True, True, True) then
    Removed := False;
  if DirExists(DataDir) and not DelTree(DataDir, True, True, True) then
    Removed := False;
  if not Removed then
    MsgBox(CustomMessage('RemoveProfileFailed'), mbError, MB_OK);
end;
