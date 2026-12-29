{-----------------------------------------------------------------------------------------------------------------------
  Project:     Aptus
  Unit:        Aptus.Container
  Author:      David Harper
  License:     MIT
  History:     2026-11-12 Initial version 0.1
  Purpose:     Provides a lightweight, Delphi-native dependency injection container.
-----------------------------------------------------------------------------------------------------------------------}

unit Aptus.Container;

interface

uses
  System.SysUtils,
  System.TypInfo,
  System.Rtti,
  System.Generics.Collections,
  System.Generics.Defaults,
  Aptus.Core,
  Aptus.Reflection;

type
  /// <summary>Base exception for errors raised by the service container.</summary>
  EContainerError = class(Exception);

  /// <summary>Signals that no service is registered for the requested type and name.</summary>
  EServiceNotRegistered = class(EContainerError);

  /// <summary>Signals an attempt to register the same service type and name twice.</summary>
  EServiceAlreadyRegistered = class(EContainerError);

  /// <summary>Signals that the container cannot create or supply a registered service.</summary>
  EServiceResolutionError = class(EContainerError);

  /// <summary>Signals that a service depends on itself, directly or through other services.</summary>
  ECircularDependencyError = class(EServiceResolutionError);

  /// <summary>Keeps scoped services available for a unit of work on the current thread.</summary>
  /// <remarks>Close the scope or release its last reference on the thread that opened it.</remarks>
  IContainerScope = interface(IInterface)
    ['{B4418854-E08C-4441-8256-6DB17223D87F}']

    /// <summary>
    ///   Releases the services held by this scope and frees its owned objects. Closing it again has no effect.
    /// </summary>
    /// <exception cref="EServiceResolutionError">
    ///   This container is resolving a service on the current thread.
    /// </exception>
    /// <exception cref="EContainerError">The scope belongs to another thread.</exception>
    procedure Close;
  end;

  /// <summary>
  ///   Determines whether a service is shared across the container, created per request or shared within a
  ///   scope.
  /// </summary>
  /// <remarks>
  ///   Without an active scope, scoped interfaces behave as transient services and scoped classes cannot be
  ///   resolved.
  /// </remarks>
  TServiceLifetime = (Singleton, Transient, Scoped);

  TContainer = class;

  /// <summary>Groups related registrations so they can be added to a container together.</summary>
  IContainerModule = interface(IInterface)
    ['{72A5AE5D-7745-426C-AC40-7268F684A740}']

    /// <summary>Adds this module's service registrations to the supplied container.</summary>
    /// <param name="aContainer">The container that receives the registrations.</param>
    procedure RegisterServices(const aContainer: TContainer);
  end;

  /// <summary>Registers services and supplies instances with their constructor dependencies.</summary>
  /// <remarks>
  ///   Services are identified by type and an optional case-insensitive name. Service interfaces require a
  ///   GUID. When a constructor is called, it takes responsibility for transient class dependencies. Singleton
  ///   and scoped objects are borrowed.
  /// </remarks>
  TContainer = class
  private type
    TServiceKey = record
      ServiceType: PTypeInfo;
      Name: string;

      class function Create(const aType: PTypeInfo; const aName: string): TServiceKey; static;
    end;

    PResolutionFrame = ^TResolutionFrame;

    TResolutionFrame = record
      Previous: PResolutionFrame;
      Owner: TContainer;
      Key: TServiceKey;
      Lifetime: TServiceLifetime;
    end;

    TKeyComparer = class(TInterfacedObject, IEqualityComparer<TServiceKey>)
    public
      function Equals(const aLeft, aRight: TServiceKey): boolean; reintroduce;
      function GetHashCode(const aValue: TServiceKey): integer; reintroduce;
    end;

    TRegistrationKind = (rkInstance, rkFactory, rkTypeMap, rkAlias);

    TRegistration = record
      Kind: TRegistrationKind;
      Lifetime: TServiceLifetime;
      ImplClass: TClass;
      FactoryIntf: TConstFunc<IInterface>;
      FactoryObj: TConstFunc<TObject>;
      AliasKey: TServiceKey;
    end;

    TServiceValue = record
      Intf: IInterface;
      Obj: TObject;
      OwnsObject: boolean;
    end;

    // The container synchronizes the singleton store. Scoped stores will be thread-affine.
    TInstanceStore = class
    private
      fIndices: TDictionary<TServiceKey, NativeInt>;
      fValues: TList<TServiceValue>;
    public
      procedure Add(const aKey: TServiceKey; const aValue: TServiceValue);
      function ContainsObject(const aObject: TObject): boolean;
      function TryGet(const aKey: TServiceKey; out aValue: TServiceValue): boolean;

      constructor Create(const aComparer: IEqualityComparer<TServiceKey>);
      destructor Destroy; override;
    end;

    TScopeFrame = class
    public
      Owner: TContainer;
      Previous: TScopeFrame;
      Instances: TInstanceStore;

      constructor Create(const aOwner: TContainer);
      destructor Destroy; override;
    end;

    TScopeGuard = class(TInterfacedObject, IContainerScope)
    private
      fFrame: TScopeFrame;
    public
      procedure Close;
      destructor Destroy; override;
    end;

    TContainerState = class
    public
      Registrations: TDictionary<TServiceKey, TRegistration>;
      Singletons: TInstanceStore;

      constructor Create;
      destructor Destroy; override;
    end;

  private
    fLock: TObject;
    fState: TContainerState;
    fSingletonCreateLock: TObject;
    fActiveScopeCount: integer;

    function FindCurrentScope: TScopeFrame;

    procedure EndScope(var aFrame: TScopeFrame);

    function IsCachedObject(const aObject: TObject): boolean;

    function TryResolveScoped(
      const aKey: TServiceKey;
      const aRegistration: TRegistration;
      out aValue: TServiceValue): boolean;

    function BuildObject(const aImplClass: TClass; out aObject: TObject): boolean;

    function TryCreateService(
      const aKey: TServiceKey;
      const aRegistration: TRegistration;
      out aValue: TServiceValue): boolean;

    function TryGetSingleton(
      const aKey: TServiceKey;
      out aValue: TServiceValue): boolean;

    function TryResolveValue(
      const aType: PTypeInfo;
      const aName: string;
      out aValue: TServiceValue): boolean;

    class procedure RaiseResolutionError(
      const aType: PTypeInfo;
      const aName: string;
      const aRegistered: boolean); static;

    class function RequireInterface(const aType: PTypeInfo): TGUID; static;
    class procedure CheckClassLifetime(const aClass: TClass; const aLifetime: TServiceLifetime); static;

    procedure RegisterAlias(const aAliasType, aServiceType: PTypeInfo; const aName, aServiceName: string);

    procedure RegisterService(
      const aKey: TServiceKey;
      const aRegistration: TRegistration;
      const aValue: TServiceValue);

    procedure RegisterTypeMap(
      const aType: PTypeInfo;
      const aImplClass: TClass;
      const aLifetime: TServiceLifetime;
      const aName: string);

    function TryGetRegistration(const aKey: TServiceKey; out aRegistration: TRegistration): boolean;

    function CanInjectParameters(const aParameters: TArray<TRttiParameter>): boolean;

    function FindBestConstructor(const aType: TRttiType): TRttiMethod;

    procedure EnsureAutoRegisteredClass(const aType: PTypeInfo);

    function TryResolveParam(const aParamType: TRttiType; out aValue: TValue; out aOwnedObject: TObject): boolean;

    class function DescribeKey(const aKey: TServiceKey): string; static;

    class function DescribeResolutionPath(const aKey: TServiceKey): string; static;

    procedure CheckResolutionPath(const aKey: TServiceKey; const aLifetime: TServiceLifetime);
    procedure CheckNoActiveResolution(const aOperation: string);

    function TryResolveRegistration(
      const aKey: TServiceKey;
      const aRegistration: TRegistration;
      out aValue: TServiceValue): boolean;

  public
    /// <summary>
    ///   Registers TImpl for TService. TSingleton descendants are shared and other implementations are transient.
    /// </summary>
    /// <param name="aName">The service name, or an empty string for the unnamed registration.</param>
    /// <exception cref="EServiceAlreadyRegistered">The service type and name are already registered.</exception>
    /// <exception cref="EContainerError">TService has no GUID or TImpl does not implement TService.</exception>
    /// <remarks>Use a reference-counted implementation or a TSingleton descendant.</remarks>
    procedure Add<TService: IInterface; TImpl: class>(const aName: string = ''); overload;

    /// <summary>Registers TImpl as the implementation of TService with the requested lifetime.</summary>
    /// <param name="aLifetime">Controls when the container creates a new instance and when it reuses one.</param>
    /// <param name="aName">The service name, or an empty string for the unnamed registration.</param>
    /// <exception cref="EServiceAlreadyRegistered">The service type and name are already registered.</exception>
    /// <exception cref="EContainerError">
    ///   TService has no GUID, TImpl does not implement TService or a TSingleton descendant has a non-singleton
    ///   lifetime.
    /// </exception>
    /// <remarks>Use a reference-counted implementation or a TSingleton descendant.</remarks>
    procedure Add<TService: IInterface; TImpl: class>(
      const aLifetime: TServiceLifetime;
      const aName: string = ''); overload;

    /// <summary>Exposes an existing service through another interface while preserving its lifetime.</summary>
    /// <param name="aName">The alias name, or an empty string for the unnamed alias.</param>
    /// <param name="aServiceName">
    ///   The name of the target registration, or an empty string for the unnamed service.
    /// </param>
    /// <exception cref="EServiceAlreadyRegistered">The service type and name are already registered.</exception>
    /// <exception cref="EServiceNotRegistered">
    ///   The target service is not registered under the specified name.
    /// </exception>
    /// <exception cref="EContainerError">
    ///   An interface lacks a GUID or the registered implementation does not support the alias.
    /// </exception>
    procedure AddAlias<TAlias: IInterface; TService: IInterface>(
      const aName: string = '';
      const aServiceName: string = '');

    /// <summary>Registers an existing object as the single instance returned for its class and name.</summary>
    /// <param name="aInstance">The object to return for every matching request.</param>
    /// <param name="aName">The service name, or an empty string for the unnamed registration.</param>
    /// <param name="aTakeOwnership">
    ///   If True, the container frees the object when cleared or destroyed. Defaults to True.
    /// </param>
    /// <exception cref="EArgumentNilException">The instance is nil.</exception>
    /// <exception cref="EServiceAlreadyRegistered">The service type and name are already registered.</exception>
    /// <exception cref="EContainerError">
    ///   The container already owns this object and ownership was requested again.
    /// </exception>
    procedure AddClass<T: class>(
      aInstance: T;
      const aName: string = '';
      aTakeOwnership: boolean = true);

    /// <summary>Registers a factory that creates class instances as required by the chosen lifetime.</summary>
    /// <param name="aLifetime">Controls when the container creates a new instance and when it reuses one.</param>
    /// <param name="aFactory">Creates a new object and transfers ownership on each call.</param>
    /// <param name="aName">The service name, or an empty string for the unnamed registration.</param>
    /// <exception cref="EArgumentNilException">The factory is nil.</exception>
    /// <exception cref="EServiceAlreadyRegistered">The service type and name are already registered.</exception>
    /// <exception cref="EContainerError">A TSingleton descendant requires the Singleton lifetime.</exception>
    procedure AddClassFactory<T: class>(
      const aLifetime: TServiceLifetime;
      const aFactory: TConstFunc<T>;
      const aName: string = '');

    /// <summary>Registers a concrete class so the container can construct it and supply its dependencies.</summary>
    /// <param name="aLifetime">Controls when the container creates a new instance and when it reuses one.</param>
    /// <param name="aName">The service name, or an empty string for the unnamed registration.</param>
    /// <exception cref="EServiceAlreadyRegistered">The service type and name are already registered.</exception>
    /// <exception cref="EContainerError">A TSingleton descendant requires the Singleton lifetime.</exception>
    procedure AddClassType<T: class>(
      const aLifetime: TServiceLifetime;
      const aName: string = ''); overload;

    /// <summary>Registers TImpl as the class to construct when a caller requests TBase.</summary>
    /// <param name="aLifetime">Controls when the container creates a new instance and when it reuses one.</param>
    /// <param name="aName">The service name, or an empty string for the unnamed registration.</param>
    /// <exception cref="EServiceAlreadyRegistered">The service type and name are already registered.</exception>
    /// <exception cref="EContainerError">
    ///   TImpl is not assignable to TBase or a TSingleton descendant has a non-singleton lifetime.
    /// </exception>
    procedure AddClassType<TBase: class; TImpl: class>(
      const aLifetime: TServiceLifetime;
      const aName: string = ''); overload;

    /// <summary>
    ///   Registers a factory that supplies an interface when the chosen lifetime requires a new instance.
    /// </summary>
    /// <param name="aLifetime">Controls when the container creates a new instance and when it reuses one.</param>
    /// <param name="aFactory">
    ///   Returns a reference-counted interface or one whose lifetime is managed externally.
    /// </param>
    /// <param name="aName">The service name, or an empty string for the unnamed registration.</param>
    /// <exception cref="EArgumentNilException">The factory is nil.</exception>
    /// <exception cref="EServiceAlreadyRegistered">The service type and name are already registered.</exception>
    /// <exception cref="EContainerError">The service interface has no GUID.</exception>
    procedure AddFactory<T: IInterface>(
      const aLifetime: TServiceLifetime;
      const aFactory: TConstFunc<T>;
      const aName: string = '');

    /// <summary>Asks a module to register its services with this container.</summary>
    /// <param name="aModule">The module whose services to register.</param>
    /// <exception cref="EArgumentNilException">The module is nil.</exception>
    procedure AddModule(const aModule: IContainerModule); overload;

    /// <summary>Creates a module of type T and asks it to register its services with this container.</summary>
    procedure AddModule<T: TInterfacedObject, IContainerModule, constructor>; overload;

    /// <summary>Registers each module's services in the order supplied.</summary>
    /// <param name="aModules">The modules to process in registration order.</param>
    /// <exception cref="EArgumentNilException">A module in the array is nil.</exception>
    /// <remarks>If registration fails, earlier registrations remain in the container.</remarks>
    procedure AddModule(const aModules: array of IContainerModule); overload;

    /// <summary>Registers an existing interface as the shared instance for its service type and name.</summary>
    /// <param name="aInstance">The interface reference to retain and return for every matching request.</param>
    /// <param name="aName">The service name, or an empty string for the unnamed registration.</param>
    /// <exception cref="EArgumentNilException">The instance is nil.</exception>
    /// <exception cref="EServiceAlreadyRegistered">The service type and name are already registered.</exception>
    /// <exception cref="EContainerError">The service interface has no GUID.</exception>
    /// <remarks>
    ///   The container retains a reference. The caller remains responsible for a non-reference-counted object.
    /// </remarks>
    procedure AddSingleton<T: IInterface>(const aInstance: T; const aName: string = '');

    /// <summary>Starts a new scope on the current thread with its own set of scoped services.</summary>
    /// <exception cref="EServiceResolutionError">
    ///   This container is resolving a service on the current thread.
    /// </exception>
    /// <remarks>
    ///   Keep the returned interface until the work is complete. Close it on the same thread. Nested scopes do
    ///   not share scoped instances.
    /// </remarks>
    function BeginScope: IContainerScope;

    /// <summary>Removes all registrations and releases the services owned by this container.</summary>
    /// <exception cref="EServiceResolutionError">
    ///   This container is resolving a service on the current thread.
    /// </exception>
    /// <exception cref="EContainerError">A scope is still open on any thread.</exception>
    /// <remarks>Finish all service use and resolution across all threads before clearing the container.</remarks>
    procedure Clear;

    /// <summary>Creates an empty container with its own registrations and service lifetimes.</summary>
    constructor Create;

    /// <summary>Releases the container's registrations and frees the services it owns.</summary>
    /// <remarks>
    ///   Close all scopes and finish using and resolving services on every thread before freeing the container.
    /// </remarks>
    destructor Destroy; override;

    /// <summary>Returns True if the service type and name are registered, without creating the service.</summary>
    /// <param name="aName">The case-insensitive service name, or an empty string for the unnamed registration.</param>
    function IsRegistered<T>(const aName: string = ''): boolean;

    /// <summary>Returns the requested interface, creating the service and its dependencies as needed.</summary>
    /// <param name="aName">The case-insensitive service name, or an empty string for the unnamed registration.</param>
    /// <exception cref="EServiceNotRegistered">No registration matches the service type and name.</exception>
    /// <exception cref="ECircularDependencyError">
    ///   The dependency chain leads back to a service already being resolved.
    /// </exception>
    /// <exception cref="EServiceResolutionError">
    ///   The registered service cannot be supplied or a dependency violates its lifetime rules.
    /// </exception>
    /// <exception cref="EContainerError">The service interface has no GUID.</exception>
    function Resolve<T: IInterface>(const aName: string = ''): T;

    /// <summary>Returns the requested class instance, creating it and its dependencies as needed.</summary>
    /// <param name="aName">The case-insensitive service name, or an empty string for the unnamed registration.</param>
    /// <exception cref="EServiceNotRegistered">No registration matches the service type and name.</exception>
    /// <exception cref="ECircularDependencyError">
    ///   The dependency chain leads back to a service already being resolved.
    /// </exception>
    /// <exception cref="EServiceResolutionError">
    ///   The registered service cannot be supplied or a dependency violates its lifetime rules.
    /// </exception>
    /// <remarks>Free transient objects when finished. Do not free singleton or scoped objects.</remarks>
    function ResolveClass<T: class>(const aName: string = ''): T;

    /// <summary>
    ///   Returns True and supplies the requested interface if resolution succeeds, or False if unavailable.
    /// </summary>
    /// <param name="aService">Receives the requested interface on success or nil on failure.</param>
    /// <param name="aName">The case-insensitive service name, or an empty string for the unnamed registration.</param>
    /// <exception cref="ECircularDependencyError">
    ///   The dependency chain leads back to a service already being resolved.
    /// </exception>
    /// <exception cref="EServiceResolutionError">
    ///   A lifetime rule is violated or service construction is ambiguous.
    /// </exception>
    /// <exception cref="EContainerError">The service interface has no GUID.</exception>
    /// <remarks>Exceptions raised during resolution propagate to the caller.</remarks>
    function TryResolve<T: IInterface>(
      out aService: T;
      const aName: string = ''): boolean;

    /// <summary>
    ///   Returns True and supplies the requested object if resolution succeeds, or False if unavailable.
    /// </summary>
    /// <param name="aInstance">Receives the requested object on success or nil on failure.</param>
    /// <param name="aName">The case-insensitive service name, or an empty string for the unnamed registration.</param>
    /// <exception cref="ECircularDependencyError">
    ///   The dependency chain leads back to a service already being resolved.
    /// </exception>
    /// <exception cref="EServiceResolutionError">
    ///   A lifetime rule is violated or service construction is ambiguous.
    /// </exception>
    /// <remarks>
    ///   Free transient objects when finished. Do not free singleton or scoped objects. Exceptions raised during
    ///   resolution propagate to the caller.
    /// </remarks>
    function TryResolveClass<T: class>(
      out aInstance: T;
      const aName: string = ''): boolean;
  end;

  /// <summary>Returns the shared default container for the application.</summary>
  /// <remarks>The application manages this container. Do not free it.</remarks>
  function Container: TContainer;

