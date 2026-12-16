unit ftabTextOnly;

interface

uses
  Windows, Messages, SysUtils, Variants, Classes, Graphics, Controls, Forms,
  Dialogs, StdCtrls, fJWinFontForm;

type
  TtabTextOnly = class(TJWinFontForm)
    memoText: TMemo;
  private
    { Private declarations }
    procedure WMCtlColorStatic(var Msg : TWMCtlColor); message WM_CTLCOLORSTATIC;
    procedure WMCtlColorEdit(var Msg : TWMCtlColor); message WM_CTLCOLOREDIT;
  public
    { Public declarations }
    Procedure LoadText(inText : TStrings; useFont : TFont);
  end;

implementation

uses fMain, uSettings, uStyle;

{$R *.dfm}

// useFont isn't used any more: all text fields use the global font and
// background colour (Appearance Options -> Media Panel).
Procedure TtabTextOnly.LoadText(inText : TStrings; useFont : TFont);
begin
  MainFrm.Settings.StyleMediaText(memoText);
  SetMemoVScroll(memoText);  //vertical scroll bar (of the style, if there is one)  //feature request #25 - word wrap history and info....
  memoText.WordWrap := True;

  if inText.Text <> '' then
    memoText.Lines.Assign(inText)
  else
  begin
    memoText.Lines.Clear;
    memoText.Lines.Add('No Information Found');
  end;
end;

{-----------------------------------------------------------------------------}

// colours of the text field (see PaintMediaText in uSettings)
procedure TtabTextOnly.WMCtlColorStatic(var Msg : TWMCtlColor);
begin
  if not PaintMediaText(memoText, Msg) then
    inherited;
end;

procedure TtabTextOnly.WMCtlColorEdit(var Msg : TWMCtlColor);
begin
  if not PaintMediaText(memoText, Msg) then
    inherited;
end;


end.
