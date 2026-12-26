unit ZSearch.Engines;

{ Eleven self-developed search plugins ported to Free Pascal:
  bing, so360, quark, baidu, duckduckgo (web)
  github, arxiv, hackernews, stackoverflow (open API)
  limetorrents, magnet_meta (magnet)
  Plus three image plugins: baidu_image, bing_image and baidu_shitu (reverse image search).
  Each plugin queries one source and normalises its HTML / JSON / Atom reply. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Math, RegExpr, fpjson, jsonparser,
  ZSearch.Types, ZSearch.Http, ZSearch.Text;

type
  TEngineInfo = record
    Name: string;
    Kind: string;
    Region: string;
    Desc: string;
    Verified: Boolean;
  end;
  TEngineInfoArray = array of TEngineInfo;

function EngineCatalog: TEngineInfoArray;
function EngineKnown(const Name: string): Boolean;
function EngineKind(const Name: string): string;
function RunEngine(const Name, Query: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string; const ImagePath: string = ''): Boolean;

implementation

const
  LIME_BASE = 'https://www.limetorrents.fun';

function EngineCatalog: TEngineInfoArray;
const
  NAMES: array[0..13] of string = ('bing', 'so360', 'quark', 'baidu', 'duckduckgo',
    'github', 'arxiv', 'hackernews', 'stackoverflow', 'limetorrents', 'magnet_meta',
    'baidu_image', 'bing_image', 'baidu_shitu');
  KINDS: array[0..13] of string = ('web', 'web', 'web', 'web', 'web',
    'api', 'api', 'api', 'api', 'magnet', 'magnet', 'image', 'image', 'image');
  REGIONS: array[0..13] of string = ('any', 'cn', 'cn', 'cn', 'global',
    'global', 'global', 'global', 'global', 'global', 'global', 'cn', 'cn', 'cn');
  DESCS: array[0..13] of string = (
    '必应网页搜索（li.b_algo 解析）',
    '360 搜索（www.so.com，data-mdurl 真实地址）',
    '夸克 / UC 搜索（m.sm.cn 移动结果页）',
    '百度网页搜索（无 Cookie 常遇安全验证，可配 Cookie）',
    'DuckDuckGo HTML 版（国内网络可能超时）',
    'GitHub 仓库搜索（REST API，可配 Token 提配额）',
    'arXiv 论文搜索（Atom API）',
    'Hacker News 讨论（Algolia API）',
    'Stack Overflow 问答（StackExchange API）',
    'LimeTorrents 磁力搜索（结果页 + 详情页 magnet）',
    '磁力镜像聚合（按做种数排序 + 详情页 magnet 提取）',
    '百度图片搜索（图文结果，带缩略图；高频可能限流）',
    '必应图片搜索（async JSON 属性解析，带缩略图）',
    '百度识图（上传图片直出相似图、来源与同款商品）');
  VERIFIED: array[0..13] of Boolean = (True, True, True, False, False,
    True, True, True, True, True, True, True, True, True);
var
  I: Integer;
begin
  SetLength(Result, 14);
  for I := 0 to 13 do
  begin
    Result[I].Name := NAMES[I];
    Result[I].Kind := KINDS[I];
    Result[I].Region := REGIONS[I];
    Result[I].Desc := DESCS[I];
    Result[I].Verified := VERIFIED[I];
  end;
end;


function EngineKnown(const Name: string): Boolean;
var
  C: TEngineInfoArray;
  I: Integer;
begin
  C := EngineCatalog;
  for I := 0 to High(C) do
    if SameText(C[I].Name, Name) then Exit(True);
  Result := False;
end;

function EngineKind(const Name: string): string;
var
  C: TEngineInfoArray;
  I: Integer;
begin
  C := EngineCatalog;
  for I := 0 to High(C) do
    if SameText(C[I].Name, Name) then Exit(C[I].Kind);
  Result := 'web';
end;

procedure AddItem(var Items: TSearchItemArray; const Title, Url, Snippet, Engine, Kind: string;
  const Magnet: string = ''; const InfoHash: string = ''; const Size: string = '';
  const ThumbUrl: string = '');
var
  It: TSearchItem;
  T: string;
begin
  It := Default(TSearchItem);
  T := WsCollapse(Title);
  if T = '' then T := Url;
  It.Title := T;
  It.Url := Trim(Url);
  It.Snippet := WsCollapse(Snippet);
  It.Engine := Engine;
  It.Kind := Kind;
  It.Magnet := Magnet;
  It.InfoHash := InfoHash;
  It.Size := Size;
  It.ThumbUrl := Trim(ThumbUrl);
  It.Rank := Length(Items) + 1;
  It.Matched := False;
  It.Score := 0;
  It.BlockReason := '';
  SetLength(Items, Length(Items) + 1);
  Items[High(Items)] := It;
end;

{ ------------------------------------------------------------------ regex helpers }

function NewRe(const Pattern: string): TRegExpr;
begin
  Result := TRegExpr.Create(Pattern);
  Result.ModifierI := False;
end;

function ReSearch(const Pattern, Text: string; out G1, G2: string; out EndPos: Integer): Boolean;
var
  R: TRegExpr;
begin
  Result := False;
  G1 := '';
  G2 := '';
  EndPos := 0;
  if (Pattern = '') or (Text = '') then Exit;
  R := TRegExpr.Create(Pattern);
  try
    try
      if R.Exec(Text) then
      begin
        Result := True;
        if R.SubExprMatchCount >= 1 then G1 := R.Match[1];
        if R.SubExprMatchCount >= 2 then G2 := R.Match[2];
        EndPos := R.MatchPos[0] + R.MatchLen[0];
      end;
    except
      Result := False;
    end;
  finally
    R.Free;
  end;
end;

function ReSearch4(const Pattern, Text: string; out G1, G2, G3, G4: string): Boolean;
var
  R: TRegExpr;
begin
  Result := False;
  G1 := ''; G2 := ''; G3 := ''; G4 := '';
  if (Pattern = '') or (Text = '') then Exit;
  R := TRegExpr.Create(Pattern);
  try
    try
      if R.Exec(Text) then
      begin
        Result := True;
        if R.SubExprMatchCount >= 1 then G1 := R.Match[1];
        if R.SubExprMatchCount >= 2 then G2 := R.Match[2];
        if R.SubExprMatchCount >= 3 then G3 := R.Match[3];
        if R.SubExprMatchCount >= 4 then G4 := R.Match[4];
      end;
    except
      Result := False;
    end;
  finally
    R.Free;
  end;
end;

function ReSplitAfter(const Text, Pattern: string): TStringArray;
var
  R: TRegExpr;
  Positions: array of Integer;
  I, P, NextP: Integer;
begin
  Result := nil;
  if (Pattern = '') or (Text = '') then Exit;
  Positions := nil;
  R := TRegExpr.Create(Pattern);
  try
    try
      if R.Exec(Text) then
        repeat
          P := R.MatchPos[0];
          if P <= 0 then Break;
          if (Length(Positions) > 0) and (Positions[High(Positions)] = P) then Break;
          SetLength(Positions, Length(Positions) + 1);
          Positions[High(Positions)] := P;
        until not R.ExecNext;
    except
      Positions := nil;
    end;
  finally
    R.Free;
  end;
  if Length(Positions) = 0 then Exit;
  SetLength(Result, Length(Positions));
  for I := 0 to High(Positions) do
  begin
    P := Positions[I];
    if I < High(Positions) then NextP := Positions[I + 1]
    else NextP := Length(Text) + 1;
    Result[I] := Copy(Text, P, NextP - P);
  end;
end;

function CutOpenTag(const Block: string): string;
var
  P: Integer;
begin
  P := Pos('>', Block);
  if P > 0 then Result := Copy(Block, P + 1, MaxInt) else Result := Block;
end;

function JObjStr(Obj: TJSONObject; const Key: string): string;
var
  D: TJSONData;
begin
  Result := '';
  if Obj = nil then Exit;
  D := Obj.Find(Key);
  if (D <> nil) and (D.JSONType = jtString) then Result := D.AsString;
end;

function JObjInt(Obj: TJSONObject; const Key: string; out Found: Boolean): Int64;
var
  D: TJSONData;
begin
  Found := False;
  Result := 0;
  if Obj = nil then Exit;
  D := Obj.Find(Key);
  if (D <> nil) and (D.JSONType = jtNumber) then
  begin
    Found := True;
    Result := D.AsInt64;
  end;
end;

function ParseJsonBody(const Resp: THttpResponse; out D: TJSONData; out Err: string): Boolean;
begin
  Result := False;
  D := nil;
  Err := '';
  if not Resp.OK then
  begin
    Err := Resp.Err;
    Exit;
  end;
  if Resp.Status <> 200 then
  begin
    Err := 'HTTP ' + IntToStr(Resp.Status);
    Exit;
  end;
  try
    D := GetJSON(string(Resp.Body));
    Result := D <> nil;
  except
    on E: Exception do
    begin
      Err := '响应不是合法 JSON：' + E.Message;
      D := nil;
    end;
  end;
end;

{ ------------------------------------------------------------------ web engines }

procedure RunBing(const Query: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string);
var
  Resp: THttpResponse;
  Html, Block, Url, Title, Snip, G1, G2: string;
  Blocks: TStringArray;
  I, EndPos: Integer;
begin
  Items := nil;
  Err := '';
  Resp := HttpGet('https://cn.bing.com/search?q=' + UrlEncode(Query, True) + '&count=' +
    IntToStr(Max(10, Min(30, Limit))) + '&setlang=zh-Hans',
    ['Accept-Language: zh-CN,zh;q=0.9,en;q=0.8', 'Cookie: SRCHHPGUSR=SRCHLANG=zh-Hans'],
    Cfg.TimeoutSec * 1000);
  if not Resp.OK then begin Err := Resp.Err; Exit; end;
  Html := DecodeBodyText(Resp.Body, Resp.ContentType);
  if Resp.Status <> 200 then begin Err := 'Bing 返回 HTTP ' + IntToStr(Resp.Status); Exit; end;
  if (Pos('cns.cnh.eastasia', Html) > 0) and (Pos('b_algo', Html) = 0) then
  begin
    Err := 'Bing 返回地区提示页'; Exit;
  end;
  Blocks := ReSplitAfter(Html, '<li[^>]+class="[^"]*\bb_algo\b');
  for I := 0 to High(Blocks) do
  begin
    Block := CutOpenTag(Blocks[I]);
    if not ReSearch('(?is)<h2[^>]*>\s*<a[^>]+href="([^"]+)"[^>]*>(.*?)</a>', Block, Url, Title, EndPos) then Continue;
    Url := Trim(HtmlUnescape(Url));
    if (Copy(Url, 1, 4) <> 'http') or (Pos('bing.com/aclick', Url) > 0) or (Pos('bing.com/ck/a', Url) > 0) then Continue;
    Title := StripTagsFrag(Title);
    Snip := '';
    if ReSearch('(?is)<p[^>]+class="[^"]*b_lineclamp[^"]*"[^>]*>(.*?)</p>', Block, G1, G2, EndPos) then Snip := StripTagsFrag(G1)
    else if ReSearch('(?is)<div[^>]+class="[^"]*b_caption[^"]*"[^>]*>.*?<p[^>]*>(.*?)</p>', Block, G1, G2, EndPos) then Snip := StripTagsFrag(G1)
    else if ReSearch('(?is)<p[^>]*>(.*?)</p>', Block, G1, G2, EndPos) then Snip := StripTagsFrag(G1);
    if Snip = '' then
    begin
      if EndPos > 0 then Snip := Utf8Clip(StripTagsFrag(Copy(Block, EndPos, MaxInt)), 360)
      else Snip := Utf8Clip(StripTagsFrag(Block), 360);
    end;
    AddItem(Items, Title, Url, Snip, 'bing', 'web');
    if Length(Items) >= Limit then Break;
  end;
end;

procedure RunSo360(const Query: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string);
var
  Resp: THttpResponse;
  Html, Block, MdUrl, Href, Title, Snip, G1, G2: string;
  Blocks: TStringArray;
  I, EndPos: Integer;
begin
  Items := nil;
  Err := '';
  Resp := HttpGet('https://www.so.com/s?q=' + UrlEncode(Query, True) + '&pn=1&rn=' +
    IntToStr(Max(10, Min(30, Limit))), ['Accept-Language: zh-CN,zh;q=0.9'], Cfg.TimeoutSec * 1000);
  if not Resp.OK then begin Err := Resp.Err; Exit; end;
  Html := DecodeBodyText(Resp.Body, Resp.ContentType);
  if Resp.Status <> 200 then begin Err := '360 搜索返回 HTTP ' + IntToStr(Resp.Status); Exit; end;
  Blocks := ReSplitAfter(Html, '<li[^>]+class="[^"]*\bres-list\b');
  for I := 0 to High(Blocks) do
  begin
    Block := CutOpenTag(Blocks[I]);
    MdUrl := '';
    if ReSearch('data-mdurl="([^"]+)"', Block, G1, G2, EndPos) then MdUrl := Trim(HtmlUnescape(G1));
    if MdUrl = '' then
      if ReSearch('(?is)<h3[^>]*>.*?<a[^>]+href="([^"]+)"', Block, G1, G2, EndPos) then
        MdUrl := Trim(HtmlUnescape(G1));
    if Copy(MdUrl, 1, 4) <> 'http' then Continue;
    Title := '';
    if ReSearch('(?is)<h3[^>]*>(.*?)</h3>', Block, G1, G2, EndPos) then Title := StripTagsFrag(G1);
    Snip := '';
    if ReSearch('(?is)<p[^>]+class="[^"]*res-desc[^"]*"[^>]*>(.*?)</p>', Block, G1, G2, EndPos) then
      Snip := StripTagsFrag(G1)
    else if ReSearch('(?is)<div[^>]+class="[^"]*res-rich[^"]*"[^>]*>(.*?)</div>\s*</div>', Block, G1, G2, EndPos) then
      Snip := StripTagsFrag(G1);
    if Snip = '' then Snip := Utf8Clip(StripTagsFrag(Block), 360);
    AddItem(Items, Title, MdUrl, Snip, 'so360', 'web');
    if Length(Items) >= Limit then Break;
  end;
  if (Length(Items) = 0) and (Pos('安全验证', Html) > 0) then Err := '360 搜索触发安全验证';
end;

procedure RunQuark(const Query: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string);
var
  Resp: THttpResponse;
  Html, Block, Url, Title, Snip, G1, G2: string;
  Blocks: TStringArray;
  I, EndPos: Integer;
begin
  Items := nil;
  Err := '';
  Resp := HttpGet('https://m.sm.cn/s?q=' + UrlEncode(Query, True),
    ['Accept-Language: zh-CN,zh;q=0.9', 'User-Agent: ' + MOBILE_UA], Cfg.TimeoutSec * 1000);
  if not Resp.OK then begin Err := Resp.Err; Exit; end;
  Html := DecodeBodyText(Resp.Body, Resp.ContentType);
  if Resp.Status <> 200 then begin Err := '夸克搜索返回 HTTP ' + IntToStr(Resp.Status); Exit; end;
  Blocks := ReSplitAfter(Html, '<div[^>]+class="qk-card\b');
  for I := 0 to High(Blocks) do
  begin
    Block := CutOpenTag(Blocks[I]);
    Url := '';
    if not ReSearch('(?is)<a[^>]+href="(https?://[^"]+)"[^>]*class="[^"]*qk-link-wrapper', Block, G1, G2, EndPos) then
      ReSearch('(?is)<a[^>]+href="(https?://[^"]+)"', Block, G1, G2, EndPos);
    if G1 = '' then Continue;
    Url := Trim(HtmlUnescape(G1));
    if (Pos('sm.cn', Url) > 0) or (Pos('quark.cn', Url) > 0) then Continue;
    Title := '';
    if ReSearch('(?is)<div[^>]+class="qk-title-text[^"]*"[^>]*>(.*?)</div>', Block, G1, G2, EndPos) then Title := StripTagsFrag(G1);
    Snip := '';
    if ReSearch('(?is)<div[^>]+class="qk-paragraph-value[^"]*"[^>]*>(.*?)</div>', Block, G1, G2, EndPos) then Snip := StripTagsFrag(G1);
    if Snip = '' then Snip := Copy(StripTagsFrag(Block), 1, 320);
    AddItem(Items, Title, Url, Snip, 'quark', 'web');
    if Length(Items) >= Limit then Break;
  end;
end;

function DdgRealUrl(const Href: string): string;
var
  H, Query, Uddg: string;
  P: Integer;
begin
  H := Trim(HtmlUnescape(Href));
  if Copy(H, 1, 2) = '//' then H := 'https:' + H;
  if Pos('duckduckgo.com', LowerCase(H)) > 0 then
  begin
    P := Pos('?', H);
    if P > 0 then
    begin
      Query := Copy(H, P + 1, MaxInt);
      P := Pos('uddg=', Query);
      if P > 0 then
      begin
        Uddg := Copy(Query, P + 5, MaxInt);
        P := Pos('&', Uddg);
        if P > 0 then Uddg := Copy(Uddg, 1, P - 1);
        Result := UrlDecode(Uddg);
        Exit;
      end;
    end;
  end;
  Result := H;
end;

procedure RunDuckDuckGo(const Query: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string);
var
  Resp: THttpResponse;
  Html, Block, Href, Title, Snip, G1, G2, Anchor: string;
  Blocks: TStringArray;
  I, EndPos: Integer;
begin
  Items := nil;
  Err := '';
  Resp := HttpGet('https://html.duckduckgo.com/html/?q=' + UrlEncode(Query, True),
    ['Accept-Language: en-US,en;q=0.8'], Cfg.TimeoutSec * 1000);
  if not Resp.OK then begin Err := Resp.Err; Exit; end;
  Html := DecodeBodyText(Resp.Body, Resp.ContentType);
  if Resp.Status <> 200 then begin Err := 'DuckDuckGo 返回 HTTP ' + IntToStr(Resp.Status); Exit; end;
  Blocks := ReSplitAfter(Html, 'class="[^"]*\bresult__body\b');
  for I := 0 to High(Blocks) do
  begin
    Block := CutOpenTag(Blocks[I]);
    if not ReSearch('(?is)<a([^>]*class="[^"]*\bresult__a\b[^"]*"[^>]*)>(.*?)</a>', Block, G1, G2, EndPos) then
      Continue;
    Href := '';
    if ReSearch('href="([^"]+)"', G1, Anchor, G2, EndPos) then ;
    if Anchor = '' then Continue;
    Href := DdgRealUrl(Anchor);
    if Copy(Href, 1, 4) <> 'http' then Continue;
    Title := StripTagsFrag(G2);
    Snip := '';
    if ReSearch('(?is)<[^>]+class="[^"]*\bresult__snippet\b[^"]*"[^>]*>(.*?)</[^>]+>', Block, G1, G2, EndPos) then
      Snip := StripTagsFrag(G1);
    AddItem(Items, Title, Href, Snip, 'duckduckgo', 'web');
    if Length(Items) >= Limit then Break;
  end;
end;

procedure RunBaidu(const Query: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string);
var
  Resp: THttpResponse;
  Html, Block, Head, MuUrl, Href, Title, Snip, G1, G2: string;
  Blocks: TStringArray;
  I, P, EndPos: Integer;
  Hdrs: array of string;
begin
  Items := nil;
  Err := '';
  SetLength(Hdrs, 1);
  Hdrs[0] := 'Accept-Language: zh-CN,zh;q=0.9';
  if Trim(Cfg.BaiduCookie) <> '' then
  begin
    SetLength(Hdrs, 2);
    Hdrs[1] := 'Cookie: ' + Trim(Cfg.BaiduCookie);
  end;
  Resp := HttpGet('https://www.baidu.com/s?ie=utf-8&wd=' + UrlEncode(Query, True) + '&rn=' +
    IntToStr(Max(10, Min(30, Limit))), Hdrs, Cfg.TimeoutSec * 1000);
  if not Resp.OK then begin Err := Resp.Err; Exit; end;
  Html := DecodeBodyText(Resp.Body, Resp.ContentType);
  if (Pos('百度安全验证', Html) > 0) or (Pos('安全验证码', Html) > 0) or (Pos('wappass.baidu.com', Html) > 0) or
     (Pos('seccaptcha', Html) > 0) or (Pos('BiocFacade', Html) > 0) or
     ((Length(Html) < 8000) and (Pos('c-container', Html) = 0)) then
  begin
    Err := '百度返回安全验证页：在设置里填入浏览器 Cookie 后可重试';
    Exit;
  end;
  if Resp.Status <> 200 then begin Err := '百度返回 HTTP ' + IntToStr(Resp.Status); Exit; end;
  Blocks := ReSplitAfter(Html, '<div[^>]+class="[^"]*\bresult\b[^"]*\bc-container\b');
  if Length(Blocks) = 0 then
    Blocks := ReSplitAfter(Html, '<div[^>]+class="[^"]*\bc-container\b');
  for I := 0 to High(Blocks) do
  begin
    P := Pos('>', Blocks[I]);
    if P <= 0 then Continue;
    Head := Copy(Blocks[I], 1, P - 1);
    Block := Copy(Blocks[I], P + 1, MaxInt);
    MuUrl := '';
    if ReSearch('\bmu="([^"]+)"', Head, G1, G2, EndPos) then MuUrl := Trim(HtmlUnescape(G1));
    if not ReSearch('(?is)<h3[^>]*>.*?<a[^>]+href="([^"]+)"[^>]*>(.*?)</a>', Block, Href, Title, EndPos) then Continue;
    Href := Trim(HtmlUnescape(Href));
    if MuUrl <> '' then Href := MuUrl;
    Title := StripTagsFrag(Title);
    Snip := '';
    if ReSearch('(?is)<span[^>]+class="[^"]*content-right_[^"]*"[^>]*>(.*?)</span>', Block, G1, G2, EndPos) then Snip := StripTagsFrag(G1)
    else if ReSearch('(?is)<div[^>]+class="[^"]*c-abstract[^"]*"[^>]*>(.*?)</div>', Block, G1, G2, EndPos) then Snip := StripTagsFrag(G1)
    else if ReSearch('(?is)<span[^>]+class="[^"]*c-span-last[^"]*"[^>]*>(.*?)</span>', Block, G1, G2, EndPos) then Snip := StripTagsFrag(G1);
    if Snip = '' then Snip := Copy(StripTagsFrag(Block), 1, 320);
    AddItem(Items, Title, Href, Snip, 'baidu', 'web');
    if Length(Items) >= Limit then Break;
  end;
  if Length(Items) = 0 then Err := '百度结果页未解析到条目（页面结构可能变化）';
end;

{ ------------------------------------------------------------------ API sources }

procedure RunGitHub(const Query: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string);
var
  Resp: THttpResponse;
  D: TJSONData;
  Root, Item: TJSONObject;
  Arr: TJSONArray;
  I, N: Integer;
  Hdrs: array of string;
  Stars: Int64;
  Found: Boolean;
  Snip, Lang: string;
begin
  Items := nil;
  Err := '';
  SetLength(Hdrs, 2);
  Hdrs[0] := 'Accept: application/vnd.github+json';
  Hdrs[1] := 'X-GitHub-Api-Version: 2022-11-28';
  if Trim(Cfg.GithubToken) <> '' then
  begin
    SetLength(Hdrs, 3);
    Hdrs[2] := 'Authorization: Bearer ' + Trim(Cfg.GithubToken);
  end;
  Resp := HttpGet('https://api.github.com/search/repositories?q=' + UrlEncode(Query, True) +
    '&per_page=' + IntToStr(Max(1, Min(30, Limit))) + '&sort=best-match', Hdrs, Cfg.TimeoutSec * 1000);
  if not ParseJsonBody(Resp, D, Err) then Exit;
  try
    if not (D is TJSONObject) then begin Err := 'GitHub 响应结构异常'; Exit; end;
    Root := TJSONObject(D);
    if not (Root.Find('items') is TJSONArray) then Exit;
    Arr := TJSONArray(Root.Find('items'));
    N := Min(Arr.Count, Limit);
    for I := 0 to N - 1 do
    begin
      if not (Arr.Items[I] is TJSONObject) then Continue;
      Item := TJSONObject(Arr.Items[I]);
      Snip := JObjStr(Item, 'description');
      Stars := JObjInt(Item, 'stargazers_count', Found);
      if Found then
      begin
        if Snip <> '' then Snip := Snip + ' · ';
        Snip := Snip + '★' + IntToStr(Stars);
      end;
      Lang := JObjStr(Item, 'language');
      if Lang <> '' then Snip := Snip + ' · ' + Lang;
      AddItem(Items, JObjStr(Item, 'full_name'), JObjStr(Item, 'html_url'), Snip, 'github', 'api');
    end;
  finally
    D.Free;
  end;
end;

procedure RunArxiv(const Query: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string);
var
  Resp: THttpResponse;
  Xml, Terms, Part, Title, Summary, Link, Pub, Authors, G1, G2, Entry: string;
  Parts, Entries: TStringArray;
  I, EndPos, N: Integer;
begin
  Items := nil;
  Err := '';
  Parts := SplitWords(Query);
  Terms := '';
  for I := 0 to High(Parts) do
  begin
    Part := StringReplace(StringReplace(Parts[I], '"', '', [rfReplaceAll]), '\', '', [rfReplaceAll]);
    if Terms <> '' then Terms := Terms + ' AND ';
    Terms := Terms + 'all:"' + Part + '"';
  end;
  if Terms = '' then Terms := 'all:"' + Query + '"';
  Resp := HttpGet('https://export.arxiv.org/api/query?search_query=' + UrlEncode(Terms, True) +
    '&start=0&max_results=' + IntToStr(Max(1, Min(30, Limit))),
    ['Accept: application/atom+xml'], Cfg.TimeoutSec * 1000);
  if not Resp.OK then begin Err := Resp.Err; Exit; end;
  Xml := DecodeBodyText(Resp.Body, Resp.ContentType);
  if Resp.Status <> 200 then begin Err := 'arXiv API 返回 HTTP ' + IntToStr(Resp.Status); Exit; end;
  Entries := ReSplitAfter(Xml, '(?is)<entry\b');
  for I := 0 to High(Entries) do
  begin
    Entry := Entries[I];
    Title := '';
    if ReSearch('(?is)<title[^>]*>(.*?)</title>', Entry, G1, G2, EndPos) then Title := WsCollapse(HtmlUnescape(G1));
    Summary := '';
    if ReSearch('(?is)<summary[^>]*>(.*?)</summary>', Entry, G1, G2, EndPos) then Summary := WsCollapse(HtmlUnescape(G1));
    Link := '';
    if ReSearch('(?is)<id[^>]*>(.*?)</id>', Entry, G1, G2, EndPos) then Link := WsCollapse(G1);
    Pub := '';
    if ReSearch('(?is)<published[^>]*>(.*?)</published>', Entry, G1, G2, EndPos) then Pub := Copy(WsCollapse(G1), 1, 10);
    Authors := '';
    N := 0;
    Part := Entry;
    while (N < 3) and ReSearch('(?is)<name[^>]*>(.*?)</name>', Part, G1, G2, EndPos) do
    begin
      if Authors <> '' then Authors := Authors + ', ';
      Authors := Authors + WsCollapse(HtmlUnescape(G1));
      Part := Copy(Part, EndPos, MaxInt);
      Inc(N);
    end;
    if Authors <> '' then Summary := Authors + ' · ' + Pub + ' · ' + Copy(Summary, 1, 400)
    else Summary := Copy(Summary, 1, 400);
    if Title <> '' then AddItem(Items, Title, Link, Summary, 'arxiv', 'api');
    if Length(Items) >= Limit then Break;
  end;
  if Length(Items) = 0 then Err := 'arXiv 未返回条目';
end;

procedure RunHackerNews(const Query: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string);
var
  Resp: THttpResponse;
  D: TJSONData;
  Root, Hit: TJSONObject;
  Arr: TJSONArray;
  I, N: Integer;
  Title, Url, ObjId, Snip: string;
  Pts, Cm: Int64;
  F1, F2: Boolean;
begin
  Items := nil;
  Err := '';
  Resp := HttpGet('https://hn.algolia.com/api/v1/search?query=' + UrlEncode(Query, True) +
    '&hitsPerPage=' + IntToStr(Max(1, Min(30, Limit))), ['Accept: application/json'], Cfg.TimeoutSec * 1000);
  if not ParseJsonBody(Resp, D, Err) then Exit;
  try
    if not (D is TJSONObject) then Exit;
    Root := TJSONObject(D);
    if not (Root.Find('hits') is TJSONArray) then Exit;
    Arr := TJSONArray(Root.Find('hits'));
    N := Min(Arr.Count, Limit);
    for I := 0 to N - 1 do
    begin
      if not (Arr.Items[I] is TJSONObject) then Continue;
      Hit := TJSONObject(Arr.Items[I]);
      Title := JObjStr(Hit, 'title');
      if Title = '' then Title := JObjStr(Hit, 'story_title');
      Url := JObjStr(Hit, 'url');
      if Url = '' then Url := JObjStr(Hit, 'story_url');
      ObjId := JObjStr(Hit, 'objectID');
      if (Url = '') and (ObjId <> '') then Url := 'https://news.ycombinator.com/item?id=' + ObjId;
      Snip := Copy(StripTagsFrag(JObjStr(Hit, 'comment_text')), 1, 220);
      Pts := JObjInt(Hit, 'points', F1);
      Cm := JObjInt(Hit, 'num_comments', F2);
      if F1 then Snip := WsCollapse(Snip + ' · ' + IntToStr(Pts) + ' points');
      if F2 then Snip := WsCollapse(Snip + ' · ' + IntToStr(Cm) + ' comments');
      if Url <> '' then AddItem(Items, Title, Url, Snip, 'hackernews', 'api');
    end;
  finally
    D.Free;
  end;
end;

procedure RunStackOverflow(const Query: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string);
var
  Resp: THttpResponse;
  D: TJSONData;
  Root, Item: TJSONObject;
  Arr, Tags: TJSONArray;
  I, N, J: Integer;
  Snip, TagStr, Title, Link: string;
  F1, F2: Boolean;
begin
  Items := nil;
  Err := '';
  Resp := HttpGet('https://api.stackexchange.com/2.3/search/advanced?order=desc&sort=relevance&q=' +
    UrlEncode(Query, True) + '&site=stackoverflow&pagesize=' + IntToStr(Max(1, Min(30, Limit))) +
    '&filter=default', ['Accept: application/json'], Cfg.TimeoutSec * 1000);
  if not ParseJsonBody(Resp, D, Err) then Exit;
  try
    if not (D is TJSONObject) then Exit;
    Root := TJSONObject(D);
    if not (Root.Find('items') is TJSONArray) then Exit;
    Arr := TJSONArray(Root.Find('items'));
    N := Min(Arr.Count, Limit);
    for I := 0 to N - 1 do
    begin
      if not (Arr.Items[I] is TJSONObject) then Continue;
      Item := TJSONObject(Arr.Items[I]);
      TagStr := '';
      if Item.Find('tags') is TJSONArray then
      begin
        Tags := TJSONArray(Item.Find('tags'));
        for J := 0 to Min(Tags.Count, 6) - 1 do
        begin
          if J > 0 then TagStr := TagStr + ',';
          TagStr := TagStr + Tags.Items[J].AsString;
        end;
      end;
      Snip := 'score=' + IntToStr(JObjInt(Item, 'score', F1)) + ' answers=' + IntToStr(JObjInt(Item, 'answer_count', F2));
      if TagStr <> '' then Snip := Snip + ' tags=' + TagStr;
      Title := JObjStr(Item, 'title');
      Link := JObjStr(Item, 'link');
      if Link <> '' then AddItem(Items, Title, Link, Snip, 'stackoverflow', 'api');
    end;
  finally
    D.Free;
  end;
end;

{ ------------------------------------------------------------------ magnet plugins }

function ExtractMagnetFromDetail(const Html: string): string;
var
  G1, G2: string;
  EndPos: Integer;
begin
  Result := '';
  if ReSearch('(?i)href="(magnet:\?[^"]+)"', Html, G1, G2, EndPos) then
    Result := Trim(HtmlUnescape(G1))
  else if ReSearch('(?i)(magnet:\?xt=urn:btih:[0-9A-Za-z]{32,40}[^"''<>\s]*)', Html, G1, G2, EndPos) then
    Result := Trim(HtmlUnescape(G1));
end;

function InfoHashOfMagnet(const Magnet: string): string;
var
  G1, G2: string;
  EndPos: Integer;
begin
  Result := '';
  if ReSearch('(?i)urn:btih:([0-9A-Za-z]{32,40})', Magnet, G1, G2, EndPos) then
    Result := UpperCase(G1);
end;

procedure RunLimeCore(const Query, SortSuffix, EngineTag: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string);
var
  Resp, Detail: THttpResponse;
  Html, Block, Path, Title, Added, Size, Seeds, Leech, G1, G2, G3, G4: string;
  Blocks: TStringArray;
  I, EndPos, DetailCount, RowCount: Integer;
  Mag: string;
begin
  Items := nil;
  Err := '';
  Resp := HttpGet(LIME_BASE + '/search/all/' + UrlEncode(Trim(Query)) + SortSuffix,
    ['Accept-Language: en-US,en;q=0.9'], Cfg.TimeoutSec * 1000);
  if not Resp.OK then begin Err := Resp.Err; Exit; end;
  Html := DecodeBodyText(Resp.Body, Resp.ContentType);
  if Resp.Status <> 200 then begin Err := 'LimeTorrents 返回 HTTP ' + IntToStr(Resp.Status); Exit; end;
  Blocks := ReSplitAfter(Html, '(?i)<div[^>]+class="tt-name"');
  for I := 0 to High(Blocks) do
  begin
    Block := Blocks[I];
    if not ReSearch('(?is)<a[^>]+href="(/[^"]+?-torrent-\d+\.html)"[^>]*>(.*?)</a>', Block, Path, Title, EndPos) then Continue;
    Path := Trim(HtmlUnescape(Path));
    Title := StripTagsFrag(Title);
    Added := ''; Size := ''; Seeds := '0'; Leech := '0';
    if ReSearch4('(?is)<td[^>]+class="tdnormal"[^>]*>(.*?)</td>\s*<td[^>]+class="tdnormal"[^>]*>(.*?)</td>\s*<td[^>]+class="tdseed"[^>]*>([\d,]+)</td>\s*<td[^>]+class="tdleech"[^>]*>([\d,]+)</td>',
      Block, G1, G2, G3, G4) then
    begin
      Added := StripTagsFrag(G1);
      Size := StripTagsFrag(G2);
      Seeds := G3;
      Leech := G4;
    end;
    AddItem(Items, Title, LIME_BASE + Path, '', EngineTag, 'magnet');
    Items[High(Items)].Size := Size;
    Items[High(Items)].InfoHash := '';  { filled after detail fetch }
    { store stats temporarily in Snippet }
    if Size <> '' then
      Items[High(Items)].Snippet := Size + ' · 种子 ' + Seeds + ' / 下载 ' + Leech + ' · ' + Added
    else
      Items[High(Items)].Snippet := '种子 ' + Seeds + ' / 下载 ' + Leech + ' · ' + Added;
    if Length(Items) >= Limit then Break;
  end;
  RowCount := Length(Items);
  if RowCount = 0 then Exit;
  DetailCount := Min(3, RowCount);
  for I := 0 to RowCount - 1 do
  begin
    if I < DetailCount then
    begin
      Detail := HttpGet(Items[I].Url, ['Accept-Language: en-US,en;q=0.9'], Cfg.FetchTimeoutSec * 1000);
      Mag := '';
      if Detail.OK and (Detail.Status = 200) then
        Mag := ExtractMagnetFromDetail(DecodeBodyText(Detail.Body, Detail.ContentType));
      if Mag <> '' then
      begin
        Items[I].Magnet := Mag;
        Items[I].InfoHash := InfoHashOfMagnet(Mag);
        Items[I].Snippet := Items[I].Snippet + ' · magnet ✓';
      end
      else
        Items[I].Snippet := Items[I].Snippet + ' · 未提取到 magnet（仅详情页）';
    end
    else
      Items[I].Snippet := Items[I].Snippet + ' · 仅详情页有 magnet';
  end;
end;

function MagnetTitle(const Magnet: string): string;
var
  G1, G2: string;
  EndPos: Integer;
begin
  Result := '';
  if ReSearch('(?i)[?&]dn=([^&]+)', Magnet, G1, G2, EndPos) then
    Result := WsCollapse(HtmlUnescape(UrlDecode(G1, False)));
end;

procedure RunLimeTorrents(const Query: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string);
begin
  RunLimeCore(Query, '/', 'limetorrents', Cfg, Limit, Items, Err);
end;

procedure RunMagnetMeta(const Query: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string);
begin
  { Live magnet mirror: LimeTorrents seeds-sorted list + detail-page magnet
    extraction. Public bt4g / btdig / solidtorrents mirrors are unreachable from
    mainland China networks, so the seeds-sorted LimeTorrents path is used as the
    always-available magnet aggregator. }
  RunLimeCore(Query, '/seeds/1/', 'magnet_meta', Cfg, Limit, Items, Err);
  if Err <> '' then
    Err := '磁力镜像（LimeTorrents 做种排序）：' + Err;
end;


{ ------------------------------------------------------------------ image plugins }

function ImgJsonStr(Obj: TJSONObject; const Key: string): string;
begin
  Result := '';
  if (Obj <> nil) and (Obj.Find(Key) <> nil) and (Obj.Find(Key).JSONType = jtString) then
    Result := Trim(Obj.Find(Key).AsString);
end;

function ImgJsonInt(Obj: TJSONObject; const Key: string): Integer;
begin
  Result := 0;
  if (Obj <> nil) and (Obj.Find(Key) <> nil) and (Obj.Find(Key).JSONType = jtNumber) then
    Result := Obj.Find(Key).AsInteger;
end;

procedure RunBaiduImage(const Query: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string);
var
  Url, Body, Q, Title, Src, Thumb, ObjUrl, Host, Snippet: string;
  Resp: THttpResponse;
  D: TJSONData;
  Root, It: TJSONObject;
  Arr: TJSONArray;
  I, W, H: Integer;
begin
  Items := nil;
  Err := '';
  Q := UrlEncode(Query, True);
  Url := 'https://image.baidu.com/search/acjson?tn=resultjson_com&ipn=rj&ct=201326592&is=&fp=result&fr=' +
    '&word=' + Q + '&queryWord=' + Q +
    '&cl=2&lm=-1&ie=utf-8&oe=utf-8&st=-1&z=&ic=0&hd=&latest=&copyright=&s=&se=&tab=&width=&height=&face=0' +
    '&istype=2&qc=&nc=1&expermode=&nojc=&isAsync=&pn=0&rn=' + IntToStr(Max(12, Min(30, Limit * 2))) + '&gsm=1e';
  Resp := HttpGet(Url, ['Accept: application/json, text/plain, */*',
    'Accept-Language: zh-CN,zh;q=0.9',
    'Referer: https://image.baidu.com/search/index?tn=baiduimage'],
    Cfg.TimeoutSec * 1000, 2500000);
  if not Resp.OK then begin Err := Resp.Err; Exit; end;
  Body := DecodeBodyText(Resp.Body, Resp.ContentType);
  if Resp.Status <> 200 then begin Err := '百度图片返回 HTTP ' + IntToStr(Resp.Status); Exit; end;
  D := nil;
  try
    D := GetJSON(Body);
  except
    D := nil;
  end;
  if D = nil then begin Err := '百度图片返回内容无法解析'; Exit; end;
  try
    if not (D is TJSONObject) then begin Err := '百度图片返回格式异常'; Exit; end;
    Root := TJSONObject(D);
    if Root.Find('antiFlag') <> nil then
    begin
      Err := '百度图片拒绝访问（触发限流，可稍后重试或改用必应图片）';
      Exit;
    end;
    if not (Root.Find('data') is TJSONArray) then begin Err := '百度图片响应缺少 data'; Exit; end;
    Arr := TJSONArray(Root.Find('data'));
    for I := 0 to Arr.Count - 1 do
    begin
      if not (Arr.Items[I] is TJSONObject) then Continue;
      It := TJSONObject(Arr.Items[I]);
      Thumb := ImgJsonStr(It, 'thumbURL');
      if Thumb = '' then Thumb := ImgJsonStr(It, 'middleURL');
      if Thumb = '' then Continue;
      Title := StripTagsFrag(HtmlUnescape(ImgJsonStr(It, 'fromPageTitleEnc')));
      if Title = '' then Title := StripTagsFrag(HtmlUnescape(ImgJsonStr(It, 'title')));
      Src := ImgJsonStr(It, 'fromURLHost');
      if Copy(Src, 1, 4) <> 'http' then
      begin
        ObjUrl := ImgJsonStr(It, 'hoverURL');
        if Copy(ObjUrl, 1, 4) = 'http' then Src := ObjUrl
        else Src := Thumb;
      end;
      ObjUrl := ImgJsonStr(It, 'middleURL');
      if ObjUrl = '' then ObjUrl := ImgJsonStr(It, 'hoverURL');
      Host := HostOf(Src);
      W := ImgJsonInt(It, 'width');
      H := ImgJsonInt(It, 'height');
      Snippet := '图片';
      if (W > 0) and (H > 0) then Snippet := Snippet + ' · ' + IntToStr(W) + '×' + IntToStr(H);
      if Host <> '' then Snippet := Snippet + ' · 来源 ' + Host;
      if Title = '' then Title := '百度图片 · ' + Host;
      AddItem(Items, Title, Src, Snippet, 'baidu_image', 'image', '', '', '', Thumb);
      if Length(Items) >= Limit then Break;
    end;
  finally
    D.Free;
  end;
end;

procedure RunBingImage(const Query: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string);
var
  Resp: THttpResponse;
  Html, Raw, Title, Src, Thumb, PageUrl, Desc, Snippet, Host: string;
  RE: TRegExpr;
  D: TJSONData;
  Obj: TJSONObject;
  Count: Integer;
begin
  Items := nil;
  Err := '';
  Resp := HttpGet('https://cn.bing.com/images/async?q=' + UrlEncode(Query, True) +
    '&first=0&count=' + IntToStr(Max(10, Min(35, Limit * 2))) + '&mmasync=1&mkt=zh-CN',
    ['Accept-Language: zh-CN,zh;q=0.9,en;q=0.8', 'Referer: https://cn.bing.com/images/search'],
    Cfg.TimeoutSec * 1000, 2500000);
  if not Resp.OK then begin Err := Resp.Err; Exit; end;
  Html := DecodeBodyText(Resp.Body, Resp.ContentType);
  if Resp.Status <> 200 then begin Err := '必应图片返回 HTTP ' + IntToStr(Resp.Status); Exit; end;
  RE := TRegExpr.Create('\bm="([^"]+)"');
  try
    RE.ModifierI := False;
    Count := 0;
    if RE.Exec(Html) then
    repeat
      Raw := HtmlUnescape(RE.Match[1]);
      D := nil;
      try
        try
          D := GetJSON(Raw);
        except
          D := nil;
        end;
        if (D = nil) or (not (D is TJSONObject)) then Continue;
        Obj := TJSONObject(D);
        Src := ImgJsonStr(Obj, 'murl');
        Thumb := ImgJsonStr(Obj, 'turl');
        PageUrl := ImgJsonStr(Obj, 'purl');
        Title := ImgJsonStr(Obj, 't');
        Desc := ImgJsonStr(Obj, 'desc');
        if Src = '' then Continue;
        if PageUrl = '' then PageUrl := Src;
        if Title = '' then Title := Desc;
        Host := HostOf(PageUrl);
        Snippet := '图片';
        if Desc <> '' then Snippet := Snippet + ' · ' + Utf8Clip(Desc, 120);
        if Host <> '' then Snippet := Snippet + ' · 来源 ' + Host;
        if Title = '' then Title := '必应图片 · ' + Host;
        AddItem(Items, Title, PageUrl, Snippet, 'bing_image', 'image', '', '', '', Thumb);
        Inc(Count);
      finally
        D.Free;
      end;
      if Count >= Limit then Break;
    until not RE.ExecNext;
  finally
    RE.Free;
  end;
  if Length(Items) = 0 then Err := '必应图片未解析到结果';
end;

function MakeMultipartField(const Boundary, Name, Value: string): string;
begin
  Result := '--' + Boundary + #13#10 +
    'Content-Disposition: form-data; name="' + Name + '"' + #13#10 + #13#10 +
    Value + #13#10;
end;

function MakeMultipartFile(const Boundary, Name, FileName, Mime: string;
  const Data: RawByteString): RawByteString;
begin
  Result := '--' + Boundary + #13#10 +
    'Content-Disposition: form-data; name="' + Name + '"; filename="' + FileName + '"' + #13#10 +
    'Content-Type: ' + Mime + #13#10 + #13#10;
  Result := Result + Data + #13#10;
end;

function ReadBinaryFile(const FileName: string; out Data: RawByteString; out Err: string): Boolean;
var
  FS: TFileStream;
begin
  Result := False;
  Data := '';
  Err := '';
  if not FileExists(FileName) then begin Err := '图片文件不存在'; Exit; end;
  try
    FS := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    try
      SetLength(Data, FS.Size);
      if FS.Size > 0 then FS.ReadBuffer(Data[1], FS.Size);
    finally
      FS.Free;
    end;
    Result := Length(Data) > 0;
    if not Result then Err := '图片文件为空';
  except
    on E: Exception do Err := '读取图片失败：' + E.Message;
  end;
end;

function ExtractBracketArray(const Html: string; const Marker: string): string;
var
  P, StartP, I, Depth, N: Integer;
  InStr, Esc: Boolean;
  C: Char;
begin
  Result := '';
  I := Pos(Marker, Html);
  if I <= 0 then Exit;
  P := Pos('[', Copy(Html, I, MaxInt));
  if P <= 0 then Exit;
  StartP := I + P - 1;
  P := StartP;
  Depth := 0;
  InStr := False;
  Esc := False;
  N := Length(Html);
  while P <= N do
  begin
    C := Html[P];
    if InStr then
    begin
      if Esc then Esc := False
      else if C = '\' then Esc := True
      else if C = '"' then InStr := False;
    end
    else
    begin
      if C = '"' then InStr := True
      else if C = '[' then Inc(Depth)
      else if C = ']' then
      begin
        Dec(Depth);
        if Depth = 0 then
        begin
          Result := Copy(Html, StartP, P - StartP + 1);
          Exit;
        end;
      end;
    end;
    Inc(P);
  end;
end;

procedure RunBaiduShitu(const Query, ImagePath: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string);
var
  Data: RawByteString;
  Boundary, Mime, FileName, Body, UploadUrl, ResultUrl, Page, CardJson, FirstUrl, AjaxBody: string;
  Resp, Resp2, Resp3: THttpResponse;
  D, D2, D3: TJSONData;
  Root, It, Tpl, DataObj, CardObj: TJSONObject;
  Arr, List: TJSONArray;
  I, J, N: Integer;
  UrlStr, Thumb, Title, Snippet, Host, W, H: string;
begin
  Items := nil;
  Err := '';
  if Trim(ImagePath) = '' then
  begin
    Err := '未提供图片（以图搜图插件需要先选图）';
    Exit;
  end;
  if not ReadBinaryFile(ImagePath, Data, Err) then Exit;
  FileName := ExtractFileName(ImagePath);
  Mime := 'image/jpeg';
  if LowerCase(ExtractFileExt(FileName)) = '.png' then Mime := 'image/png';
  Boundary := '----ZSearchStudioBoundary' + IntToHex(GetTickCount64, 12);
  Body := MakeMultipartFile(Boundary, 'image', FileName, Mime, Data) +
    MakeMultipartField(Boundary, 'tn', 'pc') +
    MakeMultipartField(Boundary, 'from', 'pc') +
    MakeMultipartField(Boundary, 'image_source', 'PC_UPLOAD_SEARCH_FILE') +
    MakeMultipartField(Boundary, 'range', '{"page_from": "searchResult"}') +
    '--' + Boundary + '--' + #13#10;
  UploadUrl := 'https://graph.baidu.com/upload?uptime=' + IntToStr(GetTickCount64);
  Resp := HttpPostRaw(UploadUrl, Body, 'multipart/form-data; boundary=' + Boundary,
    ['Accept: application/json, text/plain, */*',
     'Accept-Language: zh-CN,zh;q=0.9',
     'Referer: https://graph.baidu.com/pcpage/index?tpl_from=pc',
     'Origin: https://graph.baidu.com',
     'Acs-Token: '],
    Max(Cfg.TimeoutSec, 30) * 1000, 1000000);
  if not Resp.OK then begin Err := '百度识图上传失败：' + Resp.Err; Exit; end;
  UploadUrl := DecodeBodyText(Resp.Body, Resp.ContentType);
  if Resp.Status <> 200 then begin Err := '百度识图返回 HTTP ' + IntToStr(Resp.Status); Exit; end;
  D := nil;
  try
    D := GetJSON(UploadUrl);
  except
    D := nil;
  end;
  if D = nil then begin Err := '百度识图上传响应无法解析'; Exit; end;
  ResultUrl := '';
  try
    if not (D is TJSONObject) then begin Err := '百度识图上传响应格式异常'; Exit; end;
    Root := TJSONObject(D);
    if ImgJsonInt(Root, 'status') <> 0 then
    begin
      Err := '百度识图拒绝上传：' + ImgJsonStr(Root, 'msg');
      Exit;
    end;
    if Root.Find('data') is TJSONObject then
      ResultUrl := ImgJsonStr(TJSONObject(Root.Find('data')), 'url');
  finally
    D.Free;
  end;
  if ResultUrl = '' then begin Err := '百度识图未返回结果页链接'; Exit; end;
  ResultUrl := HtmlUnescape(ResultUrl);
  AddItem(Items, '百度识图：以图搜图结果页', ResultUrl,
    '已上传图片到百度识图，可打开结果页查看识别结果、相似图片与来源。', 'baidu_shitu', 'image');
  { Fetch result page to discover the similar-image AJAX endpoint and product card. }
  Resp2 := HttpGet(ResultUrl, ['Accept-Language: zh-CN,zh;q=0.9',
    'Referer: https://graph.baidu.com/pcpage/index?tpl_from=pc'],
    Max(Cfg.TimeoutSec, 25) * 1000, 2500000);
  FirstUrl := '';
  if Resp2.OK and (Resp2.Status = 200) then
  begin
    Page := DecodeBodyText(Resp2.Body, Resp2.ContentType);
    CardJson := ExtractBracketArray(Page, 'window.cardData');
    if CardJson <> '' then
    begin
      D2 := nil;
      try
        D2 := GetJSON(CardJson);
      except
        D2 := nil;
      end;
      if (D2 <> nil) and (D2 is TJSONArray) then
      begin
        Arr := TJSONArray(D2);
        for I := 0 to Arr.Count - 1 do
        begin
          if not (Arr.Items[I] is TJSONObject) then Continue;
          CardObj := TJSONObject(Arr.Items[I]);
          if (ImgJsonStr(CardObj, 'cardName') = 'simipic') and (CardObj.Find('tplData') is TJSONObject) then
          begin
            Tpl := TJSONObject(CardObj.Find('tplData'));
            FirstUrl := HtmlUnescape(ImgJsonStr(Tpl, 'firstUrl'));
          end
          else if (ImgJsonStr(CardObj, 'cardName') = 'product') and (CardObj.Find('tplData') is TJSONObject) then
          begin
            Tpl := TJSONObject(CardObj.Find('tplData'));
            if Tpl.Find('list') is TJSONArray then
            begin
              List := TJSONArray(Tpl.Find('list'));
              N := 0;
              for J := 0 to List.Count - 1 do
              begin
                if not (List.Items[J] is TJSONObject) then Continue;
                It := TJSONObject(List.Items[J]);
                Title := HtmlUnescape(ImgJsonStr(It, 'desc'));
                UrlStr := HtmlUnescape(ImgJsonStr(It, 'buyurl'));
                Thumb := HtmlUnescape(ImgJsonStr(It, 'imgurl'));
                if (Title = '') or (UrlStr = '') then Continue;
                Snippet := '同款商品 · ' + ImgJsonStr(It, 'source');
                if ImgJsonStr(It, 'text') <> '' then Snippet := Snippet + ' · ' + ImgJsonStr(It, 'text');
                AddItem(Items, Title, UrlStr, Snippet, 'baidu_shitu', 'image', '', '', '', Thumb);
                Inc(N);
                if N >= 3 then Break;
              end;
            end;
          end;
        end;
      end;
      D2.Free;
    end;
  end;
  if FirstUrl = '' then Exit;
  Resp3 := HttpGet(FirstUrl, ['Accept: application/json, text/plain, */*',
    'Accept-Language: zh-CN,zh;q=0.9', 'Referer: ' + ResultUrl],
    Max(Cfg.TimeoutSec, 25) * 1000, 2500000);
  if not (Resp3.OK and (Resp3.Status = 200)) then Exit;
  AjaxBody := DecodeBodyText(Resp3.Body, Resp3.ContentType);
  D3 := nil;
  try
    D3 := GetJSON(AjaxBody);
  except
    D3 := nil;
  end;
  if D3 = nil then Exit;
  try
    if not (D3 is TJSONObject) then Exit;
    DataObj := TJSONObject(D3).Find('data') as TJSONObject;
    if (DataObj = nil) or (not (DataObj.Find('list') is TJSONArray)) then Exit;
    List := TJSONArray(DataObj.Find('list'));
    N := 0;
    for I := 0 to List.Count - 1 do
    begin
      if not (List.Items[I] is TJSONObject) then Continue;
      It := TJSONObject(List.Items[I]);
      UrlStr := HtmlUnescape(ImgJsonStr(It, 'fromUrl'));
      Thumb := HtmlUnescape(ImgJsonStr(It, 'thumbUrl'));
      if UrlStr = '' then UrlStr := HtmlUnescape(ImgJsonStr(It, 'objUrl'));
      if UrlStr = '' then UrlStr := Thumb;
      if UrlStr = '' then Continue;
      Host := HostOf(UrlStr);
      Inc(N);
      Title := '百度识图相似图片 #' + IntToStr(N);
      if Host <> '' then Title := Title + ' · ' + Host;
      W := IntToStr(ImgJsonInt(It, 'width'));
      H := IntToStr(ImgJsonInt(It, 'height'));
      Snippet := '相似图片';
      if (W <> '0') and (H <> '0') then Snippet := Snippet + ' · ' + W + '×' + H;
      if Host <> '' then Snippet := Snippet + ' · 来源 ' + Host;
      AddItem(Items, Title, UrlStr, Snippet, 'baidu_shitu', 'image', '', '', '', Thumb);
      if Length(Items) - 1 >= Limit then Break;
    end;
  finally
    D3.Free;
  end;
end;

{ ------------------------------------------------------------------ dispatch }

function RunEngine(const Name, Query: string; const Cfg: TSearchConfig; Limit: Integer;
  out Items: TSearchItemArray; out Err: string; const ImagePath: string = ''): Boolean;
var
  N: string;
begin
  Items := nil;
  Err := '';
  N := LowerCase(Trim(Name));
  try
    if N = 'bing' then RunBing(Query, Cfg, Limit, Items, Err)
    else if N = 'so360' then RunSo360(Query, Cfg, Limit, Items, Err)
    else if N = 'quark' then RunQuark(Query, Cfg, Limit, Items, Err)
    else if N = 'baidu' then RunBaidu(Query, Cfg, Limit, Items, Err)
    else if N = 'duckduckgo' then RunDuckDuckGo(Query, Cfg, Limit, Items, Err)
    else if N = 'github' then RunGitHub(Query, Cfg, Limit, Items, Err)
    else if N = 'arxiv' then RunArxiv(Query, Cfg, Limit, Items, Err)
    else if N = 'hackernews' then RunHackerNews(Query, Cfg, Limit, Items, Err)
    else if N = 'stackoverflow' then RunStackOverflow(Query, Cfg, Limit, Items, Err)
    else if N = 'limetorrents' then RunLimeTorrents(Query, Cfg, Limit, Items, Err)
    else if N = 'magnet_meta' then RunMagnetMeta(Query, Cfg, Limit, Items, Err)
    else if N = 'baidu_image' then RunBaiduImage(Query, Cfg, Limit, Items, Err)
    else if N = 'bing_image' then RunBingImage(Query, Cfg, Limit, Items, Err)
    else if N = 'baidu_shitu' then RunBaiduShitu(Query, ImagePath, Cfg, Limit, Items, Err)
    else
    begin
      Err := '未知插件：' + Name;
      Exit(False);
    end;
  except
    on E: Exception do
    begin
      Err := E.ClassName + ': ' + E.Message;
      Exit(False);
    end;
  end;
  Result := Err = '';
  if (not Result) and (Length(Items) > 0) then Result := True;
end;

end.