implementation

var
  fDefaultContainer: TContainer;

threadvar
  fResolutionHead: NativeUInt;
  fScopeHead: NativeUInt;

{ TContainer.TServiceKey }

{----------------------------------------------------------------------------------------------------------------------}
class function TContainer.TServiceKey.Create(const aType: PTypeInfo; const aName: string): TServiceKey;
begin
  Result.ServiceType := aType;
  Result.Name := aName.ToUpperInvariant;
end;

{ TContainer.TKeyComparer }

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.TKeyComparer.Equals(const aLeft, aRight: TServiceKey): boolean;
begin
  Result := (aLeft.ServiceType = aRight.ServiceType) and (aLeft.Name = aRight.Name);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.TKeyComparer.GetHashCode(const aValue: TServiceKey): integer;
begin
  Result := TEqualityComparer<Pointer>.Default.GetHashCode(Pointer(aValue.ServiceType)) xor aValue.Name.GetHashCode;
end;

{ TContainer.TInstanceStore }

{----------------------------------------------------------------------------------------------------------------------}
constructor TContainer.TInstanceStore.Create(const aComparer: IEqualityComparer<TServiceKey>);
begin
  inherited Create;

  fIndices := TDictionary<TServiceKey, NativeInt>.Create(aComparer);
  fValues := TList<TServiceValue>.Create;
