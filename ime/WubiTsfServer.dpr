library WubiTsfServer;

{ TSF text service DLL for the Wubi 86 input method (hand-written COM). }

uses
  System.SysUtils,
  WubiEngine in '..\src\WubiEngine.pas',
  WubiTsfGuids in 'WubiTsfGuids.pas',
  WubiTsfService in 'WubiTsfService.pas',
  WubiTsfModule in 'WubiTsfModule.pas';

exports
  DllGetClassObject,
  DllCanUnloadNow,
  DllRegisterServer,
  DllUnregisterServer;

begin
end.