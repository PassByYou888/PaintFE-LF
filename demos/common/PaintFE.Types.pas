unit PaintFE.Types;
{ ============================================================================
  PaintFE.Types - value types shared by every unit of the PaintFE-LF Pascal
  interface (App "PaintFE", endpoint ipc:paintfe, protocol v1).

  Records are plain values; nothing here knows about LingoFuse, JSON or a GUI,
  so the unit compiles unchanged under Delphi and FPC/Lazarus.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings;

const
  { Default LingoFuse address published by paintfe_lf_service.py. }
  PAINTFE_DEFAULT_ENDPOINT = 'ipc:paintfe';
  PAINTFE_SERVICE_APP_NAME = 'PaintFE';
  PAINTFE_PROTOCOL_VERSION = 1;
  PAINTFE_SERVICE_VERSION  = '0.1.0';

  { API names (the App "PaintFE" registers exactly these). }
  PAINTFE_API_INFO         = 'paintfe.info';
  PAINTFE_API_HEALTH       = 'paintfe.health';
  PAINTFE_API_CAPABILITIES = 'paintfe.capabilities';
  PAINTFE_API_PROBE        = 'paintfe.probe';
  PAINTFE_API_EDIT         = 'paintfe.edit';
  PAINTFE_API_SCRIPT       = 'paintfe.script';
  PAINTFE_API_BATCH        = 'paintfe.batch';
  PAINTFE_API_PING         = 'paintfe.ping';
  PAINTFE_API_BYE          = 'paintfe.bye';
  PAINTFE_API_SHUTDOWN     = 'paintfe.shutdown';

  { Suggested client-side timeouts. }
  PAINTFE_TIMEOUT_FAST_MS      = 15000;
  PAINTFE_TIMEOUT_INFO_MS      = 15000;
  PAINTFE_TIMEOUT_PROBE_MS     = 30000;
  PAINTFE_TIMEOUT_EDIT_MS      = 180000;
  PAINTFE_TIMEOUT_BATCH_MS     = 600000;
  PAINTFE_TIMEOUT_STARTUP_MS   = 60000;

  { Process exit code used by demos when the service cannot be reached. }
  PAINTFE_EXIT_NOT_READY = 3;

  { Rotation values accepted by AddRotate. }
  PAINTFE_ROTATE_CW90  = 90;
  PAINTFE_ROTATE_180   = 180;
  PAINTFE_ROTATE_CCW90 = 270;

type
  TPAINTFEStringArray = array of TPascalString;

  TPAINTFEEngineInfo = record
    Name: TPascalString;
    Version: TPascalString;
    ExpectedVersion: TPascalString;
    Platform: TPascalString;
    Available: Boolean;
  end;

  { paintfe.info summary. }
  TPAINTFEServiceInfo = record
    Ok: Boolean;
    Name: TPascalString;
    Service: TPascalString;
    Version: TPascalString;
    Endpoint: TPascalString;
    Engine: TPAINTFEEngineInfo;
    Operations: Integer;
    Clients: Integer;
    Formats: TPAINTFEStringArray;
    ErrorDetail: TPascalString;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function Summary: TPascalString;
  end;

  { paintfe.probe result. }
  TPAINTFEProbeResult = record
    Ok: Boolean;
    Input: TPascalString;
    Format: TPascalString;
    Mode: TPascalString;
    Width: Integer;
    Height: Integer;
    Frames: Integer;
    Bytes: Int64;
    ErrorDetail: TPascalString;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function Summary: TPascalString;
  end;

  { paintfe.edit / paintfe.script result. Ok=False carries ErrorCode/ErrorMessage. }
  TPAINTFEEditResult = record
    Ok: Boolean;
    Input: TPascalString;
    Output: TPascalString;
    Format: TPascalString;
    Script: TPascalString;
    Width: Integer;
    Height: Integer;
    InputWidth: Integer;
    InputHeight: Integer;
    OutputBytes: Int64;
    OpCount: Integer;
    EngineMs: Double;
    WallMs: Double;
    DryRun: Boolean;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    ErrorDetail: TPascalString;
    RawJSON: TPascalString;
    function Summary: TPascalString;
  end;

  { paintfe.health summary. }
  TPAINTFEHealth = record
    Ok: Boolean;
    Status: TPascalString;
    Service: TPascalString;
    Version: TPascalString;
    Endpoint: TPascalString;
    EngineFound: Boolean;
    EnginePath: TPascalString;
    EngineVersion: TPascalString;
    Platform: TPascalString;
    Python: TPascalString;
    Pillow: Boolean;
    UptimeS: Double;
    Callers: Integer;
    ErrorDetail: TPascalString;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function Summary: TPascalString;
  end;

implementation

function TPAINTFEServiceInfo.Summary: TPascalString;
var
  i: Integer;
begin
  if not Ok then
    begin
      Result := 'INFO FAILED: ' + ErrorCode + ': ' + ErrorMessage;
      Exit;
    end;
  Result := 'PaintFE-LF ' + Version + '  service=' + Service + '  endpoint=' + Endpoint +
    '  engine=' + Engine.Name + ' ' + Engine.Version + ' (' + Engine.Platform + ')' +
    '  available=' + BoolToStr(Engine.Available, True) +
    '  ops=' + IntToStr(Operations);
  if Length(Formats) > 0 then
    begin
      Result := Result + '  formats=[';
      for i := 0 to High(Formats) do
        begin
          if i > 0 then Result := Result + ', ';
          Result := Result + Formats[i];
        end;
      Result := Result + ']';
    end;
end;

function TPAINTFEProbeResult.Summary: TPascalString;
begin
  if not Ok then
    begin
      Result := 'PROBE FAILED: ' + ErrorCode + ': ' + ErrorMessage;
      Exit;
    end;
  Result := SysUtils.Format('%d x %d  format=%s  mode=%s  frames=%d  %d bytes',
    [Width, Height, string(Format), string(Mode), Frames, Bytes]);
end;

function TPAINTFEEditResult.Summary: TPascalString;
begin
  if not Ok then
    begin
      Result := 'FAILED: ' + ErrorCode + ': ' + ErrorMessage;
      Exit;
    end;
  if DryRun then
    Result := 'DRY-RUN  ops=' + IntToStr(OpCount)
  else
    Result := SysUtils.Format('%d x %d  %s  %d bytes  %d ops  engine %.0f ms',
      [Width, Height, string(Format), OutputBytes, OpCount, EngineMs]);
  if Output <> '' then
    Result := Result + '  -> ' + Output;
end;

function TPAINTFEHealth.Summary: TPascalString;
begin
  if not Ok then
    begin
      Result := 'HEALTH FAILED: ' + ErrorCode + ': ' + ErrorMessage;
      Exit;
    end;
  Result := 'status=' + Status + '  engine=' + EnginePath + ' (' + EngineVersion + ')' +
    '  platform=' + Platform + '  python=' + Python + '  pillow=' + BoolToStr(Pillow, True) +
    '  callers=' + IntToStr(Callers);
end;

end.