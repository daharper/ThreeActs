unit Aptus.Data;

interface

uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Rtti,
  System.TypInfo,
  System.Variants,
  Data.DB,
  FireDAC.Comp.Client,
  FireDAC.Stan.Param,
  FireDAC.DApt,
  Aptus.Core,
  Aptus.Collections.Core,
  Aptus.Reflection,
  Aptus.Dynamic;

type
  /// <summary>Base exception for database access errors.</summary>
  EDataAccessError = class(Exception);

  /// <summary>Signals a failure to open or initialise a session for the selected provider.</summary>
  EDataSessionError = class(EDataAccessError);

  /// <summary>Signals a missing data scope or an invalid change to the current scope.</summary>
  EDataScopeError = class(EDataAccessError);

  /// <summary>Signals a conflicting transaction or a transaction that must roll back.</summary>
  EDataTransactionError = class(EDataAccessError);

  /// <summary>Signals a migration registration error or an incompatible database schema version.</summary>
  EDataMigrationError = class(EDataAccessError);

  /// <summary>Identifies the migration class to instantiate for a registered schema change.</summary>
  TMigrationClass = class of TMigration;

  /// <summary>Identifies a database configuration and the provider that can open it.</summary>
  IDataContext = interface(IInterface)
    ['{A90E84BD-B305-4AD6-B422-674F617B40F5}']

    /// <summary>Returns the name of the database configuration.</summary>
    function Name: string;

    /// <summary>Returns the identifier used to match a context to its database provider.</summary>
    function ProviderId: string;
  end;

  /// <summary>Keeps a database context active on the thread that opened it.</summary>
  /// <remarks>Close the scope or release its last reference on the thread that opened it.</remarks>
  IDataScope = interface(IInterface)
    ['{935C4EA7-47FF-4CF8-A876-5664C7C16721}']

    /// <summary>Ends the scope and releases its session reference. Closing an ended scope has no effect.</summary>
    /// <exception cref="EDataScopeError">
    ///   The scope belongs to another thread or a session is opening or a managed transaction is active.
    /// </exception>
    procedure Close;
  end;

  /// <summary>Supplies database-specific SQL syntax and retrieves generated identities.</summary>
  IDataDialect = interface(IInterface)
    ['{5F826A97-2B34-46A9-AF31-0837027C8CE1}']

    /// <summary>Quotes one table or column name using the database provider's rules.</summary>
    /// <param name="aName">A single unquoted database identifier.</param>
    function QuoteIdentifier(const aName: string): string;

    /// <summary>Builds an insert statement that allows the generated identity to be retrieved.</summary>
    /// <param name="aQuotedTable">The quoted name of the destination table.</param>
    /// <param name="aQuotedColumns">The comma-separated list of quoted column names.</param>
    /// <param name="aParameters">The parameter placeholders in the same order as the columns.</param>
    /// <param name="aQuotedIdentity">The quoted name of the generated identity column.</param>
    function InsertSQL(
      const aQuotedTable: string;
      const aQuotedColumns: string;
      const aParameters: string;
      const aQuotedIdentity: string): string;

    /// <summary>Executes a prepared insert and returns the generated identity.</summary>
    /// <param name="aQuery">The insert query with its parameter values already assigned.</param>
    function ExecuteInsert(const aQuery: TFDQuery): Int64;
  end;

  /// <summary>Provides a live database connection, queries and transaction control.</summary>
  IDataSession = interface(IInterface)
    ['{CDD61FE9-1877-4085-8F59-21EE17F827CF}']

    /// <summary>Commits the changes made in the current transaction.</summary>
    procedure Commit;

    /// <summary>Returns the open connection used by this session.</summary>
    /// <remarks>The session owns the connection. Do not free it.</remarks>
    function Connection: TFDConnection;

    /// <summary>Returns the database context used to open this session.</summary>
    function Context: IDataContext;

    /// <summary>Returns True while a transaction is active on the session connection.</summary>
    function InTransaction: boolean;

    /// <summary>Creates a query connected to this session.</summary>
    /// <remarks>The caller must free the query and keep the session alive while using it.</remarks>
    function NewQuery: TFDQuery;

    /// <summary>Discards the changes made in the current transaction.</summary>
    procedure Rollback;

    /// <summary>Starts a transaction on the session connection.</summary>
    procedure StartTransaction;
  end;

  /// <summary>Opens connections and sessions for a supported database configuration.</summary>
  IDataProvider = interface(IInterface)
    ['{829F4DD3-BC19-457F-A211-96866F32AB20}']

    /// <summary>Configures and opens an existing connection for the supplied context.</summary>
    /// <param name="aContext">The database configuration to use.</param>
    /// <param name="aConnection">The connection to open. The caller retains ownership.</param>
    procedure ConfigureConnection(const aContext: IDataContext; const aConnection: TFDConnection);

    /// <summary>Opens a database session for the supplied context.</summary>
    /// <param name="aContext">The database configuration to use.</param>
    function OpenSession(const aContext: IDataContext): IDataSession;

    /// <summary>Returns the identifier used to match a context to its database provider.</summary>
    function ProviderId: string;
  end;

  /// <summary>Manages the current thread's database context, session and transactions.</summary>
  IDataSessionManager = interface(IInterface)
    ['{6385796F-875C-400A-B500-E19D061D722B}']

    /// <summary>Returns the SQL dialect used by the configured provider.</summary>
    /// <exception cref="EDataAccessError">The configured provider does not supply a SQL dialect.</exception>
    function Dialect: IDataDialect;

    /// <summary>Configures and opens a set of caller-owned connections for the same context.</summary>
    /// <param name="aContext">The database configuration to use.</param>
    /// <param name="aConnections">Distinct, closed connections that remain owned by the caller.</param>
    /// <exception cref="EDataAccessError">
    ///   The context is missing or incompatible, a connection is nil, open or repeated, or the provider leaves
    ///   it closed.
    /// </exception>
    /// <remarks>If opening fails, the manager attempts to close each connection it tried to open.</remarks>
    procedure ConfigureConnections(const aContext: IDataContext; const aConnections: array of TFDConnection);

    /// <summary>Returns the context active on the current thread.</summary>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    function CurrentContext: IDataContext;

    /// <summary>Returns the active scope's session, opening it on first use.</summary>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataSessionError">
    ///   Session creation is recursive or the provider returns no session.
    /// </exception>
    function CurrentSession: IDataSession;

    /// <summary>Runs the procedure in a transaction, committing on success and rolling back on failure.</summary>
    /// <param name="aProc">The work to run in the transaction.</param>
    /// <exception cref="EArgumentNilException">The procedure is nil.</exception>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataTransactionError">
    ///   An unmanaged transaction is active or a nested operation marked the transaction for rollback.
    /// </exception>
    /// <remarks>
    ///   Nested calls share the outer transaction. A nested failure forces rollback even if the caller catches
    ///   the exception.
    /// </remarks>
    procedure InTransaction(const aProc: TProc);

    /// <summary>Makes a database context current on this thread until the returned scope ends.</summary>
    /// <param name="aContext">The database configuration to use.</param>
    /// <exception cref="EArgumentNilException">The context is nil.</exception>
    /// <exception cref="EDataSessionError">The context requires a different provider.</exception>
    /// <exception cref="EDataScopeError">A session is opening or a transaction is active.</exception>
    /// <remarks>Keep the returned scope until the work is complete and close it on this thread.</remarks>
    function UseContext(const aContext: IDataContext): IDataScope;
  end;

  /// <summary>Reads and records the schema version of the connected database.</summary>
  IDataSchemaVersionStore = interface(IInterface)
    ['{CABBDEFF-E3BA-41B4-B42E-76EC0AE97F83}']

    /// <summary>Returns the schema version recorded in the database.</summary>
    /// <param name="aSession">The session connected to the database whose version is being accessed.</param>
    function GetVersion(const aSession: IDataSession): integer;

    /// <summary>Records the schema version reached by the current migration.</summary>
    /// <param name="aSession">The session connected to the database whose version is being accessed.</param>
    /// <param name="aVersion">The target schema version.</param>
    procedure SetVersion(
      const aSession: IDataSession;
      const aVersion: integer);
  end;

  /// <summary>Registers schema changes and applies pending migrations in version and sequence order.</summary>
  IMigrationManager = interface(IInterface)
    ['{C2EA88B7-7C7A-450D-BB52-0D359423169A}']

    /// <summary>Registers a migration step at a unique position within a schema version.</summary>
    /// <param name="aVersion">The target schema version.</param>
    /// <param name="aSequence">The nonnegative position within the version. Lower values run first.</param>
    /// <param name="aMigration">The class that implements this migration step.</param>
    /// <param name="aDescription">A description of the schema change.</param>
    /// <exception cref="EArgumentNilException">The migration class is nil.</exception>
    /// <exception cref="EArgumentOutOfRangeException">
    ///   The version is not positive or the sequence is negative.
    /// </exception>
    /// <exception cref="EDataMigrationError">
    ///   The version and sequence are already registered or migrations are running.
    /// </exception>
    procedure Add(
      const aVersion: integer;
      const aSequence: integer;
      const aMigration: TMigrationClass;
      const aDescription: string);

    /// <summary>
    ///   Applies pending migrations in version and sequence order, committing each version separately.
    /// </summary>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataMigrationError">
    ///   Execution is already in progress, a transaction is active or the database version is invalid or newer
    ///   than supported.
    /// </exception>
    /// <remarks>A failed version rolls back without undoing previously committed versions.</remarks>
    procedure Execute;
  end;

  /// <summary>Groups the migrations an application registers with a migration manager.</summary>
  IMigrationRegistry = interface(IInterface)
    ['{0FDD4D58-0EC2-458A-ABF3-F675DD26FC70}']

    /// <summary>Registers the application's migration steps with the supplied manager.</summary>
    /// <param name="aManager">The manager that receives the migration registrations.</param>
    procedure Configure(const aManager: IMigrationManager);
  end;

  /// <summary>Owns a database connection for the lifetime of a session.</summary>
  TDataSession = class(TInterfacedObject, IDataSession)
  private
    fContext: IDataContext;
    fConnection: TFDConnection;

  public
    /// <summary>Commits the changes made in the current transaction.</summary>
    procedure Commit;

    /// <summary>Returns the open connection used by this session.</summary>
    /// <remarks>The session owns the connection. Do not free it.</remarks>
    function Connection: TFDConnection;

    /// <summary>Returns the database context used to open this session.</summary>
    function Context: IDataContext;

    /// <summary>Returns True while a transaction is active on the session connection.</summary>
    function InTransaction: boolean;

    /// <summary>Creates a query connected to this session.</summary>
    /// <remarks>The caller must free the query and keep the session alive while using it.</remarks>
    function NewQuery: TFDQuery;

    /// <summary>Discards the changes made in the current transaction.</summary>
    procedure Rollback;

    /// <summary>Starts a transaction on the session connection.</summary>
    procedure StartTransaction;

    /// <summary>Opens a connection using the supplied context and provider.</summary>
    /// <param name="aContext">The database configuration to use.</param>
    /// <param name="aProvider">The provider that configures and opens database connections.</param>
    /// <exception cref="EArgumentNilException">The context or provider is nil.</exception>
    /// <exception cref="EDataSessionError">
    ///   The provider does not match the context or does not open the connection.
    /// </exception>
    constructor Create(const aContext: IDataContext; const aProvider: IDataProvider);

    /// <summary>Closes the connection, rolling back any outstanding transaction.</summary>
    destructor Destroy; override;
  end;

  /// <summary>Opens a session on first use and shares it within the current data scope.</summary>
  TDataSessionManager = class(TSingleton, IDataSessionManager)
  private type
    TFrame = class
    public
      Owner: TDataSessionManager;
      Previous: TFrame;
      Context: IDataContext;
      Session: IDataSession;

      Opening: boolean;
      TransactionDepth: integer;
      RollbackOnly: boolean;
    end;

    TGuard = class(TInterfacedObject, IDataScope)
    private
      fFrame: TFrame;
    public
      procedure Close;
      destructor Destroy; override;
    end;

  private
    fProvider: IDataProvider;

    function FindFrame: TFrame;

    function RequireFrame: TFrame;

    procedure EndScope(var aFrame: TFrame);

    class procedure CheckIdle(const aFrame: TFrame); static;

  public
    /// <summary>Returns the context active on the current thread.</summary>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    function CurrentContext: IDataContext;

    /// <summary>Returns the active scope's session, opening it on first use.</summary>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataSessionError">
    ///   Session creation is recursive or the provider returns no session.
    /// </exception>
    function CurrentSession: IDataSession;

    /// <summary>Configures and opens a set of caller-owned connections for the same context.</summary>
    /// <param name="aContext">The database configuration to use.</param>
    /// <param name="aConnections">Distinct, closed connections that remain owned by the caller.</param>
    /// <exception cref="EDataAccessError">
    ///   The context is missing or incompatible, a connection is nil, open or repeated, or the provider leaves
    ///   it closed.
    /// </exception>
    /// <remarks>If opening fails, the manager attempts to close each connection it tried to open.</remarks>
    procedure ConfigureConnections(const aContext: IDataContext; const aConnections: array of TFDConnection);

    /// <summary>Returns the SQL dialect used by the configured provider.</summary>
    /// <exception cref="EDataAccessError">The configured provider does not supply a SQL dialect.</exception>
    function Dialect: IDataDialect;

    /// <summary>Runs the procedure in a transaction, committing on success and rolling back on failure.</summary>
    /// <param name="aProc">The work to run in the transaction.</param>
    /// <exception cref="EArgumentNilException">The procedure is nil.</exception>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataTransactionError">
    ///   An unmanaged transaction is active or a nested operation marked the transaction for rollback.
    /// </exception>
    /// <remarks>
    ///   Nested calls share the outer transaction. A nested failure forces rollback even if the caller catches
    ///   the exception.
    /// </remarks>
    procedure InTransaction(const aProc: TProc);

    /// <summary>Makes a database context current on this thread until the returned scope ends.</summary>
    /// <param name="aContext">The database configuration to use.</param>
    /// <exception cref="EArgumentNilException">The context is nil.</exception>
    /// <exception cref="EDataSessionError">The context requires a different provider.</exception>
    /// <exception cref="EDataScopeError">A session is opening or a transaction is active.</exception>
    /// <remarks>Keep the returned scope until the work is complete and close it on this thread.</remarks>
    function UseContext(const aContext: IDataContext): IDataScope;

    /// <summary>Creates a session manager for the specified database provider.</summary>
    /// <param name="aProvider">The provider that configures and opens database connections.</param>
    /// <exception cref="EArgumentNilException">The provider is nil.</exception>
    constructor Create(const aProvider: IDataProvider);
  end;

  /// <summary>Defines one step in a database schema upgrade.</summary>
  TMigration = class abstract
  private
    fVersion: integer;
    fSequence: integer;
    fDescription: string;
  public
    /// <summary>Applies this migration step using the current database session.</summary>
    /// <param name="aDb">The session manager for database operations.</param>
    procedure Execute(const aDb: IDataSessionManager); virtual; abstract;

    /// <summary>Returns the schema version this migration contributes to.</summary>
    property Version: integer read fVersion;

    /// <summary>Returns the execution order of this step within its schema version.</summary>
    property Sequence: integer read fSequence;

    /// <summary>Returns the description supplied when the migration was registered.</summary>
    property Description: string read fDescription;

    /// <summary>Creates a migration step for registration with a migration manager.</summary>
    constructor Create; virtual;
  end;

  /// <summary>Applies pending migrations in order and commits each schema version separately.</summary>
  TMigrationManager = class(TTransient, IMigrationManager)
  private
    fDb: IDataSessionManager;
    fVersionStore: IDataSchemaVersionStore;
    fMigrations: TObjectList<TMigration>;
    fExecuting: boolean;

  public
    /// <summary>Registers a migration step at a unique position within a schema version.</summary>
    /// <param name="aVersion">The target schema version.</param>
    /// <param name="aSequence">The nonnegative position within the version. Lower values run first.</param>
    /// <param name="aMigration">The class that implements this migration step.</param>
    /// <param name="aDescription">A description of the schema change.</param>
    /// <exception cref="EArgumentNilException">The migration class is nil.</exception>
    /// <exception cref="EArgumentOutOfRangeException">
    ///   The version is not positive or the sequence is negative.
    /// </exception>
    /// <exception cref="EDataMigrationError">
    ///   The version and sequence are already registered or migrations are running.
    /// </exception>
    procedure Add(
      const aVersion: integer;
      const aSequence: integer;
      const aMigration: TMigrationClass;
      const aDescription: string);

    /// <summary>
    ///   Applies pending migrations in version and sequence order, committing each version separately.
    /// </summary>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataMigrationError">
    ///   Execution is already in progress, a transaction is active or the database version is invalid or newer
    ///   than supported.
    /// </exception>
    /// <remarks>A failed version rolls back without undoing previously committed versions.</remarks>
    procedure Execute;

    /// <summary>Creates a migration manager and loads the steps supplied by the registry.</summary>
    /// <param name="aDb">The session manager for database operations.</param>
    /// <param name="aVersionStore">Reads and updates the database schema version.</param>
    /// <param name="aRegistry">Registers the migration steps to apply.</param>
    /// <exception cref="EArgumentNilException">The session manager, version store or registry is nil.</exception>
    constructor Create(
      const aDb: IDataSessionManager;
      const aVersionStore: IDataSchemaVersionStore;
      const aRegistry: IMigrationRegistry);

    /// <summary>Releases the registered migration instances.</summary>
    destructor Destroy; override;
  end;

  /// <summary>Controls whether a property participates in database mapping.</summary>
  TEntityFieldMode = (fmInclude, fmIgnore);

  /// <summary>Overrides the table name inferred from the entity class.</summary>
  TableAttribute = class(TCustomAttribute)
  private
    fName: string;
  public
    /// <summary>Returns the table name specified for the entity.</summary>
    property Name: string read fName;

    /// <summary>Associates the entity class with a specific database table.</summary>
    /// <param name="aName">The database table name.</param>
    constructor Create(const aName: string);
  end;

  /// <summary>Overrides the column name for a property or excludes it from database mapping.</summary>
  ColumnAttribute = class(TCustomAttribute)
  private
    fName: string;
    fMode: TEntityFieldMode;
  public
    /// <summary>Returns the column name specified for the property.</summary>
    property Name: string read fName;

    /// <summary>Indicates whether the property is included in database mapping.</summary>
    property Mode: TEntityFieldMode read fMode;

    /// <summary>Maps the property to a named database column.</summary>
    /// <param name="aName">The database column name.</param>
    constructor Create(const aName: string); overload;

    /// <summary>Specifies whether the property participates in database mapping.</summary>
    /// <param name="aMode">Whether to include or ignore the property.</param>
    constructor Create(const aMode: TEntityFieldMode); overload;
  end;

  /// <summary>Defines the identity and validation rules used when saving an entity.</summary>
  IEntity = interface(IInterface)
    ['{7B67BE5D-B2C0-45BA-A796-DFBF545A3375}']

    /// <summary>Returns True when the entity has a nonzero ID, without querying the database.</summary>
    function Exists: boolean;

    /// <summary>Returns the entity identity, or zero for a new entity.</summary>
    function GetId: Int64;

    /// <summary>Returns True when the entity ID is zero.</summary>
    function IsNew: boolean;

    /// <summary>Assigns the identity used to distinguish a new entity from an existing one.</summary>
    /// <param name="aValue">The identity to assign, or zero to mark the entity as new.</param>
    procedure SetId(const aValue: Int64);

    /// <summary>Checks the entity before insertion or update and raises an exception if validation fails.</summary>
    procedure Validate;

    /// <summary>Gets or sets the database identity. Zero identifies a new entity.</summary>
    property Id: Int64 read GetId write SetId;
  end;

  /// <summary>
  ///   Provides a zero identity for new entities and a validation method that descendants can override.
  /// </summary>
  TEntity = class(TTransient, IEntity)
  private
    fId: Int64;
  public
    /// <summary>Returns True when the entity has a nonzero ID, without querying the database.</summary>
    function Exists: boolean;

    /// <summary>Returns the entity identity, or zero for a new entity.</summary>
    function GetId: Int64;

    /// <summary>Returns True when the entity ID is zero.</summary>
    function IsNew: boolean;

    /// <summary>Assigns the identity used to distinguish a new entity from an existing one.</summary>
    /// <param name="aValue">The identity to assign, or zero to mark the entity as new.</param>
    procedure SetId(const aValue: Int64);

    /// <summary>Override this method to enforce rules before saving. The default accepts all values.</summary>
    procedure Validate; virtual;

    /// <summary>Gets or sets the database identity. Zero identifies a new entity.</summary>
    property Id: Int64 read GetId write SetId;
  end;

  /// <summary>
  ///   Signals an invalid entity mapping or a value that cannot be transferred between an entity and a row.
  /// </summary>
  EDataMappingError = class(EDataAccessError);

  /// <summary>Describes an entity property, its database column and whether it holds the identity.</summary>
  TEntityField = record
    PropertyName: string;
    ColumnName: string;
    RttiProperty: TRttiProperty;
    IsIdentity: boolean;
  end;

  /// <summary>
  ///   Describes the table and columns for an entity class and transfers values between entities and queries.
  /// </summary>
  TEntitySchema = class
  private
    fContext: TRttiContext;
    fEntityClass: TClass;
    fTableName: string;
    fFields: TSequence<TEntityField>;
    fIdentityIndex: integer;

    fPropertyIndices: TDictionary<string, integer>;
    fColumnIndices: TDictionary<string, integer>;

    function RequireEntity(const aEntity: IEntity): TObject;

    function ResolveFinderFields(const aExpression: string; const aArgumentCount: integer): TSequence<TEntityField>;

    procedure BuildFields(const aType: TRttiType);

    procedure BuildTable(const aType: TRttiType);
  public
    /// <summary>Returns a read-only view of the mapped fields, including the identity.</summary>
    function Fields: TSpan<TEntityField>;

    /// <summary>Finds a field by column name without regard to case, or returns None if absent.</summary>
    /// <param name="aName">The name to look up.</param>
    function FindColumn(const aName: string): TOption<TEntityField>;

    /// <summary>Finds a field by property name without regard to case, or returns None if absent.</summary>
    /// <param name="aName">The name to look up.</param>
    function FindProperty(const aName: string): TOption<TEntityField>;

    /// <summary>Returns the field that maps the entity ID to the database.</summary>
    function Identity: TEntityField;

    /// <summary>Returns the class whose properties this schema maps.</summary>
    property EntityClass: TClass read fEntityClass;

    /// <summary>Returns the database table name mapped to this entity type.</summary>
    property TableName: string read fTableName;

    /// <summary>Copies entity property values into matching query parameters.</summary>
    /// <param name="aSource">The entity whose property values to read.</param>
    /// <param name="aTarget">Parameters named after mapped properties.</param>
    /// <exception cref="EDataMappingError">
    ///   The entity is incompatible, the parameter collection is nil or a parameter cannot be mapped.
    /// </exception>
    procedure Bind(const aSource: IEntity; const aTarget: TFDParams);

    /// <summary>Copies the current row into an entity without moving the dataset cursor.</summary>
    /// <param name="aSource">An active dataset positioned on a row containing all mapped columns.</param>
    /// <param name="aTarget">The entity to update from the current row.</param>
    /// <exception cref="EDataMappingError">
    ///   The dataset or entity is invalid, a column is missing or a value cannot be converted.
    /// </exception>
    procedure Populate(const aSource: TDataSet; const aTarget: IEntity);

    /// <summary>Builds and validates the column mappings for the supplied entity class.</summary>
    /// <param name="aEntityClass">The TEntity descendant to map.</param>
    /// <exception cref="EArgumentNilException">The entity class is nil.</exception>
    /// <exception cref="EDataMappingError">
    ///   The class is not a TEntity descendant or its table, columns or identity cannot be mapped.
    /// </exception>
    constructor Create(const aEntityClass: TClass);

    /// <summary>Releases the mapping information for this entity class.</summary>
    destructor Destroy; override;
  end;

  /// <summary>Provides queries and insert, update and delete operations for one entity type.</summary>
  IDbSet<TService: IEntity> = interface(IInterface)
    /// <summary>Returns a dynamic view for FindBy, CountBy and ExistsBy searches on mapped properties.</summary>
    function AsDynamic: TDynamic;

    /// <summary>Returns the number of rows in the mapped table.</summary>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataAccessError">The query returns no count or an invalid count.</exception>
    function Count: Int64;

    /// <summary>Queries the table and returns True if a row has the requested ID.</summary>
    /// <param name="aId">The database identity to look up.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    function Exists(const aId: Int64): boolean;

    /// <summary>Loads all rows from the mapped table into a sequence of entities.</summary>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataMappingError">A returned row cannot be mapped to the requested entity type.</exception>
    function GetAll: TSequence<TService>;

    /// <summary>Returns the entity with the requested ID, or None if no row matches.</summary>
    /// <param name="aId">The database identity to look up.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataAccessError">More than one row has the requested ID.</exception>
    /// <exception cref="EDataMappingError">A returned row cannot be mapped to the requested entity type.</exception>
    function GetById(const aId: Int64): TOption<TService>;

    /// <summary>Returns the database table name mapped to this entity type.</summary>
    function TableName: string;

    /// <summary>Validates and inserts a new entity, then assigns its generated ID.</summary>
    /// <param name="aEntity">A new entity with a zero ID.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataMappingError">
    ///   The entity is incompatible with the mapping or a property cannot be bound.
    /// </exception>
    /// <exception cref="EDataAccessError">The entity already has an ID or the insert returns a zero ID.</exception>
    procedure Insert(const aEntity: TService);

    /// <summary>Validates an existing entity and writes its mapped values to the row with the same ID.</summary>
    /// <param name="aEntity">An entity with the ID of the row to update.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataMappingError">
    ///   The entity is incompatible with the mapping or a property cannot be bound.
    /// </exception>
    /// <exception cref="EDataAccessError">
    ///   The entity is new, the row is missing or more than one row was updated.
    /// </exception>
    procedure Update(const aEntity: TService);

    /// <summary>Inserts an entity with a zero ID or updates the row identified by a nonzero ID.</summary>
    /// <param name="aEntity">The entity to validate and save.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataMappingError">
    ///   The entity is incompatible with the mapping or a property cannot be bound.
    /// </exception>
    /// <exception cref="EDataAccessError">
    ///   The entity is nil, the generated ID is zero or the update does not identify exactly one row.
    /// </exception>
    procedure Save(const aEntity: TService);

    /// <summary>Deletes the row with the supplied ID. A missing row has no effect.</summary>
    /// <param name="aId">The nonzero ID of the row to delete.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataAccessError">The ID is zero or the delete affected more than one row.</exception>
    procedure Delete(const aId: Int64);
  end;

  /// <summary>
  ///   Reads and writes entities through the current session and supports dynamic searches by property name.
  /// </summary>
  TDbSet<TService: IEntity; T: TEntity, constructor> = class(TExtendedObject, IDbSet<TService>)
  private
    class var fSchema: TEntitySchema;

  private
    fDb: IDataSessionManager;

    function BuildFinderPredicate(
      const aDialect: IDataDialect;
      const aFields: TSequence<TEntityField>;
      const aArgs: TArray<Variant>;
      out aParameters: TArray<Variant>): string;
  protected
    /// <summary>Creates a query on the current session and assigns its parameter values.</summary>
    /// <param name="aSql">The SQL statement to execute.</param>
    /// <param name="aArgs">One value for each query parameter, in parameter order.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataAccessError">The argument count does not match the query parameters.</exception>
    /// <remarks>The caller must free the query and keep the session alive while using it.</remarks>
    function NewQuery(
      const aSql: string;
      const aArgs: array of Variant): TFDQuery;

    /// <summary>Builds a select statement for all mapped columns of the entity table.</summary>
    /// <param name="aDialect">The SQL dialect used to quote table and column names.</param>
    function SelectSQL(const aDialect: IDataDialect): string;

    /// <summary>Reads entities from the current row to the end of the dataset, advancing the cursor.</summary>
    /// <param name="aSource">The active dataset to read from its current position.</param>
    /// <exception cref="EDataMappingError">
    ///   The dataset is nil or inactive, or a row cannot be mapped to the entity type.
    /// </exception>
    function ReadRows(const aSource: TDataSet): TSequence<TService>;

    /// <summary>Executes a query and maps its rows to a sequence of entities.</summary>
    /// <param name="aSql">The SQL statement to execute.</param>
    /// <param name="aArgs">One value for each query parameter, in parameter order.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataMappingError">A returned row cannot be mapped to the requested entity type.</exception>
    /// <exception cref="EDataAccessError">The argument count does not match the query parameters.</exception>
    function ExecQuery(
      const aSql: string;
      const aArgs: array of Variant): TSequence<TService>;

    /// <summary>Returns the first column of the first row, or None if the query returns no rows.</summary>
    /// <param name="aSql">The SQL statement to execute.</param>
    /// <param name="aArgs">One value for each query parameter, in parameter order.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataAccessError">The argument count does not match the query parameters.</exception>
    function ExecScalar(
      const aSql: string;
      const aArgs: array of Variant): TOption<Variant>;

    /// <summary>Executes a statement and returns the number of rows affected.</summary>
    /// <param name="aSql">The SQL statement to execute.</param>
    /// <param name="aArgs">One value for each query parameter, in parameter order.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataAccessError">The argument count does not match the query parameters.</exception>
    function ExecSQL(
      const aSql: string;
      const aArgs: array of Variant): integer;

    /// <summary>Executes a count query and returns its result as a 64-bit integer.</summary>
    /// <param name="aSql">The SQL statement to execute.</param>
    /// <param name="aArgs">One value for each query parameter, in parameter order.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataAccessError">
    ///   The argument count is incorrect or the query returns no valid count.
    /// </exception>
    function ExecCount(const aSql: string; const aArgs: array of Variant): Int64;

    /// <summary>Handles dynamic FindBy, CountBy and ExistsBy calls using mapped property names.</summary>
    /// <param name="aInvocation">The finder name and the values to match in property order.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataMappingError">
    ///   The finder is ambiguous or its properties and arguments do not match.
    /// </exception>
    /// <exception cref="EDynamicMemberNotFound">The operation is not a supported finder call.</exception>
    /// <exception cref="EDynamicError">The finder results cannot be returned as a Variant.</exception>
    function MethodMissing(const aInvocation: TDynamicInvocation): Variant; override;

    /// <summary>Returns the shared mapping for this entity type.</summary>
    /// <remarks>The entity set manages the schema. Do not free it.</remarks>
    function Schema: TEntitySchema;

    /// <summary>Returns the session manager used by this entity set.</summary>
    property Database: IDataSessionManager read fDb;

  public
    /// <summary>Returns the database table name mapped to this entity type.</summary>
    function TableName: string;

    /// <summary>Returns the number of rows in the mapped table.</summary>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataAccessError">The query returns no count or an invalid count.</exception>
    function Count: Int64;

    /// <summary>Queries the table and returns True if a row has the requested ID.</summary>
    /// <param name="aId">The database identity to look up.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    function Exists(const aId: Int64): boolean;

    /// <summary>Loads all rows from the mapped table into a sequence of entities.</summary>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataMappingError">A returned row cannot be mapped to the requested entity type.</exception>
    function GetAll: TSequence<TService>;

    /// <summary>Returns the entity with the requested ID, or None if no row matches.</summary>
    /// <param name="aId">The database identity to look up.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataAccessError">More than one row has the requested ID.</exception>
    /// <exception cref="EDataMappingError">A returned row cannot be mapped to the requested entity type.</exception>
    function GetById(const aId: Int64): TOption<TService>;

    /// <summary>Validates and inserts a new entity, then assigns its generated ID.</summary>
    /// <param name="aEntity">A new entity with a zero ID.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataMappingError">
    ///   The entity is incompatible with the mapping or a property cannot be bound.
    /// </exception>
    /// <exception cref="EDataAccessError">The entity already has an ID or the insert returns a zero ID.</exception>
    procedure Insert(const aEntity: TService);

    /// <summary>Validates an existing entity and writes its mapped values to the row with the same ID.</summary>
    /// <param name="aEntity">An entity with the ID of the row to update.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataMappingError">
    ///   The entity is incompatible with the mapping or a property cannot be bound.
    /// </exception>
    /// <exception cref="EDataAccessError">
    ///   The entity is new, the row is missing or more than one row was updated.
    /// </exception>
    procedure Update(const aEntity: TService);

    /// <summary>Inserts an entity with a zero ID or updates the row identified by a nonzero ID.</summary>
    /// <param name="aEntity">The entity to validate and save.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataMappingError">
    ///   The entity is incompatible with the mapping or a property cannot be bound.
    /// </exception>
    /// <exception cref="EDataAccessError">
    ///   The entity is nil, the generated ID is zero or the update does not identify exactly one row.
    /// </exception>
    procedure Save(const aEntity: TService);

    /// <summary>Deletes the row with the supplied ID. A missing row has no effect.</summary>
    /// <param name="aId">The nonzero ID of the row to delete.</param>
    /// <exception cref="EDataScopeError">No data context is active on this thread.</exception>
    /// <exception cref="EDataAccessError">The ID is zero or the delete affected more than one row.</exception>
    procedure Delete(const aId: Int64);

    /// <summary>Creates an entity set that uses the supplied session manager.</summary>
    /// <param name="aDb">The session manager for database operations.</param>
    /// <exception cref="EDataAccessError">The session manager is nil.</exception>
    constructor Create(const aDb: IDataSessionManager);

    /// <summary>Initialises the shared mapping for this entity type.</summary>
    /// <exception cref="EDataMappingError">
    ///   The entity does not implement the service interface or its mapping is invalid.
    /// </exception>
    class constructor Create;

    /// <summary>Releases the shared schema for this entity type.</summary>
    class destructor Destroy;
  end;

  IEntityResolver<TEntityType: IEntity> = interface
    function GetById(const aId: Int64): TOption<TEntityType>;
  end;

  TEntityResolver = class
  public
    class function GetById<TEntityType: IEntity; TResolver: IEntityResolver<TEntityType>>(const aId: Int64): TOption<TEntityType>;
  end;

  /// <summary>Establishes an ambient data scope using the default container's database context.</summary>
  /// <remarks>Retain the returned scope for the duration of data access on the current thread.</remarks>
  function NewDataSession: IDataScope;

