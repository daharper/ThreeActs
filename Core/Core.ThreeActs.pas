unit Core.ThreeActs;

interface

uses
  Vcl.Forms,
  Aptus.Core,
  Aptus.Application;

type
  TThreeActs = class(TSingleton, IApplication)
  private
  public
    procedure Execute;
//    constructor Create(const aSettings: IGameSettings);
  end;

implementation

{ TThreeActs }

procedure TThreeActs.Execute;
begin
  Application.Run;
end;

end.
