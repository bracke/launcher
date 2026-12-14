; Inno Setup script for launcher's Windows installer.
;
;   iscc /DAppVersion=0.1.0 /DNumericVersion=0.1.0.0 /DSourceDir=STAGED
;        /DOutputDir=OUT /DOutputName=launcher-0.1.0-windows-x86_64-setup
;        packaging\windows\launcher.iss
;
; STAGED is the folder the zip package is made from (bin\launcher.exe with
; its DLLs, share\, README.md, INSTALL.md). It is installed as it is, so the
; program keeps finding share\ beside bin\. A user without administrator
; rights can install for themselves alone; the setup asks.
;
; The installer is not signed: Windows SmartScreen warns about it until
; "More info" and "Run anyway" are chosen.

#ifndef AppVersion
  #error AppVersion must be defined
#endif
#ifndef NumericVersion
  #error NumericVersion must be defined
#endif
#ifndef SourceDir
  #error SourceDir must be defined
#endif
#ifndef OutputDir
  #error OutputDir must be defined
#endif
#ifndef OutputName
  #error OutputName must be defined
#endif

[Setup]
; Identifies the application to Windows across versions: never change it.
AppId={{F8D3952F-368C-4E82-889A-D74DE71B3EC9}
AppName=Launcher
AppVersion={#AppVersion}
AppVerName=Launcher {#AppVersion}
AppPublisher=Bent Bracke
AppPublisherURL=https://github.com/bracke/launcher
AppSupportURL=https://github.com/bracke/launcher/issues
VersionInfoVersion={#NumericVersion}
DefaultDirName={autopf}\Launcher
DefaultGroupName=Launcher
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\bin\launcher.exe
; The setup program's own icon, the one launcher.exe carries (relative to
; this script).
SetupIconFile=launcher.ico
OutputDir={#OutputDir}
OutputBaseFilename={#OutputName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Dirs]
; Where launcher writes its error log (Guikit.Error_Log); made here so the
; shortcut below opens it even before anything has been logged. Kept on
; uninstall: the log is the user's.
Name: "{localappdata}\launcher"; Flags: uninsneveruninstall

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Launcher"; Filename: "{app}\bin\launcher.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\Launcher"; Filename: "{app}\bin\launcher.exe"; WorkingDir: "{app}"; Tasks: desktopicon
Name: "{autoprograms}\Launcher error log"; Filename: "{win}\explorer.exe"; Parameters: """{localappdata}\launcher"""

[Run]
Filename: "{app}\bin\launcher.exe"; Description: "{cm:LaunchProgram,Launcher}"; Flags: nowait postinstall skipifsilent
