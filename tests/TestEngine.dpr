program TestEngine;
{ Console smoke test for TWubiEngine. Uses only ASCII in source;
  non-ASCII expectations are expressed via $XXXX code points. }

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.Classes, System.StrUtils, WubiEngine;

var
  Eng: TWubiEngine;
  OutLines: TStringList;
  Pass, Fail: Integer;

procedure Dump(const Title, Input: string);
var
  Res: TArray<TCandidate>;
  i: Integer;
  Line: string;
begin
  Res := Eng.Query(Input, 9);
  Line := '[' + Title + '] input="' + Input + '" => ';
  for i := 0 to High(Res) do
  begin
    Line := Line + Res[i].Text + '(' + Res[i].Code;
    if Res[i].Exact then Line := Line + ',E';
    Line := Line + ') ';
  end;
  OutLines.Add(Line);
  if Length(Res) > 0 then
    OutLines.Add('    top1=' + Res[0].Text + ' code=' + Res[0].Code)
  else
    OutLines.Add('    (no candidate)');
end;

procedure Check(const Title, Input, Expected: string);
var
  Res: TArray<TCandidate>;
  ok: Boolean;
begin
  Res := Eng.Query(Input, 9);
  ok := (Length(Res) > 0) and (Res[0].Text = Expected);
  if ok then Inc(Pass) else Inc(Fail);
  Dump(Title, Input);
  OutLines.Add('    ' + IfThen(ok, 'PASS', 'FAIL') + ' expect top1=U+' +
    IntToHex(Ord(Expected[1]), 4));
end;

begin
  Pass := 0;
  Fail := 0;
  OutLines := TStringList.Create;
  Eng := TWubiEngine.Create;
  try
    if ParamCount >= 1 then
      Eng.LoadFromFile(ParamStr(1))
    else
      Eng.LoadFromFile('dat\wubi86.dict.txt');

    OutLines.Add('Loaded entries: ' + IntToStr(Eng.EntryCount));
    OutLines.Add('');

    // expectations use unicode code points:
    // 工=5DE5 我=6211 你=4F60 好=597D 一=4E00
    // 我们=6211 4EEC  中国=4E2D 56FD
    Check('L1 a',    'a',    #$5DE5);            // Gong (level-1 short code)
    Check('L1 g',    'g',    #$4E00);            // Yi
    Check('L2 wq',   'wq',   #$4F60);            // Ni (level-2)
    Check('L3 vbg',  'vbg',  #$597D);            // Hao (level-3)
    Check('Full trnt','trnt',#$6211);            // Wo (full code)
    Check('Word trwu','trwu',#$6211#$4EEC);      // WoMen
    Check('Word khlg','khlg',#$4E2D#$56FD);      // ZhongGuo
    Check('Word wx',  'tmwy',#$5FAE#$4FE1);      // WeiXin
    Dump('prefix tm', 'tm');

    OutLines.Add('');
    OutLines.Add(Format('Result: PASS=%d FAIL=%d', [Pass, Fail]));

    OutLines.SaveToFile('tests\test_output.txt', TEncoding.UTF8);
    Writeln('Loaded entries: ', Eng.EntryCount);
    Writeln(Format('PASS=%d FAIL=%d', [Pass, Fail]));
    if Fail = 0 then Writeln('ALL TESTS PASSED') else Writeln('SOME TESTS FAILED');
  finally
    Eng.Free;
    OutLines.Free;
  end;
end.