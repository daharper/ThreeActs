unit Domain.Orders;

interface

uses
  Aptus.Core,
  Aptus.Collections.Core,
  Aptus.Data;

type
  TOrderStatus = (
    osOutstanding,
    osPaid,
    osCancelled
  );

  ICustomer = interface(IEntity)
    ['{8DD3036E-EF91-485A-A90D-EAA0529A5AF2}']

    function GetName: string;
    procedure SetName(const aValue: string);

    property Name: string read GetName write SetName;
  end;

  IOrder = interface(IEntity)
    ['{77179CD5-21C1-4AC3-9290-B816D32F2A87}']

    function GetCustomerId: Int64;
    function GetOrderDate: TDateTime;
    function GetDueDate: TDateTime;
    function GetTotal: Currency;
    function GetTotalPence: integer;
    function GetStatus: TOrderStatus;
    function GetStatusText: string;
    function GetCustomer: ICustomer;

    procedure SetCustomerId(const aValue: Int64);
    procedure SetOrderDate(const aValue: TDateTime);
    procedure SetDueDate(const aValue: TDateTime);
    procedure SetTotal(const aValue: currency);
    procedure SetTotalPence(const aValue: integer);
    procedure SetStatus(const aValue: TOrderStatus);
    procedure SetStatusText(const aValue: string);
    procedure SetCustomer(const aValue: ICustomer);

    property CustomerId: Int64 read GetCustomerId write SetCustomerId;
    property OrderDate: TDateTime read GetOrderDate write SetOrderDate;
    property DueDate: TDateTime read GetDueDate write SetDueDate;
    property Total: currency read GetTotal write SetTotal;
    property TotalPence: integer read GetTotalPence write SetTotalPence;
    property Status: TOrderStatus read GetStatus write SetStatus;
    property StatusText: string read GetStatusText write SetStatusText;
    property Customer: ICustomer read GetCustomer write SetCustomer;
  end;

  [Table('Customers')]
  TCustomer = class(TEntity, ICustomer)
  private
    fName: string;

    function GetName: string;
    procedure SetName(const aValue: string);
  public
    property Name: string read GetName write SetName;
  end;

  [Table('Orders')]
  TOrder = class(TEntity, IOrder)
  private
    fCustomerId: Int64;
    fOrderDate: TDateTime;
    fDueDate: TDateTime;
    fTotalPence: integer;
    fStatus: TOrderStatus;
    fCustomer: ICustomer;

    function GetCustomerId: Int64;
    function GetOrderDate: TDateTime;
    function GetDueDate: TDateTime;
    function GetTotal: Currency;
    function GetTotalPence: integer;
    function GetStatus: TOrderStatus;
    function GetStatusText: string;
    function GetCustomer: ICustomer;

    procedure SetCustomerId(const aValue: Int64);
    procedure SetOrderDate(const aValue: TDateTime);
    procedure SetDueDate(const aValue: TDateTime);
    procedure SetTotal(const aValue: currency);
    procedure SetTotalPence(const aValue: integer);
    procedure SetStatus(const aValue: TOrderStatus);
    procedure SetStatusText(const aValue: string);
    procedure SetCustomer(const aValue: ICustomer);
  public
    property CustomerId: Int64 read GetCustomerId write SetCustomerId;
    property OrderDate: TDateTime read GetOrderDate write SetOrderDate;
    property DueDate: TDateTime read GetDueDate write SetDueDate;
    property TotalPence: integer read GetTotalPence write SetTotalPence;

    [Column('Status')]
    property StatusText: string read GetStatusText write SetStatusText;

    [Column(fmIgnore)]
    property Status: TOrderStatus read GetStatus write SetStatus;

    [Column(fmIgnore)]
    property Customer: ICustomer read GetCustomer write SetCustomer;

    [Column(fmIgnore)]
    property Total: currency read GetTotal write SetTotal;
  end;

  ICustomerDbSet = interface(IDbSet<ICustomer>)
    ['{E729A5DF-B8E8-42D5-A89B-1A7A33D8CC40}']
  end;

  IOrderDbSet = interface(IDbSet<IOrder>)
    ['{A4F985F2-3D74-45D2-8031-357B270A6437}']
  end;

  ICustomerResolver = interface(IEntityResolver<ICustomer>)
    ['{BE66E25C-9FD5-40E1-B6E1-94310310032E}']
  end;

  IOrderResolver = interface(IEntityResolver<IOrder>)
    ['{21D69C3E-4554-4F2E-8619-8F092C244B60}']
  end;

  IOrderRepository = interface
    ['{693ACDAF-CC04-47B0-B492-22849ECB74A1}']
    function Orders: TSpan<IOrder>;
    function Customers: TSpan<ICustomer>;
  end;

  { Resolvers }

  function ResolveCustomer(const aId: Int64): TOption<ICustomer>; inline;
  function ResolveOrder(const aId: Int64): TOption<IOrder>; inline;

