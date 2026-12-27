program PaintFE_CLI;
{ ============================================================================
  _1510_PaintFE_CLI - console demo for the PaintFE-LF service (App "PaintFE").

  One real photo in, one edited photo out - through the Pascal client,
  LingoFuse IPC (ipc:paintfe) and the PaintFE engine (v1.5.11, headless CLI).

  Usage:
    PaintFE_CLI.exe --image=..\assets\park_dog.jpg --preset=natural
    PaintFE_CLI.exe --image=photo.jpg --preset=vintage --out=out.jpg --quality=92
    PaintFE_CLI.exe --image=photo.jpg --preset=custom --brightness=12 --contrast=8 ^
                    --sharpen=1.5 --vignette=0.30 --rotate=0 --resize=60
    PaintFE_CLI.exe --info          only print service info and exit
    options: --base=<repo root>  --endpoint=ipc:paintfe  --no-start
             --format=jpeg|png|webp  --json=<result.json>  --log=<run.log>

  Presets: natural, clean, vintage, mono, custom.
  The service is started automatically when not already running.  Exit code 0
  on success, 1 on an edit failure, 2 on bad arguments, 3 when the service
  is not reachable.
  ============================================================================ }
{$mode delphi}{$H+}

uses
  SysUtils, Classes, Windows, Math,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  PaintFE.Types, PaintFE.Json, PaintFE.Protocol, PaintFE.Client,
  PaintFE.Service.Manager, PaintFE.Facade;

var
  RunLog: TPascalString;

procedure SaveBytes(const Path: string; const Content: TPascalString);
var
  b: TBytes;
  fs: TFileStream;
begin
  b := Content.Bytes;
  if Length(b) = 0 then
    begin
      fs := TFileStream.Create(Path, fmCreate);
      fs.Free;
      Exit;
    end;
  fs := TFileStream.Create(Path, fmCreate);
  try
    fs.WriteBuffer(b[0], Length(b));
  finally
    fs.Free;
  end;
end;

function U8(const S: TPascalString): RawByteString;
var
  b: TBytes;
begin
  b := S.Bytes;
  Result := '';
  if Length(b) > 0 then
    begin
      SetLength(Result, Length(b));
      Move(b[0], Result[1], Length(b));
    end;
end;

procedure Say(const S: TPascalString);
begin
  WriteLn(U8(S));
end;

procedure LogLine(const S: TPascalString);
begin
  RunLog := RunLog + S + #13#10;
  Say(S);
end;

function ArgValue(const AName, ADefault: string): string;
var
  i: Integer;
  a, prefix, value: string;
begin
  Result := ADefault;
  prefix := '--' + LowerCase(AName) + '=';
  for i := 1 to ParamCount do
    begin
      a := ParamStr(i);
      if LowerCase(a) = '--' + LowerCase(AName) then
        begin
          if (i < ParamCount) and (Copy(ParamStr(i + 1), 1, 2) <> '--') then
            Exit(ParamStr(i + 1));
          Exit('1');
        end;
      if Copy(LowerCase(a), 1, Length(prefix)) = prefix then
        begin
          value := Copy(a, Length(prefix) + 1, MaxInt);
          Exit(value);
        end;
    end;
end;

function ArgFlag(const AName: string): Boolean;
var
  i: Integer;
  a, low: string;
begin
  Result := False;
  low := LowerCase(AName);
  for i := 1 to ParamCount do
    begin
      a := ParamStr(i);
      if (LowerCase(a) = '--' + low) or
         (Copy(LowerCase(a), 1, Length(low) + 3) = '--' + low + '=') then
        Exit(True);
    end;
end;

function ArgFloat(const AName: string; const ADefault: Double): Double;
var
  s: string;
  v: Double;
begin
  s := ArgValue(AName, '');
  if (s <> '') and TryStrToFloat(s, v) then
    Result := v
  else
    Result := ADefault;
end;

function ArgInt(const AName: string; const ADefault: Integer): Integer;
begin
  Result := StrToIntDef(ArgValue(AName, ''), ADefault);
end;

function FileBytes(const Path: string): Int64;
var
  fs: TFileStream;
begin
  Result := 0;
  try
    fs := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      Result := fs.Size;
    finally
      fs.Free;
    end;
  except
    Result := 0;
  end;
end;

function EnvText(const Name: string): string;
var
  buf: array[0..1023] of WideChar;
  ws: WideString;
  n: DWORD;
begin
  Result := '';
  ws := UTF8Decode(Name);
  n := GetEnvironmentVariableW(PWideChar(ws), @buf[0], Length(buf));
  if n = 0 then Exit;
  buf[n] := #0;
  ws := WideString(buf);
  Result := UTF8Encode(ws);
