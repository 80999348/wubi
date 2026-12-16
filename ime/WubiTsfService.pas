unit WubiTsfService;

{ Minimal TSF text service implementing Wubi 86 input.
  It captures letter keys, accumulates a Wubi code shown as an inline
  composition (preedit), queries the Wubi engine for candidates, and
  commits the selected Chinese text back into the focused document.

  Candidate selection: Space commits the first candidate, digits 1..9
  commit the corresponding candidate, Backspace edits the code, Esc cancels. }

interface

uses
  Winapi.Windows, Winapi.ActiveX, Winapi.Msctf, Winapi.ShellAPI,
  System.SysUtils, System.Classes, System.IOUtils, System.Variants,
  WubiEngine, WubiTsfGuids, WubiCandWindow;

type
  TWubiTextService = class;

  TWubiEditOp = (eoUpdate, eoCommit, eoCancel);

  TWubiEditSession = class(TInterfacedObject, ITfEditSession)
  private
    FSvc: TWubiTextService;
    FOp: TWubiEditOp;
    FText: string;
  public
    constructor Create(ASvc: TWubiTextService; AOp: TWubiEditOp;
      const AText: string);
    function DoEditSession(ec: TfEditCookie): HResult; stdcall;
  end;

  TWubiTextService = class(TInterfacedObject, ITfTextInputProcessor, ITfKeyEventSink,
    ITfCompositionSink)
  private
    FThreadMgr: ITfThreadMgr;
    FClientId: TfClientId;
    FKeystrokeMgr: ITfKeystrokeMgr;
    FKeyAdvised: Boolean;
    FContext: ITfContext;
    FComposition: ITfComposition;
    FCode: string;
    FCands: TArray<TCandidate>;
    FChineseMode: Boolean;   // True = 中文（五笔）模式, False = 英文（直接上屏）
    FShiftDown: Boolean;     // Shift 当前是否按下
    FShiftOther: Boolean;    // Shift 按下期间是否还按了其它键（组合键不算单击）
    FShiftRight: Boolean;    // True = 右键 Shift（扫描码 0x36），False = 左 Shift（0x2A）
    FEngine: TWubiEngine;
    FCandWnd: TWubiCandWindow;
    function DictPath: string;
    procedure EnsureEngine;
    procedure UpdateFocus(const pic: ITfContext);
    function ShouldEat(wParam: WPARAM): Boolean;
    procedure RefreshCandidates;
    function RequestEdit(AOp: TWubiEditOp; const AText: string): HResult;
    function ExecuteEdit(ec: TfEditCookie; AOp: TWubiEditOp;
      const AText: string): HResult;
    procedure CommitIndex(Index: Integer);
    procedure CancelCompose;
    procedure SetChineseMode(AChinese: Boolean);
    procedure DoCandidateClick(Index: Integer);
    procedure DoUninstall;
  protected
    // ITfTextInputProcessor
    function Activate(const ptim: ITfThreadMgr; tid: TfClientId): HResult; stdcall;
    function Deactivate: HResult; stdcall;
    // ITfKeyEventSink
    function OnSetFocus(fForeground: Integer): HResult; stdcall;
    function OnTestKeyDown(const pic: ITfContext; wParam: WPARAM; lParam: LPARAM;
      out pfEaten: Integer): HResult; stdcall;
    function OnTestKeyUp(const pic: ITfContext; wParam: WPARAM; lParam: LPARAM;
      out pfEaten: Integer): HResult; stdcall;
    function OnKeyDown(const pic: ITfContext; wParam: WPARAM; lParam: LPARAM;
      out pfEaten: Integer): HResult; stdcall;
    function OnKeyUp(const pic: ITfContext; wParam: WPARAM; lParam: LPARAM;
      out pfEaten: Integer): HResult; stdcall;
    function OnPreservedKey(const pic: ITfContext; var rguid: TGUID;
      out pfEaten: Integer): HResult; stdcall;
    // ITfCompositionSink
    function OnCompositionTerminated(ecWrite: TfEditCookie;
      const pComposition: ITfComposition): HResult; stdcall;
  public
    destructor Destroy; override;
  end;

implementation

var
  GLogPath: string = '';

