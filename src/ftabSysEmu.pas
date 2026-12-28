unit ftabSysEmu;

interface

uses
  Windows, Messages, SysUtils, Variants, Classes, Graphics, Controls, Forms,
  Dialogs, StdCtrls, ExtCtrls, fJWinFontForm;

type
  TTabSysEmu = class(TJWinFontForm)
    ImgQP: TImage;
    memoInfo: TMemo;
    Splitter1: TSplitter;
    lblHomePage: TLabel;
    procedure lblHomePageClick(Sender: TObject);
  private
    { Private declarations }
    procedure Splitter1Moved(Sender : TObject);
    procedure WMCtlColorStatic(var Msg : TWMCtlColor); message WM_CTLCOLORSTATIC;
    procedure WMCtlColorEdit(var Msg : TWMCtlColor); message WM_CTLCOLOREDIT;
  public
    { Public declarations }
    procedure AfterConstruction; override;
    procedure Configure(Img : TFileName; ShowInfo : Boolean;
                        Text : TStrings; Url : String);
  end;

implementation

uses ujImages, uJUtilities, fMain, uSettings, uStyle;

{$R *.dfm}

// the saved height of the system information right when the tab is made: it
// is shown before Configure, and at the height of the form file its frame
// flashed as a line across the text at every change of folder.
procedure TTabSysEmu.AfterConstruction;
begin
  inherited AfterConstruction;
  if (MainFrm <> nil) and (MainFrm.Settings <> nil) and (MainFrm.Settings.SysInfoHeight > 0) then
  begin
    memoInfo.Height := MediaInfoBoxHeight(MainFrm.Settings.SysInfoHeight, ClientHeight, memoInfo.Height);
    Splitter1.Top := memoInfo.Top - Splitter1.Height;
  end;
end;

procedure TTabSysEmu.Configure(Img : TFileName; ShowInfo : Boolean; Text : TStrings; Url : String);
begin
  //the system image fills the space, also when it is smaller (aspect ratio kept).
  ImgQP.Center := True;
  ImgQP.Proportional := True;
  ImgQP.Stretch := True;
  //background around the image and behind transparent parts of PNGs
  //(Appearance Options -> Media Panel), like the screenshots
  Color := MainFrm.Settings.MediaBackColor;
  //the image at once, without the background in between (the tab is made
  //again for every folder)
  DoubleBuffered := True;

  if FileExists(Img) and ujImages.HasImageFileExt(Img) then
    ImgQP.Picture.LoadFromFile(Img);

  if ShowInfo then
  begin
    //global look of the text fields (Appearance Options -> Media Panel) and
    //one saved height for the system information of all systems.
    MainFrm.Settings.StyleMediaText(memoInfo);
    if MainFrm.Settings.SysInfoHeight > 0 then
    begin
      memoInfo.Height := MediaInfoBoxHeight(MainFrm.Settings.SysInfoHeight, ClientHeight, memoInfo.Height);
      //keep the splitter directly above the text.
      Splitter1.Top := memoInfo.Top - Splitter1.Height;
    end;
    Splitter1.OnMoved := Splitter1Moved;

    MemoInfo.Lines.Assign(Text);
    SetMemoVScroll(memoInfo);  //vertical scroll bar (of the style, if there is one)  //feature request #25 - word wrap history and info....
    memoInfo.WordWrap := True;
  end
  else
  begin
    MemoInfo.Hide;
    if StyleActive then
      Splitter1.Hide;  //dark mode: else a line stayed below the image
  end;

  if URL <> '' then
    LblHomePage.Caption := URL
  else
    LblHomePage.Hide;
end;

procedure TTabSysEmu.Splitter1Moved(Sender : TObject);
begin
  MainFrm.Settings.SysInfoHeight := memoInfo.Height;
end;

procedure TTabSysEmu.lblHomePageClick(Sender: TObject);
begin
  ujUtilities.OpenHomePage(LblHomePage.Caption);
end;

{-----------------------------------------------------------------------------}

// colours of the text field (see PaintMediaText in uSettings)
procedure TTabSysEmu.WMCtlColorStatic(var Msg : TWMCtlColor);
begin
  if not PaintMediaText(memoInfo, Msg) then
    inherited;
end;

procedure TTabSysEmu.WMCtlColorEdit(var Msg : TWMCtlColor);
begin
  if not PaintMediaText(memoInfo, Msg) then
    inherited;
end;


end.
