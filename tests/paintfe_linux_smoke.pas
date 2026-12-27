program paintfe_linux_smoke;
{ Headless Linux smoke test for the PaintFE-LF Pascal client (FPC 3.2.2).
  Usage: paintfe_linux_smoke <repo_root> <input_image> <output_image> <result_json>
  Starts the Python service through TPAINTFEServiceManager (python3), calls
  paintfe.info / paintfe.health / paintfe.probe / paintfe.edit over LingoFuse
  (liblingofuse.so), then asks the service to shut down. }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF}
{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils, Classes, Z.Core, Z.PascalStrings, Z.UPascalStrings, PaintFE.Types, PaintFE.Json, PaintFE.Protocol, PaintFE.Client,
  PaintFE.Service.Manager, PaintFE.Facade;

var
  RepoRoot, InPath, OutPath, JsonPath: string;
  Facade: TPAINTFEFacade;
  Info: TPAINTFEServiceInfo;
  Health: TPAINTFEHealth;
  Probe: TPAINTFEProbeResult;
  Edit: TPAINTFEEditResult;
  Ops: TPAINTFEOpsBuilder;
  Msg: TPascalString;
  Lines: TStringList;
  Fail: Integer;

procedure Log(const S: string);
begin
  WriteLn(S);
  Lines.Add(S);
end;

begin
  if ParamCount < 4 then
    begin
      WriteLn('usage: paintfe_linux_smoke <repo_root> <input_image> <output_image> <result_json>');
      Halt(2);
    end;
  RepoRoot := ParamStr(1);
  InPath := ParamStr(2);
  OutPath := ParamStr(3);
  JsonPath := ParamStr(4);
  Fail := 0;
  Lines := TStringList.Create;
  try
    Facade := TPAINTFEFacade.Create(RepoRoot, PAINTFE_DEFAULT_ENDPOINT, True);
    try
      if not Facade.StartService(Msg) then
        begin
          Log('FAIL start service: ' + Msg);
          Inc(Fail);
        end
      else
        begin
          Log('OK service: ' + Msg);
          Info := Facade.Info;
          Log('INFO: ' + Info.Summary);
          if not Info.Ok then Inc(Fail);
          Health := Facade.Health;
          Log('HEALTH: ' + Health.Summary);
          if not Health.Ok then Inc(Fail);
          Probe := Facade.Probe(InPath);
          Log('PROBE: ' + Probe.Summary);
          if not Probe.Ok then Inc(Fail);

          Ops := TPAINTFEOpsBuilder.Create;
          try
            Ops.AddCrop(60, 40, 760, 520)
               .AddResize(480, 360, 'lanczos')
               .AddBrightnessContrast(14, 10)
               .AddSharpen(1.5)
               .AddVignette(0.35, 0.5)
               .AddRotate(PAINTFE_ROTATE_CW90);
            Edit := Facade.Edit(InPath, OutPath, Ops, 'jpeg', 90, True);
          finally
            Ops.Free;
          end;
          Log('EDIT: ' + Edit.Summary);
          if not Edit.Ok then
            begin
              Inc(Fail);
              Log('EDIT ERROR: ' + Edit.ErrorCode + ': ' + Edit.ErrorMessage);
            end
          else
            begin
              Log('EDIT SCRIPT: ' + Edit.Script);
            end;

          if not Facade.Client.Bye('smoke done') then
            Log('WARN bye returned false')
          else
            Log('OK bye');
        end;
    finally
      Facade.Free;
    end;
    Lines.SaveToFile(JsonPath);
    if Fail = 0 then
      begin
        WriteLn('PAINTFE_LINUX_SMOKE_OK');
        Halt(0);
      end
    else
      begin
        WriteLn('PAINTFE_LINUX_SMOKE_FAILED count=', Fail);
        Halt(1);
      end;
  finally
    Lines.Free;
  end;
end.