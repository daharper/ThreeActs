unit Aptus.Sqlite;

interface

uses
  System.SysUtils,
  FireDAC.Comp.Client,
  Aptus.Core,
  Aptus.Data;

type
  /// <summary>Selects how SQLite journals changes to the main database.</summary>
  TSqliteJournalMode = (
    jmUnchanged,
    jmDelete,
    jmTruncate,
    jmPersist,
    jmMemory,
    jmWal
  );

  /// <summary>Controls how often SQLite synchronises database writes with persistent storage.</summary>
  TSqliteSynchronous = (
    syFull,
    syNormal,
    syExtra
  );

  /// <summary>Specifies the database and connection settings to use when opening a SQLite session.</summary>
  TSqliteOptions = record
    /// <summary>The path or database name to open. It must not be blank.</summary>
    DatabasePath: string;

    /// <summary>The number of milliseconds to wait for a database lock. Zero disables waiting.</summary>
    BusyTimeoutMs: integer;

    /// <summary>Determines whether the connection enforces foreign key constraints.</summary>
    ForeignKeys: boolean;

    /// <summary>The journal mode to request. Use jmUnchanged to keep the database's current mode.</summary>
    JournalMode: TSqliteJournalMode;

    /// <summary>The level of write synchronisation to use for the main database.</summary>
    Synchronous: TSqliteSynchronous;

    /// <summary>Checks that the database path and lock timeout are valid.</summary>
    /// <exception cref="EDataAccessError">The path is blank or the timeout is negative.</exception>
    procedure Validate;

    /// <summary>
    ///   Returns settings for the supplied database with a five-second lock timeout and foreign keys enabled.
    /// </summary>
    /// <param name="aDatabasePath">The path or database name to open.</param>
    /// <remarks>Full write synchronisation is enabled and the existing journal mode is preserved.</remarks>
    class function Defaults(const aDatabasePath: string): TSqliteOptions; static;
  end;

  /// <summary>Provides the SQLite settings associated with a named database context.</summary>
  ISqliteContext = interface(IDataContext)
    ['{F03FB9D8-8B09-4C82-A406-8BDA78CB479A}']

    /// <summary>Returns a copy of the connection settings for this context.</summary>
    function Options: TSqliteOptions;
  end;

  /// <summary>Associates a name with validated SQLite settings for opening connections and sessions.</summary>
  TSqliteContext = class(TTransient, IDataContext, ISqliteContext)
  private
    fName: string;
    fOptions: TSqliteOptions;
  public
    /// <summary>Returns the name assigned to this database context.</summary>
    function Name: string;

    /// <summary>Returns a copy of the connection settings. Changing the copy leaves the context unchanged.</summary>
    function Options: TSqliteOptions;

    /// <summary>Returns the provider identifier 'sqlite' used to match this context to a provider.</summary>
    function ProviderId: string;

    /// <summary>Creates a named SQLite context after validating its connection settings.</summary>
    /// <param name="aOptions">The settings to use when opening the database.</param>
    /// <param name="aName">A nonblank context name. Defaults to 'default'.</param>
    /// <exception cref="EDataAccessError">
    ///   The name or database path is blank, or the lock timeout is negative.
    /// </exception>
    constructor Create(
      const aOptions: TSqliteOptions;
      const aName: string = 'default');
  end;

  /// <summary>Opens SQLite sessions and supplies SQLite-specific SQL for quoting names and inserting rows.</summary>
  TSqliteProvider = class(TTransient, IDataProvider, IDataDialect)
  private
    procedure ApplyPolicy(const aConnection: TFDConnection; const aOptions: TSqliteOptions);
  public
    /// <summary>Applies the context settings to a closed FireDAC connection and opens it.</summary>
    /// <param name="aContext">The SQLite context that supplies the connection settings.</param>
    /// <param name="aConnection">A closed connection owned by the caller.</param>
    /// <exception cref="EDataAccessError">
    ///   The context or settings are invalid, the connection is nil or open, or SQLite rejects the journal
    ///   mode.
    /// </exception>
    /// <remarks>This replaces the existing connection definition and parameters.</remarks>
    procedure ConfigureConnection(const aContext: IDataContext; const aConnection: TFDConnection);

    /// <summary>
    ///   Executes an insert that returns one generated identity and closes the query after reading it.
    /// </summary>
    /// <param name="aQuery">The insert query with its parameters assigned and a RETURNING clause.</param>
    /// <exception cref="EDataAccessError">The insert returns no row, a null identity or more than one row.</exception>
    function ExecuteInsert(const aQuery: TFDQuery): Int64;

    /// <summary>Builds a SQLite insert statement that returns the generated identity.</summary>
    /// <param name="aQuotedTable">The quoted table name.</param>
    /// <param name="aQuotedColumns">
    ///   Comma-separated quoted column names, or an empty string to use DEFAULT VALUES.
    /// </param>
    /// <param name="aParameters">
    ///   The parameter placeholders in column order. Ignored when the column list is empty.
    /// </param>
    /// <param name="aQuotedIdentity">The quoted name of the identity column to return.</param>
    function InsertSQL(
      const aQuotedTable: string;
      const aQuotedColumns: string;
      const aParameters: string;
      const aQuotedIdentity: string): string;

    /// <summary>Opens a SQLite session that owns its database connection.</summary>
    /// <param name="aContext">The SQLite context that identifies the database and its connection settings.</param>
    /// <exception cref="EArgumentNilException">The context is nil.</exception>
    /// <exception cref="EDataSessionError">
    ///   The provider identifier does not match or the connection remains closed.
    /// </exception>
    /// <exception cref="EDataAccessError">
    ///   The context lacks SQLite settings, the settings are invalid or SQLite rejects the journal mode.
    /// </exception>
    function OpenSession(const aContext: IDataContext): IDataSession;

    /// <summary>Returns the identifier 'sqlite' used to match this provider to a database context.</summary>
    function ProviderId: string;

    /// <summary>Quotes a single SQLite identifier with backticks and escapes any embedded backticks.</summary>
    /// <param name="aName">One unquoted table or column name.</param>
    /// <exception cref="EDataAccessError">The name is blank or contains a null character.</exception>
    function QuoteIdentifier(const aName: string): string;
  end;

  /// <summary>Tracks the application schema version in the main SQLite database's user_version setting.</summary>
  TSqliteSchemaVersionStore = class(TTransient, IDataSchemaVersionStore)
  private
    function ConnectionOf(const aSession: IDataSession): TFDConnection;
  public
    /// <summary>Returns the application schema version recorded in the main database.</summary>
    /// <param name="aSession">An open SQLite session for the database to inspect.</param>
    /// <exception cref="EDataAccessError">
    ///   The session is nil, uses another provider or reports a version outside the nonnegative Integer
    ///   range.
    /// </exception>
    function GetVersion(const aSession: IDataSession): integer;

    /// <summary>Records the application schema version in the main database.</summary>
    /// <param name="aSession">An open SQLite session for the database to update.</param>
    /// <param name="aVersion">The nonnegative schema version to record.</param>
    /// <exception cref="EDataAccessError">
    ///   The session is nil, uses another provider or the version is negative.
    /// </exception>
    procedure SetVersion(
      const aSession: IDataSession;
      const aVersion: integer);
  end;

