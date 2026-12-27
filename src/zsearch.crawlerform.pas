unit ZSearch.CrawlerForm;

{ Z-series crawler conditions dialog for ZSearch Studio: master switch, per-crawler
  toggles, crawl depth (1–2), max pages, timeout, download verification and optional
  crawler suite / Python paths. Layout lives in zsearch.crawlerform.lfm. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, StdCtrls, ExtCtrls, Dialogs,
  ZSearch.Types, ZSearch.Crawlers, ZSearch.Theme, ZSearch.UI;

type
  TCrawlerForm = class(TForm)
    LblTitle: TLabel;
    LblSub: TLabel;
    ChkEnabled: TCheckBox;
    ChkCrawl: TCheckBox;
    ChkScrapling: TCheckBox;
    ChkTrafilatura: TCheckBox;
    ChkYtDlp: TCheckBox;
    ChkColly: TCheckBox;
    ChkKatana: TCheckBox;
    LblDepth: TLabel;
    EdDepth: TEdit;
    LblPages: TLabel;
    EdPages: TEdit;
    LblTimeout: TLabel;
    EdTimeout: TEdit;
    ChkDownloadProbe: TCheckBox;
    LblRoot: TLabel;
    EditRoot: TEdit;
    LblRootHint: TLabel;
    LblPython: TLabel;
    EditPython: TEdit;
    LblPythonHint: TLabel;
    BtnProbe: TZSButton;
    LblProbeResult: TLabel;
    BtnSave: TZSButton;
    BtnCancel: TZSButton;
    procedure FormCreate(Sender: TObject);
    procedure BtnProbeClick(Sender: TObject);
    procedure BtnSaveClick(Sender: TObject);
    procedure BtnCancelClick(Sender: TObject);
    procedure ChkEnabledChange(Sender: TObject);
  private
    FCfg: TSearchConfig;
    procedure LoadToUi;
    procedure UiToCfg(var C: TSearchConfig);
    function IntEdit(E: TEdit; Def, Lo, Hi: Integer): Integer;
  public
    property Cfg: TSearchConfig read FCfg write FCfg;
    procedure LoadFromCfg;
  end;

implementation

{$R *.lfm}

procedure TCrawlerForm.LoadFromCfg;
begin
  LoadToUi;
end;

function TCrawlerForm.IntEdit(E: TEdit; Def, Lo, Hi: Integer): Integer;
var
  V: Integer;
begin
  if not TryStrToInt(Trim(E.Text), V) then V := Def;
  Result := EnsureRange(V, Lo, Hi);
end;

procedure TCrawlerForm.LoadToUi;
begin
  ChkEnabled.Checked := FCfg.CrawlerEnabled;
  ChkCrawl.Checked := CrawlerEnabledInCfg(FCfg, 'zcrawl');
  ChkScrapling.Checked := CrawlerEnabledInCfg(FCfg, 'zscrapling');
  ChkTrafilatura.Checked := CrawlerEnabledInCfg(FCfg, 'ztrafilatura');
  ChkYtDlp.Checked := CrawlerEnabledInCfg(FCfg, 'zytdlp');
  ChkColly.Checked := CrawlerEnabledInCfg(FCfg, 'zcolly');
  ChkKatana.Checked := CrawlerEnabledInCfg(FCfg, 'zkatana');
  EdDepth.Text := IntToStr(FCfg.CrawlerDepth);
  EdPages.Text := IntToStr(FCfg.CrawlerMaxPages);
  EdTimeout.Text := IntToStr(FCfg.CrawlerTimeoutSec);
  ChkDownloadProbe.Checked := FCfg.CrawlerDownloadProbe;
  EditRoot.Text := FCfg.CrawlerRoot;
  EditPython.Text := FCfg.CrawlerPython;
  ChkEnabledChange(nil);
end;

procedure TCrawlerForm.UiToCfg(var C: TSearchConfig);
begin
  C.CrawlerEnabled := ChkEnabled.Checked;
  C.Crawlers := nil;
  if ChkCrawl.Checked then begin
    SetLength(C.Crawlers, Length(C.Crawlers) + 1); C.Crawlers[High(C.Crawlers)] := 'zcrawl';
  end;
  if ChkScrapling.Checked then begin
    SetLength(C.Crawlers, Length(C.Crawlers) + 1); C.Crawlers[High(C.Crawlers)] := 'zscrapling';
  end;
  if ChkTrafilatura.Checked then begin
    SetLength(C.Crawlers, Length(C.Crawlers) + 1); C.Crawlers[High(C.Crawlers)] := 'ztrafilatura';
  end;
  if ChkYtDlp.Checked then begin
    SetLength(C.Crawlers, Length(C.Crawlers) + 1); C.Crawlers[High(C.Crawlers)] := 'zytdlp';
  end;
  if ChkColly.Checked then begin
    SetLength(C.Crawlers, Length(C.Crawlers) + 1); C.Crawlers[High(C.Crawlers)] := 'zcolly';
  end;
  if ChkKatana.Checked then begin
    SetLength(C.Crawlers, Length(C.Crawlers) + 1); C.Crawlers[High(C.Crawlers)] := 'zkatana';
  end;
  C.CrawlerDepth := IntEdit(EdDepth, 2, 1, 2);
  C.CrawlerMaxPages := IntEdit(EdPages, 6, 2, 30);
  C.CrawlerTimeoutSec := IntEdit(EdTimeout, 20, 5, 90);
  C.CrawlerDownloadProbe := ChkDownloadProbe.Checked;
  C.CrawlerRoot := Trim(EditRoot.Text);
  C.CrawlerPython := Trim(EditPython.Text);
end;

procedure TCrawlerForm.ChkEnabledChange(Sender: TObject);
var
  On_: Boolean;
begin
  On_ := ChkEnabled.Checked;
  ChkCrawl.Enabled := On_;
  ChkScrapling.Enabled := On_;
  ChkTrafilatura.Enabled := On_;
  ChkYtDlp.Enabled := On_;
  ChkColly.Enabled := On_;
  ChkKatana.Enabled := On_;
  EdDepth.Enabled := On_;
  EdPages.Enabled := On_;
  EdTimeout.Enabled := On_;
  ChkDownloadProbe.Enabled := On_;
end;

procedure TCrawlerForm.FormCreate(Sender: TObject);
begin
  ApplyZSTheme(Self);
end;

procedure TCrawlerForm.BtnProbeClick(Sender: TObject);
var
  Tmp: TSearchConfig;
  Lines: TStringArray;
  Ok: Boolean;
  I: Integer;
  S: string;
begin
  UiToCfg(Tmp);
  LblProbeResult.Caption := '正在检测 Z 系爬虫环境…';
  Screen.Cursor := crHourGlass;
  Application.ProcessMessages;
  try
    ProbeCrawlers(Tmp, Lines, Ok);
  finally
    Screen.Cursor := crDefault;
  end;
  S := '';
  for I := 0 to High(Lines) do
  begin
    if S <> '' then S := S + #13#10;
    S := S + Lines[I];
  end;
  if Ok then S := '全部可用 ✓  ' + #13#10 + S;
  LblProbeResult.Caption := S;
end;

procedure TCrawlerForm.BtnSaveClick(Sender: TObject);
var
  C: TSearchConfig;
begin
  C := FCfg;
  UiToCfg(C);
  FCfg := C;
  try
    SaveConfig(FCfg);
  except
    on E: Exception do
    begin
      LblProbeResult.Caption := '保存失败：' + E.Message;
      Exit;
    end;
  end;
  ModalResult := mrOk;
end;

procedure TCrawlerForm.BtnCancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

end.