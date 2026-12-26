unit ZSearch.Main;

{ ZSearch Studio 1.1 main window (Z-Studio 2.12 redesign):
  left plugin/history sidebar, hero search bar, AI image search card, owner-drawn
  result cards, right answer/detail/log panel. All layout lives in zsearch.main.lfm. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, Windows, Graphics, Forms, Controls, StdCtrls, ExtCtrls,
  ComCtrls, CheckLst, Dialogs, Clipbrd, ShellAPI, LazUTF8,
  ZSearch.Types, ZSearch.Http, ZSearch.Text, ZSearch.Engines, ZSearch.Llm, ZSearch.Filter,
  ZSearch.Pipeline, ZSearch.Theme, ZSearch.UI, ZSearch.Image, ZSearch.SettingsForm;

type
  TSearchMainForm = class(TForm)
    StatusMain: TPanel;
    BottomPanel: TZSPanel;
    PanelBottomLine: TPanel;
    BtnOpenUrl: TZSButton;
    BtnCopyUrl: TZSButton;
    BtnCopyMagnet: TZSButton;
    BtnUp: TZSButton;
    BtnDown: TZSButton;
    BtnExport: TZSButton;
    LblPhase: TLabel;
    ProgressSearch: TProgressBar;
    SidebarPanel: TZSPanel;
    ShapeBrandMark: TShape;
    LblBrand: TLabel;
    LblBrandSub: TLabel;
    BtnNewSearch: TZSButton;
    LblHistoryTitle: TLabel;
    ListHistory: TListBox;
    LblEnginesTitle: TLabel;
    ChkListEngines: TCheckListBox;
    BtnAllEngines: TZSButton;
    BtnNoEngines: TZSButton;
    PanelSideDivider: TPanel;
    LblSideCardTitle: TLabel;
    LblSideTip: TLabel;
    LblSideFooter: TLabel;
    MainArea: TPanel;
    HeaderPanel: TZSPanel;
    PanelHeaderLine: TPanel;
    LblPageTitle: TLabel;
    LblQueryHint: TLabel;
    LblTagline: TLabel;
    BtnGuide: TZSButton;
    BtnTheme: TZSButton;
    BtnSettings: TZSButton;
    HeroHost: TPanel;
    HeroCard: TZSPanel;
    EditQuery: TEdit;
    PanelQueryLine: TPanel;
    BtnSearch: TZSButton;
    BtnImageSearch: TZSButton;
    BtnStop: TZSButton;
    LblIntent: TLabel;
    ComboIntent: TComboBox;
    LblSite: TLabel;
    EditSite: TEdit;
    LblProvider: TLabel;
    ComboProvider: TComboBox;
    LblShortcut: TLabel;
    ImageHost: TPanel;
    ImageCard: TZSPanel;
    ImageThumb: TImage;
    LblImageName: TLabel;
    LblImageSummary: TLabel;
    BtnAnalyzeAgain: TZSButton;
    BtnClearImage: TZSButton;
    FilterHost: TPanel;
    FilterCard: TZSPanel;
    EditInclude: TEdit;
    EditExclude: TEdit;
    LblMinScore: TLabel;
    ComboMinScore: TComboBox;
    LblFetchTopN: TLabel;
    ComboFetchTopN: TComboBox;
    ChkAiFilter: TCheckBox;
    ChkFeedback: TCheckBox;
    BtnRefilter: TZSButton;
    LblFilterStatus: TLabel;
    BodyHost: TPanel;
    RightPanel: TZSPanel;
    TabBar: TPanel;
    LblTabAnswer: TZSButton;
    LblTabDetail: TZSButton;
    LblTabLog: TZSButton;
    PanelTabLine: TPanel;
    MainPages: TPageControl;
    TabAnswer: TTabSheet;
    MemoAnswer: TMemo;
    TabDetail: TTabSheet;
    ImagePreview: TImage;
    MemoDetail: TMemo;
    TabLog: TTabSheet;
    MemoLog: TMemo;
    SplitterBody: TSplitter;
    ResultsCol: TPanel;
    ListResults: TListBox;
    EmptyPanel: TPanel;
    ShapeEmptyMark: TShape;
    LblEmptyTitle: TLabel;
    LblEmptyDesc: TLabel;
    LblEmptyTags: TLabel;
    ResultsHeader: TPanel;
    LblResultsTitle: TLabel;
    LblResultsMeta: TLabel;
    OpenImageDialog: TOpenDialog;
    ExportDialog: TSaveDialog;
    procedure TabLabelClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure EditQueryKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure EditQueryChange(Sender: TObject);
    procedure LblQueryHintClick(Sender: TObject);
    procedure UpdateQueryHint;
    procedure RefreshFilterHints;
    procedure BtnThemeClick(Sender: TObject);
    procedure BtnSettingsClick(Sender: TObject);
    procedure BtnGuideClick(Sender: TObject);
    procedure BtnSearchClick(Sender: TObject);
    procedure BtnImageSearchClick(Sender: TObject);
    procedure BtnStopClick(Sender: TObject);
    procedure BtnAnalyzeAgainClick(Sender: TObject);
    procedure BtnClearImageClick(Sender: TObject);
    procedure BtnNewSearchClick(Sender: TObject);
    procedure ListHistoryClick(Sender: TObject);
    procedure EngineItemClick(Sender: TObject);
    procedure ComboIntentChange(Sender: TObject);
    procedure ComboProviderChange(Sender: TObject);
    procedure FilterControlChange(Sender: TObject);
    procedure BtnAllEnginesClick(Sender: TObject);
    procedure BtnNoEnginesClick(Sender: TObject);
    procedure BtnRefilterClick(Sender: TObject);
    procedure ListResultsDrawItem(Control: TWinControl; Index: Integer; ARect: TRect;
      State: TOwnerDrawState);
    procedure ListResultsSelectionChange(Sender: TObject; User: Boolean);
    procedure ListResultsDblClick(Sender: TObject);
    procedure BtnOpenUrlClick(Sender: TObject);
    procedure BtnCopyUrlClick(Sender: TObject);
    procedure BtnCopyMagnetClick(Sender: TObject);
    procedure BtnUpClick(Sender: TObject);
    procedure BtnDownClick(Sender: TObject);
    procedure BtnExportClick(Sender: TObject);
  private
    FCfg: TSearchConfig;
    FPipeline: TSearchPipeline;
    FAnalyzeThread: TAnalyzeThread;
    FTimer: TTimer;
    FStatus: TSearchStatus;
    FShown: TSearchItemArray;
    FRawItems: TSearchItemArray;
    FRawQuery: string;
    FLastQuery: string;
    FRawIntentIdx: Integer;
    FLastLogCount: Integer;
    FHasResult: Boolean;
    FSyncingUi: Boolean;
    FShownOnce: Boolean;
    FAutoQuery: string;
    FAutoImage: string;
    FShotPath: string;
    FAutoTheme: string;
    FAutoTab: string;
    FAutoExitCode: Integer;
    FCapturing: Boolean;
    FSmokeChecks: TStringList;
    FSmokeMode: Boolean;
    { AI image search state }
    FImageOriginal: string;
    FImageUploadPath: string;
    FImageAttached: Boolean;
    FImageAnalysis: TAnalyzeResult;
    FImageQueries: TStringArray;
    FImageContextText: string;
    FImageKeywordsText: string;
    FAnalyzeStartTick: QWord;
    FAnalyzeStopped: Boolean;
    procedure DoFeedback(const Verdict: string);
    procedure InitCombos;
    procedure LoadEnginesToUi;
    procedure SyncCfgFromUi;
    procedure ApplyThemeNow;
    procedure UpdateThemeUi;
    procedure UpdateTabUi;
    procedure SetStatus(const S: string);
    procedure SetEmptyState(const Title, Desc: string; ErrorTone: Boolean = False);
    procedure SelectImageFile(const FileName: string);
    function PrepareUploadImage(const FileName: string; out UploadPath, Err: string): Boolean;
    procedure StartImageAnalysis;
    procedure HandleAnalyzeDone(const Res: TAnalyzeResult);
    procedure ResetAfterAnalyze(const ACaption: string);
    procedure EnsureImageEnginesChecked;
    procedure ClearImageAttachment;
    procedure StartFromUi(const Query: string);
    procedure StartSearch(const Query: string; const ImagePath: string = '';
      const ExtraQueries: TStringArray = nil; const ImageSummary: string = '';
      const ImageKeywords: string = '');
    procedure PollTimer(Sender: TObject);
    procedure FinishSearch(const St: TSearchStatus);
    procedure AutoCaptureIfNeeded;
    procedure FillGrid(const Items: TSearchItemArray);
    procedure UpdateDetail(Idx: Integer);
    procedure DoRefilter;
    procedure AddHistory(const Q: string);
    function SelectedItemIndex: Integer;
    function SelectedItem(out It: TSearchItem): Boolean;
    function BuildReport: string;
    procedure CaptureClient(const FileName: string);
    procedure CheckMark(const Cond: Boolean; const AName: string);
  public
    procedure StartAutoRun(const Query, ShotPath, Theme, TabName: string);
    procedure StartAutoImageRun(const ImagePath, ShotPath, Theme, TabName: string);
    procedure SetTheme(const ATheme: string);
    procedure LoadDemoData;
    function RunSmokeChecks(out Checks: TStringArray; out AllOk: Boolean): Boolean;
    procedure CaptureTo(const FileName: string);
    property AutoExitCode: Integer read FAutoExitCode;
  end;

var
  MainForm: TSearchMainForm;

implementation

{$R *.lfm}

const
  SHORT_ENGINE_LABELS: array[0..13] of string = (
    '必应 bing', '360搜索', '夸克', '百度',
    'DuckDuckGo', 'GitHub', 'arXiv',
    'Hacker News', 'Stack Overflow',
    'LimeTorrents', '磁力镜像',
    '百度图片', '必应图片', '百度识图');

{ ------------------------------------------------------------------ drawing helpers }

function TextWidthPx(Canvas: TCanvas; const S: string): Integer;
var
  R: TRect;
  WS: WideString;
begin
  R := Types.Rect(0, 0, 0, 0);
  WS := UTF8Decode(S);
  Windows.DrawTextW(Canvas.Handle, PWideChar(WS), Length(WS), R,
    DT_CALCRECT or DT_SINGLELINE or DT_NOPREFIX);
  Result := R.Right - R.Left;
end;

procedure TSearchMainForm.CheckMark(const Cond: Boolean; const AName: string);
begin
  if Cond then FSmokeChecks.Add('PASS ' + AName)
  else FSmokeChecks.Add('FAIL ' + AName);
end;

procedure TSearchMainForm.SetStatus(const S: string);
begin
  StatusMain.Caption := S;
end;

procedure TSearchMainForm.SetEmptyState(const Title, Desc: string; ErrorTone: Boolean);
begin
  LblEmptyTitle.Caption := Title;
  LblEmptyDesc.Caption := Desc;
  if ErrorTone then
  begin
    LblEmptyTitle.Font.Color := GZSPalette.Danger;
    ShapeEmptyMark.Brush.Color := GZSPalette.Danger;
  end
  else
  begin
    LblEmptyTitle.Font.Color := GZSPalette.Text;
    ShapeEmptyMark.Brush.Color := GZSPalette.Accent;
  end;
end;

function TSearchMainForm.PrepareUploadImage(const FileName: string; out UploadPath, Err: string): Boolean;
const
  MAX_SIDE = 1280;
var
  Pic: TPicture;
  Bmp: TBitmap;
  Jpg: TJPEGImage;
  Ext, OutPath: string;
  W, H, NW, NH, MaxSide: Integer;
  Sz: Int64;
begin
  Result := False;
  UploadPath := '';
  Err := '';
  Ext := LowerCase(ExtractFileExt(FileName));
  try
    Sz := 0;
    if FileExists(FileName) then
      with TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone) do
      try
        Sz := Size;
      finally
        Free;
      end;
    if (Sz > 0) and (Sz <= 2 * 1024 * 1024) and ((Ext = '.jpg') or (Ext = '.jpeg') or (Ext = '.png')) then
    begin
      UploadPath := FileName;
      Exit(True);
    end;
    Pic := TPicture.Create;
    try
      try
        Pic.LoadFromFile(FileName);
      except
        on E: Exception do
        begin
          Err := '无法读取该图片（支持 JPG / PNG / BMP / GIF）：' + E.Message;
          Exit;
        end;
      end;
      W := Pic.Width;
      H := Pic.Height;
      if (W <= 0) or (H <= 0) then
      begin
        Err := '图片尺寸无效';
        Exit;
      end;
      MaxSide := Max(W, H);
      if MaxSide > MAX_SIDE then
      begin
        NW := Round(W * MAX_SIDE / MaxSide);
        NH := Round(H * MAX_SIDE / MaxSide);
      end
      else
      begin
        NW := W;
        NH := H;
      end;
      NW := Max(1, NW);
      NH := Max(1, NH);
      Bmp := TBitmap.Create;
      try
        Bmp.SetSize(NW, NH);
        Bmp.Canvas.Brush.Color := clWhite;
        Bmp.Canvas.FillRect(Types.Rect(0, 0, NW, NH));
        Bmp.Canvas.StretchDraw(Types.Rect(0, 0, NW, NH), Pic.Graphic);
        Jpg := TJPEGImage.Create;
        try
          Jpg.Assign(Bmp);
          Jpg.CompressionQuality := 88;
          OutPath := IncludeTrailingPathDelimiter(GetTempDir) +
            Format('zsearch_upload_%d.jpg', [GetTickCount64]);
          Jpg.SaveToFile(OutPath);
          UploadPath := OutPath;
        finally
          Jpg.Free;
        end;
      finally
        Bmp.Free;
      end;
    finally
      Pic.Free;
    end;
    Result := UploadPath <> '';
  except
    on E: Exception do
    begin
      Err := '准备图片失败：' + E.Message;
      Result := False;
    end;
  end;
