program WubiSmoke;

{ In-process TSF functional test for the Wubi text service.
  Creates a TSF thread manager + document/context, activates the Wubi
  service via CoCreateInstance (per-user registration), then dispatches
  keys through ITfKeystrokeMgr and reports whether they are eaten.
  Result is written to smoke_result.txt. }

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.Classes,
  Winapi.Windows, Winapi.ActiveX, Winapi.Msctf,
  WubiTsfGuids;

var
  Log: TStringList;

procedure L(const S: string);
begin
  Log.Add(S);
  Writeln(S);
end;

var
  tm: ITfThreadMgr;
  tid: TfClientId;
  dm: ITfDocumentMgr;
  ctx: ITfContext;
  ec: TfEditCookie;
  svc: ITfTextInputProcessor;
  ksm: ITfKeystrokeMgr;
  hr: HResult;
  eaten: Integer;

begin
  Log := TStringList.Create;
  try
    CoInitialize(nil);

    hr := TF_CreateThreadMgr(PPTfThreadMgr(@tm));
    L(Format('CreateThreadMgr hr=%x tm=%s', [hr, BoolToStr(tm <> nil, True)]));

    if tm <> nil then
    begin
      hr := tm.Activate(tid);
      L(Format('tm.Activate tid=%d hr=%x', [tid, hr]));
      hr := tm.CreateDocumentMgr(dm);
      L(Format('CreateDocumentMgr hr=%x dm=%s', [hr, BoolToStr(dm <> nil, True)]));
      if dm <> nil then
      begin
        hr := dm.CreateContext(tid, 0, nil, ctx, ec);
        L(Format('CreateContext hr=%x ctx=%s', [hr, BoolToStr(ctx <> nil, True)]));
        if ctx <> nil then
        begin
          dm.Push(ctx);
          tm.SetFocus(dm);
          L('context pushed + focused');
        end;
      end;
    end;

    hr := CoCreateInstance(CLSID_WubiTextService, nil, CLSCTX_INPROC_SERVER,
      IID_ITfTextInputProcessor, svc);
    L(Format('CoCreateInstance hr=%x svc=%s', [hr, BoolToStr(svc <> nil, True)]));

    if svc <> nil then
    begin
      hr := svc.Activate(tm, tid);
      L(Format('svc.Activate hr=%x', [hr]));
    end;

    if Supports(tm, ITfKeystrokeMgr, ksm) then
    begin
      eaten := 0; hr := ksm.KeyDown(Ord('5'), 0, eaten);
      L(Format('KeyDown "5" eaten=%d (expect 0)', [eaten]));
      eaten := 0; hr := ksm.KeyDown(Ord('W'), 0, eaten);
      L(Format('KeyDown "W" eaten=%d (expect 1)', [eaten]));
      eaten := 0; hr := ksm.KeyDown(Ord('Q'), 0, eaten);
      L(Format('KeyDown "Q" eaten=%d (expect 1)', [eaten]));
      eaten := 0; hr := ksm.KeyDown(VK_SPACE, 0, eaten);
      L(Format('KeyDown SPACE eaten=%d (expect 1)', [eaten]));
      eaten := 0; hr := ksm.TestKeyDown(Ord('A'), 0, eaten);
      L(Format('TestKeyDown "A" eaten=%d (expect 1)', [eaten]));
    end
    else
      L('no keystroke mgr');

    if svc <> nil then
      svc.Deactivate;

    CoUninitialize;
    Log.SaveToFile('smoke_result.txt', TEncoding.UTF8);
    Writeln('saved smoke_result.txt');
  finally
    Log.Free;
  end;
end.