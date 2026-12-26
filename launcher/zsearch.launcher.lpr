program ZSearchLauncher;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, Interfaces, Forms, zsearch.launcherform;

{$R *.res}

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  try
    Application.CreateForm(TLauncherForm, LauncherForm);
    Application.Run;
  except
    on E: Exception do
    begin
      with TStringList.Create do
        try
          Add(E.ClassName + ': ' + E.Message);
          SaveToFile(GetEnvironmentVariable('TEMP') + '\zsearch-launcher-error.log');
        finally
          Free;
        end;
      Halt(1);
    end;
  end;
end.