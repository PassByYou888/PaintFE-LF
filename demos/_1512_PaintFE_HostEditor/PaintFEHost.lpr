program PaintFEHost;
{ ============================================================================
  PaintFEHost - Linux Lazarus 宿主应用 Demo（PaintFE-LF GUI 编辑器接入）

  用途：
    主程序窗口显示一张图片；点击“打开 PaintFE 编辑图片”后拉起改版 PaintFE
    GUI 编辑器。用户在 PaintFE 中编辑，点击顶栏“完成并返回”（或 Ctrl+Enter），
    编辑器导出结果并退出；本 Demo 轮询进程结束后读取状态 JSON，自动把返回的
    图片加载到右侧预览区。
  点击路径：
    “打开 PaintFE 编辑图片”按钮 -> 在 PaintFE 中编辑 -> 点击顶栏
    “完成并返回”按钮（或 Ctrl+Enter）-> 主程序自动刷新预览。
  命令行：
    PaintFEHost --editor=<改版 PaintFE 可执行文件> --image=<原图>
  ============================================================================ }
{$mode objfpc}{$H+}
{$CODEPAGE UTF8}

uses
  Interfaces, Forms, PaintFEHost.Form;
{$R *.res}

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.CreateForm(TfrmPaintFEHost, frmPaintFEHost);
  Application.Run;
end.