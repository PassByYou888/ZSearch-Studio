unit zsearch.launcherform;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ComCtrls,
  ExtCtrls, Process, FileUtil, LCLIntf, Math, RegExpr;

type
  TLauncherForm = class(TForm)
    HeaderPanel: TPanel;
    LblTitle: TLabel;
    LblSubtitle: TLabel;
    LblStatus: TLabel;
    ProgressBar: TProgressBar;
    MemoLog: TMemo;
    BtnOpenDir: TButton;
    BtnRetry: TButton;
    BtnExit: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure BtnOpenDirClick(Sender: TObject);
    procedure BtnRetryClick(Sender: TObject);
    procedure BtnExitClick(Sender: TObject);
  private
    FProcess: TProcess;
    FTimer: TTimer;
    FBuffer: string;
    FRoot: string;
    FPython: string;
    FSawReady: Boolean;
    FLaunching: Boolean;
    FLastLine: string;
    procedure StartBootstrap;
    procedure StopBootstrap;
    procedure OnTimer(Sender: TObject);
    procedure ConsumeBuffer;
    procedure HandleLine(const Line: string);
    procedure FinishRun;
    procedure LaunchApp;
    function ResolveRoot: string;
    function ResolvePython(const Root: string): string;
    function MaskText(const S: string): string;
  end;

var
  LauncherForm: TLauncherForm;

implementation

{$R *.lfm}

function TLauncherForm.ResolveRoot: string;
var
  Base: string;
begin
  Base := GetEnvironmentVariable('ZSEARCH_ROOT');
  if (Base <> '') and FileExists(IncludeTrailingPathDelimiter(Base) + 'runtime\bootstrap.py') then
    Exit(IncludeTrailingPathDelimiter(Base));
  Base := ExtractFileDir(ExpandFileName(ParamStr(0)));
  if FileExists(IncludeTrailingPathDelimiter(Base) + 'runtime\bootstrap.py') then
    Exit(Base);
  if FileExists(IncludeTrailingPathDelimiter(ExtractFileDir(Base)) + 'runtime\bootstrap.py') then
    Exit(ExtractFileDir(Base));
  Result := Base;
end;

function TLauncherForm.ResolvePython(const Root: string): string;
var
  Env: string;
begin
  Result := IncludeTrailingPathDelimiter(Root) + 'runtime\python\python.exe';
  if FileExists(Result) then
    Exit;
  Env := GetEnvironmentVariable('ZSEARCH_PYTHON');
  if (Env <> '') and FileExists(Env) then
    Exit(Env);
  Result := FindDefaultExecutablePath('python.exe');
  if Result = '' then
    Result := 'python.exe';
end;

function TLauncherForm.MaskText(const S: string): string;
var
  R: TRegExpr;
begin
  Result := S;
  R := TRegExpr.Create('[A-Za-z]:\\[^\s]+|\\\\[^\s]+');
  try
    Result := R.Replace(Result, '<本地路径>', False);
  finally
    R.Free;
  end;
end;

procedure TLauncherForm.FormCreate(Sender: TObject);
begin
  FRoot := ResolveRoot;
  FPython := ResolvePython(FRoot);
  MemoLog.Lines.Clear;
  MemoLog.Lines.Add('已定位内置运行环境与 Python 运行时');
  ProgressBar.Position := 0;
  LblStatus.Caption := '正在准备运行环境…';
  BtnRetry.Enabled := False;
  FSawReady := False;
  FLaunching := False;
  FLastLine := '';
  FProcess := nil;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 120;
  FTimer.Enabled := False;
  FTimer.OnTimer := @OnTimer;
  Application.ProcessMessages;
  StartBootstrap;
end;

procedure TLauncherForm.FormDestroy(Sender: TObject);
begin
  StopBootstrap;
end;

procedure TLauncherForm.StopBootstrap;
begin
  if FTimer <> nil then
    FTimer.Enabled := False;
  if FProcess <> nil then
  begin
    try
      if FProcess.Running then
        FProcess.Terminate(0);
    except
    end;
    FreeAndNil(FProcess);
  end;
end;

procedure TLauncherForm.StartBootstrap;
var
  Script: string;
begin
  StopBootstrap;
  Script := IncludeTrailingPathDelimiter(FRoot) + 'runtime\bootstrap.py';
  if not FileExists(Script) then
  begin
    LblStatus.Caption := '缺少 runtime\bootstrap.py，无法启动';
    MemoLog.Lines.Add('错误：找不到内置引导脚本 ' + ExtractFileName(Script));
    BtnRetry.Enabled := True;
    Exit;
  end;
  FSawReady := False;
  FLaunching := False;
  FBuffer := '';
  FLastLine := '';
  ProgressBar.Position := 0;
  BtnRetry.Enabled := False;
  LblStatus.Caption := '正在准备运行环境…';
  FProcess := TProcess.Create(nil);
  FProcess.Executable := FPython;
  FProcess.Parameters.Add(Script);
  FProcess.Parameters.Add('--root');
  FProcess.Parameters.Add(FRoot);
  FProcess.CurrentDirectory := FRoot;
  FProcess.Options := [poUsePipes, poNoConsole];
  try
    FProcess.Execute;
  except
    on E: Exception do
    begin
      LblStatus.Caption := '无法启动引导器：' + E.Message;
      MemoLog.Lines.Add('错误：' + E.Message);
      FreeAndNil(FProcess);
      BtnRetry.Enabled := True;
      Exit;
    end;
  end;
  if FTimer <> nil then
    FTimer.Enabled := True;
end;

