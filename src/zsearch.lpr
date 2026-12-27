program ZSearchStudio;

{ ZSearch Studio - standalone AI deep search desktop tool (Lazarus + FPC / LCL).
  Modes:
    (no args)                 GUI
    --smoke --out=r.json [--shotdir=dir]   demo UI checks + screenshots
    --live "<query>" --shot=f.bmp [--theme=light|dark] [--tab=answer|detail|log]
    --cli --query=<q> --out=r.json [--intent=doc] [--site=dom] [--provider=local|deepseek|off] ...
    --selftest --out=r.txt   }

{$mode objfpc}{$H+}

{$R 'zsearch.res'}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Interfaces, Forms, Controls, Classes, SysUtils, Math, Windows, Graphics,
  ZSearch.Types, ZSearch.Http, ZSearch.Text, ZSearch.Engines, ZSearch.Llm, ZSearch.Filter,
  ZSearch.Agent, ZSearch.Pipeline, ZSearch.Theme, ZSearch.UI, ZSearch.Image, ZSearch.SettingsForm, ZSearch.Main;
{$R *.res}

function ParamValue(const Name, Def: string): string;
var
  I, L: Integer;
  P, Prefix: string;
begin
  Result := Def;
  Prefix := '--' + LowerCase(Name) + '=';
  for I := 1 to ParamCount do
  begin
    P := ParamStr(I);
    L := Length(Prefix);
    if LowerCase(Copy(P, 1, L)) = Prefix then
      Exit(Copy(P, L + 1, MaxInt));
    if (LowerCase(P) = '--' + LowerCase(Name)) and (I < ParamCount) then
      Exit(ParamStr(I + 1));
  end;
end;

function HasParam(const Name: string): Boolean;
var
  I: Integer;
  P, N: string;
begin
  N := '--' + LowerCase(Name);
  for I := 1 to ParamCount do
  begin
    P := LowerCase(ParamStr(I));
    if (P = N) or (Copy(P, 1, Length(N) + 1) = N + '=') then Exit(True);
  end;
  Result := False;
end;

procedure CaptureFormClient(F: TCustomForm; const FileName: string);
begin
  CaptureControlClient(F, FileName);
end;

function RunSelftest(const OutFile: string): Integer;
var
  L: TStringList;
  Cat: TEngineInfoArray;
  Cfg: TSearchConfig;
  Items: TSearchItemArray;
  It: TSearchItem;
  Terms, Toks, Chunks, Links, AnsLines: TStringArray;
  Scores: TDoubleArray;
  S, Reasons, Ans: string;
  I, Best, Kept, FailCount: Integer;
  VUrl: string;
  E1, E2: Double;
  AR: TAnalyzeResult;
  Plan: TAgentPlan;
  PErr, S2: string;
  Pool: TStringArray;

  procedure T(const Name: string; Cond: Boolean);
  begin
    if Cond then L.Add('PASS ' + Name)
    else
    begin
      L.Add('FAIL ' + Name);
      Inc(FailCount);
    end;
  end;

