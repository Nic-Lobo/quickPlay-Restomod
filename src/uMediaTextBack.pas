unit uMediaTextBack;

{ Background image (tiles) behind the text fields of the media panel
  (Appearance Options -> Media Panel -> Text Background Image).

  The text fields ask for their colours with WM_CTLCOLORSTATIC, answered by
  PaintMediaText in uSettings.  With an image they get a pattern brush of it
  and draw their text transparent, so the tiles show behind the text.

  A text field moves its pixels when it scrolls and draws only the new line:
  the tiles would tear.  So a small hook (TMediaTextHook) draws the whole field
  again whenever its first visible line changed.  So that this doesn't flicker
  (tiles first, the text a moment later), the hook paints the field into a
  bitmap first and puts only the finished picture on the screen (the edit
  control draws itself into it with WM_PRINTCLIENT).  It does nothing while no
  image is shown.  Without a style and with one (dark mode) alike: the text
  fields keep their own colours under a style (uStyle.KeepOwnColours). }

interface

uses Winapi.Windows, Vcl.Graphics, Vcl.StdCtrls;

  //pattern brush of FileName on BackColor (transparent parts of the image),
  //0 if FileName is empty or can't be loaded.  Kept until the file or the
  //colour changes; don't delete it.
  function MediaTextBackBrush(const FileName : String; BackColor : TColor) : HBRUSH;
  //the hook that redraws Memo when it scrolls (once per text field)
  procedure AddMediaTextHook(Memo : TCustomMemo);

implementation

uses Winapi.Messages, System.SysUtils, System.Classes, Vcl.Controls;

type
  TMediaTextHook = class(TComponent)
  private
    FMemo : TCustomMemo;
    FOldProc : TWndMethod;
    FFirst : Integer;
    procedure MemoProc(var Msg : TMessage);
    procedure PaintBuffered;
  public
    constructor CreateFor(aMemo : TCustomMemo);
  end;

var
  _Brush : HBRUSH = 0;
  _Bmp : Vcl.Graphics.TBitmap = nil;   //kept while the brush is used
  _File : String = '';
  _Colour : TColor = clNone;
  _Tried : Boolean = False;            //_File was tried (also if it failed)

{-----------------------------------------------------------------------------}

procedure FreeBrush;
begin
  if _Brush <> 0 then
    DeleteObject(_Brush);
  _Brush := 0;
  FreeAndNil(_Bmp);
end;

function MediaTextBackBrush(const FileName : String; BackColor : TColor) : HBRUSH;
var
  Pic : TPicture;
begin
  Result := 0;
  if FileName = '' then
    Exit;
  if _Tried and SameText(FileName, _File) and (BackColor = _Colour) then
    Exit(_Brush);

  FreeBrush;
  _Tried := True;
  _File := FileName;
  _Colour := BackColor;
  if not FileExists(FileName) then
    Exit;
  Pic := TPicture.Create;
  try
    try
      Pic.LoadFromFile(FileName);
      if (Pic.Graphic = nil) or Pic.Graphic.Empty or (Pic.Width < 1) or (Pic.Height < 1) then
        Exit;
      _Bmp := Vcl.Graphics.TBitmap.Create;
      _Bmp.PixelFormat := pf24bit;
      _Bmp.SetSize(Pic.Width, Pic.Height);
      //transparent parts of the image: the text background colour
      _Bmp.Canvas.Brush.Color := BackColor;
      _Bmp.Canvas.FillRect(Rect(0, 0, Pic.Width, Pic.Height));
      _Bmp.Canvas.Draw(0, 0, Pic.Graphic);
      _Brush := CreatePatternBrush(_Bmp.Handle);
      if _Brush = 0 then
        FreeAndNil(_Bmp);
    except
      FreeBrush;
    end;
  finally
    FreeAndNil(Pic);
  end;
  Result := _Brush;
end;

{-----------------------------------------------------------------------------}

constructor TMediaTextHook.CreateFor(aMemo : TCustomMemo);
begin
  inherited Create(aMemo);     //freed with the memo
  FMemo := aMemo;
  FFirst := -1;
  FOldProc := FMemo.WindowProc;
  FMemo.WindowProc := MemoProc;
end;

// tiles and text into a bitmap, then the whole of it onto the screen at once
procedure TMediaTextHook.PaintBuffered;
var
  PS : TPaintStruct;
  DC, MemDC : HDC;
  Bmp, OldBmp : HBITMAP;
  R : TRect;
