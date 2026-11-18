#ifndef MyAppVersion
  #define MyAppVersion "1.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\build\win-x64\app"
#endif
#ifndef AppArch
  #define AppArch "x64compatible"
#endif
#ifndef ArchTag
  #define ArchTag "x64"
#endif
#ifndef OutputDir
  #define OutputDir "..\dist"
#endif

[Setup]
AppId={{7E1B7A2C-4C7A-4B3E-9B1E-6C2A9A6E4F11}
AppName=StillOn
AppVersion={#MyAppVersion}
AppVerName=StillOn {#MyAppVersion}
AppPublisher=xAdriF
AppPublisherURL=https://github.com/xAdriF/StillOn
AppSupportURL=https://github.com/xAdriF/StillOn/issues
AppUpdatesURL=https://github.com/xAdriF/StillOn/releases
AppCopyright=Copyright (c) 2026 xAdriF. MIT License.
DefaultDirName={autopf}\StillOn
DefaultGroupName=StillOn
DisableProgramGroupPage=yes
PrivilegesRequired=admin
ArchitecturesAllowed={#AppArch}
ArchitecturesInstallIn64BitMode={#AppArch}
OutputDir={#OutputDir}
OutputBaseFilename=StillOn-{#MyAppVersion}-{#ArchTag}-setup
SetupIconFile=..\src\StillOn.Windows\Assets\StillOn.ico
UninstallDisplayIcon={app}\StillOn.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
AppMutex=StillOn.SingleInstance

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\StillOn"; Filename: "{app}\StillOn.exe"
Name: "{group}\{cm:UninstallProgram,StillOn}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\StillOn"; Filename: "{app}\StillOn.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\StillOn.exe"; Description: "{cm:LaunchProgram,StillOn}"; Flags: nowait postinstall skipifsilent runasoriginaluser

[UninstallRun]
Filename: "{app}\helper\StillOn.Helper.exe"; Parameters: "--uninstall"; Flags: runhidden waituntilterminated; RunOnceId: "RemoveHelper"