begin
  L := TStringList.Create;
  FailCount := 0;
  try
   try
    L.Add('ZSearch Studio selftest');
    T('html unescape amp/lt/number', (HtmlUnescape('a &amp; b &lt;c&gt; &#20013;')) = 'a & b <c> 中');
    T('strip tags', Pos('你好', StripTagsFrag('<b>你好</b> 世界')) = 1);
    S := UrlEncode('中文 空格 & a=1', True);
    T('url encode/decode roundtrip', UrlDecode(S, True) = '中文 空格 & a=1');
    VUrl := NormalizeUrl('HTTPS://www.Example.com/p/?utm_source=x&b=1#frag');
    T('normalize url drops tracking and fragment', (Pos('example.com/p', VUrl) > 0) and (Pos('utm_source', VUrl) = 0) and (Pos('#', VUrl) = 0));
    Toks := Tokenize('开源 AI 搜索工具 tool');
    T('tokenize returns tokens', Length(Toks) >= 3);
    SetLength(Chunks, 3);
    Chunks[0] := '这是一段关于烹饪和家常菜的普通内容，与主题无关。';
    Chunks[1] := 'ZSearch Studio 是一个开源 AI 搜索工具，支持多引擎召回和反馈过滤。';
    Chunks[2] := '其他无关的体育新闻和天气信息。';
    Scores := BM25Scores('开源 AI 搜索工具 反馈过滤', Chunks);
    Best := 0;
    for I := 1 to High(Scores) do
      if Scores[I] > Scores[Best] then Best := I;
    T('bm25 ranks relevant chunk first', Best = 1);
    S := BestExcerpt(Chunks[1] + Chunks[0], '反馈过滤', 120);
    T('best excerpt is non-empty', S <> '');
    Terms := QueryTerms('开源 AI 搜索工具');
    T('query terms include cjk bigram', (Length(Terms) >= 2) and (Pos('搜索', JoinWords(Terms, '|')) > 0));
    T('intent detect movie', DetectIntent('1080p bluray 中字 磁力') = 4);
    T('intent detect doc', DetectIntent('需要一份 PDF 规范文档') = 2);
    T('intent detect file', DetectIntent('网盘 下载 rar 压缩包') = 3);
    T('intent detect software', DetectIntent('找一份软件安装包 exe 客户端') = 6);
    T('intent detect video', DetectIntent('视频 教程 tutorial 课程') = 5);
    Cat := EngineCatalog;
    T('engine catalog has 14 plugins', Length(Cat) = 14);
    T('engine known lookups', EngineKnown('bing') and EngineKnown('baidu') and EngineKnown('magnet_meta') and (not EngineKnown('nope')));
    T('engine kinds', (EngineKind('github') = 'api') and (EngineKind('limetorrents') = 'magnet') and (EngineKind('bing') = 'web') and (EngineKind('baidu_shitu') = 'image') and (EngineKind('bing_image') = 'image'));
    T('image engine labels known', (EngineLabel('bing_image') <> '') and (EngineLabel('baidu_image') <> '') and (EngineLabel('baidu_shitu') <> ''));
    AR := Default(TAnalyzeResult);
    T('vision analysis parses json', ParseVisionAnalysis('{"summary":"一只白色陶瓷杯","subject":"白色陶瓷杯","scene":"木桌","ocr":"ZSearch","style":"极简","keywords":["白色","陶瓷杯"],"queries":["白色陶瓷杯 同款"]}', AR) and AR.Ok and (AR.Subject = '白色陶瓷杯') and (Length(AR.Queries) = 1) and (Length(AR.Keywords) = 2));
    AR := Default(TAnalyzeResult);
    T('vision analysis prose fallback', ParseVisionAnalysis('画面是一只橙色小猫坐在窗台上，背景是蓝色天空', AR) and AR.Ok and (Length(AR.Keywords) > 0));
    T('vision analysis empty fails', not ParseVisionAnalysis('   ', AR));

    Cfg := DefaultConfig;
    Cfg.Filter.UseFeedback := False;
    SetLength(Items, 2);
    It := Default(TSearchItem);
    It.Title := 'ZSearch Studio 开源 AI 搜索工具 使用手册 PDF';
    It.Url := 'https://example.org/manual.pdf';
    It.Snippet := 'ZSearch Studio 是开源 AI 搜索工具，支持搜索工具与手册 PDF。';
    It.Engine := 'bing';
    It.Kind := 'web';
    Items[0] := It;
    It := Default(TSearchItem);
    It.Title := '广告推广 领取优惠券';
    It.Url := 'https://ads.example.com/x';
    It.Snippet := '点击领取红包';
    It.Engine := 'baidu';
    It.Kind := 'web';
    Items[1] := It;
    ApplyRules('开源 AI 搜索工具 手册 PDF', 2, Cfg, Items);
    T('filter keeps relevant item', Items[0].Matched and (Items[0].Score >= 0.15));
    T('filter blocks excluded ad item', not Items[1].Matched);
    E1 := ScoreItem('开源 AI 搜索工具 手册 PDF', 2, Cfg, Items[0], Reasons);
    E2 := ScoreItem('开播 AI 搜紧工具 手册 PDF', 2, Cfg, Items[1], Reasons);
    T('score relevant > unrelated', E1 > E2);

    SetLength(Items, 1);
    Items[0] := Default(TSearchItem);
    Items[0].Title := '测试条目';
    Items[0].Url := 'https://example.org/a';
    Items[0].Snippet := '摘要';
    Items[0].Matched := True;
    Items[0].Score := 0.8;
    S := BuildRuleAnswer('测试', 1, Items, Kept);
    T('rule answer contains kept item', (Kept = 1) and (Pos('测试条目', S) > 0));
    S := BuildAnswerContext(Items, 6, 5000, Kept);
    T('answer context numbers sources', (Kept = 1) and (Pos('[1] [', S) > 0) and (Pos('测试条目', S) > 0));

    T('config defaults engines 13 (DuckDuckGo optional)', (Length(DefaultConfig.Engines) = 13) and EngineKnown('duckduckgo'));
    T('config vision defaults', (DefaultConfig.VisionBaseUrl <> '') and (DefaultConfig.VisionModel <> ''));
    T('provider parse roundtrip', (ParseProvider(ProviderCode(mpLocal)) = mpLocal) and
      (ParseProvider(ProviderCode(mpDeepSeek)) = mpDeepSeek) and (ParseProvider(ProviderCode(mpOff)) = mpOff));
    T('json escape safe', JsonEscape('a"b') = 'a\"b');
    T('json escape backslash', JsonEscape('a\b') = 'a\\b');
    T('chat url normalization', ChatUrl(DefaultConfig) = 'http://127.0.0.1:1234/v1/chat/completions');
    T('engine labels localized', (EngineLabel('bing') = '必应') and (EngineLabel('site') = '指定站点') and (EngineLabel('baidu_shitu') = '百度识图'));

    { 1.2 Agent planner & result type classification }
    T('result type keys and labels', (RESULT_TYPE_COUNT = 11) and (TypeIndex('document') = 0) and
      (TypeIndex('磁力') = 7) and (ResultTypeLabelForKey('code') = '代码') and
      (ResultTypeLabelForKey('magnet') = '磁力') and (ResultTypeViewHint('magnet') <> ''));
    S2 := RequestedTypesText(RequestedTypesForQuery('帮我找一份 PDF 规范文档'));
    T('requested types detect document', Pos('文档', S2) > 0);
    S2 := RequestedTypesText(RequestedTypesForQuery('找一部电影的 4K 磁力种子'));
    T('requested types detect movie magnet file', (Pos('磁力', S2) > 0) and (Pos('文件', S2) > 0));
    It := Default(TSearchItem);
    It.Title := '使用手册 PDF';
    It.Url := 'https://example.org/manual.pdf';
    It.Engine := 'bing';
    It.Kind := 'web';
    T('classify pdf url as document', ResultTypeKeyForItem(It) = 'document');
    It := Default(TSearchItem);
    It.Title := 'Z-AgentHub';
    It.Url := 'https://github.com/a/b';
    It.Engine := 'github';
    It.Kind := 'api';
    T('classify github as code', ResultTypeKeyForItem(It) = 'code');
    It := Default(TSearchItem);
    It.Url := 'https://example.net/t/1';
    It.Engine := 'limetorrents';
    It.Kind := 'magnet';
    T('classify magnet kind', ResultTypeKeyForItem(It) = 'magnet');
    It := Default(TSearchItem);
    It.Title := '2026 开源 AI 搜索工具清单合集';
    It.Url := 'https://example.org/list';
    It.Snippet := '包含项目列表与推荐';
    It.Engine := 'bing';
    It.Kind := 'web';
    T('classify list page', ResultTypeKeyForItem(It) = 'list');
    It := Default(TSearchItem);
    It.Url := 'https://example.org/demo.mp4';
    It.Engine := 'bing';
    It.Kind := 'web';
    T('classify video extension', ResultTypeKeyForItem(It) = 'video');
    It := Default(TSearchItem);
    It.Url := 'https://example.org/pack.zip';
    It.Engine := 'bing';
    It.Kind := 'web';
    T('classify archive extension as file', ResultTypeKeyForItem(It) = 'file');
    It := Default(TSearchItem);
    It.Title := 'Attention is all you need';
    It.Url := 'https://arxiv.org/abs/1706.03762';
    It.Engine := 'arxiv';
    It.Kind := 'api';
    T('classify arxiv as paper', ResultTypeKeyForItem(It) = 'paper');
    It := Default(TSearchItem);
    It.Url := 'https://example.org/img.jpg';
    It.Engine := 'bing_image';
    It.Kind := 'image';
    T('classify image kind', ResultTypeKeyForItem(It) = 'image');

    Cfg := DefaultConfig;
    Cfg.Provider := mpOff;
    Cfg.UseAgent := True;
    Pool := Copy(Cfg.Engines);
    PErr := '';
    T('agent rule planner builds movie/magnet plan', PlanAgentSearch(Cfg, '找一部电影的 4K 磁力', '', Pool, Plan, PErr) and
      (Plan.Planner = 'rules') and (Length(Plan.Steps) >= 2) and (Length(Plan.FallbackSteps) >= 1) and
      (Pos('磁力', RequestedTypesText(Plan.ResultTypes)) > 0) and (Plan.IntentIdx = 4));
    PErr := '';
    T('agent rule planner selects github for code request', PlanAgentSearch(Cfg, '找开源 AI 搜索工具 GitHub 源码', '', Pool, Plan, PErr) and
      (Plan.Planner = 'rules') and (Plan.IntentIdx = 6) and
      (Pos('github', LowerCase(JoinWords(Plan.Engines, ','))) > 0) and
      (Pos('代码', RequestedTypesText(Plan.ResultTypes)) > 0));
    PErr := '';
    T('agent LLM plan json parses/filters engines/keeps base query', ParseAgentPlanJson(Cfg, '开源 AI 搜索工具 文档', '', Pool,
      '{"intent":"doc","result_types":["document","url"],"rationale":"test","fetch_top_n":5,"site":"github.com",' +
      '"steps":[{"query":"open source ai search tool","engines":["bing","github"],"purpose":"web"},' +
      '{"query":"open source ai search tool pdf","engines":["bing","not_real"],"purpose":"doc"}],' +
      '"fallback_steps":[{"query":"open source ai search tool filetype:pdf","engines":["baidu"],"purpose":"fb"}]}',
      Plan, PErr) and (Plan.Planner = 'ai') and (Plan.IntentIdx = 2) and (Length(Plan.Steps) = 3) and
      (Plan.Steps[0].Query = '开源 AI 搜索工具 文档') and (Length(Plan.Steps[2].Engines) = 1) and
      (Plan.Steps[2].Engines[0] = 'bing') and (Plan.FetchTopN = 5) and (Plan.Site = 'github.com') and
      (Plan.ResultTypes[0] = 'document') and (Length(Plan.FallbackSteps) = 1));
    SetLength(Items, 3);
    Items[0] := Default(TSearchItem);
    Items[0].Title := '手册 PDF';
    Items[0].Url := 'https://example.org/a.pdf';
    Items[0].Matched := True;
    Items[1] := Default(TSearchItem);
    Items[1].Title := '工具清单合集';
    Items[1].Url := 'https://example.org/list';
    Items[1].Matched := True;
    Items[2] := Default(TSearchItem);
    Items[2].Title := '广告';
    Items[2].Url := 'https://example.org/ad';
    Items[2].Matched := False;
    S2 := TypeCountsOf(Items, True);
    T('type counts over matched items', (Pos('文档1', S2) > 0) and (Pos('列表1', S2) > 0));
    T('filter items by type', Length(FilterItemsByType(Items, 'document')) = 1);

    L.Add('');
    if FailCount = 0 then L.Add('RESULT OK')
    else L.Add('RESULT FAIL count=' + IntToStr(FailCount));
    if OutFile <> '' then
      L.SaveToFile(OutFile);
    if FailCount = 0 then Result := 0 else Result := 1;
   except
    on E: Exception do
    begin
      L.Add('EXCEPTION ' + E.ClassName + ': ' + E.Message);
      if OutFile <> '' then L.SaveToFile(OutFile);
      Result := 9;
    end;
   end;
  finally
    L.Free;
  end;
  if AnsLines = nil then ;
  if Links = nil then ;
  if Ans = '' then ;