begin
  DC := BeginPaint(FMemo.Handle, PS);
  try
    Winapi.Windows.GetClientRect(FMemo.Handle, R);
    if (R.Right <= 0) or (R.Bottom <= 0) then
      Exit;
    MemDC := CreateCompatibleDC(DC);
    Bmp := CreateCompatibleBitmap(DC, R.Right, R.Bottom);
    OldBmp := SelectObject(MemDC, Bmp);
    try
      FillRect(MemDC, R, _Brush);
      //the text field draws itself into the bitmap (it asks for its colours as
      //always, PaintMediaText answers with the tiles)
      SendMessage(FMemo.Handle, WM_PRINTCLIENT, WPARAM(MemDC), PRF_CLIENT);
      HideCaret(FMemo.Handle);
      BitBlt(DC, PS.rcPaint.Left, PS.rcPaint.Top,
             PS.rcPaint.Right - PS.rcPaint.Left, PS.rcPaint.Bottom - PS.rcPaint.Top,
             MemDC, PS.rcPaint.Left, PS.rcPaint.Top, SRCCOPY);
      ShowCaret(FMemo.Handle);
    finally
      SelectObject(MemDC, OldBmp);
      DeleteObject(Bmp);
      DeleteDC(MemDC);
    end;
  finally
    EndPaint(FMemo.Handle, PS);
  end;
end;

procedure TMediaTextHook.MemoProc(var Msg : TMessage);
var
  First : Integer;
  Check, NewText, Scroll : Boolean;
begin
  //with an image: drawn through a bitmap, no background of its own first
  if (_Brush <> 0) and FMemo.HandleAllocated then
  begin
    if Msg.Msg = WM_ERASEBKGND then
    begin
      Msg.Result := 1;
      Exit;
    end;
    //(WParam <> 0: someone asks it to draw into his own DC)
    if (Msg.Msg = WM_PAINT) and (Msg.WParam = 0) then
    begin
      PaintBuffered;
      Msg.Result := 0;
      Exit;
    end;
  end;

  //a scroll step: the text field moves its pixels on the screen itself (the
  //tiles jumped for a moment until the field was drawn again).  It draws
  //nothing during the step; afterwards it is drawn once, through the bitmap.
  Scroll := (_Brush <> 0) and FMemo.HandleAllocated and
            ((Msg.Msg = WM_VSCROLL) or (Msg.Msg = WM_MOUSEWHEEL) or
             (Msg.Msg = EM_LINESCROLL) or (Msg.Msg = EM_SCROLL));
  if Scroll then
  begin
    SendMessage(FMemo.Handle, WM_SETREDRAW, 0, 0);
    try
      FOldProc(Msg);
    finally
      SendMessage(FMemo.Handle, WM_SETREDRAW, 1, 0);
    end;
    FFirst := SendMessage(FMemo.Handle, EM_GETFIRSTVISIBLELINE, 0, 0);
    RedrawWindow(FMemo.Handle, nil, 0, RDW_INVALIDATE or RDW_UPDATENOW);
    Exit;
  end;

  FOldProc(Msg);
  //only while an image is shown behind the text
  if (_Brush = 0) or not FMemo.HandleAllocated then
    Exit;
  NewText := False;
  case Msg.Msg of
    WM_KEYDOWN, WM_MOUSEMOVE, WM_LBUTTONDOWN, WM_LBUTTONUP, EM_SCROLLCARET, EM_SETSEL :
      Check := True;
    WM_SIZE, WM_SETTEXT :
      begin
        //all new: drawn again in any case
        FFirst := -1;
        Check := True;
        NewText := True;
      end;
  else
    Check := False;
  end;
  if not Check then
    Exit;
  First := SendMessage(FMemo.Handle, EM_GETFIRSTVISIBLELINE, 0, 0);
  if First <> FFirst then
  begin
    FFirst := First;
    //scrolled: at once, the text field has just moved its pixels, tiles torn.
    //New text (e.g. another game in the ROM list): when Windows gets round to
    //it, as before, so scrolling the list costs nothing extra.
    if NewText then
      InvalidateRect(FMemo.Handle, nil, False)
    else
      RedrawWindow(FMemo.Handle, nil, 0, RDW_INVALIDATE or RDW_UPDATENOW);
  end;
end;

procedure AddMediaTextHook(Memo : TCustomMemo);
var
  i : Integer;
begin
  if Memo = nil then
    Exit;
  for i := 0 to Memo.ComponentCount - 1 do
    if Memo.Components[i] is TMediaTextHook then
      Exit;
  TMediaTextHook.CreateFor(Memo);
end;

initialization

finalization
  FreeBrush;

end.