implementation

uses
  System.Variants,
  FireDAC.Stan.Def,
  FireDAC.Stan.Async,
  {$IFNDEF APTUS_SQLITE_DYNAMIC}
  FireDAC.Phys.SQLiteWrapper.Stat,
  {$ENDIF}
  FireDAC.Phys.SQLite,
  FireDAC.Stan.Option;

const
  CProviderId = 'sqlite';

{----------------------------------------------------------------------------------------------------------------------}
class function TSqliteOptions.Defaults(const aDatabasePath: string): TSqliteOptions;
begin
  Result.DatabasePath  := aDatabasePath;
  Result.BusyTimeoutMs := 5000;
  Result.ForeignKeys   := true;
  Result.JournalMode   := jmUnchanged;
  Result.Synchronous   := syFull;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TSqliteOptions.Validate;
begin
  if DatabasePath.Trim.IsEmpty then
    raise EDataAccessError.Create('SQLite database path is required');

  if BusyTimeoutMs < 0 then
    raise EDataAccessError.Create('SQLite busy timeout cannot be negative');
end;

{----------------------------------------------------------------------------------------------------------------------}
constructor TSqliteContext.Create(const aOptions: TSqliteOptions; const aName: string);
begin
  inherited Create;

  aOptions.Validate;

  if aName.Trim.IsEmpty then
    raise EDataAccessError.Create('SQLite context name is required');

  fName    := aName;
  fOptions := aOptions;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TSqliteContext.Name: string;
begin
  Result := fName;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TSqliteContext.Options: TSqliteOptions;
begin
  Result := fOptions;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TSqliteContext.ProviderId: string;
begin
  Result := CProviderId;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TSqliteProvider.ProviderId: string;
begin
  Result := CProviderId;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TSqliteProvider.ApplyPolicy(const aConnection: TFDConnection; const aOptions: TSqliteOptions);
const
  ERR_MODE = 'Cannot set SQLite journal mode to "%s"; actual mode is "%s"';

  JOURNAL_MODES: array[TSqliteJournalMode] of string = ('', 'DELETE', 'TRUNCATE', 'PERSIST', 'MEMORY', 'WAL');

  SYNC_MODES: array[TSqliteSynchronous] of string = ('FULL', 'NORMAL', 'EXTRA');
