unit WubiCandWindow;

{ Floating candidate window for the Wubi text service.
  A borderless, top-most, non-activating popup that draws:
    1.工  2.区  3.或 ...
  It never takes keyboard focus (WS_EX_NOACTIVATE); mouse clicks on a
  candidate invoke the commit callback. Built with AllocateHWnd so no
  VCL Application is required inside the DLL. }

interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.Types;

type
  TWubiCommitNotify = procedure(Index: Integer) of object;
  TWubiUninstallNotify = procedure of object;

  TWubiCandWindow = class
  private
    FWnd: HWND;
    FOnCommit: TWubiCommitNotify;
    FOnUninstall: TWubiUninstallNotify;
    FCode: string;
    FItems: TArray<string>;
    FItemRects: TArray<TRect>;
    FWidth: Integer;
    FHeight: Integer;
    FHot: Integer;
    procedure WndMethod(var Msg: TMessage);
    procedure Recalc;
    procedure PaintTo(ADC: HDC);
    function HitTest(X: Integer): Integer;
    procedure ShowContextMenu;
  public
    constructor Create(AOnCommit: TWubiCommitNotify;
      AOnUninstall: TWubiUninstallNotify);
    destructor Destroy; override;
    procedure ShowAt(const ACode: string; const AItems: TArray<string>;
      AX, AY: Integer);
    procedure HideWindow;
  end;

implementation

const
  C_PAD = 10;
  C_GAP = 16;
  C_TOPY = 5;
  C_H = 30;
  C_FONT = -20;
  // "卸载 王旁-五笔输入法"
  C_UNINSTALL_MENU: string =
    #$5378#$8F7D#$0020#$738B#$65C1#$002D#$4E94#$7B14#$8F93#$5165#$6CD5;

function CandFont: HFONT;
begin
  Result := CreateFont(C_FONT, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET,
    OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
    DEFAULT_PITCH or FF_DONTCARE, 'Microsoft YaHei');
end;

function GetXLP(lp: LPARAM): Integer;
begin
  Result := SmallInt(lp and $FFFF);
end;

{ TWubiCandWindow }

constructor TWubiCandWindow.Create(AOnCommit: TWubiCommitNotify;
  AOnUninstall: TWubiUninstallNotify);
begin
  inherited Create;
  FOnCommit := AOnCommit;
  FOnUninstall := AOnUninstall;
  FHot := -1;
  FWnd := AllocateHWnd(WndMethod);
  SetWindowLongPtr(FWnd, GWL_EXSTYLE, GetWindowLongPtr(FWnd, GWL_EXSTYLE)
    or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE or WS_EX_TOPMOST);
end;

destructor TWubiCandWindow.Destroy;
begin
  if FWnd <> 0 then
  begin
    DeallocateHWnd(FWnd);
    FWnd := 0;
  end;
  inherited;
end;

procedure TWubiCandWindow.Recalc;
var
  dc: HDC;
  fnt, old: HFONT;
  i, x: Integer;
  sz: TSize;
  s: string;
begin
  SetLength(FItemRects, Length(FItems));
  dc := GetDC(FWnd);
  try
    fnt := CandFont;
    old := SelectObject(dc, fnt);
    x := C_PAD;
    for i := 0 to High(FItems) do
    begin
      s := IntToStr(i + 1) + '.' + FItems[i];
      GetTextExtentPoint32(dc, PChar(s), Length(s), sz);
      FItemRects[i] := Rect(x, C_TOPY, x + sz.cx, C_TOPY + C_H);
      x := x + sz.cx + C_GAP;
    end;
    FWidth := x - C_GAP + C_PAD;
    FHeight := C_H + C_TOPY * 2;
    SelectObject(dc, old);
    DeleteObject(fnt);
  finally
    ReleaseDC(FWnd, dc);
  end;
  if FWidth < 40 then
    FWidth := 40;
end;

function TWubiCandWindow.HitTest(X: Integer): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to High(FItemRects) do
    if (X >= FItemRects[i].Left) and (X <= FItemRects[i].Right) then
      Exit(i);
end;

procedure TWubiCandWindow.ShowContextMenu;
var
  menu: HMENU;
  pt: TPoint;
  cmd: Integer;
