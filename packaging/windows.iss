[Setup]
AppId=com.halifox.nat_toolbox
AppName=NAT Toolbox
AppVersion={#ReleaseVersion}
DefaultDirName={localappdata}\Programs\NAT Toolbox
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\nat_tester.exe
SetupIconFile=..\windows\runner\resources\app_icon.ico
Compression=lzma2

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{userprograms}\NAT Toolbox"; Filename: "{app}\nat_tester.exe"; WorkingDir: "{app}"
