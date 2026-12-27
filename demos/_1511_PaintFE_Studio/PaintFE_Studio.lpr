program PaintFE_Studio;
{ PaintFE Studio - single-window LCL demo for the PaintFE-LF service. }
{$mode objfpc}{$H+}
{$CODEPAGE UTF8}

uses
  Interfaces, Forms, PaintFEStudio.Form;

var
  StudioForm: TzPaintFEStudioForm;
begin
  RequireDerivedFormResource := False;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PaintFE Studio';
  Application.CreateForm(TzPaintFEStudioForm, StudioForm);
  Application.Run;
  ExitCode := GDemoExitCode;
end.