end;

{----------------------------------------------------------------------------------------------------------------------}
destructor TContainer.TInstanceStore.Destroy;
begin
  try
    // Insertion order is also construction order. Dispose in reverse order.
    if Assigned(fIndices) then
      fIndices.Clear;

    if not Assigned(fValues) then exit;

    for var i := Pred(fValues.Count) downto 0 do
    begin
      var value  := fValues[i];
      fValues[i] := Default(TServiceValue);

      try
        // Non-reference-counted interfaces must be released before their owner.
        value.Intf := nil;

        if value.OwnsObject then
          value.Obj.Free;
      except
        on e: Exception do
          try
            Error.Notify(Format('Error disposing container service: %s: %s', [e.ClassName, e.Message]));
          except
            // Continue releasing the remaining services.
          end;
      end;
    end;
  finally
    fValues.Free;
    fIndices.Free;
    inherited;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.TInstanceStore.Add(const aKey: TServiceKey; const aValue: TServiceValue);
const
  OWN_ERR = 'The container already owns this object instance';

begin
  if aValue.OwnsObject and Assigned(aValue.Obj) then
    for var existing in fValues do
      if existing.OwnsObject and (existing.Obj = aValue.Obj) then
        raise EContainerError.Create(OWN_ERR);

  var index := fValues.Add(aValue);

  try
    fIndices.Add(aKey, index);
  except
    // Ownership has not transferred if the insertion fails.
    fValues.Delete(index);
    raise;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.TInstanceStore.TryGet(const aKey: TServiceKey; out aValue: TServiceValue): boolean;
