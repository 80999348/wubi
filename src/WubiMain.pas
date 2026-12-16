unit WubiMain;

{ Main window of the standalone Wubi (86) typing program.
  The window is built entirely in code (no .dfm) so it compiles
  cleanly with the command line dcc32 compiler.

  Typing model:
    - Letters a..z are captured to build the Wubi code buffer.
    - The candidate bar shows matching characters/words.
    - Space commits the first candidate, digit 1..9 commits that one.
    - Backspace removes the last code letter, Esc cancels the buffer.
    - Other characters (punctuation, etc.) pass through normally. }

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes,
  Vcl.Forms, Vcl.Controls, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.ComCtrls,
  Vcl.Graphics, Vcl.Imaging.pngimage, Winapi.Windows,
  WubiEngine;

type
  TfrmMain = class(TForm)
  private
    FTopBar: TPanel;
    FLblTitle: TLabel;
    FChkEnglish: TCheckBox;
    FBox: TMemo;
    FCandBar: TPanel;
    FLblCode: TLabel;
    FCandHost: TPanel;
    FStatus: TStatusBar;
    FEngine: TWubiEngine;
    FCode: string;
    FCands: TArray<TCandidate>;
    FDictPath: string;
    procedure BuildUI;
    procedure LoadDict(const FileName: string);
    procedure MemoKeyPress(Sender: TObject; var Key: Char);
    procedure MemoKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ChkEnglishClick(Sender: TObject);
    procedure CandClick(Sender: TObject);
    procedure ClearCandidates;
    procedure UpdateCandidates;
    procedure CommitCandidate(Index: Integer);
    procedure SetStatus(const S: string);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure PrepareDemo;
    procedure RenderScreenshot(const FileName: string);
    function SimulateCompose(const Code: string; CandIndex: Integer): string;
    property DictPath: string read FDictPath write FDictPath;
  end;

implementation

const
  UA_FONT = 'Microsoft YaHei';

constructor TfrmMain.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  FDictPath := 'dat\wubi86.dict.txt';
  FEngine := TWubiEngine.Create;
  FCode := '';
  BuildUI;
  LoadDict(FDictPath);
end;

destructor TfrmMain.Destroy;
begin
  FEngine.Free;
  inherited;
end;

procedure TfrmMain.BuildUI;
begin
  Caption := '五笔86 打字练习';
  Width := 940;
  Height := 660;
  Position := poScreenCenter;
  Color := clWhite;
  Font.Name := UA_FONT;
  Font.Size := 10;

  // ---- top bar ----
  FTopBar := TPanel.Create(Self);
  FTopBar.Parent := Self;
  FTopBar.Align := alTop;
  FTopBar.Height := 46;
  FTopBar.BevelOuter := bvNone;
  FTopBar.Color := $00F0ECE4;

  FLblTitle := TLabel.Create(Self);
  FLblTitle.Parent := FTopBar;
  FLblTitle.AutoSize := False;
  FLblTitle.SetBounds(14, 11, 320, 26);
  FLblTitle.Font.Name := UA_FONT;
  FLblTitle.Font.Size := 14;
  FLblTitle.Font.Style := [fsBold];
  FLblTitle.Caption := '五笔86 打字练习';

  FChkEnglish := TCheckBox.Create(Self);
  FChkEnglish.Parent := FTopBar;
  FChkEnglish.SetBounds(Width - 160, 13, 120, 22);
  FChkEnglish.Caption := '英文模式';
  FChkEnglish.OnClick := ChkEnglishClick;

  // ---- status bar (create first so candidate bar stacks above) ----
  FStatus := TStatusBar.Create(Self);
  FStatus.Parent := Self;
  FStatus.SimplePanel := True;
  FStatus.SimpleText := '就绪';

  // ---- candidate bar ----
  FCandBar := TPanel.Create(Self);
  FCandBar.Parent := Self;
  FCandBar.Align := alBottom;
  FCandBar.Height := 54;
  FCandBar.BevelOuter := bvNone;
  FCandBar.Color := $00FAF6EE;

  FLblCode := TLabel.Create(Self);
  FLblCode.Parent := FCandBar;
  FLblCode.AutoSize := False;
  FLblCode.SetBounds(14, 15, 150, 24);
  FLblCode.Font.Name := UA_FONT;
  FLblCode.Font.Size := 12;
  FLblCode.Font.Style := [fsBold];
  FLblCode.Font.Color := $00804000;
  FLblCode.Caption := '';

  FCandHost := TPanel.Create(Self);
  FCandHost.Parent := FCandBar;
  FCandHost.BevelOuter := bvNone;
  FCandHost.Color := $00FAF6EE;
  FCandHost.SetBounds(170, 6, Width - 190, 42);

  // ---- text box ----
  FBox := TMemo.Create(Self);
  FBox.Parent := Self;
  FBox.Align := alClient;
  FBox.ScrollBars := ssBoth;
  FBox.Font.Name := UA_FONT;
  FBox.Font.Size := 18;
  FBox.WordWrap := True;
  FBox.BorderStyle := bsNone;
  FBox.OnKeyPress := MemoKeyPress;
  FBox.OnKeyDown := MemoKeyDown;

  ActiveControl := FBox;
end;

procedure TfrmMain.LoadDict(const FileName: string);
begin
  try
    FEngine.LoadFromFile(FileName);
    SetStatus(Format('就绪 · 码表已加载 %d 条 · 输入字母开始五笔编码', [FEngine.EntryCount]));
  except
    on E: Exception do
      SetStatus('码表加载失败: ' + E.Message);
  end;
