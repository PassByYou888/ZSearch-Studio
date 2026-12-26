; ZSearch Studio 独立安装程序脚本（Inno Setup 7，与 Z-AgentChat 同安装风格）
; 用法：ISCC.exe /DStageDir=<staging目录> /DOutputDir=<输出目录> installer\ZSearchStudio.iss
#ifndef StageDir
  #define StageDir "..\dist\stage"
#endif
#ifndef OutputDir
  #define OutputDir "..\dist"
#endif

#define MyAppName "ZSearch Studio"
#define MyAppVersion "1.4.0"
#define MyAppPublisher "PassByYou888"
#define MyAppURL "https://zpascal.net/project.html?id=zsearch-studio"
#define MyAppExeName "ZSearch Studio.exe"

[Setup]
AppId={{2F6D6B4A-9C1E-4A73-B5D8-7E1C3A9F4B21}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL=https://github.com/PassByYou888/ZSearch-Studio
AppUpdatesURL={#MyAppURL}
VersionInfoVersion={#MyAppVersion}.0
VersionInfoDescription={#MyAppName} {#MyAppVersion} 安装程序
DefaultDirName={autopf}\ZSearch Studio
DefaultGroupName=ZSearch Studio
DisableProgramGroupPage=yes
DisableDirPage=no
PrivilegesRequired=lowest
OutputDir={#OutputDir}
OutputBaseFilename=ZSearchStudio-Setup-{#MyAppVersion}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
UninstallDisplayName=ZSearch Studio
UninstallDisplayIcon={app}\assets\branding\zsearch-studio.ico
SetupIconFile={#StageDir}\assets\branding\zsearch-studio.ico
CloseApplications=yes
SetupLogging=yes
UsePreviousAppDir=yes
UsePreviousGroup=yes
UsePreviousTasks=yes
AppComments=独立运行的本地 AI 深度搜索工具：首次启动自选本地模型配置并自动下载，集成多引擎搜索、爬虫抓取、AI 找图与反馈过滤，不依赖聊天客户端

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "创建 ZSearch Studio 桌面快捷方式"; GroupDescription: "附加任务："; Flags: checkedonce

[Files]
Source: "{#StageDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\ZSearch Studio"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; IconFilename: "{app}\assets\branding\zsearch-studio.ico"
Name: "{group}\ZSearch Studio 使用手册"; Filename: "{app}\docs\USER_MANUAL_zh.pdf"; IconFilename: "{app}\assets\branding\zsearch-studio.ico"
Name: "{group}\卸载 ZSearch Studio"; Filename: "{uninstallexe}"
Name: "{autodesktop}\ZSearch Studio"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; IconFilename: "{app}\assets\branding\zsearch-studio.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; Description: "立即启动 ZSearch Studio（首次启动自选模型配置并按需下载）"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: files; Name: "{app}\app\zsearch.config.json"
Type: filesandordirs; Name: "{app}\runtime\Z-AgentHub\.z_agenthub"
Type: filesandordirs; Name: "{app}\runtime\Z-AgentHub\src"
Type: dirifempty; Name: "{app}\runtime\Z-AgentHub"
Type: dirifempty; Name: "{app}\runtime\python"
Type: dirifempty; Name: "{app}\runtime\llama"
Type: dirifempty; Name: "{app}\runtime"
Type: dirifempty; Name: "{app}\data"
Type: dirifempty; Name: "{app}\app"
Type: dirifempty; Name: "{app}"

[Code]
function InitializeSetup(): Boolean;
begin
  Result := True;
end;