implementation

uses
  System.Generics.Defaults,
{$IF Defined(FRAMEWORK_VCL)}
  FireDAC.VCLUI.Wait,
{$ELSEIF Defined(FRAMEWORK_FMX)}
  FireDAC.FMXUI.Wait,
{$ELSE}
  FireDAC.ConsoleUI.Wait,
{$ENDIF}
  FireDAC.Stan.Option,
  Aptus.Container;

threadvar
  tDataScopeHead: NativeUInt;

{ Functions }

{----------------------------------------------------------------------------------------------------------------------}
function NewDataSession: IDataScope;
begin
  var context := Container.Resolve<IDataContext>;
  var db := Container.Resolve<IDataSessionManager>;

  Result := db.UseContext(context);
end;

{ TTableAttribute }

{----------------------------------------------------------------------------------------------------------------------}
constructor TableAttribute.Create(const aName: string);
begin
  inherited Create;

  fName := aName;
end;

{ TFieldAttribute }

{----------------------------------------------------------------------------------------------------------------------}
constructor ColumnAttribute.Create(const aName: string);
begin
  inherited Create;

  fName := aName;
  fMode := fmInclude;
end;

{----------------------------------------------------------------------------------------------------------------------}
constructor ColumnAttribute.Create(const aMode: TEntityFieldMode);
begin
  inherited Create;

  fMode := aMode;
