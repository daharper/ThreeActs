unit Infrastructure.Migrations;

interface

uses
  Aptus.Core,
  Aptus.Data;

type
  TMigrationRegistry = class(TTransient, IMigrationRegistry)
  public
    procedure Configure(const aManager: IMigrationManager);
  end;

  TCreateTablesMigration = class(TMigration)
  public
    procedure Execute(const aDb: IDataSessionManager); override;
  end;

  TSeedDataMigration = class(TMigration)
  public
    procedure Execute(const aDb: IDataSessionManager); override;
  end;

implementation

{ TMigrationRegistry }

{----------------------------------------------------------------------------------------------------------------------}
procedure TMigrationRegistry.Configure(const aManager: IMigrationManager);
begin
  aManager.Add(1, 1, TCreateTablesMigration, 'Create tables');
  aManager.Add(1, 2, TSeedDataMigration, 'Seed customers and orders');
end;

{ TCreateGameTableMigration }

{----------------------------------------------------------------------------------------------------------------------}
procedure TCreateTablesMigration.Execute(const aDb: IDataSessionManager);
const
  SQL = '''
         CREATE TABLE Customers (
            Id INTEGER PRIMARY KEY,
            Name TEXT NOT NULL
         );

         CREATE TABLE Orders (
            Id INTEGER PRIMARY KEY,
            CustomerId INTEGER NOT NULL,
            OrderDate DATE NOT NULL,
            DueDate DATE NOT NULL,
            TotalPence INTEGER NOT NULL CHECK (TotalPence >= 0),
            Status TEXT NOT NULL
              CHECK (Status IN ('Outstanding', 'Paid', 'Cancelled')),
            FOREIGN KEY (CustomerId) REFERENCES Customers(Id),
            CHECK (DueDate >= OrderDate)
          );

          CREATE INDEX IX_Orders_CustomerId
            ON Orders(CustomerId);
        ''';
begin
  inherited;

  aDb.CurrentSession.Connection.ExecSQL(SQL);
end;

{ TSeedDataMigration }

{----------------------------------------------------------------------------------------------------------------------}
procedure TSeedDataMigration.Execute(const aDb: IDataSessionManager);
  const
    SQL = '''
      INSERT INTO Customers (Id, Name) VALUES
        (1, 'Northstar Supplies'),
        (2, 'Westmoor Engineering'),
        (3, 'Ashford Retail'),
        (4, 'Cedar Office Solutions'),
        (5, 'Harbour Logistics'),
        (6, 'Brookfield Services');

      INSERT INTO Orders (Id, CustomerId, OrderDate, DueDate, TotalPence, Status) VALUES
        ( 1, 1, '2026-12-01', '2026-12-15',  45000, 'Outstanding'),
        ( 2, 1, '2026-12-05', '2027-01-05', 175000, 'Outstanding'),
        ( 3, 2, '2026-11-20', '2026-12-20', 260000, 'Paid'),
        ( 4, 2, '2026-12-10', '2026-12-31',  78000, 'Outstanding'),
        ( 5, 3, '2026-11-15', '2026-12-15', 125000, 'Cancelled'),
        ( 6, 3, '2026-12-01', '2026-12-28', 100000, 'Outstanding'),
        ( 7, 4, '2026-12-03', '2026-12-22', 245000, 'Outstanding'),
        ( 8, 4, '2026-12-05', '2027-01-04',  32500, 'Paid'),
        ( 9, 5, '2026-12-08', '2027-01-07',  99999, 'Outstanding'),
        (10, 5, '2026-11-30', '2026-12-21',  68500, 'Outstanding'),
        (11, 6, '2026-12-09', '2027-01-09', 310000, 'Cancelled'),
        (12, 6, '2026-12-12', '2027-01-12', 145000, 'Outstanding'),
        (13, 2, '2026-12-14', '2026-12-28',  22000, 'Outstanding'),
        (14, 4, '2026-12-02', '2026-12-27', 100000, 'Outstanding');
      ''';
begin
  inherited;

  aDb.CurrentSession.Connection.ExecSQL(SQL);
end;

end.