procedure WLog(const S: string);
begin
  if GLogPath = '' then
    Exit;
  try
    TFile.AppendAllText(GLogPath,
      FormatDateTime('hh:nn:ss.zzz', Now) + ' ' + S + sLineBreak, TEncoding.UTF8);
  except
  end;
end;

{ TWubiEditSession }

constructor TWubiEditSession.Create(ASvc: TWubiTextService; AOp: TWubiEditOp;
  const AText: string);
begin
  inherited Create;
  FSvc := ASvc;
  FOp := AOp;
  FText := AText;
end;

function TWubiEditSession.DoEditSession(ec: TfEditCookie): HResult;
begin
  Result := FSvc.ExecuteEdit(ec, FOp, FText);
end;

{ TWubiTextService }

destructor TWubiTextService.Destroy;
begin
  FEngine.Free;
  inherited;
end;

function TWubiTextService.DictPath: string;
var
  buf: array[0..MAX_PATH - 1] of Char;
  n: Integer;
begin
  n := GetModuleFileName(HInstance, buf, MAX_PATH);
  Result := ExtractFilePath(Copy(buf, 1, n)) + 'wubi86.dict.txt';
end;

procedure TWubiTextService.EnsureEngine;
begin
  if FEngine = nil then
  begin
    FEngine := TWubiEngine.Create;
    try
      FEngine.LoadFromFile(DictPath);
    except
      // keep running; candidates will simply be empty
    end;
  end;
end;

function TWubiTextService.Activate(const ptim: ITfThreadMgr;
  tid: TfClientId): HResult;
var
  ksm: ITfKeystrokeMgr;
  cm: ITfCompartmentMgr;
  comp: ITfCompartment;
  guid: TGUID;
  v: OleVariant;
begin
  if ptim = nil then
    Exit(E_FAIL);
  FThreadMgr := ptim;
  FClientId := tid;
  GLogPath := ExtractFilePath(DictPath) + 'wubi_ime.log';
  FChineseMode := True;
  FShiftDown := False;
  FShiftOther := False;
  FShiftRight := False;
  WLog(Format('Activate tid=%d', [tid]));
  EnsureEngine;
  if Supports(FThreadMgr, ITfKeystrokeMgr, ksm) then
  begin
    FKeystrokeMgr := ksm;
    if Succeeded(FKeystrokeMgr.AdviseKeyEventSink(FClientId,
      Self as ITfKeyEventSink, 1)) then
      FKeyAdvised := True;
    WLog(Format('AdviseKeyEventSink advised=%s', [BoolToStr(FKeyAdvised, True)]));
  end;
  if Succeeded(FThreadMgr.GetGlobalCompartment(cm)) and (cm <> nil) then
  begin
    guid := GUID_COMPARTMENT_KEYBOARD_OPENCLOSE;
    if Succeeded(cm.GetCompartment(guid, comp)) and (comp <> nil) then
    begin
      v := 1;
      WLog(Format('Set OPENCLOSE=1 hr=%s', [IntToHex(comp.SetValue(FClientId, v), 8)]));
    end;
  end;
  FCandWnd := TWubiCandWindow.Create(DoCandidateClick, DoUninstall);
  Result := S_OK;
end;

function TWubiTextService.Deactivate: HResult;
begin
  if FKeyAdvised and (FKeystrokeMgr <> nil) then
    FKeystrokeMgr.UnadviseKeyEventSink(FClientId);
  FKeyAdvised := False;
  FComposition := nil;
  FContext := nil;
  FKeystrokeMgr := nil;
  FThreadMgr := nil;
  FCode := '';
  FCands := nil;
  FEngine.Free;
  FEngine := nil;
  if FCandWnd <> nil then
  begin
    FCandWnd.Free;
    FCandWnd := nil;
  end;
  Result := S_OK;
end;

function TWubiTextService.OnSetFocus(fForeground: Integer): HResult;
begin
  if fForeground = 0 then
  begin
    FCode := '';
    FCands := nil;
    FComposition := nil;
    if FCandWnd <> nil then
      FCandWnd.HideWindow;
  end;
  Result := S_OK;
end;