end;

{ TDataSession }

{----------------------------------------------------------------------------------------------------------------------}
constructor TDataSession.Create(const aContext: IDataContext; const aProvider: IDataProvider);
begin
  inherited Create;

  if not Assigned(aContext) then
    raise EArgumentNilException.Create('aContext');

  if not Assigned(aProvider) then
    raise EArgumentNilException.Create('aProvider');

  if not SameText(aContext.ProviderId, aProvider.ProviderId) then
    raise EDataSessionError.Create('Database provider mismatch');

  fContext := aContext;

  fConnection := TFDConnection.Create(nil);
  fConnection.LoginPrompt := false;
  fConnection.TxOptions.DisconnectAction := xdRollback;

  aProvider.ConfigureConnection(fContext, fConnection);

  fConnection.TxOptions.DisconnectAction := xdRollback;

  if not fConnection.Connected then
    raise EDataSessionError.Create('The provider did not open the connection');
end;

{----------------------------------------------------------------------------------------------------------------------}
destructor TDataSession.Destroy;
begin
  try
    if Assigned(fConnection) then
      try
        fConnection.TxOptions.DisconnectAction := xdRollback;
        fConnection.Connected := false;
      finally
        FreeAndNil(fConnection);
      end;
  except
    on E: Exception do
      try
        Error.Notify(E);
      except
        // Do not propagate cleanup errors during finalisation.
      end;
  end;

  inherited;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TDataSession.Commit;