end;

function RunCli(const OutFile: string): Integer;
var
  Cfg: TSearchConfig;
  Query, Site, S, Opt: string;
  IntentSel, I, Kept: Integer;
  St: TSearchStatus;
  Ok: Boolean;
  L: TStringList;
  It: TSearchItem;
  Engines: TStringArray;
begin
  Cfg := LoadConfig;
  Query := Trim(ParamValue('query', ''));
  Site := Trim(ParamValue('site', ''));
  S := ParamValue('provider', '');
  if S <> '' then Cfg.Provider := ParseProvider(S);
  if HasParam('no-ai-filter') then Cfg.Filter.UseAiFilter := False;
  if HasParam('no-feedback') then Cfg.Filter.UseFeedback := False;
  if HasParam('no-ai') then
  begin
    Cfg.Filter.UseAiFilter := False;
    Cfg.Provider := mpOff;
  end;
  if HasParam('manual') then Cfg.UseAgent := False;
  if HasParam('agent') then Cfg.UseAgent := True;
  { Z-series crawler switches }
  if HasParam('no-crawler') then Cfg.CrawlerEnabled := False;
  if HasParam('crawler') then Cfg.CrawlerEnabled := True;
  S := ParamValue('crawlers', '');
  if S <> '' then Cfg.Crawlers := SplitComma(S);
  Opt := ParamValue('crawler-depth', '');
  if Opt <> '' then Cfg.CrawlerDepth := EnsureRange(StrToIntDef(Opt, Cfg.CrawlerDepth), 1, 2);
  Opt := ParamValue('crawler-pages', '');
  if Opt <> '' then Cfg.CrawlerMaxPages := EnsureRange(StrToIntDef(Opt, Cfg.CrawlerMaxPages), 2, 30);
  Opt := ParamValue('crawler-timeout', '');
  if Opt <> '' then Cfg.CrawlerTimeoutSec := EnsureRange(StrToIntDef(Opt, Cfg.CrawlerTimeoutSec), 5, 90);
  if HasParam('no-download-probe') then Cfg.CrawlerDownloadProbe := False;
  if HasParam('download-probe') then Cfg.CrawlerDownloadProbe := True;
  S := ParamValue('crawler-root', '');
  if S <> '' then Cfg.CrawlerRoot := S;
  S := ParamValue('crawler-python', '');
  if S <> '' then Cfg.CrawlerPython := S;
  { Z-series knowledge-source switches: zWiki-LF + Z-AgentHub RAG }
  if HasParam('no-wiki') then Cfg.WikiEnabled := False;
  if HasParam('wiki') then Cfg.WikiEnabled := True;
  S := ParamValue('wiki-url', '');
  if S <> '' then Cfg.WikiUrl := S;
  if HasParam('no-rag') then Cfg.RagEnabled := False;
  if HasParam('rag') then Cfg.RagEnabled := True;
  S := ParamValue('rag-url', '');
  if S <> '' then Cfg.RagUrl := S;
  S := ParamValue('rag-token', '');
  if S <> '' then Cfg.RagToken := S;
  Opt := ParamValue('rag-topk', '');
  if Opt <> '' then Cfg.RagTopK := EnsureRange(StrToIntDef(Opt, Cfg.RagTopK), 1, 20);
  S := ParamValue('engines', '');
  if S <> '' then Cfg.Engines := SplitComma(S);
  S := ParamValue('include', '');
  if S <> '' then Cfg.Filter.IncludeWords := SplitWords(S);
  S := ParamValue('exclude', '');
  if S <> '' then Cfg.Filter.ExcludeWords := SplitWords(S);
  Opt := ParamValue('min-score', '');
  if Opt <> '' then Cfg.Filter.MinScore := StrToFloatDef(Opt, Cfg.Filter.MinScore);
  Opt := ParamValue('fetch-topn', '');
  if Opt <> '' then Cfg.FetchTopN := EnsureRange(StrToIntDef(Opt, Cfg.FetchTopN), 0, 10);
  Opt := ParamValue('max-per-engine', '');
  if Opt <> '' then Cfg.MaxPerEngine := EnsureRange(StrToIntDef(Opt, Cfg.MaxPerEngine), 1, 30);
  Opt := ParamValue('variants', '');
  if Opt <> '' then Cfg.MaxVariants := EnsureRange(StrToIntDef(Opt, Cfg.MaxVariants), 1, 5);
  Opt := ParamValue('timeout', '');
  if Opt <> '' then Cfg.TimeoutSec := EnsureRange(StrToIntDef(Opt, Cfg.TimeoutSec), 3, 120);
  IntentSel := IntentIndex(ParamValue('intent', 'auto'));

  St := Default(TSearchStatus);
  Ok := RunSearchSync(Cfg, Query, IntentSel, Site, St, 300000);

  L := TStringList.Create;
  try
    L.Add('{');
    L.Add('  "ok": ' + BoolToStr(Ok, 'true', 'false') + ',');
    L.Add('  "error": "' + JsonEscape(St.Error) + '",');
    L.Add('  "query": "' + JsonEscape(Query) + '",');
    L.Add('  "intent": "' + IntentKeys[EnsureRange(St.IntentIdx, 0, INTENT_COUNT - 1)] + '",');
    L.Add('  "elapsed_ms": ' + IntToStr(St.ElapsedMs) + ',');
    L.Add('  "raw": ' + IntToStr(St.TotalRaw) + ',');
    L.Add('  "kept": ' + IntToStr(St.KeptCount) + ',');
    L.Add('  "answer_by_ai": ' + BoolToStr(St.AnswerByAi, 'true', 'false') + ',');
    L.Add('  "answer_error": "' + JsonEscape(St.AnswerErr) + '",');
    L.Add('  "agent_mode": ' + BoolToStr(St.AgentMode, 'true', 'false') + ',');
    L.Add('  "agent_planner": "' + JsonEscape(St.AgentPlanner) + '",');
    L.Add('  "agent_summary": "' + JsonEscape(St.AgentSummary) + '",');
    L.Add('  "agent_rationale": "' + JsonEscape(St.AgentRationale) + '",');
    L.Add('  "agent_steps": ' + JsonStrArray(St.AgentSteps) + ',');
    L.Add('  "crawler_enabled": ' + BoolToStr(Cfg.CrawlerEnabled, 'true', 'false') + ',');
    L.Add('  "crawlers_cfg": ' + JsonStrArray(Cfg.Crawlers) + ',');
    L.Add('  "crawler_depth": ' + IntToStr(Cfg.CrawlerDepth) + ',');
    L.Add('  "crawler_max_pages": ' + IntToStr(Cfg.CrawlerMaxPages) + ',');
    L.Add('  "crawler_timeout_sec": ' + IntToStr(Cfg.CrawlerTimeoutSec) + ',');
    L.Add('  "crawler_download_probe": ' + BoolToStr(Cfg.CrawlerDownloadProbe, 'true', 'false') + ',');
    L.Add('  "wiki_enabled": ' + BoolToStr(Cfg.WikiEnabled, 'true', 'false') + ',');
    L.Add('  "wiki_url": "' + JsonEscape(Cfg.WikiUrl) + '",');
    L.Add('  "rag_enabled": ' + BoolToStr(Cfg.RagEnabled, 'true', 'false') + ',');
    L.Add('  "rag_url": "' + JsonEscape(Cfg.RagUrl) + '",');
    L.Add('  "rag_top_k": ' + IntToStr(Cfg.RagTopK) + ',');
    L.Add('  "result_types": ' + JsonStrArray(St.ResultTypes) + ',');
    L.Add('  "result_type_summary": "' + JsonEscape(St.ResultTypeSummary) + '",');
    L.Add('  "variants": ' + JsonStrArray(St.Variants) + ',');
    L.Add('  "engines": [');
    for I := 0 to High(St.EngineStats) do
      L.Add('    "' + JsonEscape(St.EngineStats[I]) + '"' + BoolToStr(I < High(St.EngineStats), ',', ''));
    L.Add('  ],');
    { answer may contain newlines, quotes and backslashes: use the safe JSON escaper }
    L.Add('  "answer": "' + JsonEscape(St.Answer) + '",');
    L.Add('  "log": [');
    for I := 0 to High(St.Log) do
      L.Add('    "' + JsonEscape(St.Log[I]) + '"' + BoolToStr(I < High(St.Log), ',', ''));
    L.Add('  ],');
    L.Add('  "items": [');
    Kept := 0;
    for I := 0 to High(St.Items) do
    begin
      It := St.Items[I];
      if It.Matched then Inc(Kept);
      L.Add('    {');
      L.Add('      "rank": ' + IntToStr(I + 1) + ',');
      L.Add('      "matched": ' + BoolToStr(It.Matched, 'true', 'false') + ',');
      L.Add('      "score": ' + FormatFloat('0.000', It.Score) + ',');
      L.Add('      "rrf": ' + FormatFloat('0.00000', It.RrfScore) + ',');
      L.Add('      "title": "' + JsonEscape(It.Title) + '",');
      L.Add('      "url": "' + JsonEscape(It.Url) + '",');
      L.Add('      "engine": "' + JsonEscape(It.Engine) + '",');
      L.Add('      "kind": "' + JsonEscape(It.Kind) + '",');
      L.Add('      "cat": "' + JsonEscape(It.Cat) + '",');
      L.Add('      "cat_reason": "' + JsonEscape(It.CatReason) + '",');
      L.Add('      "block_reason": "' + JsonEscape(It.BlockReason) + '",');
      L.Add('      "magnet": "' + JsonEscape(It.Magnet) + '",');
      L.Add('      "infohash": "' + JsonEscape(It.InfoHash) + '",');
      L.Add('      "size": "' + JsonEscape(It.Size) + '",');
      L.Add('      "snippet": "' + JsonEscape(It.Snippet) + '",');
      L.Add('      "excerpt": "' + JsonEscape(It.Excerpt) + '",');
      L.Add('      "crawl_note": "' + JsonEscape(It.CrawlNote) + '",');
      L.Add('      "page_title": "' + JsonEscape(It.PageTitle) + '",');
      L.Add('      "result_type": "' + JsonEscape(It.ResultType) + '",');
      L.Add('      "result_type_label": "' + JsonEscape(It.ResultTypeLabel) + '",');
      L.Add('      "view_hint": "' + JsonEscape(It.ViewHint) + '"');
      L.Add('    }' + BoolToStr(I < High(St.Items), ',', ''));
    end;
    L.Add('  ]');
    L.Add('}');
    if OutFile <> '' then L.SaveToFile(OutFile);
  finally
    L.Free;
  end;
  if Ok then Result := 0 else Result := 2;
  if Engines = nil then ;