implementation

uses
  Aptus.Container;

{ Resolvers }

{----------------------------------------------------------------------------------------------------------------------}
function ResolveCustomer(const aId: Int64): TOption<ICustomer>;
begin
  Result := TEntityResolver.GetById<ICustomer, ICustomerResolver>(aId);
end;

{----------------------------------------------------------------------------------------------------------------------}
function ResolveOrder(const aId: Int64): TOption<IOrder>;
begin
  Result := TEntityResolver.GetById<IOrder, IOrderResolver>(aId);
end;

{ TCustomer }

{----------------------------------------------------------------------------------------------------------------------}
function TCustomer.GetName: string;
begin
  Result := fName;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TCustomer.SetName(const aValue: string);
begin
  fName := aValue;
end;

{ TOrder }

{----------------------------------------------------------------------------------------------------------------------}
function TOrder.GetCustomer: ICustomer;
begin
  if Assigned(fCustomer) then exit(fCustomer);

  fCustomer := ResolveCustomer(fCustomerId).OrElse(nil);

  Result := fCustomer;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrder.GetCustomerId: Int64;
begin
  Result := fCustomerId;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrder.GetDueDate: TDateTime;
begin
  Result := fDueDate;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrder.GetOrderDate: TDateTime;
begin
  Result := fOrderDate;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrder.GetStatus: TOrderStatus;
begin
  Result := fStatus;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrder.GetStatusText: string;
begin
  Result := Select<string>
    .By(fStatus = osOutstanding, 'Outstanding')
    .By(fStatus = osPaid, 'Paid')
    .By(fStatus = osCancelled, 'Cancelled')
    .Throw('Unknown status.');
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrder.GetTotal: Currency;
begin
   Result := fTotalPence / 100;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrder.GetTotalPence: integer;
begin
  Result := fTotalPence;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TOrder.SetCustomer(const aValue: ICustomer);
begin
  fCustomer := aValue;

//  if Assigned(aValue) then
//    fCustomerId := aValue.Id
//  else
//    fCustomerId := 0;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TOrder.SetCustomerId(const aValue: Int64);
begin
  if fCustomerId = aValue then exit;

  fCustomerId := aValue;
  fCustomer := nil;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TOrder.SetDueDate(const aValue: TDateTime);
begin
  fDueDate := aValue;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TOrder.SetOrderDate(const aValue: TDateTime);
begin
  fOrderDate := aValue;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TOrder.SetStatus(const aValue: TOrderStatus);
begin
  fStatus := aValue;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TOrder.SetStatusText(const aValue: string);
begin
  fStatus := MatchText<TOrderStatus>.Given(aValue)
    .By('Outstanding', osOutstanding)
    .By('Paid', osPaid)
    .By('Cancelled', osCancelled)
    .Throw('Unknown status: ' + aValue);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TOrder.SetTotal(const aValue: currency);
begin
  fTotalPence := Round(aValue * 100);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TOrder.SetTotalPence(const aValue: integer);
begin
  fTotalPence := aValue;
end;

end.