begin
  fConnection.Commit;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDataSession.Connection: TFDConnection;
begin
  Result := fConnection;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDataSession.Context: IDataContext;
begin
  Result := fContext;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDataSession.InTransaction: boolean;
begin
  Result := fConnection.InTransaction;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDataSession.NewQuery: TFDQuery;
begin
  var query := TFDQuery.Create(nil);
  try
    query.Connection := fConnection;

    Result := query;
  except
    query.Free;
    raise;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TDataSession.Rollback;
begin
  fConnection.Rollback;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TDataSession.StartTransaction;
begin
  fConnection.StartTransaction;
end;

{ TDataSessionManager.TGuard }

{----------------------------------------------------------------------------------------------------------------------}
procedure TDataSessionManager.TGuard.Close;
begin
  if Assigned(fFrame) then
    fFrame.Owner.EndScope(fFrame);
end;

{----------------------------------------------------------------------------------------------------------------------}
destructor TDataSessionManager.TGuard.Destroy;
begin
  try
    Close;
  except
    on e: Exception do
      try
        Error.Notify(Format('Error closing data scope: %s', [e.Message]));
      except
        // Do not propagate an exception during interface finalization.
      end;
  end;

  inherited;
end;

{ TMigration }

{----------------------------------------------------------------------------------------------------------------------}
constructor TMigration.Create;
begin
  inherited Create;
