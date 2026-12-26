unit zsearch.launcherform;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ComCtrls,
  ExtCtrls, Process, FileUtil, LCLIntf, Math, RegExpr, zsearch.theme, zsearch.ui;

type
  TLauncherForm = class(TForm)
    HeaderPanel: TZSPanel;
    ShapeBrand: TShape;
    LblBrand: TLabel;
    LblTitle: TLabel;
    LblSubtitle: TLabel;
    LblStep: TLabel;
    CardStandard: TZSPanel;
    RbStandard: TRadioButton;
    LblStandardDesc: TLabel;
    CardText: TZSPanel;
    RbText: TRadioButton;
    LblTextDesc: TLabel;
    CardNone: TZSPanel;
    RbNone: TRadioButton;
    LblNoneDesc: TLabel;
    LblStatus: TLabel;
    ProgressBar: TProgressBar;
    MemoLog: TMemo;
    BtnStart: TZSButton;
    BtnRetry: TZSButton;
    BtnOpenDir: TZSButton;
    BtnExit: TZSButton;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure RbChoiceClick(Sender: TObject);
    procedure BtnStartClick(Sender: TObject);
    procedure BtnRetryClick(Sender: TObject);
    procedure BtnOpenDirClick(Sender: TObject);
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
    FRunning: Boolean;
    function SelectedProfile: string;
    procedure ApplyThemeOverrides;
    procedure UpdateCardState;
    procedure SetStatus(const S: string; Tone: Integer);
    procedure SetChoiceEnabled(AEnabled: Boolean);
    procedure StartBootstrap(const Profile: string);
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

function TLauncherForm.SelectedProfile: string;
begin
  if RbText.Checked then
    Exit('text');
  if RbNone.Checked then
    Exit('none');
  Result := 'standard';
end;

procedure TLauncherForm.SetStatus(const S: string; Tone: Integer);
begin
  LblStatus.Caption := S;
  LblStatus.Tag := Tone;
  case Tone of
    2: LblStatus.Font.Color := GZSPalette.Danger;
    5: LblStatus.Font.Color := GZSPalette.Success;
    1: LblStatus.Font.Color := GZSPalette.Muted;
  else
    LblStatus.Font.Color := GZSPalette.Accent;
  end;
end;

procedure TLauncherForm.ApplyThemeOverrides;
begin
  MemoLog.Color := GZSPalette.SurfaceAlt;
  MemoLog.Font.Color := GZSPalette.Text;
  RbStandard.Color := CardStandard.Color;
  RbText.Color := CardText.Color;
  RbNone.Color := CardNone.Color;
  RbStandard.Font.Color := GZSPalette.Text;
  RbText.Font.Color := GZSPalette.Text;
  RbNone.Font.Color := GZSPalette.Text;
  SetStatus('准备就绪：选择上方模型配置后点击“开始并进入”。', 3);
end;

procedure TLauncherForm.UpdateCardState;
  procedure StyleCard(ACard: TZSPanel; ARadio: TRadioButton; ASelected: Boolean);
  begin
    if ASelected then
    begin
      ACard.Color := GZSPalette.CardSelectedBg;
      ACard.BorderColor := GZSPalette.CardSelectedBorder;
    end
    else
    begin
      ACard.Color := GZSPalette.Surface;
      ACard.BorderColor := GZSPalette.Border;
    end;
    ACard.UseThemeBorder := True;
    ACard.ParentBackground := False;
    ACard.Invalidate;
    ARadio.Color := ACard.Color;
    ARadio.Font.Color := GZSPalette.Text;
    ARadio.Invalidate;
  end;
begin
  StyleCard(CardStandard, RbStandard, RbStandard.Checked);
  StyleCard(CardText, RbText, RbText.Checked);
  StyleCard(CardNone, RbNone, RbNone.Checked);
end;

procedure TLauncherForm.SetChoiceEnabled(AEnabled: Boolean);
begin
  RbStandard.Enabled := AEnabled;
  RbText.Enabled := AEnabled;
  RbNone.Enabled := AEnabled;
  CardStandard.Enabled := AEnabled;
  CardText.Enabled := AEnabled;
  CardNone.Enabled := AEnabled;
end;

procedure TLauncherForm.FormCreate(Sender: TObject);
begin
  SetZSTheme(True);
  ApplyZSTheme(Self);
  ApplyThemeOverrides;
  UpdateCardState;
  FRoot := ResolveRoot;
  FPython := ResolvePython(FRoot);
  MemoLog.Lines.Clear;
  MemoLog.Lines.Add('已定位内置运行环境与 Python 运行时。');
  MemoLog.Lines.Add('提示：纯规则模式无需下载；标准/仅文本模式会在首次运行时自动下载模型并加载。');
  ProgressBar.Position := 0;
  BtnRetry.Enabled := False;
  BtnStart.Enabled := True;
  FSawReady := False;
  FLaunching := False;
  FRunning := False;
  FLastLine := '';
  FProcess := nil;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 120;
  FTimer.Enabled := False;
  FTimer.OnTimer := @OnTimer;