begin
  aValue := Default(TServiceValue);

  var index: NativeInt;

  Result := fIndices.TryGetValue(aKey, index);

  if Result then
    aValue := fValues[index];
end;

{ TContainer.ScopeFrame }

{----------------------------------------------------------------------------------------------------------------------}
constructor TContainer.TScopeFrame.Create(const aOwner: TContainer);
begin
  inherited Create;

  Owner := aOwner;

  Instances := TInstanceStore.Create(TKeyComparer.Create);
end;

{----------------------------------------------------------------------------------------------------------------------}
destructor TContainer.TScopeFrame.Destroy;
begin
  try
    Instances.Free;
  finally
    inherited;
  end;
end;

{ TContainer.TScopeGuard }

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.TScopeGuard.Close;
begin
  if Assigned(fFrame) then
    fFrame.Owner.EndScope(fFrame);
end;

{----------------------------------------------------------------------------------------------------------------------}
destructor TContainer.TScopeGuard.Destroy;
begin
  try
    Close;
  except
    on e: Exception do
      try
        Error.Notify(Format('Error closing container scope: %s', [e.Message]));
      except
        // Do not propagate an exception during interface finalization.
      end;
  end;

  inherited;
end;

{ TContainer.TContainerState }

{----------------------------------------------------------------------------------------------------------------------}
constructor TContainer.TContainerState.Create;
begin
  inherited Create;

  var comparer: IEqualityComparer<TServiceKey> := TKeyComparer.Create;

  Registrations := TDictionary<TServiceKey, TRegistration>.Create(comparer);
  Singletons := TInstanceStore.Create(comparer);
end;

{----------------------------------------------------------------------------------------------------------------------}
destructor TContainer.TContainerState.Destroy;
begin
  try
    Registrations.Free;
  finally
    try
      Singletons.Free;
    finally
      inherited;
    end;
  end;
end;

{ TContainer }

{----------------------------------------------------------------------------------------------------------------------}
constructor TContainer.Create;
begin
  inherited Create;

  fLock := TObject.Create;
  fSingletonCreateLock := TObject.Create;
  fState := TContainerState.Create;
end;

{----------------------------------------------------------------------------------------------------------------------}
destructor TContainer.Destroy;
begin
  try
    fState.Free;
  finally
    fSingletonCreateLock.Free;
    fLock.Free;
    inherited;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.TInstanceStore.ContainsObject(const aObject: TObject): boolean;
begin
  Result := false;

  if not Assigned(aObject) then exit;

  for var value in fValues do
    if value.Obj = aObject then exit(true);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.BuildObject(const aImplClass: TClass; out aObject: TObject): boolean;
