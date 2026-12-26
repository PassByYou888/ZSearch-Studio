unit ZSearch.Theme;

{ Semantic light / dark palette for ZSearch Studio 1.3 (Ember & Slate visual language,
  shared with Z-AgentChat 3.1). Single source of truth for color tokens; no bare colors
  should be scattered in forms. All visible controls live in .lfm files; this unit only
  applies colors. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Windows, Graphics, Controls, Forms, StdCtrls, Grids, ComCtrls,
  ExtCtrls, CheckLst,
  ZSearch.Types;

type
  TZSPalette = record
    Light: Boolean;
    { surfaces }
    Bg, Surface, SurfaceAlt, SurfaceHover, Header, SidebarBg, StatusBg: TColor;
    Border, BorderStrong, GridLine: TColor;
    { text }
    Text, Muted, Subtle, StatusText: TColor;
    { brand & state }
    Accent, AccentHover, AccentSoft, AccentText: TColor;
    Success, Warning, Danger: TColor;
    { data visualisation / result states }
    RowMatchBg, RowMatchText, RowBlockBg, RowBlockText, SelectionBg: TColor;
    CardSelectedBg, CardSelectedBorder, BadgeBg, BadgeText: TColor;
    InputBg: TColor;
  end;

var
  GZSPalette: TZSPalette;

procedure SetZSTheme(ALight: Boolean);
function ZSThemeIsLight: Boolean;
procedure ApplyZSTheme(AForm: TCustomForm);
procedure SetLabelTone(ALabel: TLabel; AColor: TColor);
function CaptureControlClient(C: TWinControl; const FileName: string): Boolean;
function BlendColor(C1, C2: TColor; Ratio: Single): TColor;

implementation

function BlendColor(C1, C2: TColor; Ratio: Single): TColor;
var
  R1, G1, B1, R2, G2, B2: Byte;
  Col1, Col2: TColor;
begin
  if Ratio < 0 then Ratio := 0;
  if Ratio > 1 then Ratio := 1;
  Col1 := ColorToRGB(C1);
  Col2 := ColorToRGB(C2);
  R1 := Col1 and $FF; G1 := (Col1 shr 8) and $FF; B1 := (Col1 shr 16) and $FF;
  R2 := Col2 and $FF; G2 := (Col2 shr 8) and $FF; B2 := (Col2 shr 16) and $FF;
  Result := RGB(Round(R1 + (R2 - R1) * Ratio), Round(G1 + (G2 - G1) * Ratio),
    Round(B1 + (B2 - B1) * Ratio));
end;

function PrintWindowDynT(AHandle: HWND; ADC: HDC): Boolean;
type
  TPrintWindowFn = function(hwnd: HWND; hdcBlt: HDC; nFlags: UINT): BOOL; stdcall;
var
  Fn: TPrintWindowFn;
begin
  Fn := TPrintWindowFn(GetProcAddress(GetModuleHandleW('user32.dll'), 'PrintWindow'));
  if Assigned(Fn) then
    Result := Fn(AHandle, ADC, 2)
  else
    Result := False;
end;

function BitmapLooksBlankT(ABitmap: TBitmap): Boolean;
var
  J, X, W, H: Integer;
  Line: PByte;
begin
  Result := True;
  W := ABitmap.Width;
  H := ABitmap.Height;
  for J := 0 to H - 1 do
  begin
    Line := ABitmap.ScanLine[J];
    for X := 0 to W * 3 - 1 do
    begin
      if (Line^ <> 0) and (Line^ <> 255) then
        Exit(False);
      Inc(Line);
    end;
  end;
end;

function CaptureControlClient(C: TWinControl; const FileName: string): Boolean;
const
  WM_PRINT_ = $0317;
  PRF_ALL = $3C;
var
  WR: TRect;
  P: TPoint;
  WW, WH, CW, CH, OffX, OffY, Y: Integer;
  Full, Bmp: TBitmap;
begin
  Result := False;
  if (C = nil) or (C.Handle = 0) then Exit;
  GetWindowRect(C.Handle, WR);
  WW := WR.Right - WR.Left;
  WH := WR.Bottom - WR.Top;
  CW := C.ClientWidth;
  CH := C.ClientHeight;
  if (WW <= 0) or (WH <= 0) or (CW <= 0) or (CH <= 0) then Exit;
  P.X := 0;
  P.Y := 0;
  P := C.ClientToScreen(P);
  OffX := P.X - WR.Left;
  OffY := P.Y - WR.Top;
  Full := TBitmap.Create;
  try
    Full.PixelFormat := pf24bit;
    Full.SetSize(WW, WH);
    Full.Canvas.Brush.Color := clWhite;
    Full.Canvas.FillRect(Bounds(0, 0, WW, WH));
    Windows.SendMessage(C.Handle, WM_PRINT_, PtrUInt(Full.Canvas.Handle), PtrInt(PRF_ALL));
    if BitmapLooksBlankT(Full) then
      PrintWindowDynT(C.Handle, Full.Canvas.Handle);
    Bmp := TBitmap.Create;
    try
      Bmp.PixelFormat := pf24bit;
      Bmp.SetSize(CW, CH);
      for Y := 0 to CH - 1 do
        Move(Full.ScanLine[OffY + Y]^, Bmp.ScanLine[Y]^, CW * 3);
      Bmp.SaveToFile(FileName);
      Result := True;
    finally
      Bmp.Free;
    end;
  finally
    Full.Free;
  end;
end;

procedure SetZSTheme(ALight: Boolean);
begin
  GZSPalette.Light := ALight;
  if ALight then
  begin
    // "Ember & Slate" light: warm parchment and charcoal rail values shared with Z-AgentChat.
    GZSPalette.Bg := RGB(247, 244, 238);
    GZSPalette.Surface := RGB(255, 255, 255);
    GZSPalette.SurfaceAlt := RGB(241, 236, 227);
    GZSPalette.SurfaceHover := RGB(236, 229, 218);
    GZSPalette.Header := RGB(251, 249, 244);
    GZSPalette.SidebarBg := RGB(241, 236, 227);
    GZSPalette.StatusBg := RGB(249, 246, 241);
    GZSPalette.Border := RGB(222, 214, 201);
    GZSPalette.BorderStrong := RGB(184, 172, 156);
    GZSPalette.GridLine := RGB(236, 229, 218);
    GZSPalette.Text := RGB(33, 28, 24);
    GZSPalette.Muted := RGB(104, 95, 85);
    GZSPalette.Subtle := RGB(137, 126, 114);
    GZSPalette.StatusText := RGB(104, 95, 85);
    GZSPalette.Accent := RGB(194, 65, 12);
    GZSPalette.AccentHover := RGB(168, 56, 9);
    GZSPalette.AccentSoft := RGB(251, 234, 223);
    GZSPalette.AccentText := RGB(255, 255, 255);
    GZSPalette.Success := RGB(31, 122, 77);
    GZSPalette.Warning := RGB(154, 103, 0);
    GZSPalette.Danger := RGB(180, 35, 24);
    GZSPalette.RowMatchBg := RGB(251, 240, 231);
    GZSPalette.RowMatchText := RGB(178, 60, 13);
    GZSPalette.RowBlockBg := RGB(241, 236, 227);
    GZSPalette.RowBlockText := RGB(137, 126, 114);
    GZSPalette.SelectionBg := RGB(246, 225, 211);
    GZSPalette.CardSelectedBg := RGB(253, 243, 235);
    GZSPalette.CardSelectedBorder := RGB(194, 65, 12);
    GZSPalette.BadgeBg := RGB(239, 232, 223);
    GZSPalette.BadgeText := RGB(104, 95, 85);
    GZSPalette.InputBg := RGB(255, 255, 255);
  end
  else
  begin
    // "Ember & Slate" dark: warm obsidian surfaces with ember light, matching Z-AgentChat.
    GZSPalette.Bg := RGB(18, 16, 14);
    GZSPalette.Surface := RGB(28, 25, 22);
    GZSPalette.SurfaceAlt := RGB(21, 18, 15);
    GZSPalette.SurfaceHover := RGB(36, 32, 27);
    GZSPalette.Header := RGB(23, 20, 17);
    GZSPalette.SidebarBg := RGB(21, 18, 15);
    GZSPalette.StatusBg := RGB(14, 12, 11);
    GZSPalette.Border := RGB(50, 43, 37);
    GZSPalette.BorderStrong := RGB(90, 81, 71);
    GZSPalette.GridLine := RGB(40, 35, 30);
    GZSPalette.Text := RGB(244, 238, 230);
    GZSPalette.Muted := RGB(182, 171, 160);
    GZSPalette.Subtle := RGB(143, 131, 119);
    GZSPalette.StatusText := RGB(182, 171, 160);
    GZSPalette.Accent := RGB(255, 138, 91);
    GZSPalette.AccentHover := RGB(255, 156, 116);
    GZSPalette.AccentSoft := RGB(51, 35, 26);
    GZSPalette.AccentText := RGB(31, 14, 7);
    GZSPalette.Success := RGB(88, 192, 140);
    GZSPalette.Warning := RGB(226, 172, 85);
    GZSPalette.Danger := RGB(240, 119, 103);
    GZSPalette.RowMatchBg := RGB(42, 32, 26);
    GZSPalette.RowMatchText := RGB(255, 175, 140);
    GZSPalette.RowBlockBg := RGB(24, 21, 18);
    GZSPalette.RowBlockText := RGB(143, 131, 119);
    GZSPalette.SelectionBg := RGB(51, 36, 26);
    GZSPalette.CardSelectedBg := RGB(44, 32, 24);
    GZSPalette.CardSelectedBorder := RGB(255, 138, 91);
    GZSPalette.BadgeBg := RGB(31, 27, 24);
    GZSPalette.BadgeText := RGB(182, 171, 160);
    GZSPalette.InputBg := RGB(23, 20, 17);
  end;
end;

function ZSThemeIsLight: Boolean;
begin
  Result := GZSPalette.Light;
end;

procedure SetLabelTone(ALabel: TLabel; AColor: TColor);
begin
  if ALabel <> nil then ALabel.Font.Color := AColor;
end;

procedure ApplyToControl(C: TControl);
var
  I: Integer;
begin
  if C is TLabel then
  begin
    TLabel(C).Font.Color := GZSPalette.Text;
    if C.Tag = 1 then TLabel(C).Font.Color := GZSPalette.Muted;
    if C.Tag = 2 then TLabel(C).Font.Color := GZSPalette.Danger;
    if C.Tag = 3 then TLabel(C).Font.Color := GZSPalette.Accent;
    if C.Tag = 4 then TLabel(C).Font.Color := GZSPalette.Subtle;
    if C.Tag = 5 then TLabel(C).Font.Color := GZSPalette.Success;
  end
  else if C is TShape then
  begin
    TShape(C).Pen.Style := psClear;
    if C.Tag = 3 then TShape(C).Brush.Color := GZSPalette.Accent
    else if C.Tag = 1 then TShape(C).Brush.Color := GZSPalette.Border
    else if C.Tag = 4 then TShape(C).Brush.Color := GZSPalette.AccentSoft
    else TShape(C).Brush.Color := GZSPalette.Border;
  end
  else if C is TPanel then
  begin
    TPanel(C).Color := GZSPalette.Surface;
    if C.Tag = 1 then TPanel(C).Color := GZSPalette.SurfaceAlt;
    if C.Tag = 2 then TPanel(C).Color := GZSPalette.Header;
    if C.Tag = 3 then TPanel(C).Color := GZSPalette.Bg;
    if C.Tag = 4 then TPanel(C).Color := GZSPalette.AccentSoft;
    if C.Tag = 5 then TPanel(C).Color := GZSPalette.StatusBg;
    if C.Tag = 6 then TPanel(C).Color := GZSPalette.SurfaceHover;
    if C.Tag = 7 then TPanel(C).Color := GZSPalette.Border;
    if C.Tag = 8 then TPanel(C).Color := GZSPalette.GridLine;
    TPanel(C).ParentBackground := False;
    TPanel(C).Font.Color := GZSPalette.Text;
  end
  else if C is TButton then
  begin
    TButton(C).Color := GZSPalette.SurfaceAlt;
    TButton(C).Font.Color := GZSPalette.Text;
    TButton(C).Font.Name := 'Microsoft YaHei UI';
  end
  else if C is TCheckBox then
  begin
    TCheckBox(C).Font.Color := GZSPalette.Text;
    TCheckBox(C).Color := TControl(C).Parent.Color;
  end
  else if C is TEdit then
  begin
    TEdit(C).Color := GZSPalette.InputBg;
    TEdit(C).Font.Color := GZSPalette.Text;
  end
  else if C is TComboBox then
  begin
    TComboBox(C).Color := GZSPalette.InputBg;
    TComboBox(C).Font.Color := GZSPalette.Text;
  end
  else if C is TCheckListBox then
  begin
    TCheckListBox(C).Color := GZSPalette.Surface;
    if C.Tag = 1 then TCheckListBox(C).Color := GZSPalette.SurfaceAlt;
    if C.Tag = 3 then TCheckListBox(C).Color := GZSPalette.Bg;
    TCheckListBox(C).Font.Color := GZSPalette.Text;
  end
  else if C is TListBox then
  begin
    TListBox(C).Color := GZSPalette.Surface;
    if C.Tag = 1 then TListBox(C).Color := GZSPalette.SurfaceAlt;
    if C.Tag = 3 then TListBox(C).Color := GZSPalette.Bg;
    TListBox(C).Font.Color := GZSPalette.Text;
  end
  else if C is TStringGrid then
  begin
    TStringGrid(C).Color := GZSPalette.Surface;
    TStringGrid(C).FixedColor := GZSPalette.SurfaceAlt;
    TStringGrid(C).Font.Color := GZSPalette.Text;
  end
  else if C is TMemo then
  begin
    TMemo(C).Color := GZSPalette.Surface;
    if C.Tag = 1 then TMemo(C).Color := GZSPalette.SurfaceAlt;
    if C.Tag = 3 then TMemo(C).Color := GZSPalette.Bg;
    TMemo(C).Font.Color := GZSPalette.Text;
  end
  else if C is TPageControl then
  begin
    TPageControl(C).Color := GZSPalette.Surface;
    TPageControl(C).Font.Color := GZSPalette.Text;
  end
  else if C is TTabSheet then
  begin
    TTabSheet(C).Color := GZSPalette.Surface;
  end
  else if C is TStatusBar then
  begin
    TStatusBar(C).Color := GZSPalette.StatusBg;
    TStatusBar(C).Font.Color := GZSPalette.StatusText;
  end;
  if C is TWinControl then
    for I := 0 to TWinControl(C).ControlCount - 1 do
      ApplyToControl(TWinControl(C).Controls[I]);
end;

procedure ApplyZSTheme(AForm: TCustomForm);
var
  I: Integer;
begin
  if AForm = nil then Exit;
  AForm.Color := GZSPalette.Bg;
  AForm.Font.Color := GZSPalette.Text;
  for I := 0 to AForm.ControlCount - 1 do
    ApplyToControl(AForm.Controls[I]);
  AForm.Invalidate;
  if AForm is TWinControl then
    TWinControl(AForm).Invalidate;
end;

initialization
  SetZSTheme(True);
end.