end;

function RunSmoke(const OutFile, ShotDir: string): Integer;
var
  Checks: TStringArray;
  AllOk: Boolean;
  L: TStringList;
  I: Integer;
  Dlg: TSettingsForm;
  Cfg: TSearchConfig;
begin
  if MainForm = nil then
    MainForm := TSearchMainForm.Create(Application);
  MainForm.Show;
  Application.ProcessMessages;
  MainForm.RunSmokeChecks(Checks, AllOk);
  { restore the clean demo state for screenshots (smoke checks leave filters toggled) }
  MainForm.LoadDemoData;
  L := TStringList.Create;
  try
    L.Add('{');
    L.Add('  "ok": ' + BoolToStr(AllOk, 'true', 'false') + ',');
    L.Add('  "checks": [');
    for I := 0 to High(Checks) do
      L.Add('    "' + JsonEscape(Checks[I]) + '"' + BoolToStr(I < High(Checks), ',', ''));
    L.Add('  ],');
    L.Add('  "screenshots": [');
    if ShotDir <> '' then
    begin
      ForceDirectories(ShotDir);
      MainForm.SetTheme('light');
      MainForm.MainPages.ActivePage := MainForm.TabAnswer;
      MainForm.CaptureTo(IncludeTrailingPathDelimiter(ShotDir) + 'smoke_main_light.bmp');
      MainForm.SetTheme('dark');
      MainForm.MainPages.ActivePage := MainForm.TabAnswer;
      MainForm.CaptureTo(IncludeTrailingPathDelimiter(ShotDir) + 'smoke_main_dark.bmp');
      MainForm.SetTheme('light');
      MainForm.MainPages.ActivePage := MainForm.TabDetail;
      MainForm.CaptureTo(IncludeTrailingPathDelimiter(ShotDir) + 'smoke_detail.bmp');
      MainForm.MainPages.ActivePage := MainForm.TabLog;
      MainForm.CaptureTo(IncludeTrailingPathDelimiter(ShotDir) + 'smoke_log.bmp');
      MainForm.MainPages.ActivePage := MainForm.TabAnswer;
      Dlg := TSettingsForm.Create(MainForm);
      try
        Cfg := LoadConfig;
        Dlg.Cfg := Cfg;
        Dlg.LoadFromCfg;
        Dlg.Show;
        Application.ProcessMessages;
        Sleep(250);
        Application.ProcessMessages;
        BootLog(Format('settings rect: client=%dx%d h=%d footer.top=%d footer.h=%d save.top=%d test.top=%d',
          [Dlg.ClientWidth, Dlg.ClientHeight, Dlg.Height, Dlg.FooterPanel.Top,
           Dlg.FooterPanel.Height, Dlg.BtnSave.Top, Dlg.BtnTestProvider.Top]));
        CaptureFormClient(Dlg, IncludeTrailingPathDelimiter(ShotDir) + 'smoke_settings.bmp');
        Dlg.Close;
      finally
        Dlg.Free;
      end;
      L.Add('    "smoke_main_light.bmp",');
      L.Add('    "smoke_main_dark.bmp",');
      L.Add('    "smoke_detail.bmp",');
      L.Add('    "smoke_log.bmp",');
      L.Add('    "smoke_settings.bmp"');
    end;
    L.Add('  ]');
    L.Add('}');
    if OutFile <> '' then L.SaveToFile(OutFile);
  finally
    L.Free;
  end;
  MainForm.Close;
  if AllOk then Result := 0 else Result := 1;