end;

{ ------------------------------------------------------------------ combos & config }

procedure TSearchMainForm.InitCombos;
var
  I, Sel: Integer;
  s: string;
begin
  FSyncingUi := True;
  try
    ComboIntent.Items.Clear;
    for I := 0 to INTENT_COUNT - 1 do
      ComboIntent.Items.Add(IntentLabels[I]);
    ComboIntent.ItemIndex := 0;

    ComboProvider.Items.Clear;
    ComboProvider.Items.Add(ProviderName(mpLocal));
    ComboProvider.Items.Add(ProviderName(mpDeepSeek));
    ComboProvider.Items.Add(ProviderName(mpOff));
    ComboProvider.ItemIndex := Ord(FCfg.Provider);
    if ComboProvider.ItemIndex < 0 then ComboProvider.ItemIndex := 0;

    ComboMinScore.Items.Clear;
    ComboMinScore.Items.Add('0.00');
    ComboMinScore.Items.Add('0.10');
    ComboMinScore.Items.Add('0.15');
    ComboMinScore.Items.Add('0.20');
    ComboMinScore.Items.Add('0.30');
    ComboMinScore.Items.Add('0.40');
    s := FormatFloat('0.00', FCfg.Filter.MinScore);
    Sel := ComboMinScore.Items.IndexOf(s);
    if Sel < 0 then
    begin
      ComboMinScore.Items.Add(s);
      Sel := ComboMinScore.Items.Count - 1;
    end;
    ComboMinScore.ItemIndex := Sel;

    ComboFetchTopN.Items.Clear;
    ComboFetchTopN.Items.Add('0');
    ComboFetchTopN.Items.Add('2');
    ComboFetchTopN.Items.Add('4');
    ComboFetchTopN.Items.Add('6');
    ComboFetchTopN.Items.Add('8');
    Sel := ComboFetchTopN.Items.IndexOf(IntToStr(FCfg.FetchTopN));
    if Sel < 0 then
    begin
      ComboFetchTopN.Items.Add(IntToStr(FCfg.FetchTopN));
      Sel := ComboFetchTopN.Items.Count - 1;
    end;
    ComboFetchTopN.ItemIndex := Sel;

    EditInclude.Text := JoinWords(FCfg.Filter.IncludeWords, ' ');
    EditExclude.Text := JoinWords(FCfg.Filter.ExcludeWords, ' ');
    ChkAiFilter.Checked := FCfg.Filter.UseAiFilter;
    ChkFeedback.Checked := FCfg.Filter.UseFeedback;
  finally
    FSyncingUi := False;
  end;
end;

procedure TSearchMainForm.LoadEnginesToUi;
var
  Cat: TEngineInfoArray;
  I: Integer;
begin
  Cat := EngineCatalog;
  FSyncingUi := True;
  try
    ChkListEngines.Items.Clear;
    for I := 0 to High(Cat) do
    begin
      ChkListEngines.Items.Add(SHORT_ENGINE_LABELS[I]);
      ChkListEngines.Checked[I] := EngineEnabled(FCfg, Cat[I].Name);
    end;
  finally
    FSyncingUi := False;
  end;
end;

procedure TSearchMainForm.SyncCfgFromUi;
var
  Cat: TEngineInfoArray;
  I, Idx: Integer;
begin
  Cat := EngineCatalog;
  Idx := ComboProvider.ItemIndex;
  if Idx < 0 then Idx := 0;
  case Idx of
    0: FCfg.Provider := mpLocal;
    1: FCfg.Provider := mpDeepSeek;
  else
    FCfg.Provider := mpOff;
  end;
  FCfg.Engines := nil;
  for I := 0 to High(Cat) do
    if (I < ChkListEngines.Count) and ChkListEngines.Checked[I] then
    begin
      SetLength(FCfg.Engines, Length(FCfg.Engines) + 1);
      FCfg.Engines[High(FCfg.Engines)] := Cat[I].Name;
    end;
  FCfg.Filter.IncludeWords := SplitWords(EditInclude.Text);
  FCfg.Filter.ExcludeWords := SplitWords(EditExclude.Text);
  FCfg.Filter.MinScore := StrToFloatDef(Trim(ComboMinScore.Text), 0.15);
  FCfg.Filter.UseAiFilter := ChkAiFilter.Checked;
  FCfg.Filter.UseFeedback := ChkFeedback.Checked;
  FCfg.FetchTopN := EnsureRange(StrToIntDef(Trim(ComboFetchTopN.Text), 4), 0, 10);
end;

{ ------------------------------------------------------------------ theme }

procedure TSearchMainForm.ApplyThemeNow;
begin
  SetZSTheme(FCfg.Theme <> 'dark');
  ApplyZSTheme(Self);
  if MemoAnswer <> nil then MemoAnswer.Color := GZSPalette.Surface;
  if MemoDetail <> nil then MemoDetail.Color := GZSPalette.Surface;
  if MemoLog <> nil then MemoLog.Color := GZSPalette.Surface;
  if SplitterBody <> nil then SplitterBody.Color := GZSPalette.Bg;
  if ListResults <> nil then ListResults.Color := GZSPalette.Bg;
  if ChkListEngines <> nil then ChkListEngines.Color := GZSPalette.SurfaceAlt;
  if ListHistory <> nil then ListHistory.Color := GZSPalette.SurfaceAlt;
  UpdateThemeUi;
  if ListResults <> nil then ListResults.Invalidate;
  if HeroCard <> nil then HeroCard.Invalidate;
  if RightPanel <> nil then RightPanel.Invalidate;
  Invalidate;
end;

procedure TSearchMainForm.UpdateThemeUi;
begin
  if FCfg.Theme = 'dark' then BtnTheme.Caption := '浅色主题'
  else BtnTheme.Caption := '深色主题';
  BtnTheme.Invalidate;
  UpdateTabUi;
end;

procedure TSearchMainForm.UpdateTabUi;
begin
  if (MainPages = nil) or (LblTabAnswer = nil) then Exit;
  LblTabAnswer.Active := MainPages.ActivePage = TabAnswer;
  LblTabDetail.Active := MainPages.ActivePage = TabDetail;
  LblTabLog.Active := MainPages.ActivePage = TabLog;
  LblTabAnswer.Invalidate;
  LblTabDetail.Invalidate;
  LblTabLog.Invalidate;
end;

procedure TSearchMainForm.TabLabelClick(Sender: TObject);
begin
  if Sender = LblTabAnswer then MainPages.ActivePage := TabAnswer
  else if Sender = LblTabDetail then MainPages.ActivePage := TabDetail
  else if Sender = LblTabLog then MainPages.ActivePage := TabLog;
  UpdateTabUi;
end;

function DrawTextU(ADC: HDC; const S: string; var R: TRect; Flags: UINT): Integer;
type
  TDrawTextWFn = function(hdc: HDC; lpchText: PWideChar; cchText: Integer;
    lprc: Pointer; format: UINT): Integer; stdcall;
var
  U: UnicodeString;
  Fn: TDrawTextWFn;
begin
  U := UTF8Decode(S);
  Fn := TDrawTextWFn(GetProcAddress(GetModuleHandleW('user32.dll'), 'DrawTextW'));
  if Assigned(Fn) then
    Result := Fn(ADC, PWideChar(U), Length(U), @R, Flags)
  else
    Result := DrawText(ADC, PChar(S), Length(S), R, Flags);
end;

procedure TSearchMainForm.CaptureClient(const FileName: string);
begin
  CaptureControlClient(Self, FileName);
end;

procedure TSearchMainForm.CaptureTo(const FileName: string);
begin
  if FCapturing then Exit;
  FCapturing := True;
  try
    UpdateTabUi;
    BringToFront;
    Application.ProcessMessages;
    Sleep(250);
    Application.ProcessMessages;
    CaptureClient(FileName);
  finally
    FCapturing := False;
  end;
end;

{ ------------------------------------------------------------------ lifecycle }

procedure TSearchMainForm.AddHistory(const Q: string);
var
  I: Integer;
begin
  if Trim(Q) = '' then Exit;
  for I := ListHistory.Items.Count - 1 downto 0 do
    if SameText(ListHistory.Items[I], Trim(Q)) then ListHistory.Items.Delete(I);
  ListHistory.Items.Insert(0, Trim(Q));
  while ListHistory.Items.Count > 6 do
    ListHistory.Items.Delete(ListHistory.Items.Count - 1);
end;