begin
  aObject := nil;

  if not Assigned(aImplClass) then exit(false);

  var context := TRttiContext.Create;
  try
    var rttiType := context.GetType(aImplClass);

    if not Assigned(rttiType) then exit(false);

    var constructorMethod := FindBestConstructor(rttiType);

    if not Assigned(constructorMethod) then exit(false);

    var parameters := constructorMethod.GetParameters;

    var arguments: TArray<TValue>;
    var ownedObjects: TArray<TObject>;

    SetLength(arguments, Length(parameters));
    SetLength(ownedObjects, Length(parameters));

    var transferred := false;

    try
      for var i := 0 to High(parameters) do
        if not TryResolveParam(
          parameters[i].ParamType,
          arguments[i],
          ownedObjects[i]) then
          exit(false);

      // Ownership of transient class arguments passes to the receiver.
      transferred := true;

      aObject := constructorMethod.Invoke(aImplClass, arguments).AsObject;

      Result := Assigned(aObject);
    finally
      if not transferred then
        for var i := High(ownedObjects) downto 0 do
        begin
          try
            arguments[i] := TValue.Empty;
            ownedObjects[i].Free;
          except
            on e: Exception do
              try
                Error.Notify(Format(
                  'Error disposing constructor argument: %s', [e.Message]));
              except
                // Continue releasing the remaining arguments.
              end;
          end;
        end;
    end;
  finally
    context.Free;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.TryCreateService(
  const aKey: TServiceKey;
  const aRegistration: TRegistration;
  out aValue: TServiceValue): boolean;
begin
  aValue := Default(TServiceValue);

  var obj: TObject := nil;

  case aRegistration.Kind of
    rkFactory:
      begin
        if aKey.ServiceType.Kind = tkInterface then
        begin
          aValue.Intf := aRegistration.FactoryIntf();

          exit(Assigned(aValue.Intf));
        end;

        obj := aRegistration.FactoryObj();
      end;

    rkTypeMap:
      if not BuildObject(aRegistration.ImplClass, obj) then  exit(false);
  else
    exit(false);
  end;

  if not Assigned(obj) then exit(false);

  if IsCachedObject(obj) then
    raise EServiceResolutionError.Create('Service construction returned an existing cached object');

  try
    CheckClassLifetime(obj.ClassType, aRegistration.Lifetime);

    case aKey.ServiceType.Kind of
      tkInterface:
        begin
          var guid := RequireInterface(aKey.ServiceType);

          if not Supports(obj, guid, aValue.Intf) then exit(false);

          if obj.InheritsFrom(TSingleton) then
          begin
            aValue.Obj := obj;
            aValue.OwnsObject := true;
          end;
        end;

      tkClass:
        begin
          if not obj.InheritsFrom(GetTypeData(aKey.ServiceType)^.ClassType) then
            exit(false);

          aValue.Obj := obj;
          aValue.OwnsObject := true;
        end;
    else
      exit(false);
    end;

    // Ownership now belongs to the service value or its interface reference.
    obj := nil;

    Result := true;
  finally
    obj.Free;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.TryGetSingleton(const aKey: TServiceKey; out aValue: TServiceValue): boolean;
begin
  TMonitor.Enter(fLock);
  try
    Result := fState.Singletons.TryGet(aKey, aValue);

    if Result then
      aValue.OwnsObject := false;
  finally
    TMonitor.Exit(fLock);
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.TryResolveValue(const aType: PTypeInfo; const aName: string; out aValue: TServiceValue): boolean;
begin
  aValue := Default(TServiceValue);

  var key := TServiceKey.Create(aType, aName);
  var registration: TRegistration;

  if not TryGetRegistration(key, registration) then
    exit(false);

  CheckResolutionPath(key, registration.Lifetime);

  var frame: TResolutionFrame;

  frame.Previous := PResolutionFrame(fResolutionHead);
  frame.Owner := Self;
  frame.Key := key;
  frame.Lifetime := registration.Lifetime;

  fResolutionHead := NativeUInt(@frame);

  try
    Result := TryResolveRegistration(key, registration, aValue);
  finally
    fResolutionHead := NativeUInt(frame.Previous);
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.TryResolveRegistration(
  const aKey: TServiceKey;
  const aRegistration: TRegistration;
  out aValue: TServiceValue): boolean;
begin
  aValue := Default(TServiceValue);

  if aRegistration.Kind = rkAlias then
  begin
    var target := aRegistration.AliasKey;

    if not TryResolveValue(target.ServiceType, target.Name, aValue) then exit(false);

    var service: IInterface;
    var guid := RequireInterface(aKey.ServiceType);

    if not Supports(aValue.Intf, guid, service) then
    begin
      aValue := Default(TServiceValue);
      exit(false);
    end;

    aValue.Intf := service;

    exit(true);
  end;

  case aRegistration.Lifetime of
    Transient:
      exit(TryCreateService(aKey, aRegistration, aValue));

    Scoped:
      exit(TryResolveScoped(aKey, aRegistration, aValue));
  end;

  if TryGetSingleton(aKey, aValue) then exit(true);

  TMonitor.Enter(fSingletonCreateLock);
  try
    if TryGetSingleton(aKey, aValue) then exit(true);

    if not TryCreateService(aKey, aRegistration, aValue) then exit(false);

    try
      TMonitor.Enter(fLock);
      try
        if aValue.OwnsObject and fState.Singletons.ContainsObject(aValue.Obj) then
        begin
          aValue.OwnsObject := false;

          raise EServiceResolutionError.Create('The service object is already cached');
        end;

        fState.Singletons.Add(aKey, aValue);

        aValue.OwnsObject := false;
      finally
        TMonitor.Exit(fLock);
      end;
    except
      aValue.Intf := nil;

      if aValue.OwnsObject then
        aValue.Obj.Free;

      aValue := Default(TServiceValue);
      raise;
    end;

    Result := true;
  finally
    TMonitor.Exit(fSingletonCreateLock);
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
class procedure TContainer.RaiseResolutionError(
  const aType: PTypeInfo;
  const aName: string;
  const aRegistered: boolean);
const
  REG_ERR = 'Service not registered: "%s" (name="%s")';
  RES_ERR = 'Unable to resolve service "%s" (name="%s")';
begin
  if not aRegistered then
    raise EServiceNotRegistered.CreateFmt(REG_ERR, [TReflection.NameOf(aType), aName]);

  raise EServiceResolutionError.CreateFmt(RES_ERR, [TReflection.NameOf(aType), aName]);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.TryResolve<T>(out aService: T; const aName: string): boolean;
begin
  aService := Default(T);

  var guid := RequireInterface(TypeInfo(T));
  var value: TServiceValue;

  if not TryResolveValue(TypeInfo(T), aName, value) then
    exit(false);

  Result := Supports(value.Intf, guid, aService);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.Resolve<T>(const aName: string): T;
