unit Infrastructure.Repositories;

interface

uses
  Aptus.Core,
  Aptus.Collections.Core,
  Aptus.Data,
  Domain.Orders;

type
  TCustomerDbSet = class(TDbSet<ICustomer, TCustomer>, ICustomerDbSet)
  public
    constructor Create(const aDb: IDataSessionManager);
  end;

  TOrderDbSet = class(TDbSet<IOrder, TOrder>, IOrderDbSet)
  public
    constructor Create(const aDb: IDataSessionManager);
  end;

  TOrderRepository = class(TSingleton, IOrderRepository, ICustomerResolver, IOrderResolver)
  private
    fOrders: TSequence<IOrder>;
    fCustomers: TSequence<ICustomer>;
  public
    function Orders: TSpan<IOrder>;
    function Customers: TSpan<ICustomer>;

    function ICustomerResolver.GetById = GetCustomerById;
    function IOrderResolver.GetById = GetOrderById;

    function GetCustomerById(const aId: Int64): TOption<ICustomer>;
    function GetOrderById(const aId: Int64): TOption<IOrder>;

    constructor Create(const aCustomerSet: ICustomerDbSet; const aOrderSet: IOrderDbSet);
  end;

implementation

uses
  System.Generics.Collections;

{ TCustomerDbSet }

{----------------------------------------------------------------------------------------------------------------------}
constructor TCustomerDbSet.Create(const aDb: IDataSessionManager);
begin
  inherited Create(aDb);
end;

{ TOrderDbSet }

{----------------------------------------------------------------------------------------------------------------------}
constructor TOrderDbSet.Create(const aDb: IDataSessionManager);
begin
  inherited Create(aDb);
end;

{ TOrderRepository }

{----------------------------------------------------------------------------------------------------------------------}
constructor TOrderRepository.Create(const aCustomerSet: ICustomerDbSet; const aOrderSet: IOrderDbSet);
var
  scope: TScope;
begin
  fCustomers := aCustomerSet.GetAll;
  fOrders    := aOrderSet.GetAll;

  var map := scope.Owns(TDictionary<integer, ICustomer>.Create);

  for var customer in fCustomers do
    map.Add(customer.Id, customer);

  for var order in fOrders do
    order.Customer := map[order.CustomerId];
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrderRepository.Customers: TSpan<ICustomer>;
begin
  Result := fCustomers;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrderRepository.Orders: TSpan<IOrder>;
begin
  Result := fOrders;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrderRepository.GetCustomerById(const aId: Int64): TOption<ICustomer>;
begin
  Result := fCustomers.Find(
    function(const c: ICustomer): boolean
    begin
      Result := c.Id = aId;
    end);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrderRepository.GetOrderById(const aId: Int64): TOption<IOrder>;
begin
  Result := fOrders.Find(
    function(const o: IOrder): boolean
    begin
      Result := o.Id = aId;
    end);
end;

end.