end;

{ TMigrationManager }

{----------------------------------------------------------------------------------------------------------------------}
constructor TMigrationManager.Create(
  const aDb: IDataSessionManager;
  const aVersionStore: IDataSchemaVersionStore;
  const aRegistry: IMigrationRegistry);
begin
  inherited Create;

  if not Assigned(aDb) then
    raise EArgumentNilException.Create('aDb');

  if not Assigned(aVersionStore) then
    raise EArgumentNilException.Create('aVersionStore');

  if not Assigned(aRegistry) then
    raise EArgumentNilException.Create('aRegistry');

  fDb           := aDb;
  fVersionStore := aVersionStore;
  fMigrations   := TObjectList<TMigration>.Create(true);

  aRegistry.Configure(Self);
end;

{----------------------------------------------------------------------------------------------------------------------}
destructor TMigrationManager.Destroy;
begin
  fMigrations.Free;

  inherited;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TMigrationManager.Add(
  const aVersion: integer;
  const aSequence: integer;
  const aMigration: TMigrationClass;
  const aDescription: string);
begin
  if fExecuting then
    raise EDataMigrationError.Create('Cannot add migrations during execution');

  if aVersion < 1 then
    raise EArgumentOutOfRangeException.Create('Version must be positive');

  if aSequence < 0 then
    raise EArgumentOutOfRangeException.Create('Sequence must not be negative');

  if not Assigned(aMigration) then
    raise EArgumentNilException.Create('aMigration');

  for var item in fMigrations do
    if (item.Version = aVersion) and (item.Sequence = aSequence) then
      raise EDataMigrationError.CreateFmt(
        'Duplicate migration: %d.%d', [aVersion, aSequence]);

  var migration := aMigration.Create;
  try
    migration.fVersion     := aVersion;
    migration.fSequence    := aSequence;
    migration.fDescription := aDescription;

    fMigrations.Add(migration);
  except
    migration.Free;
    raise;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TMigrationManager.Execute;
begin
  if fExecuting then
    raise EDataMigrationError.Create('Migration execution is already active');

  if fMigrations.Count = 0 then exit;

  fExecuting := true;
  try
    fMigrations.Sort(
      TComparer<TMigration>.Construct(
        function(const aLeft, aRight: TMigration): integer
        begin
          if aLeft.Version < aRight.Version then exit(-1);
          if aLeft.Version > aRight.Version then exit(1);

          if aLeft.Sequence < aRight.Sequence then exit(-1);
          if aLeft.Sequence > aRight.Sequence then exit(1);

          Result := 0;
        end));

    var session := fDb.CurrentSession;

    if session.InTransaction then
      raise EDataMigrationError.Create(
        'Migrations cannot execute within an active transaction');

    var version := fVersionStore.GetVersion(session);

    if version < 0 then
      raise EDataMigrationError.Create('Invalid database schema version');

    if version > fMigrations[fMigrations.Count - 1].Version then
      raise EDataMigrationError.Create('Database schema is newer than the application');

    var index := 0;

    while index < fMigrations.Count do
    begin
      var target := fMigrations[index].Version;

      if target <= version then
      begin
        Inc(index);
        continue;
      end;

      var first := index;

      while index < fMigrations.Count do
      begin
        if fMigrations[index].Version <> target then break;

        Inc(index);
      end;

      var last := Pred(index);

      fDb.InTransaction(
        procedure
        begin
          for var i := first to last do
            fMigrations[i].Execute(fDb);

          fVersionStore.SetVersion(session, target);
        end);

      version := target;
    end;
  finally
    fExecuting := false;
  end;
end;

{ TDataSessionManager }

{----------------------------------------------------------------------------------------------------------------------}
constructor TDataSessionManager.Create(const aProvider: IDataProvider);
begin
  inherited Create;

  if not Assigned(aProvider) then
    raise EArgumentNilException.Create('aProvider');

  fProvider := aProvider;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDataSessionManager.FindFrame: TFrame;
begin
  var current := TFrame(Pointer(tDataScopeHead));

  while Assigned(current) do
  begin
    if current.Owner = Self then exit(current);

    current := current.Previous;
  end;

  Result := nil;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDataSessionManager.RequireFrame: TFrame;
begin
  Result := FindFrame;

  if not Assigned(Result) then
    raise EDataScopeError.Create('No ambient data context is active');
end;

{----------------------------------------------------------------------------------------------------------------------}
class procedure TDataSessionManager.CheckIdle(const aFrame: TFrame);
begin
  if not Assigned(aFrame) then exit;

  if aFrame.Opening then
    raise EDataScopeError.Create('Cannot change the data scope during session creation');

  if aFrame.TransactionDepth <> 0 then
    raise EDataScopeError.Create('Cannot change the data scope during a transaction');
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDataSessionManager.CurrentContext: IDataContext;
begin
  Result := RequireFrame.Context;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDataSessionManager.CurrentSession: IDataSession;
begin
  var frame := RequireFrame;

  if Assigned(frame.Session) then
    exit(frame.Session);

  if frame.Opening then
    raise EDataSessionError.Create('Recursive session creation');

  frame.Opening := true;
  try
    var session := fProvider.OpenSession(frame.Context);

    if not Assigned(session) then
      raise EDataSessionError.Create('The provider did not create a session');

    frame.Session := session;

    Result := session;
  finally
    frame.Opening := false;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TDataSessionManager.ConfigureConnections(
  const aContext: IDataContext;
  const aConnections: array of TFDConnection);
