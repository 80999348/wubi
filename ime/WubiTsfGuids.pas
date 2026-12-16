unit WubiTsfGuids;

{ GUIDs, language id and TSF constants used by the Wubi text service
  and the registration tool. Kept in one unit so both agree on identity. }

interface

uses
  Winapi.Windows;

const
  CLSID_WubiTextService: TGUID = '{A1B2C3D4-1A01-4A2B-9C3D-556677889900}';
  GUID_WubiProfile:      TGUID = '{A1B2C3D4-1A02-4A2B-9C3D-556677889901}';

  WUBI_LANGID = $0804; // zh-CN

  // TSF categories (values from msctf.h, not declared by Winapi.Msctf)
  GUID_TFCAT_TIP_KEYBOARD: TGUID =
    '{34745C63-B2F0-4784-8B67-5E12C8701A31}';
  GUID_TFCAT_TIPCAP_IMMERSIVESUPPORT: TGUID =
    '{13A016DF-560B-46CD-947A-4C3AF1E0E35D}';
  GUID_TFCAT_TIPCAP_SYSTRAYSUPPORT: TGUID =
    '{25504FB4-7BAB-4BC1-9C69-CF81890F0EF5}';

  // Keyboard open/close compartment (msctf.h)
  GUID_COMPARTMENT_KEYBOARD_OPENCLOSE: TGUID =
    '{58273AAD-01BB-4164-95C6-755BA0B5162D}';

  // Edit-session flags / selection index (from msctf.h)
  TF_DEFAULT_SELECTION: LongWord = $FFFFFFFF;
  TF_ES_SYNC = $00000001;
  TF_ES_READWRITE = $00000006;
  TF_ES_ASYNCDONTCARE = $00000000;

implementation

end.