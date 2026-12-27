unit ZSearch.Pipeline;

{ Closed-loop AI search pipeline running in a background thread:
  rewrite queries -> multi-engine recall (14 self-developed plugins) -> URL/magnet dedup + RRF ->
  crawl top pages & extract passages (chunk + BM25) -> feedback filter (rules + optional AI
  re-judge + user feedback learning) -> cited AI answer or rule summary. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, SyncObjs, Math, StrUtils, LazUTF8, RegExpr,
  ZSearch.Types, ZSearch.Http, ZSearch.Text, ZSearch.Engines, ZSearch.Llm, ZSearch.Filter, ZSearch.Image, ZSearch.Agent, ZSearch.Wiki, ZSearch.Crawlers;

type
  TCrawlCand = record
    Url: string;
    Anchor: string;
    Hits: Integer;
  end;

type
  TSearchStatus = record
    Running: Boolean;
    Done: Boolean;
    Error: string;
    Phase: string;
    Percent: Integer;
    Log: TStringArray;
    Variants: TStringArray;
    Items: TSearchItemArray;
    RawItems: TSearchItemArray;
    EngineStats: TStringArray;
    Answer: string;
    AnswerErr: string;
    AnswerByAi: Boolean;
    TotalRaw: Integer;
    KeptCount: Integer;
    IntentIdx: Integer;
    ElapsedMs: Int64;
    ImageMode: Boolean;
    ImageAnalysis: string;
    ImageKeywords: string;
    ImageQueries: TStringArray;
    AgentMode: Boolean;
    AgentPlanner: string;
    AgentSummary: string;
    AgentRationale: string;
    AgentSteps: TStringArray;
    ResultTypes: TStringArray;
    ResultTypeSummary: string;
  end;

  TSearchPipeline = class(TThread)
  private
    FCfg: TSearchConfig;
    FQuery: string;
    FImagePath: string;
    FImageSummary: string;
    FImageKeywords: string;
    FExtraQueries: TStringArray;
    FIntentSel: Integer;
    FSite: string;
    FState: TSearchStatus;
    FLock: TCriticalSection;
    FCrawled: TStringList;
    procedure SetPhase(const P: string; Pct: Integer);
    procedure AddLog(const S: string);
    procedure CommitItems(const Items: TSearchItemArray; Raw, Kept: Integer);
    procedure CommitRaw(const Items: TSearchItemArray);
    procedure SetAnswer(const A, Err: string; ByAi: Boolean);
    function DoSearch: Boolean;
    procedure CrawlSite(const Domain, Query: string; var Items: TSearchItemArray;
      var Seen: TStringList);
    procedure EnrichItem(var It: TSearchItem);
    procedure CacheImageThumbs(var Items: TSearchItemArray);
    function CrawlCancelled: Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(const Cfg: TSearchConfig; const Query: string; IntentSel: Integer;
      const Site: string = ''; const ImagePath: string = '';
      const ExtraQueries: TStringArray = nil; const ImageSummary: string = '';
      const ImageKeywords: string = '');
    destructor Destroy; override;
    procedure RequestCancel;
    function Snapshot: TSearchStatus;
  end;

function EngineLabel(const Name: string): string;
function RunSearchSync(const Cfg: TSearchConfig; const Query: string; IntentSel: Integer;
  const Site: string; out State: TSearchStatus; const TimeoutMs: Integer = 240000;
  const ImagePath: string = ''; const ExtraQueries: TStringArray = nil;
  const ImageSummary: string = ''; const ImageKeywords: string = ''): Boolean;
function BuildAnswerContext(const Items: TSearchItemArray; MaxItems, MaxChars: Integer;
  out Used: Integer): string;
function BuildRuleAnswer(const Query: string; IntentIdx: Integer;
  const Items: TSearchItemArray; out Kept: Integer): string;

implementation

function EngineLabel(const Name: string): string;
begin
  if Name = 'bing' then Result := '必应'
  else if Name = 'so360' then Result := '360搜索'
  else if Name = 'quark' then Result := '夸克'
  else if Name = 'baidu' then Result := '百度'
  else if Name = 'duckduckgo' then Result := 'DuckDuckGo'
  else if Name = 'github' then Result := 'GitHub'
  else if Name = 'arxiv' then Result := 'arXiv'
  else if Name = 'hackernews' then Result := 'Hacker News'
  else if Name = 'stackoverflow' then Result := 'Stack Overflow'
  else if Name = 'limetorrents' then Result := 'LimeTorrents'
  else if Name = 'magnet_meta' then Result := '磁力镜像'
  else if Name = 'baidu_image' then Result := '百度图片'
  else if Name = 'bing_image' then Result := '必应图片'
  else if Name = 'baidu_shitu' then Result := '百度识图'
  else if Name = 'wiki' then Result := '本地 Wiki'
  else if Name = 'site' then Result := '指定站点'
  else if CrawlerIndex(Name) >= 0 then Result := CrawlerLabel(Name) + ' 爬虫'
  else Result := Name;
end;

function TSearchPipeline.CrawlCancelled: Boolean;
begin
  Result := Terminated;
end;

type
  TEngineCallThread = class(TThread)
  private
    FEngineName, FQuery, FImagePath: string;
    FCfg: TSearchConfig;
    FLimit: Integer;
    FRes: TSearchItemArray;
    FErr: string;
    FElapsedMs: Int64;
  protected
    procedure Execute; override;
  public
    constructor Create(const AEngine, AQuery: string; const ACfg: TSearchConfig;
      ALimit: Integer; const AImagePath: string);
    property Items: TSearchItemArray read FRes;
    property Err: string read FErr;
    property ElapsedMs: Int64 read FElapsedMs;
  end;

constructor TEngineCallThread.Create(const AEngine, AQuery: string;
  const ACfg: TSearchConfig; ALimit: Integer; const AImagePath: string);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FEngineName := AEngine;
  FQuery := AQuery;
  FCfg := ACfg;
  FLimit := ALimit;
  FImagePath := AImagePath;
  FRes := nil;
  FErr := '';
  FElapsedMs := 0;
end;

procedure TEngineCallThread.Execute;
var
  T0: QWord;
begin
  T0 := GetTickCount64;
  BootLog('engine start ' + FEngineName + ' q=' + FQuery);
  try
    RunEngine(FEngineName, FQuery, FCfg, FLimit, FRes, FErr, FImagePath);
  except
    on E: Exception do
    begin
      FErr := E.Message;
      FRes := nil;
    end;
  end;
  FElapsedMs := Int64(GetTickCount64 - T0);
  BootLog('engine done ' + FEngineName + ' n=' + IntToStr(Length(FRes)) + ' ms=' + IntToStr(FElapsedMs) + ' err=' + Copy(FErr, 1, 80));
end;

constructor TSearchPipeline.Create(const Cfg: TSearchConfig; const Query: string; IntentSel: Integer;
  const Site: string; const ImagePath: string; const ExtraQueries: TStringArray;
  const ImageSummary: string; const ImageKeywords: string);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FCfg := Cfg;
  FQuery := Trim(Query);
  FIntentSel := IntentSel;
  FSite := Trim(Site);
  FImagePath := Trim(ImagePath);
  FExtraQueries := Copy(ExtraQueries);
  FImageSummary := Trim(ImageSummary);
  FImageKeywords := Trim(ImageKeywords);
  FLock := TCriticalSection.Create;
  FCrawled := TStringList.Create;
  FCrawled.Sorted := True;
  FCrawled.Duplicates := dupIgnore;
  FState := Default(TSearchStatus);
  FState.Running := True;
end;

destructor TSearchPipeline.Destroy;
begin
  FCrawled.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TSearchPipeline.RequestCancel;
begin
  Terminate;
end;

procedure TSearchPipeline.SetPhase(const P: string; Pct: Integer);
begin
  BootLog('PHASE ' + IntToStr(Pct) + ' ' + P);
  FLock.Enter;
  try
    FState.Phase := P;
    FState.Percent := EnsureRange(Pct, 0, 100);
  finally
    FLock.Leave;
  end;
end;

procedure TSearchPipeline.AddLog(const S: string);
begin
  BootLog('P: ' + S);
  FLock.Enter;
  try
    SetLength(FState.Log, Length(FState.Log) + 1);
    FState.Log[High(FState.Log)] := S;
  finally
    FLock.Leave;
  end;
end;

procedure TSearchPipeline.CommitItems(const Items: TSearchItemArray; Raw, Kept: Integer);
begin
  FLock.Enter;
  try
    FState.Items := Copy(Items);
    FState.TotalRaw := Raw;
    FState.KeptCount := Kept;
  finally
    FLock.Leave;
  end;
end;

procedure TSearchPipeline.CommitRaw(const Items: TSearchItemArray);
begin
  FLock.Enter;
  try
    FState.RawItems := Copy(Items);
  finally
    FLock.Leave;
  end;
end;

procedure TSearchPipeline.SetAnswer(const A, Err: string; ByAi: Boolean);
begin
  FLock.Enter;
  try
    FState.Answer := A;
    FState.AnswerErr := Err;
    FState.AnswerByAi := ByAi;
  finally
    FLock.Leave;
  end;
end;

function TSearchPipeline.Snapshot: TSearchStatus;
begin
  FLock.Enter;
  try
    Result := FState;
    Result.RawItems := Copy(FState.RawItems);
    Result.Log := Copy(FState.Log);
    Result.EngineStats := Copy(FState.EngineStats);
    Result.Variants := Copy(FState.Variants);
    Result.ImageQueries := Copy(FState.ImageQueries);
    Result.Items := Copy(FState.Items);
    Result.AgentSteps := Copy(FState.AgentSteps);
    Result.ResultTypes := Copy(FState.ResultTypes);
  finally
    FLock.Leave;
  end;
end;

procedure TSearchPipeline.Execute;
begin
  FState.Running := True;
  try
    DoSearch;
  except
    on E: Exception do
    begin
      AddLog('出错：' + E.ClassName + ': ' + E.Message);
      FLock.Enter;
      try
        FState.Error := E.Message;
        FState.Phase := '出错';
      finally
        FLock.Leave;
      end;
    end;
  end;
  FLock.Enter;
  try
    FState.Running := False;
    FState.Done := True;
    if FState.Error = '' then
    begin
      FState.Phase := '完成';
      FState.Percent := 100;
    end;
  finally
    FLock.Leave;
  end;
end;

function ItemKey(const It: TSearchItem): string;
begin
  if (It.Kind = 'magnet') or (Copy(It.Url, 1, 7) = 'magnet:') then
  begin
    if It.InfoHash <> '' then Result := 'magnet:' + It.InfoHash
    else Result := 'magnet:' + It.Url;
  end
  else
    Result := NormalizeUrl(It.Url);
end;

procedure TSearchPipeline.CacheImageThumbs(var Items: TSearchItemArray);
var
  I, N: Integer;
  Resp: THttpResponse;
  Dir, Path, Ext: string;
  FS: TFileStream;
  B: RawByteString;
begin
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'zsearch_thumbs';
  try
    ForceDirectories(Dir);
  except
    Exit;
  end;
  N := 0;
  for I := 0 to High(Items) do
  begin
    if N >= 6 then Break;
    if Terminated then Exit;
    if (Items[I].Kind <> 'image') or (Items[I].ThumbUrl = '') then Continue;
    if Copy(Items[I].ThumbUrl, 1, 4) <> 'http' then Continue;
    try
      Resp := HttpGet(Items[I].ThumbUrl, ['Accept: image/avif,image/webp,image/*,*/*;q=0.8',
        'Referer: https://image.baidu.com/'], 4000, 450000);
      if (not Resp.OK) or (Resp.Status <> 200) or (Length(Resp.Body) < 32) then Continue;
      B := Resp.Body;
      Ext := '.jpg';
      if (Length(B) >= 8) and (Byte(B[1]) = $89) and (Byte(B[2]) = $50) then Ext := '.png'
      else if (Copy(B, 1, 4) = 'RIFF') then Ext := '.webp'
      else if (Copy(B, 1, 3) = 'GIF') then Ext := '.gif';
      if (Ext = '.webp') then Continue; // LCL native preview does not guarantee webp
      Path := Dir + PathDelim + 'thumb_' + IntToHex(GetTickCount64, 12) + '_' + IntToStr(I) + Ext;
      FS := TFileStream.Create(Path, fmCreate);
      try
        FS.WriteBuffer(B[1], Length(B));
      finally
        FS.Free;
      end;
      Items[I].ThumbPath := Path;
      Inc(N);
    except
      { thumbnail caching is best-effort }
    end;
  end;
end;

function TSearchPipeline.DoSearch: Boolean;
var
  T0: QWord;
  Items, Sorted_: TSearchItemArray;
  Seen, StatSeen: TStringList;
  IntentIdx, I, J, K, Limit, RawCount, Kept, RankIdx: Integer;
  Queries, Rewrites, Missing: TStringArray;
  Q, Dom, IntentForAi, AiIntent, AgentHeader, TypeSum: string;
  Res: TSearchItemArray;
  Err, StatLine, Verdict, Reason, Ctx, Ans, AnsErr, ImagePrefixText: string;
  T1: QWord;
  AiChecked, AiKeepCap: Integer;
  Keep: Boolean;
  TmpIt: TSearchItem;
  order: TList;
  Arr, ResOne: TSearchItemArray;
  Workers: array of TEngineCallThread;
  EName: string;
  FailedEngines: TStringList;
  Plan, FollowPlan: TAgentPlan;
  AgentOn, PlanOk: Boolean;
  Steps: TAgentStepArray;
  EffSite: string;
  EffFetch: Integer;
  WikiBase, WikiInfo, WikiErr, WikiStat: string;
  WikiRes: TSearchItemArray;
  WikiCount, WikiT0, WikiElapsed: QWord;
  WikiOk: Boolean;
  CrawlRes: TCrawlerRunResult;
  CrawlSeeds: TSearchItemArray;
  CrawlUsed: array of Boolean;
  CrawlOn: Boolean;
  CrawlPreIdx, CrawlAdd: Integer;
  CrawlNames: TStringArray;

  function EngLabels(const A: TStringArray): string;
  var
    X: Integer;
  begin
    Result := '';
    for X := 0 to High(A) do
    begin
      if Result <> '' then Result := Result + '/';
      Result := Result + EngineLabel(A[X]);
    end;
  end;

  procedure AppendAgentStepLog(const Step: TAgentStep);
  begin
    FLock.Enter;
    try
      SetLength(FState.AgentSteps, Length(FState.AgentSteps) + 1);
      FState.AgentSteps[High(FState.AgentSteps)] := '[' + EngLabels(Step.Engines) + '] ' + Step.Query;
      if Step.Purpose <> '' then
        FState.AgentSteps[High(FState.AgentSteps)] := FState.AgentSteps[High(FState.AgentSteps)] + ' — ' + Step.Purpose;
    finally
      FLock.Leave;
    end;
  end;

  procedure AddUnique(const Src: TSearchItemArray; RrfWeight: Double);
  var
    X: Integer;
    It: TSearchItem;
    Key: string;
    Idx: Integer;
    P: PtrInt;
  begin
    for X := 0 to High(Src) do
    begin
      if Terminated then Exit;
      It := Src[X];
      Key := ItemKey(It);
      if Key = '' then Continue;
      P := Seen.IndexOf(Key);
      if P >= 0 then
      begin
        Idx := PtrInt(Seen.Objects[P]);
        Items[Idx].RrfScore := Items[Idx].RrfScore + RrfWeight / (60.0 + It.Rank);
        { keep richer snippet }
        if Length(It.Snippet) > Length(Items[Idx].Snippet) then
          Items[Idx].Snippet := It.Snippet;
        if (Items[Idx].Magnet = '') and (It.Magnet <> '') then
        begin
          Items[Idx].Magnet := It.Magnet;
          Items[Idx].InfoHash := It.InfoHash;
        end;
      end
      else
      begin
        It.RrfScore := RrfWeight / (60.0 + It.Rank);
        SetLength(Items, Length(Items) + 1);
        Items[High(Items)] := It;
        Seen.AddObject(Key, TObject(PtrInt(High(Items))));
      end;
    end;
  end;

  procedure RunSteps(const ASteps: TAgentStepArray; Weight: Double; IsFirstRound: Boolean);
  var
    SI, EI, WI: Integer;
    StepQ, EName2, Err2, StatLine2: string;
    EList: TStringArray;
    WWorkers: array of TEngineCallThread;
    Res2: TSearchItemArray;
    Dup: Boolean;
  begin
    for SI := 0 to High(ASteps) do
    begin
      if Terminated then Exit;
      StepQ := ASteps[SI].Query;
      if Length(ASteps) > 1 then
        AddLog('检索步骤 ' + IntToStr(SI + 1) + '/' + IntToStr(Length(ASteps)) + '：' + StepQ);
      EList := nil;
      for EI := 0 to High(ASteps[SI].Engines) do
      begin
        EName2 := LowerCase(Trim(ASteps[SI].Engines[EI]));
        if not EngineKnown(EName2) then Continue;
        if (not IsFirstRound) and (FailedEngines.IndexOf(EName2) >= 0) then
        begin
          AddLog('  [' + EngineLabel(EName2) + '] 之前失败，跳过');
          Continue;
        end;
        if FImagePath <> '' then
        begin
          { Image mode keeps web + image sources; skip code/paper/torrent APIs. }
          if (EngineKind(EName2) = 'api') or (EngineKind(EName2) = 'magnet') then Continue;
          if EName2 = 'duckduckgo' then
          begin
            if IsFirstRound then AddLog('  [DuckDuckGo] 图片模式跳过该引擎（国内网络不可达，避免拖慢找图）');
            Continue;
          end;
          if (EName2 = 'baidu_shitu') and (not IsFirstRound) then Continue;
        end;
        Dup := False;
        for WI := 0 to High(EList) do
          if SameText(EList[WI], EName2) then Dup := True;
        if not Dup then
        begin
          SetLength(EList, Length(EList) + 1);
          EList[High(EList)] := EName2;
        end;
      end;
      if Length(EList) = 0 then
      begin
        AddLog('  该步骤没有可用来源，跳过');
        Continue;
      end;
      SetLength(WWorkers, Length(EList));
      for WI := 0 to High(EList) do
        WWorkers[WI] := TEngineCallThread.Create(EList[WI], StepQ, FCfg, Limit, FImagePath);
      for WI := 0 to High(EList) do
        WWorkers[WI].Start;
      for WI := 0 to High(EList) do
        WWorkers[WI].WaitFor;
      for WI := 0 to High(EList) do
      begin
        Res2 := WWorkers[WI].Items;
        Err2 := WWorkers[WI].Err;
        StatLine2 := EngineLabel(EList[WI]) + '：' + IntToStr(Length(Res2)) + ' 条';
        if Err2 <> '' then StatLine2 := StatLine2 + '（' + Copy(Err2, 1, 70) + '）';
        StatLine2 := StatLine2 + ' · ' + IntToStr(WWorkers[WI].ElapsedMs) + 'ms';
        if StatSeen.IndexOf(EList[WI]) < 0 then
        begin
          StatSeen.Add(EList[WI]);
          FLock.Enter;
          try
            SetLength(FState.EngineStats, Length(FState.EngineStats) + 1);
            FState.EngineStats[High(FState.EngineStats)] := StatLine2;
          finally
            FLock.Leave;
          end;
        end;
        AddLog('  [' + EngineLabel(EList[WI]) + '] ' + StatLine2);
        if IsFirstRound and (Length(Res2) = 0) and (Err2 <> '') then
          FailedEngines.Add(EList[WI]);
        AddUnique(Res2, Weight);
        WWorkers[WI].Free;
      end;
      SetLength(WWorkers, 0);
    end;
  end;

begin
  Result := False;
  T0 := GetTickCount64;
  Items := nil;
  ImagePrefixText := '';
  if FImageSummary <> '' then
  begin
    ImagePrefixText := '【AI 识图分析】' + FImageSummary;
    if FImageKeywords <> '' then ImagePrefixText := ImagePrefixText + sLineBreak + '关键词：' + FImageKeywords;
    ImagePrefixText := ImagePrefixText + sLineBreak + sLineBreak;
  end;
  FailedEngines := TStringList.Create;
  FailedEngines.CaseSensitive := False;
  Seen := TStringList.Create;
  Seen.Sorted := False;
  StatSeen := TStringList.Create;
  StatSeen.Sorted := False;
  StatSeen.CaseSensitive := False;
  Plan := Default(TAgentPlan);
  PlanOk := False;
  AgentOn := False;
  EffSite := FSite;
  EffFetch := FCfg.FetchTopN;
  Steps := nil;
  { Use a sorted, case-insensitive list of keys with object index; dup keys handled by IndexOf }
  try
    if FQuery = '' then
    begin
      FState.Error := '搜索词为空';
      Exit;
    end;
    FState.ImageMode := FImagePath <> '';
    FState.ImageAnalysis := FImageSummary;
    FState.ImageKeywords := FImageKeywords;
    if Length(FExtraQueries) > 0 then
    begin
      SetLength(FState.ImageQueries, Length(FExtraQueries));
      for I := 0 to High(FExtraQueries) do FState.ImageQueries[I] := FExtraQueries[I];
    end;
    IntentIdx := EffectiveIntent(FIntentSel, FQuery);
    FState.IntentIdx := IntentIdx;
    AddLog('开始搜索：' + FQuery);
    AddLog('期望类型：' + IntentLabels[IntentIdx] + '（' + IntentKeys[IntentIdx] + '）；计算源：' + ProviderName(FCfg.Provider));

    { 0. Agent planning: decide engines, query variants and wanted result types }
    if FCfg.UseAgent and (FImagePath = '') then
    begin
      SetPhase('Agent 正在规划检索式与搜索来源…', 5);
      AddLog('Agent 模式：由 Agent 自动决定搜索来源、检索式与结果类型');
      try
        PlanOk := PlanAgentSearch(FCfg, FQuery, FSite, FCfg.Engines, Plan, Err);
      except
        on E: Exception do
        begin
          Err := E.Message;
          PlanOk := False;
          Plan := Default(TAgentPlan);
        end;
      end;
      if PlanOk then
      begin
        AgentOn := True;
        if FIntentSel > 0 then IntentIdx := EffectiveIntent(FIntentSel, FQuery)
        else IntentIdx := Plan.IntentIdx;
        FState.IntentIdx := IntentIdx;
        FState.AgentMode := True;
        FState.AgentPlanner := Plan.Planner;
        FState.AgentSummary := BuildAgentSummary(Plan);
        FState.AgentRationale := Plan.Rationale;
        FState.ResultTypes := Copy(Plan.ResultTypes);
        Steps := Copy(Plan.Steps);
        EffSite := FSite;
        if (EffSite = '') and (Plan.Site <> '') then EffSite := Plan.Site;
        if FCfg.FetchTopN <= 0 then EffFetch := 0
        else EffFetch := EnsureRange(Plan.FetchTopN, 0, 10);
        if Plan.Planner = 'ai' then
          AddLog('Agent 规划：AI 模型制定计划（来源池 ' + IntToStr(Length(FCfg.Engines)) + ' 个）')
        else
          AddLog('Agent 规划：规则型规划（AI 未产出可用计划或计算源关闭）');
        if Plan.Rationale <> '' then AddLog('Agent 理由：' + Plan.Rationale);
        AddLog('Agent 决策：' + FState.AgentSummary);
        for I := 0 to High(Steps) do
        begin
          AppendAgentStepLog(Steps[I]);
          AddLog('  · [' + EngLabels(Steps[I].Engines) + '] ' + Steps[I].Query +
            IfThen(Steps[I].Purpose <> '', ' — ' + Steps[I].Purpose, ''));
        end;
        if Length(Plan.FallbackSteps) > 0 then
          AddLog('Agent 预备补充检索 ' + IntToStr(Length(Plan.FallbackSteps)) + ' 条（首轮覆盖不足时启用）');
      end
      else
      begin
        AddLog('Agent 规划失败（' + Err + '），降级为常规多引擎模式');
        PlanOk := False;
        AgentOn := False;
        FState.AgentMode := False;
      end;
    end;

    if not AgentOn then
    begin
      { 1. Manual / image / fallback mode: legacy query rewriting }
      SetPhase('正在改写检索式…', 5);
      Queries := nil;
      SetLength(Queries, 1);
      Queries[0] := FQuery;
      if Length(FExtraQueries) > 0 then
      begin
        AddLog('图片检索式（视觉模型拆解）：');
        for I := 0 to High(FExtraQueries) do
        begin
          if (Trim(FExtraQueries[I]) = '') or (SameText(Trim(FExtraQueries[I]), FQuery)) then Continue;
          if FImagePath <> '' then
          begin
            if Length(Queries) >= 3 then Break;
          end
          else if Length(Queries) > 6 then Break;
          SetLength(Queries, Length(Queries) + 1);
          Queries[High(Queries)] := Trim(FExtraQueries[I]);
          AddLog('  · ' + Trim(FExtraQueries[I]));
        end;
      end;
      if (FImagePath = '') and ChatEnabled(FCfg) and (FCfg.MaxVariants > 0) then
      begin
        try
          if RewriteQuery(FCfg, FQuery, FCfg.MaxVariants, Rewrites, Err) then
          begin
            for I := 0 to High(Rewrites) do
            begin
              SetLength(Queries, Length(Queries) + 1);
              Queries[High(Queries)] := Rewrites[I];
            end;
            AddLog('AI 改写得到 ' + IntToStr(Length(Rewrites)) + ' 条互补检索式：');
            for I := 1 to High(Queries) do
              AddLog('  · ' + Queries[I]);
          end
          else
            AddLog('AI 改写未生效（' + Err + '），使用原始检索式');
        except
          on E: Exception do AddLog('AI 改写异常：' + E.Message + '，使用原始检索式');
        end;
      end
      else if FImagePath <> '' then
        AddLog('图片模式直接使用视觉模型给出的检索式，跳过额外改写');
      FLock.Enter;
      try
        FState.Variants := Copy(Queries);
      finally
        FLock.Leave;
      end;
      Steps := nil;
      for I := 0 to High(Queries) do
      begin
        SetLength(Steps, Length(Steps) + 1);
        Steps[High(Steps)].Query := Queries[I];
        Steps[High(Steps)].Engines := Copy(FCfg.Engines);
        if FImagePath <> '' then Steps[High(Steps)].Purpose := '视觉模型拆解的图片检索式'
        else Steps[High(Steps)].Purpose := '改写检索式';
      end;
      IntentIdx := EffectiveIntent(FIntentSel, FQuery);
      FState.IntentIdx := IntentIdx;
      EffSite := FSite;
      EffFetch := FCfg.FetchTopN;
    end;
    if Terminated then Exit;

    { 2. Deep site crawl: site:domain recall + homepage / sitemap scouting }
    if EffSite <> '' then
    begin
      Dom := EffSite;
      if Pos('://', Dom) > 0 then
        Dom := Copy(Dom, Pos('://', Dom) + 3, MaxInt);
      if Pos('/', Dom) > 0 then Dom := Copy(Dom, 1, Pos('/', Dom) - 1);
      Dom := LowerCase(Dom);
      if Copy(Dom, 1, 4) = 'www.' then Delete(Dom, 1, 4);
      if Dom <> '' then
      begin
        for I := 0 to High(Steps) do
          Steps[I].Query := Steps[I].Query + ' site:' + Dom;
        SetPhase('正在定向侦察站点 ' + Dom + ' …', 12);
        if AgentOn then
          AddLog('Agent/用户指定站点：' + Dom + '，检索式追加 site: 限定，并抓取首页与 sitemap 匹配页面')
        else
          AddLog('指定站点模式：site:' + Dom + '，抓取首页与 sitemap 匹配页面');
        try
          CrawlSite(Dom, FQuery, Items, Seen);
        except
          on E: Exception do AddLog('站点侦察异常：' + E.Message);
        end;
        AddLog('站点侦察新增 ' + IntToStr(Length(Items)) + ' 条候选');
      end;
    end;

    if AgentOn then
    begin
      SetLength(Queries, Length(Steps));
      for I := 0 to High(Steps) do Queries[I] := Steps[I].Query;
      FLock.Enter;
      try
        FState.Variants := Copy(Queries);
      finally
        FLock.Leave;
      end;
    end;

    { 3a. zWiki-LF local knowledge source: auto-probe and recall first.
      Wiki items enter the same RRF / crawl / feedback-filter pipeline as web hits. }
    if FCfg.WikiEnabled and (FImagePath = '') and (not Terminated) then
    begin
      WikiBase := WikiBaseUrl(FCfg);
      if WikiProbe(WikiBase, 1500, WikiInfo) then
      begin
        AddLog('本地知识源在线：' + WikiInfo + '（' + WikiBase + '），优先检索 Wiki 并补充公共引擎');
        WikiCount := 0;
        WikiT0 := GetTickCount64;
        WikiOk := SearchWiki(WikiBase, FQuery, Max(4, FCfg.MaxPerEngine), WikiRes, WikiErr);
        if WikiOk then
        begin
          WikiCount := Length(WikiRes);
          if WikiCount > 0 then AddUnique(WikiRes, 1.45);
        end
        else if WikiErr <> '' then
          AddLog('本地 Wiki 检索：' + WikiErr);
        { Agent-planned first query (often more targeted than the raw user prompt). }
        if (not Terminated) and (Length(Steps) > 0) and (Trim(Steps[0].Query) <> '') and
           (not SameText(Trim(Steps[0].Query), Trim(FQuery))) then
        begin
          if SearchWiki(WikiBase, Steps[0].Query, Max(4, FCfg.MaxPerEngine), WikiRes, WikiErr) then
          begin
            WikiCount := WikiCount + Length(WikiRes);
            if Length(WikiRes) > 0 then AddUnique(WikiRes, 1.25);
          end;
        end;
        WikiElapsed := GetTickCount64 - WikiT0;
        WikiStat := EngineLabel(WIKI_ENGINE) + '：' + IntToStr(WikiCount) + ' 条 · ' +
          IntToStr(WikiElapsed) + 'ms' + IfThen(WikiErr <> '', '（' + Copy(WikiErr, 1, 60) + '）', '');
        if StatSeen.IndexOf(WIKI_ENGINE) < 0 then
        begin
          StatSeen.Add(WIKI_ENGINE);
          FLock.Enter;
          try
            SetLength(FState.EngineStats, Length(FState.EngineStats) + 1);
            FState.EngineStats[High(FState.EngineStats)] := WikiStat;
          finally
            FLock.Leave;
          end;
        end;
        AddLog('  [本地 Wiki] ' + WikiStat);
      end
      else
        AddLog('未检测到本机 zWiki-LF（' + WikiBase + '），按公共搜索引擎检索');
    end;

    { 3. Multi-step, multi-engine recall (dedup + RRF) }
    if AgentOn then SetPhase('Agent 正在调度来源并召回…', 16)
    else SetPhase('正在多引擎召回…', 16);
    Limit := Max(1, FCfg.MaxPerEngine);
    RunSteps(Steps, 1.0, True);
    RawCount := Length(Items);

    { 3b. Agent reflection: use fallback steps when coverage is thin or a wanted shape is missing }
    if AgentOn and PlanOk and (not Terminated) then
    begin
      Missing := MissingRequestedTypes(Items, Plan.ResultTypes);
      if (RawCount < 6) or (Length(Missing) > 0) then
      begin
        AddLog('Agent 复盘：首轮原始结果 ' + IntToStr(RawCount) + ' 条' +
          IfThen(Length(Missing) > 0, '，缺少 ' + RequestedTypesText(Missing), '') + '，准备补充检索');
        FollowPlan := Plan;
        PlanOk := PlanFollowUp(FCfg, FQuery, Plan, Items, FCfg.Engines, FollowPlan, Err);
        if PlanOk and (Length(FollowPlan.Steps) > 0) then
        begin
          AddLog('Agent 补充计划：' + FollowPlan.Rationale);
          for I := 0 to High(FollowPlan.Steps) do
          begin
            AppendAgentStepLog(FollowPlan.Steps[I]);
            AddLog('  · 补充 [' + EngLabels(FollowPlan.Steps[I].Engines) + '] ' + FollowPlan.Steps[I].Query);
            SetLength(Plan.Steps, Length(Plan.Steps) + 1);
            Plan.Steps[High(Plan.Steps)] := FollowPlan.Steps[I];
            SetLength(Queries, Length(Queries) + 1);
            Queries[High(Queries)] := FollowPlan.Steps[I].Query;
          end;
          FLock.Enter;
          try
            FState.Variants := Copy(Queries);
            FState.AgentSummary := BuildAgentSummary(Plan);
            FState.AgentRationale := Plan.Rationale;
          finally
            FLock.Leave;
          end;
          RunSteps(FollowPlan.Steps, 0.82, False);
          RawCount := Length(Items);
        end
        else
          AddLog('Agent 复盘：没有可执行的补充步骤，使用首轮结果');
      end
      else
        AddLog('Agent 复盘：首轮结果 ' + IntToStr(RawCount) + ' 条，期望结果形态已覆盖，无需补充检索');
    end;

    { 3c. Z-series crawler augmentation: the enabled Z crawlers (zCrawl / zScrapling /
      zTrafilatura / zYtDlp / zColly / zKatana) are scheduled by the bridge according to
      the search target (movie → find downloadable links, doc → main text, video → formats,
      image → image urls, info → 1–2 level pages). Their items are merged as normal results. }
    CrawlNames := CrawlerList(FCfg);
    CrawlOn := FCfg.CrawlerEnabled and (Length(CrawlNames) > 0);
    if CrawlOn and (not Terminated) then
    begin
      SetPhase('Z 系爬虫正在按搜索目的抓取（1–2 级）并验证下载…', 42);
      CrawlSeeds := nil;
      SetLength(CrawlUsed, Length(Items));
      for I := 0 to High(Items) do
      begin
        CrawlUsed[I] := False;
        Items[I].Score := ScoreItem(FQuery, IntentIdx, FCfg, Items[I], Reason);
      end;
      for CrawlPreIdx := 1 to 8 do
      begin
        K := -1;
        for J := 0 to High(Items) do
        begin
          if CrawlUsed[J] then Continue;
          if Copy(Trim(Items[J].Url), 1, 4) <> 'http' then Continue;
          if (Items[J].Kind = 'magnet') or (Items[J].Kind = 'image') then Continue;
          if (K < 0) or (Items[J].Score > Items[K].Score) then K := J;
        end;
        if K < 0 then Break;
        CrawlUsed[K] := True;
        SetLength(CrawlSeeds, Length(CrawlSeeds) + 1);
        CrawlSeeds[High(CrawlSeeds)] := Items[K];
      end;
      CrawlRes := Default(TCrawlerRunResult);
      AddLog('Z 系爬虫：已启用 ' + IntToStr(Length(CrawlNames)) + ' 个（' +
        CrawlerLabel(CrawlNames[0]) + IfThen(Length(CrawlNames) > 1,
        ' 等', '') + '）；种子页 ' + IntToStr(Length(CrawlSeeds)) + ' 个，深度 ' +
        IntToStr(FCfg.CrawlerDepth) + '，最大页数 ' + IntToStr(FCfg.CrawlerMaxPages));
      if RunCrawlerBridge(FCfg, FQuery, IntentKeys[EnsureRange(IntentIdx, 0, INTENT_COUNT - 1)],
        EffSite, Plan.ResultTypes, CrawlSeeds, @CrawlCancelled, CrawlRes) then
      begin
        if CrawlRes.PlanText <> '' then AddLog('Z 系爬虫计划：' + CrawlRes.PlanText);
        for I := 0 to High(CrawlRes.Logs) do AddLog('  [爬虫] ' + CrawlRes.Logs[I]);
        for I := 0 to High(CrawlRes.Stats) do
        begin
          FLock.Enter;
          try
            SetLength(FState.EngineStats, Length(FState.EngineStats) + 1);
            FState.EngineStats[High(FState.EngineStats)] := 'Z 系爬虫 · ' + CrawlRes.Stats[I];
          finally
            FLock.Leave;
          end;
        end;
        for I := 0 to High(CrawlRes.Items) do
          CrawlRes.Items[I].Rank := I + 1;
        if Length(CrawlRes.Items) > 0 then AddUnique(CrawlRes.Items, 1.20);
        CrawlAdd := 0;
        for I := 0 to High(Items) do
          if CrawlerIndex(LowerCase(Trim(Items[I].Engine))) >= 0 then Inc(CrawlAdd);
        RawCount := Length(Items);
        AddLog('Z 系爬虫：整合 ' + IntToStr(CrawlAdd) + ' 条结果到搜索流水线（原始召回 ' +
          IntToStr(RawCount) + ' 条）');
        CommitItems(Items, RawCount, 0);
      end
      else
      begin
        for I := 0 to High(CrawlRes.Logs) do AddLog('  [爬虫] ' + CrawlRes.Logs[I]);
        if CrawlRes.Error <> '' then AddLog('Z 系爬虫未产出：' + CrawlRes.Error);
      end;
    end;

    if RawCount = 0 then
    begin
      AddLog('所有引擎均未返回结果');
      FState.Error := '所有引擎均未返回结果，请检查网络或引擎开关';
      CommitItems(Items, 0, 0);
      CommitRaw(Items);
      Exit;
    end;
    AddLog('原始召回 ' + IntToStr(RawCount) + ' 条（已按 URL / infohash 去重）');
    CommitItems(Items, RawCount, 0);

    { 4. Crawl enrichment: pick top FetchTopN candidate pages by pre-score }
    if (EffFetch > 0) and (not Terminated) then
    begin
      SetPhase('正在抓取正文与 BM25 摘录…', 55);
      order := TList.Create;
      try
        for I := 0 to RawCount - 1 do
        begin
          Items[I].Score := ScoreItem(FQuery, IntentIdx, FCfg, Items[I], Reason);
          order.Add(TObject(PtrInt(I)));
        end;
        { insertion-ish sort: simplest selection of top FetchTopN repeatedly }
        I := 0;
        while (I < EffFetch) and (not Terminated) do
        begin
          K := -1;
          for J := 0 to order.Count - 1 do
          begin
            RankIdx := PtrInt(order[J]);
            if RankIdx < 0 then Continue;
            if (Items[RankIdx].Kind = 'magnet') or (Copy(Items[RankIdx].Url, 1, 4) <> 'http') then Continue;
            if (K < 0) or (Items[RankIdx].Score > Items[K].Score) then K := RankIdx;
          end;
          if K < 0 then Break;
          order[order.IndexOf(TObject(PtrInt(K)))] := TObject(PtrInt(-1));
          if Items[K].CrawlNote = '' then
          begin
            try
              EnrichItem(Items[K]);
            except
              on E: Exception do Items[K].CrawlNote := '抓取异常：' + E.Message;
            end;
            if Items[K].CrawlNote <> '' then
              AddLog('  抓取 ' + HostOf(Items[K].Url) + ' → ' + Items[K].CrawlNote);
          end;
          Inc(I);
        end;
      finally
        order.Free;
      end;
      CommitItems(Items, RawCount, 0);
    end;
    if Terminated then Exit;

    { 5. Feedback filter: rules + optional AI re-judgment }
    CommitRaw(Items);
    SetPhase('正在二次过滤（规则 + 反馈 + AI 判定）…', 74);
    ApplyRules(FQuery, IntentIdx, FCfg, Items);
    { Local Wiki hits are the user's own curated knowledge: if a hit was only dropped by
      the keyword-score threshold (not by excluded words / feedback), keep it as a local
      knowledge match so it still reaches the final answer. }
    for I := 0 to High(Items) do
      if (Items[I].Engine = WIKI_ENGINE) and (not Items[I].Matched) and
         (Copy(Items[I].BlockReason, 1, 5) = '得分 ') then
      begin
        Items[I].Matched := True;
        Items[I].BlockReason := '';
        if Items[I].Score < FCfg.Filter.MinScore + 0.05 then
          Items[I].Score := FCfg.Filter.MinScore + 0.05;
        Items[I].CatReason := Items[I].CatReason + '本地 Wiki 命中保留；';
      end;
    { Z-series crawler results that are confirmed download links / magnets / pages with
      verified downloads must stay visible even if keyword scoring is below threshold. }
    for I := 0 to High(Items) do
      if (CrawlerIndex(LowerCase(Trim(Items[I].Engine))) >= 0) and (not Items[I].Matched) and
         (Copy(Items[I].BlockReason, 1, 5) = '得分 ') and
         ((Items[I].Kind = 'magnet') or (Pos('可下载', Items[I].CrawlNote) > 0) or
          (Pos('可下载', Items[I].Snippet) > 0)) then
      begin
        Items[I].Matched := True;
        Items[I].BlockReason := '';
        if Items[I].Score < FCfg.Filter.MinScore + 0.05 then
          Items[I].Score := FCfg.Filter.MinScore + 0.05;
        Items[I].CatReason := Items[I].CatReason + 'Z 系爬虫确认的下载/资源；';
      end;
    { Image-mode results come directly from the vision-derived query / reverse image
      upload; do not let keyword scoring drop them as irrelevant. }
    if FImagePath <> '' then
    begin
      for I := 0 to High(Items) do
      begin
        if Items[I].Kind <> 'image' then Continue;
        if Items[I].Engine = 'baidu_shitu' then
        begin
          if not Items[I].Matched then
          begin
            Items[I].Matched := True;
            Items[I].BlockReason := '';
            Items[I].Score := Max(Items[I].Score, 0.82);
            Items[I].CatReason := Items[I].CatReason + '以图搜图直出；';
          end;
        end
        else if not Items[I].Matched then
        begin
          Items[I].Matched := True;
          Items[I].BlockReason := '';
          Items[I].Score := Max(Items[I].Score, 0.62);
          Items[I].CatReason := Items[I].CatReason + '图片检索直出；';
        end;
      end;
    end;
    Kept := CountMatched(Items);
    AddLog('规则过滤：保留 ' + IntToStr(Kept) + ' / ' + IntToStr(RawCount));
    IntentForAi := IntentLabels[IntentIdx];
    if FState.AgentMode then
      IntentForAi := IntentForAi + '；期望结果类型：' + RequestedTypesText(Plan.ResultTypes) +
        '（文档/文件/URL/列表/纯文本等，保留能提供这些形态的结果）';

    if FCfg.Filter.UseAiFilter and ChatEnabled(FCfg) and (Kept > 0) and (not Terminated) then
    begin
      AiChecked := 0;
      if FImagePath <> '' then AiKeepCap := 4 else AiKeepCap := 8;
      { Judge only thin-context items first? Simply iterate matched items by score desc. }
      order := TList.Create;
      try
        for I := 0 to High(Items) do
          if Items[I].Matched then order.Add(TObject(PtrInt(I)));
        { sort by score desc (simple selection) }
        for I := 0 to order.Count - 2 do
          for J := I + 1 to order.Count - 1 do
            if Items[PtrInt(order[J])].Score > Items[PtrInt(order[I])].Score then
              order.Exchange(I, J);
        for I := 0 to order.Count - 1 do
        begin
          if Terminated then Exit;
          if AiChecked >= AiKeepCap then Break;
          J := PtrInt(order[I]);
          if (FImagePath <> '') and (Items[J].Kind = 'image') then Continue;
          Err := '';
          try
            if not ClassifyItem(FCfg, FQuery, IntentForAi, Items[J].Title,
              Items[J].Snippet + ' ' + Items[J].Excerpt, Keep, Reason, Err) then
            begin
              AddLog('AI 判定中止：' + Err);
              Break;
            end;
          except
            on E: Exception do
            begin
              AddLog('AI 判定异常：' + E.Message);
              Break;
            end;
          end;
          Inc(AiChecked);
          if Keep then
            Items[J].CatReason := Items[J].CatReason + 'AI：保留（' + Reason + '）'
          else
          begin
            Items[J].Matched := False;
            Items[J].BlockReason := 'AI 判定不相关：' + Reason;
          end;
          SetPhase(Format('AI 二次判定 %d / %d …', [AiChecked, Min(AiKeepCap, order.Count)]), 80 + AiChecked * 2);
        end;
      finally
        order.Free;
      end;
      AddLog('AI 二次判定完成：共复核 ' + IntToStr(AiChecked) + ' 条，保留 ' + IntToStr(CountMatched(Items)));
      Kept := CountMatched(Items);
    end
    else if FCfg.Filter.UseAiFilter and not ChatEnabled(FCfg) then
      AddLog('计算源未启用，跳过 AI 二次判定（仅用规则 + 反馈）');

    { Sort: matched first by score desc, then blocked by score desc }
    Arr := nil;
    for K := 0 to 1 do
    begin
      Sorted_ := nil;
      for I := 0 to High(Items) do
      begin
        if (K = 0) <> Items[I].Matched then Continue;
        SetLength(Sorted_, Length(Sorted_) + 1);
        Sorted_[High(Sorted_)] := Items[I];
      end;
      for I := 0 to High(Sorted_) - 1 do
        for J := I + 1 to High(Sorted_) do
          if Sorted_[J].Score > Sorted_[I].Score then
          begin
            TmpIt := Sorted_[I];
            Sorted_[I] := Sorted_[J];
            Sorted_[J] := TmpIt;
          end;
      for I := 0 to High(Sorted_) do
      begin
        SetLength(Arr, Length(Arr) + 1);
        Arr[High(Arr)] := Sorted_[I];
      end;
    end;
    Items := Arr;
    for I := 0 to High(Items) do
      EnsureItemResultType(Items[I]);
    TypeSum := TypeCountsOf(Items, True);
    FLock.Enter;
    try
      FState.ResultTypeSummary := TypeSum;
      if Length(Plan.ResultTypes) > 0 then FState.ResultTypes := Copy(Plan.ResultTypes);
    finally
      FLock.Leave;
    end;
    AddLog('结果形态：' + IfThen(TypeSum <> '', TypeSum, '无保留结果'));
    { Cache a few image thumbnails locally so the detail panel can preview them offline. }
    if (FImagePath <> '') and (not Terminated) then
      CacheImageThumbs(Items);
    CommitItems(Items, RawCount, Kept);
    if Terminated then Exit;

    { 6. Answer: AI with citations, or local rule summary }
    SetPhase('正在生成带引用的答案…', 92);
    AgentHeader := '';
    if FState.AgentSummary <> '' then
      AgentHeader := '【Agent 决策】' + FState.AgentSummary + sLineBreak + sLineBreak;
    if FImageSummary <> '' then
      Q := '这是一次以图搜图 / AI 找图任务。视觉模型对用户图片的分析：' + FImageSummary +
        ' 用户检索式：' + FQuery +
        ' 请结合检索结果，先用 2-3 句复述图片里有什么（主体、场景、图中文字、关键线索），' +
        '再给出找到同款、出处、相似图片或相关资料的具体建议，并保留引用编号。'
    else if FState.AgentMode then
      Q := FQuery + '；Agent 检索计划：' + FState.AgentSummary + '；' + Plan.Rationale
    else
      Q := FQuery;
    AiIntent := IntentLabels[IntentIdx];
    if FState.AgentMode then
      AiIntent := AiIntent + '；期望结果类型：' + RequestedTypesText(Plan.ResultTypes) +
        '；请按这些结果形态组织回答（文档/文件写清名称、类型与链接；清单/链接整理成列表；纯文本给结论与引用）';
    if (FCfg.Provider <> mpOff) and (Kept > 0) then
    begin
      Ctx := BuildAnswerContext(Items, 6, 5600, K);
      AnsErr := '';
      try
        if AnswerQuestion(FCfg, Q, Ctx, AiIntent, Ans, AnsErr) then
        begin
          SetAnswer(AgentHeader + Ans, '', True);
          AddLog('AI 答案已生成（引用 ' + IntToStr(K) + ' 条资料）');
        end
        else
        begin
          SetAnswer(AgentHeader + ImagePrefixText + BuildRuleAnswer(FQuery, IntentIdx, Items, K), AnsErr, False);
          AddLog('AI 答案失败：' + AnsErr + '，已降级为规则摘要');
        end;
      except
        on E: Exception do
        begin
          AnsErr := E.Message;
          SetAnswer(AgentHeader + ImagePrefixText + BuildRuleAnswer(FQuery, IntentIdx, Items, K), AnsErr, False);
          AddLog('AI 答案异常：' + E.Message + '，已降级为规则摘要');
        end;
      end;
    end
    else
    begin
      SetAnswer(AgentHeader + ImagePrefixText + BuildRuleAnswer(FQuery, IntentIdx, Items, K), '', False);
      if Kept = 0 then AddLog('没有通过过滤器的高相关结果，可放宽最低分或清空排除词后重新过滤');
    end;

    FLock.Enter;
    try
      FState.ElapsedMs := GetTickCount64 - T0;
    finally
      FLock.Leave;
    end;
    AddLog(Format('完成：耗时 %.1f 秒，原始 %d 条，保留 %d 条', [(GetTickCount64 - T0) / 1000.0, RawCount, Kept]));
    Result := True;
  finally
    Seen.Free;
    StatSeen.Free;
  end;
end;

procedure TSearchPipeline.EnrichItem(var It: TSearchItem);
var
  Resp: THttpResponse;
  Html, Title, Desc, Text, Ex: string;
  Chunks: TStringArray;
  Scores: TDoubleArray;
  I, Best: Integer;
  T: QWord;
begin
  if FCrawled.IndexOf(NormalizeUrl(It.Url)) >= 0 then
  begin
    It.CrawlNote := It.CrawlNote;
    Exit;
  end;
  FCrawled.Add(NormalizeUrl(It.Url));
  T := GetTickCount64;
  Resp := HttpGet(It.Url, ['Accept-Language: zh-CN,zh;q=0.9,en;q=0.8'], FCfg.FetchTimeoutSec * 1000, 900000);
  if not Resp.OK then
  begin
    It.CrawlNote := '抓取失败：' + Copy(Resp.Err, 1, 60);
    Exit;
  end;
  if Resp.Status <> 200 then
  begin
    It.CrawlNote := 'HTTP ' + IntToStr(Resp.Status);
    Exit;
  end;
  Html := DecodeBodyText(Resp.Body, Resp.ContentType);
  if not ExtractPage(Html, Title, Desc, Text) then
  begin
    It.CrawlNote := '正文过短（' + IntToStr(UTF8Length(Text)) + ' 字）';
    if Length(Text) > 0 then It.Excerpt := Utf8Clip(Text, 400);
    Exit;
  end;
  It.PageTitle := Title;
  Chunks := ChunkText(Text, 700, 80);
  Scores := BM25Scores(FQuery, Chunks);
  if Length(Scores) > 0 then
  begin
    Best := 0;
    for I := 1 to High(Scores) do
      if Scores[I] > Scores[Best] then Best := I;
    Ex := Chunks[Best];
    { include the next chunk if short }
    if (Length(Ex) < 380) and (Best + 1 <= High(Chunks)) then
      Ex := Ex + ' ' + Chunks[Best + 1];
    It.Excerpt := Utf8Clip(Ex, 900);
  end
  else
    It.Excerpt := Utf8Clip(Text, 600);
  It.CrawlNote := Format('正文 %d 字，%d 段，BM25 摘录 %dms', [UTF8Length(Text), Length(Chunks), GetTickCount64 - T]);
end;

procedure TSearchPipeline.CrawlSite(const Domain, Query: string; var Items: TSearchItemArray;
  var Seen: TStringList);
var
  Resp: THttpResponse;
  Home, SitemapUrl, Html: string;
  Links: TStringArray;
  I, J, Added, MaxPages: Integer;
  Terms: TStringArray;
  L, Path, Title, Desc, Text, Ex, Key: string;
  Hits, BestLink: Integer;
  Candidates: array of TCrawlCand;
  R: TRegExpr;
  Loc: string;
  EndPos: Integer;
  It: TSearchItem;
  Chunks: TStringArray;
  Scores: TDoubleArray;
  Best: Integer;

  procedure AddCandidate(const U, A: string);
  var
    X: Integer;
  begin
    if Length(Candidates) >= 120 then Exit;
    if HostOf(U) = '' then Exit;
    for X := 0 to High(Candidates) do
      if Candidates[X].Url = U then Exit;
    SetLength(Candidates, Length(Candidates) + 1);
    Candidates[High(Candidates)].Url := U;
    Candidates[High(Candidates)].Anchor := A;
    Candidates[High(Candidates)].Hits := 0;
  end;

  function ScoreLink(const U, A: string): Integer;
  var
    X: Integer;
    H: string;
  begin
    Result := 0;
    H := LowerCase(UrlDecode(U) + ' ' + A);
    for X := 0 to High(Terms) do
      if PosTextCI(Terms[X], H) > 0 then Inc(Result);
    if PosTextCI('torrent', H) > 0 then Inc(Result);
    if PosTextCI('download', H) > 0 then Inc(Result);
  end;

begin
  Terms := QueryTerms(Query);
  Candidates := nil;
  Home := 'https://' + Domain + '/';
  Resp := HttpGet(Home, ['Accept-Language: zh-CN,zh;q=0.9'], FCfg.TimeoutSec * 1000, 700000);
  if Resp.OK and (Resp.Status = 200) then
  begin
    Html := DecodeBodyText(Resp.Body, Resp.ContentType);
    Links := ExtractLinks(Html, Home);
    for I := 0 to High(Links) do
    begin
      L := Links[I];
      J := Pos('#', L);
      if J > 0 then L := Copy(L, 1, J - 1);
      if Copy(L, 1, 4) <> 'http' then Continue;
      if Pos(Domain, LowerCase(L)) = 0 then Continue;
      if (Pos('.css', LowerCase(L)) > 0) or (Pos('.js', LowerCase(L)) > 0) or
         (Pos('.png', LowerCase(L)) > 0) or (Pos('.jpg', LowerCase(L)) > 0) then Continue;
      if Pos('#', Links[I]) > 0 then
        AddCandidate(L, Copy(Links[I], Pos('#', Links[I]) + 1, MaxInt))
      else
        AddCandidate(L, '');
    end;
  end;
  { sitemap scouting }
  SitemapUrl := 'https://' + Domain + '/sitemap.xml';
  Resp := HttpGet(SitemapUrl, [], FCfg.TimeoutSec * 1000, 400000);
  if Resp.OK and (Resp.Status = 200) then
  begin
    Html := DecodeBodyText(Resp.Body, Resp.ContentType);
    R := TRegExpr.Create('(?is)<loc>\s*(.*?)\s*</loc>');
    try
      try
        if R.Exec(Html) then
          repeat
            Loc := Trim(HtmlUnescape(R.Match[1]));
            if Copy(Loc, 1, 4) <> 'http' then Continue;
            if Pos(Domain, LowerCase(Loc)) = 0 then Continue;
            if Length(Candidates) >= 120 then Break;
            { only keep likely detail pages }
            if (Pos('.xml', LowerCase(Loc)) > 0) then Continue;
            AddCandidate(Loc, '');
          until not R.ExecNext;
      except
      end;
    finally
      R.Free;
    end;
  end;
  { rank candidates by query term hits in url/anchor, then fetch top pages }
  for I := 0 to High(Candidates) do
    Candidates[I].Hits := ScoreLink(Candidates[I].Url, Candidates[I].Anchor);
  for I := 0 to High(Candidates) - 1 do
    for J := I + 1 to High(Candidates) do
      if Candidates[J].Hits > Candidates[I].Hits then
      begin
        L := Candidates[I].Url; Candidates[I].Url := Candidates[J].Url; Candidates[J].Url := L;
        L := Candidates[I].Anchor; Candidates[I].Anchor := Candidates[J].Anchor; Candidates[J].Anchor := L;
        Hits := Candidates[I].Hits; Candidates[I].Hits := Candidates[J].Hits; Candidates[J].Hits := Hits;
      end;
  MaxPages := EnsureRange(FCfg.FetchTopN + 2, 3, 8);
  Added := 0;
  for I := 0 to High(Candidates) do
  begin
    if Terminated then Exit;
    if Added >= MaxPages then Break;
    if (I >= MaxPages) and (Candidates[I].Hits = 0) then Break;
    Key := NormalizeUrl(Candidates[I].Url);
    if Seen.IndexOf(Key) >= 0 then Continue;
    Resp := HttpGet(Candidates[I].Url, ['Accept-Language: zh-CN,zh;q=0.9'], FCfg.FetchTimeoutSec * 1000, 800000);
    if (not Resp.OK) or (Resp.Status <> 200) then Continue;
    Html := DecodeBodyText(Resp.Body, Resp.ContentType);
    if not ExtractPage(Html, Title, Desc, Text) then Continue;
    Chunks := ChunkText(Text, 700, 80);
    Scores := BM25Scores(Query, Chunks);
    Ex := '';
    if Length(Scores) > 0 then
    begin
      Best := 0;
      for J := 1 to High(Scores) do
        if Scores[J] > Scores[Best] then Best := J;
      Ex := Copy(Chunks[Best], 1, 700);
    end;
    if Ex = '' then Ex := Utf8Clip(Text, 500);
    It := Default(TSearchItem);
    if Title = '' then Title := Candidates[I].Anchor;
    if Title = '' then Title := Candidates[I].Url;
    It.Title := Title;
    It.Url := Candidates[I].Url;
    It.Snippet := Ex;
    It.Engine := 'site';
    It.Kind := 'web';
    It.Rank := Added + 1;
    It.RrfScore := 0.5 + 0.03 * Min(Candidates[I].Hits, 5);
    It.Excerpt := Ex;
    It.PageTitle := Title;
    It.CrawlNote := Format('站点深搜已抓取（%d 字，链接匹配 %d 词）', [UTF8Length(Text), Candidates[I].Hits]);
    FCrawled.Add(Key);
    SetLength(Items, Length(Items) + 1);
    Items[High(Items)] := It;
    Seen.AddObject(Key, TObject(PtrInt(High(Items))));
    Inc(Added);
  end;
  if Added = 0 then
  begin
    { at least keep homepage as a candidate }
    if Length(Candidates) = 0 then
    begin
      It := Default(TSearchItem);
      It.Title := Domain + ' 首页';
      It.Url := Home;
      It.Snippet := '站点首页（未发现可匹配的内部链接）';
      It.Engine := 'site';
      It.Kind := 'web';
      It.Rank := 1;
      It.RrfScore := 0.3;
      SetLength(Items, Length(Items) + 1);
      Items[High(Items)] := It;
      Seen.AddObject(NormalizeUrl(Home), TObject(PtrInt(High(Items))));
    end;
  end;
  if EndPos = 0 then ;
end;

function BuildAnswerContext(const Items: TSearchItemArray; MaxItems, MaxChars: Integer;
  out Used: Integer): string;
var
  I, N: Integer;
  Blk, Body: string;
begin
  Result := '';
  Used := 0;
  N := 0;
  for I := 0 to High(Items) do
  begin
    if not Items[I].Matched then Continue;
    if N >= MaxItems then Break;
    Body := Items[I].Excerpt;
    if Body = '' then Body := Items[I].Snippet;
    if Body = '' then Body := Items[I].Title;
    Body := Copy(Body, 1, 1200);
    Inc(N);
    Blk := Format('[%d] [%s] %s'#10'URL: %s'#10'摘录：%s'#10#10,
      [N, ResultTypeLabelForKey(ResultTypeKeyForItem(Items[I])), Items[I].Title, Items[I].Url, Body]);
    if (MaxChars > 0) and (Length(Result) + Length(Blk) > MaxChars * 3) then Break;
    Result := Result + Blk;
  end;
  Used := N;
end;

function BuildRuleAnswer(const Query: string; IntentIdx: Integer;
  const Items: TSearchItemArray; out Kept: Integer): string;
var
  I, N: Integer;
  L: TStringList;
  Snip, TypeLabel, TypeSum: string;
begin
  Kept := CountMatched(Items);
  TypeSum := TypeCountsOf(Items, True);
  L := TStringList.Create;
  try
    L.Add('【规则摘要 · 未使用 AI 计算源】');
    L.Add('需求：' + Query + '　|　意图：' + IntentLabels[IntentIdx] + '　|　保留高相关 ' + IntToStr(Kept) + ' 条');
    if TypeSum <> '' then L.Add('结果形态：' + TypeSum);
    L.Add('');
    N := 0;
    for I := 0 to High(Items) do
    begin
      if not Items[I].Matched then Continue;
      Inc(N);
      if N > 8 then Break;
      Snip := Items[I].Excerpt;
      if Snip = '' then Snip := Items[I].Snippet;
      Snip := WsCollapse(Snip);
      if Length(Snip) > 160 then Snip := Utf8Clip(Snip, 160) + '…';
      if Items[I].ResultTypeLabel <> '' then TypeLabel := Items[I].ResultTypeLabel
      else TypeLabel := ResultTypeLabelForKey(ResultTypeKeyForItem(Items[I]));
      L.Add(Format('-%d. [%s｜%s] %s（得分 %.2f）', [N, TypeLabel, EngineLabel(Items[I].Engine), Items[I].Title, Items[I].Score]));
      L.Add('     ' + Items[I].Url);
      if Snip <> '' then L.Add('     ' + Snip);
      L.Add('');
    end;
    if N = 0 then
      L.Add('没有通过反馈过滤器的结果。可在过滤条放宽最低分 / 清空排除词 / 关闭 AI 判定后点击“重新过滤”。');
    Result := Trim(L.Text);
  finally
    L.Free;
  end;
end;

function RunSearchSync(const Cfg: TSearchConfig; const Query: string; IntentSel: Integer;
  const Site: string; out State: TSearchStatus; const TimeoutMs: Integer;
  const ImagePath: string; const ExtraQueries: TStringArray;
  const ImageSummary: string; const ImageKeywords: string): Boolean;
var
  P: TSearchPipeline;
  T0: QWord;
begin
  Result := False;
  P := TSearchPipeline.Create(Cfg, Query, IntentSel, Site, ImagePath, ExtraQueries,
    ImageSummary, ImageKeywords);
  try
    P.Start;
    T0 := GetTickCount64;
    while (not P.Finished) and (GetTickCount64 - T0 < QWord(TimeoutMs)) do
      Sleep(50);
    if not P.Finished then
    begin
      P.RequestCancel;
      P.WaitFor;
      State := P.Snapshot;
      State.Error := '搜索超时（' + IntToStr(TimeoutMs div 1000) + ' 秒）';
      Exit(False);
    end;
    State := P.Snapshot;
    Result := State.Error = '';
  finally
    P.Free;
  end;
end;

end.