begin
  if TryResolve<T>(Result, aName) then exit;

  RaiseResolutionError(TypeInfo(T), aName, IsRegistered<T>(aName));
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.TryResolveClass<T>(out aInstance: T; const aName: string): boolean;
begin
  aInstance := nil;

  var value: TServiceValue;

  if not TryResolveValue(TypeInfo(T), aName, value) then
    exit(false);

  aInstance := T(value.Obj);

  Result := Assigned(aInstance);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.ResolveClass<T>(const aName: string): T;
begin
  if TryResolveClass<T>(Result, aName) then exit;

  RaiseResolutionError(TypeInfo(T), aName, IsRegistered<T>(aName));
end;

{----------------------------------------------------------------------------------------------------------------------}
class function TContainer.RequireInterface(const aType: PTypeInfo): TGUID;
const
  INT_ERR  = 'Service type must be an interface';
  GUID_ERR = 'Service interface "%s" must have a GUID';
begin
  if (aType = nil) or (aType.Kind <> tkInterface) then
    raise EContainerError.Create(INT_ERR);

  if not TReflection.InterfaceGuidOf(aType).TryGetValue(Result) then
    raise EContainerError.CreateFmt(GUID_ERR, [TReflection.NameOf(aType)]);
end;

{----------------------------------------------------------------------------------------------------------------------}
class procedure TContainer.CheckClassLifetime(const aClass: TClass; const aLifetime: TServiceLifetime);
const
  SIG_ERR = 'Class "%s" requires a singleton lifetime';
begin
  if not Assigned(aClass) then
    raise EArgumentNilException.Create('aClass');

  if aClass.InheritsFrom(TSingleton) and (aLifetime <> Singleton) then
    raise EContainerError.CreateFmt(SIG_ERR, [aClass.ClassName]);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.RegisterService(
  const aKey: TServiceKey;
  const aRegistration: TRegistration;
  const aValue: TServiceValue);
const
  REG_ERR = 'Service already registered: "%s" (name="%s")';
begin
  TMonitor.Enter(fLock);
  try
    if not fState.Registrations.TryAdd(aKey, aRegistration) then
      raise EServiceAlreadyRegistered.CreateFmt(REG_ERR, [TReflection.NameOf(aKey.ServiceType), aKey.Name]);

    try
      if aRegistration.Kind = rkInstance then
        fState.Singletons.Add(aKey, aValue);
    except
      fState.Registrations.Remove(aKey);
      raise;
    end;
  finally
    TMonitor.Exit(fLock);
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.RegisterTypeMap(
  const aType: PTypeInfo;
  const aImplClass: TClass;
  const aLifetime: TServiceLifetime;
  const aName: string);
const
  IMP_ERR = 'Class "%s" does not implement "%s"';
  CLS_ERR  = 'Class "%s" is not assignable to "%s"';
begin
  CheckClassLifetime(aImplClass, aLifetime);

  if aType = nil then
    raise EArgumentNilException.Create('aType');

  case aType.Kind of
    tkInterface:
      begin
        var guid := RequireInterface(aType);

        if not System.SysUtils.Supports(aImplClass, guid) then
          raise EContainerError.CreateFmt(IMP_ERR, [aImplClass.ClassName, TReflection.NameOf(aType)]);
      end;
    tkClass:
      if not aImplClass.InheritsFrom(GetTypeData(aType)^.ClassType) then
        raise EContainerError.CreateFmt(CLS_ERR, [aImplClass.ClassName, TReflection.NameOf(aType)]);
  else
    raise EContainerError.Create('Unsupported service type');
  end;

  var registration := Default(TRegistration);

  registration.Kind := rkTypeMap;
  registration.Lifetime := aLifetime;
  registration.ImplClass := aImplClass;

  RegisterService(TServiceKey.Create(aType, aName), registration, Default(TServiceValue));
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.RegisterAlias(const aAliasType, aServiceType: PTypeInfo; const aName, aServiceName: string);
const
  TAR_ERR = 'Alias target is not registered: %s';
  IMP_ERR = 'Class "%s" does not implement alias interface "%s"';
begin
  var guid := RequireInterface(aAliasType);

  RequireInterface(aServiceType);

  var serviceKey := TServiceKey.Create(aServiceType, aServiceName);
  var target: TRegistration;

  if not TryGetRegistration(serviceKey, target) then
    raise EServiceNotRegistered.CreateFmt(TAR_ERR, [DescribeKey(serviceKey)]);

  if Assigned(target.ImplClass) then
    if not Supports(target.ImplClass, guid) then
      raise EContainerError.CreateFmt(IMP_ERR, [target.ImplClass.ClassName, TReflection.NameOf(aAliasType)]);

  var registration := Default(TRegistration);

  registration.Kind := rkAlias;
  registration.Lifetime := target.Lifetime;
  registration.ImplClass := target.ImplClass;
  registration.AliasKey := serviceKey;

  RegisterService(TServiceKey.Create(aAliasType, aName), registration, Default(TServiceValue));
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.AddAlias<TAlias, TService>(
  const aName, aServiceName: string);
begin
  RegisterAlias(TypeInfo(TAlias), TypeInfo(TService), aName, aServiceName);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.AddSingleton<T>(const aInstance: T; const aName: string);
begin
  RequireInterface(TypeInfo(T));

  if not Assigned(aInstance) then
    raise EArgumentNilException.Create('aInstance');

  var registration := Default(TRegistration);

  registration.Kind := rkInstance;
  registration.Lifetime := Singleton;

  var value := Default(TServiceValue);

  value.Intf := aInstance;

  RegisterService(TServiceKey.Create(TypeInfo(T), aName), registration, value);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.AddFactory<T>(
  const aLifetime: TServiceLifetime;
  const aFactory: TConstFunc<T>;
  const aName: string);
begin
  RequireInterface(TypeInfo(T));

  if not Assigned(aFactory) then
    raise EArgumentNilException.Create('aFactory');

  var registration := Default(TRegistration);

  registration.Kind := rkFactory;
  registration.Lifetime := aLifetime;

  registration.FactoryIntf :=
    function: IInterface
    begin
      var service := aFactory();
      Result := service;
    end;

  RegisterService(TServiceKey.Create(TypeInfo(T), aName), registration, Default(TServiceValue));
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.Add<TService, TImpl>(const aName: string);
begin
  var lifetime := Transient;

  if TImpl.InheritsFrom(TSingleton) then
    lifetime := Singleton;

  Add<TService, TImpl>(lifetime, aName);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.Add<TService, TImpl>(const aLifetime: TServiceLifetime; const aName: string);