procedure TSearchMainForm.FormCreate(Sender: TObject);
begin
  BootLog('FormCreate enter');
  FCfg := LoadConfig;
  BootLog('FormCreate config loaded');
  FPipeline := nil;
  FAnalyzeThread := nil;
  FShown := nil;
  FRawItems := nil;
  FHasResult := False;
  FShownOnce := False;
  FAutoQuery := '';
  FAutoImage := '';
  FShotPath := '';
  FAutoTheme := '';
  FAutoTab := '';
  FAutoExitCode := 0;
  FImageOriginal := '';
  FImageUploadPath := '';
  FImageAttached := False;
  FImageAnalysis := Default(TAnalyzeResult);
  FImageQueries := nil;
  FImageContextText := '';
  FImageKeywordsText := '';
  FAnalyzeStopped := False;
  FSmokeChecks := TStringList.Create;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 250;
  FTimer.Enabled := False;
  FTimer.OnTimer := @PollTimer;
  ApplyThemeNow;
  BootLog('FormCreate theme ok');
  InitCombos;
  BootLog('FormCreate combos ok');
  LoadEnginesToUi;
  BootLog('FormCreate engines ok count=' + IntToStr(ChkListEngines.Items.Count));
  ImageHost.Visible := False;
  FillGrid(nil);
  SetEmptyState('开始一次深度搜索',
    '输入需求后按 Enter，或在左侧勾选搜索引擎插件。' + #13#10 +
    '也可以点击「AI 找图」上传一张照片，让本地视觉模型拆解后再搜索。');
  BootLog('FormCreate grid ok');
  MemoAnswer.Text := '欢迎使用 ZSearch Studio。' + #13#10#13#10 +
    '文字搜索：输入需求，AI 把需求改写成多条互补检索式，查询勾选的 14 个自研插件，' +
    '抓取正文做 BM25 摘录，再由反馈过滤器二次过滤并生成带引用的回答。' + #13#10#13#10 +
    'AI 找图：点击「AI 找图」选择一张照片，本地视觉模型会把图片拆成文字、主体与检索式，' +
    '随后同时搜索网页、图片与百度识图相似结果。';
  MemoDetail.Text := '在左侧结果列表中选中一张卡片，这里会显示完整链接、得分依据、抓取状态与正文摘录。';
  MemoLog.Text := '运行日志将在这里实时滚动显示。';
  LblPhase.Caption := '就绪';
  ProgressSearch.Position := 0;
  LblFilterStatus.Caption := '过滤：等待搜索';
  LblResultsMeta.Caption := '等待搜索';
  SetStatus('就绪：输入需求，选择计算源后开始搜索');
  BootLog('FormCreate texts ok');
  UpdateQueryHint;
  ActiveControl := EditQuery;
  BootLog('FormCreate exit ok');
end;

procedure TSearchMainForm.StartAutoRun(const Query, ShotPath, Theme, TabName: string);
begin
  FAutoQuery := Query;
  FShotPath := ShotPath;
  FAutoTheme := LowerCase(Theme);
  FAutoTab := LowerCase(TabName);
  if FAutoTheme = 'dark' then FCfg.Theme := 'dark' else
  if FAutoTheme = 'light' then FCfg.Theme := 'light';
end;

procedure TSearchMainForm.StartAutoImageRun(const ImagePath, ShotPath, Theme, TabName: string);
begin
  FAutoImage := ImagePath;
  FShotPath := ShotPath;
  FAutoTheme := LowerCase(Theme);
  FAutoTab := LowerCase(TabName);
  if FAutoTheme = 'dark' then FCfg.Theme := 'dark' else
  if FAutoTheme = 'light' then FCfg.Theme := 'light';
end;

procedure TSearchMainForm.SetTheme(const ATheme: string);
begin
  if ATheme = 'dark' then FCfg.Theme := 'dark' else FCfg.Theme := 'light';
  ApplyThemeNow;
end;

procedure TSearchMainForm.FormShow(Sender: TObject);
begin
  if FShownOnce then Exit;
  FShownOnce := True;
  ApplyThemeNow;
  UpdateQueryHint;
  ActiveControl := EditQuery;
  if FAutoImage <> '' then
  begin
    SelectImageFile(FAutoImage);
  end
  else if FAutoQuery <> '' then
  begin
    EditQuery.Text := FAutoQuery;
    StartFromUi(FAutoQuery);
  end;
end;

procedure TSearchMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
var
  T0: QWord;
begin
  FTimer.Enabled := False;
  if FPipeline <> nil then
  begin
    FPipeline.RequestCancel;
    T0 := GetTickCount64;
    while (not FPipeline.Finished) and (GetTickCount64 - T0 < 3000) do
    begin
      Application.ProcessMessages;
      Sleep(20);
    end;
    FreeAndNil(FPipeline);
  end;
  if FAnalyzeThread <> nil then
  begin
    FAnalyzeThread.Terminate;
    T0 := GetTickCount64;
    while (not FAnalyzeThread.Finished) and (GetTickCount64 - T0 < 1500) do
    begin
      Application.ProcessMessages;
      Sleep(20);
    end;
    if FAnalyzeThread.Finished then FreeAndNil(FAnalyzeThread)
    else
    begin
      FAnalyzeThread.FreeOnTerminate := True;
      FAnalyzeThread := nil;
    end;
  end;
  CanClose := True;
end;

procedure TSearchMainForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_F5) or ((Key = VK_RETURN) and (ssCtrl in Shift)) then
  begin
    Key := 0;
    BtnSearchClick(nil);
  end
  else if Key = VK_ESCAPE then
  begin
    if (FPipeline <> nil) or (FAnalyzeThread <> nil) then BtnStopClick(nil);
  end
  else if Key = VK_F1 then
  begin
    Key := 0;
    BtnGuideClick(nil);
  end
  else if (Key = Ord('F')) and (ssCtrl in Shift) then
  begin
    Key := 0;
    if EditQuery.Enabled then
    begin
      EditQuery.SetFocus;
      EditQuery.SelectAll;
    end;
  end;
end;

procedure TSearchMainForm.EditQueryKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and (not (ssShift in Shift)) then
  begin
    Key := 0;
    BtnSearchClick(nil);
  end;
end;

procedure TSearchMainForm.UpdateQueryHint;
begin
  if LblQueryHint = nil then Exit;
  LblQueryHint.Visible := Trim(EditQuery.Text) = '';
  if LblQueryHint.Visible then LblQueryHint.BringToFront;
end;

procedure TSearchMainForm.EditQueryChange(Sender: TObject);
begin
  UpdateQueryHint;
end;

procedure TSearchMainForm.RefreshFilterHints;
begin
  if EditInclude = nil then Exit;
  EditInclude.TextHint := '';
  EditInclude.TextHint := '包含词';
  EditExclude.TextHint := '';
  EditExclude.TextHint := '排除词';
end;

procedure TSearchMainForm.LblQueryHintClick(Sender: TObject);
begin
  LblQueryHint.Visible := False;
  EditQuery.SetFocus;
end;

{ ------------------------------------------------------------------ AI image search }

procedure TSearchMainForm.EnsureImageEnginesChecked;
var
  Cat: TEngineInfoArray;
  I, J: Integer;
  Found: Boolean;
begin
  Cat := EngineCatalog;
  for I := 0 to High(Cat) do
  begin
    if (Cat[I].Name <> 'baidu_image') and (Cat[I].Name <> 'bing_image') and
       (Cat[I].Name <> 'baidu_shitu') then Continue;
    Found := False;
    for J := 0 to ChkListEngines.Count - 1 do
      if J <= High(Cat) then ;
    if I < ChkListEngines.Count then
      ChkListEngines.Checked[I] := True;
    if Found then ;
  end;
end;

procedure TSearchMainForm.ResetAfterAnalyze(const ACaption: string);
begin
  BtnSearch.Enabled := True;
  BtnImageSearch.Enabled := True;
  BtnAnalyzeAgain.Enabled := True;
  BtnStop.Enabled := False;
  BtnRefilter.Enabled := FHasResult;
  EditQuery.Enabled := True;
  LblPhase.Caption := ACaption;
end;

procedure TSearchMainForm.ClearImageAttachment;
begin
  FImageAttached := False;
  FImageOriginal := '';
  FImageUploadPath := '';
  FImageAnalysis := Default(TAnalyzeResult);
  FImageQueries := nil;
  FImageContextText := '';
  FImageKeywordsText := '';
  ImageHost.Visible := False;
  ImageThumb.Picture.Clear;
  ImagePreview.Visible := False;
  ImagePreview.Picture.Clear;
end;

procedure TSearchMainForm.SelectImageFile(const FileName: string);
var
  UpPath, Err, Ext: string;
  Pic: TPicture;
begin
  if (FAnalyzeThread <> nil) or (FPipeline <> nil) then
  begin
    SetStatus('当前任务还在运行，请先等待完成或点击「停止」');
    Exit;
  end;
  if not FileExists(FileName) then
  begin
    SetStatus('图片不存在：' + FileName);
    Exit;
  end;
  if not PrepareUploadImage(FileName, UpPath, Err) then
  begin
    SetStatus(Err);
    ShowMessage(Err);
    Exit;
  end;
  ClearImageAttachment;
  FImageOriginal := FileName;
  FImageUploadPath := UpPath;
  FImageAttached := True;
  ImageHost.Visible := True;
  LblImageName.Caption := ExtractFileName(FileName);
  LblImageSummary.Caption := '本地视觉模型正在拆解图片内容、文字与搜索关键词…';
  LblImageSummary.Tag := 1;
  SetLabelTone(LblImageSummary, GZSPalette.Muted);
  try
    Pic := TPicture.Create;
    try
      Pic.LoadFromFile(UpPath);
      ImageThumb.Picture.Assign(Pic);
    finally
      Pic.Free;
    end;
  except
    ImageThumb.Picture.Clear;
  end;
  Ext := LowerCase(ExtractFileExt(FileName));
  if Ext = '' then Ext := '.jpg';
  MemoLog.Lines.Add('AI 找图：已选择图片 ' + ExtractFileName(FileName));
  MemoAnswer.Text := '本地视觉模型正在拆解这张图片…' + #13#10#13#10 +
    '识图完成后会自动用拆出的关键词搜索网页、图片和百度识图相似结果。';
  MainPages.ActivePage := TabAnswer;
  UpdateTabUi;
  StartImageAnalysis;
end;

procedure TSearchMainForm.BtnImageSearchClick(Sender: TObject);
begin
  if (FAnalyzeThread <> nil) or (FPipeline <> nil) then
  begin
    SetStatus('当前任务还在运行，请先等待完成或点击「停止」');
    Exit;
  end;
  if OpenImageDialog.Execute then
    SelectImageFile(OpenImageDialog.FileName);
end;

procedure TSearchMainForm.StartImageAnalysis;
begin
  if FImageUploadPath = '' then Exit;
  if FAnalyzeThread <> nil then Exit;
  SyncCfgFromUi;
  try
    SaveConfig(FCfg);
  except
  end;
  FAnalyzeStopped := False;
  FAnalyzeStartTick := GetTickCount64;
  BtnSearch.Enabled := False;
  BtnImageSearch.Enabled := False;
  BtnAnalyzeAgain.Enabled := False;
  BtnRefilter.Enabled := False;
  BtnStop.Enabled := True;
  EditQuery.Enabled := False;
  ProgressSearch.Position := 2;
  LblPhase.Caption := '正在识图…';
  LblFilterStatus.Caption := 'AI 找图：正在用本地视觉模型拆解图片…';
  LblResultsMeta.Caption := '正在识图';
  SetStatus('正在识图：' + ExtractFileName(FImageOriginal));
  MemoAnswer.Text := '本地视觉模型正在拆解图片内容、主体、图中文字与搜索关键词…' + #13#10#13#10 +
    '模型地址：' + VisionChatUrl(FCfg);
  MemoLog.Lines.Add('识图开始：' + ExtractFileName(FImageOriginal));
  BootLog('image analysis start: ' + ExtractFileName(FImageUploadPath) + ' model=' + FCfg.VisionModel + ' url=' + VisionChatUrl(FCfg));
  FAnalyzeThread := TAnalyzeThread.Create(FCfg, FImageUploadPath);
  FAnalyzeThread.Start;
  FTimer.Enabled := True;
end;

procedure TSearchMainForm.BtnAnalyzeAgainClick(Sender: TObject);
begin
  if (FAnalyzeThread <> nil) or (FPipeline <> nil) then
  begin
    SetStatus('当前任务还在运行，请稍候');
    Exit;
  end;
  if FImageUploadPath = '' then
  begin
    SetStatus('还没有选择图片，请点击「AI 找图」选择一张图片');
    Exit;
  end;
  StartImageAnalysis;
end;