procedure TWubiTextService.UpdateFocus(const pic: ITfContext);
var
  dim: ITfDocumentMgr;
begin
  if pic <> nil then
    FContext := pic
  else if FThreadMgr <> nil then
  begin
    FContext := nil;
    if Succeeded(FThreadMgr.GetFocus(dim)) and (dim <> nil) then
      dim.GetTop(FContext);
  end;
end;

function TWubiTextService.ShouldEat(wParam: WPARAM): Boolean;
begin
  Result := False;
  // While a code is being composed, always claim Space/Backspace/Esc/digits.
  if FCode <> '' then
  begin
    if (wParam = VK_SPACE) or (wParam = VK_BACK) or (wParam = VK_ESCAPE) then
      Exit(True);
    if (wParam >= Ord('1')) and (wParam <= Ord('9')) then
      Exit(True);
  end;
  // Letters are captured only in Chinese mode; in English mode they are
  // passed straight through so the application receives plain ASCII.
  if FChineseMode and (wParam >= Ord('A')) and (wParam <= Ord('Z')) then
    Exit(True);
end;

procedure TWubiTextService.RefreshCandidates;
begin
  EnsureEngine;
  if FEngine <> nil then
    FCands := FEngine.Query(FCode, 9)
  else
    FCands := nil;
end;

function TWubiTextService.RequestEdit(AOp: TWubiEditOp;
  const AText: string): HResult;
var
  es: ITfEditSession;
  hr, phr: HResult;
begin
  Result := E_FAIL;
  WLog(Format('RequestEdit op=%d ctxNil=%s',
    [Ord(AOp), BoolToStr(FContext = nil, True)]));
  if FContext = nil then
    Exit;
  es := TWubiEditSession.Create(Self, AOp, AText);
  phr := S_OK;
  hr := FContext.RequestEditSession(FClientId, es,
    TF_ES_READWRITE or TF_ES_SYNC, phr);
  if Failed(hr) then
    hr := FContext.RequestEditSession(FClientId, es,
      TF_ES_READWRITE or TF_ES_ASYNCDONTCARE, phr);
  WLog(Format('  RES hr=%s phr=%s', [IntToHex(hr, 8), IntToHex(phr, 8)]));
  if Succeeded(hr) then
    Result := phr
  else
    Result := hr;
end;

function TWubiTextService.ExecuteEdit(ec: TfEditCookie; AOp: TWubiEditOp;
  const AText: string): HResult;
var
  sel: TF_SELECTION;
  fetched: LongWord;
  range: ITfRange;
  ctxComp: ITfContextComposition;
  hr: HResult;
  view: ITfContextView;
  rc: TRect;
  clipped: Integer;
  items: TArray<string>;
  idx: Integer;
