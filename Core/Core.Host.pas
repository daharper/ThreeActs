unit Core.Host;

interface

uses
  Aptus.Core,
  Aptus.Container,
  Aptus.Application;

type
  TServicesModule = class(TTransient, IContainerModule)
  public
    procedure RegisterServices(const c: TContainer);
  end;

implementation

uses
  System.SysUtils,
  System.StrUtils,
  System.IOUtils,
  Aptus.Data,
  Aptus.Sqlite,
  Infrastructure.Migrations,
  Infrastructure.Repositories,
  Domain.Orders,
  App.Orders,
  Core.Settings,
  Core.App;

{----------------------------------------------------------------------------------------------------------------------}
function CreateSqliteContext(const aSettings: ISettings): IDataContext;
begin
  var dbSettings := aSettings.Database;

  if not SameText(dbSettings.Provider.Trim, 'Sqlite') then
    raise EApplicationError.CreateFmt('Unsupported database provider "%s"', [dbSettings.Provider]);

  var path := dbSettings.Name.Trim;

  if not TPath.IsPathRooted(path) then
    path := TPath.Combine(aSettings.StartupPath, path);

  var options := TSqliteOptions.Defaults(path);

  options.BusyTimeoutMs := dbSettings.BusyTimeoutMs;

  options.ForeignKeys := MatchText<boolean>.Given(dbSettings.ForeignKeys.Trim)
    .By('on', true)
    .By('off', false)
    .Throw('Invalid ForeignKeys setting');

  options.JournalMode := MatchText<TSqliteJournalMode>.Given(dbSettings.JournalMode.Trim)
    .By('unchanged', jmUnchanged)
    .By('delete', jmDelete)
    .By('truncate', jmTruncate)
    .By('persist', jmPersist)
    .By('memory', jmMemory)
    .By('wal', jmWal)
    .Throw('Invalid JournalMode setting');

  options.Synchronous := MatchText<TSqliteSynchronous>.Given(dbSettings.Synchronous.Trim)
    .By('full', syFull)
    .By('normal', syNormal)
    .By('extra', syExtra)
    .Throw('Invalid Synchronous setting');

  Result := TSqliteContext.Create(options);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TServicesModule.RegisterServices(const c: TContainer);
begin
  var settings := TSettings.Load;
  c.AddSingleton<ISettings>(settings);

  var context := CreateSqliteContext(settings);
  c.AddSingleton<IDataContext>(context);

  c.Add<IDataProvider, TSqliteProvider>(Singleton);
  c.Add<IDataSessionManager, TDataSessionManager>(Singleton);
  c.Add<IDataSchemaVersionStore, TSqliteSchemaVersionStore>(Singleton);
  c.Add<IMigrationRegistry, TMigrationRegistry>;
  c.Add<IMigrationManager, TMigrationManager>(Singleton);

  c.Add<IApplication, TApp>;

  c.Add<ICustomerDbSet, TCustomerDbSet>;
  c.Add<IOrderDbSet, TOrderDbSet>;
  c.Add<IOrderRepository, TOrderRepository>;

  c.AddAlias<ICustomerResolver, IOrderRepository>;
  c.AddAlias<IOrderResolver, IOrderRepository>;

  c.Add<IOrderService, TOrderService>;
end;

end.
