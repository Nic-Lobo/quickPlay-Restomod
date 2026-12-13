unit ftabQuickPlay;

interface

uses
  Windows, Messages, SysUtils, Variants, Classes, Graphics, Controls, Forms,
  Dialogs, ExtCtrls, StdCtrls, GraphicEX, fJWinFontForm;

type
  TTabQuickplay = class(TJWinFontForm)
    ImgQP: TImage;
    PanLinks: TPanel;
    lblWelcome: TLabel;
    lblSetupMediaPaths: TLabel;
    procedure FormCreate(Sender: TObject);
    procedure lblSetupMediaPathsClick(Sender: TObject);
  private
    { Private declarations }
  public
    { Public declarations }
  end;

implementation

{$R *.dfm}

uses fMain;

procedure TTabQuickplay.lblSetupMediaPathsClick(Sender: TObject);
begin
  MainFrm.actMediaOptionsExecute(Sender);
end;

procedure TTabQuickplay.FormCreate(Sender: TObject);
var
  rgb : Longint;
begin
  //background like the other media tabs (Appearance Options -> Media Panel)
  //instead of the fixed white.
  Color := MainFrm.Settings.MediaBackColor;
  PanLinks.Color := Color;
  //keep the text readable on a dark background.
  rgb := ColorToRGB(Color);
  if (GetRValue(rgb) * 299 + GetGValue(rgb) * 587 + GetBValue(rgb) * 114) div 1000 < 128 then
  begin
    lblWelcome.Font.Color := clWhite;
    lblSetupMediaPaths.Font.Color := $00FFC080;   //light blue
  end;

  //causes issue, so why do this anyway?
  ImgQP.Picture.LoadFromFile(MainFrm.Settings.Paths.AppDir + 'newlogo.png');
end;

end.