begin
  Result := S_OK;
  WLog(Format('Edit op=%d text=[%s]', [Ord(AOp), AText]));
  if FContext = nil then
    Exit(E_FAIL);
  case AOp of
    eoUpdate:
      begin
        if FComposition = nil then
        begin
          fetched := 0;
          sel.range := nil;
          hr := FContext.GetSelection(ec, TF_DEFAULT_SELECTION, 1, sel, fetched);
          WLog(Format('  GetSel hr=%s rangeNil=%s',
            [IntToHex(hr, 8), BoolToStr(sel.range = nil, True)]));
          if Succeeded(hr) and (sel.range <> nil) then
          begin
            if Supports(FContext, ITfContextComposition, ctxComp) then
            begin
              hr := ctxComp.StartComposition(ec, sel.range,
                Self as ITfCompositionSink, FComposition);
              WLog(Format('  StartComp hr=%s compNil=%s',
                [IntToHex(hr, 8), BoolToStr(FComposition = nil, True)]));
              if Succeeded(hr) and (FComposition <> nil) then
              begin
                FComposition.GetRange(range);
                if range <> nil then
                  WLog(Format('  SetText hr=%s',
                    [IntToHex(range.SetText(ec, 0, PWideChar(AText), Length(AText)), 8)]));
              end;
            end
            else
              WLog('  no ITfContextComposition');
          end;
        end
        else
        begin
          FComposition.GetRange(range);
          if range <> nil then
            WLog(Format('  SetText2 hr=%s',
              [IntToHex(range.SetText(ec, 0, PWideChar(AText), Length(AText)), 8)]));
        end;
      end;
    eoCommit:
      begin
        if FComposition <> nil then
        begin
          FComposition.GetRange(range);
          if range <> nil then
            range.SetText(ec, 0, PWideChar(AText), Length(AText));
          FComposition.EndComposition(ec);
          FComposition := nil;
        end
        else
        begin
          fetched := 0;
          sel.range := nil;
          if Succeeded(FContext.GetSelection(ec, TF_DEFAULT_SELECTION, 1, sel,
            fetched)) and (sel.range <> nil) then
            sel.range.SetText(ec, 0, PWideChar(AText), Length(AText));
        end;
      end;
    eoCancel:
      begin
        if FComposition <> nil then
        begin
          FComposition.GetRange(range);
          if range <> nil then
            range.SetText(ec, 0, PWideChar(''), 0);
          FComposition.EndComposition(ec);
          FComposition := nil;
        end;
      end;
  end;

  if FCandWnd <> nil then
  begin
    if (AOp = eoUpdate) and (Length(FCands) > 0) and (FComposition <> nil) then
    begin
      FComposition.GetRange(range);
      if range <> nil then
      begin
        rc := Rect(0, 0, 0, 0);
        view := nil;
        if Succeeded(FContext.GetActiveView(view)) and (view <> nil) then
          view.GetTextExt(ec, range, rc, clipped);
        SetLength(items, Length(FCands));
        for idx := 0 to High(FCands) do
          items[idx] := FCands[idx].Text;
        FCandWnd.ShowAt(FCode, items, rc.Left, rc.Bottom + 2);
      end;
    end
    else
      FCandWnd.HideWindow;
  end;
end;

function TWubiTextService.OnTestKeyDown(const pic: ITfContext; wParam: WPARAM;
  lParam: LPARAM; out pfEaten: Integer): HResult;
begin
  UpdateFocus(pic);
  if wParam = VK_SHIFT then
  begin
    // Record Shift state here (OnTestKeyDown runs for every key), but do NOT
    // eat Shift, so the application keeps native Shift (caps/symbols/uppercase).
    FShiftDown := True;
    FShiftOther := False;
    FShiftRight := (((lParam shr 16) and $FF) = $36); // Right Shift = 0x36
    pfEaten := 0;
    WLog(Format('TestKey SHIFT down right=%s', [BoolToStr(FShiftRight, True)]));
    Result := S_OK;
    Exit;
  end;
  if FShiftDown then
    FShiftOther := True;
  pfEaten := Ord(ShouldEat(wParam));
  WLog(Format('TestKey wParam=%d eat=%d', [wParam, pfEaten]));
  Result := S_OK;
end;

function TWubiTextService.OnTestKeyUp(const pic: ITfContext; wParam: WPARAM;
  lParam: LPARAM; out pfEaten: Integer): HResult;
begin
  pfEaten := 0;
  if wParam = VK_SHIFT then
  begin
    // OnTestKeyUp runs for every key-up. A bare Shift click (no other key in
    // between) toggles Chinese/English; both Left and Right Shift work.
    if FShiftDown and (not FShiftOther) then
    begin
      SetChineseMode(not FChineseMode);
      WLog(Format('Shift toggle -> cn=%s', [BoolToStr(FChineseMode, True)]));
    end;
    FShiftDown := False;
    FShiftOther := False;
  end;
  Result := S_OK;
end;

function TWubiTextService.OnKeyDown(const pic: ITfContext; wParam: WPARAM;
  lParam: LPARAM; out pfEaten: Integer): HResult;
var
  c: Char;
  n: Integer;
