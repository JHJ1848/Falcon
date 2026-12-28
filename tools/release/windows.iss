; Build with tools/release/build.py --iscc. Use the same ID across upgrades.
#define Id "io.github.jhj1848.falcon"
#define Binary SourceDir + "\Nightfalcon.exe"
#define PeVersion GetVersionNumbersString(Binary)

[Setup]
AppId={#Id}
AppName=夜隼 · Falcon
AppVersion={#ReleaseVersion}
AppPublisher=JHJ1848
AppPublisherURL=https://github.com/JHJ1848/Falcon
AppSupportURL=https://github.com/JHJ1848/Falcon/issues
AppUpdatesURL=https://github.com/JHJ1848/Falcon/releases
AppCopyright=© JHJ1848
VersionInfoVersion={#PeVersion}
VersionInfoProductVersion={#PeVersion}
VersionInfoTextVersion={#ReleaseVersion}
VersionInfoProductTextVersion={#ReleaseVersion}
VersionInfoDescription=夜隼 · Falcon 安装程序
SetupIconFile=..\..\game\brand\falcon.ico
UninstallDisplayIcon={app}\Nightfalcon.exe
DefaultDirName={localappdata}\Programs\Nightfalcon
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
WizardStyle=modern dynamic
DisableProgramGroupPage=yes
DisableDirPage=auto
UsePreviousAppDir=yes
CloseApplications=yes
RestartApplications=no
Compression=lzma2/normal
SolidCompression=yes
OutputDir={#TargetDir}
OutputBaseFilename={#SetupName}

[Languages]
Name: "zhcn"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\Nightfalcon.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#SourceDir}\Nightfalcon.pck"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#SourceDir}\Nightfalcon.Update.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#DocDir}\*"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{userprograms}\夜隼 · Falcon"; Filename: "{app}\Nightfalcon.exe"; WorkingDir: "{app}"
Name: "{userdesktop}\夜隼 · Falcon"; Filename: "{app}\Nightfalcon.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\Nightfalcon.exe"; Description: "启动夜隼 · Falcon"; WorkingDir: "{app}"; Flags: postinstall skipifsilent nowait unchecked

[Code]
function HasFiles(const Folder: String): Boolean;
var
  Item: TFindRec;
begin
  Result := False;
  if FindFirst(Folder + '*', Item) then
  try
    repeat
      if (Item.Name <> '.') and (Item.Name <> '..') then
      begin
        Result := True;
        Exit;
      end;
    until not FindNext(Item);
  finally
    FindClose(Item);
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Folder, Previous: String;
  Installed, Incoming: Int64;
begin
  Result := '';
  Folder := AddBackslash(ExpandConstant('{app}'));
  if RegQueryStringValue(HKCU,
      'Software\Microsoft\Windows\CurrentVersion\Uninstall\{#Id}_is1',
      'InstallLocation', Previous) then
  begin
    if CompareText(AddBackslash(Previous), Folder) <> 0 then
      Result := '请先卸载原有版本，再更改安装位置。卸载会保留飞行存档。'
    else if GetPackedVersion(Folder + 'Nightfalcon.exe', Installed) and
            StrToVersion('{#PeVersion}', Incoming) and
            (ComparePackedVersion(Installed, Incoming) > 0) then
      Result := '当前已安装更高版本。请下载最新安装程序。';
  end
  else if HasFiles(Folder) then
    Result := '请选择空文件夹，以免覆盖已有文件或便携版游戏。';
end;

{ A successful full reinstall supersedes a transaction interrupted by
  power loss. Keep both its journal and any backup for manual recovery.
  Never follow a junction out of the installed app directory. }
function PlainUpdateDir(const Folder: String): Boolean;
var
  Item: TFindRec;
begin
  Result := False;
  if not FindFirst(Folder, Item) then Exit;
  Result := (Item.Attributes and $410) = $10;
  FindClose(Item);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Folder: String;
begin
  if CurUninstallStep <> usPostUninstall then Exit;
  Folder := ExpandConstant('{app}\.falcon-update');
  if not PlainUpdateDir(Folder) then Exit;
  { No recursion. Leave backups, pilot data and unrelated files intact. }
  DelTree(Folder + '\*.pkg', False, True, False);
  DelTree(Folder + '\*.json', False, True, False);
  DelTree(Folder + '\*.json.old', False, True, False);
  DeleteFile(Folder + '\worker.exe');
  DeleteFile(Folder + '\lock');
  if RemoveDir(Folder) then RemoveDir(ExpandConstant('{app}'));
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Folder, Journal, Archive: String;
begin
  if CurStep <> ssPostInstall then Exit;
  Folder := ExpandConstant('{app}\.falcon-update');
  if not PlainUpdateDir(Folder) then Exit;
  Journal := Folder + '\pending.json';
  if not FileExists(Journal) then Exit;
  Archive := Folder + '\repaired-' + GetDateTimeString('yyyymmddhhnnss', '-', '-') + '.json';
  if not RenameFile(Journal, Archive) then Log('Could not retire the interrupted update journal.');
end;
