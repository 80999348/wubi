unit WubiEngine;

{ Core Wubi (WuBi 86) input engine.
  Loads a code table of lines "code<TAB>text<TAB>weight" and
  provides prefix based candidate query. }

interface

uses
  System.SysUtils, System.Classes, System.StrUtils,
  System.Generics.Collections, System.Generics.Defaults;

type
  TCandidate = record
    Text: string;      // the character / word to be committed
    Code: string;      // its full or short input code
    Weight: Int64;     // frequency weight for ranking
    Exact: Boolean;    // True if some record's code equals the input exactly
  end;

  TWubiEngine = class
  private
    FLines: TStringList;   // sorted list of "code<TAB>text<TAB>weight"
    FLoaded: Boolean;
    function FindLowerBound(const Prefix: string): Integer;
  public
    constructor Create;
    destructor Destroy; override;
    procedure LoadFromFile(const FileName: string);
    { Return up to MaxCount candidates whose code starts with InputText. }
    function Query(const InputText: string; MaxCount: Integer = 9): TArray<TCandidate>;
    property Loaded: Boolean read FLoaded;
    function EntryCount: Integer;
  end;

implementation

constructor TWubiEngine.Create;
begin
  inherited Create;
  FLines := TStringList.Create;
  FLines.CaseSensitive := True;
  FLines.Duplicates := dupAccept;
  FLoaded := False;
end;

destructor TWubiEngine.Destroy;
begin
  FLines.Free;
  inherited;
end;

function TWubiEngine.EntryCount: Integer;
begin
  Result := FLines.Count;
end;

procedure TWubiEngine.LoadFromFile(const FileName: string);
var
  raw: TStringList;
  i, p1, p2: Integer;
  s, code, text, w: string;
begin
  raw := TStringList.Create;
  try
    raw.LoadFromFile(FileName, TEncoding.UTF8);
    FLines.Sorted := False;
    FLines.Clear;
    for i := 0 to raw.Count - 1 do
    begin
      s := raw[i];
      if s = '' then Continue;
      p1 := Pos(#9, s);
      if p1 = 0 then Continue;
      code := Copy(s, 1, p1 - 1);
      if code = '' then Continue;
      p2 := Pos(#9, s, p1 + 1);
      if p2 > 0 then
      begin
        text := Copy(s, p1 + 1, p2 - p1 - 1);
        w := Trim(Copy(s, p2 + 1, MaxInt));
      end
      else
      begin
        text := Copy(s, p1 + 1, MaxInt);
        w := '0';
      end;
      if w = '' then w := '0';
      FLines.Add(code + #9 + text + #9 + w);
    end;
    FLines.Sort;   // one-shot sort, keeps same prefix contiguous
    FLoaded := True;
  finally
    raw.Free;
  end;
end;

function TWubiEngine.FindLowerBound(const Prefix: string): Integer;
var
  lo, hi, mid: Integer;
begin
  lo := 0;
  hi := FLines.Count;
  while lo < hi do
  begin
    mid := (lo + hi) shr 1;
    if CompareStr(FLines[mid], Prefix) < 0 then
      lo := mid + 1
    else
      hi := mid;
  end;
  Result := lo;
end;

function TWubiEngine.Query(const InputText: string; MaxCount: Integer): TArray<TCandidate>;
var
  key, s, code, text, w: string;
  i, p1, p2, lo, n: Integer;
  map: TDictionary<string, TCandidate>;
  c, cand: TCandidate;
  arr: TArray<TCandidate>;
begin
  Result := nil;
  if (not FLoaded) or (InputText = '') then Exit;
  key := LowerCase(InputText);
  n := FLines.Count;
  lo := FindLowerBound(key);
  map := TDictionary<string, TCandidate>.Create;
  try
    i := lo;
    while i < n do
    begin
      s := FLines[i];
      if not StartsStr(key, s) then Break;   // StartsStr(substr, str): s starts with key
      p1 := Pos(#9, s);
      code := Copy(s, 1, p1 - 1);
      p2 := Pos(#9, s, p1 + 1);
      text := Copy(s, p1 + 1, p2 - p1 - 1);
      w := Copy(s, p2 + 1, MaxInt);
      cand.Text := text;
      cand.Code := code;
      cand.Weight := StrToInt64Def(w, 0);
      cand.Exact := (code = key);
      if map.TryGetValue(text, c) then
      begin
        if cand.Weight > c.Weight then c.Weight := cand.Weight;
        if cand.Exact then c.Exact := True;
        if Length(cand.Code) < Length(c.Code) then c.Code := cand.Code;
        map[text] := c;
      end
      else
        map.Add(text, cand);
      Inc(i);
    end;

    arr := map.Values.ToArray;
    TArray.Sort<TCandidate>(arr, TComparer<TCandidate>.Construct(
      function(const a, b: TCandidate): Integer
      begin
        // 1) exact full/short code match always comes first
        if a.Exact <> b.Exact then
        begin
          if a.Exact then Result := -1 else Result := 1;
        end
        else if a.Exact then
        begin
          // 2a) both exact: rank purely by frequency weight so that super
          //     common single chars (e.g. 我=trnt) are not pushed down by a
          //     same-code word (e.g. 特性=trnt).
          if a.Weight <> b.Weight then
          begin
            if a.Weight > b.Weight then Result := -1 else Result := 1;
          end
          else
            Result := CompareText(a.Code, b.Code);
        end
        else
        begin
          // 2b) prefix (non-exact) stage: multi-character words rank before
          //     single characters, then by weight.
          if ((Length(a.Text) > 1) <> (Length(b.Text) > 1)) then
          begin
            if Length(a.Text) > 1 then Result := -1 else Result := 1;
          end
          else if a.Weight <> b.Weight then
          begin
            if a.Weight > b.Weight then Result := -1 else Result := 1;
          end
          else
            Result := CompareText(a.Code, b.Code);
        end;
      end));

    if Length(arr) > MaxCount then
      Result := Copy(arr, 0, MaxCount)
    else
      Result := arr;
  finally
    map.Free;
  end;
end;

end.