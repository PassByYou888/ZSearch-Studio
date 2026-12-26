unit ZSearch.Agent;

{ 1.2 Agent search layer.
  The user only types a need; this unit decides:
    - which result shapes the user wants (document / file / text / url / list / image / ...)
    - which search plugins to call and with which query variants
    - which fallback steps to run when the first round misses a wanted shape
  It works with a local/DeepSeek LLM when available and degrades to a
  deterministic rule planner. Result classification is also shared here so
  the UI can show type badges, filters and view hints. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Math, StrUtils, fpjson, jsonparser,
  ZSearch.Types, ZSearch.Text, ZSearch.Engines, ZSearch.Llm, ZSearch.Filter;

type
  TAgentStep = record
    Query: string;
    Engines: TStringArray;
    Purpose: string;
  end;
  TAgentStepArray = array of TAgentStep;

  TAgentPlan = record
    Ok: Boolean;
    Planner: string;            // ai / rules
    IntentIdx: Integer;
    ResultTypes: TStringArray;  // canonical result type keys
    Engines: TStringArray;      // unique engines selected across all steps
    Steps: TAgentStepArray;     // primary round
    FallbackSteps: TAgentStepArray;
    FetchTopN: Integer;
    Site: string;
    Rationale: string;
    RawReply: string;
  end;

const
  RESULT_TYPE_COUNT = 11;
  ResultTypeKeys: array[0..RESULT_TYPE_COUNT - 1] of string =
    ('document', 'file', 'text', 'url', 'list', 'image', 'video', 'magnet', 'code', 'paper', 'web');
  ResultTypeLabels: array[0..RESULT_TYPE_COUNT - 1] of string =
    ('文档', '文件', '纯文本', 'URL', '列表', '图片', '视频', '磁力', '代码', '论文', '网页');
  AGENT_SYSTEM_PROMPT =
    '你是 ZSearch Studio 的搜索规划 Agent。用户只输入一句需求，你负责自动决定检索式、搜索来源、抓取页数与期望结果类型。' +
    '不要向用户提问，直接给出可执行计划。要求：' +
    '1. 只能从"可用来源"里选择来源名；特别用途优先：代码/软件用 github（编程问答加 stackoverflow），' +
    '论文/学术用 arxiv，电影/磁力/文件下载用 limetorrents 与 magnet_meta，找图片/壁纸/照片用 bing_image 与 baidu_image；' +
    'baidu_shitu 是上传图片识图，纯文字搜索不要选它。一般信息优先必应、百度、360、夸克等网页来源，通常选 2-4 个，不要全部勾选。' +
    '2. steps 为 1-3 条主检索步骤：每条含 query（不超过 40 个字，保留核心词，可同义改写、中英互译或补限定词）、' +
    'engines（1-5 个来源名）、purpose（一句说明）。第一步应尽量保留用户原需求核心词。' +
    '3. fallback_steps 为 0-2 条补充检索步骤：当首轮结果不足或缺少期望结果类型时再启用；格式同 steps。' +
    '4. result_types 从 document,file,text,url,list,image,video,magnet,code,paper,web 中选择 1-4 个用户真正想要的形态。' +
    '5. intent 从 info,doc,file,movie,video,software,other 中选择。' +
    '6. fetch_top_n 为 2-8 的整数；site 为空字符串或用户指定的域名。' +
    '7. 只输出一个 JSON 对象，不要 markdown、不要解释、不要换行注释：' +
    '{"intent":"doc","result_types":["document","url","text"],"rationale":"一句话说明调度逻辑",' +
    '"fetch_top_n":5,"site":"","steps":[{"query":"...","engines":["bing","baidu"],"purpose":"..."}],' +
    '"fallback_steps":[{"query":"...","engines":["bing","arxiv"],"purpose":"..."}]}';

function PlanAgentSearch(const Cfg: TSearchConfig; const Query, Site: string;
  const Pool: TStringArray; out Plan: TAgentPlan; out Err: string): Boolean;
function PlanFollowUp(const Cfg: TSearchConfig; const Query: string; const Round1: TAgentPlan;
  const Existing: TSearchItemArray; const Pool: TStringArray;
  out Plan: TAgentPlan; out Err: string): Boolean;
function ParseAgentPlanJson(const Cfg: TSearchConfig; const Query, Site: string;
  const Pool: TStringArray; const Reply: string; out Plan: TAgentPlan; out Err: string): Boolean;
function BuildAgentSummary(const Plan: TAgentPlan): string;
function RequestedTypesForQuery(const Query: string): TStringArray;
function RequestedTypesText(const Types: TStringArray): string;
function TypeIndex(const KeyOrLabel: string): Integer;
function IsKnownResultType(const Key: string): Boolean;
function ResultTypeLabelForKey(const Key: string): string;
function ResultTypeViewHint(const Key: string): string;
function ResultTypeKeyForItem(const It: TSearchItem): string;
function EnsureItemResultType(var It: TSearchItem): string;
function TypeCountsOf(const Items: TSearchItemArray; MatchedOnly: Boolean): string;
function FilterItemsByType(const Items: TSearchItemArray; const TypeKey: string): TSearchItemArray;
function TypeSatisfiedBy(const ItemType, Requested: string): Boolean;
function MissingRequestedTypes(const Items: TSearchItemArray; const Requested: TStringArray): TStringArray;
function AgentEngineLabel(const Name: string): string;

implementation

function StrInArray(const A: TStringArray; const S: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(A) do
    if SameText(A[I], S) then Exit(True);
  Result := False;
end;

procedure AddUniqueStr(var A: TStringArray; const S: string);
var
  I: Integer;
begin
  if Trim(S) = '' then Exit;
  for I := 0 to High(A) do
    if SameText(A[I], S) then Exit;
  SetLength(A, Length(A) + 1);
  A[High(A)] := S;
end;

function HasAnyWord(const S: string; const Words: array of string): Boolean;
var
  L: string;
  I: Integer;
begin
  L := LowerCase(S);
  for I := Low(Words) to High(Words) do
    if (Words[I] <> '') and (Pos(LowerCase(Words[I]), L) > 0) then Exit(True);
  Result := False;
end;

function SanitizeSite(const S: string): string;
var
  T: string;
  P: Integer;
begin
  T := Trim(S);
  if T = '' then Exit('');
  if Pos('://', T) > 0 then
  begin
    P := Pos('://', T);
    Delete(T, 1, P + 2);
  end;
  P := Pos('/', T);
  if P > 0 then T := Copy(T, 1, P - 1);
  T := Trim(T);
  if (Length(T) < 3) or (Length(T) > 80) or (Pos(' ', T) > 0) or (Pos('.', T) = 0) then Exit('');
  Result := LowerCase(T);
end;

function AgentEngineLabel(const Name: string): string;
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
  else Result := Name;
end;

function TypeIndex(const KeyOrLabel: string): Integer;
var
  S, Raw: string;
  I: Integer;
begin
  Raw := Trim(KeyOrLabel);
  S := LowerCase(Raw);
  if S = '' then Exit(-1);
  for I := 0 to RESULT_TYPE_COUNT - 1 do
    if (S = ResultTypeKeys[I]) or (Raw = ResultTypeLabels[I]) then Exit(I);
  if (S = 'doc') or (S = 'docs') or (S = 'documentation') or (S = '文档') then Exit(0);
  if (S = 'download') or (S = '下载') or (S = '文件') then Exit(1);
  if (S = 'plaintext') or (S = '纯文本') or (S = '字符') then Exit(2);
  if (S = 'link') or (S = 'links') or (S = '链接') or (S = '网址') then Exit(3);
  if (S = 'checklist') or (S = '清单') or (S = '列表') then Exit(4);
  if (S = 'photo') or (S = '图片') then Exit(5);
  if (S = 'movie') or (S = '视频') then Exit(6);
  if (S = 'torrent') or (S = '磁力') then Exit(7);
  if (S = 'source') or (S = 'repo') or (S = '代码') then Exit(8);
  if (S = 'arxiv') or (S = '论文') then Exit(9);
  if (S = 'article') or (S = '网页') or (S = '文章') then Exit(10);
  Result := -1;
end;

function IsKnownResultType(const Key: string): Boolean;
begin
  Result := TypeIndex(Key) >= 0;
end;

function ResultTypeLabelForKey(const Key: string): string;
var
  I: Integer;
begin
  I := TypeIndex(Key);
  if I >= 0 then Result := ResultTypeLabels[I]
  else Result := '网页';
end;

function ResultTypeViewHint(const Key: string): string;
begin
  if Key = 'document' then Result := '可直接打开原文链接查看（PDF/文档）'
  else if Key = 'file' then Result := '可直接打开下载页，或复制链接到下载工具'
  else if Key = 'text' then Result := '可在详情页阅读正文摘录，或点「复制正文」'
  else if Key = 'url' then Result := '点「打开链接」访问，或复制链接'
  else if Key = 'list' then Result := '列表/清单型结果，可复制正文摘录整理使用'
  else if Key = 'image' then Result := '可在详情页预览缩略图，或复制图片直链'
  else if Key = 'video' then Result := '点「打开链接」播放或查看播放页'
  else if Key = 'magnet' then Result := '点「复制磁力」使用 magnet 链接'
  else if Key = 'code' then Result := '代码/仓库结果，点「打开链接」查看源码或文档'
  else if Key = 'paper' then Result := '论文结果，点「打开链接」查看摘要或 PDF'
  else Result := '点「打开链接」查看完整页面，正文摘录见详情';
end;

procedure AddType(var A: TStringArray; const Key: string);
begin
  if TypeIndex(Key) < 0 then Exit;
  AddUniqueStr(A, ResultTypeKeys[TypeIndex(Key)]);
end;

function RequestedTypesForQuery(const Query: string): TStringArray;
var
  Res: TStringArray;
begin
  Res := nil;
  if HasAnyWord(Query, ['pdf', 'doc', 'docx', 'ppt', 'pptx', 'xls', 'xlsx', '文档', '手册', '说明书',
    '教程', '规范', '指南', '报告', '白皮书', '资料', '说明书']) then AddType(Res, 'document');
  if HasAnyWord(Query, ['文件', '下载', '网盘', '压缩包', 'rar', 'zip', '7z', 'exe', '安装包', 'iso',
    '种子', '磁力', 'torrent', 'magnet', '资源', '电影', '4k', '1080p', '2160p', 'bluray']) then AddType(Res, 'file');
  if HasAnyWord(Query, ['磁力', '种子', 'torrent', 'magnet', 'bt', '4k', '1080p', '2160p', '电影']) then AddType(Res, 'magnet');
  if HasAnyWord(Query, ['是什么', '什么是', '怎么', '如何', '为什么', '原理', '解释', '区别', '含义',
    '回答', '总结', '介绍', '科普', '吗', '？', '?']) then AddType(Res, 'text');
  if HasAnyWord(Query, ['网址', '链接', '官网', 'url', 'link']) then AddType(Res, 'url');
  if HasAnyWord(Query, ['列表', '清单', '排行', '排行榜', '合集', '大全', '推荐', 'top', '汇总', '有哪些']) then AddType(Res, 'list');
  if HasAnyWord(Query, ['图片', '照片', '壁纸', '海报', 'logo', '头像', '插画', '素材', '截图', '图库']) then AddType(Res, 'image');
  if HasAnyWord(Query, ['视频', '电影', '电视剧', '剧集', 'mv', '动画', '动漫', 'bilibili', 'youtube', '教程视频']) then AddType(Res, 'video');
  if HasAnyWord(Query, ['代码', '源码', 'github', '仓库', '开源项目', 'sdk', 'api', '插件', '程序', '编程']) then AddType(Res, 'code');
  if HasAnyWord(Query, ['论文', 'paper', 'arxiv', '文献', '学术', '研究', '综述', 'doi']) then AddType(Res, 'paper');
  if Length(Res) = 0 then
  begin
    AddType(Res, 'text');
    AddType(Res, 'url');
  end;
  if Length(Res) > 5 then SetLength(Res, 5);
  Result := Res;
end;

function RequestedTypesText(const Types: TStringArray): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Types) do
  begin
    if Result <> '' then Result := Result + '/';
    Result := Result + ResultTypeLabelForKey(Types[I]);
  end;
  if Result = '' then Result := '网页';
end;

function UrlPathLower(const Url: string): string;
var
  S: string;
  P: Integer;
begin
  S := LowerCase(Trim(Url));
  P := Pos('?', S);
  if P > 0 then S := Copy(S, 1, P - 1);
  P := Pos('#', S);
  if P > 0 then S := Copy(S, 1, P - 1);
  P := 0;
  if Pos('://', S) > 0 then
  begin
    P := Pos('://', S) + 2;
    P := PosEx('/', S, P);
    if P > 0 then S := Copy(S, P, MaxInt) else S := '/';
  end;
  Result := S;
end;

function UrlExt(const Url: string): string;
var
  P: Integer;
  S: string;
begin
  S := UrlPathLower(Url);
  P := Length(S);
  while (P > 0) and (S[P] <> '/') and (S[P] <> '.') do Dec(P);
  if (P > 0) and (S[P] = '.') then Result := Copy(S, P, MaxInt) else Result := '';
end;

function ResultTypeKeyForItem(const It: TSearchItem): string;
var
  Ext, Hay, Host: string;
begin
  if It.Kind = 'image' then Exit('image');
  if (It.Kind = 'magnet') or (Pos('magnet:', LowerCase(Trim(It.Url))) = 1) or (Trim(It.Magnet) <> '') then Exit('magnet');
  Ext := UrlExt(It.Url);
  if (Ext = '.pdf') or (Ext = '.doc') or (Ext = '.docx') or (Ext = '.ppt') or (Ext = '.pptx') or
     (Ext = '.xls') or (Ext = '.xlsx') or (Ext = '.md') or (Ext = '.epub') or (Ext = '.txt') or (Ext = '.rtf') then
    Exit('document');
  if (Ext = '.zip') or (Ext = '.rar') or (Ext = '.7z') or (Ext = '.iso') or (Ext = '.exe') or (Ext = '.msi') or
     (Ext = '.apk') or (Ext = '.dmg') or (Ext = '.tar') or (Ext = '.gz') or (Ext = '.torrent') then
    Exit('file');
  if (Ext = '.mp4') or (Ext = '.mkv') or (Ext = '.avi') or (Ext = '.mov') or (Ext = '.webm') or (Ext = '.flv') then
    Exit('video');
  if (Ext = '.cs') or (Ext = '.py') or (Ext = '.pas') or (Ext = '.js') or (Ext = '.ts') or (Ext = '.go') or
     (Ext = '.rs') or (Ext = '.java') or (Ext = '.c') or (Ext = '.cpp') or (Ext = '.h') or (Ext = '.lpr') then
    Exit('code');
  if It.Engine = 'arxiv' then Exit('paper');
  if It.Engine = 'github' then
  begin
    if (Pos('/releases', LowerCase(It.Url)) > 0) and (Ext <> '') then Exit('file');
    Exit('code');
  end;
  if It.Engine = 'stackoverflow' then Exit('text');
  if It.Engine = 'hackernews' then Exit('web');
  Host := LowerCase(HostOf(It.Url));
  if (Pos('youtube.com', Host) > 0) or (Pos('youtu.be', Host) > 0) or (Pos('bilibili.com', Host) > 0) or
     (Pos('v.qq.com', Host) > 0) or (Pos('iqiyi.com', Host) > 0) then Exit('video');
  Hay := LowerCase(It.Title + ' ' + It.Snippet);
  if HasAnyWord(Hay, ['列表', '清单', '排行榜', '排行', '合集', '大全', '汇总', 'top 10', 'top10', 'awesome ', '有哪些推荐']) then
    Exit('list');
  if HasAnyWord(Hay, ['论文', 'paper', 'arxiv', 'doi:', '文献综述']) then Exit('paper');
  if HasAnyWord(Hay, ['pdf', '白皮书', '说明书', '手册', '规范文档', 'api 文档', '用户指南', '使用文档']) then
    Exit('document');
  if HasAnyWord(Hay, ['zip', 'rar', '7z', 'exe', 'apk', '安装包', '网盘', '下载链接', '压缩包']) and
     HasAnyWord(Hay, ['下载', '网盘', '安装包', '压缩包', '链接']) then Exit('file');
  if HasAnyWord(Hay, ['是什么', '什么是', '怎么', '如何', '为什么', '原理', '解释', '区别', '含义']) and
     ((It.Snippet <> '') or (It.Excerpt <> '')) then Exit('text');
  if (Trim(It.Excerpt) <> '') or (Trim(It.PageTitle) <> '') then Exit('web');
  if (Ext = '.html') or (Ext = '.htm') or (Ext = '') then
  begin
    if (Length(It.Snippet) < 20) and (Host <> '') then Exit('url');
  end;
  Result := 'web';
end;

function EnsureItemResultType(var It: TSearchItem): string;
begin
  if It.ResultType = '' then It.ResultType := ResultTypeKeyForItem(It);
  if It.ResultTypeLabel = '' then It.ResultTypeLabel := ResultTypeLabelForKey(It.ResultType);
  if It.ViewHint = '' then It.ViewHint := ResultTypeViewHint(It.ResultType);
  Result := It.ResultType;
end;

function TypeCountsOf(const Items: TSearchItemArray; MatchedOnly: Boolean): string;
var
  I, J, N: Integer;
  Counts: array[0..RESULT_TYPE_COUNT - 1] of Integer;
  T: string;
  It: TSearchItem;
begin
  FillChar(Counts, SizeOf(Counts), 0);
  for I := 0 to High(Items) do
  begin
    It := Items[I];
    if MatchedOnly and (not It.Matched) then Continue;
    T := EnsureItemResultType(It);
    J := TypeIndex(T);
    if J >= 0 then Inc(Counts[J]);
  end;
  Result := '';
  N := 0;
  for J := 0 to RESULT_TYPE_COUNT - 1 do
    if Counts[J] > 0 then
    begin
      Inc(N);
      if Result <> '' then Result := Result + ' ';
      Result := Result + ResultTypeLabels[J] + IntToStr(Counts[J]);
    end;
  if N = 0 then Result := '';
end;

function FilterItemsByType(const Items: TSearchItemArray; const TypeKey: string): TSearchItemArray;
var
  I, Idx: Integer;
  It: TSearchItem;
  T: string;
begin
  Result := nil;
  Idx := TypeIndex(TypeKey);
  for I := 0 to High(Items) do
  begin
    if Idx >= 0 then
    begin
      It := Items[I];
      T := EnsureItemResultType(It);
      if TypeIndex(T) <> Idx then Continue;
    end;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Items[I];
  end;
end;

function TypeSatisfiedBy(const ItemType, Requested: string): Boolean;
var
  T, R: string;
  TI, RI: Integer;
begin
  TI := TypeIndex(ItemType);
  RI := TypeIndex(Requested);
  if (TI < 0) or (RI < 0) then Exit(False);
  T := ResultTypeKeys[TI];
  R := ResultTypeKeys[RI];
  if T = R then Exit(True);
  // "URL" is inherently satisfied by any clickable result.
  if R = 'url' then Exit(True);
  // A readable text answer can live in web pages, lists, papers, code or plain text.
  if (R = 'text') and ((T = 'web') or (T = 'list') or (T = 'paper') or (T = 'code')) then Exit(True);
  if (R = 'file') and (T = 'magnet') then Exit(True);
  Result := False;
end;

function MissingRequestedTypes(const Items: TSearchItemArray; const Requested: TStringArray): TStringArray;
var
  I, J: Integer;
  It: TSearchItem;
  T: string;
  Covered: Boolean;
begin
  Result := nil;
  for J := 0 to High(Requested) do
  begin
    Covered := False;
    for I := 0 to High(Items) do
    begin
      It := Items[I];
      T := EnsureItemResultType(It);
      if TypeSatisfiedBy(T, Requested[J]) then
      begin
        Covered := True;
        Break;
      end;
    end;
    if not Covered then AddType(Result, Requested[J]);
  end;
end;

function PoolHas(const Pool: TStringArray; const Name: string): Boolean;
begin
  Result := StrInArray(Pool, Name) and EngineKnown(Name);
end;

function PickFromPool(const Pool: TStringArray; const Preferred: array of string; MaxN: Integer): TStringArray;
var
  I: Integer;
begin
  Result := nil;
  for I := Low(Preferred) to High(Preferred) do
  begin
    if Length(Result) >= MaxN then Break;
    if PoolHas(Pool, Preferred[I]) and (not StrInArray(Result, Preferred[I])) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Preferred[I];
    end;
  end;
end;

function AnyPoolEngines(const Pool: TStringArray; MaxN: Integer): TStringArray;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to High(Pool) do
  begin
    if Length(Result) >= MaxN then Break;
    if PoolHas(Pool, Pool[I]) and (not StrInArray(Result, LowerCase(Pool[I]))) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := LowerCase(Pool[I]);
    end;
  end;
end;

function CoreEnginesFor(const Query: string; IntentIdx: Integer; const Pool: TStringArray): TStringArray;
var
  Special, Web, Res: TStringArray;
  Qi: string;
  Tech, Paper, Torrent, ImageAsk: Boolean;
  I: Integer;
  procedure AddSpecial(const Name: string);
  begin
    if (Length(Special) < 3) and PoolHas(Pool, Name) and (not StrInArray(Special, Name)) then
    begin
      SetLength(Special, Length(Special) + 1);
      Special[High(Special)] := Name;
    end;
  end;
begin
  Qi := LowerCase(Query);
  Tech := HasAnyWord(Qi, ['github', 'git', '开源', '源码', '源代码', '代码', '软件', '程序', '编程', 'python',
    'pascal', 'delphi', 'lazarus', 'c++', 'java', 'javascript', 'rust', 'golang', ' api', 'sdk', '插件',
    '安装包', 'exe', '项目', '框架', '库', '报错', '编译', '函数', '接口']);
  Paper := HasAnyWord(Qi, ['论文', 'paper', 'arxiv', '文献', '学术', '综述', 'doi', '研究']);
  Torrent := (IntentIdx = 4) or HasAnyWord(Qi, ['磁力', '种子', 'torrent', 'magnet', 'bt下载', '4k', '1080p',
    '2160p', 'bluray', '蓝光', '电影', '电视剧', '字幕']);
  ImageAsk := HasAnyWord(Qi, ['图片', '壁纸', '照片', '海报', 'logo', '头像', '插画', '图库', '截图']);
  Special := nil;
  if Torrent then
  begin
    AddSpecial('limetorrents');
    AddSpecial('magnet_meta');
  end;
  if ImageAsk then
  begin
    AddSpecial('bing_image');
    AddSpecial('baidu_image');
  end;
  if Tech or (IntentIdx = 6) then AddSpecial('github');
  if (Tech and HasAnyWord(Qi, ['报错', '错误', '异常', '如何', '怎么', '为什么', '实现', '用法', '教程', 'stack'])) or
     ((IntentIdx = 6) and HasAnyWord(Qi, ['报错', '错误', '教程', '用法'])) then
    AddSpecial('stackoverflow');
  if Paper then AddSpecial('arxiv');
  if Length(Special) > 0 then Web := PickFromPool(Pool, ['bing', 'baidu', 'so360', 'quark'], 2)
  else Web := PickFromPool(Pool, ['bing', 'baidu', 'so360', 'quark'], 3);
  if Length(Web) = 0 then Web := PickFromPool(Pool, ['quark', 'so360', 'baidu', 'bing'], 2);
  Res := nil;
  for I := 0 to High(Special) do AddUniqueStr(Res, Special[I]);
  for I := 0 to High(Web) do AddUniqueStr(Res, Web[I]);
  if Length(Res) = 0 then Res := AnyPoolEngines(Pool, 3);
  if Length(Res) > 5 then SetLength(Res, 5);
  Result := Res;
end;

function FirstSteps(const A: TAgentStepArray; N: Integer): Integer;
begin
  Result := Min(N, Length(A));
end;

procedure AddStep(var Steps: TAgentStepArray; const Query: string; const Engines: TStringArray;
  const Purpose: string);
var
  E: TStringArray;
  I: Integer;
begin
  if (Trim(Query) = '') or (Length(Engines) = 0) then Exit;
  if Length(Steps) > 0 then
    for I := 0 to High(Steps) do
      if SameText(Steps[I].Query, Trim(Query)) then Exit;
  E := nil;
  for I := 0 to High(Engines) do
    AddUniqueStr(E, Engines[I]);
  if Length(E) = 0 then Exit;
  SetLength(Steps, Length(Steps) + 1);
  Steps[High(Steps)].Query := Trim(Query);
  Steps[High(Steps)].Engines := E;
  Steps[High(Steps)].Purpose := Purpose;
end;

procedure CollectEngines(var Plan: TAgentPlan);
var
  I, J: Integer;
begin
  Plan.Engines := nil;
  for I := 0 to High(Plan.Steps) do
    for J := 0 to High(Plan.Steps[I].Engines) do
      AddUniqueStr(Plan.Engines, Plan.Steps[I].Engines[J]);
  for I := 0 to High(Plan.FallbackSteps) do
    for J := 0 to High(Plan.FallbackSteps[I].Engines) do
      AddUniqueStr(Plan.Engines, Plan.FallbackSteps[I].Engines[J]);
end;

function RulePlan(const Cfg: TSearchConfig; const Query, Site: string; const Pool: TStringArray;
  out Plan: TAgentPlan; out Err: string): Boolean;
var
  Q, Suffix: string;
  Eng, Eng2, Fall: TStringArray;
  Intents: Integer;
  Want, Missing: TStringArray;
  HasDoc, HasTorrent, HasCode, HasImage: Boolean;
  Tmp: string;
begin
  Plan := Default(TAgentPlan);
  Err := '';
  if Length(Pool) = 0 then
  begin
    Err := '没有可用的搜索来源';
    Exit(False);
  end;
  Plan.Ok := True;
  Plan.Planner := 'rules';
  Intents := DetectIntent(Query);
  Plan.IntentIdx := Intents;
  Plan.ResultTypes := RequestedTypesForQuery(Query);
  if Cfg.FetchTopN <= 0 then Plan.FetchTopN := 0
  else Plan.FetchTopN := EnsureRange(Cfg.FetchTopN, 3, 8);
  Plan.Site := SanitizeSite(Site);
  Plan.Rationale := '按需求意图与期望结果形态选择来源，并准备首轮与补充检索。';
  Q := Trim(Query);
  Eng := CoreEnginesFor(Q, Intents, Pool);
  if Length(Eng) = 0 then
  begin
    Err := '没有可用的搜索来源';
    Exit(False);
  end;
  AddStep(Plan.Steps, Q, Eng, '原始需求直搜');
  if HasAnyWord(Q, ['磁力', '种子', 'torrent', '4k', '1080p', '2160p', 'bluray', '电影', '电视剧']) or (Intents = 4) then
    Suffix := '磁力 种子'
  else if HasAnyWord(Q, ['文件', '下载', '网盘', '压缩包', 'rar', 'zip', '7z', 'exe', '安装包', 'iso']) or (Intents = 3) then
    Suffix := '下载'
  else if HasAnyWord(Q, ['pdf', '文档', '手册', '说明书', '规范', '指南', '报告']) or (Intents = 2) then
    Suffix := 'PDF 文档'
  else if HasAnyWord(Q, ['视频', '教程', '课程', 'vlog']) or (Intents = 5) then
    Suffix := '视频 教程'
  else if HasAnyWord(Q, ['软件', '程序', '安装包', '开源', 'github', 'sdk', 'api']) or (Intents = 6) then
    Suffix := 'GitHub 开源'
  else if HasAnyWord(Q, ['图片', '壁纸', '照片', '海报', 'logo', '头像', '插画', '图库']) then
    Suffix := '高清 图片'
  else if HasAnyWord(Q, ['论文', 'paper', 'arxiv', '文献', '学术']) then
    Suffix := '论文 PDF'
  else if HasAnyWord(Q, ['列表', '清单', '排行', '合集', '推荐', 'top', '有哪些']) then
    Suffix := '清单 推荐'
  else
    Suffix := '教程 资料';
  Tmp := Q + ' ' + Suffix;
  Eng2 := CoreEnginesFor(Tmp, Intents, Pool);
  AddStep(Plan.Steps, Tmp, Eng2, '补充限定词扩大召回');

  // Fallback steps: only executed when the first round misses a requested result shape.
  Want := Plan.ResultTypes;
  Missing := Want; // shape hints for the rule planner
  HasDoc := StrInArray(Missing, 'document') or StrInArray(Missing, 'paper') or (Intents = 2);
  HasTorrent := StrInArray(Missing, 'file') or StrInArray(Missing, 'magnet') or StrInArray(Missing, 'video') or
    (Intents = 3) or (Intents = 4) or HasAnyWord(Q, ['磁力', '种子', 'torrent', '电影']);
  HasCode := StrInArray(Missing, 'code') or (Intents = 6) or HasAnyWord(Q, ['github', '代码', '源码', '开源', '软件']);
  HasImage := StrInArray(Missing, 'image') or HasAnyWord(Q, ['图片', '壁纸', '照片', '海报', 'logo']);
  if HasDoc then
  begin
    Fall := CoreEnginesFor(Q + ' pdf', 2, Pool);
    AddStep(Plan.FallbackSteps, Q + ' filetype:pdf', Fall, '补充 PDF/文档来源');
  end;
  if HasTorrent then
  begin
    Fall := CoreEnginesFor(Q + ' 磁力 种子', 4, Pool);
    AddStep(Plan.FallbackSteps, Q + ' 磁力 种子 下载', Fall, '补充磁力/文件来源');
  end;
  if HasCode then
  begin
    Fall := CoreEnginesFor(Q + ' github 开源', 6, Pool);
    AddStep(Plan.FallbackSteps, Q + ' GitHub 开源', Fall, '补充代码/仓库来源');
  end;
  if (Length(Plan.FallbackSteps) < 2) and HasImage then
  begin
    Fall := CoreEnginesFor(Q + ' 高清 图片', 1, Pool);
    AddStep(Plan.FallbackSteps, Q + ' 高清 图片', Fall, '补充图片结果');
  end;
  if Length(Plan.FallbackSteps) = 0 then
  begin
    Fall := CoreEnginesFor(Q + ' 资料 汇总', 1, Pool);
    AddStep(Plan.FallbackSteps, Q + ' 相关 资料 汇总', Fall, '补充通用资料');
  end;
  if Length(Plan.FallbackSteps) > 2 then SetLength(Plan.FallbackSteps, 2);
  CollectEngines(Plan);
  Result := Length(Plan.Steps) > 0;
  if not Result then Err := '规则规划没有生成可用步骤';
end;

function JsonStrOf(O: TJSONObject; const Key: string): string;
var
  D: TJSONData;
begin
  Result := '';
  if O = nil then Exit;
  D := O.Find(Key);
  if D = nil then Exit;
  if D.JSONType = jtString then Result := D.AsString
  else if D.JSONType = jtNumber then Result := D.AsString
  else if D.JSONType = jtBoolean then Result := LowerCase(BoolToStr(D.AsBoolean, 'true', 'false'));
end;

function JsonIntOf(O: TJSONObject; const Key: string; Def: Integer): Integer;
var
  D: TJSONData;
begin
  Result := Def;
  if O = nil then Exit;
  D := O.Find(Key);
  if D = nil then Exit;
  if D.JSONType = jtNumber then Result := D.AsInteger
  else if D.JSONType = jtString then Result := StrToIntDef(Trim(D.AsString), Def);
end;

function ExtractJsonObject(const S: string): string;
var
  A, B: Integer;
begin
  A := Pos('{', S);
  B := LastDelimiter('}', S);
  if (A > 0) and (B > A) then Result := Copy(S, A, B - A + 1) else Result := '';
end;

function NormalizeEngineCandidates(const Cand: TStringArray; const Pool: TStringArray;
  MaxPerStep: Integer): TStringArray;
var
  I: Integer;
  E: string;
begin
  Result := nil;
  for I := 0 to High(Cand) do
  begin
    if Length(Result) >= MaxPerStep then Break;
    E := LowerCase(Trim(Cand[I]));
    if PoolHas(Pool, E) and (not StrInArray(Result, E)) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := E;
    end;
  end;
end;

function ParseStepArray(const Arr: TJSONArray; const Query: string; const Pool: TStringArray;
  MaxSteps, MaxEngines: Integer; const FallbackDefault: TStringArray): TAgentStepArray;
var
  I, J, N: Integer;
  Obj: TJSONObject;
  Q, P: string;
  RawEng, Cand: TStringArray;
  EArr: TJSONArray;
  D: TJSONData;
  Step: TAgentStep;
begin
  Result := nil;
  if Arr = nil then Exit;
  for I := 0 to Arr.Count - 1 do
  begin
    if Length(Result) >= MaxSteps then Break;
    if not (Arr.Items[I] is TJSONObject) then Continue;
    Obj := TJSONObject(Arr.Items[I]);
    Q := Trim(JsonStrOf(Obj, 'query'));
    if Q = '' then Q := Trim(Query);
    P := Trim(JsonStrOf(Obj, 'purpose'));
    RawEng := nil;
    D := Obj.Find('engines');
    if (D <> nil) and (D.JSONType = jtArray) then
    begin
      EArr := TJSONArray(D);
      for J := 0 to EArr.Count - 1 do
        if EArr.Items[J].JSONType = jtString then
        begin
          SetLength(RawEng, Length(RawEng) + 1);
          RawEng[High(RawEng)] := EArr.Items[J].AsString;
        end;
    end;
    Cand := NormalizeEngineCandidates(RawEng, Pool, MaxEngines);
    if Length(Cand) = 0 then Cand := NormalizeEngineCandidates(FallbackDefault, Pool, MaxEngines);
    if (Length(Cand) = 0) or (Q = '') then Continue;
    Step := Default(TAgentStep);
    Step.Query := Q;
    Step.Engines := Cand;
    Step.Purpose := P;
    if Length(Result) > 0 then
    begin
      for J := 0 to High(Result) do
        if SameText(Result[J].Query, Q) then
        begin
          Step.Query := '';
          Break;
        end;
    end;
    if Step.Query = '' then Continue;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Step;
  end;
end;

function ParseAgentPlanJson(const Cfg: TSearchConfig; const Query, Site: string;
  const Pool: TStringArray; const Reply: string; out Plan: TAgentPlan; out Err: string): Boolean;
var
  JsonObj: string;
  D: TJSONData;
  Node: TJSONData;
  Root: TJSONObject;
  I: Integer;
  S: string;
  Arr: TJSONArray;
  TmpArr: TStringArray;
  Intents, NTmp: Integer;
  DefaultEng: TStringArray;
begin
  Plan := Default(TAgentPlan);
  Err := '';
  Result := False;
  if Length(Pool) = 0 then
  begin
    Err := '没有可用的搜索来源';
    Exit;
  end;
  JsonObj := ExtractJsonObject(Reply);
  if JsonObj = '' then
  begin
    Err := 'AI 规划未返回 JSON 对象';
    Exit;
  end;
  D := nil;
  try
    try
      D := GetJSON(JsonObj);
    except
      on E: Exception do
      begin
        Err := 'AI 规划 JSON 解析失败：' + E.Message;
        Exit;
      end;
    end;
    if (D = nil) or (not (D is TJSONObject)) then
    begin
      Err := 'AI 规划 JSON 顶层不是对象';
      Exit;
    end;
    Root := TJSONObject(D);
    Intents := DetectIntent(Query);
    S := JsonStrOf(Root, 'intent');
    if S <> '' then
    begin
      NTmp := IntentIndex(S);
      if NTmp >= 0 then Intents := NTmp;
    end;
    // result types
    TmpArr := nil;
    Node := Root.Find('result_types');
    if (Node <> nil) and (Node.JSONType = jtArray) then
    begin
      Arr := TJSONArray(Node);
      for I := 0 to Arr.Count - 1 do
        if Arr.Items[I].JSONType = jtString then
        begin
          NTmp := TypeIndex(Arr.Items[I].AsString);
          if NTmp >= 0 then AddUniqueStr(TmpArr, ResultTypeKeys[NTmp]);
        end;
    end;
    if Length(TmpArr) = 0 then TmpArr := RequestedTypesForQuery(Query);
    if Length(TmpArr) > 5 then SetLength(TmpArr, 5);
    Plan.ResultTypes := TmpArr;
    Plan.IntentIdx := Intents;
    Plan.Planner := 'ai';
    Plan.Rationale := Trim(JsonStrOf(Root, 'rationale'));
    if Plan.Rationale = '' then Plan.Rationale := '由本地/在线模型自动规划来源与检索式。';
    Plan.FetchTopN := JsonIntOf(Root, 'fetch_top_n', Cfg.FetchTopN);
    if Plan.FetchTopN <= 0 then Plan.FetchTopN := Cfg.FetchTopN;
    if Plan.FetchTopN > 8 then Plan.FetchTopN := 8;
    if (Cfg.FetchTopN > 0) and (Plan.FetchTopN < 2) then Plan.FetchTopN := 2;
    if (Cfg.FetchTopN > 0) and (Plan.FetchTopN > Cfg.FetchTopN + 2) then
      Plan.FetchTopN := Min(8, Cfg.FetchTopN + 2);
    if Trim(Site) <> '' then Plan.Site := SanitizeSite(Site)
    else Plan.Site := SanitizeSite(JsonStrOf(Root, 'site'));

    DefaultEng := CoreEnginesFor(Query, Intents, Pool);
    Node := Root.Find('steps');
    if (Node <> nil) and (Node.JSONType = jtArray) then
      Plan.Steps := ParseStepArray(TJSONArray(Node), Query, Pool, 4, 5, DefaultEng);
    if Length(Plan.Steps) = 0 then
    begin
      Err := 'AI 规划没有给出可用检索步骤';
      Exit;
    end;
    // Ensure the original user wording is searched too.
    S := Trim(Query);
    NTmp := 0;
    for I := 0 to High(Plan.Steps) do
      if SameText(Plan.Steps[I].Query, S) then NTmp := 1;
    if (S <> '') and (NTmp = 0) then
    begin
      SetLength(Plan.Steps, Length(Plan.Steps) + 1);
      for I := High(Plan.Steps) downto 1 do
        Plan.Steps[I] := Plan.Steps[I - 1];
      Plan.Steps[0].Query := S;
      Plan.Steps[0].Engines := Copy(Plan.Steps[1].Engines);
      Plan.Steps[0].Purpose := '原始需求直搜';
      if Length(Plan.Steps) > 4 then SetLength(Plan.Steps, 4);
    end;
    Node := Root.Find('fallback_steps');
    if (Node <> nil) and (Node.JSONType = jtArray) then
      Plan.FallbackSteps := ParseStepArray(TJSONArray(Node), Query, Pool, 2, 5, DefaultEng);
    CollectEngines(Plan);
    Plan.Ok := Length(Plan.Steps) > 0;
    Result := Plan.Ok;
    if not Result then Err := 'AI 规划结果为空';
  finally
    D.Free;
  end;
end;

function BuildPlannerPrompt(const Query, Site: string; const Pool: TStringArray): string;
var
  Cat: TEngineInfoArray;
  I, J: Integer;
  Found: Boolean;
  L: TStringList;
begin
  L := TStringList.Create;
  try
    L.Add('用户需求：' + Trim(Query));
    if Trim(Site) <> '' then L.Add('用户指定站点：' + Trim(Site))
    else L.Add('用户指定站点：未指定');
    L.Add('当前日期：' + FormatDateTime('yyyy-mm-dd', Now));
    L.Add('可用来源（只能从下列名称里选择）：');
    Cat := EngineCatalog;
    for I := 0 to High(Cat) do
    begin
      Found := False;
      for J := 0 to High(Pool) do
        if SameText(Pool[J], Cat[I].Name) then Found := True;
      if Found then
        L.Add('- ' + Cat[I].Name + '｜' + Cat[I].Kind + '｜' + Cat[I].Region + '｜' + Cat[I].Desc);
    end;
    L.Add('请直接输出 JSON 计划。');
    Result := L.Text;
  finally
    L.Free;
  end;
end;

function PlanAgentSearch(const Cfg: TSearchConfig; const Query, Site: string;
  const Pool: TStringArray; out Plan: TAgentPlan; out Err: string): Boolean;
var
  Msgs: TJSONArray;
  Reply, AiErr: string;
  Temp: TAgentPlan;
begin
  Result := False;
  Err := '';
  Plan := Default(TAgentPlan);
  if Trim(Query) = '' then
  begin
    Err := '搜索需求为空';
    Exit;
  end;
  if Length(Pool) = 0 then
  begin
    Err := '没有可选的搜索来源';
    Exit;
  end;
  if ChatEnabled(Cfg) then
  begin
    Msgs := TJSONArray.Create;
    try
      Msgs.Add(TJSONObject.Create(['role', 'system', 'content', AGENT_SYSTEM_PROMPT]));
      Msgs.Add(TJSONObject.Create(['role', 'user', 'content', BuildPlannerPrompt(Query, Site, Pool)]));
      AiErr := '';
      Reply := ChatCompletion(Cfg, Msgs, 900, 0.2, AiErr);
    finally
      Msgs.Free;
    end;
    if Trim(Reply) <> '' then
    begin
      if ParseAgentPlanJson(Cfg, Query, Site, Pool, Reply, Temp, AiErr) then
      begin
        Temp.RawReply := Reply;
        Temp.Ok := True;
        Plan := Temp;
        Result := True;
        Exit;
      end;
      BootLog('agent planner AI fallback: ' + AiErr);
    end
    else
      BootLog('agent planner AI empty: ' + AiErr);
  end;
  // Deterministic rule planner fallback (also used when provider is off).
  Result := RulePlan(Cfg, Query, Site, Pool, Plan, Err);
  if Result then
  begin
    Plan.Ok := True;
    if Plan.Planner = '' then Plan.Planner := 'rules';
    if Site <> '' then Plan.Site := SanitizeSite(Site);
  end;
end;

function PlanFollowUp(const Cfg: TSearchConfig; const Query: string; const Round1: TAgentPlan;
  const Existing: TSearchItemArray; const Pool: TStringArray;
  out Plan: TAgentPlan; out Err: string): Boolean;
var
  I, J: Integer;
  Missing: TStringArray;
  Already: Boolean;
  Step: TAgentStep;
  CandidateQuery: string;
  CandEng, Fall, DefaultEng: TStringArray;
  S: string;
begin
  Plan := Round1;
  Plan.Steps := nil;
  Err := '';
  Missing := MissingRequestedTypes(Existing, Round1.ResultTypes);
  if Length(Pool) = 0 then
  begin
    Err := '没有可用的搜索来源';
    Exit(False);
  end;
  // First use fallback steps that the planner already prepared.
  for I := 0 to High(Round1.FallbackSteps) do
  begin
    if Length(Plan.Steps) >= 2 then Break;
    Already := False;
    for J := 0 to High(Round1.Steps) do
      if SameText(Round1.Steps[J].Query, Round1.FallbackSteps[I].Query) then Already := True;
    if Already then Continue;
    CandEng := NormalizeEngineCandidates(Round1.FallbackSteps[I].Engines, Pool, 5);
    if Length(CandEng) = 0 then Continue;
    Step := Default(TAgentStep);
    Step.Query := Round1.FallbackSteps[I].Query;
    Step.Engines := CandEng;
    Step.Purpose := Round1.FallbackSteps[I].Purpose;
    if Step.Purpose = '' then Step.Purpose := '补充检索';
    SetLength(Plan.Steps, Length(Plan.Steps) + 1);
    Plan.Steps[High(Plan.Steps)] := Step;
  end;
  // If no prepared fallback is usable, build focused follow-ups for missing shapes.
  if Length(Plan.Steps) = 0 then
  begin
    DefaultEng := CoreEnginesFor(Query, Round1.IntentIdx, Pool);
    CandidateQuery := '';
    if StrInArray(Missing, 'document') or StrInArray(Missing, 'paper') then
    begin
      CandidateQuery := Query + ' filetype:pdf';
      CandEng := CoreEnginesFor(CandidateQuery, 2, Pool);
    end;
    if (CandidateQuery = '') and (StrInArray(Missing, 'file') or StrInArray(Missing, 'magnet') or StrInArray(Missing, 'video')) then
    begin
      CandidateQuery := Query + ' 磁力 种子 下载';
      CandEng := CoreEnginesFor(CandidateQuery, 4, Pool);
    end;
    if (CandidateQuery = '') and StrInArray(Missing, 'code') then
    begin
      CandidateQuery := Query + ' GitHub 开源';
      CandEng := CoreEnginesFor(CandidateQuery, 6, Pool);
    end;
    if (CandidateQuery = '') and StrInArray(Missing, 'image') then
    begin
      CandidateQuery := Query + ' 高清 图片';
      CandEng := CoreEnginesFor(CandidateQuery, 1, Pool);
    end;
    if CandidateQuery = '' then
    begin
      CandidateQuery := Query + ' 相关资料 汇总';
      CandEng := DefaultEng;
    end;
    AddStep(Plan.Steps, CandidateQuery, CandEng, '针对缺失结果类型补充检索');
  end;
  // Collect unique engines over original + follow-up steps.
  Plan.Engines := nil;
  for I := 0 to High(Round1.Steps) do
    for J := 0 to High(Round1.Steps[I].Engines) do
      AddUniqueStr(Plan.Engines, Round1.Steps[I].Engines[J]);
  for I := 0 to High(Plan.Steps) do
    for J := 0 to High(Plan.Steps[I].Engines) do
      AddUniqueStr(Plan.Engines, Plan.Steps[I].Engines[J]);
  Plan.Planner := Round1.Planner;
  Plan.Ok := Length(Plan.Steps) > 0;
  Result := Plan.Ok;
  if Result then
  begin
    S := '';
    if Length(Missing) > 0 then S := '缺少 ' + RequestedTypesText(Missing);
    if S <> '' then Plan.Rationale := S + '，执行补充检索'
    else Plan.Rationale := '首轮召回偏少，执行补充检索扩大覆盖';
  end
  else Err := '没有可执行的补充检索步骤';
end;

function BuildAgentSummary(const Plan: TAgentPlan): string;
var
  I: Integer;
  EngStr: string;
begin
  EngStr := '';
  for I := 0 to High(Plan.Engines) do
  begin
    if EngStr <> '' then EngStr := EngStr + '/';
    EngStr := EngStr + AgentEngineLabel(Plan.Engines[I]);
  end;
  Result := Format('意图 %s · 调度 %s · %d 条检索式 · 抓取 %d 页 · 输出 %s',
    [IntentLabels[EnsureRange(Plan.IntentIdx, 0, INTENT_COUNT - 1)], EngStr,
     Length(Plan.Steps), Plan.FetchTopN, RequestedTypesText(Plan.ResultTypes)]);
end;

end.