begin
  if not Assigned(aContext) then
    raise EDataAccessError.Create('Data context is nil');

  if not SameText(aContext.ProviderId, fProvider.ProviderId) then
    raise EDataAccessError.Create('Incompatible database provider');

  // Validate all connections before opening any of them.

  for var i := 0 to High(aConnections) do
  begin
    var conn := aConnections[i];

    if not Assigned(conn) then
      raise EDataAccessError.Create('Connection is nil');

    if conn.Connected then
      raise EDataAccessError.Create('Connection is already open');

    for var j := 0 to Pred(i) do
      if aConnections[j] = conn then
        raise EDataAccessError.Create('Duplicate connection');
  end;

  var attempted := 0;

  try
    for var conn in aConnections do
    begin
      Inc(attempted);

      fProvider.ConfigureConnection(aContext, conn);

      if not conn.Connected then
        raise EDataAccessError.Create('Provider did not open connection');
    end;
  except
    // Close connections opened or attempted during this operation.

    for var i := Pred(attempted) downto 0 do
    begin
      try
        aConnections[i].Connected := false;
      except
        on E: Exception do
        begin
          try
            Error.Notify(E);
          except
            // Preserve the original configuration exception.
          end;
        end;
      end;
    end;

    raise;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDataSessionManager.UseContext(const aContext: IDataContext): IDataScope;
begin
  if not Assigned(aContext) then
    raise EArgumentNilException.Create('aContext');

  if not SameText(aContext.ProviderId, fProvider.ProviderId) then
    raise EDataSessionError.Create('Database provider mismatch');

  var current := FindFrame;

  CheckIdle(current);

  if Assigned(current) then
    if Assigned(current.Session) then
      if current.Session.InTransaction then
        raise EDataScopeError.Create('Cannot change context during an active transaction');

  var guard := TGuard.Create;
  var token: IDataScope := guard;

  var frame := TFrame.Create;
  try
    frame.Owner    := Self;
    frame.Context  := aContext;
    frame.Previous := TFrame(Pointer(tDataScopeHead));

    guard.fFrame := frame;

    tDataScopeHead := NativeUInt(Pointer(frame));

    frame := nil;

    Result := token;
  finally
    frame.Free;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TDataSessionManager.EndScope(var aFrame: TFrame);
begin
  if not Assigned(aFrame) then exit;

  var previous: TFrame := nil;
  var current := TFrame(Pointer(tDataScopeHead));

  while Assigned(current) do
  begin
    if current = aFrame then break;

    previous := current;
    current  := current.Previous;
  end;

  if not Assigned(current) then
    raise EDataScopeError.Create('Data scope must be closed on its originating thread');

  CheckIdle(FindFrame);

  if Assigned(previous) then
    previous.Previous := current.Previous
  else
    tDataScopeHead := NativeUInt(Pointer(current.Previous));

  aFrame := nil;

  try
    if Assigned(current.Session) then
      if current.Session.InTransaction then
        current.Session.Rollback;
  finally
    current.Free;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TDataSessionManager.InTransaction(const aProc: TProc);
begin
  if not Assigned(aProc) then
    raise EArgumentNilException.Create('aProc');

  var frame := RequireFrame;

  // Nested operations participate in the existing transaction.
  if frame.TransactionDepth > 0 then
  begin
    Inc(frame.TransactionDepth);
    try
      try
        aProc();
      except
        frame.RollbackOnly := true;
        raise;
      end;
    finally
      Dec(frame.TransactionDepth);
    end;

    exit;
  end;

  var session := CurrentSession;

  if session.InTransaction then
    raise EDataTransactionError.Create('An unmanaged transaction is already active');

  frame.TransactionDepth := 1;
  frame.RollbackOnly := false;

  try
    try
      session.StartTransaction;

      aProc();

      if frame.RollbackOnly then
        raise EDataTransactionError.Create('Transaction has been marked for rollback');

      session.Commit;
    except
      try
        if session.InTransaction then
          session.Rollback;
      except
        on e: Exception do
        begin
          // Do not reuse a session whose rollback has failed.
          frame.Session := nil;

          try
            Error.Notify(Format('Transaction rollback failed: %s', [e.Message]));
          except
            // Preserve the original exception.
          end;
        end;
      end;

      raise;
    end;
  finally
    frame.TransactionDepth := 0;
    frame.RollbackOnly := false;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDataSessionManager.Dialect: IDataDialect;
begin
  if not Supports(fProvider, IDataDialect, Result) then
    raise EDataAccessError.CreateFmt('Provider "%s" does not support a SQL dialect', [fProvider.ProviderId]);
end;

{ TEntity }

{----------------------------------------------------------------------------------------------------------------------}
function TEntity.Exists: boolean;
begin
  Result := fId <> 0;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TEntity.GetId: Int64;
begin
  Result := fId;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TEntity.IsNew: boolean;
begin
  Result := fId = 0;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TEntity.SetId(const aValue: Int64);
begin
  fId := aValue;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TEntity.Validate;
begin
  // Descendants may enforce their own validation rules.
end;

{ TEntitySchema }

{----------------------------------------------------------------------------------------------------------------------}
constructor TEntitySchema.Create(const aEntityClass: TClass);
begin
  inherited Create;

  fContext := TRttiContext.Create;

  if not Assigned(aEntityClass) then
    raise EArgumentNilException.Create('aEntityClass');

  if not aEntityClass.InheritsFrom(TEntity) then
    raise EDataMappingError.Create('Entity class must descend from TEntity');

  fEntityClass := aEntityClass;

  fPropertyIndices := TDictionary<string, integer>.Create;
  fColumnIndices   := TDictionary<string, integer>.Create;

  var rttiType := fContext.GetType(aEntityClass);

  if not Assigned(rttiType) then
    raise EDataMappingError.Create('Entity RTTI is unavailable');

  BuildTable(rttiType);
  BuildFields(rttiType);
end;

{----------------------------------------------------------------------------------------------------------------------}
destructor TEntitySchema.Destroy;
begin
  try
    fColumnIndices.Free;
    fPropertyIndices.Free;
  finally
    fContext.Free;
    inherited;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TEntitySchema.BuildTable(const aType: TRttiType);
begin
  fTableName := fEntityClass.ClassName;

  if fTableName.StartsWith('T') then
    fTableName := fTableName.Substring(1);

  var found := false;

  for var attr in aType.GetAttributes do
    if attr is TableAttribute then
    begin
      if found then
        raise EDataMappingError.Create('Multiple Table attributes');

      fTableName := TableAttribute(attr).Name;

      found := true;
    end;

  if fTableName.Trim.IsEmpty then
    raise EDataMappingError.Create('Entity table name cannot be blank');
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TEntitySchema.BuildFields(const aType: TRttiType);
const
  ERR_MULTI = 'Multiple Column attributes on property "%s"';
  ERR_RW    = 'Mapped property "%s" must be readable and writable';
  ERR_NA    = 'Property type is unavailable for "%s"';
  ERR_NAME  = 'Column name cannot be blank for property "%s"';
  ERR_DUP_P = 'Duplicate mapped property "%s"';
  ERR_DUP_C = 'Duplicate mapped column "%s"';
begin
  var scope: TScope;

  var fields := scope.Owns(TList<TEntityField>.Create);

  for var prop in aType.GetProperties do
  begin
    if not (prop.Visibility in [mvPublic, mvPublished]) then continue;

    var fieldAttr: ColumnAttribute := nil;

    for var attr in prop.GetAttributes do
      if attr is ColumnAttribute then
      begin
        if Assigned(fieldAttr) then
          raise EDataMappingError.CreateFmt(ERR_MULTI, [prop.Name]);

        fieldAttr := ColumnAttribute(attr);
      end;

    // Convention: map properties directly by name.

    var field: TEntityField;

    field.PropertyName := prop.Name;
    field.ColumnName   := prop.Name;
    field.RttiProperty := prop;
    field.IsIdentity   := prop.Name.ToUpperInvariant = 'ID';

    // Configuration: apply explicit mapping exceptions.

    if Assigned(fieldAttr) then
    begin
      if fieldAttr.Mode = fmIgnore then continue;

      if fieldAttr.Name <> '' then
        field.ColumnName := fieldAttr.Name;

      if not (prop.IsReadable and prop.IsWritable) then
        raise EDataMappingError.CreateFmt(ERR_RW, [prop.Name]);
    end;

    // Exclude computed properties.

    if not (prop.IsReadable and prop.IsWritable) then continue;

    // Validate the mapping.

    if not Assigned(prop.PropertyType) then
      raise EDataMappingError.CreateFmt(ERR_NA, [prop.Name]);

    if field.ColumnName.Trim.IsEmpty then
      raise EDataMappingError.CreateFmt(ERR_NAME, [prop.Name]);

    var index := fields.Add(field);

    if not fPropertyIndices.TryAdd(field.PropertyName.ToUpperInvariant, index) then
      raise EDataMappingError.CreateFmt(ERR_DUP_P, [field.PropertyName]);

    if not fColumnIndices.TryAdd(field.ColumnName.ToUpperInvariant, index) then
      raise EDataMappingError.CreateFmt(ERR_DUP_C, [field.ColumnName]);
  end;

  fFields.Use(fields.ToArray);

  if not fPropertyIndices.TryGetValue('ID', fIdentityIndex) then
    raise EDataMappingError.Create('Entity identity must be mapped');

  if fFields[fIdentityIndex].RttiProperty.PropertyType.Handle <> TypeInfo(Int64) then
    raise EDataMappingError.Create('Entity identity must be Int64');
