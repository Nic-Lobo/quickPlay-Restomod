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
  public
    { Public declarations }
    Procedure LoadText(inText : TStrings; useFont : TFont);
  end;

implementation

uses fMain;

{$R *.dfm}

// useFont isn't used any more: all text fields use the global font and
// background colour (Appearance Options -> Media Panel).
Procedure TtabTextOnly.LoadText(inText : TStrings; useFont : TFont);
begin
  MainFrm.Settings.StyleMediaText(memoText);
  memoText.ScrollBars := ssVertical;  //feature request #25 - word wrap history and info....
  memoText.WordWrap := True;

  if inText.Text <> '' then
    memoText.Lines.Assign(inText)
  else
  begin
    memoText.Lines.Clear;
    memoText.Lines.Add('No Information Found');
  end;
end;

end.
