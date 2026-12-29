program ThreeActs;

uses
  Vcl.Forms,
  Forms.Main in 'Forms\Forms.Main.pas' {MainForm},
  Aptus.Application in 'Aptus\Aptus.Application.pas',
  Aptus.Collections.Core in 'Aptus\Aptus.Collections.Core.pas',
  Aptus.Container in 'Aptus\Aptus.Container.pas',
  Aptus.Conversions in 'Aptus\Aptus.Conversions.pas',
  Aptus.Core in 'Aptus\Aptus.Core.pas',
  Aptus.Data in 'Aptus\Aptus.Data.pas',
  Aptus.Dynamic in 'Aptus\Aptus.Dynamic.pas',
  Aptus.Reflection in 'Aptus\Aptus.Reflection.pas',
  Aptus.Specifications in 'Aptus\Aptus.Specifications.pas',
  Aptus.Sqlite in 'Aptus\Aptus.Sqlite.pas',
  Aptus.Text in 'Aptus\Aptus.Text.pas',
  Aptus.Xml in 'Aptus\Aptus.Xml.pas',
  Vcl.Themes,
  Vcl.Styles,
  Core.Host in 'Core\Core.Host.pas',
  Infrastructure.Migrations in 'Infrastructure\Infrastructure.Migrations.pas',
  Core.Settings in 'Core\Core.Settings.pas',
  Core.App in 'Core\Core.App.pas',
  Domain.Orders in 'Domain\Domain.Orders.pas',
  Infrastructure.Repositories in 'Infrastructure\Infrastructure.Repositories.pas',
  Domain.OrderSpecifications in 'Domain\Domain.OrderSpecifications.pas',
  App.Orders in 'App\App.Orders.pas';

{$R *.res}

begin
  ReportMemoryLeaksOnShutdown := true;

  { IDE managed settings }

  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.Title := 'Three Acts (Aptus 1.0)';
  TStyleManager.TrySetStyle('Windows11 Impressive Light');
  Application.CreateForm(TMainForm, MainForm);
  { application composition }

  var app := ApplicationBuilder
                .AddModule<TServicesModule>
                .UseDefaultDataContext
                .PerformMigrations
                .Build;

  app.Execute;
end.