end;

{----------------------------------------------------------------------------------------------------------------------}
function TEntitySchema.Fields: TSpan<TEntityField>;
begin
  Result := fFields;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TEntitySchema.FindColumn(const aName: string): TOption<TEntityField>;
begin
  Result := Default(TOption<TEntityField>);

  var index: integer;

  if fColumnIndices.TryGetValue(aName.ToUpperInvariant, index) then
    Result.SetSome(fFields[index]);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TEntitySchema.FindProperty(const aName: string): TOption<TEntityField>;
begin
  Result := Default(TOption<TEntityField>);

  var index: integer;

  if fPropertyIndices.TryGetValue(aName.ToUpperInvariant, index) then
    Result.SetSome(fFields[index]);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TEntitySchema.Identity: TEntityField;
begin
  Result := fFields[fIdentityIndex];
end;

{----------------------------------------------------------------------------------------------------------------------}
function TEntitySchema.RequireEntity(const aEntity: IEntity): TObject;
const
  ERR = 'Expected entity of type "%s", received "%s"';
begin
  if not Assigned(aEntity) then
    raise EDataMappingError.Create('Entity is nil');

  Result := aEntity as TObject;

  if not Result.InheritsFrom(fEntityClass) then
    raise EDataMappingError.CreateFmt(ERR, [fEntityClass.ClassName, Result.ClassName]);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TEntitySchema.ResolveFinderFields(
  const aExpression: string;
  const aArgumentCount: integer): TSequence<TEntityField>;
const
  ERR_MISSING   = 'Cannot resolve finder "%s" with %d arguments';
  ERR_AMBIGUOUS = 'Ambiguous finder expression "%s"';
var
  expression: string;
  path: TArray<TEntityField>;
  matched: TArray<TEntityField>;
  matches: integer;

  procedure Resolve(const aStart, aDepth: integer);
  begin
    if matches > 1 then exit;

    var index: integer;

    if aDepth = Pred(aArgumentCount) then
    begin
      if fPropertyIndices.TryGetValue(expression.Substring(aStart), index) then
      begin
        path[aDepth] := fFields[index];

        Inc(matches);

        if matches = 1 then
          matched := Copy(path);
      end;

      exit;
    end;

    for var i := aStart + 1 to expression.Length - 4 do
    begin
      if expression.Substring(i, 3) <> 'AND' then continue;

      if fPropertyIndices.TryGetValue(expression.Substring(aStart, i - aStart), index) then
      begin
        path[aDepth] := fFields[index];

        Resolve(i + 3, aDepth + 1);

        if matches > 1 then exit;
      end;
    end;
  end;

begin
  expression := aExpression.ToUpperInvariant;
  matches := 0;

  if (aArgumentCount <= 0) or expression.IsEmpty then
    raise EDataMappingError.CreateFmt(ERR_MISSING, [aExpression, aArgumentCount]);

  if aArgumentCount > 1 + ((expression.Length - 1) div 4) then
    raise EDataMappingError.CreateFmt(ERR_MISSING, [aExpression, aArgumentCount]);

  SetLength(path, aArgumentCount);

  Resolve(0, 0);

  case matches of
    0: raise EDataMappingError.CreateFmt(ERR_MISSING, [aExpression, aArgumentCount]);

    1: Result.Use(matched);
  else
    raise EDataMappingError.CreateFmt(ERR_AMBIGUOUS, [aExpression]);
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TEntitySchema.Populate(const aSource: TDataSet; const aTarget: IEntity);
const
  ERR_MISSING = 'Column "%s" is missing from the dataset';
  ERR_CONVERT = 'Cannot map column "%s" to property "%s" of type "%s"';
begin
  var entity := RequireEntity(aTarget);

  if not Assigned(aSource) then
    raise EDataMappingError.Create('Dataset is nil');

  if not aSource.Active then
    raise EDataMappingError.Create('Dataset is not active');

  if aSource.IsEmpty then
    raise EDataMappingError.Create('Dataset is empty');

  for var field in fFields do
  begin
    var sourceField := aSource.FindField(field.ColumnName);

    if not Assigned(sourceField) then
      raise EDataMappingError.CreateFmt(ERR_MISSING, [field.ColumnName]);

    var value := TValueInterop.ToValue(sourceField.Value, field.RttiProperty.PropertyType, vcmCoerce);

    if value.IsNone then
      raise EDataMappingError.CreateFmt(
        ERR_CONVERT, [field.ColumnName, field.PropertyName, field.RttiProperty.PropertyType.Name]);

    field.RttiProperty.SetValue(entity, value.Value);
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TEntitySchema.Bind(const aSource: IEntity; const aTarget: TFDParams);
const
  ERR_PARAM   = 'Parameter "%s" does not correspond to a mapped property';
  ERR_CONVERT = 'Cannot convert property "%s" to a database parameter';
begin
  var entity := RequireEntity(aSource);

  if not Assigned(aTarget) then
    raise EDataMappingError.Create('Parameter collection is nil');

  for var i := 0 to Pred(aTarget.Count) do
  begin
    var param := aTarget[i];
    var field := FindProperty(param.Name);

    if field.IsNone then
      raise EDataMappingError.CreateFmt(ERR_PARAM, [param.Name]);

    var value := TValueInterop.ToVariant(
      field.Value.RttiProperty.GetValue(entity));

    if value.IsNone then
      raise EDataMappingError.CreateFmt(
        ERR_CONVERT, [field.Value.PropertyName]);

    param.Value := value.Value;
  end;
end;

{ TDbSet }

{----------------------------------------------------------------------------------------------------------------------}
class constructor TDbSet<TService, T>.Create;
begin
  if not TReflection.Implements<T, TService> then
    raise EDataMappingError.CreateFmt(
      '%s does not implement the required service interface',
      [T.ClassName]);

  fSchema := TEntitySchema.Create(T);
end;

{----------------------------------------------------------------------------------------------------------------------}
class destructor TDbSet<TService, T>.Destroy;
begin
  fSchema.Free;
end;

{----------------------------------------------------------------------------------------------------------------------}
constructor TDbSet<TService, T>.Create(const aDb: IDataSessionManager);
begin
  inherited Create;

  if not Assigned(aDb) then
    raise EDataAccessError.Create('Session manager is nil');

  fDb := aDb;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDbSet<TService, T>.Schema: TEntitySchema;
begin
  Result := fSchema;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDbSet<TService, T>.TableName: string;
begin
  Result := fSchema.TableName;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDbSet<TService, T>.NewQuery(const aSql: string; const aArgs: array of Variant): TFDQuery;
const
  ERR_ARGS = 'Expected %d SQL parameters but received %d';
begin
  Result := fDb.CurrentSession.NewQuery;

  try
    Result.SQL.Text := aSql;

    if Result.Params.Count <> Length(aArgs) then
      raise EDataAccessError.CreateFmt(ERR_ARGS, [Result.Params.Count, Length(aArgs)]);

    for var i := 0 to High(aArgs) do
      Result.Params[i].Value := aArgs[i];
  except
    Result.Free;
    raise;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDbSet<TService, T>.ReadRows(const aSource: TDataSet): TSequence<TService>;
begin
  if not Assigned(aSource) then
    raise EDataMappingError.Create('Dataset is nil');

  if not aSource.Active then
    raise EDataMappingError.Create('Dataset is not active');

  var scope: TScope;

  var entities := scope.Owns(TList<TService>.Create);

  while not aSource.Eof do
  begin
    var entity: IEntity := TEntity(T.Create);

    fSchema.Populate(aSource, entity);

    var service := TReflection.Query<TService>(entity);

    if service.IsNone then
      raise EDataMappingError.Create('Entity does not implement the required service interface');

    entities.Add(service.Value);

    aSource.Next;
  end;

  Result.Use(entities.ToArray);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDbSet<TService, T>.ExecQuery(const aSql: string; const aArgs: array of Variant): TSequence<TService>;
begin
  var scope: TScope;

  var query := scope.Owns(NewQuery(aSql, aArgs));

  query.Open;

  Result := ReadRows(query);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDbSet<TService, T>.ExecScalar(const aSql: string; const aArgs: array of Variant): TOption<Variant>;
begin
  Result.SetNone;

  var scope: TScope;

  var query := scope.Owns(NewQuery(aSql, aArgs));

  query.Open;

  if not query.Eof then
    Result.SetSome(query.Fields[0].Value);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDbSet<TService, T>.ExecSQL(const aSql: string; const aArgs: array of Variant): integer;
begin
  var scope: TScope;

  var query := scope.Owns(NewQuery(aSql, aArgs));

  query.ExecSQL;

  Result := query.RowsAffected;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDbSet<TService, T>.ExecCount(const aSql: string; const aArgs: array of Variant): Int64;
