unit App.Orders;

interface

uses
  Aptus.Core,
  Aptus.Specifications,
  Aptus.Collections.Core,
  Domain.Orders,
  Domain.OrderSpecifications;

type
  IOrderService = interface
    ['{46AB5A19-2334-40B3-957C-D874A6B55C82}']

    function AllOrders: TSequence<IOrder>;
    function OutstandingOrders: TSequence<IOrder>;
    function OverdueOrders(const aDate: TDateTime): TSequence<IOrder>;
    function HighValueOrders(const aTotal: Currency): TSequence<IOrder>;
    function PriorityOrders(const aDate: TDateTime; const aTotal: Currency): TSequence<IOrder>;
  end;

  TOrderService = class(TTransient, IOrderService)
  private
    fRepo: IOrderRepository;

    function SelectOrders(const aSpec: ISpecification<IOrder>): TSequence<IOrder>;
  public
    constructor Create(const aRepository: IOrderRepository);

    function AllOrders: TSequence<IOrder>;
    function OutstandingOrders: TSequence<IOrder>;
    function OverdueOrders(const aDate: TDateTime): TSequence<IOrder>;
    function HighValueOrders(const aTotal: Currency): TSequence<IOrder>;
    function PriorityOrders(const aDate: TDateTime; const aTotal: Currency): TSequence<IOrder>;
  end;

implementation

{----------------------------------------------------------------------------------------------------------------------}
constructor TOrderService.Create(const aRepository: IOrderRepository);
begin
  inherited Create;
  fRepo := aRepository;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrderService.SelectOrders(const aSpec: ISpecification<IOrder>): TSequence<IOrder>;
begin
  var orders := fRepo.Orders;

  Result := orders.Select(aSpec.ToPredicate);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrderService.AllOrders: TSequence<IOrder>;
begin
  var orders := fRepo.Orders;
  Result := orders;
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrderService.OutstandingOrders: TSequence<IOrder>;
begin
  Result := SelectOrders(TOrderStatusSpec.Create(osOutstanding));
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrderService.OverdueOrders(const aDate: TDateTime): TSequence<IOrder>;
begin
  var spec := TOrderStatusSpec
                .Create(osOutstanding)
                .AndAlso(TOrderDueBeforeSpec.Create(aDate));

  Result := SelectOrders(spec);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrderService.HighValueOrders(const aTotal: Currency): TSequence<IOrder>;
begin
  var spec := TOrderStatusSpec
                .Create(osOutstanding)
                .AndAlso(TOrderTotalAtLeastSpec.Create(aTotal));

  Result := SelectOrders(spec);
end;

{----------------------------------------------------------------------------------------------------------------------}
function TOrderService.PriorityOrders(const aDate: TDateTime; const aTotal: Currency): TSequence<IOrder>;
begin
  var urgent := TOrderDueBeforeSpec
                  .Create(aDate)
                  .OrElse(TOrderTotalAtLeastSpec.Create(aTotal));

  var spec := TOrderStatusSpec
                  .Create(osOutstanding)
                  .AndAlso(urgent);

  Result := SelectOrders(spec);
end;

end.
