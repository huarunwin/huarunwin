[Setup]
AppId=win.huarun.huarunwin
AppName=华润赢
AppVersion={#AppVersion}
AppPublisher=win.huarun
AppPublisherURL=https://huarun.win/
AppSupportURL=https://github.com/huarunwin/huarunwin/issues
AppUpdatesURL=https://github.com/huarunwin/huarunwin/releases
DefaultDirName={localappdata}\Programs\HuarunWin
PrivilegesRequired=lowest
ArchitecturesAllowed={#Architecture}
ArchitecturesInstallIn64BitMode={#Architecture}
MinVersion={#MinimumVersion}
DisableProgramGroupPage=yes
UninstallDisplayIcon={app}\huarunwin.exe
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
LicenseFile={#BundleDir}\LICENSE.txt
OutputDir={#OutputDir}
OutputBaseFilename={#AssetStem}-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no
VersionInfoVersion={#NativeVersion}
VersionInfoTextVersion={#AppVersion}
VersionInfoProductVersion={#NativeVersion}
VersionInfoProductTextVersion={#AppVersion}
VersionInfoCompany=win.huarun
VersionInfoProductName=huarunwin
; Keep these installer identity fields compatible with existing updaters.
VersionInfoDescription=HuarunWin Setup
VersionInfoOriginalFileName=huarunwin-setup.exe

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#BundleDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[InstallDelete]
Type: files; Name: "{autoprograms}\HuarunWin.lnk"
Type: files; Name: "{autodesktop}\HuarunWin.lnk"

[Icons]
Name: "{autoprograms}\华润赢"; Filename: "{app}\huarunwin.exe"
Name: "{autodesktop}\华润赢"; Filename: "{app}\huarunwin.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\huarunwin.exe"; Description: "{cm:LaunchProgram,华润赢}"; Flags: nowait postinstall skipifsilent

[Code]
function OpenExistingFile(Name: string; Access, Sharing: DWORD;
  Security: THandle; Disposition, Flags: DWORD; Template: THandle): THandle;
  external 'CreateFileW@kernel32.dll stdcall';
function CloseFileHandle(Handle: THandle): Boolean;
  external 'CloseHandle@kernel32.dll stdcall';

function InUse(const Name: string): Boolean;
var
  Handle: THandle;
  ErrorCode: Integer;
begin
  { Probe write access without modifying the file. Unlike a process-name
    check, this only matches binaries in the chosen installation directory. }
  Handle := OpenExistingFile(ExpandConstant('{app}\') + Name, $40000000, 7, 0, 3, 0, 0);
  if Longint(Handle) <> -1 then begin
    CloseFileHandle(Handle);
    Result := False;
    Exit;
  end;
  ErrorCode := DLLGetLastError;
  Result := (ErrorCode = 32) or (ErrorCode = 33) or (ErrorCode = 1224);
  if Result then Log(Format('Update blocked: %s is in use (%d)', [Name, ErrorCode]));
end;

function PrepareToInstall(var NeedsRestart: Boolean): string;
begin
  Result := '';
  { Avoid a partial Restart Manager shutdown of the client and its core. }
  if InUse('huarunwin.exe') or InUse('FlClashCore.exe') then
    Result := '华润赢仍在运行。请先在任务栏通知区域右键点击华润赢图标，选择“退出”，然后重试安装。';
end;
