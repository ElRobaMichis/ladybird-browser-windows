; The installer of the unofficial Ladybird builds, for Inno Setup 6.
;
; It installs a package folder made by package-windows.ps1. build-installer.ps1 compiles it and passes:
;   PackageDir   the folder to install (bin\, share\, licenses\, README.txt)
;   AppVersion   the version shown in Settings > Apps
;   AppId        an id of its own, so that this is never taken for an official Ladybird installer
;   Publisher, PublisherUrl, OutputDir, OutputName, and SetupIcon if there is one
;
; It is based on the installer that Ladybird's build made until December 2026 (removed in upstream commit
; c587864a; BSD-2-Clause, Copyright (c) the Ladybird developers). The ids, folder and shortcuts are the same as
; in the installers made with that one, so this upgrades what they installed.

#define AppName "Ladybird (unofficial build)"
#define Browser "{app}\bin\ladybird.exe"

; Names that the browser itself has built in (UI/CMakeLists.txt): it looks for this registration to tell whether it is
; the default browser, and holds the mutex while it runs.
#define ClientName "Ladybird"
#define ProgId "LadybirdHTML"
#define RunningMutex "org.ladybird.Ladybird.Running"
#define Client "Software\Clients\StartMenuInternet\" + ClientName

[Setup]
AppId={#AppId}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#Publisher}
AppPublisherURL={#PublisherUrl}
AppSupportURL={#PublisherUrl}
AppMutex={#RunningMutex}
DefaultDirName={autopf}\{#AppName}
DisableProgramGroupPage=yes
UninstallDisplayName={#AppName}
UninstallDisplayIcon={#Browser}
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; The oldest Windows 10 that Qt runs on.
MinVersion=10.0.17763
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog commandline
ChangesAssociations=yes
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
OutputDir={#OutputDir}
OutputBaseFilename={#OutputName}
#ifdef SetupIcon
SetupIconFile={#SetupIcon}
#endif

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

; An upgrade starts from empty folders, so that no files of the previous version stay behind.
[InstallDelete]
Type: filesandordirs; Name: "{app}\bin"
Type: filesandordirs; Name: "{app}\share\Lagom"
Type: filesandordirs; Name: "{app}\licenses"

[Files]
Source: "{#PackageDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Ladybird"; Filename: "{#Browser}"
Name: "{autodesktop}\Ladybird"; Filename: "{#Browser}"; Tasks: desktopicon

[Run]
Filename: "{#Browser}"; Description: "{cm:LaunchProgram,Ladybird}"; Flags: nowait postinstall skipifsilent

; Lists the browser under Default apps in Settings. Only the user can choose it as the default there.
[Registry]
Root: HKA; Subkey: "Software\Classes\{#ProgId}"; ValueType: string; ValueData: "{#ClientName} HTML Document"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\{#ProgId}\DefaultIcon"; ValueType: string; ValueData: "{#Browser},0"
Root: HKA; Subkey: "Software\Classes\{#ProgId}\shell\open\command"; ValueType: string; ValueData: """{#Browser}"" -- ""%1"""
Root: HKA; Subkey: "{#Client}"; ValueType: string; ValueData: "{#ClientName}"; Flags: uninsdeletekey
Root: HKA; Subkey: "{#Client}\DefaultIcon"; ValueType: string; ValueData: "{#Browser},0"
Root: HKA; Subkey: "{#Client}\shell\open\command"; ValueType: string; ValueData: """{#Browser}"""
Root: HKA; Subkey: "{#Client}\Capabilities"; ValueType: string; ValueName: "ApplicationName"; ValueData: "{#ClientName}"
Root: HKA; Subkey: "{#Client}\Capabilities"; ValueType: string; ValueName: "ApplicationDescription"; ValueData: "A truly independent web browser"
Root: HKA; Subkey: "{#Client}\Capabilities"; ValueType: string; ValueName: "ApplicationIcon"; ValueData: "{#Browser},0"
Root: HKA; Subkey: "{#Client}\Capabilities\StartMenu"; ValueType: string; ValueName: "StartMenuInternet"; ValueData: "{#ClientName}"
#sub Scheme
Root: HKA; Subkey: "{#Client}\Capabilities\URLAssociations"; ValueType: string; ValueName: "{#Name}"; ValueData: "{#ProgId}"
#endsub
#sub Extension
Root: HKA; Subkey: "Software\Classes\{#Name}\OpenWithProgids"; ValueType: string; ValueName: "{#ProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKA; Subkey: "{#Client}\Capabilities\FileAssociations"; ValueType: string; ValueName: "{#Name}"; ValueData: "{#ProgId}"
#endsub
#define Name "http"
#expr Scheme
#define Name "https"
#expr Scheme
#define Name ".htm"
#expr Extension
#define Name ".html"
#expr Extension
#define Name ".xht"
#expr Extension
#define Name ".xhtml"
#expr Extension
Root: HKA; Subkey: "Software\RegisteredApplications"; ValueType: string; ValueName: "{#ClientName}"; ValueData: "{#Client}\Capabilities"; Flags: uninsdeletevalue
