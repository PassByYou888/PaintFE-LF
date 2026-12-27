unit PaintFE.Facade;
{ ============================================================================
  PaintFE.Facade - one-call convenience layer for application code.

      Facade := TPAINTFEFacade.Create('');            // auto-detect service
      try
        Ops := TPAINTFEOpsBuilder.Create;
        try
          Ops.AddCrop(80, 40, 640, 480).AddBrightnessContrast(12, 8).AddSharpen(1.5);
          R := Facade.Edit('in.png', 'out.jpg', Ops, 'jpeg', 90);
        finally
          Ops.Free;
        end;
      finally
        Facade.Free;                                  // stops a service it started
      end;

  The facade pairs a TPAINTFEServiceManager (process lifecycle) with a
  TPAINTFEClient (RPC). AutoStart=True makes sure the service runs before the
  first request; AutoStart=False only attaches to an already running service.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  PaintFE.Types, PaintFE.Json, PaintFE.Protocol, PaintFE.Client, PaintFE.Service.Manager;

type
  TPAINTFEFacade = class(TCore_Object)
  private
    FManager: TPAINTFEServiceManager;
    FClient: TPAINTFEClient;
    FAutoStart: Boolean;
    FLastMessage: TPascalString;
    function EnsureService: Boolean;
  public
    constructor Create(const BaseDir: string = ''; const Endpoint: string = PAINTFE_DEFAULT_ENDPOINT;
      AutoStart: Boolean = True);
    destructor Destroy; override;

    function StartService(out Msg: TPascalString): Boolean;
    function StopService(TimeoutMs: Integer = 15000): Boolean;
    function ServiceAlive: Boolean;
    function Info: TPAINTFEServiceInfo;
    function Health: TPAINTFEHealth;
    function Probe(const InputPath: string): TPAINTFEProbeResult;
    function CapabilitiesJson: TPascalString;

    function Edit(const InputPath, OutputPath: string; Ops: TPAINTFEOpsBuilder;
      const Format: string = ''; Quality: Integer = 0; Overwrite: Boolean = True;
      DryRun: Boolean = False; TimeoutMs: UInt64 = PAINTFE_TIMEOUT_EDIT_MS): TPAINTFEEditResult;
    function EditParams(const ParamsJson: string;
      TimeoutMs: UInt64 = PAINTFE_TIMEOUT_EDIT_MS): TPAINTFEEditResult;
    function RunScript(const InputPath, OutputPath, ScriptText: string;
      const Format: string = ''; Quality: Integer = 0; Overwrite: Boolean = True;
      TimeoutMs: UInt64 = PAINTFE_TIMEOUT_EDIT_MS): TPAINTFEEditResult;
    function BatchRaw(const JobsJson: string): TPascalString;

    property Client: TPAINTFEClient read FClient;
    property Manager: TPAINTFEServiceManager read FManager;
    property LastMessage: TPascalString read FLastMessage;
    property AutoStart: Boolean read FAutoStart write FAutoStart;
  end;

implementation

constructor TPAINTFEFacade.Create(const BaseDir, Endpoint: string; AutoStart: Boolean);
var
  cfg: TPAINTFEServiceConfig;
begin
  inherited Create;
  FAutoStart := AutoStart;
  if BaseDir <> '' then
    cfg := PAINTFEDefaultServiceConfig(BaseDir, Endpoint)
  else
    cfg := PAINTFEDefaultServiceConfig('', Endpoint);
  FManager := TPAINTFEServiceManager.Create(cfg);
  FClient := TPAINTFEClient.Create(cfg.Endpoint, PAINTFE_SERVICE_APP_NAME);
end;

destructor TPAINTFEFacade.Destroy;
begin
  if FClient <> nil then
    DisposeObject(FClient);
  if FManager <> nil then
    DisposeObject(FManager);
  inherited Destroy;
end;

function TPAINTFEFacade.EnsureService: Boolean;
var
  msg: TPascalString;
begin
  if FClient.Connected then
    begin
      if FManager.IsAlive then
        Exit(True);
      FClient.Disconnect;
    end;
  Result := StartService(msg);
end;

function TPAINTFEFacade.StartService(out Msg: TPascalString): Boolean;
begin
  if FAutoStart then
    begin
      Result := FManager.EnsureRunning(Msg);
      FLastMessage := Msg;
      Exit;
    end;
  Result := FManager.Attach(Msg);
  FLastMessage := Msg;
end;

function TPAINTFEFacade.StopService(TimeoutMs: Integer): Boolean;
begin
  Result := FManager.StopService(TimeoutMs);
end;

function TPAINTFEFacade.ServiceAlive: Boolean;
begin
  Result := FManager.IsAlive;
end;

function TPAINTFEFacade.Info: TPAINTFEServiceInfo;
begin
  if not EnsureService then
    begin
      FillChar(Result, SizeOf(Result), 0);
      Result.ErrorCode := 'SERVICE_NOT_RUNNING';
      Result.ErrorMessage := FLastMessage;
      Result.RawJSON := FLastMessage;
      Exit;
    end;
  Result := FClient.Info;
  if not Result.Ok then
    FLastMessage := Result.ErrorCode + ': ' + Result.ErrorMessage;
end;

function TPAINTFEFacade.Health: TPAINTFEHealth;
begin
  if not EnsureService then
    begin
      FillChar(Result, SizeOf(Result), 0);
      Result.ErrorCode := 'SERVICE_NOT_RUNNING';
      Result.ErrorMessage := FLastMessage;
      Result.RawJSON := FLastMessage;
      Exit;
    end;
  Result := FClient.Health;
end;

function TPAINTFEFacade.Probe(const InputPath: string): TPAINTFEProbeResult;
begin
  if not EnsureService then
    begin
      FillChar(Result, SizeOf(Result), 0);
      Result.ErrorCode := 'SERVICE_NOT_RUNNING';
      Result.ErrorMessage := FLastMessage;
      Result.RawJSON := FLastMessage;
      Exit;
    end;
  Result := FClient.Probe(InputPath);
end;

function TPAINTFEFacade.CapabilitiesJson: TPascalString;
begin
  if not EnsureService then
    Exit('');
  Result := FClient.CapabilitiesJson;
end;

function TPAINTFEFacade.Edit(const InputPath, OutputPath: string; Ops: TPAINTFEOpsBuilder;
  const Format: string; Quality: Integer; Overwrite: Boolean; DryRun: Boolean;
  TimeoutMs: UInt64): TPAINTFEEditResult;
begin
  if not EnsureService then
    begin
      FillChar(Result, SizeOf(Result), 0);
      Result.Ok := False;
      Result.ErrorCode := 'SERVICE_NOT_RUNNING';
      Result.ErrorMessage := FLastMessage;
      Result.RawJSON := FLastMessage;
      Exit;
    end;
  Result := FClient.EditEx(InputPath, OutputPath, Ops, Format, Quality, Overwrite, DryRun, 0, TimeoutMs);
end;

function TPAINTFEFacade.EditParams(const ParamsJson: string; TimeoutMs: UInt64): TPAINTFEEditResult;
begin
  if not EnsureService then
    begin
      FillChar(Result, SizeOf(Result), 0);
      Result.Ok := False;
      Result.ErrorCode := 'SERVICE_NOT_RUNNING';
      Result.ErrorMessage := FLastMessage;
      Result.RawJSON := FLastMessage;
      Exit;
    end;
  Result := FClient.EditParams(ParamsJson, TimeoutMs);
end;

function TPAINTFEFacade.RunScript(const InputPath, OutputPath, ScriptText: string;
  const Format: string; Quality: Integer; Overwrite: Boolean; TimeoutMs: UInt64): TPAINTFEEditResult;
begin
  if not EnsureService then
    begin
      FillChar(Result, SizeOf(Result), 0);
      Result.Ok := False;
      Result.ErrorCode := 'SERVICE_NOT_RUNNING';
      Result.ErrorMessage := FLastMessage;
      Result.RawJSON := FLastMessage;
      Exit;
    end;
  Result := FClient.RunScript(InputPath, OutputPath, ScriptText, Format, Quality, Overwrite, False, 0, TimeoutMs);
end;

function TPAINTFEFacade.BatchRaw(const JobsJson: string): TPascalString;
begin
  if not EnsureService then
    Exit('');
  Result := FClient.BatchRaw(JobsJson);
end;

end.