end;

procedure TLauncherForm.FormDestroy(Sender: TObject);
begin
  StopBootstrap;
end;

procedure TLauncherForm.RbChoiceClick(Sender: TObject);
begin
  UpdateCardState;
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

procedure TLauncherForm.StartBootstrap(const Profile: string);
var
  Script: string;
begin
  StopBootstrap;
  FRunning := True;
  Script := IncludeTrailingPathDelimiter(FRoot) + 'runtime\bootstrap.py';
  if not FileExists(Script) then
  begin
    FRunning := False;
    SetStatus('缺少 runtime\bootstrap.py，无法启动', 2);
    MemoLog.Lines.Add('错误：找不到内置引导脚本 ' + ExtractFileName(Script));
    BtnRetry.Enabled := True;
    BtnStart.Enabled := True;
    SetChoiceEnabled(True);
    BtnExit.Caption := '退出';
    Exit;
  end;
  FSawReady := False;
  FLaunching := False;
  FBuffer := '';
  FLastLine := '';
  ProgressBar.Position := 0;
  BtnStart.Enabled := False;
  BtnRetry.Enabled := False;
  SetChoiceEnabled(False);
  BtnExit.Caption := '取消并退出';
  if Profile = 'standard' then
    SetStatus('正在准备：标准模式（文本 + 视觉模型）…', 3)
  else if Profile = 'text' then
    SetStatus('正在准备：仅文本模式…', 3)
  else
    SetStatus('正在准备：纯规则模式（不下载模型）…', 3);
  FProcess := TProcess.Create(nil);
  FProcess.Executable := FPython;
  FProcess.Parameters.Add(Script);
  FProcess.Parameters.Add('--root');
  FProcess.Parameters.Add(FRoot);
  FProcess.Parameters.Add('--profile');
  FProcess.Parameters.Add(Profile);
  FProcess.CurrentDirectory := FRoot;
  FProcess.Options := [poUsePipes, poNoConsole];
  try
    FProcess.Execute;
  except
    on E: Exception do
    begin
      FRunning := False;
      SetStatus('无法启动引导器：' + E.Message, 2);
      MemoLog.Lines.Add('错误：' + E.Message);
      FreeAndNil(FProcess);
      BtnRetry.Enabled := True;
      BtnStart.Enabled := True;
      SetChoiceEnabled(True);
      BtnExit.Caption := '退出';
      Exit;
    end;
  end;
  if FTimer <> nil then
    FTimer.Enabled := True;
end;

procedure TLauncherForm.BtnStartClick(Sender: TObject);
begin
  if FRunning then
    Exit;
  MemoLog.Lines.Add('--- 开始准备本地搜索环境 · 配置：' + SelectedProfile + ' ---');
  StartBootstrap(SelectedProfile);
end;

procedure TLauncherForm.BtnRetryClick(Sender: TObject);
begin
  if FRunning then
    Exit;
  MemoLog.Lines.Add('--- 重新检查本地运行环境 · 配置：' + SelectedProfile + ' ---');
  StartBootstrap(SelectedProfile);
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
      if (Pos('ERROR', Msg) > 0) or (Copy(Msg, 1, 5) = 'ERROR') then
        SetStatus(Msg, 2)
      else if (Pos('READY', Msg) > 0) or (Pos('CHECK 本地搜索环境已就绪', Msg) > 0) then
        SetStatus(Msg, 5)
      else
        SetStatus(Msg, 3);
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
  FRunning := False;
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
  if (ExitCode = 0) and (FSawReady or (Pos('READY', FLastLine) > 0)) then
  begin
    ProgressBar.Position := 100;
    SetStatus('环境已就绪，正在打开 ZSearch Studio…', 5);
    MemoLog.Lines.Add('完成：本地搜索环境已就绪。');
    FLaunching := True;
    LaunchApp;
    Close;
    Exit;
  end;
  SetStatus('启动未完成，请查看下方日志后点击“重新检查”', 2);
  MemoLog.Lines.Add(MaskText('结束：退出码 ' + IntToStr(ExitCode) + ' ' + Tail));
  BtnStart.Enabled := True;
  BtnRetry.Enabled := True;
  SetChoiceEnabled(True);
  BtnExit.Caption := '退出';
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
    SetStatus('未找到 ZSearch Studio 主程序，请重新安装', 2);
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

procedure TLauncherForm.BtnExitClick(Sender: TObject);
begin
  StopBootstrap;
  Close;
end;

end.