begin
  if aOptions.JournalMode <> jmUnchanged then
  begin
    var requested := JOURNAL_MODES[aOptions.JournalMode];

    var actual := VarToStr(aConnection.ExecSQLScalar('PRAGMA main.journal_mode = ' + requested));

    if not SameText(requested, actual) then
      raise EDataAccessError.CreateFmt(ERR_MODE, [requested, actual]);
  end;

  aConnection.ExecSQL('PRAGMA main.synchronous = ' + SYNC_MODES[aOptions.Synchronous]);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TSqliteProvider.ConfigureConnection(const aContext: IDataContext; const aConnection: TFDConnection);
begin
  var context: ISqliteContext;

  if not Supports(aContext, ISqliteContext, context) then
    raise EDataAccessError.Create('Expected a SQLite context');

  if not Assigned(aConnection) then
    raise EDataAccessError.Create('Connection is nil');

  if aConnection.Connected then
    raise EDataAccessError.Create('Connection is already open');

  var options := context.Options;

  options.Validate;

  aConnection.ConnectionDefName := '';
  aConnection.Params.Clear;

  aConnection.LoginPrompt := false;

  aConnection.Params.Values['DriverID']    := 'SQLite';
  aConnection.Params.Values['Database']    := options.DatabasePath;
  aConnection.Params.Values['BusyTimeout'] := IntToStr(options.BusyTimeoutMs);
  aConnection.Params.Values['ForeignKeys'] := if options.ForeignKeys then 'On' else 'Off';
  aConnection.Params.Values['LockingMode'] := 'Normal';
  aConnection.Params.Values['SharedCache'] := 'False';
  aConnection.Params.Values['Synchronous'] := 'Full';

  aConnection.UpdateOptions.LockWait     := true;
  aConnection.TxOptions.DisconnectAction := xdRollback;

  try
    aConnection.Connected := true;

    ApplyPolicy(aConnection, options);
  except
    try
      aConnection.Connected := false;
    except
      on E: Exception do
        try
          Error.Notify(E);
        except
          // Preserve the original exception.
        end;
    end;

    raise;
  end;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TSqliteProvider.OpenSession(const aContext: IDataContext): IDataSession;
begin
  Result := TDataSession.Create(aContext, Self);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TSqliteProvider.QuoteIdentifier(const aName: string): string;
begin
  if aName.Trim.IsEmpty or (Pos(#0, aName) > 0) then
    raise EDataAccessError.Create('Invalid SQLite identifier');

  Result := '`' + StringReplace(aName, '`', '``', [rfReplaceAll]) + '`';
end;
{----------------------------------------------------------------------------------------------------------------------}
function TSqliteProvider.InsertSQL(
  const aQuotedTable: string;
  const aQuotedColumns: string;
  const aParameters: string;
  const aQuotedIdentity: string): string;
begin
  Result := 'INSERT INTO ' + aQuotedTable;

  if aQuotedColumns = '' then
    Result := Result + ' DEFAULT VALUES'
  else
    Result := Result + ' (' + aQuotedColumns + ')' + ' VALUES (' + aParameters + ')';

  Result := Result + ' RETURNING ' + aQuotedIdentity;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TSqliteProvider.ExecuteInsert(const aQuery: TFDQuery): Int64;
begin
  aQuery.Open;
  try
    if aQuery.Eof then
      raise EDataAccessError.Create('Insert returned no identity');

    if aQuery.Fields[0].IsNull then
      raise EDataAccessError.Create('Insert returned a null identity');

    Result := aQuery.Fields[0].AsLargeInt;

    aQuery.Next;

    if not aQuery.Eof then
      raise EDataAccessError.Create('Insert returned multiple identities');
  finally
    aQuery.Close;
  end;
end;

{ TSqliteSchemaVersionStore }

{----------------------------------------------------------------------------------------------------------------------}
function TSqliteSchemaVersionStore.ConnectionOf(const aSession: IDataSession): TFDConnection;
begin
  if not Assigned(aSession) then
    raise EDataAccessError.Create('Session is nil');

  if not SameText(aSession.Context.ProviderId, CProviderId) then
    raise EDataAccessError.Create('Expected a SQLite session');

  Result := aSession.Connection;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TSqliteSchemaVersionStore.GetVersion(const aSession: IDataSession): integer;
begin
  var version := Int64(ConnectionOf(aSession).ExecSQLScalar('PRAGMA main.user_version'));

  if (version < 0) or (version > High(integer)) then
    raise EDataAccessError.Create('Invalid SQLite schema version');

  Result := integer(version);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TSqliteSchemaVersionStore.SetVersion(const aSession: IDataSession; const aVersion: integer);
begin
  if aVersion < 0 then
    raise EDataAccessError.Create('Schema version cannot be negative');

  ConnectionOf(aSession).ExecSQL('PRAGMA main.user_version = ' + IntToStr(aVersion));
end;

end.
