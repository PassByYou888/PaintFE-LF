program paintfe_host_unit_smoke;
{ Console unit test for PaintFE.Editor.Host (FPC 3.2.2+, no LCL).
  Usage:
    paintfe_host_unit_smoke --editor=<fake_or_real_editor> \
      --input=<image> --out-dir=<dir> [--expect=ok|cancelled|meta-missing] }
{$mode delphi}{$H+}
{$CODEPAGE UTF8}

uses
  SysUtils, Classes, PaintFE.Editor.Host;

function ArgValue(const AName, ADefault: string): string;
var
  I: Integer;
  A, Prefix: string;
begin
  Result := ADefault;
  Prefix := '--' + LowerCase(AName) + '=';
  for I := 1 to ParamCount do
  begin
    A := ParamStr(I);
    if Copy(LowerCase(A), 1, Length(Prefix)) = Prefix then
      Exit(Copy(A, Length(Prefix) + 1, MaxInt));
  end;
end;

var
  EditorExe, InputFile, OutDir, Expected, OutFile, MetaFile: string;
  Host: TPaintFEEditorHost;
  Res: TPaintFEReturnResult;
  OK: Boolean;
begin
  EditorExe := ArgValue('editor', '');
  InputFile := ArgValue('input', '');
  OutDir := ArgValue('out-dir', '');
  Expected := ArgValue('expect', 'ok');
  if (EditorExe = '') or (InputFile = '') or (OutDir = '') then
  begin
    WriteLn('usage: paintfe_host_unit_smoke --editor=... --input=... --out-dir=... [--expect=ok|cancelled|meta-missing]');
    Halt(2);
  end;
  ForceDirectories(OutDir);
  OutFile := IncludeTrailingPathDelimiter(OutDir) + 'out.png';
  MetaFile := IncludeTrailingPathDelimiter(OutDir) + 'meta.json';
  Host := TPaintFEEditorHost.Create(EditorExe);
  try
    Host.RunAndWait(InputFile, OutFile, Res, MetaFile);
    WriteLn('status=', Res.StatusText, ' success=', Res.Success,
      ' format=', Res.Format, ' width=', Res.Width, ' height=', Res.Height,
      ' bytes=', Res.Bytes, ' output=', Res.OutputFile,
      ' exit=', Res.ExitCode, ' message=', Res.Message);
    OK := SameText(Res.StatusText, Expected);
    if Expected = 'ok' then
      OK := OK and Res.Success and FileExists(Res.OutputFile) and (Res.Bytes > 0);
    if Expected = 'cancelled' then
      OK := OK and (not Res.Success) and (not FileExists(OutFile));
    if Expected = 'meta-missing' then
      OK := OK and (not Res.Success) and (Res.Status = phsMetaMissing);
    if OK then
      WriteLn('PASS ', Expected)
    else
    begin
      WriteLn('FAIL expected=', Expected, ' last-error=', Host.LastError);
      Halt(1);
    end;
  finally
    Host.Free;
  end;
end.