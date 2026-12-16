program WubiIME;

{ Standalone Wubi 86 typing program (VCL, code-built UI).
  Commands:
    (none)     GUI typing window.
    /shot      render docs\screenshot.png then exit (log: docs\run_log.txt)
    /selftest  run UI end-to-end compose test -> docs\selftest.txt then exit }

uses
  System.SysUtils, System.Classes,
  Vcl.Forms,
  WubiEngine in '..\src\WubiEngine.pas',
  WubiMain in '..\src\WubiMain.pas';

var
  frmMain: TfrmMain;
  Log, ST: TStringList;

procedure Compose(const Code: string; Idx: Integer; const Expected: string);
var
  got: string;
begin
  got := frmMain.SimulateCompose(Code, Idx);
  ST.Add(Format('%-6s idx=%d -> [%s]  %s',
    [Code, Idx, got, BoolToStr(got = Expected, True)]));
end;

begin
  Log := TStringList.Create;
  try
    Log.Add('step: initialize');
    Application.Initialize;
    Log.Add('step: createform');
    Application.CreateForm(TfrmMain, frmMain);
    Log.Add('step: form created');

    if FindCmdLineSwitch('selftest', ['-', '/'], True) then
    begin
      frmMain.Show;
      Application.ProcessMessages;
      ST := TStringList.Create;
      try
        ST.Add('Wubi UI end-to-end compose self test');
        Compose('trnt', 0, #$6211);          // Wo (full code)
        Compose('wq',   0, #$4F60);          // Ni (level-2)
        Compose('vbg',  0, #$597D);          // Hao (level-3)
        Compose('trwu', 0, #$6211#$4EEC);    // WoMen
        Compose('khlg', 0, #$4E2D#$56FD);    // ZhongGuo
        Compose('g',    0, #$4E00);          // Yi (level-1)
        ST.SaveToFile('docs\selftest.txt', TEncoding.UTF8);
      finally
        ST.Free;
      end;
      Log.Add('step: selftest done');
      Application.Terminate;
    end
    else if FindCmdLineSwitch('shot', ['-', '/'], True) then
    begin
      Log.Add('step: show');
      frmMain.Show;
      Application.ProcessMessages;
      Log.Add('step: prepare demo');
      frmMain.PrepareDemo;
      Application.ProcessMessages;
      Log.Add('step: render screenshot');
      frmMain.RenderScreenshot('docs\screenshot.png');
      Log.Add('step: rendered OK');
      Application.Terminate;
    end
    else
    begin
      Log.Add('step: run loop');
      Log.SaveToFile('docs\run_log.txt', TEncoding.UTF8);
      Application.Run;
    end;
  except
    on E: Exception do
      Log.Add('ERROR ' + E.ClassName + ': ' + E.Message);
  end;
  try
    Log.SaveToFile('docs\run_log.txt', TEncoding.UTF8);
  finally
    Log.Free;
  end;
end.