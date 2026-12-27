unit ZSearch.Crawlers;

{ Z-series crawler support for ZSearch Studio.
  The six Z-series crawlers (zCrawl / zScrapling / zTrafilatura / zYtDlp /
  zColly / zKatana) are orchestrated by core/zcrawler_bridge.py, which this unit
  launches as a one-shot child process. Results are merged back into the normal
  search pipeline as regular TSearchItem entries, so callers (Z-AgentChat, CLI
  and the GUI) never need to know which crawler ran. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Process, UTF8Process, Windows, fpjson, jsonparser,
  ZSearch.Types, ZSearch.Text;

const
  CRAWLER_COUNT = 6;
  CRAWLER_KEYS: array[0..CRAWLER_COUNT - 1] of string =
    ('zcrawl', 'zscrapling', 'ztrafilatura', 'zytdlp', 'zcolly', 'zkatana');
  CRAWLER_LABELS: array[0..CRAWLER_COUNT - 1] of string =
    ('zCrawl', 'zScrapling', 'zTrafilatura', 'zYtDlp', 'zColly', 'zKatana');
  CRAWLER_DESCS: array[0..CRAWLER_COUNT - 1] of string =
    ('Scrapy 深度抓取', 'Scrapling 页面抓取', 'Trafilatura 正文抽取',
     'yt-dlp 视频解析', 'gocolly 站内抓取', 'katana 链接/端点发现');
  DEFAULT_CRAWLERS_CSV = 'zcrawl,zscrapling,ztrafilatura,zytdlp,zcolly,zkatana';

type
  TCrawlerRunResult = record
    Ok: Boolean;
    Error: string;
    Target: string;
    PlanText: string;
    Logs: TStringArray;
    Stats: TStringArray;
    Items: TSearchItemArray;
  end;

  TCrawlerCancelCheck = function: Boolean of object;

function CrawlerIndex(const Key: string): Integer;
function CrawlerLabel(const Key: string): string;
function CrawlerEnabledInCfg(const Cfg: TSearchConfig; const Key: string): Boolean;
function CrawlerList(const Cfg: TSearchConfig): TStringArray;
function CrawlerPythonExe(const Cfg: TSearchConfig): string;
function CrawlerBridgePath: string;
procedure ProbeCrawlers(const Cfg: TSearchConfig; out Lines: TStringArray; out AllOk: Boolean);
function RunCrawlerBridge(const Cfg: TSearchConfig; const Query, IntentKey, Site: string;
  const ResultTypes: TStringArray; const Seeds: TSearchItemArray;
  CancelCheck: TCrawlerCancelCheck; out Res: TCrawlerRunResult): Boolean;

implementation

function CrawlerIndex(const Key: string): Integer;
var
  I: Integer;
begin
  for I := 0 to CRAWLER_COUNT - 1 do
    if SameText(Trim(Key), CRAWLER_KEYS[I]) then Exit(I);
  Result := -1;
end;

function CrawlerLabel(const Key: string): string;
var
  I: Integer;
begin
  I := CrawlerIndex(Key);
  if I >= 0 then Result := CRAWLER_LABELS[I]
  else Result := Key;
end;

function CrawlerEnabledInCfg(const Cfg: TSearchConfig; const Key: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Cfg.Crawlers) do
    if SameText(Trim(Cfg.Crawlers[I]), Trim(Key)) then Exit(True);
  Result := False;
end;

function CrawlerList(const Cfg: TSearchConfig): TStringArray;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to High(Cfg.Crawlers) do
    if CrawlerIndex(Cfg.Crawlers[I]) >= 0 then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := LowerCase(Trim(Cfg.Crawlers[I]));
    end;
end;

function ExeDir: string;
begin
  Result := ExtractFileDir(ExpandFileName(ParamStr(0)));
end;

function CrawlerBridgePath: string;
var
  Base: string;
  Cands: array[0..4] of string;
  I: Integer;
begin
  Base := ExeDir;
  Cands[0] := IncludeTrailingPathDelimiter(Base) + 'core' + PathDelim + 'zcrawler_bridge.py';
  Cands[1] := IncludeTrailingPathDelimiter(ExtractFileDir(Base)) + 'core' + PathDelim + 'zcrawler_bridge.py';
  Cands[2] := IncludeTrailingPathDelimiter(ExtractFileDir(ExtractFileDir(Base))) + 'core' + PathDelim + 'zcrawler_bridge.py';
  Cands[3] := IncludeTrailingPathDelimiter(ExtractFileDir(Base)) + 'app' + PathDelim + 'core' + PathDelim + 'zcrawler_bridge.py';
  Cands[4] := IncludeTrailingPathDelimiter(Base) + '..' + PathDelim + 'core' + PathDelim + 'zcrawler_bridge.py';
  for I := 0 to High(Cands) do
    if FileExists(ExpandFileName(Cands[I])) then Exit(ExpandFileName(Cands[I]));
  Result := ExpandFileName(Cands[1]);
end;

function CrawlerPythonExe(const Cfg: TSearchConfig): string;
var
  Base, P, EnvP: string;
  Cands: array[0..5] of string;
  I: Integer;
begin
  EnvP := Trim(SysUtils.GetEnvironmentVariable('ZSEARCH_CRAWLER_PYTHON'));
  Base := ExeDir;
  Cands[0] := Trim(Cfg.CrawlerPython);
  Cands[1] := EnvP;
  Cands[2] := IncludeTrailingPathDelimiter(Base) + 'runtime' + PathDelim + 'python' + PathDelim + 'python.exe';
  Cands[3] := IncludeTrailingPathDelimiter(ExtractFileDir(Base)) + 'runtime' + PathDelim + 'python' + PathDelim + 'python.exe';
  Cands[4] := IncludeTrailingPathDelimiter(ExtractFileDir(ExtractFileDir(Base))) + 'runtime' + PathDelim + 'python' + PathDelim + 'python.exe';
  Cands[5] := IncludeTrailingPathDelimiter(Base) + 'python' + PathDelim + 'python.exe';
  for I := 0 to High(Cands) do
  begin
    P := Trim(Cands[I]);
    if (P <> '') and FileExists(P) then Exit(P);
  end;
  Result := 'python';
end;

{ ------------------------------------------------------------------ json helpers }

function JStr(O: TJSONObject; const Name, Def: string): string;
var
  V: TJSONData;
begin
  Result := Def;
  if O = nil then Exit;
  V := O.Find(Name);
  if V is TJSONString then Result := V.AsString;
end;

function JBool(O: TJSONObject; const Name: string; Def: Boolean): Boolean;
var
  V: TJSONData;
begin
  Result := Def;
  if O = nil then Exit;
  V := O.Find(Name);
  if V is TJSONBoolean then Result := V.AsBoolean;
end;

function JInt(O: TJSONObject; const Name: string; Def: Integer): Integer;
var
  V: TJSONData;
begin
  Result := Def;
  if O = nil then Exit;
  V := O.Find(Name);
  if V is TJSONNumber then Result := V.AsInteger;
end;

procedure WriteUtf8File(const FileName, S: string);
var
  FS: TFileStream;
  U: UTF8String;
begin
  U := UTF8String(S);
  FS := TFileStream.Create(FileName, fmCreate);
  try
    if Length(U) > 0 then FS.WriteBuffer(U[1], Length(U));
  finally
    FS.Free;
  end;
end;

function ReadUtf8File(const FileName: string): string;
var
  FS: TFileStream;
  U: UTF8String;
begin
  Result := '';
  if not FileExists(FileName) then Exit;
  FS := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    SetLength(U, FS.Size);
    if FS.Size > 0 then FS.ReadBuffer(U[1], FS.Size);
  finally
    FS.Free;
  end;
  Result := string(U);
end;

{ ------------------------------------------------------------------ process runner }

function RunChild(const Exe: string; const Params: array of string; TimeoutMs: Integer;
  CancelCheck: TCrawlerCancelCheck): Integer;
var
  P: TProcessUTF8;
  I: Integer;
  T0: Int64;
begin
  Result := -1;
  P := TProcessUTF8.Create(nil);
  try
    P.Executable := Exe;
    for I := 0 to High(Params) do P.Parameters.Add(Params[I]);
    P.Options := [poNoConsole];
    try
      P.Active := True;
    except
      Result := -1;
      Exit;
    end;
    T0 := GetTickCount64;
    while P.Running do
    begin
      if Assigned(CancelCheck) and CancelCheck() then
      begin
        try
          P.Terminate(0);
        except
        end;
        Result := -2;
        Exit;
      end;
      if GetTickCount64 - T0 > QWord(TimeoutMs) then
      begin
        try
          P.Terminate(0);
        except
        end;
        Result := -3;
        Exit;
      end;
      Sleep(50);
    end;
    Result := P.ExitStatus;
  finally
    P.Free;
  end;
end;

{ ------------------------------------------------------------------ probe }

procedure ProbeCrawlers(const Cfg: TSearchConfig; out Lines: TStringArray; out AllOk: Boolean);
var
  Script, Py, OutFile, Txt, Err, Line: string;
  Code: Integer;
  D: TJSONData;
  Root, O: TJSONObject;
  Arr: TJSONArray;
  I: Integer;
  Avail: Boolean;
begin
  Lines := nil;
  AllOk := False;
  Script := CrawlerBridgePath;
  if not FileExists(Script) then
  begin
    SetLength(Lines, 1);
    Lines[0] := '找不到爬虫桥脚本：' + Script;
    Exit;
  end;
  Py := CrawlerPythonExe(Cfg);
  OutFile := IncludeTrailingPathDelimiter(GetTempDir) + Format('zsearch_crawl_probe_%d.json', [GetCurrentProcessId]);
  if FileExists(OutFile) then SysUtils.DeleteFile(OutFile);
  Code := RunChild(Py, ['-X', 'utf8', Script, '--probe', '--root', Trim(Cfg.CrawlerRoot), '--out', OutFile], 90000, nil);
  if Code = -1 then
  begin
    SetLength(Lines, 1);
    Lines[0] := '无法启动 Python（' + Py + '）；可在设置中填写 Python 路径或爬虫目录';
    Exit;
  end;
  Txt := ReadUtf8File(OutFile);
  try
    SysUtils.DeleteFile(OutFile);
  except
  end;
  if Trim(Txt) = '' then
  begin
    SetLength(Lines, 1);
    Lines[0] := '爬虫探测无输出（退出码 ' + IntToStr(Code) + '）';
    Exit;
  end;
  Err := '';
  D := nil;
  try
    try
      D := GetJSON(Txt);
    except
      on E: Exception do Err := E.Message;
    end;
    if not (D is TJSONObject) then
    begin
      SetLength(Lines, 1);
      Lines[0] := '爬虫探测输出无法解析：' + Err;
      Exit;
    end;
    Root := TJSONObject(D);
    Arr := Root.Find('crawlers') as TJSONArray;
    if Arr = nil then
    begin
      SetLength(Lines, 1);
      Lines[0] := '爬虫探测输出缺少 crawlers';
      Exit;
    end;
    Lines := nil;
    AllOk := True;
    for I := 0 to Arr.Count - 1 do
    begin
      if not (Arr.Items[I] is TJSONObject) then Continue;
      O := TJSONObject(Arr.Items[I]);
      Avail := JBool(O, 'available', False);
      Line := JStr(O, 'label', JStr(O, 'key', '?')) + '：';
      if Avail then Line := Line + '✓ 可用'
      else Line := Line + '✗ 不可用';
      if JStr(O, 'version', '') <> '' then
        Line := Line + '（' + JStr(O, 'version', '') + '）';
      if (not Avail) and (JStr(O, 'detail', '') <> '') then
        Line := Line + ' · ' + Copy(JStr(O, 'detail', ''), 1, 80);
      SetLength(Lines, Length(Lines) + 1);
      Lines[High(Lines)] := Line;
      if not Avail then AllOk := False;
    end;
    if JStr(Root, 'root', '') <> '' then
    begin
      SetLength(Lines, Length(Lines) + 1);
      Lines[High(Lines)] := '爬虫目录：' + JStr(Root, 'root', '');
    end;
  finally
    D.Free;
  end;
end;

{ ------------------------------------------------------------------ request builder }

function BuildRequestJson(const Cfg: TSearchConfig; const Query, IntentKey, Site: string;
  const ResultTypes: TStringArray; const Seeds: TSearchItemArray): string;
var
  Root, Opts, So: TJSONObject;
  Cr, Rt, SArr: TJSONArray;
  List: TStringArray;
  I, N: Integer;
begin
  Root := TJSONObject.Create;
  try
    Root.Add('query', TJSONString.Create(Query));
    Root.Add('intent', TJSONString.Create(IntentKey));

    Rt := TJSONArray.Create;
    for I := 0 to High(ResultTypes) do Rt.Add(TJSONString.Create(ResultTypes[I]));
    Root.Add('result_types', Rt);

    Root.Add('site', TJSONString.Create(Site));

    Cr := TJSONArray.Create;
    List := CrawlerList(Cfg);
    for I := 0 to High(List) do Cr.Add(TJSONString.Create(List[I]));
    Root.Add('crawlers', Cr);

    Opts := TJSONObject.Create;
    Opts.Add('depth', TJSONIntegerNumber.Create(EnsureRange(Cfg.CrawlerDepth, 1, 2)));
    Opts.Add('max_pages', TJSONIntegerNumber.Create(EnsureRange(Cfg.CrawlerMaxPages, 2, 30)));
    Opts.Add('timeout_s', TJSONIntegerNumber.Create(EnsureRange(Cfg.CrawlerTimeoutSec, 5, 90)));
    Opts.Add('download_probe', TJSONBoolean.Create(Cfg.CrawlerDownloadProbe));
    Opts.Add('crawler_root', TJSONString.Create(Trim(Cfg.CrawlerRoot)));
    Root.Add('options', Opts);

    SArr := TJSONArray.Create;
    N := 0;
    if Length(Seeds) > 0 then
      for I := 0 to High(Seeds) do
      begin
        if N >= 8 then Break;
        if (Seeds[I].Kind = 'image') or (Seeds[I].Kind = 'magnet') then Continue;
        if Copy(Trim(Seeds[I].Url), 1, 4) <> 'http' then Continue;
        So := TJSONObject.Create;
        So.Add('title', TJSONString.Create(Seeds[I].Title));
        So.Add('url', TJSONString.Create(Seeds[I].Url));
        So.Add('engine', TJSONString.Create(Seeds[I].Engine));
        So.Add('snippet', TJSONString.Create(Seeds[I].Snippet));
        SArr.Add(So);
        Inc(N);
      end;
    Root.Add('seeds', SArr);
    Result := Root.AsJSON;
  finally
    Root.Free;
  end;
end;

{ ------------------------------------------------------------------ result parser }

procedure ParseResult(const Txt: string; out Res: TCrawlerRunResult);
var
  D: TJSONData;
  Root, Plan, O: TJSONObject;
  Arr: TJSONArray;
  I: Integer;
  It: TSearchItem;
  Line, Note: string;
begin
  D := nil;
  try
    try
      D := GetJSON(Txt);
    except
      on E: Exception do
      begin
        Res.Error := '爬虫返回不是合法 JSON：' + E.Message;
        Exit;
      end;
    end;
    if not (D is TJSONObject) then
    begin
      Res.Error := '爬虫返回格式不正确';
      Exit;
    end;
    Root := TJSONObject(D);
    Res.Ok := JBool(Root, 'ok', False);
    Res.Error := JStr(Root, 'error', '');
    Res.Target := JStr(Root, 'target', '');
    Plan := Root.Find('plan') as TJSONObject;
    if Plan <> nil then Res.PlanText := JStr(Plan, 'strategy', '');

    Arr := Root.Find('logs') as TJSONArray;
    if Arr <> nil then
      for I := 0 to Arr.Count - 1 do
        if Arr.Items[I] is TJSONString then
        begin
          SetLength(Res.Logs, Length(Res.Logs) + 1);
          Res.Logs[High(Res.Logs)] := Arr.Items[I].AsString;
        end;

    Arr := Root.Find('stats') as TJSONArray;
    if Arr <> nil then
      for I := 0 to Arr.Count - 1 do
      begin
        if not (Arr.Items[I] is TJSONObject) then Continue;
        O := TJSONObject(Arr.Items[I]);
        Line := JStr(O, 'label', JStr(O, 'crawler', 'crawler')) + '：';
        if JBool(O, 'ok', True) then Line := Line + '✓'
        else Line := Line + '✗';
        Line := Line + ' ' + IntToStr(JInt(O, 'items', 0)) + ' 条 · ' +
          IntToStr(JInt(O, 'ms', 0)) + 'ms';
        Note := JStr(O, 'note', '');
        if Note <> '' then Line := Line + '（' + Copy(Note, 1, 80) + '）';
        SetLength(Res.Stats, Length(Res.Stats) + 1);
        Res.Stats[High(Res.Stats)] := Line;
      end;

    Arr := Root.Find('items') as TJSONArray;
    if Arr <> nil then
      for I := 0 to Arr.Count - 1 do
      begin
        if not (Arr.Items[I] is TJSONObject) then Continue;
        O := TJSONObject(Arr.Items[I]);
        It := Default(TSearchItem);
        It.Title := WsCollapse(JStr(O, 'title', ''));
        It.Url := Trim(JStr(O, 'url', ''));
        if It.Url = '' then Continue;
        if It.Title = '' then It.Title := It.Url;
        It.Snippet := WsCollapse(JStr(O, 'snippet', ''));
        It.Excerpt := WsCollapse(JStr(O, 'excerpt', ''));
        It.Engine := JStr(O, 'engine', 'crawler');
        It.Kind := JStr(O, 'kind', 'web');
        It.Magnet := JStr(O, 'magnet', '');
        It.InfoHash := JStr(O, 'infohash', '');
        It.Size := JStr(O, 'size', '');
        It.PageTitle := JStr(O, 'page_title', '');
        Note := JStr(O, 'download_note', '');
        Line := '爬虫[' + CrawlerLabel(It.Engine) + '] 第' + IntToStr(JInt(O, 'crawl_level', 1)) + '级';
        if Note <> '' then Line := Line + ' · ' + Note;
        It.CrawlNote := Line;
        if It.Kind = 'image' then It.ThumbUrl := It.Url;
        It.Matched := False;
        It.Score := 0;
        SetLength(Res.Items, Length(Res.Items) + 1);
        Res.Items[High(Res.Items)] := It;
      end;
  finally
    D.Free;
  end;
end;

{ ------------------------------------------------------------------ main entry }

function RunCrawlerBridge(const Cfg: TSearchConfig; const Query, IntentKey, Site: string;
  const ResultTypes: TStringArray; const Seeds: TSearchItemArray;
  CancelCheck: TCrawlerCancelCheck; out Res: TCrawlerRunResult): Boolean;
var
  Script, Py, ReqFile, OutFile, ReqJson, Txt, Err: string;
  List: TStringArray;
  Code, TimeoutMs: Integer;
  D: TJSONData;
  Root: TJSONObject;
begin
  Res := Default(TCrawlerRunResult);
  Result := False;
  List := CrawlerList(Cfg);
  if Length(List) = 0 then
  begin
    Res.Error := '未勾选任何爬虫';
    Exit;
  end;
  Script := CrawlerBridgePath;
  if not FileExists(Script) then
  begin
    Res.Error := '找不到爬虫桥脚本：' + Script;
    Exit;
  end;
  Py := CrawlerPythonExe(Cfg);
  ReqFile := IncludeTrailingPathDelimiter(GetTempDir) +
    Format('zsearch_crawl_req_%d_%d.json', [GetCurrentProcessId, GetTickCount64]);
  OutFile := IncludeTrailingPathDelimiter(GetTempDir) +
    Format('zsearch_crawl_out_%d_%d.json', [GetCurrentProcessId, GetTickCount64]);
  if FileExists(OutFile) then SysUtils.DeleteFile(OutFile);
  ReqJson := BuildRequestJson(Cfg, Query, IntentKey, Site, ResultTypes, Seeds);
  try
    WriteUtf8File(ReqFile, ReqJson);
    TimeoutMs := (EnsureRange(Cfg.CrawlerTimeoutSec, 5, 90) * 2 + 25) * 1000;
    Code := RunChild(Py, ['-X', 'utf8', Script, '--request', ReqFile, '--out', OutFile],
      TimeoutMs, CancelCheck);
    if Code = -2 then
    begin
      Res.Error := '已停止爬虫';
      Exit;
    end;
    if Code = -3 then
    begin
      Res.Error := Format('爬虫超时（%d 秒）', [TimeoutMs div 1000]);
      Exit;
    end;
    if Code = -1 then
    begin
      Res.Error := '无法启动 Python（' + Py + '）';
      Exit;
    end;
    Txt := ReadUtf8File(OutFile);
    if Trim(Txt) = '' then
    begin
      Res.Error := '爬虫桥无输出（退出码 ' + IntToStr(Code) + '）';
      Exit;
    end;
    Err := '';
    D := nil;
    try
      try
        D := GetJSON(Txt);
      except
        on E: Exception do Err := E.Message;
      end;
      if not (D is TJSONObject) then
      begin
        Res.Error := '爬虫桥返回不是 JSON：' + Err;
        Exit;
      end;
      Root := TJSONObject(D);
      if not JBool(Root, 'ok', False) then
      begin
        Res.Ok := False;
        Res.Error := JStr(Root, 'error', '爬虫桥返回失败');
        if Res.Error = '' then Res.Error := '爬虫桥返回失败';
      end else
        Res.Ok := True;
      D.Free;
      D := nil;
      ParseResult(Txt, Res);
      Result := Res.Ok;
    finally
      D.Free;
    end;
  finally
    try
      SysUtils.DeleteFile(ReqFile);
    except
    end;
    try
      SysUtils.DeleteFile(OutFile);
    except
    end;
  end;
end;

end.