begin
  RequireInterface(TypeInfo(TService));

  RegisterTypeMap(TypeInfo(TService), TImpl, aLifetime, aName);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.AddClass<T>(aInstance: T; const aName: string; aTakeOwnership: boolean);
begin
  if not Assigned(aInstance) then
    raise EArgumentNilException.Create('aInstance');

  var registration := Default(TRegistration);

  registration.Kind := rkInstance;
  registration.Lifetime := Singleton;
  registration.ImplClass := aInstance.ClassType;

  var value := Default(TServiceValue);

  value.Obj := aInstance;
  value.OwnsObject := aTakeOwnership;

  RegisterService(TServiceKey.Create(TypeInfo(T), aName), registration, value);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.AddClassFactory<T>(const aLifetime: TServiceLifetime;
  const aFactory: TConstFunc<T>; const aName: string);
begin
  if not Assigned(aFactory) then
    raise EArgumentNilException.Create('aFactory');

  CheckClassLifetime(T, aLifetime);

  var registration := Default(TRegistration);

  registration.Kind := rkFactory;
  registration.Lifetime := aLifetime;

  registration.FactoryObj :=
    function: TObject
    begin
      Result := aFactory();
    end;

  RegisterService(TServiceKey.Create(TypeInfo(T), aName), registration, Default(TServiceValue));
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.AddClassType<T>(const aLifetime: TServiceLifetime; const aName: string);
begin
  RegisterTypeMap(TypeInfo(T), T, aLifetime, aName);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.AddClassType<TBase, TImpl>(const aLifetime: TServiceLifetime; const aName: string);
begin
  RegisterTypeMap(TypeInfo(TBase), TImpl, aLifetime, aName);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.IsRegistered<T>(const aName: string): boolean;
begin
  var key := TServiceKey.Create(TypeInfo(T), aName);

  TMonitor.Enter(fLock);
  try
    Result := fState.Registrations.ContainsKey(key);
  finally
    TMonitor.Exit(fLock);
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.Clear;
const
  ACT_ERR = 'Cannot clear the container while scopes are active';
begin
  CheckNoActiveResolution('clear the container');

  var replacement := TContainerState.Create;
  var previous: TContainerState;

  try
    TMonitor.Enter(fLock);
    try
      if fActiveScopeCount <> 0 then
        raise EContainerError.Create(ACT_ERR);

      previous    := fState;
      fState      := replacement;
      replacement := nil;
    finally
      TMonitor.Exit(fLock);
    end;
  finally
    replacement.Free;
  end;

  // No service destructor or factory closure is released under the container lock.
  previous.Free;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.TryGetRegistration(const aKey: TServiceKey; out aRegistration: TRegistration): boolean;
begin
  TMonitor.Enter(fLock);
  try
    Result := fState.Registrations.TryGetValue(aKey, aRegistration);
  finally
    TMonitor.Exit(fLock);
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.CanInjectParameters(const aParameters: TArray<TRttiParameter>): boolean;
begin
  Result := false;

  for var param in aParameters do
  begin
    if not Assigned(param.ParamType) then exit;

    if param.Flags * [pfVar, pfOut, pfArray] <> [] then exit;

    var info := param.ParamType.Handle;

    if not Assigned(info) then exit;

    var key := TServiceKey.Create(info, '');
    var registration: TRegistration;

    case info.Kind of
      tkInterface:
        if not TryGetRegistration(key, registration) then exit;

      tkClass:
        begin
          if not TryGetRegistration(key, registration) then
          begin
            var implClass := GetTypeData(info)^.ClassType;

            if not Assigned(implClass) then exit;
            if not implClass.InheritsFrom(TSingleton) then exit;
          end;
        end;
    else
      exit;
    end;
  end;

  Result := true;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.FindBestConstructor(const aType: TRttiType): TRttiMethod;
const
  AMG_ERR = 'Ambiguous injectable constructors for "%s"';
begin
  Result := nil;

  var current := aType;

  while Assigned(current) do
  begin
    var found             := false;
    var ambiguous         := false;
    var bestCount         := -1;
    var best: TRttiMethod := nil;

    for var method in current.GetDeclaredMethods do
    begin
      if not method.IsConstructor then continue;
      if not SameText(method.Name, 'Create') then continue;

      found := true;

      if not (method.Visibility in [mvPublic, mvPublished]) then continue;

      var parameters := method.GetParameters;

      if not CanInjectParameters(parameters) then continue;

      var count := Length(parameters);

      if count > bestCount then
      begin
        best      := method;
        bestCount := count;
        ambiguous := false;
      end
      else if count = bestCount then
        ambiguous := true;
    end;

    if found then
    begin
      if ambiguous then
        raise EServiceResolutionError.CreateFmt(AMG_ERR, [aType.Name]);

      exit(best);
    end;

    current := current.BaseType;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.EnsureAutoRegisteredClass(const aType: PTypeInfo);
begin
  if (aType = nil) or (aType.Kind <> tkClass) then exit;

  var implClass := GetTypeData(aType)^.ClassType;

  if not Assigned(implClass) then exit;
  if not implClass.InheritsFrom(TSingleton) then exit;

  var registration := Default(TRegistration);

  registration.Kind := rkTypeMap;
  registration.Lifetime := Singleton;
  registration.ImplClass := implClass;

  var key := TServiceKey.Create(aType, '');

  TMonitor.Enter(fLock);
  try
    fState.Registrations.TryAdd(key, registration);
  finally
    TMonitor.Exit(fLock);
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.TryResolveParam(
  const aParamType: TRttiType;
  out aValue: TValue;
  out aOwnedObject: TObject): boolean;
begin
  aValue := TValue.Empty;
  aOwnedObject := nil;

  if not Assigned(aParamType) then exit(false);

  var info := aParamType.Handle;

  if not Assigned(info) then exit(false);

  if info.Kind = tkClass then
  begin
    var registration: TRegistration;
    var key := TServiceKey.Create(info, '');

    if not TryGetRegistration(key, registration) then
    begin
      EnsureAutoRegisteredClass(info);

      if not TryGetRegistration(key, registration) then
        exit(false);
    end;
  end;

  var value: TServiceValue;

  if not TryResolveValue(info, '', value) then exit(false);

  case info.Kind of
    tkInterface:
      begin
        var intf: IInterface;
        var guid := RequireInterface(info);

        if not Supports(value.Intf, guid, intf) then exit(false);

        TValue.Make(@intf, info, aValue);
      end;

    tkClass:
      begin
        if value.OwnsObject then
          aOwnedObject := value.Obj;

        TValue.Make(@value.Obj, info, aValue);
      end;
  else
    exit(false);
  end;

  Result := true;
