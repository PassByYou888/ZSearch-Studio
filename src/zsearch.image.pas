unit ZSearch.Image;

{ AI image search support: send a prepared image to a local OpenAI-compatible
  vision model, decompose it into structured description + search keywords, and
  expose a background analyzer thread used by the main window. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Math, StrUtils, LazUTF8, fpjson, jsonparser, base64,
  ZSearch.Types, ZSearch.Http, ZSearch.Text;

type
  TAnalyzeResult = record
    Ok: Boolean;
    Summary: string;
    Subject: string;
    Scene: string;
    OCR: string;
    Style: string;
    Keywords: TStringArray;
    Queries: TStringArray;
    Raw: string;
    Error: string;
  end;

  TAnalyzeThread = class(TThread)
  private
    FCfg: TSearchConfig;
    FImagePath: string;
    FRes: TAnalyzeResult;
  protected
    procedure Execute; override;
  public
    constructor Create(const Cfg: TSearchConfig; const ImagePath: string);
    function ResultSnapshot: TAnalyzeResult;
  end;

function VisionSystemPrompt: string;
function VisionChatUrl(const Cfg: TSearchConfig): string;
function AnalyzeImage(const Cfg: TSearchConfig; const ImagePath: string;
  out Res: TAnalyzeResult): Boolean;
function ParseVisionAnalysis(const Raw: string; out Res: TAnalyzeResult): Boolean;
function AnalysisToText(const Res: TAnalyzeResult): string;
function AnalysisToContext(const Res: TAnalyzeResult): string;
function AnalysisKeywordsText(const Res: TAnalyzeResult): string;
function TestVisionModel(const Cfg: TSearchConfig; out Detail: string): Boolean;
function DiscoverVisionModel(const BaseUrl: string; out Ids: TStringArray): Boolean;

implementation

function VisionSystemPrompt: string;
begin
  Result :=
    '你是 ZSearch Studio 的视觉搜索分析器。用户上传一张图片，你要把图片拆解成可检索的文字与关键词，' +
    '帮助用户在网络上找到同款、出处、相似图片或相关资料。' +
    '只输出一个 JSON 对象，不要解释，不要 markdown 代码块。字段：' +
    '"summary": 一句话中文描述图片内容（60 字内）；' +
    '"subject": 主要对象/人物/物品（中文，尽量具体，含颜色、品牌或款式线索）；' +
    '"scene": 场景、环境或动作；' +
    '"ocr": 图中可辨认文字（没有则空字符串）；' +
    '"style": 风格、材质、颜色或品牌线索（看不出来就写“未知”）；' +
    '"keywords": 4-8 个中文搜索关键词数组；' +
    '"queries": 2-4 条互补的中文搜索检索式数组（用于找同款、出处、相似图或资料，自然口语，每条不超过 40 字）。';
end;

function CleanBaseUrl(const Base: string): string;
var
  B: string;
begin
  B := Trim(Base);
  while (Length(B) > 0) and (B[Length(B)] = '/') do Delete(B, Length(B), 1);
  Result := B;
end;

function ChatEndpoint(const Base: string): string;
var
  B: string;
begin
  B := CleanBaseUrl(Base);
  if Pos('/chat/completions', B) > 0 then Result := B
  else Result := B + '/chat/completions';
end;

function VisionBase(const Cfg: TSearchConfig): string;
begin
  Result := Trim(Cfg.VisionBaseUrl);
  if Result = '' then Result := Trim(Cfg.LocalBaseUrl);
  if Result = '' then Result := DEFAULT_VISION_URL;
end;

function VisionChatUrl(const Cfg: TSearchConfig): string;
begin
  Result := ChatEndpoint(VisionBase(Cfg));
end;

function StripFences(const S: string): string;
var
  T: string;
  P: Integer;
begin
  T := Trim(S);
  if Copy(T, 1, 3) = '```' then
  begin
    P := Pos(#10, T);
    if P > 0 then T := Copy(T, P + 1, MaxInt);
    P := RPos('```', T);
    if P > 0 then T := Copy(T, 1, P - 1);
  end;
  Result := Trim(T);
end;

function JStr(Obj: TJSONObject; const Key, Def: string): string;
var
  D: TJSONData;
begin
  Result := Def;
  if Obj = nil then Exit;
  D := Obj.Find(Key);
  if (D <> nil) and (D.JSONType = jtString) then Result := Trim(D.AsString);
end;

function JStrArray(Obj: TJSONObject; const Key: string): TStringArray;
var
  D: TJSONData;
  I: Integer;
  V: string;
begin
  Result := nil;
  if Obj = nil then Exit;
  D := Obj.Find(Key);
  if (D = nil) or (D.JSONType <> jtArray) then Exit;
  for I := 0 to D.Count - 1 do
  begin
    if D.Items[I].JSONType <> jtString then Continue;
    V := Trim(D.Items[I].AsString);
    if V = '' then Continue;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := V;
  end;
end;

procedure AddUniqueWord(var A: TStringArray; const S: string);
var
  I: Integer;
  V: string;
begin
  V := Trim(S);
  if V = '' then Exit;
  for I := 0 to High(A) do
    if SameText(A[I], V) then Exit;
  SetLength(A, Length(A) + 1);
  A[High(A)] := V;
end;

function ParseVisionAnalysis(const Raw: string; out Res: TAnalyzeResult): Boolean;
var
  Clean, Body, Tmp: string;
  D: TJSONData;
  Obj: TJSONObject;
  A: TStringArray;
  I: Integer;
begin
  Result := False;
  Res.Ok := False;
  Res.Error := '';
  Res.Summary := '';
  Res.Subject := '';
  Res.Scene := '';
  Res.OCR := '';
  Res.Style := '';
  Res.Keywords := nil;
  Res.Queries := nil;
  Res.Raw := Raw;
  Clean := StripFences(Raw);
  Body := '';
  I := Pos('{', Clean);
  if I > 0 then
  begin
    Body := Copy(Clean, I, MaxInt);
    I := RPos('}', Body);
    if I > 0 then Body := Copy(Body, 1, I);
  end;
  D := nil;
  if Body <> '' then
  begin
    try
      D := GetJSON(Body);
    except
      D := nil;
    end;
  end;
  if (D <> nil) and (D is TJSONObject) then
  begin
    Obj := TJSONObject(D);
    Res.Summary := JStr(Obj, 'summary', '');
    Res.Subject := JStr(Obj, 'subject', '');
    Res.Scene := JStr(Obj, 'scene', '');
    Res.OCR := JStr(Obj, 'ocr', '');
    Res.Style := JStr(Obj, 'style', '');
    Res.Keywords := JStrArray(Obj, 'keywords');
    Res.Queries := JStrArray(Obj, 'queries');
    Result := (Res.Summary <> '') or (Res.Subject <> '') or (Length(Res.Keywords) > 0);
    D.Free;
  end;
  { Fallback / repair: keep the analyzer usable even if the model replies in prose. }
  if (not Result) and (Clean <> '') and (Pos('[图片识别失败', Clean) = 0) then
  begin
    Res.Summary := Utf8Clip(WsCollapse(Clean), 160);
    Res.Subject := Utf8Clip(WsCollapse(Clean), 60);
    Result := Res.Summary <> '';
  end;
  if Res.Summary = '' then
  begin
    if Res.Subject <> '' then Res.Summary := Utf8Clip(Res.Subject + ' ' + Res.Scene, 120)
    else if Length(Res.Keywords) > 0 then Res.Summary := JoinWords(Res.Keywords, ' ')
    else if Length(Res.Queries) > 0 then Res.Summary := Res.Queries[0];
  end;
  if Res.Subject = '' then
  begin
    if Length(Res.Keywords) > 0 then Res.Subject := Res.Keywords[0]
    else Res.Subject := Res.Summary;
  end;
  if Length(Res.Keywords) = 0 then
  begin
    if Res.Subject <> '' then AddUniqueWord(Res.Keywords, Utf8Clip(Res.Subject, 30));
    A := SplitWords(Res.Scene);
    for I := 0 to High(A) do
      if UTF8Length(A[I]) >= 2 then AddUniqueWord(Res.Keywords, A[I]);
    if Res.Style <> '' then AddUniqueWord(Res.Keywords, Utf8Clip(Res.Style, 24));
    if Res.OCR <> '' then AddUniqueWord(Res.Keywords, Utf8Clip(Res.OCR, 24));
  end;
  if Length(Res.Queries) = 0 then
  begin
    if Res.Subject <> '' then
    begin
      Tmp := Res.Subject;
      if Res.Style <> '' then Tmp := Tmp + ' ' + Res.Style;
      AddUniqueWord(Res.Queries, Utf8Clip(Tmp, 40));
    end;
    if Res.Summary <> '' then AddUniqueWord(Res.Queries, Utf8Clip(Res.Summary, 40));
    if (Res.OCR <> '') and (Res.OCR <> Res.Subject) then
      AddUniqueWord(Res.Queries, Utf8Clip(Res.OCR, 40));
  end;
  if Length(Res.Queries) = 0 then
  begin
    SetLength(Res.Queries, 1);
    Res.Queries[0] := '相似图片';
  end;
  Res.Ok := Result;
end;

function AnalysisKeywordsText(const Res: TAnalyzeResult): string;
begin
  Result := JoinWords(Res.Keywords, ' · ');
end;

function AnalysisToText(const Res: TAnalyzeResult): string;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    L.Add('【AI 识图分析】');
    if Res.Summary <> '' then L.Add('内容：' + Res.Summary);
    if Res.Subject <> '' then L.Add('主体：' + Res.Subject);
    if Res.Scene <> '' then L.Add('场景：' + Res.Scene);
    if Res.OCR <> '' then L.Add('图中文字：' + Res.OCR);
    if Res.Style <> '' then L.Add('风格/线索：' + Res.Style);
    if Length(Res.Keywords) > 0 then L.Add('关键词：' + JoinWords(Res.Keywords, ' · '));
    if Length(Res.Queries) > 0 then L.Add('检索式：' + JoinWords(Res.Queries, ' | '));
    Result := Trim(L.Text);
  finally
    L.Free;
  end;
end;

function AnalysisToContext(const Res: TAnalyzeResult): string;
begin
  Result := '';
  if Res.Summary <> '' then Result := Result + '图片概述：' + Res.Summary + '；';
  if Res.Subject <> '' then Result := Result + '主要对象：' + Res.Subject + '；';
  if Res.Scene <> '' then Result := Result + '场景：' + Res.Scene + '；';
  if Res.OCR <> '' then Result := Result + '图中文字：' + Res.OCR + '；';
  if Res.Style <> '' then Result := Result + '风格线索：' + Res.Style + '；';
  if Length(Res.Keywords) > 0 then Result := Result + '关键词：' + JoinWords(Res.Keywords, '、');
end;

function DiscoverVisionModel(const BaseUrl: string; out Ids: TStringArray): Boolean;
var
  Resp: THttpResponse;
  Url, Body: string;
  D: TJSONData;
  I: Integer;
  Arr: TJSONArray;
  Obj: TJSONObject;
begin
  Result := False;
  Ids := nil;
  Url := CleanBaseUrl(BaseUrl);
  if Copy(Url, Length(Url) - 3, 4) = '/v1' then Url := Url + '/models'
  else Url := Url + '/models';
  Resp := HttpGet(Url, ['Accept: application/json'], 8000, 400000);
  if (not Resp.OK) or (Resp.Status <> 200) then Exit;
  Body := DecodeBodyText(Resp.Body, Resp.ContentType);
  D := nil;
  try
    D := GetJSON(Body);
  except
    D := nil;
  end;
  if D = nil then Exit;
  try
    if not (D is TJSONObject) then Exit;
    if not (TJSONObject(D).Find('data') is TJSONArray) then Exit;
    Arr := TJSONArray(TJSONObject(D).Find('data'));
    for I := 0 to Arr.Count - 1 do
    begin
      if not (Arr.Items[I] is TJSONObject) then Continue;
      Obj := TJSONObject(Arr.Items[I]);
      if Obj.Find('id') = nil then Continue;
      if Obj.Find('id').JSONType <> jtString then Continue;
      SetLength(Ids, Length(Ids) + 1);
      Ids[High(Ids)] := Obj.Find('id').AsString;
    end;
    Result := Length(Ids) > 0;
  finally
    D.Free;
  end;
end;

function PickVisionModel(const Prefer: string; const Ids: TStringArray): string;
var
  I: Integer;
  Low: string;
begin
  Result := '';
  if Prefer <> '' then
  begin
    for I := 0 to High(Ids) do
      if SameText(Ids[I], Prefer) then Exit(Ids[I]);
  end;
  for I := 0 to High(Ids) do
  begin
    Low := LowerCase(Ids[I]);
    if (Pos('vl', Low) > 0) or (Pos('vision', Low) > 0) or (Pos('omni', Low) > 0) then
      Exit(Ids[I]);
  end;
  if Prefer <> '' then Result := Prefer
  else if Length(Ids) > 0 then Result := Ids[0];
end;

function ReadFileAsString(const FileName: string; out Data: RawByteString; out Err: string): Boolean;
var
  FS: TFileStream;
begin
  Result := False;
  Err := '';
  Data := '';
  if not FileExists(FileName) then
  begin
    Err := '图片文件不存在';
    Exit;
  end;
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

function GuessMime(const FileName: string): string;
var
  Ext: string;
begin
  Ext := LowerCase(ExtractFileExt(FileName));
  if Ext = '.png' then Result := 'image/png'
  else if Ext = '.gif' then Result := 'image/gif'
  else if Ext = '.webp' then Result := 'image/webp'
  else if Ext = '.bmp' then Result := 'image/bmp'
  else Result := 'image/jpeg';
end;

function ExtractChatContent(const Resp: THttpResponse; out Content, Err: string): Boolean;
var
  D: TJSONData;
  Root, Choice, Msg: TJSONObject;
  Choices: TJSONArray;
  C: TJSONData;
  I: Integer;
begin
  Result := False;
  Content := '';
  Err := '';
  if not Resp.OK then begin Err := Resp.Err; Exit; end;
  if Resp.Status <> 200 then
  begin
    Err := 'HTTP ' + IntToStr(Resp.Status) + '：' + Utf8Clip(WsCollapse(DecodeBodyText(Resp.Body, Resp.ContentType)), 180);
    Exit;
  end;
  D := nil;
  try
    D := GetJSON(string(DecodeBodyText(Resp.Body, Resp.ContentType)));
  except
    on E: Exception do begin Err := '响应不是合法 JSON：' + E.Message; Exit; end;
  end;
  if D = nil then begin Err := '响应为空'; Exit; end;
  try
    if not (D is TJSONObject) then begin Err := '响应不是 JSON 对象'; Exit; end;
    Root := TJSONObject(D);
    if Root.Find('error') <> nil then
    begin
      Err := '模型报错：' + Utf8Clip(WsCollapse(Root.Find('error').AsJSON), 180);
      Exit;
    end;
    if not (Root.Find('choices') is TJSONArray) then begin Err := '响应缺少 choices'; Exit; end;
    Choices := TJSONArray(Root.Find('choices'));
    if Choices.Count = 0 then begin Err := '响应 choices 为空'; Exit; end;
    if not (Choices.Items[0] is TJSONObject) then Exit;
    Choice := TJSONObject(Choices.Items[0]);
    if not (Choice.Find('message') is TJSONObject) then begin Err := '响应缺少 message'; Exit; end;
    Msg := TJSONObject(Choice.Find('message'));
    C := Msg.Find('content');
    if C = nil then begin Err := '响应缺少 content'; Exit; end;
    if C.JSONType = jtString then Content := Trim(C.AsString)
    else if C.JSONType = jtArray then
    begin
      Content := '';
      for I := 0 to C.Count - 1 do
        if (C.Items[I] is TJSONObject) and (TJSONObject(C.Items[I]).Find('text') <> nil) then
          Content := Content + TJSONObject(C.Items[I]).Find('text').AsString;
      Content := Trim(Content);
    end;
    Result := Content <> '';
    if not Result then Err := '模型返回了空内容';
  finally
    D.Free;
  end;
end;

function CallVision(const Cfg: TSearchConfig; const Model, DataUrl: string;
  out Content, Err: string): THttpResponse;
var
  Body: TJSONObject;
  Msgs: TJSONArray;
  SysMsg, UserMsg, ImgUrl, ImgItem: TJSONObject;
  Contents: TJSONArray;
  Prompt: string;
begin
  Result.OK := False;
  Result.Status := 0;
  Result.Body := '';
  Result.ContentType := '';
  Result.Err := '';
  Content := '';
  Err := '';
  Prompt := '请分析这张图片，按要求只输出 JSON 对象。';
  Body := TJSONObject.Create;
  try
    Body.Add('model', TJSONString.Create(Model));
    Msgs := TJSONArray.Create;
    SysMsg := TJSONObject.Create;
    SysMsg.Add('role', TJSONString.Create('system'));
    SysMsg.Add('content', TJSONString.Create(VisionSystemPrompt));
    Msgs.Add(SysMsg);
    UserMsg := TJSONObject.Create;
    UserMsg.Add('role', TJSONString.Create('user'));
    Contents := TJSONArray.Create;
    ImgItem := TJSONObject.Create;
    ImgItem.Add('type', TJSONString.Create('text'));
    ImgItem.Add('text', TJSONString.Create(Prompt));
    Contents.Add(ImgItem);
    ImgItem := TJSONObject.Create;
    ImgItem.Add('type', TJSONString.Create('image_url'));
    ImgUrl := TJSONObject.Create;
    ImgUrl.Add('url', TJSONString.Create(DataUrl));
    ImgItem.Add('image_url', ImgUrl);
    Contents.Add(ImgItem);
    UserMsg.Add('content', Contents);
    Msgs.Add(UserMsg);
    Body.Add('messages', Msgs);
    Body.Add('max_tokens', 700);
    Body.Add('temperature', 0.2);
    Body.Add('stream', False);
    Result := HttpPostJson(VisionChatUrl(Cfg), Body.AsJSON, '',
      EnsureRange(Max(Cfg.TimeoutSec * 3, 90), 90, 240) * 1000, 2000000);
  finally
    Body.Free;
  end;
  if not ExtractChatContent(Result, Content, Err) then
  begin
    { keep returned Err inside Content? no: caller throws it away; re-evaluate below }
  end;
end;

function AnalyzeImage(const Cfg: TSearchConfig; const ImagePath: string;
  out Res: TAnalyzeResult): Boolean;
var
  Data: RawByteString;
  Err, Mime, DataUrl, Model, Content, ChatErr, RawErr: string;
  Resp: THttpResponse;
  Ids: TStringArray;
  Prefer, Picked: string;
begin
  Result := False;
  Res := Default(TAnalyzeResult);
  Res.Error := '';
  if not ReadFileAsString(ImagePath, Data, Err) then
  begin
    Res.Error := Err;
    Exit;
  end;
  if Length(Data) > 8 * 1024 * 1024 then
  begin
    Res.Error := '图片超过 8MB，请先缩小后再试';
    Exit;
  end;
  Mime := GuessMime(ImagePath);
  DataUrl := 'data:' + Mime + ';base64,' + EncodeStringBase64(Data);
  Prefer := Trim(Cfg.VisionModel);
  if Prefer = '' then Prefer := DEFAULT_VISION_MODEL;
  Model := Prefer;
  Resp := CallVision(Cfg, Model, DataUrl, Content, Err);
  RawErr := Err;
  { If the configured model id is not known, ask the server for available models once. }
  if (RawErr <> '') or (not Resp.OK) or (Resp.Status <> 200) then
  begin
    if DiscoverVisionModel(VisionBase(Cfg), Ids) then
    begin
      Picked := PickVisionModel(Prefer, Ids);
      if (Picked <> '') and (not SameText(Picked, Model)) then
      begin
        Model := Picked;
        Resp := CallVision(Cfg, Model, DataUrl, Content, RawErr);
      end
      else if RawErr = '' then
        RawErr := '视觉模型服务返回异常，请确认模型 ' + Prefer + ' 已加载';
    end;
  end;
  if RawErr <> '' then
  begin
    if (not Resp.OK) and (Err <> '') then RawErr := Err;
    Res.Error := '视觉模型不可用：' + RawErr +
      '（请在设置中检查视觉模型地址与模型名，或先用 Launcher 启动本地视觉模型）';
    Exit;
  end;
  ParseVisionAnalysis(Content, Res);
  Res.Ok := (Res.Summary <> '') or (Res.Subject <> '') or (Length(Res.Queries) > 0);
  if not Res.Ok then
  begin
    Res.Error := '视觉模型返回内容无法解析为识图结果';
    Exit;
  end;
  if Res.Queries[0] = '' then Res.Queries[0] := Res.Summary;
  Result := True;
end;

function TestVisionModel(const Cfg: TSearchConfig; out Detail: string): Boolean;
var
  Ids: TStringArray;
  Prefer, Picked: string;
  I: Integer;
begin
  Result := False;
  Detail := '';
  Prefer := Trim(Cfg.VisionModel);
  if Prefer = '' then Prefer := DEFAULT_VISION_MODEL;
  if not DiscoverVisionModel(VisionBase(Cfg), Ids) then
  begin
    Detail := '无法连接视觉模型地址：' + VisionChatUrl(Cfg);
    Exit;
  end;
  Picked := PickVisionModel(Prefer, Ids);
  for I := 0 to High(Ids) do
    if SameText(Ids[I], Prefer) then
    begin
      Detail := '视觉模型已就绪：' + Prefer;
      Exit(True);
    end;
  if (Picked <> '') and ((Pos('vl', LowerCase(Picked)) > 0) or (Pos('vision', LowerCase(Picked)) > 0) or (Pos('omni', LowerCase(Picked)) > 0)) then
  begin
    Detail := '已发现可用视觉模型：' + Picked + '（若模型名不一致可改为该名称）';
    Exit(True);
  end;
  Detail := '服务可连接，但没有发现视觉模型（检测到：' + JoinWords(Ids, '、') + '）';
end;

constructor TAnalyzeThread.Create(const Cfg: TSearchConfig; const ImagePath: string);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FCfg := Cfg;
  FImagePath := ImagePath;
  FRes := Default(TAnalyzeResult);
end;

procedure TAnalyzeThread.Execute;
begin
  try
    AnalyzeImage(FCfg, FImagePath, FRes);
  except
    on E: Exception do
    begin
      FRes.Error := '识图异常：' + E.Message;
      FRes.Ok := False;
    end;
  end;
end;

function TAnalyzeThread.ResultSnapshot: TAnalyzeResult;
begin
  Result := FRes;
end;

end.
