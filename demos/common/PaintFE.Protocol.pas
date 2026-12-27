unit PaintFE.Protocol;
{ ============================================================================
  PaintFE.Protocol - request builders (text JSON), the ops array builder and
  response parsers for the PaintFE-LF v1 JSON envelope
  (paintfe_lf_service.py, App "PaintFE", protocol v1).

  Envelope (JSON objects, shown here without braces):
      success  ok=true, v=1, api, data, meta
      failure  ok=false, v=1, api, error.code, error.message, meta
  Parsers never raise: a malformed payload fills Ok=False with an error text.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  PaintFE.Types, PaintFE.Json;

type
  { Fluent builder for the "ops" array of paintfe.edit.
      Ops := TPAINTFEOpsBuilder.Create;
      try
        Ops.AddResize(640, 480, 'lanczos').AddRotate(90).AddSepia(0.8);
        Result := Facade.EditEx('in.png', 'out.png', Ops);
      finally
        Ops.Free;
      end; }
  TPAINTFEOpsBuilder = class(TCore_Object)
  private
    FItems: TListPascalString;
    function GetCount: Integer;
    procedure PushRaw(const OpJson: string);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;

    { Generic escape hatch: ParamsJson is a JSON object body without braces. }
    procedure AddRaw(const OpName: string; const ParamsJson: string = '');

    { geometry }
    function AddCrop(X, Y, W, H: Integer): TPAINTFEOpsBuilder;
    function AddResize(W, H: Integer; const Method: string = 'lanczos'): TPAINTFEOpsBuilder;
    function AddResizeCanvas(W, H: Integer; const Anchor: string = 'center'): TPAINTFEOpsBuilder;
    function AddRotate(Degrees: Integer): TPAINTFEOpsBuilder;
    function AddFlip(const Axis: string): TPAINTFEOpsBuilder;

    { adjust }
    function AddBrightnessContrast(Brightness, Contrast: Double): TPAINTFEOpsBuilder;
    function AddExposure(EV: Double): TPAINTFEOpsBuilder;
    function AddLevels(Black, White, Gamma: Double): TPAINTFEOpsBuilder;
    function AddHSL(Hue, Saturation, Lightness: Double): TPAINTFEOpsBuilder;
    function AddInvert: TPAINTFEOpsBuilder;
    function AddDesaturate: TPAINTFEOpsBuilder;
    function AddSepia(Strength: Double = 1.0): TPAINTFEOpsBuilder;

    { filters }
    function AddBlur(Sigma: Double): TPAINTFEOpsBuilder;
    function AddBoxBlur(Radius: Integer): TPAINTFEOpsBuilder;
    function AddMotionBlur(Angle, Distance: Double): TPAINTFEOpsBuilder;
    function AddSharpen(Amount: Double): TPAINTFEOpsBuilder;
    function AddReduceNoise(Strength: Double): TPAINTFEOpsBuilder;
    function AddMedian(Radius: Integer): TPAINTFEOpsBuilder;
    function AddNoise(Amount: Double; Monochrome: Boolean = False): TPAINTFEOpsBuilder;
    function AddPixelate(Size: Integer): TPAINTFEOpsBuilder;
    function AddCrystallize(Size: Integer): TPAINTFEOpsBuilder;
    function AddBulge(Amount: Double): TPAINTFEOpsBuilder;
    function AddTwist(Angle: Double): TPAINTFEOpsBuilder;
    function AddGlow(Radius, Intensity: Double): TPAINTFEOpsBuilder;
    function AddVignette(Strength, Softness: Double): TPAINTFEOpsBuilder;
    function AddHalftone(DotSize: Double): TPAINTFEOpsBuilder;
    function AddInk(Strength, Threshold: Double): TPAINTFEOpsBuilder;
    function AddOilPainting(Radius: Integer): TPAINTFEOpsBuilder;

    { The ops array as JSON text ("[]" when empty). }
    function AsJson: TPascalString;
    property Count: Integer read GetCount;
  end;

{ ------------------------------------------------------------- request text }

function PAWrapRequest(const ParamsJson: string; Seq: Integer = 0): TPascalString;
function PABuildEditRequest(const InputPath, OutputPath: string; const OpsJson: string = '[]';
  const Format_: string = ''; Quality: Integer = 0; Overwrite: Boolean = True;
  DryRun: Boolean = False; TimeoutSec: Integer = 0; Seq: Integer = 0): TPascalString;
function PABuildScriptRequest(const InputPath, OutputPath, ScriptText: string;
  const Format_: string = ''; Quality: Integer = 0; Overwrite: Boolean = True;
  DryRun: Boolean = False; TimeoutSec: Integer = 0; Seq: Integer = 0): TPascalString;
function PABuildBatchRequest(const JobsJson: string; Seq: Integer = 0): TPascalString;
function PABuildProbeRequest(const InputPath: string; Seq: Integer = 0): TPascalString;
function PABuildPingRequest(const Note: string = ''; Seq: Integer = 0): TPascalString;
function PABuildByeRequest(const Reason: string = 'client closing'; Seq: Integer = 0): TPascalString;
function PABuildShutdownRequest(const Reason: string = 'client request'; Seq: Integer = 0): TPascalString;

{ ----------------------------------------------------------------- envelope }

function PAEnvelopeOk(root: TZ_JsonObject): Boolean;
procedure PAReadError(root: TZ_JsonObject; out Code, Msg, Detail: TPascalString);
procedure PAErrorFromRaw(const Raw: TPascalString; out Code, Msg: TPascalString);

{ ------------------------------------------------------------------ parsers }

function PAParseInfo(root: TZ_JsonObject; const Raw: TPascalString): TPAINTFEServiceInfo;
function PAParseHealth(root: TZ_JsonObject; const Raw: TPascalString): TPAINTFEHealth;
function PAParseProbe(root: TZ_JsonObject; const Raw: TPascalString): TPAINTFEProbeResult;
function PAParseEdit(root: TZ_JsonObject; WallMs: Double; const Raw: TPascalString): TPAINTFEEditResult;

implementation

{ =========================================================== ops builder }

constructor TPAINTFEOpsBuilder.Create;
begin
  inherited Create;
  FItems := TListPascalString.Create;
end;

destructor TPAINTFEOpsBuilder.Destroy;
begin
  if FItems <> nil then
    DisposeObject(FItems);
  inherited Destroy;
end;

function TPAINTFEOpsBuilder.GetCount: Integer;
begin
  Result := FItems.Count;
end;

procedure TPAINTFEOpsBuilder.Clear;
begin
  FItems.Clear;
end;

procedure TPAINTFEOpsBuilder.PushRaw(const OpJson: string);
begin
  FItems.Add(TPascalString(OpJson));
end;

procedure TPAINTFEOpsBuilder.AddRaw(const OpName: string; const ParamsJson: string);
begin
  if Trim(ParamsJson) = '' then
    PushRaw('{"op":' + PAQuote(OpName) + '}')
  else
    PushRaw('{"op":' + PAQuote(OpName) + ',' + ParamsJson + '}');
end;

function TPAINTFEOpsBuilder.AsJson: TPascalString;
var
  s: string;
  i: Integer;
begin
  s := '[';
  for i := 0 to FItems.Count - 1 do
    begin
      if i > 0 then
        s := s + ',';
      s := s + FItems[i].Text;
    end;
  s := s + ']';
  Result := TPascalString(s);
end;

function TPAINTFEOpsBuilder.AddCrop(X, Y, W, H: Integer): TPAINTFEOpsBuilder;
begin
  AddRaw('crop', Format('"x":%d,"y":%d,"width":%d,"height":%d', [X, Y, W, H]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddResize(W, H: Integer; const Method: string): TPAINTFEOpsBuilder;
begin
  AddRaw('resize', Format('"width":%d,"height":%d,"method":%s',
    [W, H, PAQuote(Method)]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddResizeCanvas(W, H: Integer; const Anchor: string): TPAINTFEOpsBuilder;
begin
  AddRaw('resize_canvas', Format('"width":%d,"height":%d,"anchor":%s',
    [W, H, PAQuote(Anchor)]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddRotate(Degrees: Integer): TPAINTFEOpsBuilder;
begin
  AddRaw('rotate', Format('"degrees":%d', [Degrees]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddFlip(const Axis: string): TPAINTFEOpsBuilder;
begin
  AddRaw('flip', '"axis":' + PAQuote(Axis));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddBrightnessContrast(Brightness, Contrast: Double): TPAINTFEOpsBuilder;
begin
  AddRaw('brightness_contrast', Format('"brightness":%s,"contrast":%s',
    [PAFloatStr(Brightness), PAFloatStr(Contrast)]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddExposure(EV: Double): TPAINTFEOpsBuilder;
begin
  AddRaw('exposure', '"ev":' + PAFloatStr(EV));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddLevels(Black, White, Gamma: Double): TPAINTFEOpsBuilder;
begin
  AddRaw('levels', Format('"black":%s,"white":%s,"gamma":%s',
    [PAFloatStr(Black), PAFloatStr(White), PAFloatStr(Gamma)]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddHSL(Hue, Saturation, Lightness: Double): TPAINTFEOpsBuilder;
begin
  AddRaw('hsl', Format('"hue":%s,"saturation":%s,"lightness":%s',
    [PAFloatStr(Hue), PAFloatStr(Saturation), PAFloatStr(Lightness)]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddInvert: TPAINTFEOpsBuilder;
begin
  AddRaw('invert');
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddDesaturate: TPAINTFEOpsBuilder;
begin
  AddRaw('desaturate');
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddSepia(Strength: Double): TPAINTFEOpsBuilder;
begin
  AddRaw('sepia', '"strength":' + PAFloatStr(Strength));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddBlur(Sigma: Double): TPAINTFEOpsBuilder;
begin
  AddRaw('blur', '"sigma":' + PAFloatStr(Sigma));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddBoxBlur(Radius: Integer): TPAINTFEOpsBuilder;
begin
  AddRaw('box_blur', Format('"radius":%d', [Radius]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddMotionBlur(Angle, Distance: Double): TPAINTFEOpsBuilder;
begin
  AddRaw('motion_blur', Format('"angle":%s,"distance":%s',
    [PAFloatStr(Angle), PAFloatStr(Distance)]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddSharpen(Amount: Double): TPAINTFEOpsBuilder;
begin
  AddRaw('sharpen', '"amount":' + PAFloatStr(Amount));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddReduceNoise(Strength: Double): TPAINTFEOpsBuilder;
begin
  AddRaw('reduce_noise', '"strength":' + PAFloatStr(Strength));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddMedian(Radius: Integer): TPAINTFEOpsBuilder;
begin
  AddRaw('median', Format('"radius":%d', [Radius]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddNoise(Amount: Double; Monochrome: Boolean): TPAINTFEOpsBuilder;
begin
  if Monochrome then
    AddRaw('noise', Format('"amount":%s,"monochrome":true', [PAFloatStr(Amount)]))
  else
    AddRaw('noise', Format('"amount":%s,"monochrome":false', [PAFloatStr(Amount)]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddPixelate(Size: Integer): TPAINTFEOpsBuilder;
begin
  AddRaw('pixelate', Format('"size":%d', [Size]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddCrystallize(Size: Integer): TPAINTFEOpsBuilder;
begin
  AddRaw('crystallize', Format('"size":%d', [Size]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddBulge(Amount: Double): TPAINTFEOpsBuilder;
begin
  AddRaw('bulge', '"amount":' + PAFloatStr(Amount));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddTwist(Angle: Double): TPAINTFEOpsBuilder;
begin
  AddRaw('twist', '"angle":' + PAFloatStr(Angle));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddGlow(Radius, Intensity: Double): TPAINTFEOpsBuilder;
begin
  AddRaw('glow', Format('"radius":%s,"intensity":%s',
    [PAFloatStr(Radius), PAFloatStr(Intensity)]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddVignette(Strength, Softness: Double): TPAINTFEOpsBuilder;
begin
  AddRaw('vignette', Format('"strength":%s,"softness":%s',
    [PAFloatStr(Strength), PAFloatStr(Softness)]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddHalftone(DotSize: Double): TPAINTFEOpsBuilder;
begin
  AddRaw('halftone', '"dot_size":' + PAFloatStr(DotSize));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddInk(Strength, Threshold: Double): TPAINTFEOpsBuilder;
begin
  AddRaw('ink', Format('"strength":%s,"threshold":%s',
    [PAFloatStr(Strength), PAFloatStr(Threshold)]));
  Result := Self;
end;

function TPAINTFEOpsBuilder.AddOilPainting(Radius: Integer): TPAINTFEOpsBuilder;
begin
  AddRaw('oil_painting', Format('"radius":%d', [Radius]));
  Result := Self;
end;

{ =========================================================== request text }

function PAWrapRequest(const ParamsJson: string; Seq: Integer): TPascalString;
begin
  Result := TPascalString(Format('{"v":%d,"seq":%d,"data":%s}',
    [PAINTFE_PROTOCOL_VERSION, Seq, ParamsJson]));
end;

function PABuildEditRequest(const InputPath, OutputPath: string; const OpsJson: string;
  const Format_: string; Quality: Integer; Overwrite: Boolean; DryRun: Boolean;
  TimeoutSec: Integer; Seq: Integer): TPascalString;
var
  s: string;
begin
  s := '{"input":' + PAQuote(InputPath) + ',"output":' + PAQuote(OutputPath);
  if Trim(OpsJson) <> '' then
    s := s + ',"ops":' + OpsJson;
  if Format_ <> '' then
    s := s + ',"format":' + PAQuote(Format_);
  if Quality > 0 then
    s := s + ',"quality":' + IntToStr(Quality);
  if Overwrite then
    s := s + ',"overwrite":true'
  else
    s := s + ',"overwrite":false';
  if DryRun then
    s := s + ',"dry_run":true';
  if TimeoutSec > 0 then
    s := s + ',"timeout_s":' + IntToStr(TimeoutSec);
  s := s + '}';
  Result := PAWrapRequest(s, Seq);
end;

function PABuildScriptRequest(const InputPath, OutputPath, ScriptText: string;
  const Format_: string; Quality: Integer; Overwrite: Boolean; DryRun: Boolean;
  TimeoutSec: Integer; Seq: Integer): TPascalString;
var
  s: string;
begin
  s := '{"input":' + PAQuote(InputPath) + ',"output":' + PAQuote(OutputPath) +
    ',"script":' + PAQuote(ScriptText);
  if Format_ <> '' then
    s := s + ',"format":' + PAQuote(Format_);
  if Quality > 0 then
    s := s + ',"quality":' + IntToStr(Quality);
  if Overwrite then
    s := s + ',"overwrite":true'
  else
    s := s + ',"overwrite":false';
  if DryRun then
    s := s + ',"dry_run":true';
  if TimeoutSec > 0 then
    s := s + ',"timeout_s":' + IntToStr(TimeoutSec);
  s := s + '}';
  Result := PAWrapRequest(s, Seq);
end;

function PABuildBatchRequest(const JobsJson: string; Seq: Integer): TPascalString;
begin
  Result := PAWrapRequest('{"jobs":' + JobsJson + '}', Seq);
end;

function PABuildProbeRequest(const InputPath: string; Seq: Integer): TPascalString;
begin
  Result := PAWrapRequest('{"input":' + PAQuote(InputPath) + '}', Seq);
end;

function PABuildPingRequest(const Note: string; Seq: Integer): TPascalString;
begin
  Result := PAWrapRequest('{"note":' + PAQuote(Note) + '}', Seq);
end;

function PABuildByeRequest(const Reason: string; Seq: Integer): TPascalString;
begin
  Result := PAWrapRequest('{"reason":' + PAQuote(Reason) + '}', Seq);
end;

function PABuildShutdownRequest(const Reason: string; Seq: Integer): TPascalString;
begin
  Result := PAWrapRequest('{"reason":' + PAQuote(Reason) + '}', Seq);
end;

{ =============================================================== envelope }

function PAEnvelopeOk(root: TZ_JsonObject): Boolean;
begin
  Result := (root <> nil) and PAGetB(root, 'ok', False);
end;

procedure PAReadError(root: TZ_JsonObject; out Code, Msg, Detail: TPascalString);
var
  err: TZ_JsonObject;
begin
  Code := '';
  Msg := '';
  Detail := '';
  if root = nil then
    Exit;
  err := PAObj(root, 'error');
  if err <> nil then
    begin
      Code := PAGetS(err, 'code');
      Msg := PAGetS(err, 'message');
      Detail := PAGetS(err, 'detail');
    end
  else
    Msg := PAGetS(root, 'message');
end;

procedure PAErrorFromRaw(const Raw: TPascalString; out Code, Msg: TPascalString);
begin
  Code := '';
  Msg := '';
  if Raw = '' then
    begin
      Code := 'NO_RESPONSE';
      Msg := 'service returned an empty response';
      Exit;
    end;
  Msg := Raw;
end;

{ ================================================================ parsers }

function PAParseInfo(root: TZ_JsonObject; const Raw: TPascalString): TPAINTFEServiceInfo;
var
  data, eng: TZ_JsonObject;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  if root = nil then
    begin
      Result.ErrorCode := 'BAD_RESPONSE';
      Result.ErrorMessage := 'response is not valid JSON';
      Exit;
    end;
  Result.Ok := PAEnvelopeOk(root);
  if not Result.Ok then
    begin
      PAReadError(root, Result.ErrorCode, Result.ErrorMessage, Result.ErrorDetail);
      Exit;
    end;
  data := PAObj(root, 'data');
  if data = nil then
    Exit;
  Result.Name := PAGetS(data, 'name');
  Result.Service := PAGetS(data, 'service');
  Result.Version := PAGetS(data, 'version');
  Result.Endpoint := PAGetS(data, 'endpoint');
  Result.Operations := PAGetI(data, 'operations', 0);
  Result.Clients := PAGetI(data, 'clients', 0);
  Result.Formats := PAGetStrArray(data, 'formats');
  eng := PAObj(data, 'engine');
  if eng <> nil then
    begin
      Result.Engine.Name := PAGetS(eng, 'name');
      Result.Engine.Version := PAGetS(eng, 'version');
      Result.Engine.ExpectedVersion := PAGetS(eng, 'expected_version');
      Result.Engine.Platform := PAGetS(eng, 'platform');
      Result.Engine.Available := PAGetB(eng, 'available', False);
    end;
end;

function PAParseHealth(root: TZ_JsonObject; const Raw: TPascalString): TPAINTFEHealth;
var
  data: TZ_JsonObject;
  callers: TZ_JsonArray;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  if root = nil then
    begin
      Result.ErrorCode := 'BAD_RESPONSE';
      Result.ErrorMessage := 'response is not valid JSON';
      Exit;
    end;
  Result.Ok := PAEnvelopeOk(root);
  if not Result.Ok then
    begin
      PAReadError(root, Result.ErrorCode, Result.ErrorMessage, Result.ErrorDetail);
      Exit;
    end;
  data := PAObj(root, 'data');
  if data = nil then
    Exit;
  Result.Status := PAGetS(data, 'status');
  Result.Service := PAGetS(data, 'service');
  Result.Version := PAGetS(data, 'version');
  Result.Endpoint := PAGetS(data, 'endpoint');
  Result.EngineFound := PAGetB(data, 'engine_found', False);
  Result.EnginePath := PAGetS(data, 'engine_path');
  Result.EngineVersion := PAGetS(data, 'engine_version');
  Result.Platform := PAGetS(data, 'platform');
  Result.Python := PAGetS(data, 'python');
  Result.Pillow := PAGetB(data, 'pillow', False);
  Result.UptimeS := PAGetF(data, 'uptime_s', 0);
  callers := PAArr(data, 'callers');
  if callers <> nil then
    Result.Callers := callers.Count;
end;

function PAParseProbe(root: TZ_JsonObject; const Raw: TPascalString): TPAINTFEProbeResult;
var
  data: TZ_JsonObject;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  if root = nil then
    begin
      Result.ErrorCode := 'BAD_RESPONSE';
      Result.ErrorMessage := 'response is not valid JSON';
      Exit;
    end;
  Result.Ok := PAEnvelopeOk(root);
  if not Result.Ok then
    begin
      PAReadError(root, Result.ErrorCode, Result.ErrorMessage, Result.ErrorDetail);
      Exit;
    end;
  data := PAObj(root, 'data');
  if data = nil then
    begin
      Result.Ok := False;
      Result.ErrorCode := 'BAD_RESPONSE';
      Result.ErrorMessage := 'response has no data object';
      Exit;
    end;
  Result.Input := PAGetS(data, 'input');
  Result.Format := PAGetS(data, 'format');
  Result.Mode := PAGetS(data, 'mode');
  Result.Width := PAGetI(data, 'width', 0);
  Result.Height := PAGetI(data, 'height', 0);
  Result.Frames := PAGetI(data, 'frames', 1);
  Result.Bytes := PAGetI64(data, 'bytes', 0);
end;

function PAParseEdit(root: TZ_JsonObject; WallMs: Double; const Raw: TPascalString): TPAINTFEEditResult;
var
  data: TZ_JsonObject;
  opsArr: TZ_JsonArray;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  Result.WallMs := WallMs;
  if root = nil then
    begin
      Result.ErrorCode := 'BAD_RESPONSE';
      Result.ErrorMessage := 'response is not valid JSON';
      Exit;
    end;
  Result.Ok := PAEnvelopeOk(root);
  if not Result.Ok then
    begin
      PAReadError(root, Result.ErrorCode, Result.ErrorMessage, Result.ErrorDetail);
      Exit;
    end;
  data := PAObj(root, 'data');
  if data = nil then
    begin
      Result.Ok := False;
      Result.ErrorCode := 'BAD_RESPONSE';
      Result.ErrorMessage := 'response has no data object';
      Exit;
    end;
  Result.Input := PAGetS(data, 'input');
  Result.Output := PAGetS(data, 'output');
  Result.Format := PAGetS(data, 'format');
  Result.Script := PAGetS(data, 'script');
  Result.Width := PAGetI(data, 'width', 0);
  Result.Height := PAGetI(data, 'height', 0);
  Result.InputWidth := PAGetI(data, 'input_width', 0);
  Result.InputHeight := PAGetI(data, 'input_height', 0);
  Result.OutputBytes := PAGetI64(data, 'output_bytes', 0);
  Result.EngineMs := PAGetF(data, 'engine_ms', 0);
  Result.DryRun := PAGetB(data, 'dry_run', False);
  opsArr := PAArr(data, 'ops');
  if opsArr <> nil then
    Result.OpCount := opsArr.Count;
end;

end.