end;

procedure TfrmMain.SetStatus(const S: string);
begin
  FStatus.SimpleText := S;
end;

procedure TfrmMain.ChkEnglishClick(Sender: TObject);
begin
  if FChkEnglish.Checked then
  begin
    FCode := '';
    UpdateCandidates;
    SetStatus('英文模式：字母直接输入文本');
  end
  else
    SetStatus('五笔模式：输入字母编码后按空格/数字选字');
  FBox.SetFocus;
end;

procedure TfrmMain.ClearCandidates;
begin
  while FCandHost.ControlCount > 0 do
    FCandHost.Controls[0].Free;
end;

procedure TfrmMain.UpdateCandidates;
var
  i, x: Integer;
  lbl: TLabel;
begin
  ClearCandidates;
  if FCode = '' then
  begin
    FCands := nil;
    FLblCode.Caption := '';
    Exit;
  end;

  FCands := FEngine.Query(FCode, 9);
  FLblCode.Caption := '编码 ' + FCode;

  x := 4;
  for i := 0 to High(FCands) do
  begin
    lbl := TLabel.Create(FCandHost);
    lbl.Parent := FCandHost;
    lbl.AutoSize := True;
    lbl.Font.Name := UA_FONT;
    lbl.Font.Size := 16;
    if i = 0 then
    begin
      lbl.Font.Style := [fsBold];
      lbl.Font.Color := $00CC3300;   // highlight first (default, commit by Space)
    end;
    lbl.Caption := IntToStr(i + 1) + '.' + FCands[i].Text;
    lbl.Tag := i;
    lbl.Cursor := crHandPoint;
    lbl.OnClick := CandClick;
    lbl.Top := 6;
    lbl.Left := x;
    x := x + lbl.Width + 20;
  end;
end;

procedure TfrmMain.CommitCandidate(Index: Integer);
var
  t: string;
begin
  if (Index < 0) or (Index > High(FCands)) then Exit;
  t := FCands[Index].Text;
  FBox.SelText := t;             // insert at caret, replaces selection
  FCode := '';
  UpdateCandidates;
  FBox.SetFocus;
  SetStatus('已上屏: ' + t);
end;

procedure TfrmMain.CandClick(Sender: TObject);
begin
  CommitCandidate(TLabel(Sender).Tag);
end;

procedure TfrmMain.MemoKeyPress(Sender: TObject; var Key: Char);
var
  n: Integer;
begin
  if FChkEnglish.Checked then Exit;

  if CharInSet(Key, ['a'..'z', 'A'..'Z']) then
  begin
    FCode := FCode + LowerCase(Key);
    Key := #0;
    UpdateCandidates;
    SetStatus('编码 ' + FCode + ' · ' + IntToStr(Length(FCands)) + ' 个候选');
  end
  else if Key = #8 then   // Backspace
  begin
    if FCode <> '' then
    begin
      Delete(FCode, Length(FCode), 1);
      Key := #0;
      UpdateCandidates;
      SetStatus('编码 ' + FCode);
    end;
  end
  else if Key = ' ' then  // Space commits first candidate
  begin
    if FCode <> '' then
    begin
      Key := #0;
      if Length(FCands) > 0 then
        CommitCandidate(0)
      else
      begin
        FCode := '';
        UpdateCandidates;
      end;
    end;
  end
  else if (Key >= '1') and (Key <= '9') then
  begin
    if FCode <> '' then
    begin
      Key := #0;
      n := Ord(Key) - Ord('1');
      if n < Length(FCands) then
        CommitCandidate(n)
      else
      begin
        FCode := '';
        UpdateCandidates;
      end;
    end;
  end
  else
  begin
    // other characters: cancel composing buffer, then let char pass through
    if FCode <> '' then
    begin
      FCode := '';
      UpdateCandidates;
    end;
  end;
end;

procedure TfrmMain.MemoKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    if FCode <> '' then
    begin
      FCode := '';
      UpdateCandidates;
      Key := 0;
      SetStatus('已取消编码');
    end;
  end;
end;

procedure TfrmMain.PrepareDemo;
begin
  FBox.Text := '五笔86 输入法演示' + sLineBreak +
    '我 你 好 中国 我们 世界 —— 下方的候选条正在演示输入码 a 的候选字。';
  FBox.SelStart := Length(FBox.Text);
  FCode := 'a';
  UpdateCandidates;
  SetStatus('编码 a  →  空格选「工」，或按 1~9 选择其他候选');
end;

function TfrmMain.SimulateCompose(const Code: string; CandIndex: Integer): string;
begin
  FBox.Text := '';
  FBox.SelStart := 0;
  FCode := Code;
  UpdateCandidates;
  if (CandIndex >= 0) and (CandIndex <= High(FCands)) then
    CommitCandidate(CandIndex)
  else
  begin
    FCode := '';
    UpdateCandidates;
  end;
  Result := FBox.Text;
end;

procedure TfrmMain.RenderScreenshot(const FileName: string);
var
  bmp: Vcl.Graphics.TBitmap;
  png: TPngImage;
begin
  bmp := Vcl.Graphics.TBitmap.Create;
  try
    bmp.Width := Self.Width;
    bmp.Height := Self.Height;
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(Rect(0, 0, bmp.Width, bmp.Height));
    Self.PaintTo(bmp.Canvas, 0, 0);
    png := TPngImage.Create;
    try
      png.Assign(bmp);
      png.SaveToFile(FileName);
    finally
      png.Free;
    end;
  finally
    bmp.Free;
  end;
end;

end.