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

uses fMain, uSettings;

procedure TTabQuickplay.lblSetupMediaPathsClick(Sender: TObject);
begin
  MainFrm.actMediaOptionsExecute(Sender);
end;

procedure TTabQuickplay.FormCreate(Sender: TObject);
begin
  //background like the other media tabs (Appearance Options -> Media Panel);
  //white as in QuickPlay 4.7 if the original text fields are chosen there.
  if not MainFrm.Settings.MediaClassicText then
  begin
    Color := MainFrm.Settings.MediaBackColor;
    PanLinks.Color := Color;
  end;
  //keep the text readable on a dark background.
  if ColorBrightness(Color) < 128 then
  begin
    lblWelcome.Font.Color := clWhite;
    lblSetupMediaPaths.Font.Color := $00FFC080;   //light blue
  end;

  //causes issue, so why do this anyway?
  ImgQP.Picture.LoadFromFile(MainFrm.Settings.Paths.AppDir + 'newlogo.png');
end;

end.