procedure TLauncherForm.OnTimer(Sender: TObject);
var
  Chunk: string;
  N: Integer;
begin
  if (FProcess = nil) or FLaunching then
    Exit;
  try
    N := FProcess.Output.NumBytesAvailable;
    if N > 0 then
    begin
      SetLength(Chunk, N);
      N := FProcess.Output.Read(Chunk[1], N);
      if N > 0 then
      begin
        SetLength(Chunk, N);
        FBuffer := FBuffer + Chunk;
        ConsumeBuffer;
      end;
    end;
  except
  end;
  if not FProcess.Running then
  begin
    if FTimer <> nil then
      FTimer.Enabled := False;
    ConsumeBuffer;
    if FBuffer <> '' then
    begin
      FBuffer := FBuffer + #10;
      ConsumeBuffer;
    end;
    FinishRun;
  end;
end;

procedure TLauncherForm.ConsumeBuffer;
var
  P: Integer;
  Line: string;
begin
  P := Pos(#10, FBuffer);
  while P > 0 do
  begin
    Line := Copy(FBuffer, 1, P - 1);
    Delete(FBuffer, 1, P);
    if (Length(Line) > 0) and (Line[Length(Line)] = #13) then
      SetLength(Line, Length(Line) - 1);
    if Line <> '' then
      HandleLine(Line);
    P := Pos(#10, FBuffer);
  end;
end;

procedure TLauncherForm.HandleLine(const Line: string);
var
  Rest, NumText, Msg, Tail: string;
  P, N, Code: Integer;
begin
  FLastLine := Line;
  if Copy(Line, 1, 9) = 'PROGRESS ' then
  begin
    Rest := Copy(Line, 10, MaxInt);
    P := Pos(' ', Rest);
    if P > 0 then
    begin
      NumText := Copy(Rest, 1, P - 1);
      Msg := Trim(Copy(Rest, P + 1, MaxInt));
    end
    else
    begin
      NumText := Rest;
      Msg := '';
    end;
    Val(NumText, N, Code);
    if Code = 0 then
      ProgressBar.Position := EnsureRange(N, 0, 100);
    if Msg <> '' then
    begin
      LblStatus.Caption := Msg;
      MemoLog.Lines.Add('· ' + Msg);
    end;
    if (Pos('READY', Msg) > 0) or (Pos('CHECK 本地搜索环境已就绪', Msg) > 0) then
      FSawReady := True;
    if (Pos('ERROR', Msg) > 0) or (Copy(Msg, 1, 5) = 'ERROR') then
      FSawReady := False;
  end
  else if Copy(Line, 1, 4) = 'LOG ' then
  begin
    Tail := Copy(Line, 5, MaxInt);
    MemoLog.Lines.Add(MaskText(Tail));
  end
  else
    MemoLog.Lines.Add(Line);
end;

procedure TLauncherForm.FinishRun;
var
  ExitCode: Integer;
  Tail: string;
begin
  ExitCode := -1;
  if FProcess <> nil then
  begin
    try
      ExitCode := FProcess.ExitStatus;
    except
      ExitCode := -1;
    end;
  end;
  Tail := Trim(Copy(FLastLine, 1, 200));
  if (ExitCode = 0) and FSawReady then
  begin
    ProgressBar.Position := 100;
    LblStatus.Caption := '环境已就绪，正在打开 ZSearch Studio…';
    MemoLog.Lines.Add('完成：本地搜索环境已就绪。');
    FLaunching := True;
    LaunchApp;
    Close;
    Exit;
  end;
  if (ExitCode = 0) and (Pos('READY', FLastLine) > 0) then
  begin
    ProgressBar.Position := 100;
    LblStatus.Caption := '环境已就绪，正在打开 ZSearch Studio…';
    FLaunching := True;
    LaunchApp;
    Close;
    Exit;
  end;
  LblStatus.Caption := '启动未完成，请查看下方日志后点击“重新检查”';
  MemoLog.Lines.Add(MaskText('结束：退出码 ' + IntToStr(ExitCode) + ' ' + Tail));
  BtnRetry.Enabled := True;
  FLaunching := False;
end;

procedure TLauncherForm.LaunchApp;
var
  ExePath: string;
  P: TProcess;
  I: Integer;
begin
  ExePath := IncludeTrailingPathDelimiter(FRoot) + 'app\zsearch.exe';
  if not FileExists(ExePath) then
    ExePath := IncludeTrailingPathDelimiter(FRoot) + 'bin\zsearch.exe';
  if not FileExists(ExePath) then
  begin
    LblStatus.Caption := '未找到 ZSearch Studio 主程序，请重新安装';
    MemoLog.Lines.Add('错误：找不到 zsearch.exe');
    Exit;
  end;
  try
    P := TProcess.Create(nil);
    try
      P.Executable := ExePath;
      P.CurrentDirectory := ExtractFileDir(ExePath);
      for I := 1 to ParamCount do
        P.Parameters.Add(ParamStr(I));
      P.Options := [];
      P.Execute;
    finally
      P.Free;
    end;
  except
    on E: Exception do
      MemoLog.Lines.Add('启动主程序失败：' + E.Message);
  end;
end;

procedure TLauncherForm.BtnOpenDirClick(Sender: TObject);
begin
  OpenDocument(FRoot);
end;

procedure TLauncherForm.BtnRetryClick(Sender: TObject);
begin
  MemoLog.Lines.Add('--- 重新检查本地运行环境 ---');
  StartBootstrap;
end;

procedure TLauncherForm.BtnExitClick(Sender: TObject);
begin
  StopBootstrap;
  Close;
end;

end.