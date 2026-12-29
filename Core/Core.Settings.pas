unit Core.Settings;

interface

uses
  Aptus.Core;

type
  TDatabaseSettings = class
  private
    fProvider: string;
    fName: string;
    fBusyTimeoutMs: integer;
    fForeignKeys: string;
    fJournalMode: string;
    fSynchronous: string;
  public
    property Provider: string read fProvider write fProvider;
    property Name: string read fName write fName;
    property BusyTimeoutMs: integer read fBusyTimeoutMs write fBusyTimeoutMs;
    property ForeignKeys: string read fForeignKeys write fForeignKeys;
    property JournalMode: string read fJournalMode write fJournalMode;
    property Synchronous: string read fSynchronous write fSynchronous;

    constructor Create;
  end;

  ISettings = interface(IInterface)
    ['{7AF623E1-2439-4320-9A5C-18F36E5DBFB3}']

    function GetDatabase: TDatabaseSettings;
    function StartupPath: string;
    function SettingsPath: string;

    property Database: TDatabaseSettings read GetDatabase;
  end;

  TSettings = class(TTransient, ISettings)
  private
    fDatabase: TDatabaseSettings;

    class var
      fStartupPath: string;
      fSettingsPath: string;

    function GetDatabase: TDatabaseSettings;
  public
    property Database: TDatabaseSettings read GetDatabase;

    function StartupPath: string;
    function SettingsPath: string;

    constructor Create;
    destructor Destroy; override;

    class function Load: ISettings;
    class constructor Create;
  end;

implementation

uses
  System.SysUtils,
  System.IOUtils,
  Aptus.Application,
  Aptus.Xml;

{ TDatabaseSettings }

{----------------------------------------------------------------------------------------------------------------------}
constructor TDatabaseSettings.Create;
begin
  inherited Create;

  fProvider      := 'Sqlite';
  fBusyTimeoutMs := 5000;
  fForeignKeys   := 'on';
  fJournalMode   := 'wal';
  fSynchronous   := 'normal';
end;

{ TSettings }

{----------------------------------------------------------------------------------------------------------------------}
constructor TSettings.Create;
begin
  inherited Create;

  fDatabase := TDatabaseSettings.Create;
end;

{----------------------------------------------------------------------------------------------------------------------}
class constructor TSettings.Create;
begin
  fStartupPath  := ExtractFilePath(ExpandFileName(ParamStr(0)));
  fSettingsPath := TPath.Combine(fStartupPath, 'Settings.xml');
end;

{----------------------------------------------------------------------------------------------------------------------}
destructor TSettings.Destroy;
begin
  fDatabase.Free;

  inherited;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TSettings.GetDatabase: TDatabaseSettings;
begin
  Result := fDatabase;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TSettings.SettingsPath: string;
begin
  Result := fSettingsPath;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TSettings.StartupPath: string;
begin
  Result := fStartupPath;
end;

{----------------------------------------------------------------------------------------------------------------------}
class function TSettings.Load: ISettings;
begin
  var text := TFile.ReadAllText(fSettingsPath, TEncoding.UTF8);
  var xml  := TXml.Parse(text);

  if xml.IsErr then
    raise EApplicationError.CreateFmt('Unable to load settings "%s": %s', [fSettingsPath, xml.Error]);

  var target := TSettings.Create;
  var settings: ISettings := target;

  TXml.ToObject(xml.Value, target);

  if settings.Database.Name.Trim.IsEmpty then
    raise EApplicationError.Create('Database name is required');

  Result := settings;
end;

end.
