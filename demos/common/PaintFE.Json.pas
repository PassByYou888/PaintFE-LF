unit PaintFE.Json;
{ ============================================================================
  PaintFE.Json - the only place in the PaintFE-LF Pascal bridge that touches
  JSON internals (non-mutating lookups, fresh-root parsing, UTF-8 bytes on wire)
  plus a small string quoter used to assemble request bodies as text.
  Same conventions as Caption.Json / TTS.Json / CTranslate2.Json.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  PaintFE.Types;

function PAParseBytes(const buff: TBytes): TZ_JsonObject;
function PAParseText(const s: TPascalString): TZ_JsonObject;
function PAJsonBytes(root: TZ_JsonObject): TBytes;

function PAGetS(root: TZ_JsonObject; const Name: string): TPascalString; overload;
function PAGetS(root: TZ_JsonObject; const Name: string; const Def: TPascalString): TPascalString; overload;
function PAGetF(root: TZ_JsonObject; const Name: string; Def: Double = 0): Double;
function PAGetI(root: TZ_JsonObject; const Name: string; Def: Integer = 0): Integer;
function PAGetI64(root: TZ_JsonObject; const Name: string; Def: Int64 = 0): Int64;
function PAGetB(root: TZ_JsonObject; const Name: string; Def: Boolean = False): Boolean;

function PAObj(root: TZ_JsonObject; const Name: string): TZ_JsonObject;
function PAArr(root: TZ_JsonObject; const Name: string): TZ_JsonArray;
function PAGetStrArray(root: TZ_JsonObject; const Name: string): TPAINTFEStringArray;

function PANewObject: TZ_JsonObject;
procedure PASetS(root: TZ_JsonObject; const Name: string; const Value: TPascalString); overload;
procedure PASetS(root: TZ_JsonObject; const Name: string; const Value: string); overload;
procedure PASetF(root: TZ_JsonObject; const Name: string; Value: Double);
procedure PASetI(root: TZ_JsonObject; const Name: string; Value: Integer);

{ Quote a plain string as a JSON string literal (with surrounding quotes). }
function PAQuote(const s: string): string;
{ Format a float for JSON: dot decimal separator regardless of locale. }
function PAFloatStr(v: Double): string;

implementation

{ ---------------------------------------------------------------- parsing }

function PAParseBytes(const buff: TBytes): TZ_JsonObject;
begin
  Result := nil;
  if Length(buff) = 0 then
    Exit;
  Result := TZ_JsonObject.Create;
  try
    Result.Parae(buff);
    if Result.Count < 0 then
      FreeAndNil(Result);
  except
    FreeAndNil(Result);
  end;
end;

function PAParseText(const s: TPascalString): TZ_JsonObject;
begin
  Result := PAParseBytes(s.Bytes);
end;

function PAJsonBytes(root: TZ_JsonObject): TBytes;
var
  js: TZ_JsonString;
begin
  Result := nil;
  if root = nil then
    Exit;
  js := root.ToJSONString(False);
  Result := js.Bytes;
end;

{ ---------------------------------------------------------------- getters }

function PAGetS(root: TZ_JsonObject; const Name: string): TPascalString;
begin
  Result := PAGetS(root, Name, '');
end;

function PAGetS(root: TZ_JsonObject; const Name: string; const Def: TPascalString): TPascalString;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.S[Name]
  else
    Result := Def;
end;

function PAGetF(root: TZ_JsonObject; const Name: string; Def: Double): Double;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.F[Name]
  else
    Result := Def;
end;

function PAGetI(root: TZ_JsonObject; const Name: string; Def: Integer): Integer;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.I[Name]
  else
    Result := Def;
end;

function PAGetI64(root: TZ_JsonObject; const Name: string; Def: Int64): Int64;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.L[Name]
  else
    Result := Def;
end;

function PAGetB(root: TZ_JsonObject; const Name: string; Def: Boolean): Boolean;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.B[Name]
  else
    Result := Def;
end;

function PAObj(root: TZ_JsonObject; const Name: string): TZ_JsonObject;
begin
  Result := nil;
  if (root = nil) or (not root.Exists(Name)) then
    Exit;
  try
    Result := root.O[Name];
  except
    Result := nil;
  end;
end;

function PAArr(root: TZ_JsonObject; const Name: string): TZ_JsonArray;
begin
  Result := nil;
  if (root = nil) or (not root.Exists(Name)) then
    Exit;
  try
    Result := root.A[Name];
  except
    Result := nil;
  end;
end;

function PAGetStrArray(root: TZ_JsonObject; const Name: string): TPAINTFEStringArray;
var
  arr: TZ_JsonArray;
  i: Integer;
begin
  Result := nil;
  arr := PAArr(root, Name);
  if arr = nil then
    Exit;
  SetLength(Result, arr.Count);
  for i := 0 to arr.Count - 1 do
    Result[i] := TPascalString(arr.S[i]);
end;

{ ---------------------------------------------------------------- setters }

function PANewObject: TZ_JsonObject;
begin
  Result := TZ_JsonObject.Create;
end;

procedure PASetS(root: TZ_JsonObject; const Name: string; const Value: TPascalString);
begin
  if root <> nil then
    root.S[Name] := Value.Text;
end;

procedure PASetS(root: TZ_JsonObject; const Name: string; const Value: string);
begin
  if root <> nil then
    root.S[Name] := Value;
end;

procedure PASetF(root: TZ_JsonObject; const Name: string; Value: Double);
begin
  if root <> nil then
    root.F[Name] := Value;
end;

procedure PASetI(root: TZ_JsonObject; const Name: string; Value: Integer);
begin
  if root <> nil then
    root.I[Name] := Value;
end;

{ ---------------------------------------------------------------- quoting }

function PAQuote(const s: string): string;
var
  i: Integer;
  c: Char;
  u: Integer;
begin
  Result := '"';
  for i := 1 to Length(s) do
    begin
      c := s[i];
      case c of
        '"': Result := Result + '\"';
        '\': Result := Result + '\\';
        #8: Result := Result + '\b';
        #9: Result := Result + '\t';
        #10: Result := Result + '\n';
        #12: Result := Result + '\f';
        #13: Result := Result + '\r';
        #0..#7, #11, #14..#31:
          begin
            u := Ord(c);
            Result := Result + '\u' + LowerCase(IntToHex(u, 4));
          end;
      else
        Result := Result + c;
      end;
    end;
  Result := Result + '"';
end;

function PAFloatStr(v: Double): string;
var
  fs: TFormatSettings;
begin
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  fs.ThousandSeparator := #0;
  Result := FloatToStr(v, fs);
end;

end.