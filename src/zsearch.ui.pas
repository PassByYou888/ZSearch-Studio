unit ZSearch.UI;

{ Small custom-painted LCL controls giving ZSearch Studio a modern desktop look
  without abandoning the standard .lfm + .pas designer workflow:
    TZSPanel  - rounded surface card with theme-aware border
    TZSButton - rounded button with hover / pressed / focus / disabled states
  Everything is declared as published properties and placed in the .lfm files. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Graphics, Controls, ExtCtrls, StdCtrls, ComCtrls, Windows, ZSearch.Theme;

const
  ZSB_PRIMARY = 0;
  ZSB_SECONDARY = 1;
  ZSB_GHOST = 2;
  ZSB_SOFT = 3;
  ZSB_DANGER = 4;
  ZSB_TAB = 5;

type
  TZSPanel = class(TPanel)
  private
    FCornerRadius: Integer;
    FUseThemeBorder: Boolean;
    FBorderColor: TColor;
  protected
    procedure Paint; override;
  published
    property CornerRadius: Integer read FCornerRadius write FCornerRadius default 0;
    property UseThemeBorder: Boolean read FUseThemeBorder write FUseThemeBorder default False;
    property BorderColor: TColor read FBorderColor write FBorderColor default clNone;
  end;

  TZSButton = class(TCustomControl)
  private
    FButtonKind: Integer;
    FActive: Boolean;
    FHover: Boolean;
    FPressed: Boolean;
    procedure SetButtonKind(A: Integer);
    procedure SetActive(A: Boolean);
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure Resize; override;
    procedure SetEnabled(Value: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Caption;
    property ButtonKind: Integer read FButtonKind write SetButtonKind default ZSB_SECONDARY;
    property Active: Boolean read FActive write SetActive default False;
    property Align;
    property Anchors;
    property AutoSize;
    property Constraints;
    property Enabled;
    property Font;
    property Height;
    property Hint;
    property Left;
    property ParentShowHint;
    property ShowHint;
    property TabOrder;
    property TabStop;
    property Top;
    property Visible;
    property Width;
    property OnClick;
    property OnMouseEnter;
    property OnMouseLeave;
  end;

implementation

{ ------------------------------------------------------------------ TZSPanel }

procedure TZSPanel.Paint;
var
  R: TRect;
  Bd: TColor;
  Rad: Integer;
begin
  R := Types.Rect(0, 0, Width, Height);
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := Color;
  Canvas.Pen.Style := psClear;
  Rad := FCornerRadius;
  if Rad > 0 then
    Canvas.RoundRect(0, 0, Width, Height, Rad, Rad)
  else
    Canvas.FillRect(R);
  Bd := FBorderColor;
  if (Bd = clNone) and FUseThemeBorder then Bd := GZSPalette.Border;
  if Bd <> clNone then
  begin
    Canvas.Brush.Style := bsClear;
    Canvas.Pen.Style := psSolid;
    Canvas.Pen.Width := 1;
    Canvas.Pen.Color := Bd;
    if Rad > 0 then
      Canvas.RoundRect(0, 0, Width, Height, Rad, Rad)
    else
      Canvas.Rectangle(0, 0, Width, Height);
  end;
end;

{ ------------------------------------------------------------------ TZSButton }

constructor TZSButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FButtonKind := ZSB_SECONDARY;
  FActive := False;
  FHover := False;
  FPressed := False;
  TabStop := True;
  Width := 96;
  Height := 34;
  Cursor := crHandPoint;
  DoubleBuffered := True;
end;

procedure TZSButton.SetButtonKind(A: Integer);
begin
  if FButtonKind = A then Exit;
  FButtonKind := A;
  Invalidate;
end;

procedure TZSButton.SetActive(A: Boolean);
begin
  if FActive = A then Exit;
  FActive := A;
  Invalidate;
end;

procedure TZSButton.SetEnabled(Value: Boolean);
begin
  inherited SetEnabled(Value);
  Invalidate;
end;

procedure TZSButton.Resize;
begin
  inherited Resize;
  Invalidate;
end;

procedure TZSButton.MouseEnter;
begin
  inherited MouseEnter;
  FHover := True;
  Invalidate;
end;

procedure TZSButton.MouseLeave;
begin
  inherited MouseLeave;
  FHover := False;
  FPressed := False;
  Invalidate;
end;

procedure TZSButton.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    FPressed := True;
    if CanFocus and (not (csDesigning in ComponentState)) then SetFocus;
    Invalidate;
  end;
end;

procedure TZSButton.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    FPressed := False;
    Invalidate;
  end;
end;

procedure TZSButton.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if (Key = VK_RETURN) or (Key = VK_SPACE) then
  begin
    Key := 0;
    if Enabled then Click;
  end;
end;

procedure TZSButton.DoEnter;
begin
  inherited DoEnter;
  Invalidate;
end;

procedure TZSButton.DoExit;
begin
  inherited DoExit;
  Invalidate;
end;

function ParentBgColor(C: TControl): TColor;
begin
  Result := GZSPalette.Surface;
  if (C <> nil) and (C.Parent <> nil) then
  begin
    if C.Parent is TPanel then Result := TPanel(C.Parent).Color
    else if C.Parent is TPageControl then Result := GZSPalette.Surface
    else if C.Parent is TTabSheet then Result := GZSPalette.Surface;
  end;
end;

procedure TZSButton.Paint;
var
  R: TRect;
  Bg, Fg, Bd: TColor;
  Rad: Integer;
  WS: WideString;
  Flags: Cardinal;
  FocusMode: Integer;
begin
  R := Types.Rect(0, 0, Width, Height);
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := ParentBgColor(Self);
  Canvas.FillRect(R);
  Bg := GZSPalette.Surface;
  Fg := GZSPalette.Text;
  Bd := clNone;
  Rad := 8;
  FocusMode := 0;

  if not Enabled then
  begin
    Fg := GZSPalette.Subtle;
    case FButtonKind of
      ZSB_PRIMARY, ZSB_SOFT: Bg := GZSPalette.SurfaceAlt;
      ZSB_SECONDARY: begin Bg := GZSPalette.Surface; Bd := GZSPalette.Border; end;
      ZSB_TAB, ZSB_GHOST, ZSB_DANGER: Bg := ParentBgColor(Self);
    end;
  end
  else
  begin
    case FButtonKind of
      ZSB_PRIMARY:
        begin
          Bg := GZSPalette.Accent;
          if FHover then Bg := GZSPalette.AccentHover;
          if FPressed then Bg := BlendColor(Bg, clBlack, 0.16);
          Fg := GZSPalette.AccentText;
          Rad := 9;
        end;
      ZSB_SOFT:
        begin
          Bg := GZSPalette.AccentSoft;
          Bd := GZSPalette.AccentSoft;
          if FHover then Bd := GZSPalette.Accent;
          if FPressed then Bg := BlendColor(GZSPalette.AccentSoft, GZSPalette.Accent, 0.12);
          Fg := GZSPalette.Accent;
          Rad := 9;
        end;
      ZSB_SECONDARY:
        begin
          Bg := GZSPalette.Surface;
          Bd := GZSPalette.Border;
          if FHover then
          begin
            Bg := GZSPalette.SurfaceHover;
            Bd := GZSPalette.BorderStrong;
          end;
          if FPressed then Bg := BlendColor(GZSPalette.SurfaceHover, GZSPalette.BorderStrong, 0.25);
          Fg := GZSPalette.Text;
          Rad := 8;
        end;
      ZSB_GHOST:
        begin
          Bg := ParentBgColor(Self);
          if FHover then Bg := GZSPalette.SurfaceHover;
          if FPressed then Bg := GZSPalette.Border;
          Fg := GZSPalette.Muted;
          if FHover then Fg := GZSPalette.Text;
          Rad := 8;
        end;
      ZSB_DANGER:
        begin
          Bg := ParentBgColor(Self);
          if FHover then Bg := GZSPalette.AccentSoft;
          Fg := GZSPalette.Danger;
          Rad := 8;
        end;
      ZSB_TAB:
        begin
          Bg := ParentBgColor(Self);
          if FHover and not FActive then Bg := GZSPalette.SurfaceHover;
          if FActive then Fg := GZSPalette.Accent else Fg := GZSPalette.Muted;
          Bd := clNone;
          Rad := 8;
        end;
    end;
  end;

  Canvas.Brush.Style := bsSolid;
  Canvas.Pen.Style := psClear;
  Canvas.Brush.Color := Bg;
  if Bd <> clNone then
  begin
    Canvas.Pen.Style := psSolid;
    Canvas.Pen.Width := 1;
    Canvas.Pen.Color := Bd;
  end;
  if Rad > 0 then Canvas.RoundRect(0, 0, Width, Height, Rad, Rad)
  else Canvas.FillRect(R);

  if (FButtonKind = ZSB_TAB) and FActive and Enabled then
  begin
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := GZSPalette.Accent;
    Canvas.Pen.Style := psClear;
    Canvas.FillRect(Types.Rect(12, Height - 3, Width - 12, Height - 1));
  end;

  Canvas.Brush.Style := bsClear;
  Canvas.Font.Assign(Font);
  Canvas.Font.Color := Fg;
  WS := UTF8Decode(Caption);
  Flags := DT_CENTER or DT_VCENTER or DT_SINGLELINE;
  if FButtonKind = ZSB_TAB then Flags := Flags or DT_END_ELLIPSIS;
  Windows.DrawTextW(Canvas.Handle, PWideChar(WS), Length(WS), R, Flags);

  if (FocusMode = 0) and Enabled and Focused then
  begin
    Canvas.Brush.Style := bsClear;
    Canvas.Pen.Style := psSolid;
    Canvas.Pen.Width := 1;
    if FButtonKind = ZSB_PRIMARY then
      Canvas.Pen.Color := GZSPalette.AccentText
    else
      Canvas.Pen.Color := GZSPalette.Accent;
    Canvas.RoundRect(2, 2, Width - 2, Height - 2, Max(2, Rad - 1), Max(2, Rad - 1));
  end;
end;

initialization
  RegisterClasses([TZSPanel, TZSButton]);
end.