begin
  var scalar := ExecScalar(aSql, aArgs);

  if scalar.IsNone then
    raise EDataAccessError.Create('Count returned no result');

  var value := TValueInterop.ToValue(scalar.Value, TypeInfo(Int64), vcmCoerce);

  if value.IsNone then
    raise EDataAccessError.Create('Invalid count result');

  Result := value.Value.AsInt64;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDbSet<TService, T>.SelectSQL(const aDialect: IDataDialect): string;
begin
  var columns := '';

  for var field in fSchema.Fields do
  begin
    if columns <> '' then
      columns := columns + ', ';

    columns := columns + aDialect.QuoteIdentifier(field.ColumnName);
  end;

  Result := 'SELECT ' + columns + ' FROM ' + aDialect.QuoteIdentifier(TableName);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDbSet<TService, T>.GetAll: TSequence<TService>;
begin
  Result := ExecQuery(SelectSQL(fDb.Dialect), []);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDbSet<TService, T>.GetById(const aId: Int64): TOption<TService>;
begin
  var dialect := fDb.Dialect;

  var sql := SelectSQL(dialect) + ' WHERE ' + dialect.QuoteIdentifier(fSchema.Identity.ColumnName) + ' = :Id';

  var rows := ExecQuery(sql, [aId]);

  if rows.Count > 1 then
    raise EDataAccessError.Create('Entity identity is not unique');

  Result := rows.ItemAt(0);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDbSet<TService, T>.Exists(const aId: Int64): boolean;
begin
  var dialect := fDb.Dialect;

  var sql := 'SELECT 1 FROM ' +
             dialect.QuoteIdentifier(TableName) +
             ' WHERE ' +
             dialect.QuoteIdentifier(fSchema.Identity.ColumnName) +
             ' = :Id';

  Result := ExecScalar(sql, [aId]).IsSome;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDbSet<TService, T>.Count: Int64;
begin
  var dialect := fDb.Dialect;

  Result := ExecCount('SELECT COUNT(*) FROM ' + dialect.QuoteIdentifier(TableName), []);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TDbSet<TService, T>.Insert(const aEntity: TService);
begin
  var scope: TScope;

  var entity: IEntity := aEntity;

  fSchema.RequireEntity(entity);

  if not entity.IsNew then
    raise EDataAccessError.Create('Cannot insert an existing entity');

  entity.Validate;

  var dialect := fDb.Dialect;

  var columns    := '';
  var parameters := '';

  for var field in fSchema.Fields do
  begin
    if field.IsIdentity then continue;

    if columns <> '' then
    begin
      columns    := columns + ', ';
      parameters := parameters + ', ';
    end;

    columns := columns + dialect.QuoteIdentifier(field.ColumnName);

    parameters := parameters + ':' + field.PropertyName;
  end;

  var query := scope.Owns(fDb.CurrentSession.NewQuery);

  query.SQL.Text := dialect.InsertSQL(
    dialect.QuoteIdentifier(TableName),
    columns,
    parameters,
    dialect.QuoteIdentifier(fSchema.Identity.ColumnName));

  fSchema.Bind(entity, query.Params);

  var id := dialect.ExecuteInsert(query);

  if id = 0 then
    raise EDataAccessError.Create('Insert returned an invalid identity');

  entity.Id := id;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TDbSet<TService, T>.Update(const aEntity: TService);
begin
  var scope: TScope;

  var entity: IEntity := aEntity;

  fSchema.RequireEntity(entity);

  if entity.IsNew then
    raise EDataAccessError.Create('Cannot update a new entity');

  entity.Validate;

  var dialect := fDb.Dialect;

  var assignments := '';

  for var field in fSchema.Fields do
  begin
    if field.IsIdentity then
      continue;

    if assignments <> '' then
      assignments := assignments + ', ';

    assignments := assignments +
      dialect.QuoteIdentifier(field.ColumnName) +
      ' = :' + field.PropertyName;
  end;

  // An identity-only entity has no fields to update.

  if assignments = '' then
  begin
    if not Exists(entity.Id) then
      raise EDataAccessError.Create('Entity does not exist');

    exit;
  end;

  var query := scope.Owns(fDb.CurrentSession.NewQuery);

  query.SQL.Text := 'UPDATE ' +
                    dialect.QuoteIdentifier(TableName) +
                    ' SET ' +
                    assignments +
                    ' WHERE ' +
                    dialect.QuoteIdentifier(fSchema.Identity.ColumnName) +
                    ' = :Id';

  fSchema.Bind(entity, query.Params);

  query.ExecSQL;

  if query.RowsAffected = 0 then
    raise EDataAccessError.Create('Entity does not exist');

  if query.RowsAffected > 1 then
    raise EDataAccessError.Create('Update affected multiple entities');
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TDbSet<TService, T>.Save(const aEntity: TService);
begin
  var entity: IEntity := aEntity;

  if not Assigned(entity) then
    raise EDataAccessError.Create('Entity is nil');

  if entity.IsNew then
    Insert(aEntity)
  else
    Update(aEntity);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TDbSet<TService, T>.Delete(const aId: Int64);
begin
  if aId = 0 then
    raise EDataAccessError.Create('Invalid entity identity');

  var dialect := fDb.Dialect;

  var sql := 'DELETE FROM ' +
             dialect.QuoteIdentifier(TableName) +
             ' WHERE ' +
              dialect.QuoteIdentifier(fSchema.Identity.ColumnName) +
             ' = :Id';

  if ExecSQL(sql, [aId]) > 1 then
    raise EDataAccessError.Create('Delete affected multiple entities');
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDbSet<TService, T>.BuildFinderPredicate(
  const aDialect: IDataDialect;
  const aFields: TSequence<TEntityField>;
  const aArgs: TArray<Variant>;
  out aParameters: TArray<Variant>): string;
const
  ERR_VALUE = 'Invalid finder argument for property "%s"';
begin
  Result := '';

  SetLength(aParameters, aFields.Count);

  var count := 0;

  for var i := 0 to Pred(aFields.Count) do
  begin
    var field := aFields[i];

    if Result <> '' then
      Result := Result + ' AND ';

    Result := Result + aDialect.QuoteIdentifier(field.ColumnName);

    if VarIsEmpty(aArgs[i]) then
      raise EDataMappingError.CreateFmt(ERR_VALUE, [field.PropertyName]);

    if VarIsNull(aArgs[i]) then
    begin
      Result := Result + ' IS NULL';
      continue;
    end;

    var value := TValueInterop.ToValue(aArgs[i], field.RttiProperty.PropertyType, vcmCoerce);

    if value.IsNone then
      raise EDataMappingError.CreateFmt(ERR_VALUE, [field.PropertyName]);

    var encoded := TValueInterop.ToVariant(value.Value);

    if encoded.IsNone then
      raise EDataMappingError.CreateFmt(ERR_VALUE, [field.PropertyName]);

    aParameters[count] := encoded.Value;

    Result := Result + ' = :p' + IntToStr(count);

    Inc(count);
  end;

  SetLength(aParameters, count);

  Result := ' WHERE ' + Result;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TDbSet<TService, T>.MethodMissing(const aInvocation: TDynamicInvocation): Variant;
begin
  if aInvocation.Hint <> ivMethod then
    exit(inherited MethodMissing(aInvocation));

  var name := aInvocation.Name.ToUpperInvariant;
  var prefix: string;

  if name.StartsWith('FINDBY') then
    prefix := 'FINDBY'
  else if name.StartsWith('COUNTBY') then
    prefix := 'COUNTBY'
  else if name.StartsWith('EXISTSBY') then
    prefix := 'EXISTSBY'
  else
    exit(inherited MethodMissing(aInvocation));

  var fields := fSchema.ResolveFinderFields(
    aInvocation.Name.Substring(prefix.Length),
    aInvocation.ArgCount);

  var dialect := fDb.Dialect;
  var parameters: TArray<Variant>;

  var predicate := BuildFinderPredicate(dialect, fields, aInvocation.Args, parameters);

  if prefix = 'FINDBY' then
  begin
    var rows := ExecQuery(SelectSQL(dialect) + predicate, parameters);

    var encoded := TValueInterop.ToVariant(TValue.From<TArray<TService>>(rows.ToArray));

    if encoded.IsNone then
      raise EDynamicError.Create('Cannot encode finder results');

    exit(encoded.Value);
  end;

  var fromClause := ' FROM ' + dialect.QuoteIdentifier(TableName) + predicate;

  if prefix = 'COUNTBY' then
    Result := ExecCount('SELECT COUNT(*)' + fromClause, parameters)
  else
    Result := ExecScalar('SELECT 1' + fromClause, parameters).IsSome;
end;

{ TEntityResolver }

{----------------------------------------------------------------------------------------------------------------------}
class function TEntityResolver.GetById<TEntityType, TResolver>(const aId: Int64): TOption<TEntityType>;
begin
  if aId < 1 then
  begin
    Result.SetNone;
    exit;
  end;

  var resolver := Container.Resolve<TResolver>;

  Result := resolver.GetById(aId);
end;

end.