end;

{----------------------------------------------------------------------------------------------------------------------}
class function TContainer.DescribeKey(const aKey: TServiceKey): string;
begin
  Result := TReflection.NameOf(aKey.ServiceType);

  if aKey.Name <> '' then
    Result := Result + '["' + aKey.Name + '"]';
end;

{----------------------------------------------------------------------------------------------------------------------}
class function TContainer.DescribeResolutionPath(const aKey: TServiceKey): string;
begin
  Result := DescribeKey(aKey);

  var current := PResolutionFrame(fResolutionHead);

  while Assigned(current) do
  begin
    Result := DescribeKey(current^.Key) + ' -> ' + Result;

    current := current^.Previous;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.CheckResolutionPath(const aKey: TServiceKey; const aLifetime: TServiceLifetime);
const
  SINGLE_ERR = 'A singleton cannot capture a scoped dependency: %s';
begin
  var current := PResolutionFrame(fResolutionHead);

  while Assigned(current) do
  begin
    if (current^.Owner = Self) and (current^.Key.ServiceType = aKey.ServiceType) and (current^.Key.Name = aKey.Name) then
      raise ECircularDependencyError.CreateFmt('Circular dependency: %s', [DescribeResolutionPath(aKey)]);

    if (aLifetime = Scoped) and (current^.Lifetime = Singleton) then
      raise EServiceResolutionError.CreateFmt(SINGLE_ERR, [DescribeResolutionPath(aKey)]);

    current := current^.Previous;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.CheckNoActiveResolution(const aOperation: string);
const
  SCP_ERR = 'Cannot change the active scope during service resolution';
begin
  var current := PResolutionFrame(fResolutionHead);

  while Assigned(current) do
  begin
    if current^.Owner = Self then
      raise EServiceResolutionError.CreateFmt(SCP_ERR, [aOperation]);

    current := current^.Previous;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.BeginScope: IContainerScope;
begin
  CheckNoActiveResolution('change the active scope');

  var guard := TScopeGuard.Create;
  var token: IContainerScope := guard;

  var frame := TScopeFrame.Create(Self);

  try
    TMonitor.Enter(fLock);
    try
      frame.Previous := TScopeFrame(Pointer(fScopeHead));

      Inc(fActiveScopeCount);

      fScopeHead := NativeUInt(Pointer(frame));

      guard.fFrame := frame;
      frame := nil;
    finally
      TMonitor.Exit(fLock);
    end;

    Result := token;
  finally
    frame.Free;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.EndScope(var aFrame: TScopeFrame);
const
  CLS_ERR = 'A container scope must be closed on its originating thread';
begin
  if not Assigned(aFrame) then exit;

  CheckNoActiveResolution('change the active scope');

  var previous: TScopeFrame := nil;
  var current := TScopeFrame(Pointer(fScopeHead));

  while Assigned(current) do
  begin
    if current = aFrame then break;

    previous := current;
    current := current.Previous;
  end;

  if not Assigned(current) then
    raise EContainerError.Create(CLS_ERR);

  if Assigned(previous) then
    previous.Previous := current.Previous
  else
    fScopeHead := NativeUInt(Pointer(current.Previous));

  aFrame := nil;

  try
    current.Free;
  finally
    TMonitor.Enter(fLock);
    try
      Dec(fActiveScopeCount);
    finally
      TMonitor.Exit(fLock);
    end;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.FindCurrentScope: TScopeFrame;
begin
  var current := TScopeFrame(Pointer(fScopeHead));

  while Assigned(current) do
  begin
    if current.Owner = Self then exit(current);

    current := current.Previous;
  end;

  Result := nil;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.TryResolveScoped(
  const aKey: TServiceKey;
  const aRegistration: TRegistration;
  out aValue: TServiceValue): boolean;
begin
  aValue := Default(TServiceValue);

  var scope := FindCurrentScope;

  if not Assigned(scope) then
  begin
    if aKey.ServiceType.Kind = tkInterface then
      exit(TryCreateService(aKey, aRegistration, aValue));

    raise EServiceResolutionError.Create('Scoped class resolution requires an active scope');
  end;

  if scope.Instances.TryGet(aKey, aValue) then
  begin
    aValue.OwnsObject := false;
    exit(true);
  end;

  if not TryCreateService(aKey, aRegistration, aValue) then
    exit(false);

  try
    if aValue.OwnsObject and
       scope.Instances.ContainsObject(aValue.Obj) then
    begin
      aValue.OwnsObject := false;

      raise EServiceResolutionError.Create(
        'The service object is already cached');
    end;

    scope.Instances.Add(aKey, aValue);

    aValue.OwnsObject := false;
  except
    aValue.Intf := nil;

    if aValue.OwnsObject then
      aValue.Obj.Free;

    aValue := Default(TServiceValue);
    raise;
  end;

  Result := true;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TContainer.IsCachedObject(const aObject: TObject): boolean;
begin
  TMonitor.Enter(fLock);
  try
    if fState.Singletons.ContainsObject(aObject) then exit(true);
  finally
    TMonitor.Exit(fLock);
  end;

  var current := TScopeFrame(Pointer(fScopeHead));

  while Assigned(current) do
  begin
    if current.Instances.ContainsObject(aObject) then exit(true);

    current := current.Previous;
  end;

  Result := false;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.AddModule(const aModule: IContainerModule);
begin
  if not Assigned(aModule) then
    raise EArgumentNilException.Create('aModule');

  aModule.RegisterServices(Self);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.AddModule<T>;
begin
  var module: IContainerModule := T.Create;

  AddModule(module);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TContainer.AddModule(const aModules: array of IContainerModule);
begin
  for var module in aModules do
    AddModule(module);
end;

{----------------------------------------------------------------------------------------------------------------------}
function Container: TContainer;
begin
  Result := fDefaultContainer;
end;

initialization
  fDefaultContainer := TContainer.Create;

finalization
  FreeAndNil(fDefaultContainer);

end.

