unit PaintFEStudio.Form;

{ PaintFE Studio - single-window LCL showcase for the PaintFE-LF service.

  Left panel : source photo and edit settings (preset, brightness, contrast,
               sharpen, vignette, rotate, resize, output format).
  Right side : original photo next to the edited result produced by the real
               PaintFE engine (headless CLI, Rust) through LingoFuse ipc:paintfe.
  Every control, caption and position lives in PaintFEStudio.Form.lfm; this
  unit only wires events and talks to TPAINTFEFacade.

  --auto mode: opens with --image / --preset, applies the edits, writes
  <name>_result.json + <name>_run.log and captures <name>_screen.png, then
  exits with code 0 on success. }

{$mode objfpc}{$H+}
{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes, Types, Math, Controls, Forms, Graphics, Dialogs, ExtCtrls, StdCtrls, Spin,
  Windows, FPImage, FPReadJPEG, FPReadPNG, FPReadBMP,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib,
  PaintFE.Types, PaintFE.Json, PaintFE.Protocol, PaintFE.Client, PaintFE.Service.Manager, PaintFE.Facade,
  PaintFEDemo.Kit;

type
  TStudioJob = class(TThread)
  public
    BaseDir, Endpoint, InputPath, OutputPath, Fmt: string;
    Quality: Integer;
    Ops: TPAINTFEOpsBuilder;
    Res: TPAINTFEEditResult;
    Info: TPAINTFEServiceInfo;
    ServiceMsg: string;
    ServiceReadyMs: Int64;
    Facade: TPAINTFEFacade;
    DoneFlag: Boolean;
    procedure Execute; override;
  end;

  TzPaintFEStudioForm = class(TForm)
  published
    PanelTop: TPanel;
    LblTitle: TLabel;
    LblSubtitle: TLabel;
    LblService: TLabel;
    PanelControls: TPanel;
    LblSource: TLabel;
    LblFile: TLabel;
    LblPreset: TLabel;
    LblBright: TLabel;
    LblContrast: TLabel;
    LblSharpen: TLabel;
    LblVignette: TLabel;
    LblRotate: TLabel;
    LblResize: TLabel;
    LblFormat: TLabel;
    LblStatus: TLabel;
    BtnOpen: TButton;
    BtnSample0: TButton;
    BtnSample1: TButton;
    CbxPreset: TComboBox;
    EdBright: TSpinEdit;
    EdContrast: TSpinEdit;
    EdSharpen: TSpinEdit;
    EdVignette: TSpinEdit;
    CbxRotate: TComboBox;
    EdResize: TSpinEdit;
    CbxFormat: TComboBox;
    BtnApply: TButton;
    BtnSave: TButton;
    MemoLog: TMemo;
    PanelWorkspace: TPanel;
    PanelOrig: TPanel;
    LblOrig: TLabel;
    ImgOrig: TImage;
    LblOrigInfo: TLabel;
    PanelOut: TPanel;
    LblOut: TLabel;
    ImgEdited: TImage;
    LblOutInfo: TLabel;
    TimerAuto: TTimer;
    procedure BtnOpenClick(Sender: TObject);
    procedure SampleClick(Sender: TObject);
    procedure PresetChanged(Sender: TObject);
    procedure BtnApplyClick(Sender: TObject);
    procedure BtnSaveClick(Sender: TObject);
    procedure DoShow(Sender: TObject);
    procedure DoTimer(Sender: TObject);
    procedure DoClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure DoDestroy(Sender: TObject);
  private
    FAuto: Boolean;
    FShotPath, FJsonPath, FLogPath, FPreviewPath: string;
    FBaseDir, FEndpoint: string;
    FImagePath: string;
    FOrigBmp, FEditedBmp: Graphics.TBitmap;
    FOrigLoaded, FEditedLoaded: Boolean;
    FOrigW, FOrigH: Integer;
    FPresetIdx, FUpdating: Integer;
    FBusy: Boolean;
    FJob: TStudioJob;
    FFacade: TPAINTFEFacade;
    FHasResult: Boolean;
    FResultOk: Boolean;
    FResult: TPAINTFEEditResult;
    FServiceTitle: string;
    FServiceReady: Boolean;
    FStatus: string;
    FStatusErr: Boolean;
    FLog: string;
    FAutoStage, FAutoWait: Integer;
    FExitCode: Integer;
    FShotDetail: string;
    procedure UpdateUI;
    procedure LoadImageFile(const APath: string; out Err: string);
    procedure PickSample(Idx: Integer);
    procedure ApplyPreset(Idx: Integer);
    function CurrentFormat: string;
    function SelectedRotate: Integer;
    function BuildOps: TPAINTFEOpsBuilder;
    procedure StartJob(const OutputPath, Fmt: string; Quality: Integer);
    procedure FinishJob;
    procedure AutoAdvance;
    procedure SaveResultJson;
    procedure FlushLog;
    function TryLoadImage(const APath: string; out Err: string): Boolean;
  public
    constructor Create(AOwner: TComponent); override;
  end;

var
  GDemoExitCode: Integer = 1;

implementation

{$R *.lfm}

procedure TStudioJob.Execute;
var
  msg: TPascalString;
  t0: UInt64;
begin
  DoneFlag := False;
  ServiceMsg := '';
  ServiceReadyMs := 0;
  try
    Facade := TPAINTFEFacade.Create(BaseDir, Endpoint, True);
    t0 := GetTickCount64;
    if not Facade.StartService(msg) then
      begin
        ServiceMsg := msg.Text;
        Res.Ok := False;
        Res.ErrorCode := 'SERVICE_NOT_RUNNING';
        Res.ErrorMessage := msg;
        DoneFlag := True;
        Exit;
      end;
    ServiceReadyMs := Int64(GetTickCount64 - t0);
    ServiceMsg := msg.Text;
    Info := Facade.Info;
    Res := Facade.Edit(InputPath, OutputPath, Ops, Fmt, Quality, True);
  except
    on E: Exception do
      begin
        Res.Ok := False;
        Res.ErrorCode := 'EXCEPTION';
        Res.ErrorMessage := E.Message;
      end;
  end;
  DoneFlag := True;
end;

{ ===================================================================== form }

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
function LoadBitmapFCL(const APath: string; Bmp: Graphics.TBitmap; out W, H: Integer; out Err: string): Boolean;
var
  img: TFPMemoryImage;
  jr: TFPReaderJPEG;
  pr: TFPReaderPNG;
  br: TFPReaderBMP;
  x, y: Integer;
  col: TFPColor;
  p: PByte;
  ext: string;
begin
  Result := False;
  Err := '';
  W := 0;
  H := 0;
  img := TFPMemoryImage.Create(0, 0);
  try
    ext := LowerCase(ExtractFileExt(APath));
    try
      if (ext = '.jpg') or (ext = '.jpeg') then
        begin
          jr := TFPReaderJPEG.Create;
          try
            img.LoadFromFile(APath, jr);
          finally
            jr.Free;
          end;
        end
      else if ext = '.png' then
        begin
          pr := TFPReaderPNG.Create;
          try
            img.LoadFromFile(APath, pr);
          finally
            pr.Free;
          end;
        end
      else
        begin
          br := TFPReaderBMP.Create;
          try
            img.LoadFromFile(APath, br);
          finally
            br.Free;
          end;
        end;
    except
      on E: Exception do
        begin
          Err := 'Image decode failed: ' + E.Message;
          Exit;
        end;
    end;
    W := img.Width;
    H := img.Height;
    if (W <= 0) or (H <= 0) then
      begin
        Err := 'Invalid image size';
        Exit;
      end;
    Bmp.PixelFormat := pf24bit;
    Bmp.SetSize(W, H);
    for y := 0 to H - 1 do
      begin
        p := PByte(Bmp.ScanLine[y]);
        for x := 0 to W - 1 do
          begin
            col := img.Colors[x, y];
            p[x * 3] := Byte(col.blue shr 8);
            p[x * 3 + 1] := Byte(col.green shr 8);
            p[x * 3 + 2] := Byte(col.red shr 8);
          end;
      end;
    Result := True;
  finally
    img.Free;
  end;
end;

constructor TzPaintFEStudioForm.Create(AOwner: TComponent);
var
  base, presetArg, tmpDir, err: string;
begin
  inherited Create(AOwner);
  FAuto := HasCmd('auto');
  FShotPath := CmdValue('shot', PASideFile('screen.png'));
  FJsonPath := CmdValue('json', PASideFile('result.json'));
  FLogPath := CmdValue('log', PASideFile('run.log'));
  FBaseDir := CmdValue('base', '');
  if FBaseDir = '' then
    FBaseDir := EnvText('PAINTFE_LF_ROOT');
  FEndpoint := CmdValue('endpoint', PAINTFE_DEFAULT_ENDPOINT);
  FBusy := False;
  FHasResult := False;
  FResultOk := False;
  FServiceReady := False;
  FServiceTitle := 'Connecting to service...';
  FStatus := 'Ready';
  FStatusErr := False;
  FExitCode := 1;
  FLog := '';
  FAutoStage := 0;
  FAutoWait := 0;
  FUpdating := 0;
  FPresetIdx := 0;
  FOrigW := 0;
  FOrigH := 0;
  FEditedLoaded := False;
  FOrigBmp := Graphics.TBitmap.Create;
  FEditedBmp := Graphics.TBitmap.Create;
  FOrigLoaded := False;
  tmpDir := PAExeDir + 'Temp';
  ForceDirectories(tmpDir);
  FPreviewPath := tmpDir + '\paintfe_studio_preview.jpg';
  FImagePath := CmdValue('image', '');
  if FImagePath = '' then
    begin
      base := PAExeDir + '..\assets\park_dog.jpg';
      if not FileExists(base) then
        base := PAExeDir + 'assets\park_dog.jpg';
      if FileExists(base) then
        FImagePath := base;
    end;
  presetArg := LowerCase(CmdValue('preset', ''));
  if (presetArg = 'clean') or (presetArg = 'clean_sharp') then FPresetIdx := 1
  else if (presetArg = 'vintage') or (presetArg = 'vintage_warm') then FPresetIdx := 2
  else if (presetArg = 'mono') or (presetArg = 'mono_art') then FPresetIdx := 3
  else if presetArg = 'custom' then FPresetIdx := 4
  else FPresetIdx := 0;
  ApplyPreset(FPresetIdx);
  AppendLogLine(FLog, 'constructor begin');
  if FImagePath <> '' then
    begin
      err := '';
      LoadImageFile(FImagePath, err);
    end;
  AppendLogLine(FLog, 'constructor done; image=' + ExtractFileName(FImagePath) + ' bmp=' + BoolWord(FOrigLoaded));
  FlushLog;
  UpdateUI;
end;

procedure TzPaintFEStudioForm.ApplyPreset(Idx: Integer);
begin
  Inc(FUpdating);
  try
    if (Idx < 0) or (Idx > 4) then Idx := 0;
    FPresetIdx := Idx;
    CbxPreset.ItemIndex := Idx;
    case Idx of
      0: begin EdBright.Value := 10; EdContrast.Value := 8; EdSharpen.Value := 12; EdVignette.Value := 0; end;
      1: begin EdBright.Value := 5; EdContrast.Value := 5; EdSharpen.Value := 8; EdVignette.Value := 0; end;
      2: begin EdBright.Value := 6; EdContrast.Value := 10; EdSharpen.Value := 6; EdVignette.Value := 35; end;
      3: begin EdBright.Value := 8; EdContrast.Value := 14; EdSharpen.Value := 10; EdVignette.Value := 25; end;
      4: ; { Custom keeps the current slider values }
    end;
    if Idx <> 4 then
      CbxRotate.ItemIndex := 0;
  finally
    Dec(FUpdating);
  end;
end;

procedure TzPaintFEStudioForm.UpdateUI;
begin
  if BtnApply = nil then Exit;
  BtnApply.Enabled := not FBusy;
  BtnOpen.Enabled := not FBusy;
  BtnSample0.Enabled := not FBusy;
  BtnSample1.Enabled := not FBusy;
  CbxPreset.Enabled := not FBusy;
  BtnSave.Enabled := FHasResult and (not FBusy);
  LblService.Caption := FServiceTitle;
  LblStatus.Caption := FStatus;
  if FStatusErr then
    LblStatus.Font.Color := 16753578
  else
    LblStatus.Font.Color := 16777215;
  if FOrigLoaded then
    ImgOrig.Picture.Assign(FOrigBmp);
  if FEditedLoaded then
    ImgEdited.Picture.Assign(FEditedBmp);
  if FImagePath <> '' then
    LblFile.Caption := ExtractFileName(FImagePath)
  else
    LblFile.Caption := 'No image loaded';
  MemoLog.Lines.Text := FLog;
end;

procedure TzPaintFEStudioForm.BtnOpenClick(Sender: TObject);
var
  dlg: TOpenDialog;
  err: string;
begin
  if FBusy then Exit;
  dlg := TOpenDialog.Create(Self);
  try
    dlg.Filter := 'Images (*.jpg;*.jpeg;*.png;*.bmp)|*.jpg;*.jpeg;*.png;*.bmp|All files (*.*)|*.*';
    dlg.Options := [ofFileMustExist];
    if (FImagePath <> '') and (ExtractFileDir(FImagePath) <> '') then
      dlg.InitialDir := ExtractFileDir(FImagePath);
    if dlg.Execute then
      LoadImageFile(dlg.FileName, err);
  finally
    dlg.Free;
  end;
end;

procedure TzPaintFEStudioForm.SampleClick(Sender: TObject);
begin
  if FBusy then Exit;
  PickSample((Sender as TComponent).Tag);
end;

procedure TzPaintFEStudioForm.PresetChanged(Sender: TObject);
begin
  if FUpdating > 0 then Exit;
  ApplyPreset(CbxPreset.ItemIndex);
  UpdateUI;
end;

procedure TzPaintFEStudioForm.BtnApplyClick(Sender: TObject);
begin
  if FBusy then Exit;
  if not FOrigLoaded then
    begin
      FStatus := 'Please choose a source photo first.';
      FStatusErr := True;
      UpdateUI;
      Exit;
    end;
  StartJob(FPreviewPath, 'jpeg', 92);
end;

procedure TzPaintFEStudioForm.BtnSaveClick(Sender: TObject);
var
  dlg: TSaveDialog;
  fmt, outPath, baseName: string;
  R: TPAINTFEEditResult;
  Ops: TPAINTFEOpsBuilder;
begin
  if FBusy or (not FOrigLoaded) then Exit;
  fmt := CurrentFormat;
  dlg := TSaveDialog.Create(Self);
  try
    baseName := ChangeFileExt(ExtractFileName(FImagePath), '');
    dlg.FileName := baseName + '_edited.' + fmt;
    dlg.Filter := UpperCase(fmt) + ' (*.' + fmt + ')|*.' + fmt + '|All files (*.*)|*.*';
    dlg.Options := [ofOverwritePrompt, ofPathMustExist];
    if FHasResult and (FResult.Output <> '') then
      dlg.InitialDir := ExtractFileDir(string(FResult.Output));
    if not dlg.Execute then Exit;
    outPath := ExpandFileName(dlg.FileName);
  finally
    dlg.Free;
  end;
  Ops := BuildOps;
  try
    if Ops.Count <= 0 then
      begin
        FStatus := 'No adjustments selected.';
        FStatusErr := True;
        UpdateUI;
        Exit;
      end;
    if FFacade = nil then
      begin
        FStatus := 'Apply edits once before saving.';
        FStatusErr := True;
        UpdateUI;
        Exit;
      end;
    FStatus := 'Saving ' + ExtractFileName(outPath) + ' ...';
    FStatusErr := False;
    UpdateUI;
    Application.ProcessMessages;
    R := FFacade.Edit(FImagePath, outPath, Ops, fmt, 92, True);
  finally
    Ops.Free;
  end;
  if R.Ok then
    begin
      FStatus := 'Saved: ' + ExtractFileName(outPath) + '  (' + R.Summary + ')';
      AppendLogLine(FLog, 'save: ' + R.Summary);
    end
  else
    begin
      FStatus := 'Save failed: ' + R.ErrorCode + ' · ' + R.ErrorMessage;
      FStatusErr := True;
      AppendLogLine(FLog, 'save failed: ' + R.ErrorCode + ': ' + R.ErrorMessage);
    end;
  FlushLog;
  UpdateUI;
end;

function TzPaintFEStudioForm.CurrentFormat: string;
begin
  case CbxFormat.ItemIndex of
    1: Result := 'png';
    2: Result := 'webp';
  else
    Result := 'jpeg';
  end;
end;

function TzPaintFEStudioForm.SelectedRotate: Integer;
begin
  case CbxRotate.ItemIndex of
    1: Result := 90;
    2: Result := 180;
    3: Result := 270;
  else
    Result := 0;
  end;
end;

function TzPaintFEStudioForm.BuildOps: TPAINTFEOpsBuilder;
var
  pct, rot, b, c, sv, vv: Integer;
  w, h: Integer;
begin
  Result := TPAINTFEOpsBuilder.Create;
  pct := EdResize.Value;
  if (pct <> 100) and FOrigLoaded and (FOrigW > 0) and (FOrigH > 0) then
    begin
      w := Max(1, Round(FOrigW * pct / 100.0));
      h := Max(1, Round(FOrigH * pct / 100.0));
      Result.AddResize(w, h);
    end;
  rot := SelectedRotate;
  if rot <> 0 then
    Result.AddRotate(rot);
  b := EdBright.Value;
  c := EdContrast.Value;
  if (b <> 0) or (c <> 0) then
    Result.AddBrightnessContrast(b, c);
  if FPresetIdx = 2 then
    Result.AddSepia(0.45);
  sv := EdSharpen.Value;
  if sv > 0 then
    Result.AddSharpen(sv / 10.0);
  if FPresetIdx = 3 then
    Result.AddDesaturate
  else if FPresetIdx = 2 then
    Result.AddNoise(6, False);
  vv := EdVignette.Value;
  if vv > 0 then
    Result.AddVignette(vv / 100.0, 0.6);
end;

procedure TzPaintFEStudioForm.LoadImageFile(const APath: string; out Err: string);
var
  w, h: Integer;
begin
  Err := '';
  if not FileExists(APath) then
    begin
      Err := 'Image not found: ' + APath;
      Exit;
    end;
  if not LoadBitmapFCL(APath, FOrigBmp, w, h, Err) then
    begin
      FOrigLoaded := False;
      FStatus := Err;
      FStatusErr := True;
      UpdateUI;
      Exit;
    end;
  FOrigLoaded := True;
  FOrigW := w;
  FOrigH := h;
  FImagePath := APath;
  FEditedLoaded := False;
  FHasResult := False;
  ImgEdited.Picture.Clear;
  AppendLogLine(FLog, 'image loaded: ' + ExtractFileName(APath) + ' (' + IntToStr(w) + 'x' + IntToStr(h) + ')');
  FStatus := 'Image loaded. Click Apply edits to run the PaintFE engine.';
  FStatusErr := False;
  LblOrigInfo.Caption := IntToStr(w) + ' × ' + IntToStr(h) + ' px  ·  source';
  LblOutInfo.Caption := '—';
  FlushLog;
  UpdateUI;
end;

function TzPaintFEStudioForm.TryLoadImage(const APath: string; out Err: string): Boolean;
begin
  LoadImageFile(APath, Err);
  Result := (Err = '') and FOrigLoaded;
end;

procedure TzPaintFEStudioForm.PickSample(Idx: Integer);
var
  p, err: string;
begin
  if Idx = 0 then p := PAExeDir + '..\assets\park_dog.jpg' else p := PAExeDir + '..\assets\small_dog.jpg';
  if not FileExists(p) then p := PAExeDir + ExtractFileName(p);
  p := ExpandFileName(p);
  if not TryLoadImage(p, err) then
    begin
      FStatus := err;
      FStatusErr := True;
      UpdateUI;
    end;
end;

procedure TzPaintFEStudioForm.StartJob(const OutputPath, Fmt: string; Quality: Integer);
var
  Ops: TPAINTFEOpsBuilder;
begin
  if FBusy then Exit;
  if not FOrigLoaded then
    begin
      FStatus := 'Please choose a source photo first.';
      FStatusErr := True;
      UpdateUI;
      Exit;
    end;
  Ops := BuildOps;
  if Ops.Count <= 0 then
    begin
      Ops.Free;
      FStatus := 'No adjustments selected.';
      FStatusErr := True;
      UpdateUI;
      Exit;
    end;
  FBusy := True;
  FHasResult := False;
  FResultOk := False;
  FStatus := 'Running PaintFE engine (' + ExtractFileName(FImagePath) + ' -> ' + Fmt + ')...';
  FStatusErr := False;
  AppendLogLine(FLog, 'request: input=' + ExtractFileName(FImagePath) + ' output=' + ExtractFileName(OutputPath) + ' format=' + Fmt + ' ops=' + Ops.AsJson);
  FJob := TStudioJob.Create(True);
  FJob.BaseDir := FBaseDir;
  FJob.Endpoint := FEndpoint;
  FJob.InputPath := FImagePath;
  FJob.OutputPath := OutputPath;
  FJob.Fmt := Fmt;
  FJob.Quality := Quality;
  FJob.Ops := Ops;
  FJob.DoneFlag := False;
  FJob.Facade := nil;
  FJob.Start;
  TimerAuto.Enabled := True;
  FlushLog;
  UpdateUI;
end;

procedure TzPaintFEStudioForm.DoTimer(Sender: TObject);
begin
  if FJob <> nil then
    begin
      if FJob.DoneFlag then
        begin
          TimerAuto.Enabled := False;
          FinishJob;
        end;
      Exit;
    end;
  if FAuto and (FAutoStage = 1) then
    begin
      TimerAuto.Enabled := False;
      AutoAdvance;
    end;
end;

procedure TzPaintFEStudioForm.FinishJob;
var
  job: TStudioJob;
  w, h: Integer;
  err, info: string;
begin
  job := FJob;
  FJob := nil;
  if job = nil then Exit;
  try
    job.WaitFor;
    if FFacade = nil then
      FFacade := job.Facade
    else if job.Facade <> nil then
      job.Facade.Free;
    job.Facade := nil;
    if job.Ops <> nil then
      begin
        job.Ops.Free;
        job.Ops := nil;
      end;
    FResult := job.Res;
    FBusy := False;
    if job.ServiceMsg <> '' then
      FServiceReady := True;
    if job.Info.Ok then
      FServiceTitle := 'PaintFE-LF v' + string(job.Info.Version.Text) + '  ·  engine ' + string(job.Info.Engine.Version.Text) + '  ·  ' + string(job.Info.Endpoint.Text)
    else
      FServiceTitle := 'Service not connected';
    AppendLogLine(FLog, 'service: ' + job.ServiceMsg);
    if job.Info.Ok then
      AppendLogLine(FLog, 'info: ' + job.Info.Summary);
    FHasResult := True;
    FResultOk := FResult.Ok;
    if FResult.Ok and FileExists(FPreviewPath) then
      begin
        err := '';
        if LoadBitmapFCL(FPreviewPath, FEditedBmp, w, h, err) then
          begin
            FEditedLoaded := True;
            info := IntToStr(w) + ' × ' + IntToStr(h) + ' px  ·  ' + IntToStr(FResult.OpCount) + ' ops  ·  engine ' +
              FormatFloat('0.0', FResult.EngineMs) + ' ms  ·  ' + FormatBytes(FResult.OutputBytes);
            LblOutInfo.Caption := info;
          end
        else
          begin
            FEditedLoaded := False;
            LblOutInfo.Caption := 'edited file written (' + err + ')';
          end;
        FStatus := 'Done: ' + IntToStr(FResult.InputWidth) + '×' + IntToStr(FResult.InputHeight) + ' → ' +
          IntToStr(FResult.Width) + '×' + IntToStr(FResult.Height) + ' in ' + FormatSec(FResult.EngineMs) +
          ' (engine), ' + IntToStr(FResult.OpCount) + ' ops';
        FStatusErr := False;
        AppendLogLine(FLog, 'edit ok: ' + FResult.Summary);
      end
    else
      begin
        FEditedLoaded := False;
        FStatus := 'Error: ' + FResult.ErrorCode + ' · ' + FResult.ErrorMessage;
        if not FResult.Ok and (not FServiceReady) and (job.ServiceMsg <> '') then
          FStatus := 'Error: ' + job.ServiceMsg;
        FStatusErr := True;
        AppendLogLine(FLog, 'edit failed: ' + FResult.ErrorCode + ': ' + FResult.ErrorMessage);
        if FResult.ErrorDetail <> '' then
          AppendLogLine(FLog, 'detail: ' + Copy(FResult.ErrorDetail, 1, 600));
      end;
  finally
    if job.Ops <> nil then
      job.Ops.Free;
    job.Free;
  end;
  FlushLog;
  UpdateUI;
  if FAuto then
    begin
      FAutoStage := 1;
      FAutoWait := 0;
      TimerAuto.Enabled := True;
    end;
end;

procedure TzPaintFEStudioForm.AutoAdvance;
begin
  if FAutoStage = 1 then
    begin
      UpdateUI;
      Update;
      Application.ProcessMessages;
      Sleep(300);
      UpdateUI;
      Update;
      Application.ProcessMessages;
      Sleep(150);
      if PACaptureForm(Self, FShotPath, FShotDetail) then
        AppendLogLine(FLog, 'screen captured: ' + ExtractFileName(FShotPath) + ' [' + FShotDetail + ']')
      else
        AppendLogLine(FLog, 'screen capture failed: ' + FShotDetail);
      SaveResultJson;
      FlushLog;
      UpdateUI;
      Application.ProcessMessages;
      if FResultOk then FExitCode := 0 else FExitCode := 1;
      GDemoExitCode := FExitCode;
      Close;
    end
    else if FAutoStage = 2 then
      begin
        AppendLogLine(FLog, 'auto timeout');
        GDemoExitCode := 1;
        Close;
      end;
end;

procedure TzPaintFEStudioForm.DoShow(Sender: TObject);
begin
  AppendLogLine(FLog, 'PaintFE Studio shown; auto=' + BoolWord(FAuto));
  FlushLog;
  UpdateUI;
  if FAuto then
    begin
      FAutoStage := 0;
      StartJob(FPreviewPath, 'jpeg', 92);
      if not FBusy then
        begin
          AppendLogLine(FLog, 'auto run could not start a request');
          GDemoExitCode := 1;
          Close;
        end;
    end;
end;

procedure TzPaintFEStudioForm.DoClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  CloseAction := caFree;
end;

procedure TzPaintFEStudioForm.DoDestroy(Sender: TObject);
begin
  TimerAuto.Enabled := False;
  if FJob <> nil then
    begin
      try
        FJob.WaitFor;
        if FFacade = nil then
          FFacade := FJob.Facade
        else
          begin
            if FJob.Facade <> nil then FJob.Facade.Free;
          end;
        FJob.Facade := nil;
        if FJob.Ops <> nil then
          begin
            FJob.Ops.Free;
            FJob.Ops := nil;
          end;
      except
      end;
      FJob.Free;
      FJob := nil;
    end;
  if FFacade <> nil then
    begin
      FFacade.Free;
      FFacade := nil;
    end;
  FOrigBmp.Free;
  FEditedBmp.Free;
  FlushLog;
  GDemoExitCode := FExitCode;
end;

procedure TzPaintFEStudioForm.FlushLog;
begin
  try
    WriteFileTextUtf8(FLogPath, FLog);
  except
  end;
end;

procedure TzPaintFEStudioForm.SaveResultJson;
var
  rootObj, dataObj, shotObj: TZ_JsonObject;
  js: TZ_JsonString;
  bytes: TBytes;
begin
  rootObj := TZ_JsonObject.Create;
  try
    rootObj.B['ok'] := FResultOk;
    rootObj.S['image'] := FImagePath;
    rootObj.S['status'] := FStatus;
    rootObj.S['preset'] := CbxPreset.Text;
    dataObj := rootObj.O['data'];
    dataObj.S['output'] := FResult.Output.Text;
    dataObj.S['format'] := FResult.Format.Text;
    dataObj.F['engine_ms'] := FResult.EngineMs;
    dataObj.F['wall_ms'] := FResult.WallMs;
    dataObj.I['input_width'] := FResult.InputWidth;
    dataObj.I['input_height'] := FResult.InputHeight;
    dataObj.I['width'] := FResult.Width;
    dataObj.I['height'] := FResult.Height;
    dataObj.I['op_count'] := FResult.OpCount;
    dataObj.F['output_bytes'] := FResult.OutputBytes;
    dataObj.S['error_code'] := FResult.ErrorCode.Text;
    dataObj.S['error_message'] := FResult.ErrorMessage.Text;
    shotObj := rootObj.O['evidence'];
    shotObj.S['screenshot'] := FShotPath;
    shotObj.S['screenshot_detail'] := FShotDetail;
    shotObj.S['service'] := FServiceTitle;
    js := rootObj.ToJSONString(True);
    bytes := js.Bytes;
    if Length(bytes) > 0 then
      WriteFileBytes(FJsonPath, bytes);
    AppendLogLine(FLog, 'result json: ' + FJsonPath + ' ok=' + BoolWord(FResultOk));
  finally
    DisposeObject(rootObj);
  end;
end;

end.