end;
procedure Main;
var
  ImagePath, Preset, OutPath, BaseDir, Endpoint, JsonPath, LogPath, Fmt, s: string;
  ResizePct, RotateDeg, Quality: Integer;
  Brightness, Contrast, Sharpen, Vignette: Double;
  Facade: TPAINTFEFacade;
  Ops: TPAINTFEOpsBuilder;
  Msg, App: TPascalString;
  Info: TPAINTFEServiceInfo;
  Probe: TPAINTFEProbeResult;
  R: TPAINTFEEditResult;
  t0, t1, tEdit: UInt64;
  outJson, dataObj, svcObj: TZ_JsonObject;
  js: TZ_JsonString;
  ok: Boolean;
  failCode, outDir, opsText: string;
begin
  App := ExtractFileName(ParamStr(0));
  ImagePath := ArgValue('image', '');
  Preset := LowerCase(ArgValue('preset', 'natural'));
  OutPath := ArgValue('out', '');
  Fmt := LowerCase(ArgValue('format', 'jpeg'));
  Quality := ArgInt('quality', 90);
  BaseDir := ArgValue('base', '');
  if BaseDir = '' then
    BaseDir := EnvText('PAINTFE_LF_ROOT');
  Endpoint := ArgValue('endpoint', PAINTFE_DEFAULT_ENDPOINT);
  JsonPath := ArgValue('json', '');
  LogPath := ArgValue('log', '');
  outDir := ExtractFilePath(ParamStr(0));
  if JsonPath = '' then
    JsonPath := outDir + ChangeFileExt(ExtractFileName(ParamStr(0)), '') + '_result.json';
  if LogPath = '' then
    LogPath := outDir + ChangeFileExt(ExtractFileName(ParamStr(0)), '') + '_run.log';
  if OutPath = '' then
    OutPath := outDir + 'paintfe_cli_out.' + Fmt;
  OutPath := ExpandFileName(OutPath);
  JsonPath := ExpandFileName(JsonPath);
  LogPath := ExpandFileName(LogPath);

  { preset defaults }
  Brightness := 10;
  Contrast := 8;
  Sharpen := 1.2;
  Vignette := 0.0;
  ResizePct := 100;
  RotateDeg := 0;
  if Preset = 'clean' then
    begin
      Brightness := 5; Contrast := 5; Sharpen := 0.8; Vignette := 0.0;
    end
  else if Preset = 'vintage' then
    begin
      Brightness := 6; Contrast := 10; Sharpen := 0.6; Vignette := 0.35;
    end
  else if Preset = 'mono' then
    begin
      Brightness := 8; Contrast := 14; Sharpen := 1.0; Vignette := 0.25;
    end
  else if Preset = 'custom' then
    begin
      Brightness := 0; Contrast := 0; Sharpen := 0.0; Vignette := 0.0;
    end;

  Brightness := ArgFloat('brightness', Brightness);
  Contrast := ArgFloat('contrast', Contrast);
  Sharpen := ArgFloat('sharpen', Sharpen);
  Vignette := ArgFloat('vignette', Vignette);
  ResizePct := ArgInt('resize', ResizePct);
  RotateDeg := ArgInt('rotate', RotateDeg);

  ok := False;
  failCode := '';
  t1 := GetTickCount64;
  Facade := TPAINTFEFacade.Create(BaseDir, Endpoint, not ArgFlag('no-start'));
  Ops := nil;
  try
    LogLine('PaintFE-LF CLI demo, endpoint=' + Endpoint + '  preset=' + Preset);
    if ArgFlag('info') then
      begin
        Info := Facade.Info;
        LogLine('service: ' + Info.Summary);
        ok := Info.Ok;
        if not ok then failCode := 'INFO_FAILED';
      end
    else
      begin
        if ImagePath = '' then
          begin
            if FileExists(ExtractFilePath(ParamStr(0)) + '..\assets\park_dog.jpg') then
              ImagePath := ExtractFilePath(ParamStr(0)) + '..\assets\park_dog.jpg'
            else
              begin
                Say('usage: PaintFE_CLI.exe --image=<photo.jpg> --preset=natural|clean|vintage|mono|custom [--out=out.jpg]');
                ExitCode := 2;
                Exit;
              end;
          end;
        ImagePath := ExpandFileName(ImagePath);
        if not FileExists(ImagePath) then
          begin
            Say('image not found: ' + ImagePath);
            ExitCode := 2;
            Exit;
          end;
        LogLine('image: ' + ImagePath + ' (' + IntToStr(FileBytes(ImagePath)) + ' bytes)');
        LogLine('output: ' + OutPath + '  format=' + Fmt + ' quality=' + IntToStr(Quality));

        t0 := GetTickCount64;
        if not Facade.StartService(Msg) then
          begin
            LogLine('service start failed: ' + Msg);
            failCode := 'SERVICE_NOT_RUNNING';
            ExitCode := PAINTFE_EXIT_NOT_READY;
            Exit;
          end
        else
          LogLine('service ready in ' + IntToStr(GetTickCount64 - t0) + ' ms: ' + Msg);

        Info := Facade.Info;
        if Info.Ok then
          LogLine('info: ' + Info.Summary)
        else
          LogLine('info failed: ' + Info.ErrorCode + ': ' + Info.ErrorMessage);

        Probe := Facade.Probe(ImagePath);
        if Probe.Ok then
          LogLine('probe: ' + Probe.Summary)
        else
          LogLine('probe failed: ' + Probe.ErrorCode + ': ' + Probe.ErrorMessage);

        Ops := TPAINTFEOpsBuilder.Create;
        if (ResizePct > 0) and (ResizePct <> 100) and Probe.Ok then
          Ops.AddResize(Max(1, Round(Probe.Width * ResizePct / 100.0)),
            Max(1, Round(Probe.Height * ResizePct / 100.0)));
        if (RotateDeg = 90) or (RotateDeg = 180) or (RotateDeg = 270) then
          Ops.AddRotate(RotateDeg);
        if (Brightness <> 0) or (Contrast <> 0) then
          Ops.AddBrightnessContrast(Brightness, Contrast);
        if Preset = 'vintage' then
          Ops.AddSepia(0.45);
        if Sharpen > 0 then
          Ops.AddSharpen(Sharpen);
        if Preset = 'mono' then
          Ops.AddDesaturate
        else if Preset = 'vintage' then
          Ops.AddNoise(6, False);
        if Vignette > 0 then
          Ops.AddVignette(Vignette, 0.6);
        opsText := string(Ops.AsJson);
        LogLine('ops (' + IntToStr(Ops.Count) + '): ' + opsText);

        tEdit := GetTickCount64;
        R := Facade.Edit(ImagePath, OutPath, Ops, Fmt, Quality, True);
        if R.Ok then
          begin
            ok := True;
            LogLine('edit ok: ' + R.Summary);
            LogLine('expected output: ' + OutPath + '  exists=' + BoolToStr(FileExists(OutPath), True) +
              '  bytes=' + IntToStr(FileBytes(OutPath)));
            Facade.StopService(15000);
          end
        else
          begin
            LogLine('edit failed: ' + R.ErrorCode + ': ' + R.ErrorMessage);
            if R.ErrorDetail <> '' then
              LogLine('detail: ' + Copy(R.ErrorDetail, 1, 600));
            failCode := R.ErrorCode;
            ExitCode := 1;
          end;
      end;
  finally
    if Ops <> nil then
      DisposeObject(Ops);
    Facade.Free;
  end;

  outJson := TZ_JsonObject.Create;
  try
    outJson.B['ok'] := ok;
    outJson.S['image'] := ImagePath;
    outJson.S['preset'] := Preset;
    outJson.S['error_code'] := failCode;
    outJson.I['total_ms'] := Int64(GetTickCount64 - t1);
    if ok and (not ArgFlag('info')) then
      begin
        outJson.S['output'] := R.Output.Text;
        dataObj := outJson.O['data'];
        dataObj.S['format'] := R.Format.Text;
        dataObj.F['engine_ms'] := R.EngineMs;
        dataObj.I['wall_ms'] := Int64(GetTickCount64 - tEdit);
        dataObj.I['input_width'] := R.InputWidth;
        dataObj.I['input_height'] := R.InputHeight;
        dataObj.I['width'] := R.Width;
        dataObj.I['height'] := R.Height;
        dataObj.I['op_count'] := R.OpCount;
        dataObj.I['output_bytes'] := R.OutputBytes;
        dataObj.S['ops'] := opsText;
        svcObj := outJson.O['service'];
        svcObj.B['ok'] := Info.Ok;
        svcObj.S['version'] := Info.Version.Text;
        svcObj.S['endpoint'] := Info.Endpoint.Text;
        svcObj.S['engine_version'] := Info.Engine.Version.Text;
        svcObj.S['summary'] := Info.Summary.Text;
      end;
    js := outJson.ToJSONString(True);
    SaveBytes(JsonPath, js);
    LogLine('result json: ' + JsonPath);
    LogLine('run log: ' + LogPath + '  (' + BoolToStr(ok, True) + ')');
  finally
    DisposeObject(outJson);
  end;
  SaveBytes(LogPath, RunLog);
  if ok then ExitCode := 0;
end;

begin
  try
    Main;
  except
    on E: Exception do
      begin
        WriteLn('fatal: ' + E.Message);
        ExitCode := 1;
      end;
  end;
end.