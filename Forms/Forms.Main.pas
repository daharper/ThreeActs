unit Forms.Main;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.Grids, Vcl.StdCtrls, Vcl.ComCtrls, Vcl.ExtCtrls,
  Aptus.Core, Aptus.Collections.Core, Domain.Orders, App.Orders;

type
  TMainForm = class(TForm)
    pnlTop: TPanel;
    StatusBar: TStatusBar;
    btnPriority: TButton;
    btnHighValue: TButton;
    btnOverdue: TButton;
    btnOutstanding: TButton;
    btnAllOrders: TButton;
    OrdersGrid: TStringGrid;
    procedure btnAllOrdersClick(Sender: TObject);
    procedure btnHighValueClick(Sender: TObject);
    procedure btnOutstandingClick(Sender: TObject);
    procedure btnOverdueClick(Sender: TObject);
    procedure btnPriorityClick(Sender: TObject);
    procedure FormShow(Sender: TObject);
  private
    fService: IOrderService;

    function GetStatus: string;

    procedure SetStatus(const aText: string);
    procedure DisplayOrders(const aOrders: TSpan<IOrder>);
    procedure ConfigureGrid;

    property Status: string read GetStatus write SetStatus;
  public
    property OrderService: IOrderService read fService write fService;
  end;

var
  MainForm: TMainForm;

implementation

{$R *.dfm}

{ event handlers }

{----------------------------------------------------------------------------------------------------------------------}
procedure TMainForm.btnAllOrdersClick(Sender: TObject);
begin
  var orders := fService.AllOrders;
  DisplayOrders(orders);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TMainForm.btnOutstandingClick(Sender: TObject);
begin
  var orders := fService.OutstandingOrders;
  DisplayOrders(orders);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TMainForm.btnOverdueClick(Sender: TObject);
begin
  var orders := fService.OverdueOrders(EncodeDate(2026, 12, 28));
  DisplayOrders(orders);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TMainForm.btnHighValueClick(Sender: TObject);
begin
  var orders := fService.HighValueOrders(1000);
  DisplayOrders(orders);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TMainForm.btnPriorityClick(Sender: TObject);
begin
  var orders := fService.PriorityOrders(EncodeDate(2026, 12, 28), 1000);
  DisplayOrders(orders);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TMainForm.FormShow(Sender: TObject);
begin
  ConfigureGrid;
  btnAllOrdersClick(nil);
end;

{ private methods }

{----------------------------------------------------------------------------------------------------------------------}
function TMainForm.GetStatus: string;
begin
  Result := StatusBar.SimpleText;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TMainForm.SetStatus(const aText: string);
begin
  StatusBar.SimpleText := aText;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TMainForm.DisplayOrders(const aOrders: TSpan<IOrder>);
begin
  var fmt := TFormatSettings.Create('en-GB');
  var total: Currency := 0;

  OrdersGrid.RowCount := aOrders.Count + 1;

  if aOrders.Count = 0 then
  begin
    OrdersGrid.RowCount := 2;
    OrdersGrid.Rows[1].Clear;
  end;

  var row := 1;

  for var order in aOrders do
  begin
    var customer := order.Customer;

    OrdersGrid.Cells[0, row] := IntToStr(order.Id);
    OrdersGrid.Cells[1, row] := if Assigned(customer) then customer.Name else '(not found)';
    OrdersGrid.Cells[2, row] := FormatDateTime('dd mmm yyyy', order.OrderDate, fmt);
    OrdersGrid.Cells[3, row] := FormatDateTime('dd mmm yyyy', order.DueDate, fmt);
    OrdersGrid.Cells[4, row] := order.StatusText;
    OrdersGrid.Cells[5, row] := FormatCurr('£#,##0.00', order.Total, fmt);

    total := total + order.Total;

    Inc(row);
  end;

  Status := Format('%d orders  ·  Total: %s', [aOrders.Count, FormatCurr('£#,##0.00', total, fmt)]);
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TMainForm.ConfigureGrid;
begin
  OrdersGrid.ColCount := 6;
  OrdersGrid.RowCount := 2;
  OrdersGrid.FixedCols := 0;
  OrdersGrid.FixedRows := 1;
  OrdersGrid.DefaultRowHeight := 26;

  OrdersGrid.Options := OrdersGrid.Options + [goRowSelect, goColSizing] - [goEditing, goRangeSelect];

  OrdersGrid.Cells[0, 0] := 'Order ID';
  OrdersGrid.Cells[1, 0] := 'Customer';
  OrdersGrid.Cells[2, 0] := 'Order Date';
  OrdersGrid.Cells[3, 0] := 'Due Date';
  OrdersGrid.Cells[4, 0] := 'Status';
  OrdersGrid.Cells[5, 0] := 'Total';

  OrdersGrid.ColWidths[0] := 80;
  OrdersGrid.ColWidths[1] := 240;
  OrdersGrid.ColWidths[2] := 130;
  OrdersGrid.ColWidths[3] := 130;
  OrdersGrid.ColWidths[4] := 120;
  OrdersGrid.ColWidths[5] := 120;
end;

end.
