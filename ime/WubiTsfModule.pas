unit WubiTsfModule;

{ Hand-written COM in-proc server plumbing for the Wubi text service.
  Avoids ComObj/ComServ so it builds with the RTL dcu available here.
  Registration is per-user (HKCU\Software\Classes), no elevation needed. }

interface

uses
  Winapi.Windows, Winapi.ActiveX;

function DllGetClassObject(const rclsid: TCLSID; const riid: TIID;
  out obj): HResult; stdcall;
function DllCanUnloadNow: HResult; stdcall;
function DllRegisterServer: HResult; stdcall;
function DllUnregisterServer: HResult; stdcall;

implementation

uses
  System.SysUtils, System.Classes, System.Win.Registry,
  WubiTsfGuids, WubiTsfService;

type
  TWubiClassFactory = class(TInterfacedObject, IClassFactory)
  public
    function CreateInstance(const unkOuter: IUnknown; const iid: TIID;
      out obj): HResult; stdcall;
    function LockServer(fLock: BOOL): HResult; stdcall;
  end;

function TWubiClassFactory.CreateInstance(const unkOuter: IUnknown;
  const iid: TIID; out obj): HResult;
var
  inst: IUnknown;
begin
  PPointer(@obj)^ := nil;
  if unkOuter <> nil then
    Exit(HResult($80040110)); // CLASS_E_NOAGGREGATION
  inst := TWubiTextService.Create;
  Result := inst.QueryInterface(iid, obj);
end;

function TWubiClassFactory.LockServer(fLock: BOOL): HResult;
begin
  Result := S_OK;
end;

function DllGetClassObject(const rclsid: TCLSID; const riid: TIID;
  out obj): HResult;
var
  fac: IClassFactory;
begin
  PPointer(@obj)^ := nil;
  if not IsEqualGUID(rclsid, CLSID_WubiTextService) then
    Exit(HResult($80040111)); // CLASS_E_CLASSNOTAVAILABLE
  fac := TWubiClassFactory.Create;
  Result := fac.QueryInterface(riid, obj);
end;

function DllCanUnloadNow: HResult;
begin
  Result := S_FALSE; // keep the DLL loaded for the host process lifetime
end;

function DllFileName: string;
var
  buf: array[0..MAX_PATH - 1] of Char;
  n: Integer;
begin
  n := GetModuleFileName(HInstance, buf, MAX_PATH);
  Result := Copy(buf, 1, n);
end;

function DllRegisterServer: HResult;
var
  reg: TRegistry;
  base: string;
  dll: string;
begin
  Result := E_FAIL;
  dll := DllFileName;
  base := 'Software\Classes\CLSID\' + GUIDToString(CLSID_WubiTextService);
  reg := TRegistry.Create(KEY_WRITE);
  try
    reg.RootKey := HKEY_CURRENT_USER;
    if not reg.OpenKey(base, True) then
      Exit;
    reg.WriteString('', #$738B#$65C1#$002D#$4E94#$7B14#$8F93#$5165#$6CD5); // WangPang Wubi IME
    reg.CloseKey;
    if not reg.OpenKey(base + '\InprocServer32', True) then
      Exit;
    reg.WriteString('', dll);
    reg.WriteString('ThreadingModel', 'Apartment');
    reg.CloseKey;
    Result := S_OK;
  finally
    reg.Free;
  end;
end;

function DllUnregisterServer: HResult;
var
  reg: TRegistry;
  base: string;
begin
  Result := S_OK;
  base := 'Software\Classes\CLSID\' + GUIDToString(CLSID_WubiTextService);
  reg := TRegistry.Create(KEY_WRITE);
  try
    reg.RootKey := HKEY_CURRENT_USER;
    reg.DeleteKey(base + '\InprocServer32');
    reg.DeleteKey(base);
  finally
    reg.Free;
  end;
end;

end.