unit Aptus.Application;

interface

uses
  System.SysUtils,
  Aptus.Core,
  Aptus.Container;

type
  /// <summary>Signals that the application builder is uninitialised or the default data context is already installed.</summary>
  EApplicationError = class(Exception);

  /// <summary>Defines the entry point that runs the configured application.</summary>
  IApplication = interface(IInterface)
    ['{8404CAC0-5277-45D4-BFA4-806CAA693FC3}']

    /// <summary>Runs the application after its services have been configured.</summary>
    procedure Execute;
  end;

  /// <summary>Configures application services and resolves the application entry point.</summary>
  /// <remarks>
  ///   The builder borrows its container. Keep the container alive while the builder
  ///   and its services are in use.
  /// </remarks>
  TApplicationBuilder = record
  private
    fServices: TContainer;

    function GetServices: TContainer;
  public
    /// <summary>Creates a module of type T, registers its services immediately and returns the builder.</summary>
    /// <exception cref="EApplicationError">The builder has not been initialised.</exception>
    function AddModule<T: TInterfacedObject, IContainerModule, constructor>: TApplicationBuilder; overload;

    /// <summary>Registers the supplied module's services immediately and returns the builder.</summary>
    /// <param name="aModule">The module whose services to register.</param>
    /// <exception cref="EApplicationError">The builder has not been initialised.</exception>
    /// <exception cref="EArgumentNilException">The module is nil.</exception>
    function AddModule(const aModule: IContainerModule): TApplicationBuilder; overload;

    /// <summary>Resolves and returns the registered IApplication. Call Execute on the result to run it.</summary>
    /// <exception cref="EApplicationError">The builder has not been initialised.</exception>
    /// <exception cref="EServiceNotRegistered">No default IApplication is registered.</exception>
    /// <exception cref="EServiceResolutionError">
    ///   The container cannot resolve the application or its dependencies.
    /// </exception>
    function Build: IApplication;

    /// <summary>Runs the configuration procedure immediately and returns the builder.</summary>
    /// <param name="aProc">The procedure to call with the builder's service container.</param>
    /// <exception cref="EApplicationError">The builder has not been initialised.</exception>
    /// <exception cref="EArgumentNilException">The configuration procedure is nil.</exception>
    function Configure(const aProc: TConstProc<TContainer>): TApplicationBuilder;

    /// <summary>Creates a builder that uses an existing service container.</summary>
    /// <param name="aServices">
    ///   The container to use for registration and resolution. The caller retains ownership.
    /// </param>
    /// <exception cref="EArgumentNilException">The container is nil.</exception>
    class function From(const aServices: TContainer): TApplicationBuilder; static;

    /// <summary>Activates the registered default data context on the current thread and returns the builder.</summary>
    /// <exception cref="EApplicationError">
    ///   The builder is uninitialised or the default context is already installed.
    /// </exception>
    /// <exception cref="EServiceNotRegistered">The default IDataSessionManager or IDataContext is missing.</exception>
    /// <exception cref="EServiceResolutionError">
    ///   The container cannot resolve the session manager or context.
    /// </exception>
    /// <exception cref="EDataSessionError">The context requires a different database provider.</exception>
    /// <exception cref="EDataScopeError">
    ///   A session is opening or a transaction prevents changing the context.
    /// </exception>
    /// <remarks>
    ///   The container retains the scope as application.default. Release the scope on
    ///   the thread that installed it.
    /// </remarks>
    function UseDefaultDataContext: TApplicationBuilder;

    /// <summary>Runs pending database migrations immediately and returns the builder.</summary>
    /// <exception cref="EApplicationError">The builder has not been initialised.</exception>
    /// <exception cref="EServiceNotRegistered">No default IMigrationManager is registered.</exception>
    /// <exception cref="EServiceResolutionError">The container cannot resolve the migration manager.</exception>
    /// <exception cref="EDataScopeError">Pending migrations require an active data context on this thread.</exception>
    /// <exception cref="EDataMigrationError">
    ///   Migrations are already running, a transaction is active or the schema version is incompatible.
    /// </exception>
    function PerformMigrations: TApplicationBuilder;

    /// <summary>Returns the container used to register and resolve application services.</summary>
    /// <exception cref="EApplicationError">The builder has not been initialised.</exception>
    property Services: TContainer read GetServices;
  end;

  /// <summary>Creates a builder using the supplied container or the application's shared container.</summary>
  /// <param name="aServices">The container to use. Omit it or pass nil to use the shared container.</param>
  function ApplicationBuilder(const aServices: TContainer = nil): TApplicationBuilder;

implementation

uses
  Aptus.Data;

{ functions }

{----------------------------------------------------------------------------------------------------------------------}
function ApplicationBuilder(const aServices: TContainer): TApplicationBuilder;
begin
  if Assigned(aServices) then
    Result := TApplicationBuilder.From(aServices)
  else
    Result := TApplicationBuilder.From(Container);
end;


{ TApplicationBuilder }

{----------------------------------------------------------------------------------------------------------------------}
function TApplicationBuilder.GetServices: TContainer;
begin
  if not Assigned(fServices) then
    raise EApplicationError.Create('Application builder is not initialised');

  Result := fServices;
end;

{----------------------------------------------------------------------------------------------------------------------}
class function TApplicationBuilder.From(const aServices: TContainer): TApplicationBuilder;
begin
  if not Assigned(aServices) then
    raise EArgumentNilException.Create('aServices');

  Result.fServices := aServices;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TApplicationBuilder.AddModule<T>: TApplicationBuilder;
begin
  Services.AddModule<T>;

  Result := Self;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TApplicationBuilder.AddModule(const aModule: IContainerModule): TApplicationBuilder;
begin
  Services.AddModule(aModule);

  Result := Self;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TApplicationBuilder.Build: IApplication;
begin
  Result := Services.Resolve<IApplication>;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TApplicationBuilder.Configure(const aProc: TConstProc<TContainer>): TApplicationBuilder;
begin
  if not Assigned(aProc) then
    raise EArgumentNilException.Create('aProc');

  aProc(Services);

  Result := Self;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TApplicationBuilder.UseDefaultDataContext: TApplicationBuilder;
const
  SCOPE_NAME = 'application.default';
begin
  var c := Services;

  if c.IsRegistered<IDataScope>(SCOPE_NAME) then
    raise EApplicationError.Create('Default data context is already installed');

  var db := c.Resolve<IDataSessionManager>;
  var context := c.Resolve<IDataContext>;

  var guard := db.UseContext(context);

  c.AddSingleton<IDataScope>(guard, SCOPE_NAME);

  Result := Self;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TApplicationBuilder.PerformMigrations: TApplicationBuilder;
begin
  var manager := Services.Resolve<IMigrationManager>;

  manager.Execute;

  Result := Self;
end;

end.