begin
  pfEaten := 0;
  Result := S_OK;
  UpdateFocus(pic);
  WLog(Format('KeyDown wParam=%d code0=[%s] cn=%s',
    [wParam, FCode, BoolToStr(FChineseMode, True)]));
  if not ShouldEat(wParam) then
    Exit;
  pfEaten := 1;

  if (wParam >= Ord('A')) and (wParam <= Ord('Z')) then
  begin
    if Length(FCode) < 4 then
    begin
      c := Chr(wParam);
      if (c >= 'A') and (c <= 'Z') then
        c := Chr(Ord(c) + 32);
      FCode := FCode + c;
      RefreshCandidates;
      RequestEdit(eoUpdate, FCode);
    end;
  end
  else if wParam = VK_SPACE then
  begin
    if Length(FCands) > 0 then
      CommitIndex(0)
    else
      CancelCompose;
  end
  else if (wParam >= Ord('1')) and (wParam <= Ord('9')) then
  begin
    n := Integer(wParam) - Ord('1');
    if n <= High(FCands) then
      CommitIndex(n)
    else
      CancelCompose;
  end
  else if wParam = VK_BACK then
  begin
    if FCode <> '' then
    begin
      Delete(FCode, Length(FCode), 1);
      if FCode = '' then
        CancelCompose
      else
      begin
        RefreshCandidates;
        RequestEdit(eoUpdate, FCode);
      end;
    end;
  end
  else if wParam = VK_ESCAPE then
    CancelCompose;
end;

function TWubiTextService.OnKeyUp(const pic: ITfContext; wParam: WPARAM;
  lParam: LPARAM; out pfEaten: Integer): HResult;
begin
  pfEaten := 0;
  Result := S_OK;

end;

function TWubiTextService.OnPreservedKey(const pic: ITfContext;
  var rguid: TGUID; out pfEaten: Integer): HResult;
begin
  pfEaten := 0;
  Result := S_OK;
end;

procedure TWubiTextService.CommitIndex(Index: Integer);
var
  t: string;
begin
  if (Index < 0) or (Index > High(FCands)) then
    Exit;
  t := FCands[Index].Text;
  FCode := '';
  FCands := nil;
  RequestEdit(eoCommit, t);
end;

procedure TWubiTextService.CancelCompose;
begin
  FCode := '';
  FCands := nil;
  RequestEdit(eoCancel, '');
end;

procedure TWubiTextService.SetChineseMode(AChinese: Boolean);
begin
  // No-op when the requested mode is already active (so pressing the
  // matching Shift again does not disturb an in-progress composition).
  if FChineseMode = AChinese then
    Exit;
  // Drop any in-progress composition before switching mode.
  if FCode <> '' then
  begin
    FCode := '';
    FCands := nil;
    RequestEdit(eoCancel, '');
  end;
  FChineseMode := AChinese;
  WLog(Format('Set Chinese mode=%s', [BoolToStr(FChineseMode, True)]));
end;

procedure TWubiTextService.DoCandidateClick(Index: Integer);
begin
  CommitIndex(Index);
end;

procedure TWubiTextService.DoUninstall;
var
  dir, bat: string;
begin
  dir := ExtractFilePath(DictPath);
  bat := dir + 'uninstall.bat';
  WLog('Uninstall requested bat=' + bat);
  // "确定卸载 王旁-五笔输入法 吗？"
  if MessageBoxW(0,
    PWideChar(#$786E#$5B9A#$5378#$8F7D#$0020#$738B#$65C1#$002D#$4E94#$7B14#$8F93#$5165#$6CD5#$0020#$5417#$FF1F),
    PWideChar(#$738B#$65C1#$002D#$4E94#$7B14#$8F93#$5165#$6CD5),
    MB_YESNO or MB_ICONQUESTION) <> IDYES then
    Exit;
  if FileExists(bat) then
    ShellExecuteW(0, 'runas', PWideChar(bat), nil, PWideChar(dir), SW_SHOWNORMAL)
  else
    // "未找到卸载脚本："
    MessageBoxW(0,
      PWideChar(#$672A#$627E#$5230#$5378#$8F7D#$811A#$672C#$FF1A),
      PWideChar(#$738B#$65C1#$002D#$4E94#$7B14#$8F93#$5165#$6CD5),
      MB_ICONWARNING);
end;

function TWubiTextService.OnCompositionTerminated(ecWrite: TfEditCookie;
  const pComposition: ITfComposition): HResult;
begin
  FComposition := nil;
  FCode := '';
  FCands := nil;
  if FCandWnd <> nil then
    FCandWnd.HideWindow;
  Result := S_OK;
end;

end.