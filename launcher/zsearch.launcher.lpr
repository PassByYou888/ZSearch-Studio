program ZSearchLauncher;

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, zsearch.launcherform;

{$R *.res}

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.CreateForm(TLauncherForm, LauncherForm);
  Application.Run;
end.