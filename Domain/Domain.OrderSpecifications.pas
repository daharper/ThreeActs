unit Domain.OrderSpecifications;

interface

uses
  Aptus.Specifications,
  Domain.Orders;

type
  TOrderStatusSpec = class(TSpecification<IOrder>)
  private
    fStatus: TOrderStatus;
  public
    constructor Create(const aStatus: TOrderStatus);
    function IsSatisfiedBy(const aCandidate: IOrder): boolean; override;
  end;

  TOrderDueBeforeSpec = class(TSpecification<IOrder>)
  private
    fDate: TDateTime;
  public
    constructor Create(const aDate: TDateTime);
    function IsSatisfiedBy(const aCandidate: IOrder): boolean; override;
  end;

  TOrderTotalAtLeastSpec = class(TSpecification<IOrder>)
  private
    fTotal: Currency;
  public
    constructor Create(const aTotal: Currency);
    function IsSatisfiedBy(const aCandidate: IOrder): boolean; override;
  end;

  TOrderCustomerSpec = class(TSpecification<IOrder>)
  private
    fCustomerId: Int64;
  public
    constructor Create(const aCustomerId: Int64);
    function IsSatisfiedBy(const aCandidate: IOrder): boolean; override;
  end;

implementation

{ TOrderStatusSpec }

{----------------------------------------------------------------------------------------------------------------------}
constructor TOrderStatusSpec.Create(const aStatus: TOrderStatus);
begin
  inherited Create;
  fStatus := aStatus;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrderStatusSpec.IsSatisfiedBy(const aCandidate: IOrder): boolean;
begin
  Result := aCandidate.Status = fStatus;
end;

{ TOrderDueBeforeSpec }

{----------------------------------------------------------------------------------------------------------------------}
constructor TOrderDueBeforeSpec.Create(const aDate: TDateTime);
begin
  inherited Create;
  fDate := aDate;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrderDueBeforeSpec.IsSatisfiedBy(const aCandidate: IOrder): boolean;
begin
  Result := aCandidate.DueDate < fDate;
end;

{ TOrderTotalAtLeastSpec }

{----------------------------------------------------------------------------------------------------------------------}
constructor TOrderTotalAtLeastSpec.Create(const aTotal: Currency);
begin
  inherited Create;
  fTotal := aTotal;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrderTotalAtLeastSpec.IsSatisfiedBy(const aCandidate: IOrder): boolean;
begin
  Result := aCandidate.Total >= fTotal;
end;

{ TOrderCustomerSpec }

{----------------------------------------------------------------------------------------------------------------------}
constructor TOrderCustomerSpec.Create(const aCustomerId: Int64);
begin
  inherited Create;
  fCustomerId := aCustomerId;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrderCustomerSpec.IsSatisfiedBy(const aCandidate: IOrder): boolean;
begin
  Result := aCandidate.CustomerId = fCustomerId;
end;

end.
