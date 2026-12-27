unit PaintFEHost.Form;
{ ============================================================================
  主程序侧接入示例：拉起改版 PaintFE GUI、等待“完成并返回”、刷新图片。
  ============================================================================ }
{$mode objfpc}{$H+}
{$CODEPAGE UTF8}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, ExtCtrls, StdCtrls,
  PaintFE.Editor.Host;

type
  TfrmPaintFEHost = class(TForm)
    pnlHeader: TPanel;
    lblTitle: TLabel;
    lblSubtitle: TLabel;
    pnlLeft: TPanel;
    lblPurpose: TLabel;
    lblClickPath: TLabel;
    lblPathCaption: TLabel;
    lblPath: TLabel;
    lblStatusCaption: TLabel;
    lblStatus: TLabel;
    btnEdit: TButton;
    btnReset: TButton;
    lblLogCaption: TLabel;
    mmoLog: TMemo;
    pnlPreview: TPanel;
    imgPreview: TImage;
    TimerPoll: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure btnEditClick(Sender: TObject);
    procedure btnResetClick(Sender: TObject);
    procedure TimerPollTimer(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
  private
    FHost: TPaintFEEditorHost;
    FEditorExe: string;
    FOriginalImage: string;
    FCurrentImage: string;
    FTempDir: string;
    FNextOutputIndex: Integer;
    procedure ResolvePaths;
    procedure LoadPreview(const AFile: string);
    procedure AppendLog(const S: string);
    procedure SetBusy(ABusy: Boolean);
    function ArgValue(const AName, ADefault: string): string;
    procedure ApplyResult(const Res: TPaintFEReturnResult);
  public
  end;

var
  frmPaintFEHost: TfrmPaintFEHost;

implementation

{$R *.lfm}

function TfrmPaintFEHost.ArgValue(const AName, ADefault: string): string;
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

procedure TfrmPaintFEHost.ResolvePaths;
var
  ExeDir: string;
  Candidate: string;
begin
  ExeDir := IncludeTrailingPathDelimiter(ExtractFilePath(ExpandFileName(ParamStr(0))));

  FOriginalImage := Trim(ArgValue('image', ''));
  if FOriginalImage = '' then
    FOriginalImage := Trim(GetEnvironmentVariable('PAINTFE_DEMO_IMAGE'));
  if FOriginalImage = '' then
  begin
    Candidate := ExeDir + 'assets/sample.png';
    if FileExists(Candidate) then
      FOriginalImage := Candidate
    else
    begin
      Candidate := ExeDir + '../../tests/assets/sample.png';
      if FileExists(Candidate) then
        FOriginalImage := Candidate;
    end;
  end;
  if FOriginalImage <> '' then
    FOriginalImage := ExpandFileName(FOriginalImage);

  FEditorExe := Trim(ArgValue('editor', ''));
  if FEditorExe = '' then
    FEditorExe := Trim(GetEnvironmentVariable('PAINTFE_EDITOR'));
  if FEditorExe = '' then
  begin
    Candidate := ExeDir + 'PaintFE';
    if FileExists(Candidate) then
      FEditorExe := Candidate
    else
    begin
      Candidate := ExeDir + '../../engine/PaintFE';
      if FileExists(Candidate) then
        FEditorExe := Candidate;
    end;
  end;
  if FEditorExe <> '' then
    FEditorExe := ExpandFileName(FEditorExe);

  FTempDir := IncludeTrailingPathDelimiter(GetTempDir(True)) +
    'paintfe_host_demo_' + FormatDateTime('yyyymmdd_hhnnss', Now);
  ForceDirectories(FTempDir);
  FNextOutputIndex := 0;
end;

procedure TfrmPaintFEHost.LoadPreview(const AFile: string);
begin
  if not FileExists(AFile) then
  begin
    imgPreview.Picture.Clear;
    Exit;
  end;
  try
    imgPreview.Picture.LoadFromFile(AFile);
    imgPreview.Invalidate;
  except
    on E: Exception do
      AppendLog('预览加载失败: ' + E.Message);
  end;
end;

procedure TfrmPaintFEHost.AppendLog(const S: string);
begin
  mmoLog.Lines.Add(FormatDateTime('hh:nn:ss', Now) + '  ' + S);
  mmoLog.SelStart := Length(mmoLog.Text);
  mmoLog.SelLength := 0;
end;

procedure TfrmPaintFEHost.SetBusy(ABusy: Boolean);
begin
  btnEdit.Enabled := (not ABusy) and FileExists(FEditorExe) and FileExists(FCurrentImage);
  btnReset.Enabled := (not ABusy) and FileExists(FOriginalImage);
end;

procedure TfrmPaintFEHost.ApplyResult(const Res: TPaintFEReturnResult);
begin
  TimerPoll.Enabled := False;
  if Res.Success then
  begin
    FCurrentImage := Res.OutputFile;
    LoadPreview(FCurrentImage);
    lblPath.Caption := FCurrentImage;
    lblStatus.Caption := Format('已返回：%d×%d %s，%d 字节',
      [Res.Width, Res.Height, UpperCase(Res.Format), Res.Bytes]);
    AppendLog('编辑器返回成功 -> ' + Res.OutputFile);
    AppendLog(Format('分辨率 %d×%d，格式 %s，大小 %d 字节',
      [Res.Width, Res.Height, Res.Format, Res.Bytes]));
    btnEdit.Caption := '继续在 PaintFE 中编辑';
  end
  else if Res.Status = phsCancelled then
  begin
    lblStatus.Caption := '已取消编辑，继续显示原图（原文件未修改）';
    AppendLog('编辑器已取消返回（' + Res.StatusText + '）');
  end
  else
  begin
    lblStatus.Caption := '返回失败：' + Res.StatusText + ' ' + Res.Message;
    AppendLog('返回失败: ' + Res.StatusText + ' — ' + Res.Message);
  end;
  SetBusy(False);
end;

procedure TfrmPaintFEHost.FormCreate(Sender: TObject);
begin
  ResolvePaths;
  FHost := TPaintFEEditorHost.Create(FEditorExe);
  TimerPoll.Enabled := False;
  mmoLog.Clear;

  if not FileExists(FCurrentImage) then
  begin
    if FileExists(FOriginalImage) then
      FCurrentImage := FOriginalImage
    else
      FCurrentImage := '';
  end;

  lblPath.Caption := FCurrentImage;
  if FileExists(FOriginalImage) then
  begin
    LoadPreview(FOriginalImage);
    lblStatus.Caption := '就绪：原图已加载，点击左侧按钮打开 PaintFE 编辑器';
    AppendLog('原图: ' + FOriginalImage);
  end
  else
  begin
    lblStatus.Caption := '未找到示例原图，请用 --image=<图片路径> 启动';
    AppendLog('未找到原图: ' + FOriginalImage);
  end;
  if FEditorExe = '' then
  begin
    lblStatus.Caption := '未找到改版 PaintFE，请用 --editor=<路径> 或 PAINTFE_EDITOR 指定';
    AppendLog('未找到编辑器路径');
  end
  else
    AppendLog('编辑器: ' + FEditorExe);
  SetBusy(False);
end;

procedure TfrmPaintFEHost.FormDestroy(Sender: TObject);
begin
  TimerPoll.Enabled := False;
  FreeAndNil(FHost);
end;

procedure TfrmPaintFEHost.btnEditClick(Sender: TObject);
var
  OutFile, MetaFile: string;
begin
  if (FHost = nil) or (FCurrentImage = '') then
    Exit;
  if not FileExists(FEditorExe) then
  begin
    lblStatus.Caption := '编辑器不存在：' + FEditorExe;
    Exit;
  end;
  Inc(FNextOutputIndex);
  OutFile := IncludeTrailingPathDelimiter(FTempDir) +
    'edited_' + IntToStr(FNextOutputIndex) + '.png';
  MetaFile := OutFile + '.meta.json';

  SetBusy(True);
  lblStatus.Caption := '正在启动 PaintFE 编辑器...';
  AppendLog('拉起编辑器: ' + FEditorExe);
  if not FHost.Launch(FCurrentImage, OutFile, MetaFile) then
  begin
    lblStatus.Caption := '启动失败：' + FHost.LastError;
    AppendLog('启动失败: ' + FHost.LastError);
    SetBusy(False);
    Exit;
  end;
  lblStatus.Caption := 'PaintFE 已打开：请编辑，完成后点击编辑器顶栏「完成并返回」';
  AppendLog('等待编辑器返回（输出: ' + OutFile + '）');
  TimerPoll.Enabled := True;
end;

procedure TfrmPaintFEHost.btnResetClick(Sender: TObject);
begin
  if not FileExists(FOriginalImage) then
    Exit;
  FCurrentImage := FOriginalImage;
  LoadPreview(FCurrentImage);
  lblPath.Caption := FCurrentImage;
  lblStatus.Caption := '已重置为原图';
  AppendLog('重置为原图: ' + FOriginalImage);
  btnEdit.Caption := '打开 PaintFE 编辑图片';
  SetBusy(False);
end;

procedure TfrmPaintFEHost.TimerPollTimer(Sender: TObject);
var
  Res: TPaintFEReturnResult;
begin
  if FHost = nil then
  begin
    TimerPoll.Enabled := False;
    Exit;
  end;
  if FHost.CheckCompleted(Res) then
    ApplyResult(Res);
end;

procedure TfrmPaintFEHost.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  TimerPoll.Enabled := False;
  CanClose := True;
end;

end.