procedure TSearchMainForm.BtnClearImageClick(Sender: TObject);
begin
  if (FAnalyzeThread <> nil) or (FPipeline <> nil) then
  begin
    SetStatus('正在执行任务，请先停止后再清除图片');
    Exit;
  end;
  ClearImageAttachment;
  SetStatus('已清除图片，可以继续文字搜索');
  LblFilterStatus.Caption := '过滤：等待搜索';
end;

procedure TSearchMainForm.HandleAnalyzeDone(const Res: TAnalyzeResult);
begin
  BootLog(Format('image analyze done ok=%s summary=%s queries=%s err=%s', [BoolToStr(Res.Ok,'true','false'), Res.Summary, JoinWords(Res.Queries,' | '), Res.Error]));
  FImageAnalysis := Res;
  if not Res.Ok then
  begin
    ResetAfterAnalyze('识图失败');
    ProgressSearch.Position := 0;
    LblImageSummary.Caption := Res.Error;
    LblImageSummary.Tag := 2;
    SetLabelTone(LblImageSummary, GZSPalette.Danger);
    LblFilterStatus.Caption := 'AI 找图：识图未完成';
    LblResultsMeta.Caption := '识图失败';
    MemoAnswer.Text := 'AI 识图没有完成：' + Res.Error + #13#10#13#10 +
      '可以这样处理：' + #13#10 +
      '1. 点击「重新识图」再试一次；' + #13#10 +
      '2. 在「设置 → 视觉模型」检查地址（默认 http://127.0.0.1:1234/v1）与模型名（默认 qwen3-vl-4b-instruct）；' + #13#10 +
      '3. 或者清除图片，直接用文字搜索。';
    MemoLog.Lines.Add('识图失败：' + Res.Error);
    SetStatus('识图失败：' + Res.Error);
    FStatus := Default(TSearchStatus);
    FStatus.Done := True;
    FStatus.Error := Res.Error;
    FHasResult := False;
    SetEmptyState('AI 识图没有完成', Res.Error + #13#10 + '可以点「重新识图」重试，或在「设置」检查视觉模型。', True);
    FTimer.Enabled := False;
    if FAutoImage <> '' then
    begin
      if FAutoTab = 'detail' then MainPages.ActivePage := TabDetail
      else if FAutoTab = 'log' then MainPages.ActivePage := TabLog
      else MainPages.ActivePage := TabAnswer;
      if FShotPath <> '' then
      try
        CaptureTo(FShotPath);
      except
        FAutoExitCode := 3;
      end;
      FAutoExitCode := 2;
      Close;
    end;
    Exit;
  end;

  FImageQueries := Copy(Res.Queries);
  FImageContextText := AnalysisToContext(Res);
  FImageKeywordsText := AnalysisKeywordsText(Res);
  LblImageName.Caption := ExtractFileName(FImageOriginal);
  if (FImageKeywordsText <> '') and (Pos('关键词', Res.Summary) = 0) then
    LblImageSummary.Caption := Res.Summary + ' · 关键词：' + FImageKeywordsText
  else
    LblImageSummary.Caption := Res.Summary;
  LblImageSummary.Tag := 1;
  SetLabelTone(LblImageSummary, GZSPalette.Muted);
  MemoLog.Lines.Add('识图完成：' + Res.Summary);
  if FImageKeywordsText <> '' then MemoLog.Lines.Add('关键词：' + FImageKeywordsText);
  if Length(Res.Queries) > 0 then MemoLog.Lines.Add('检索式：' + JoinWords(Res.Queries, ' | '));
  if Length(Res.Queries) > 0 then EditQuery.Text := Res.Queries[0];
  UpdateQueryHint;
  EnsureImageEnginesChecked;
  ResetAfterAnalyze('识图完成，开始搜索…');
  StartSearch(EditQuery.Text, FImageUploadPath, FImageQueries, FImageContextText, FImageKeywordsText);
end;

{ ------------------------------------------------------------------ search flow }

procedure TSearchMainForm.StartFromUi(const Query: string);
var
  Q: string;
begin
  Q := Trim(Query);
  if FImageAttached and FImageAnalysis.Ok and (FImageUploadPath <> '') then
    StartSearch(Q, FImageUploadPath, FImageQueries, FImageContextText, FImageKeywordsText)
  else
    StartSearch(Q);
end;

procedure TSearchMainForm.BtnSearchClick(Sender: TObject);
begin
  StartFromUi(EditQuery.Text);
end;

procedure TSearchMainForm.BtnStopClick(Sender: TObject);
begin
  if FAnalyzeThread <> nil then
  begin
    FAnalyzeStopped := True;
    FAnalyzeThread.Terminate;
    LblPhase.Caption := '正在停止识图…';
    SetStatus('正在停止识图…');
  end;
  if FPipeline <> nil then
  begin
    FPipeline.RequestCancel;
    LblPhase.Caption := '正在停止…';
    SetStatus('正在停止当前搜索…');
  end;
end;

procedure TSearchMainForm.BtnNewSearchClick(Sender: TObject);
begin
  if (FPipeline <> nil) or (FAnalyzeThread <> nil) then
  begin
    SetStatus('当前任务仍在运行，请先点击「停止」');
    Exit;
  end;
  ClearImageAttachment;
  EditQuery.Text := '';
  UpdateQueryHint;
  EditSite.Text := '';
  FillGrid(nil);
  SetEmptyState('开始一次深度搜索',
    '输入需求后按 Enter，或在左侧勾选搜索引擎插件。' + #13#10 +
    '也可以点击「AI 找图」上传一张照片，让本地视觉模型拆解后再搜索。');
  MemoAnswer.Text := '新的搜索已就绪。' + #13#10#13#10 +
    '输入需求后按 Enter 开始；点击「AI 找图」可以用图片拆解后的关键词搜索同款、出处或相似图片。';
  MemoDetail.Text := '选中结果卡片后，这里会显示链接、得分依据、抓取状态与正文摘录。';
  MemoLog.Text := '';
  LblPhase.Caption := '就绪';
  ProgressSearch.Position := 0;
  LblFilterStatus.Caption := '过滤：等待搜索';
  LblResultsMeta.Caption := '等待搜索';
  SetStatus('就绪：输入新的搜索需求');
  ActiveControl := EditQuery;
end;

procedure TSearchMainForm.StartSearch(const Query: string; const ImagePath: string;
  const ExtraQueries: TStringArray; const ImageSummary: string; const ImageKeywords: string);
var
  Q: string;
begin
  Q := Trim(Query);
  if (Q = '') and (Length(ExtraQueries) > 0) then Q := Trim(ExtraQueries[0]);
  if Q = '' then
  begin
    SetStatus('请先输入搜索需求，或点击「AI 找图」选择图片');
    EditQuery.SetFocus;
    Exit;
  end;
  if FPipeline <> nil then
  begin
    SetStatus('已有搜索在运行，请先等待完成或点击「停止」');
    Exit;
  end;
  BootLog('StartSearch query=' + Q + ' image=' + ImagePath + ' extra=' + JoinWords(ExtraQueries, ' | '));
  SyncCfgFromUi;
  try
    SaveConfig(FCfg);
  except
  end;
  FLastQuery := Q;
  FHasResult := False;
  FShown := nil;
  FRawItems := nil;
  FRawQuery := Q;
  FRawIntentIdx := EffectiveIntent(ComboIntent.ItemIndex, Q);
  FLastLogCount := 0;
  AddHistory(Q);
  FillGrid(nil);
  SetEmptyState('正在搜索…',
    '正在改写检索式并查询已勾选的插件，结果会显示在这里。');
  LblResultsMeta.Caption := '搜索中…';
  if ImageSummary <> '' then
    MemoAnswer.Text := '已按图片识别结果生成检索式：' + Q + #13#10#13#10 +
      '正在同时搜索网页、图片与百度识图相似结果，完成后会在这里给出带引用的回答…'
  else
    MemoAnswer.Text := '正在搜索：' + Q + #13#10#13#10 + '进度与日志见「运行日志」页签。';
  MemoDetail.Text := '搜索完成后，在左侧结果列表中选中一张卡片查看详情。';
  MemoLog.Text := '';
  MainPages.ActivePage := TabAnswer;
  UpdateTabUi;
  ProgressSearch.Position := 0;
  LblPhase.Caption := '准备搜索…';
  LblFilterStatus.Caption := '过滤：搜索进行中…';
  if ImagePath <> '' then
    SetStatus('AI 找图搜索中：' + Q)
  else
    SetStatus('正在搜索：' + Q);
  BtnSearch.Enabled := False;
  BtnImageSearch.Enabled := False;
  BtnAnalyzeAgain.Enabled := ImagePath = '';
  BtnStop.Enabled := True;
  EditQuery.Enabled := False;
  BtnRefilter.Enabled := False;

  FPipeline := TSearchPipeline.Create(FCfg, Q, ComboIntent.ItemIndex, Trim(EditSite.Text),
    ImagePath, ExtraQueries, ImageSummary, ImageKeywords);
  FPipeline.Start;
  FTimer.Enabled := True;
end;

procedure TSearchMainForm.PollTimer(Sender: TObject);
var
  St: TSearchStatus;
  I: Integer;
  Res: TAnalyzeResult;
  WasStopped: Boolean;
  Anim: Integer;
begin
  { Phase 1: vision analysis thread }
  if FAnalyzeThread <> nil then
  begin
    if not FAnalyzeThread.Finished then
    begin
      Anim := 5 + Integer((GetTickCount64 - FAnalyzeStartTick) div 180 mod 25);
      ProgressSearch.Position := EnsureRange(Anim, 2, 30);
      Exit;
    end;
    FAnalyzeThread.WaitFor;
    WasStopped := FAnalyzeStopped;
    Res := FAnalyzeThread.ResultSnapshot;
    FreeAndNil(FAnalyzeThread);
    if WasStopped then
    begin
      FTimer.Enabled := False;
      ResetAfterAnalyze('已停止识图');
      ProgressSearch.Position := 0;
      LblImageSummary.Caption := '识图已停止，可点击「重新识图」继续。';
      LblImageSummary.Tag := 1;
      SetLabelTone(LblImageSummary, GZSPalette.Muted);
      LblResultsMeta.Caption := '已停止';
      SetEmptyState('已停止识图', '点击图片卡片上的「重新识图」可以再次分析，或清除图片后使用文字搜索。');
      SetStatus('已停止识图');
      Exit;
    end;
    HandleAnalyzeDone(Res);
    Exit;
  end;

  if FPipeline = nil then Exit;
  St := FPipeline.Snapshot;
  ProgressSearch.Position := St.Percent;
  LblPhase.Caption := St.Phase;
  LblResultsMeta.Caption := St.Phase;
  if Length(St.Log) > FLastLogCount then
  begin
    for I := FLastLogCount to High(St.Log) do
      MemoLog.Lines.Add(St.Log[I]);
    FLastLogCount := Length(St.Log);
    MemoLog.SelStart := Length(MemoLog.Text);
    MemoLog.SelLength := 0;
  end;
  if St.Done then
  begin
    FTimer.Enabled := False;
    while not FPipeline.Finished do
    begin
      Application.ProcessMessages;
      Sleep(10);
    end;
    FreeAndNil(FPipeline);
    FinishSearch(St);
  end;
end;

procedure TSearchMainForm.FinishSearch(const St: TSearchStatus);
var
  Kept, SelIdx, I: Integer;
  Note: string;
begin
  BootLog(Format('FinishSearch kept=%d raw=%d err=%s', [St.KeptCount, St.TotalRaw, St.Error]));
  FStatus := St;
  FHasResult := True;
  FShown := St.Items;
  FRawItems := St.RawItems;
  if Length(FRawItems) = 0 then FRawItems := Copy(St.Items);
  ResetAfterAnalyze('完成');
  ProgressSearch.Position := 100;
  LblPhase.Caption := '完成';
  if St.ImageMode and (St.ImageAnalysis <> '') then
  begin
    ImageHost.Visible := True;
    LblImageName.Caption := ExtractFileName(FImageOriginal);
    LblImageSummary.Caption := St.ImageAnalysis;
    if (St.ImageKeywords <> '') and (Pos('关键词', St.ImageAnalysis) = 0) then
      LblImageSummary.Caption := LblImageSummary.Caption + ' · 关键词：' + St.ImageKeywords;
    LblImageSummary.Tag := 1;
    SetLabelTone(LblImageSummary, GZSPalette.Muted);
  end;
  FillGrid(FShown);
  if Length(FShown) = 0 then
    SetEmptyState('没有可展示的结果',
      '请检查网络、左侧引擎勾选或过滤条件；也可以放宽最低分、清空排除词后点击「重新过滤」。', St.Error <> '');

  if St.Answer <> '' then
    MemoAnswer.Text := St.Answer
  else if St.Error <> '' then
    MemoAnswer.Text := '本次搜索未完成：' + St.Error + #13#10 +
      '请检查网络、引擎开关或「设置」中的计算源与视觉模型配置。'
  else
    MemoAnswer.Text := '本次搜索没有可展示的答案。';

  MemoLog.Lines.Clear;
  MemoLog.Lines.AddStrings(St.Log);
  FLastLogCount := Length(St.Log);

  Kept := St.KeptCount;
  LblFilterStatus.Caption := Format('过滤：保留 %d / 召回 %d 条 · 类型：%s · %d 个检索式 · 用时 %.1f 秒',
    [Kept, St.TotalRaw, IntentLabels[EffectiveIntent(ComboIntent.ItemIndex, FLastQuery)],
     Length(St.Variants), St.ElapsedMs / 1000.0]);

  Note := '完成：' + IntToStr(Kept) + ' 条高相关结果（原始 ' + IntToStr(St.TotalRaw) + ' 条）· ' + St.Phase;
  if St.Error <> '' then
  begin
    Note := '未完成：' + St.Error;
    SetStatus(Note);
  end
  else
    SetStatus(Note);
  if St.AnswerErr <> '' then
    Note := Note + ' · AI 回答降级：' + St.AnswerErr;

  if Kept = 0 then
    MemoAnswer.Text := MemoAnswer.Text + #13#10#13#10 +
      '提示：没有结果通过反馈过滤器。可以在过滤条放宽最低分、清空排除词或点击「重新过滤」。'
  else
    MemoAnswer.Text := MemoAnswer.Text + #13#10#13#10 +
      '—— 来源：' + ProviderName(FCfg.Provider) + '；' + Note;

  MemoAnswer.SelStart := 0;
  MemoAnswer.SelLength := 0;
  if Length(FShown) > 0 then
  begin
    SelIdx := 0;
    if St.ImageMode then
      for I := 0 to High(FShown) do
        if (FShown[I].Kind = 'image') and (FShown[I].ThumbPath <> '') and
           FileExists(FShown[I].ThumbPath) then
        begin
          SelIdx := I;
          Break;
        end;
    FSyncingUi := True;
    try
      ListResults.ItemIndex := SelIdx;
    finally
      FSyncingUi := False;
    end;
    UpdateDetail(SelIdx);
  end
  else
    UpdateDetail(-1);
  AutoCaptureIfNeeded;
  if Note = '' then ;
end;

procedure TSearchMainForm.AutoCaptureIfNeeded;
begin
  if (FAutoQuery = '') and (FAutoImage = '') then Exit;
  if FAutoTab = 'detail' then MainPages.ActivePage := TabDetail
  else if FAutoTab = 'log' then MainPages.ActivePage := TabLog
  else MainPages.ActivePage := TabAnswer;
  UpdateTabUi;
  if FShotPath <> '' then
  begin
    try
      CaptureTo(FShotPath);
    except
      on E: Exception do FAutoExitCode := 3;
    end;
  end;
  if FStatus.Error <> '' then FAutoExitCode := 2;
  Close;
end;

function TSearchMainForm.SelectedItemIndex: Integer;
begin
  Result := -1;
  if (ListResults <> nil) and (ListResults.ItemIndex >= 0) and
     (ListResults.ItemIndex <= High(FShown)) then
    Result := ListResults.ItemIndex;
end;

function TSearchMainForm.SelectedItem(out It: TSearchItem): Boolean;
var
  Idx: Integer;
begin
  Idx := SelectedItemIndex;
  Result := (Idx >= 0) and (Idx < Length(FShown));
  if Result then It := FShown[Idx] else It := Default(TSearchItem);
end;

{ ------------------------------------------------------------------ results list & detail }

function StatusText(const It: TSearchItem): string;
begin
  if It.Matched then Result := '保留'
  else if Pos('AI 判定', It.BlockReason) = 1 then Result := 'AI 剔除'
  else if Pos('反馈过滤', It.BlockReason) = 1 then Result := '反馈剔除'
  else if Pos('命中排除词', It.BlockReason) = 1 then Result := '命中排除词'
  else if Pos('未包含必须词', It.BlockReason) = 1 then Result := '缺少必须词'
  else if Pos('得分', It.BlockReason) = 1 then Result := '低分过滤'
  else if It.BlockReason <> '' then Result := '已过滤'
  else Result := '未判定';
end;

procedure TSearchMainForm.FillGrid(const Items: TSearchItemArray);
var
  I: Integer;
  Matched: Integer;
begin
  FShown := Items;
  ListResults.Items.BeginUpdate;
  try
    ListResults.Items.Clear;
    for I := 0 to High(Items) do
      ListResults.Items.Add('');
  finally
    ListResults.Items.EndUpdate;
  end;
  if Length(Items) = 0 then
  begin
    LblResultsMeta.Caption := '0 条';
    ListResults.Visible := False;
    EmptyPanel.Visible := True;
    EmptyPanel.BringToFront;
  end
  else
  begin
    Matched := CountMatched(Items);
    LblResultsMeta.Caption := Format('%d 条 · 保留 %d', [Length(Items), Matched]);
    EmptyPanel.Visible := False;
    ListResults.Visible := True;
    ListResults.BringToFront;
    FSyncingUi := True;
    try
      ListResults.ItemIndex := 0;
    finally
      FSyncingUi := False;
    end;
  end;
  ListResults.Invalidate;
end;

procedure TSearchMainForm.ListResultsDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  It: TSearchItem;
  CardR, R, TextR: TRect;
  Selected: Boolean;
  Bg, Bd, Fg, SnipFg, BadgeBg, BadgeFg: TColor;
  Txt, S, ScoreTxt, Host: string;
  BW, BX, BY: Integer;
begin
  C := ListResults.Canvas;
  C.Brush.Style := bsSolid;
  C.Brush.Color := GZSPalette.Bg;
  C.FillRect(ARect);
  if (Index < 0) or (Index > High(FShown)) then Exit;
  It := FShown[Index];
  Selected := Index = ListResults.ItemIndex;
  CardR := Types.Rect(ARect.Left + 2, ARect.Top + 4, ARect.Right - 8, ARect.Bottom - 5);
  if CardR.Right <= CardR.Left + 24 then Exit;

  if Selected then
  begin
    Bg := GZSPalette.CardSelectedBg;
    Bd := GZSPalette.CardSelectedBorder;
  end
  else
  begin
    Bg := GZSPalette.Surface;
    Bd := GZSPalette.Border;
  end;
  C.Brush.Style := bsSolid;
  C.Brush.Color := Bg;
  C.Pen.Style := psSolid;
  C.Pen.Width := 1;
  C.Pen.Color := Bd;
  C.RoundRect(CardR.Left, CardR.Top, CardR.Right, CardR.Bottom, 12, 12);

  { left state bar }
  C.Pen.Style := psClear;
  if It.Matched then C.Brush.Color := GZSPalette.Accent
  else C.Brush.Color := GZSPalette.BorderStrong;
  C.RoundRect(CardR.Left + 10, CardR.Top + 16, CardR.Left + 14, CardR.Bottom - 16, 4, 4);

  { title }
  TextR := Types.Rect(CardR.Left + 26, CardR.Top + 10, CardR.Right - 150, CardR.Top + 34);
  C.Brush.Style := bsClear;
  C.Font.Name := 'Microsoft YaHei UI';
  C.Font.Height := -15;
  C.Font.Style := [fsBold];
  if It.Matched then Fg := GZSPalette.Text else Fg := GZSPalette.RowBlockText;
  C.Font.Color := Fg;
  if It.Title <> '' then Txt := It.Title else Txt := '(无标题)';
  DrawTextU(C.Handle, Txt, TextR,
    DT_LEFT or DT_VCENTER or DT_SINGLELINE or DT_END_ELLIPSIS or DT_NOPREFIX);

  { source + score on the right }
  ScoreTxt := EngineLabel(It.Engine);
  if It.Score > 0 then ScoreTxt := ScoreTxt + '  ' + FormatFloat('0.00', It.Score);
  R := Types.Rect(CardR.Right - 170, CardR.Top + 12, CardR.Right - 14, CardR.Top + 32);
  C.Font.Height := -12;
  C.Font.Style := [];
  C.Font.Color := GZSPalette.Muted;
  DrawTextU(C.Handle, ScoreTxt, R,
    DT_RIGHT or DT_VCENTER or DT_SINGLELINE or DT_END_ELLIPSIS or DT_NOPREFIX);

  { snippet (up to two lines) }
  TextR := Types.Rect(CardR.Left + 26, CardR.Top + 38, CardR.Right - 16, CardR.Top + 74);
  C.Font.Height := -13;
  C.Font.Style := [];
  if It.Matched then SnipFg := GZSPalette.Muted else SnipFg := GZSPalette.RowBlockText;
  C.Font.Color := SnipFg;
  if It.Snippet <> '' then Txt := WsCollapse(It.Snippet) else Txt := '（无摘要）';
  DrawTextU(C.Handle, Txt, TextR,
    DT_LEFT or DT_TOP or DT_WORDBREAK or DT_NOPREFIX);

  { bottom badges }
  BY := CardR.Bottom - 28;
  if It.Matched then
  begin
    Txt := '保留';
    BadgeBg := GZSPalette.AccentSoft;
    BadgeFg := GZSPalette.Accent;
  end
  else
  begin
    Txt := StatusText(It);
    BadgeBg := GZSPalette.BadgeBg;
    BadgeFg := GZSPalette.BadgeText;
  end;
  C.Font.Height := -12;
  C.Font.Style := [];
  BW := TextWidthPx(C, Txt) + 16;
  BX := CardR.Left + 26;
  C.Brush.Style := bsSolid;
  C.Brush.Color := BadgeBg;
  C.Pen.Style := psClear;
  C.RoundRect(BX, BY, BX + BW, BY + 20, 8, 8);
  R := Types.Rect(BX, BY, BX + BW, BY + 20);
  C.Font.Color := BadgeFg;
  C.Brush.Style := bsClear;
  DrawTextU(C.Handle, Txt, R, DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
  BX := BX + BW + 8;

  if It.Kind = 'image' then
  begin
    Txt := '图片';
    BW := TextWidthPx(C, Txt) + 16;
    C.Brush.Style := bsSolid;
    C.Brush.Color := GZSPalette.BadgeBg;
    C.Pen.Style := psClear;
    C.RoundRect(BX, BY, BX + BW, BY + 20, 8, 8);
    R := Types.Rect(BX, BY, BX + BW, BY + 20);
    C.Font.Color := GZSPalette.Accent;
    C.Brush.Style := bsClear;
    DrawTextU(C.Handle, Txt, R, DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
    BX := BX + BW + 8;
  end
  else if It.Kind = 'magnet' then
  begin
    Txt := '磁力';
    BW := TextWidthPx(C, Txt) + 16;
    C.Brush.Style := bsSolid;
    C.Brush.Color := GZSPalette.BadgeBg;
    C.Pen.Style := psClear;
    C.RoundRect(BX, BY, BX + BW, BY + 20, 8, 8);
    R := Types.Rect(BX, BY, BX + BW, BY + 20);
    C.Font.Color := GZSPalette.BadgeText;
    C.Brush.Style := bsClear;
    DrawTextU(C.Handle, Txt, R, DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
    BX := BX + BW + 8;
  end;

  S := It.Cat;
  if S <> '' then
  begin
    R := Types.Rect(BX, BY, CardR.Right - 16, BY + 20);
    C.Font.Color := GZSPalette.Subtle;
    C.Brush.Style := bsClear;
    DrawTextU(C.Handle, S, R,
      DT_LEFT or DT_VCENTER or DT_SINGLELINE or DT_END_ELLIPSIS or DT_NOPREFIX);
  end;
  Host := HostOf(It.Url);
  if Host <> '' then
  begin
    R := Types.Rect(CardR.Left + 380, BY, CardR.Right - 16, BY + 20);
    C.Font.Color := GZSPalette.Subtle;
    C.Brush.Style := bsClear;
    DrawTextU(C.Handle, Host, R,
      DT_RIGHT or DT_VCENTER or DT_SINGLELINE or DT_END_ELLIPSIS or DT_NOPREFIX);
  end;
end;

procedure TSearchMainForm.ListResultsSelectionChange(Sender: TObject; User: Boolean);
begin
  if FSyncingUi then Exit;
  if ListResults.ItemIndex >= 0 then
    UpdateDetail(ListResults.ItemIndex);
end;

procedure TSearchMainForm.ListResultsDblClick(Sender: TObject);
begin
  BtnOpenUrlClick(nil);
end;

procedure TSearchMainForm.UpdateDetail(Idx: Integer);
var
  It: TSearchItem;
  L: TStringList;
  ImgOk: Boolean;
begin
  ImagePreview.Visible := False;
  ImagePreview.Picture.Clear;
  if (Idx < 0) or (Idx > High(FShown)) then
  begin
    MemoDetail.Text := '暂无结果。在左侧结果列表中选中一张卡片，这里会显示完整链接、得分依据、抓取状态与正文摘录。';
    Exit;
  end;
  It := FShown[Idx];
  ImgOk := False;
  if (It.Kind = 'image') and (It.ThumbPath <> '') and FileExists(It.ThumbPath) then
  begin
    try
      ImagePreview.Picture.LoadFromFile(It.ThumbPath);
      ImagePreview.Visible := True;
      ImgOk := True;
    except
      ImagePreview.Picture.Clear;
      ImagePreview.Visible := False;
    end;
  end;
  L := TStringList.Create;
  try
    L.Add('【标题】' + It.Title);
    L.Add('【链接】' + It.Url);
    L.Add('【来源】' + EngineLabel(It.Engine) + '（插件：' + It.Engine + '，类别：' + It.Kind + '）');
    L.Add('【判定】分类：' + It.Cat + ' · 得分：' + FormatFloat('0.00', It.Score) +
      ' · RRF：' + FormatFloat('0.0000', It.RrfScore) + ' · 状态：' + StatusText(It));
    if It.BlockReason <> '' then L.Add('【过滤原因】' + It.BlockReason);
    if It.CatReason <> '' then L.Add('【依据】' + It.CatReason);
    if It.ThumbUrl <> '' then L.Add('【图片直链】' + It.ThumbUrl);
    if It.Kind = 'image' then
    begin
      if ImgOk then L.Add('【缩略图】已在右侧上方加载预览')
      else L.Add('【缩略图】未缓存（可复制图片直链打开）');
    end;
    if It.Size <> '' then L.Add('【大小】' + It.Size);
    if It.InfoHash <> '' then L.Add('【InfoHash】' + It.InfoHash);
    if It.Magnet <> '' then L.Add('【Magnet】' + It.Magnet)
    else if It.Kind = 'magnet' then L.Add('【Magnet】未取到（仅保留详情页链接；可复制链接手动打开）');
    if It.PageTitle <> '' then L.Add('【页面标题】' + It.PageTitle);
    if It.CrawlNote <> '' then L.Add('【正文抓取】' + It.CrawlNote);
    L.Add('');
    L.Add('【搜索结果摘要】');
    if It.Snippet <> '' then L.Add(It.Snippet) else L.Add('（无摘要）');
    L.Add('');
    L.Add('【正文摘录（BM25 最相关段落）】');
    if It.Excerpt <> '' then L.Add(It.Excerpt) else L.Add('（该条未抓取正文或抓取失败；可查看「运行日志」了解原因）');
    MemoDetail.Text := L.Text;
    MemoDetail.SelStart := 0;
    MemoDetail.SelLength := 0;
    SetStatus('已选第 ' + IntToStr(Idx + 1) + ' 条：' + It.Title);
  finally
    L.Free;
  end;
end;

{ ------------------------------------------------------------------ filter & feedback }

procedure TSearchMainForm.DoRefilter;
var
  Items, Sorted_: TSearchItemArray;
  I, J, K, IntentIdx, Kept: Integer;
  Tmp: TSearchItem;
  SelUrl: string;
  SelIdx: Integer;
begin
  if (not FHasResult) or (Length(FRawItems) = 0) then
  begin
    SetStatus('还没有可重新过滤的结果，请先搜索');
    Exit;
  end;
  SyncCfgFromUi;
  if not FSmokeMode then
    try
      SaveConfig(FCfg);
    except
    end;
  SelUrl := '';
  if SelectedItemIndex >= 0 then SelUrl := FShown[SelectedItemIndex].Url;
  IntentIdx := EffectiveIntent(ComboIntent.ItemIndex, FRawQuery);
  Items := Copy(FRawItems);
  ApplyRules(FRawQuery, IntentIdx, FCfg, Items);
  if FStatus.ImageMode then
  begin
    for I := 0 to High(Items) do
      if (Items[I].Kind = 'image') and (not Items[I].Matched) then
      begin
        Items[I].Matched := True;
        Items[I].BlockReason := '';
        if Items[I].Engine = 'baidu_shitu' then
        begin
          if Items[I].Score < 0.82 then Items[I].Score := 0.82;
        end
        else
        begin
          if Items[I].Score < 0.62 then Items[I].Score := 0.62;
        end;
      end;
  end;
  Kept := CountMatched(Items);
  Sorted_ := nil;
  for I := 0 to High(Items) do
    if Items[I].Matched then
    begin
      SetLength(Sorted_, Length(Sorted_) + 1);
      Sorted_[High(Sorted_)] := Items[I];
    end;
  for I := 0 to High(Items) do
    if not Items[I].Matched then
    begin
      SetLength(Sorted_, Length(Sorted_) + 1);
      Sorted_[High(Sorted_)] := Items[I];
    end;
  Items := Sorted_;
  for I := 0 to High(Items) - 1 do
    for J := I + 1 to High(Items) do
      if (Items[I].Matched = Items[J].Matched) and (Items[J].Score > Items[I].Score) then
      begin
        Tmp := Items[I];
        Items[I] := Items[J];
        Items[J] := Tmp;
      end;
  FShown := Items;
  FillGrid(FShown);
  SelIdx := 0;
  if SelUrl <> '' then
    for I := 0 to High(FShown) do
      if FShown[I].Url = SelUrl then
      begin
        SelIdx := I;
        Break;
      end;
  if Length(FShown) > 0 then
  begin
    FSyncingUi := True;
    try
      ListResults.ItemIndex := SelIdx;
    finally
      FSyncingUi := False;
    end;
    UpdateDetail(SelIdx);
  end
  else
    UpdateDetail(-1);
  LblFilterStatus.Caption := Format('重新过滤（规则 + 反馈）：保留 %d / 召回 %d 条 · 类型：%s',
    [Kept, Length(FRawItems), IntentLabels[IntentIdx]]);
  SetStatus(Format('重新过滤完成：保留 %d 条（召回 %d 条）', [Kept, Length(FRawItems)]));
  if (not FStatus.AnswerByAi) or (FStatus.AnswerErr <> '') then
  begin
    MemoAnswer.Text := BuildRuleAnswer(FRawQuery, IntentIdx, FShown, K) +
      #13#10#13#10 + '—— 已按当前过滤条件重新生成规则摘要';
    MemoAnswer.SelStart := 0;
    MemoAnswer.SelLength := 0;
  end;
  ListResults.Invalidate;
  if K = 0 then ;
end;

procedure TSearchMainForm.ComboIntentChange(Sender: TObject);
begin
  if FSyncingUi then Exit;
  if FHasResult and (FPipeline = nil) and (not FSmokeMode) then DoRefilter;
end;

procedure TSearchMainForm.ComboProviderChange(Sender: TObject);
begin
  if FSyncingUi then Exit;
  SyncCfgFromUi;
  SetStatus('计算源已切换为：' + ProviderName(FCfg.Provider) + '（下次搜索生效）');
end;

procedure TSearchMainForm.FilterControlChange(Sender: TObject);
begin
  if FSyncingUi then Exit;
  RefreshFilterHints;
  if FHasResult and (FPipeline = nil) and (not FSmokeMode) then DoRefilter;
end;

procedure TSearchMainForm.BtnRefilterClick(Sender: TObject);
begin
  DoRefilter;
end;

procedure TSearchMainForm.BtnUpClick(Sender: TObject);
begin
  DoFeedback('up');
end;

procedure TSearchMainForm.BtnDownClick(Sender: TObject);
begin
  DoFeedback('down');
end;

procedure TSearchMainForm.DoFeedback(const Verdict: string);
var
  It: TSearchItem;
  E: TFeedbackEntry;
  Kept: Integer;
begin
  if not FHasResult then
  begin
    SetStatus('还没有结果可反馈，请先搜索');
    Exit;
  end;
  if not SelectedItem(It) then
  begin
    SetStatus('请先在结果列表中选中一张结果卡片');
    Exit;
  end;
  if It.Url = '' then Exit;
  E := Default(TFeedbackEntry);
  E.Url := It.Url;
  E.Title := It.Title;
  E.Domain := HostOf(It.Url);
  E.Verdict := Verdict;
  E.Query := FRawQuery;
  E.Time := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
  try
    AppendFeedback(E);
  except
    on Ex: Exception do
    begin
      SetStatus('写入反馈失败：' + Ex.Message);
      Exit;
    end;
  end;
  ChkFeedback.Checked := True;
  DoRefilter;
  Kept := CountMatched(FShown);
  if Verdict = 'up' then
    SetStatus('已记录「有用」：该结果已加权保留，后续同类结果会优先（当前保留 ' + IntToStr(Kept) + ' 条）')
  else
    SetStatus('已记录「不相关」：该结果已剔除，后续同查询会被反馈过滤器拦截（当前保留 ' + IntToStr(Kept) + ' 条）');
end;

{ ------------------------------------------------------------------ toolbar actions }

procedure TSearchMainForm.BtnThemeClick(Sender: TObject);
begin
  SyncCfgFromUi;
  if FCfg.Theme = 'dark' then FCfg.Theme := 'light' else FCfg.Theme := 'dark';
  ApplyThemeNow;
  try
    SaveConfig(FCfg);
  except
  end;
  SetStatus('已切换为' + BoolToStr(FCfg.Theme <> 'dark', '浅色', '深色') + '主题（已记住选择）');
end;

procedure TSearchMainForm.BtnSettingsClick(Sender: TObject);
var
  Dlg: TSettingsForm;
begin
  if (FPipeline <> nil) or (FAnalyzeThread <> nil) then
  begin
    SetStatus('任务运行中，请先等待完成或停止后再打开设置');
    Exit;
  end;
  Dlg := TSettingsForm.Create(Self);
  try
    Dlg.Cfg := FCfg;
    Dlg.LoadFromCfg;
    Dlg.LblTestResult.Caption := '尚未测试连接';
    Dlg.LblTestResult.Font.Color := GZSPalette.Muted;
    if Dlg.ShowModal = mrOk then
    begin
      FCfg := Dlg.Cfg;
      FSyncingUi := True;
      try
        ComboProvider.ItemIndex := Ord(FCfg.Provider);
      finally
        FSyncingUi := False;
      end;
      ApplyThemeNow;
      SetStatus('设置已保存：' + ProviderName(FCfg.Provider) +
        Format('，抓取正文 %d 页，每引擎上限 %d 条，改写变体 %d 条', [FCfg.FetchTopN, FCfg.MaxPerEngine, FCfg.MaxVariants]));
      SyncCfgFromUi;
    end;
  finally
    Dlg.Free;
  end;
end;

procedure TSearchMainForm.BtnGuideClick(Sender: TObject);
const
  HELP_TEXT =
    'ZSearch Studio 使用步骤：' + #13#10 +
    '1. 在搜索框写清你要什么（信息、文档、文件、电影、视频或软件），按 Enter；' + #13#10 +
    '2. 「类型」可自动识别或手动指定；「站点」可填域名做站内深搜；' + #13#10 +
    '3. 左侧勾选要用的搜索插件：必应、360、夸克、百度、DuckDuckGo、GitHub、arXiv、HN、StackOverflow、' +
    'LimeTorrents、磁力镜像、百度图片、必应图片、百度识图；' + #13#10 +
    '4. AI 找图：点击搜索框右侧「AI 找图」选择照片，本地视觉模型会把图片拆成主体、场景、文字与检索式，' +
    '然后同时搜索网页、图片与百度识图相似结果；' + #13#10 +
    '5. 在结果卡片列表选中一张卡片看「结果详情」，双击打开链接；用「有用 + / 不相关 -」教会过滤器；' + #13#10 +
    '6. 过滤条可改必须包含、排除词、最低分、抓页数；点「重新过滤」立即重排，无需重新联网。' + #13#10 +
    '计算源在「设置」里切换：本地模型（LM Studio）、DeepSeek API 或纯规则模式；视觉模型地址与模型名也在设置里配置。';
begin
  MessageDlg('使用说明', HELP_TEXT, mtInformation, [mbOK], 0);
end;

procedure TSearchMainForm.BtnAllEnginesClick(Sender: TObject);
var
  I: Integer;
begin
  FSyncingUi := True;
  try
    for I := 0 to ChkListEngines.Count - 1 do
      ChkListEngines.Checked[I] := True;
  finally
    FSyncingUi := False;
  end;
  SetStatus('已勾选全部引擎插件');
end;

procedure TSearchMainForm.BtnNoEnginesClick(Sender: TObject);
var
  I: Integer;
begin
  FSyncingUi := True;
  try
    for I := 0 to ChkListEngines.Count - 1 do
      ChkListEngines.Checked[I] := False;
  finally
    FSyncingUi := False;
  end;
  SetStatus('已清空引擎勾选（搜索前请至少勾选一个）');
end;

procedure TSearchMainForm.EngineItemClick(Sender: TObject);
var
  I, N: Integer;
begin
  if FSyncingUi then Exit;
  N := 0;
  for I := 0 to ChkListEngines.Count - 1 do
    if ChkListEngines.Checked[I] then Inc(N);
  SetStatus(Format('已勾选 %d 个搜索插件（下次搜索生效）', [N]));
end;

procedure TSearchMainForm.ListHistoryClick(Sender: TObject);
begin
  if (ListHistory.ItemIndex >= 0) and (ListHistory.ItemIndex < ListHistory.Items.Count) then
  begin
    if (FPipeline <> nil) or (FAnalyzeThread <> nil) then
    begin
      SetStatus('任务运行中，请先停止后再切换历史搜索');
      Exit;
    end;
    EditQuery.Text := ListHistory.Items[ListHistory.ItemIndex];
  UpdateQueryHint;
    EditQuery.SetFocus;
    SetStatus('已填入历史搜索词，按 Enter 可重新搜索');
  end;
end;

procedure TSearchMainForm.BtnOpenUrlClick(Sender: TObject);
var
  It: TSearchItem;
  Target: string;
  R: NativeUInt;
begin
  if not SelectedItem(It) then
  begin
    SetStatus('请先在结果列表中选中一张结果卡片');
    Exit;
  end;
  if Copy(It.Url, 1, 4) = 'http' then Target := It.Url
  else if It.Magnet <> '' then Target := It.Magnet
  else Target := It.Url;
  if Target = '' then Exit;
  R := ShellExecuteW(Handle, 'open', PWideChar(WideString(Target)), nil, nil, SW_SHOWNORMAL);
  if R <= 32 then
    SetStatus('系统无法打开该链接（可先「复制链接」后手动打开）')
  else
    SetStatus('已调用系统默认程序打开：' + Copy(Target, 1, 80));
end;

procedure TSearchMainForm.BtnCopyUrlClick(Sender: TObject);
var
  It: TSearchItem;
begin
  if not SelectedItem(It) then
  begin
    SetStatus('请先在结果列表中选中一张结果卡片');
    Exit;
  end;
  Clipboard.AsText := It.Url;
  SetStatus('已复制链接到剪贴板：' + Copy(It.Url, 1, 90));
end;

procedure TSearchMainForm.BtnCopyMagnetClick(Sender: TObject);
var
  It: TSearchItem;
begin
  if not SelectedItem(It) then
  begin
    SetStatus('请先在结果列表中选中一张结果卡片');
    Exit;
  end;
  if It.Magnet = '' then
  begin
    SetStatus('这条结果没有 magnet 链接（可在「打开链接」进入详情页获取，或用磁力镜像插件重试）');
    Exit;
  end;
  Clipboard.AsText := It.Magnet;
  SetStatus('已复制 magnet 链接到剪贴板（infohash ' + It.InfoHash + '）');
end;

function TSearchMainForm.BuildReport: string;
var
  L: TStringList;
  I, N: Integer;
  It: TSearchItem;
  Snip: string;
begin
  L := TStringList.Create;
  try
    L.Add('# ZSearch Studio 搜索报告');
    L.Add('');
    L.Add('- 生成时间：' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Now));
    L.Add('- 搜索需求：' + FRawQuery);
    L.Add('- 结果类型：' + IntentLabels[EffectiveIntent(ComboIntent.ItemIndex, FRawQuery)]);
    L.Add('- 计算源：' + ProviderName(FCfg.Provider));
    if FStatus.ImageMode then
    begin
      L.Add('- 搜索模式：AI 找图（视觉模型拆图 + 多引擎 + 以图搜图）');
      L.Add('- 识图分析：' + WsCollapse(FStatus.ImageAnalysis));
    end;
    L.Add('- 召回 ' + IntToStr(Length(FRawItems)) + ' 条，过滤保留 ' + IntToStr(CountMatched(FShown)) + ' 条');
    L.Add('- 引擎统计：');
    for I := 0 to High(FStatus.EngineStats) do
      L.Add('  - ' + FStatus.EngineStats[I]);
    L.Add('');
    L.Add('## AI 回答 / 摘要');
    L.Add('');
    L.Add(MemoAnswer.Text);
    L.Add('');
    L.Add('## 高相关结果');
    L.Add('');
    N := 0;
    for I := 0 to High(FShown) do
    begin
      It := FShown[I];
      if not It.Matched then Continue;
      Inc(N);
      L.Add(Format('%d. **%s** — %s（得分 %.2f）', [N, It.Title, EngineLabel(It.Engine), It.Score]));
      L.Add('   - 链接：' + It.Url);
      if It.ThumbUrl <> '' then L.Add('   - 图片直链：' + It.ThumbUrl);
      if It.Magnet <> '' then L.Add('   - 磁力：' + It.Magnet);
      if It.Size <> '' then L.Add('   - 大小：' + It.Size);
      if It.Excerpt <> '' then Snip := It.Excerpt else Snip := It.Snippet;
      Snip := WsCollapse(Snip);
      if UTF8Length(Snip) > 80 then Snip := UTF8Copy(Snip, 1, 80) + '…';
      if Snip <> '' then L.Add('   - 摘录：' + Snip);
      L.Add('');
    end;
    if N = 0 then L.Add('（无）');
    L.Add('');
    L.Add('## 被过滤的结果');
    L.Add('');
    N := 0;
    for I := 0 to High(FShown) do
    begin
      It := FShown[I];
      if It.Matched then Continue;
      Inc(N);
      L.Add('- ' + It.Title + ' — ' + It.Url);
      L.Add('  - 原因：' + It.BlockReason);
    end;
    if N = 0 then L.Add('（无）');
    Result := L.Text;
  finally
    L.Free;
  end;
end;

procedure TSearchMainForm.BtnExportClick(Sender: TObject);
var
  L: TStringList;
begin
  if not FHasResult then
  begin
    SetStatus('还没有搜索结果可导出，请先搜索');
    Exit;
  end;
  ExportDialog.FileName := 'zsearch-report-' + FormatDateTime('yyyymmdd-hhnnss', Now) + '.md';
  if not ExportDialog.Execute then Exit;
  L := TStringList.Create;
  try
    try
      L.Text := BuildReport;
      L.SaveToFile(ExportDialog.FileName);
      SetStatus('报告已导出：' + ExtractFileName(ExportDialog.FileName) +
        '（含答案、' + IntToStr(CountMatched(FShown)) + ' 条高相关结果与过滤说明）');
    except
      on E: Exception do
        SetStatus('导出失败：' + E.Message);
    end;
  finally
    L.Free;
  end;
end;

{ ------------------------------------------------------------------ demo, smoke, capture }

function DemoItem(const Title, Url, Snippet, Engine, Kind, Cat: string; Score: Double;
  Matched: Boolean; const Reason, Magnet, IH, Size, Excerpt, Crawl: string): TSearchItem;
begin
  Result := Default(TSearchItem);
  Result.Title := Title;
  Result.Url := Url;
  Result.Snippet := Snippet;
  Result.Engine := Engine;
  Result.Kind := Kind;
  Result.Cat := Cat;
  Result.Score := Score;
  Result.RrfScore := Score / 10;
  Result.Matched := Matched;
  if Matched then Result.BlockReason := ''
  else Result.BlockReason := Reason;
  Result.CatReason := Reason;
  Result.Magnet := Magnet;
  Result.InfoHash := IH;
  Result.Size := Size;
  Result.Excerpt := Excerpt;
  Result.CrawlNote := Crawl;
end;

procedure TSearchMainForm.LoadDemoData;
var
  Items: TSearchItemArray;
begin
  SetLength(Items, 6);
  Items[0] := DemoItem('Z-AgentHub：开源多语言 MCP 智能体枢纽（AI 搜索子系统）',
    'https://github.com/PassByYou888/Z-AgentHub', '开源 AI Agent 枢纽，内置自研搜索插件与带引用的深度检索。',
    'github', 'api', '信息 / 资料', 0.91, True, '整句命中；词覆盖 4/4；开放API来源；', '', '', '',
    'Z-AgentHub 提供 MCP 网关、Relay 与 AI 搜索子系统，支持多引擎聚合与引用回答。',
    '正文 5120 字，8 段，BM25 摘录 18ms');
  Items[1] := DemoItem('AI 搜索工具怎么选？2026 年开源方案对比',
    'https://example.org/ai-search-2026', '对比开源 AI 搜索工具的多引擎召回、磁力与结果过滤能力，适合个人自建搜索器。',
    'bing', 'web', '信息 / 资料', 0.86, True, '整句命中；词覆盖 3/4；', '', '', '',
    '个人 AI 搜索器通常由查询改写、多路召回、正文抽取、过滤排序和带引用回答五段组成。',
    '正文 3860 字，6 段，BM25 摘录 22ms');
  Items[2] := DemoItem('开源 AI 搜索工具 ZSearch Studio 设计文档（PDF）',
    'https://example.org/docs/zsearch-studio.pdf', '开源 AI 搜索工具设计文档：本地模型与 DeepSeek 双计算源、反馈信息过滤器与磁力插件。',
    'so360', 'web', '文档', 0.78, True, '词覆盖 3/4；意图词3命中；扩展名 .pdf；', '', '', '',
    '过滤器按必须包含词、排除词、最低分与反馈学习四层规则对召回结果二次排序。',
    '正文 2410 字，4 段，BM25 摘录 31ms');
  Items[3] := DemoItem('示例电影 4K BluRay 中英双字 磁力下载',
    'https://example.net/torrent/12345', '2160p HDR10 HEVC 中字，种子健康。',
    'limetorrents', 'magnet', '电影', 0.74, True, '磁力来源；意图词4命中；已取到 magnet；',
    'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&dn=Demo.Movie.2026.2160p',
    '0123456789abcdef0123456789abcdef01234567', '18.6 GB',
    '2160p HDR10 HEVC DTS-HD 中英双字，文件列表含正片与花絮。', '正文 620 字');
  Items[4] := DemoItem('广告推广：领取优惠券限时优惠',
    'https://ads.example.com/promo', '点击领取红包，全网最低价。',
    'baidu', 'web', '信息 / 资料', 0.05, False, '命中排除词：广告', '', '', '', '', '');
  Items[5] := DemoItem('某网盘资源打包下载（已失效）',
    'https://example.org/pan/old-link', '网盘链接已过期。',
    'quark', 'web', '信息 / 资料', 0.02, False, '得分 0.02 低于阈值 0.15', '', '', '', '', '');
  FShown := Items;
  FRawItems := Copy(Items);
  FRawQuery := '开源 AI 搜索工具 磁力';
  FLastQuery := FRawQuery;
  FSyncingUi := True;
  try
    EditQuery.Text := FRawQuery;
    EditInclude.Text := '';
    EditExclude.Text := '';
    ComboMinScore.ItemIndex := ComboMinScore.Items.IndexOf('0.15');
    ComboFetchTopN.ItemIndex := ComboFetchTopN.Items.IndexOf('4');
    ChkAiFilter.Checked := True;
    ChkFeedback.Checked := True;
    ComboIntent.ItemIndex := 0;
  finally
    FSyncingUi := False;
  end;
  UpdateQueryHint;
  RefreshFilterHints;
  FHasResult := True;
  FStatus := Default(TSearchStatus);
  FStatus.Done := True;
  FStatus.TotalRaw := 6;
  FStatus.KeptCount := 4;
  FStatus.ElapsedMs := 3200;
  SetLength(FStatus.EngineStats, 4);
  FStatus.EngineStats[0] := '必应：8 条 · 820ms';
  FStatus.EngineStats[1] := '360搜索：8 条 · 640ms';
  FStatus.EngineStats[2] := 'GitHub：8 条 · 410ms';
  FStatus.EngineStats[3] := 'LimeTorrents：6 条 · 1580ms';
  FStatus.AnswerByAi := True;
  FStatus.Answer := '（演示数据）根据以上资料：个人 AI 搜索器一般由查询改写、多引擎召回、正文抓取、反馈过滤与带引用回答五段组成 [1][2]。' + #13#10 +
    '- 支持本地模型与 DeepSeek 双计算源，可按需切换或退化为纯规则模式 [1][3]。' + #13#10 +
    '- 反馈信息过滤器包含必须词、排除词、最低分、AI 二次判定与反馈学习 [2][3]。' + #13#10 +
    '- 磁力类需求可在检索结果中直接提取 magnet 链接 [4]。';
  FillGrid(FShown);
  FSyncingUi := True;
  try
    ListResults.ItemIndex := 0;
  finally
    FSyncingUi := False;
  end;
  MemoAnswer.Text := FStatus.Answer;
  MemoLog.Text := '开始搜索：' + FRawQuery + #13#10 +
    '期望类型：信息 / 资料；计算源：本地模型（LM Studio）' + #13#10 +
    'AI 改写得到 2 条互补检索式：' + #13#10 + '  · open source ai search tool' + #13#10 +
    '  [必应] 必应：8 条 · 820ms' + #13#10 + '  [360搜索] 360搜索：8 条 · 640ms' + #13#10 +
    '  [GitHub] GitHub：8 条 · 410ms' + #13#10 + '  [LimeTorrents] LimeTorrents：6 条 · 1580ms' + #13#10 +
    '原始召回 6 条（演示数据）' + #13#10 + '规则过滤：保留 4 / 6' + #13#10 +
    'AI 二次判定完成：共复核 4 条，保留 4 条' + #13#10 + '完成：耗时 3.2 秒，原始 6 条，保留 4 条';
  LblFilterStatus.Caption := '过滤：保留 4 / 召回 6 条 · 类型：信息 / 资料 · 3 个检索式 · 用时 3.2 秒';
  LblPhase.Caption := '完成';
  ProgressSearch.Position := 100;
  SetStatus('演示数据已加载：4 条保留 / 6 条召回');
  UpdateDetail(0);
  ListResults.ItemIndex := 0;
  ListResults.Invalidate;
end;

function TSearchMainForm.RunSmokeChecks(out Checks: TStringArray; out AllOk: Boolean): Boolean;
var
  I, Before, After: Integer;
  Dlg: TSettingsForm;
  Ok: Boolean;
  ThemeBefore: string;
  AR: TAnalyzeResult;
begin
  if FSmokeChecks = nil then FSmokeChecks := TStringList.Create;
  FSmokeChecks.Clear;
  FSmokeMode := True;
  LoadDemoData;

  CheckMark((EditQuery <> nil) and (ListResults <> nil) and (ChkListEngines <> nil) and
    (MainPages <> nil) and (MemoAnswer <> nil) and (MemoDetail <> nil) and (MemoLog <> nil) and
    (ListHistory <> nil) and (ImageCard <> nil) and (EmptyPanel <> nil) and
    (BtnImageSearch <> nil) and (ImagePreview <> nil) and (BtnSearch <> nil),
    'main controls exist');
  CheckMark(ChkListEngines.Count = 14, 'engine checklist has 14 plugins');
  CheckMark(EngineKnown('baidu_image') and EngineKnown('bing_image') and EngineKnown('baidu_shitu'),
    'image search plugins registered');
  CheckMark(ComboIntent.Items.Count = INTENT_COUNT, 'intent combo has items');
  CheckMark(ComboProvider.Items.Count = 3, 'provider combo has 3 items');
  CheckMark(ListResults.Count = 6, 'demo result cards = 6');
  CheckMark(CountMatched(FShown) = 4, 'demo matched = 4');
  CheckMark((EditQuery.Text = FRawQuery) and (not LblQueryHint.Visible), 'demo query visible in search box');
  CheckMark(Pos('来源', MemoDetail.Text) > 0, 'detail memo filled');
  CheckMark(Pos('演示数据', MemoAnswer.Text) > 0, 'answer memo filled');
  CheckMark(Pos('完成：', MemoLog.Text) > 0, 'log memo filled');

  { offline tests for image analysis parser and preview state }
  CheckMark(ParseVisionAnalysis(
    '```json' + #10 +
    '{"summary":"白色陶瓷马克杯放在木桌上","subject":"白色陶瓷马克杯","scene":"木桌","ocr":"ZSearch","style":"极简","keywords":["白色","陶瓷","马克杯"],"queries":["白色陶瓷马克杯 同款","极简陶瓷杯 品牌"]}' + #10 +
    '```', AR) and (AR.Subject = '白色陶瓷马克杯') and (Length(AR.Keywords) = 3) and
    (Length(AR.Queries) = 2) and (Pos('马克杯', AR.Summary) > 0), 'vision analysis json parses');
  CheckMark((not ImageHost.Visible) and (Pos('AI 识图没有完成', '') = 0), 'image card hidden in text mode');

  ThemeBefore := FCfg.Theme;
  FCfg.Theme := 'dark';
  ApplyThemeNow;
  CheckMark((not GZSPalette.Light) and (BtnTheme.Caption = '浅色主题'), 'dark theme applied');
  FCfg.Theme := ThemeBefore;
  ApplyThemeNow;
  CheckMark(GZSPalette.Light, 'light theme restored');

  DoRefilter;
  Before := CountMatched(FShown);
  BootLog(Format('smoke refilter baseline=%d (demo hardcoded=4)', [Before]));
  CheckMark(Before = 4, 'demo refilter baseline = 4');
  FSyncingUi := True;
  try
    EditInclude.Text := 'Z-AgentHub';
    ComboMinScore.ItemIndex := ComboMinScore.Items.IndexOf('0.00');
    ChkFeedback.Checked := False;
  finally
    FSyncingUi := False;
  end;
  DoRefilter;
  After := CountMatched(FShown);
  BootLog(Format('smoke refilter include=%d', [After]));
  CheckMark((After >= 1) and (After <= Before), 'include-word refilter narrows result');
  FSyncingUi := True;
  try
    EditInclude.Text := '';
    EditExclude.Text := '';
    ComboMinScore.ItemIndex := ComboMinScore.Items.IndexOf('0.15');
    ChkFeedback.Checked := True;
  finally
    FSyncingUi := False;
  end;
  RefreshFilterHints;
  DoRefilter;
  CheckMark(CountMatched(FShown) = Before, 'refilter restores matched count');

  { tabs }
  MainPages.ActivePage := TabDetail;
  UpdateTabUi;
  CheckMark((MainPages.ActivePage = TabDetail) and LblTabDetail.Active, 'detail tab active');
  MainPages.ActivePage := TabLog;
  UpdateTabUi;
  CheckMark((MainPages.ActivePage = TabLog) and LblTabLog.Active, 'log tab active');
  MainPages.ActivePage := TabAnswer;
  UpdateTabUi;
  CheckMark((MainPages.ActivePage = TabAnswer) and LblTabAnswer.Active, 'answer tab active');

  CheckMark((Pos('# ZSearch Studio 搜索报告', BuildReport) > 0) and (Pos('高相关结果', BuildReport) > 0),
    'markdown report builds');

  Dlg := TSettingsForm.Create(Self);
  try
    Dlg.Cfg := FCfg;
    Dlg.LoadFromCfg;
    Dlg.Show;
    Application.ProcessMessages;
    CheckMark((Dlg.ComboProvider.Items.Count = 3) and (Dlg.EditLocalUrl.Text <> '') and
      (Dlg.EditVisionUrl.Text <> '') and (Dlg.EditVisionModel.Text <> ''),
      'settings dialog builds');
    Dlg.Close;
  finally
    Dlg.Free;
  end;

  Ok := True;
  for I := 0 to FSmokeChecks.Count - 1 do
    if Copy(FSmokeChecks[I], 1, 4) <> 'PASS' then Ok := False;
  AllOk := Ok;
  SetLength(Checks, FSmokeChecks.Count);
  for I := 0 to FSmokeChecks.Count - 1 do Checks[I] := FSmokeChecks[I];
  ListResults.Invalidate;
  FSmokeMode := False;
  Result := Ok;
end;

end.
