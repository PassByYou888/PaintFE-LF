unit PaintFE.Client;
{ ============================================================================
  PaintFE.Client - the Pascal side of the PaintFE-LF practical image editing
  service (App "PaintFE", endpoint ipc:paintfe, protocol v1).

      Client := TPAINTFEClient.Create(PAINTFE_DEFAULT_ENDPOINT, PAINTFE_SERVICE_APP_NAME);
      try
        if Client.Connect then
          R := Client.Edit('in.png', 'out.png', Ops);
      finally
        Client.Free;
      end;

  Transport is the same proven pattern as Caption.Client / TTS.Client /
  CTranslate2.Client: LF.TDataHandle + WriteStringBytes(JSON) + CallApp +
  ReadStringBytes, a process-wide ref-counted mesh, and a serialising critical
  section. Works unchanged on Windows (LingoFuse64.dll) and Linux
  (liblingofuse.so).
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes, SyncObjs,
  {$IFDEF MSWINDOWS}
  {$IFDEF FPC}Windows{$ELSE}Winapi.Windows{$ENDIF},
  {$ENDIF}
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  lingofuse_import, lingofuse_helper,
  PaintFE.Types, PaintFE.Json, PaintFE.Protocol;

type
  TPAINTFEClient = class(TCore_Object)
  private
    FEndpoint: string;
    FServiceApp: string;
    FLock: TCritical;
    FConnected: Boolean;
    FPreparedAttempt: Boolean;
    FQuiet: Boolean;
    FWarm: Boolean;
    FSeq: Integer;
    FLastError: TPascalString;
    FLastRaw: TPascalString;
    FCallCount: Integer;
    FTimeoutCount: Integer;
    function NextSeq: Integer;
    function CallBytes(const Api: string; const ReqBytes: TBytes; TimeoutMs: UInt64): TPascalString;
  public
    constructor Create(const Endpoint: string = PAINTFE_DEFAULT_ENDPOINT;
      const ServiceApp: string = PAINTFE_SERVICE_APP_NAME);
    destructor Destroy; override;

    function Connect(SettleMs: Integer = 0): Boolean;
    procedure Sync;
    procedure Disconnect;
    function WaitForApi(const ApiName: string; TimeoutMs: Integer = 15000): Boolean;
    function ServicePresent(TimeoutMs: Integer = 800): Boolean;
    function Ping(TimeoutMs: UInt64 = PAINTFE_TIMEOUT_INFO_MS): Boolean;

    function CallRawText(const Api: string; const RequestJson: TPascalString;
      TimeoutMs: UInt64): TPascalString;

    function Info(TimeoutMs: UInt64 = PAINTFE_TIMEOUT_INFO_MS): TPAINTFEServiceInfo;
    function Health(TimeoutMs: UInt64 = PAINTFE_TIMEOUT_INFO_MS): TPAINTFEHealth;
    function CapabilitiesJson(TimeoutMs: UInt64 = PAINTFE_TIMEOUT_INFO_MS): TPascalString;
    function Probe(const InputPath: string;
      TimeoutMs: UInt64 = PAINTFE_TIMEOUT_PROBE_MS): TPAINTFEProbeResult;

    { Structured edit: ops come from a TPAINTFEOpsBuilder. }
    function EditEx(const InputPath, OutputPath: string; Ops: TPAINTFEOpsBuilder;
      const Format: string = ''; Quality: Integer = 0; Overwrite: Boolean = True;
      DryRun: Boolean = False; TimeoutSec: Integer = 0;
      TimeoutMs: UInt64 = PAINTFE_TIMEOUT_EDIT_MS): TPAINTFEEditResult;
    { Raw edit: ParamsJson is the data object body, e.g.
      "input":"a.png","output":"b.png","ops":[...] }
    function EditParams(const ParamsJson: string;
      TimeoutMs: UInt64 = PAINTFE_TIMEOUT_EDIT_MS): TPAINTFEEditResult;
    function RunScript(const InputPath, OutputPath, ScriptText: string;
      const Format: string = ''; Quality: Integer = 0; Overwrite: Boolean = True;
      DryRun: Boolean = False; TimeoutSec: Integer = 0;
      TimeoutMs: UInt64 = PAINTFE_TIMEOUT_EDIT_MS): TPAINTFEEditResult;
    function BatchRaw(const JobsJson: string;
      TimeoutMs: UInt64 = PAINTFE_TIMEOUT_BATCH_MS): TPascalString;

    function Bye(const Reason: string = 'client done';
      TimeoutMs: UInt64 = PAINTFE_TIMEOUT_FAST_MS): Boolean;
    function Shutdown: Boolean;

    property Connected: Boolean read FConnected;
    property Endpoint: string read FEndpoint;
    property ServiceApp: string read FServiceApp;
    property LastError: TPascalString read FLastError;
    property LastRaw: TPascalString read FLastRaw;
    property CallCount: Integer read FCallCount;
    property TimeoutCount: Integer read FTimeoutCount;
  end;

var
  { Process-wide mesh state (shared by every TPAINTFEClient in this process). }
  PAINTFEMeshPrepared: Boolean = False;
  PAINTFEMeshRefCount: Integer = 0;

implementation

const
  PAINTFE_CONNECT_WAIT_MS = 5000;
  PAINTFE_WARM_RETRIES = 24;
  PAINTFE_WARM_RETRY_DELAY_MS = 250;

function NowMs64: UInt64;
begin
{$IFDEF MSWINDOWS}
  Result := UInt64(GetTickCount64);
{$ELSE}
  Result := UInt64(Trunc(Now * 86400000));
{$ENDIF}
end;

constructor TPAINTFEClient.Create(const Endpoint, ServiceApp: string);
begin
  inherited Create;
  FEndpoint := Endpoint;
  FServiceApp := ServiceApp;
  FLock := TCritical.Create;
  FConnected := False;
  FPreparedAttempt := False;
  FQuiet := True;
  FWarm := True;
  FSeq := 0;
  FCallCount := 0;
  FTimeoutCount := 0;
end;

destructor TPAINTFEClient.Destroy;
begin
  if FConnected or FPreparedAttempt then
    Disconnect;
  DisposeObject(FLock);
  inherited Destroy;
end;

function TPAINTFEClient.NextSeq: Integer;
begin
  Inc(FSeq);
  Result := FSeq;
end;

function TPAINTFEClient.Connect(SettleMs: Integer): Boolean;
var
  t0: UInt64;
begin
  FLock.Acquire;
  try
    if FConnected then
      Exit(True);
    if PAINTFEMeshPrepared then
      begin
        Inc(PAINTFEMeshRefCount);
        FConnected := True;
        FWarm := False;
        Exit(True);
      end;

    LF.Set_Opt_Quiet(FQuiet);
    LF.Set_Opt_Wait_Connection_ReadyOk(False);
    LF.Set_Opt_Wait_Connection_Timeout(PAINTFE_CONNECT_WAIT_MS);
    LF.ResetPrepare;
    FPreparedAttempt := True;
    if LF.PrepareClient(FEndpoint, nil) < 0 then
      begin
        FLastError := 'LF_PrepareClient rejected the address: ' + FEndpoint;
        FPreparedAttempt := False;
        Exit(False);
      end;
    if not LF.PrepareDone then
      begin
        FLastError := 'LF_PrepareDone failed (service not running?): ' + FEndpoint;
        try
          LF.ExitMainThread;
        except
        end;
        try
          LF.Shutdown;
        except
        end;
        FPreparedAttempt := False;
        Exit(False);
      end;
    PAINTFEMeshPrepared := True;
    PAINTFEMeshRefCount := 1;
    if SettleMs > 0 then
      begin
        t0 := NowMs64;
        while (NowMs64 - t0) < UInt64(SettleMs) do
          begin
            LF.Sync;
            Sleep(20);
          end;
      end;
    FConnected := True;
    FWarm := True;
    FLastError := '';
    Result := True;
  finally
    FLock.Release;
  end;
end;

procedure TPAINTFEClient.Sync;
begin
  if FConnected then
    LF.Sync;
end;

procedure TPAINTFEClient.Disconnect;
begin
  FLock.Acquire;
  try
    if FConnected or FPreparedAttempt then
      begin
        if PAINTFEMeshRefCount > 1 then
          Dec(PAINTFEMeshRefCount)
        else
          begin
            try
              LF.ExitMainThread;
              LF.Shutdown;
            except
            end;
            PAINTFEMeshPrepared := False;
            PAINTFEMeshRefCount := 0;
          end;
        FConnected := False;
        FPreparedAttempt := False;
        FWarm := True;
      end;
  finally
    FLock.Release;
  end;
end;

function TPAINTFEClient.WaitForApi(const ApiName: string; TimeoutMs: Integer): Boolean;
var
  t0: UInt64;
begin
  Result := False;
  if not Connect then
    Exit;
  t0 := NowMs64;
  repeat
    LF.Sync;
    if LF.CheckApi(FServiceApp, ApiName) then
      Exit(True);
    Sleep(50);
  until (NowMs64 - t0) >= UInt64(TimeoutMs);
end;

function TPAINTFEClient.ServicePresent(TimeoutMs: Integer): Boolean;
var
  t0: UInt64;
begin
  Result := False;
  if not Connect then
    Exit;
  t0 := NowMs64;
  repeat
    LF.Sync;
    if LF.CheckApi(FServiceApp, PAINTFE_API_INFO) then
      Exit(True);
    Sleep(40);
  until (NowMs64 - t0) >= UInt64(TimeoutMs);
end;

function TPAINTFEClient.Ping(TimeoutMs: UInt64): Boolean;
var
  r: TPAINTFEServiceInfo;
begin
  r := Info(TimeoutMs);
  Result := r.Ok;
end;

function TPAINTFEClient.CallBytes(const Api: string; const ReqBytes: TBytes;
  TimeoutMs: UInt64): TPascalString;
var
  hnd, res: LF.TDataHandle;
  resBytes: TBytes;
  attempt, attempts: Integer;
  isLeaving, gotIt: Boolean;
begin
  Result := '';
  if not Connect then
    Exit;

  isLeaving := SameText(Api, PAINTFE_API_SHUTDOWN);
  FLock.Acquire;
  try
    Inc(FCallCount);
    if FWarm and (not isLeaving) then
      attempts := PAINTFE_WARM_RETRIES
    else
      attempts := 1;
    gotIt := False;
    for attempt := 1 to attempts do
      begin
        if FWarm then
          LF.Sync;
        hnd := LF.TDataHandle.Create(Api);
        try
          hnd.WriteStringBytes(ReqBytes);
          res := LF.CallApp(FServiceApp, hnd, TimeoutMs);
          try
            if (res <> nil) and (res.Handle <> nil) then
              begin
                resBytes := res.ReadStringBytes();
                if Length(resBytes) > 0 then
                  begin
                    Result.Bytes := resBytes;
                    FLastRaw := Result;
                    FLastError := '';
                    gotIt := True;
                  end;
              end;
          finally
            if res <> nil then
              res.Free;
          end;
        finally
          hnd.Free;
        end;
        if gotIt then
          begin
            FWarm := False;
            Break;
          end;
        if attempt < attempts then
          Sleep(PAINTFE_WARM_RETRY_DELAY_MS);
      end;
    if not gotIt then
      begin
        Inc(FTimeoutCount);
        FLastError := 'call timed out or service vanished: ' + Api;
      end;
  finally
    FLock.Release;
  end;
end;

function TPAINTFEClient.CallRawText(const Api: string; const RequestJson: TPascalString;
  TimeoutMs: UInt64): TPascalString;
begin
  Result := CallBytes(Api, RequestJson.Bytes, TimeoutMs);
end;

function TPAINTFEClient.Info(TimeoutMs: UInt64): TPAINTFEServiceInfo;
var
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  raw := CallRawText(PAINTFE_API_INFO, PAWrapRequest('{}', NextSeq), TimeoutMs);
  root := PAParseText(raw);
  try
    Result := PAParseInfo(root, raw);
    if (not Result.Ok) and (Result.ErrorCode = '') then
      PAErrorFromRaw(raw, Result.ErrorCode, Result.ErrorMessage);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TPAINTFEClient.Health(TimeoutMs: UInt64): TPAINTFEHealth;
var
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  raw := CallRawText(PAINTFE_API_HEALTH, PAWrapRequest('{}', NextSeq), TimeoutMs);
  root := PAParseText(raw);
  try
    Result := PAParseHealth(root, raw);
    if (not Result.Ok) and (Result.ErrorCode = '') then
      PAErrorFromRaw(raw, Result.ErrorCode, Result.ErrorMessage);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TPAINTFEClient.CapabilitiesJson(TimeoutMs: UInt64): TPascalString;
begin
  Result := CallRawText(PAINTFE_API_CAPABILITIES, PAWrapRequest('{}', NextSeq), TimeoutMs);
end;

function TPAINTFEClient.Probe(const InputPath: string; TimeoutMs: UInt64): TPAINTFEProbeResult;
var
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  raw := CallRawText(PAINTFE_API_PROBE, PABuildProbeRequest(InputPath, NextSeq), TimeoutMs);
  root := PAParseText(raw);
  try
    Result := PAParseProbe(root, raw);
    if (not Result.Ok) and (Result.ErrorCode = '') then
      PAErrorFromRaw(raw, Result.ErrorCode, Result.ErrorMessage);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TPAINTFEClient.EditParams(const ParamsJson: string; TimeoutMs: UInt64): TPAINTFEEditResult;
var
  raw: TPascalString;
  root: TZ_JsonObject;
  t0: UInt64;
  wall: Double;
begin
  t0 := NowMs64;
  raw := CallRawText(PAINTFE_API_EDIT, PAWrapRequest(ParamsJson, NextSeq), TimeoutMs);
  wall := Double(NowMs64 - t0);
  root := PAParseText(raw);
  try
    Result := PAParseEdit(root, wall, raw);
    if (not Result.Ok) and (Result.ErrorCode = '') then
      PAErrorFromRaw(raw, Result.ErrorCode, Result.ErrorMessage);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TPAINTFEClient.EditEx(const InputPath, OutputPath: string;
  Ops: TPAINTFEOpsBuilder; const Format: string; Quality: Integer;
  Overwrite: Boolean; DryRun: Boolean; TimeoutSec: Integer; TimeoutMs: UInt64): TPAINTFEEditResult;
var
  opsJson, raw: TPascalString;
  root: TZ_JsonObject;
  t0: UInt64;
  wall: Double;
begin
  if Ops <> nil then
    opsJson := Ops.AsJson
  else
    opsJson := '[]';
  t0 := NowMs64;
  raw := CallRawText(PAINTFE_API_EDIT, PABuildEditRequest(InputPath, OutputPath, opsJson,
    Format, Quality, Overwrite, DryRun, TimeoutSec, NextSeq), TimeoutMs);
  wall := Double(NowMs64 - t0);
  root := PAParseText(raw);
  try
    Result := PAParseEdit(root, wall, raw);
    if (not Result.Ok) and (Result.ErrorCode = '') then
      PAErrorFromRaw(raw, Result.ErrorCode, Result.ErrorMessage);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
  if Ops <> nil then
    Result.OpCount := Ops.Count;
end;

function TPAINTFEClient.RunScript(const InputPath, OutputPath, ScriptText: string;
  const Format: string; Quality: Integer; Overwrite: Boolean; DryRun: Boolean;
  TimeoutSec: Integer; TimeoutMs: UInt64): TPAINTFEEditResult;
var
  raw: TPascalString;
  root: TZ_JsonObject;
  t0: UInt64;
  wall: Double;
begin
  t0 := NowMs64;
  raw := CallRawText(PAINTFE_API_SCRIPT,
    PABuildScriptRequest(InputPath, OutputPath, ScriptText, Format, Quality, Overwrite,
      DryRun, TimeoutSec, NextSeq), TimeoutMs);
  wall := Double(NowMs64 - t0);
  root := PAParseText(raw);
  try
    Result := PAParseEdit(root, wall, raw);
    if (not Result.Ok) and (Result.ErrorCode = '') then
      PAErrorFromRaw(raw, Result.ErrorCode, Result.ErrorMessage);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TPAINTFEClient.BatchRaw(const JobsJson: string; TimeoutMs: UInt64): TPascalString;
begin
  Result := CallRawText(PAINTFE_API_BATCH, PABuildBatchRequest(JobsJson, NextSeq), TimeoutMs);
end;

function TPAINTFEClient.Bye(const Reason: string; TimeoutMs: UInt64): Boolean;
var
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  Result := False;
  raw := CallRawText(PAINTFE_API_BYE, PABuildByeRequest(Reason, NextSeq), TimeoutMs);
  root := PAParseText(raw);
  try
    Result := PAEnvelopeOk(root);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TPAINTFEClient.Shutdown: Boolean;
var
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  Result := False;
  raw := CallRawText(PAINTFE_API_SHUTDOWN, PABuildShutdownRequest('client request', NextSeq), 5000);
  root := PAParseText(raw);
  try
    Result := PAEnvelopeOk(root);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

end.