end;

var
  OutFile, ShotDir, LiveQuery, LiveShot, LiveTheme, LiveTab, BootLogFile, AutoImage: string;
  Code: Integer;

procedure LogBoot(const S: string);
begin
  BootLog(S);
end;

begin
  OutFile := ParamValue('out', '');
  ShotDir := ParamValue('shotdir', '');
  LiveQuery := ParamValue('live', '');
  LiveShot := ParamValue('shot', '');
  LiveTheme := ParamValue('theme', 'light');
  LiveTab := ParamValue('tab', 'answer');
  AutoImage := ParamValue('auto-image', '');
  BootLogFile := ParamValue('bootlog', '');
  GBootLogPath := BootLogFile;
  LogBoot('params parsed');

  if HasParam('selftest') then
  begin
    Code := RunSelftest(OutFile);
    System.ExitCode := Code;
    Halt(Code);
  end;
  if HasParam('cli') then
  begin
    Code := RunCli(OutFile);
    System.ExitCode := Code;
    Halt(Code);
  end;

  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'ZSearch Studio';

  if HasParam('smoke') then
  begin
    LogBoot('smoke: before CreateForm');
    try
      MainForm := TSearchMainForm.Create(Application);
      LogBoot('smoke: CreateForm done');
      Code := RunSmoke(OutFile, ShotDir);
      LogBoot('smoke: RunSmoke done code=' + IntToStr(Code));
    except
      on E: Exception do
      begin
        LogBoot('smoke EXC ' + E.ClassName + ': ' + E.Message);
        Code := 9;
      end;
    end;
    System.ExitCode := Code;
    Halt(Code);
  end;

  Application.CreateForm(TSearchMainForm, MainForm);
  MainForm.OnShow := @MainForm.FormShow;
  MainForm.OnCloseQuery := @MainForm.FormCloseQuery;
  if LiveQuery <> '' then
    MainForm.StartAutoRun(LiveQuery, LiveShot, LiveTheme, LiveTab)
  else if AutoImage <> '' then
    MainForm.StartAutoImageRun(AutoImage, LiveShot, LiveTheme, LiveTab);
  LogBoot('entering Application.Run');
  try
    Application.Run;
  except
    on E: Exception do
    begin
      LogBoot('run EXC ' + E.ClassName + ': ' + E.Message);
      Code := 9;
    end;
  end;
  Code := MainForm.AutoExitCode;
  LogBoot('app.run returned code=' + IntToStr(Code));
  if (LiveQuery <> '') or (AutoImage <> '') then Halt(Code);
end.