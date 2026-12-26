unit ZSearch.Wiki;

{ zWiki-LF knowledge-source bridge for ZSearch Studio.
  - Auto-probes a local Wiki (default http://127.0.0.1:8790) through /api/health.
  - Queries /api/search (FTS5 + LIKE fallback on the Wiki side) and maps hits to
    TSearchItem so the normal RRF / crawl / feedback-filter pipeline can consume them.
  - No Wiki dependency: when offline ZSearch simply continues with public engines. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, StrUtils, fpjson, jsonparser,
  ZSearch.Types, ZSearch.Http;

const
  WIKI_ENGINE = 'wiki';

function WikiBaseUrl(const Cfg: TSearchConfig): string;
function WikiUrlEncode(const S: string): string;
function WikiProbe(const BaseUrl: string; TimeoutMs: Integer; out Info: string): Boolean;
function SearchWiki(const BaseUrl, Query: string; Limit: Integer;
  out Items: TSearchItemArray; out Err: string): Boolean;

implementation

function TrimSlash(const S: string): string;
begin
  Result := Trim(S);
  while (Length(Result) > 0) and (Result[Length(Result)] = '/') do
    Delete(Result, Length(Result), 1);
end;

function WikiBaseUrl(const Cfg: TSearchConfig): string;
begin
  Result := TrimSlash(Cfg.WikiUrl);
  if Result = '' then Result := DEFAULT_WIKI_URL;
end;

function WikiUrlEncode(const S: string): string;
const
  HEX: array[0..15] of Char = '0123456789ABCDEF';
var
  I: Integer;
  B: Byte;
  C: Char;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    C := S[I];
    if C in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.', '~'] then
      Result := Result + C
    else
    begin
      B := Ord(C);
      Result := Result + '%' + HEX[B shr 4] + HEX[B and $0F];
    end;
  end;
end;

function JsonHasOk(const Text: string): Boolean;
var
  D: TJSONData;
begin
  Result := False;
  try
    D := GetJSON(Text);
    try
      if D is TJSONObject then
      begin
        if TJSONObject(D).Find('ok') is TJSONBoolean then
          Result := TJSONBoolean(TJSONObject(D).Find('ok')).AsBoolean
        else
          Result := Pos('"ok":true', StringReplace(Text, ' ', '', [rfReplaceAll])) > 0;
      end;
    finally
      D.Free;
    end;
  except
    Result := False;
  end;
end;

function WikiProbe(const BaseUrl: string; TimeoutMs: Integer; out Info: string): Boolean;
var
  R: THttpResponse;
  Text: string;
  D: TJSONData;
  Data, Root: TJSONObject;
  Ver: string;
  Pages, Docs: Integer;
begin
  Result := False;
  Info := '';
  if Trim(BaseUrl) = '' then Exit;
  try
    R := HttpGet(TrimSlash(BaseUrl) + '/api/health', ['Accept: application/json'],
      TimeoutMs, 65536);
  except
    Exit;
  end;
  if (not R.OK) or (R.Status <> 200) then Exit;
  Text := DecodeBodyText(R.Body, R.ContentType);
  if not JsonHasOk(Text) then Exit;
  Ver := '';
  Pages := -1;
  Docs := -1;
  try
    D := GetJSON(Text);
    try
      if D is TJSONObject then
      begin
        Root := TJSONObject(D);
        if Root.Find('data') is TJSONObject then
        begin
          Data := TJSONObject(Root.Find('data'));
          if Data.Find('version') is TJSONString then
            Ver := TJSONString(Data.Find('version')).AsString;
          if Data.Find('pages') is TJSONNumber then
            Pages := TJSONNumber(Data.Find('pages')).AsInteger;
          if Data.Find('documents_imported') is TJSONNumber then
            Docs := TJSONNumber(Data.Find('documents_imported')).AsInteger
          else if Data.Find('documents') is TJSONNumber then
            Docs := TJSONNumber(Data.Find('documents')).AsInteger;
        end;
      end;
    finally
      D.Free;
    end;
  except
    { health JSON shape may evolve; a 200 + ok already proves Wiki is online. }
  end;
  Info := 'zWiki-LF';
  if Ver <> '' then Info := Info + ' v' + Ver;
  if Pages >= 0 then Info := Info + Format('，页面 %d', [Pages]);
  if Docs >= 0 then Info := Info + Format('，已导入文档 %d', [Docs]);
  Result := True;
end;

function SearchWiki(const BaseUrl, Query: string; Limit: Integer;
  out Items: TSearchItemArray; out Err: string): Boolean;
var
  R: THttpResponse;
  Text, Url, Q: string;
  D: TJSONData;
  Root, Data: TJSONObject;
  Arr: TJSONArray;
  I, N: Integer;
  Obj: TJSONObject;
  It: TSearchItem;
  Slug, U, Snippet, Cat, TagStr: string;
  Tags: TJSONArray;
  T: Integer;
begin
  Result := False;
  Err := '';
  Items := nil;
  Q := Trim(Query);
  if Q = '' then
  begin
    Err := '空查询';
    Exit;
  end;
  if Limit < 1 then Limit := 8;
  if Trim(BaseUrl) = '' then
  begin
    Err := '未配置 Wiki 地址';
    Exit;
  end;
  Url := TrimSlash(BaseUrl) + '/api/search?q=' + WikiUrlEncode(Q) + '&limit=' + IntToStr(Limit);
  try
    R := HttpGet(Url, ['Accept: application/json'], 4000, 524288);
  except
    on E: Exception do
    begin
      Err := 'Wiki 请求异常：' + E.Message;
      Exit;
    end;
  end;
  if not R.OK then
  begin
    Err := 'Wiki 不可达（状态 ' + IntToStr(R.Status) + '）';
    Exit;
  end;
  Text := DecodeBodyText(R.Body, R.ContentType);
  try
    D := GetJSON(Text);
  except
    on E: Exception do
    begin
      Err := 'Wiki 返回非 JSON：' + E.Message;
      Exit;
    end;
  end;
  try
    if not (D is TJSONObject) then
    begin
      Err := 'Wiki 返回格式异常';
      Exit;
    end;
    Root := TJSONObject(D);
    Data := nil;
    if Root.Find('data') is TJSONObject then Data := TJSONObject(Root.Find('data'))
    else Data := Root;
    if not (Data.Find('results') is TJSONArray) then
    begin
      Err := 'Wiki 响应缺少 results';
      Exit;
    end;
    Arr := TJSONArray(Data.Find('results'));
    N := 0;
    for I := 0 to Arr.Count - 1 do
    begin
      if N >= Limit then Break;
      if not (Arr.Items[I] is TJSONObject) then Continue;
      Obj := TJSONObject(Arr.Items[I]);
      It := Default(TSearchItem);
      It.Title := '';
      if Obj.Find('title') is TJSONString then It.Title := Trim(TJSONString(Obj.Find('title')).AsString);
      Slug := '';
      if Obj.Find('slug') is TJSONString then Slug := Trim(TJSONString(Obj.Find('slug')).AsString);
      U := '';
      if Obj.Find('url') is TJSONString then U := Trim(TJSONString(Obj.Find('url')).AsString);
      if (U <> '') and (Copy(U, 1, 4) <> 'http') then
      begin
        U := StringReplace(U, '\', '/', [rfReplaceAll]);
        if Copy(U, 1, 1) <> '/' then U := '/' + U;
        U := TrimSlash(BaseUrl) + U;
      end;
      if (U = '') and (Slug <> '') then
        U := TrimSlash(BaseUrl) + '/wiki/' + Slug;
      if U = '' then Continue;
      if It.Title = '' then It.Title := Slug;
      if It.Title = '' then It.Title := U;
      Snippet := '';
      if Obj.Find('snippet') is TJSONString then Snippet := Trim(TJSONString(Obj.Find('snippet')).AsString);
      Cat := '';
      if Obj.Find('category') is TJSONString then Cat := Trim(TJSONString(Obj.Find('category')).AsString);
      TagStr := '';
      if Obj.Find('tags') is TJSONArray then
      begin
        Tags := TJSONArray(Obj.Find('tags'));
        for T := 0 to Tags.Count - 1 do
          if Tags.Items[T] is TJSONString then
          begin
            if TagStr <> '' then TagStr := TagStr + ' · ';
            TagStr := TagStr + TJSONString(Tags.Items[T]).AsString;
          end;
      end;

      It.Url := U;
      It.Snippet := Snippet;
      It.Engine := WIKI_ENGINE;
      It.Kind := 'api';
      It.Rank := N + 1;
      It.Cat := '文档';
      It.CatReason := '本机 zWiki-LF 知识源优先命中；';
      if Cat <> '' then It.CatReason := It.CatReason + '分类：' + Cat + '；';
      It.Matched := False;
      It.BlockReason := '';
      It.PageTitle := It.Title;
      It.ResultType := 'document';
      It.ResultTypeLabel := '本地 Wiki 文档';
      It.ViewHint := '点击在浏览器打开 zWiki-LF 页面';
      if TagStr <> '' then
        It.Excerpt := 'Wiki 标签：' + TagStr;
      Inc(N);
      SetLength(Items, N);
      Items[N - 1] := It;
    end;
    Result := True;
  finally
    D.Free;
  end;
end;

end.