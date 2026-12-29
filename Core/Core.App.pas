unit Core.App;

interface

uses
  System.SysUtils,
  Vcl.Forms,
  Vcl.Dialogs,
  Aptus.Core,
  Aptus.Application,
  App.Orders,
  Forms.Main;

type
  TApp = class(TSingleton, IApplication)
  public
    procedure Execute;

    constructor Create(const aService: IOrderService);
  end;

implementation

{ TApp }

{----------------------------------------------------------------------------------------------------------------------}
constructor TApp.Create(const aService: IOrderService);
begin
  MainForm.OrderService := aService;
end;

{----------------------------------------------------------------------------------------------------------------------}
procedure TApp.Execute;
begin
  Application.Run;
end;

end.