begin
  cmd := 0;
  pt := Point(0, 0);
  GetCursorPos(pt);
  menu := CreatePopupMenu;
  if menu = 0 then
    Exit;
  try
    AppendMenuW(menu, MF_STRING, 1, PWideChar(C_UNINSTALL_MENU));
    SetForegroundWindow(FWnd);
    cmd := Integer(TrackPopupMenu(menu,
      TPM_RETURNCMD or TPM_RIGHTBUTTON or TPM_NONOTIFY,
      pt.X, pt.Y, 0, FWnd, nil));
    PostMessage(FWnd, WM_NULL, 0, 0);
  finally
    DestroyMenu(menu);
  end;
  if (cmd = 1) and Assigned(FOnUninstall) then
    FOnUninstall();
end;

procedure TWubiCandWindow.PaintTo(ADC: HDC);
var
  i: Integer;
  fnt, old: HFONT;
  s: string;
  r: TRect;
  br: HBRUSH;
begin
  br := CreateSolidBrush(RGB(255, 255, 255));
  try
    FillRect(ADC, Rect(0, 0, FWidth, FHeight), br);
  finally
    DeleteObject(br);
  end;
  br := CreateSolidBrush(RGB(150, 150, 150));
  try
    FrameRect(ADC, Rect(0, 0, FWidth, FHeight), br);
  finally
    DeleteObject(br);
  end;

  SetBkMode(ADC, TRANSPARENT);
  fnt := CandFont;
  old := SelectObject(ADC, fnt);
  for i := 0 to High(FItems) do
  begin
    s := IntToStr(i + 1) + '.' + FItems[i];
    r := FItemRects[i];
    if i = FHot then
    begin
      br := CreateSolidBrush(RGB(205, 225, 255));
      try
        FillRect(ADC, r, br);
      finally
        DeleteObject(br);
      end;
      SetTextColor(ADC, RGB(0, 0, 160));
    end
    else
      SetTextColor(ADC, RGB(30, 30, 30));
    DrawText(ADC, PChar(s), Length(s), r, DT_LEFT or DT_VCENTER or DT_SINGLELINE);
  end;
  SelectObject(ADC, old);
  DeleteObject(fnt);
end;

procedure TWubiCandWindow.ShowAt(const ACode: string;
  const AItems: TArray<string>; AX, AY: Integer);
begin
  FCode := ACode;
  FItems := AItems;
  FHot := 0;
  if Length(FItems) = 0 then
  begin
    HideWindow;
    Exit;
  end;
  Recalc;
  SetWindowPos(FWnd, HWND_TOPMOST, AX, AY, FWidth, FHeight,
    SWP_NOACTIVATE or SWP_SHOWWINDOW);
  InvalidateRect(FWnd, nil, True);
end;

procedure TWubiCandWindow.HideWindow;
begin
  if FWnd <> 0 then
    ShowWindow(FWnd, SW_HIDE);
end;

procedure TWubiCandWindow.WndMethod(var Msg: TMessage);
var
  x, idx: Integer;
  dc: HDC;
  ps: TPaintStruct;
begin
  case Msg.Msg of
    WM_PAINT:
      begin
        dc := BeginPaint(FWnd, ps);
        PaintTo(dc);
        EndPaint(FWnd, ps);
        Msg.Result := 0;
      end;
    WM_ERASEBKGND:
      Msg.Result := 1;
    WM_MOUSEACTIVATE:
      Msg.Result := MA_NOACTIVATE;
    WM_RBUTTONUP:
      begin
        ShowContextMenu;
        Msg.Result := 0;
      end;
    WM_LBUTTONDOWN:
      begin
        x := GetXLP(Msg.LParam);
        idx := HitTest(x);
        if (idx >= 0) and Assigned(FOnCommit) then
          FOnCommit(idx);
        Msg.Result := 0;
      end;
    WM_MOUSEMOVE:
      begin
        x := GetXLP(Msg.LParam);
        idx := HitTest(x);
        if idx <> FHot then
        begin
          FHot := idx;
          InvalidateRect(FWnd, nil, True);
        end;
        Msg.Result := 0;
      end;
    else
      Msg.Result := DefWindowProc(FWnd, Msg.Msg, Msg.WParam, Msg.LParam);
  end;
end;

end.