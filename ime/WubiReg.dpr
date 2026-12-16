program WubiReg;

{ Registration helper for the Wubi TSF text service.
  Usage:
    WubiReg register   [dll_path]
    WubiReg unregister [dll_path]
  It performs COM class registration (via the DLL's DllRegisterServer),
  TSF profile + category registration, and adds/removes the TIP in the
  current user's language list via input.dll. }

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.Classes,
  Winapi.Windows, Winapi.ActiveX, Winapi.Msctf,
  WubiTsfGuids;

type
  TInstallLayoutOrTipUserReg = function(pszUserReg, pszSystemReg,
    pszSoftwareReg, psz: LPCWSTR; dwFlags: DWORD): BOOL; stdcall;

function DoComRegister(const DllPath: string; doRegister: Boolean): Boolean;
type
  TRegProc = function: HResult; stdcall;
var
  h: HMODULE;
  p: TRegProc;
  name: PChar;
begin
  Result := False;
  h := LoadLibrary(PChar(DllPath));
  if h = 0 then
  begin
    Writeln('  LoadLibrary failed: ', SysErrorMessage(GetLastError));
    Exit;
  end;
  try
    if doRegister then
      name := 'DllRegisterServer'
    else
      name := 'DllUnregisterServer';
    p := GetProcAddress(h, name);
    if not Assigned(p) then
    begin
      Writeln('  ', name, ' not found');
      Exit;
    end;
    Result := Succeeded(p());
  finally
    FreeLibrary(h);
  end;
end;

function ApplyTipUserReg(const clsid, prof: TGUID; enable: Boolean): Boolean;
var
  h: HMODULE;
  p: TInstallLayoutOrTipUserReg;
  s: WideString;
  flags: DWORD;
begin
  Result := False;
  h := LoadLibrary('input.dll');
  if h = 0 then
  begin
    Writeln('  LoadLibrary(input.dll) failed');
    Exit;
  end;
  try
    p := GetProcAddress(h, 'InstallLayoutOrTipUserReg');
    if not Assigned(p) then
      p := GetProcAddress(h, 'InputLayoutOrTipUserReg');
    if not Assigned(p) then
    begin
      Writeln('  InstallLayoutOrTipUserReg not found');
      Exit;
    end;
    s := WideString(Format('0x%.4x:%s%s',
      [WUBI_LANGID, GUIDToString(clsid), GUIDToString(prof)]));
    if enable then
      flags := 0
    else
      flags := 1; // ILOT_UNINSTALL
    Result := p(nil, nil, nil, PWideChar(s), flags);
    Writeln('  InstallLayoutOrTipUserReg(', s, ') => ', Ord(Result));
  finally
    FreeLibrary(h);
  end;
end;

function RegisterProfile(doRegister: Boolean): Boolean;
var
  profiles: ITfInputProcessorProfiles;
  catmgr: ITfCategoryMgr;
  hr: HResult;
  clsid, prof, cat: TGUID;
  desc: WideString;
begin
  Result := False;
  clsid := CLSID_WubiTextService;
  prof := GUID_WubiProfile;
  profiles := nil;

  hr := TF_CreateInputProcessorProfiles(PPTfInputProcessorProfiles(@profiles));
  if Failed(hr) or (profiles = nil) then
  begin
    Writeln('  TF_CreateInputProcessorProfiles failed: ', IntToHex(hr, 8));
    Exit;
  end;

  if doRegister then
  begin
    hr := profiles.Register(clsid);
    Writeln('  profiles.Register => ', IntToHex(hr, 8));

    desc := WideString(#$738B#$65C1#$002D#$4E94#$7B14#$8F93#$5165#$6CD5); // WangPang Wubi IME
    hr := profiles.AddLanguageProfile(clsid, WUBI_LANGID, prof,
      PWideChar(desc), Length(desc), nil, 0, 0);
    Writeln('  AddLanguageProfile => ', IntToHex(hr, 8));

    hr := profiles.EnableLanguageProfile(clsid, WUBI_LANGID, prof, 1);
    Writeln('  EnableLanguageProfile => ', IntToHex(hr, 8));

    catmgr := nil;
    if Succeeded(TF_CreateCategoryMgr(PPtfCategoryMgr(@catmgr))) then
    begin
      cat := GUID_TFCAT_TIP_KEYBOARD;
      hr := catmgr.RegisterCategory(clsid, cat, clsid);
      Writeln('  RegisterCategory(KEYBOARD) => ', IntToHex(hr, 8));
      cat := GUID_TFCAT_TIPCAP_IMMERSIVESUPPORT;
      hr := catmgr.RegisterCategory(clsid, cat, clsid);
      Writeln('  RegisterCategory(IMMERSIVE) => ', IntToHex(hr, 8));
    end;

    Result := ApplyTipUserReg(clsid, prof, True);
  end
  else
  begin
    ApplyTipUserReg(clsid, prof, False);

    catmgr := nil;
    if Succeeded(TF_CreateCategoryMgr(PPtfCategoryMgr(@catmgr))) then
    begin
      cat := GUID_TFCAT_TIP_KEYBOARD;
      catmgr.UnregisterCategory(clsid, cat, clsid);
      cat := GUID_TFCAT_TIPCAP_IMMERSIVESUPPORT;
      catmgr.UnregisterCategory(clsid, cat, clsid);
    end;
    profiles.RemoveLanguageProfile(clsid, WUBI_LANGID, prof);
    profiles.Unregister(clsid);
    Result := True;
  end;
end;

var
  mode, dllPath: string;
  doReg: Boolean;
begin
  if ParamCount < 1 then
  begin
    Writeln('Usage: WubiReg register|unregister [dll_path]');
    Halt(1);
  end;
  mode := ParamStr(1);
  doReg := SameText(mode, 'register');
  if ParamCount >= 2 then
    dllPath := ParamStr(2)
  else
    dllPath := ExtractFilePath(ParamStr(0)) + 'WubiTsfServer.dll';

  Writeln('Mode: ', mode, '  DLL: ', dllPath);
  CoInitialize(nil);
  try
    if doReg then
    begin
      Writeln('COM registration: ', DoComRegister(dllPath, True));
      Writeln('Profile registration: ', RegisterProfile(True));
    end
    else
    begin
      Writeln('Profile unregister: ', RegisterProfile(False));
      Writeln('COM unregistration: ', DoComRegister(dllPath, False));
    end;
  finally
    CoUninitialize;
  end;
  Writeln('Done.');
end.