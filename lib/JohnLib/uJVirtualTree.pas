Unit uJVirtualTree;

interface

uses SysUtils, Classes, Winapi.Messages, Controls, StdCtrls, ExtCtrls, VirtualTrees, VirtualTrees.Types, Graphics, IniFiles;

  procedure SetObject(Tree: TBaseVirtualTree; Node: PVirtualNode; Obj: TObject);
  function GetObject(Tree: TBaseVirtualTree; Node: PVirtualNode): TObject;

  //used in Incremental Search.
  function VTMin(const A, B: Integer): Integer;

  //brightness of a colour, 0 (black) .. 255 (white).
  function ColourBrightness(aColor : TColor) : Integer;
  //Fore, or - if it can hardly be read on Back and Mode isn't rtOff - black /
  //white (rtBlackWhite) or a light / dark grey (rtGrey).
  function ReadableTextColour(Fore, Back : TColor; Mode : Integer) : TColor;

  //with a VCL style (dark mode) the style would paint over the colours that
  //QuickPlay sets itself (lists, media panel): this keeps them for Ctrl and
  //everything on it.  Borders and scroll bars still follow the style.
  procedure KeepOwnColours(Ctrl : TControl);
  //with a VCL style the image buttons of JVCL (TJvImgBtn) lost their icons:
  //they are drawn the normal way again (light)
  procedure UnstyleImageButtons(Owner : TComponent);
  //with a VCL style: dark scroll bars of the style for a list that isn't set
  //up by TJVTConfig (e.g. the Find dialog); once per list
  procedure AddStyleScrollBars(VT : TVirtualStringTree);
  //a text field that scrolls vertically: with a VCL style it gets a dark
  //scroll bar of the style (see TJMemoScrollBar), else the Windows one
  procedure SetMemoVScroll(Memo : TCustomMemo);
  //colour of the track of a vertical scroll bar of the active VCL style
  //(clNone without a style)
  function StyleScrollTrackColour : TColor;

var
  //test switch (settings.ini [Windows] StyleListScrollBars=1): the lists keep
  //the scroll bars of the VCL style instead of the Windows ones
  VTStyledScrollBars : Boolean = False;

const
  //'ReadableText' settings: what happens to text that can hardly be read
  rtOff = 0;
  rtBlackWhite = 1;
  rtGrey = 2;

type

  PVirtualStringTree = ^TVirtualStringTree;

  //Scroll bars of the VCL style for a list, as separate controls next to it.
  //The style's own scroll bars of the list (style hook) made dragging very
  //slow, the Windows ones stay light.  These are normal TScrollBar controls,
  //drawn by the style, and move the list with OffsetX / OffsetY.
  TJVTScrollBars = class(TComponent)
  private
    FVT : TVirtualStringTree;
    FV, FH : TScrollBar;
    FTimer : TTimer;
    FApply : TTimer;
    FPendingX, FPendingY : Integer;
    FHasPendingX, FHasPendingY : Boolean;
    FUpdating : Boolean;
    FLast : array[0..5] of Int64;
    FFreq, FLastApply : Int64;
    FOldProc : TWndMethod;
    FInWheel : Boolean;
    procedure VTProc(var Msg : TMessage);
    function NowMs : Int64;
    procedure VTScroll(Sender : TBaseVirtualTree; DeltaX, DeltaY : Integer);
    procedure BarScroll(Sender : TObject; ScrollCode : TScrollCode; var ScrollPos : Integer);
    procedure Tick(Sender : TObject);
    procedure ApplyPending(Sender : TObject);
  public
    constructor CreateFor(aVT : TVirtualStringTree);
    procedure UpdateBars();
  end;

  TJVTConfig = class(Tobject)
  protected
    _Caption : String;
    _VT : PVirtualStringTree;
    _Font : TFont;
    _ColourFocus : TColor;
    _ColourUnfocus : TColor;
    _ColourHotTrack : TColor;
    _ColourBackground : TColor;
    _bShowGridlines : Boolean;
    _bRowSelect : Boolean;
    _bHotTrack : Boolean;
    _bShowHints : Boolean;
    _bEnableBGImage : Boolean;
    _BGImage : PString;
    _iSelectionCurve : Integer;
    _iReadableText : Integer;
    Function GetBGImage() : String;
    procedure SetBGImage(value : String);

  public
    constructor Create();overload;
    constructor Create(Tree : PVirtualStringTree; Cap : String; TmpWallPaper : PString);overload;
    destructor Destroy();override;
    Procedure Configure();
    Procedure LoadFromIni(var Ini : TMemIniFile);
    Procedure LoadFromTree();
    Procedure SaveToIni(var Ini : TMemIniFile);

    Property Caption : String Read _Caption write _Caption;
    Property VT : PVirtualStringTree read _VT write _VT;
    Property VTFont : TFont read _font write _font;
    Property ColourFocus : TColor read _ColourFocus write _ColourFocus;
    Property ColourUnfocus : TColor read _ColourUnfocus write _ColourUnfocus;
    Property ColourHotTrack : TColor read _ColourHotTrack write _ColourHotTrack;
    Property ColourBackground : TColor read _ColourBackground write _ColourBackground;
    Property ShowGridlines : Boolean read _bShowGridlines write _bShowGridlines;
    Property RowSelect : Boolean read _bRowSelect write _bRowSelect;
    Property HotTrack : Boolean read _bHotTrack write _bHotTrack;
    Property ShowHints : Boolean read _bShowHints write _bShowHints;
    Property EnableBGImage : Boolean read _bEnableBGImage write _bEnableBGImage;
    Property PBGImage : PString read _BGImage write _BGimage;
    Property BGImageValue : String read GetBGImage write SetBGImage;
    Property SelectionCurve : Integer read _iSelectionCurve write _iSelectionCurve;
    //text of selected rows: rtOff, rtBlackWhite, rtGrey (see ReadableTextColour)
    Property ReadableText : Integer read _iReadableText write _iReadableText;
  end;

implementation


uses Winapi.Windows, Forms, Vcl.Themes, ujWindowsMisc, uJUtilities;

type
  //access to the list's protected RangeX / RangeY (size of the content)
  TVTAccess = class(TVirtualStringTree);

var
  //ReadableText of each list (by its name): the Appearance Options make their
  //own configs from the lists (LoadFromTree), and the lists don't hold it.
  _ReadableModes : TStringList;

procedure RememberReadable(const TreeName : String; Mode : Integer);
begin
  _ReadableModes.Values[TreeName] := IntToStr(Mode);
end;

function RememberedReadable(const TreeName : String) : Integer;
begin
  Result := StrToIntDef(_ReadableModes.Values[TreeName], rtBlackWhite);
end;

{-----------------------------------------------------------------------------}

{ ---- TEST ONLY (dark mode branch): measures where the time goes while a
  cursor key is held in a list.  One line per key hold in qp.log. ---- }
type
  TKeyDiag = class
  private
    FCtrl : array[0..1] of TWinControl;
    FOld : array[0..1] of TWndMethod;
    FId : array[0..1, 0..23] of Cardinal;
    FN : array[0..1, 0..23] of Integer;
    FT : array[0..1, 0..23] of Int64;
    FStart, FFreq : Int64;
    FActive : Boolean;
    procedure Handle(Idx : Integer; var Msg : TMessage);
    procedure Proc0(var Msg : TMessage);
    procedure Proc1(var Msg : TMessage);
    procedure Report;
  public
    constructor Create(C0, C1 : TWinControl);
  end;

constructor TKeyDiag.Create(C0, C1 : TWinControl);
begin
  inherited Create;
  QueryPerformanceFrequency(FFreq);
  FCtrl[0] := C0; FCtrl[1] := C1;
  FOld[0] := C0.WindowProc; C0.WindowProc := Proc0;
  if C1 <> nil then
  begin
    FOld[1] := C1.WindowProc;
    C1.WindowProc := Proc1;
  end;
end;

var
  _KeyDiagDone : TList = nil;

procedure TKeyDiag.Proc0(var Msg : TMessage); begin Handle(0, Msg); end;
procedure TKeyDiag.Proc1(var Msg : TMessage); begin Handle(1, Msg); end;

procedure TKeyDiag.Handle(Idx : Integer; var Msg : TMessage);
var
  T0, T1 : Int64;
  J : Integer;
begin
  if (Idx = 0) and (Msg.Msg = WM_KEYDOWN) and not FActive and
     ((Msg.WParam = VK_DOWN) or (Msg.WParam = VK_UP)) then
  begin
    FillChar(FN, SizeOf(FN), 0);
    FillChar(FT, SizeOf(FT), 0);
    QueryPerformanceCounter(FStart);
    FActive := True;
  end;
  if not FActive then
  begin
    FOld[Idx](Msg);
    Exit;
  end;
  QueryPerformanceCounter(T0);
  FOld[Idx](Msg);
  QueryPerformanceCounter(T1);
  for J := 0 to 23 do
    if (FN[Idx, J] = 0) or (FId[Idx, J] = Msg.Msg) then
    begin
      FId[Idx, J] := Msg.Msg;
      Inc(FN[Idx, J]);
      Inc(FT[Idx, J], T1 - T0);
      Break;
    end;
  if (Idx = 0) and (Msg.Msg = WM_KEYUP) and ((Msg.WParam = VK_DOWN) or (Msg.WParam = VK_UP)) then
  begin
    Report;
    FActive := False;
  end;
end;

procedure TKeyDiag.Report;
var
  I, J : Integer;
  TNow : Int64;
  Line : String;
begin
  QueryPerformanceCounter(TNow);
  Line := 'KeyDiag ' + FCtrl[0].Name + ' style=' + TStyleManager.ActiveStyle.Name +
          ' total=' + IntToStr((TNow - FStart) * 1000 div FFreq) + 'ms';
  for I := 0 to 1 do
  begin
    if (I = 1) and (FCtrl[1] = nil) then
      Break;
    if I = 0 then Line := Line + ' | List:' else Line := Line + ' | Bar:';
    for J := 0 to 23 do
      if (FN[I, J] > 0) and (FT[I, J] * 1000 div FFreq >= 2) then
        Line := Line + ' $' + IntToHex(FId[I, J], 4) + '=' + IntToStr(FN[I, J]) + 'x/' +
                IntToStr(FT[I, J] * 1000 div FFreq) + 'ms';
  end;
  AddToLog(Line);
end;

constructor TJVTScrollBars.CreateFor(aVT : TVirtualStringTree);
begin
  inherited Create(aVT);       //freed with the list
  FVT := aVT;

  FV := TScrollBar.Create(Self);
  FV.Kind := sbVertical;
  FV.Parent := FVT.Parent;
  FV.Align := alRight;
  FV.Visible := False;
  FV.TabStop := False;
  FV.OnScroll := BarScroll;

  FH := TScrollBar.Create(Self);
  FH.Kind := sbHorizontal;
  FH.Parent := FVT.Parent;
  FH.Align := alBottom;
  FH.Visible := False;
  FH.TabStop := False;
  FH.OnScroll := BarScroll;

  //the list itself shows no scroll bars any more
  FVT.ScrollBarOptions.ScrollBars := ssNone;
  FVT.OnScroll := VTScroll;
  FOldProc := FVT.WindowProc;
  FVT.WindowProc := VTProc;

  //the range changes with the content (folders, filter, row height...):
  //compared a few times a second, only a few numbers
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 250;
  FTimer.OnTimer := Tick;
  FTimer.Enabled := True;

  //dragging the thumb: the list follows at most every 15 ms with the latest
  //position - instead of drawing the whole list for every single mouse move
  QueryPerformanceFrequency(FFreq);
  FApply := TTimer.Create(Self);
  FApply.Interval := 15;
  FApply.Enabled := False;
  FApply.OnTimer := ApplyPending;

  //TEST ONLY: key measurement (see TKeyDiag)
  TKeyDiag.Create(FVT, FV);

  UpdateBars();
end;

procedure TJVTScrollBars.UpdateBars();
var
  RangeY, RangeX, PageY, PageX : Integer;
  SizeChanged : Boolean;
begin
  if FUpdating then
    Exit;
  FUpdating := True;
  try
    RangeY := Integer(TVTAccess(FVT).RangeY);
    RangeX := Integer(TVTAccess(FVT).RangeX);
    PageY := FVT.ClientHeight;
    PageX := FVT.ClientWidth;
    if (FLast[0] = RangeY) and (FLast[1] = RangeX) and (FLast[2] = PageY) and
       (FLast[3] = PageX) and (FLast[4] = -FVT.OffsetY) and (FLast[5] = -FVT.OffsetX) then
      Exit;
    //only the position changed (scrolling): just move the scroll boxes.  Each
    //change of a styled scroll bar redraws it, and setting all its values on
    //every step (cursor keys at the edge of the list) made scrolling slow.
    SizeChanged := not ((FLast[0] = RangeY) and (FLast[1] = RangeX) and
                        (FLast[2] = PageY) and (FLast[3] = PageX));
    if not FVT.Visible and (FV.Visible or FH.Visible) then
      SizeChanged := True;
    FLast[0] := RangeY; FLast[1] := RangeX; FLast[2] := PageY; FLast[3] := PageX;
    FLast[4] := -FVT.OffsetY; FLast[5] := -FVT.OffsetX;

    if not SizeChanged then
    begin
      if FV.Visible and (FV.Position <> -FVT.OffsetY) then
        FV.Position := -FVT.OffsetY;
      if FH.Visible and (FH.Position <> -FVT.OffsetX) then
        FH.Position := -FVT.OffsetX;
      Exit;
    end;

    FV.Visible := FVT.Visible and (RangeY > PageY) and (PageY > 0);
    if FV.Visible then
    begin
      FV.PageSize := 0;
      FV.Min := 0;
      FV.Max := RangeY - 1;
      FV.PageSize := PageY;
      FV.LargeChange := PageY;
      FV.SmallChange := FVT.DefaultNodeHeight;
      FV.Position := -FVT.OffsetY;
    end;

    FH.Visible := FVT.Visible and (RangeX > PageX) and (PageX > 0) and
                  (FVT.Header.Columns.Count > 0);
    if FH.Visible then
    begin
      FH.PageSize := 0;
      FH.Min := 0;
      FH.Max := RangeX - 1;
      FH.PageSize := PageX;
      FH.LargeChange := PageX;
      FH.SmallChange := 20;
      FH.Position := -FVT.OffsetX;
    end;
  finally
    FUpdating := False;
  end;
end;

procedure TJVTScrollBars.VTScroll(Sender : TBaseVirtualTree; DeltaX, DeltaY : Integer);
begin
  //mouse wheel: draw the list at once: with a background image it doesn't
  //shift its content but redraws it all, and Windows would only do that when
  //the mouse wheel stops - the list stood still while the scroll bar went on.
  //Not for the cursor keys: drawing inside every key press kept the media
  //panel from showing the images (they were skipped while a key was held).
  if FInWheel then
    FVT.Update;
  UpdateBars();
end;

procedure TJVTScrollBars.VTProc(var Msg : TMessage);
begin
  if (Msg.Msg = WM_MOUSEWHEEL) or (Msg.Msg = WM_MOUSEHWHEEL) or (Msg.Msg = CM_MOUSEWHEEL) then
  begin
    FInWheel := True;
    try
      FOldProc(Msg);
    finally
      FInWheel := False;
    end;
  end
  else
    FOldProc(Msg);
end;

function TJVTScrollBars.NowMs : Int64;
var
  C : Int64;
begin
  QueryPerformanceCounter(C);
  Result := C * 1000 div FFreq;
end;

procedure TJVTScrollBars.BarScroll(Sender : TObject; ScrollCode : TScrollCode;
  var ScrollPos : Integer);
begin
  if FUpdating then
    Exit;
  if ScrollCode = scTrack then
  begin
    if Sender = FV then
    begin
      FPendingY := ScrollPos;
      FHasPendingY := True;
    end
    else
    begin
      FPendingX := ScrollPos;
      FHasPendingX := True;
    end;
    //at most one position every 15 ms (about the refresh of the screen):
    //a position that comes sooner is kept, the timer shows the newest one.
    //(Windows fetches the mouse moves itself while the thumb is dragged, so
    //waiting mouse moves can't be seen here.)
    if NowMs - FLastApply < 15 then
    begin
      FApply.Enabled := True;
      Exit;
    end;
    ApplyPending(nil);
    Exit;
  end;
  FUpdating := True;
  try
    if Sender = FV then
    begin
      FHasPendingY := False;
      FVT.OffsetY := -ScrollPos;
    end
    else
    begin
      FHasPendingX := False;
      FVT.OffsetX := -ScrollPos;
    end;
  finally
    FUpdating := False;
  end;
end;

procedure TJVTScrollBars.ApplyPending(Sender : TObject);
begin
  FApply.Enabled := False;
  FLastApply := NowMs;
  FUpdating := True;
  try
    if FHasPendingY then
      FVT.OffsetY := -FPendingY;
    if FHasPendingX then
      FVT.OffsetX := -FPendingX;
    FHasPendingX := False;
    FHasPendingY := False;
  finally
    FUpdating := False;
  end;
  FVT.Update;
end;

procedure TJVTScrollBars.Tick(Sender : TObject);
begin
  if FVT.Showing then
    UpdateBars();
end;

{-----------------------------------------------------------------------------}

procedure UnstyleImageButtons(Owner : TComponent);
var
  i : Integer;
begin
  if (Owner = nil) or not TStyleManager.IsCustomStyleActive then
    Exit;
  for i := 0 to Owner.ComponentCount - 1 do
    if (Owner.Components[i] is TControl) and
       SameText(Owner.Components[i].ClassName, 'TJvImgBtn') then
      TControl(Owner.Components[i]).StyleElements := [];
end;

{-----------------------------------------------------------------------------}

{-----------------------------------------------------------------------------}
{ Dark scroll bar of the VCL style for a text field (memo).  The style's own
  scroll bars of a memo are extra windows (one stayed as a black bar in the
  media panel), the Windows ones stay light.  So the memo shows no scroll bar
  of its own; a normal TScrollBar (drawn by the style) lies over its right
  edge (next to it in the same parent, the text keeps a margin for it) and is
  kept in step with the memo's first visible line. }
type
  TJMemoScrollBar = class(TComponent)
  private
    FMemo : TCustomMemo;
    FBar : TScrollBar;
    FTimer : TTimer;
    FOldProc : TWndMethod;
    FUpdating : Boolean;
    FLastFirst, FLastCount, FLastPage : Integer;
    function LineHeight : Integer;
    procedure MemoProc(var Msg : TMessage);
    procedure BarScroll(Sender : TObject; ScrollCode : TScrollCode; var ScrollPos : Integer);
    procedure Tick(Sender : TObject);
    procedure UpdateBar;
    procedure PlaceBar;
  public
    constructor CreateFor(aMemo : TCustomMemo);
  end;

  TMemoAccess = class(TCustomMemo);

constructor TJMemoScrollBar.CreateFor(aMemo : TCustomMemo);
begin
  inherited Create(aMemo);     //freed with the memo
  FMemo := aMemo;
  FLastCount := -1;
  TMemoAccess(FMemo).ScrollBars := ssNone;
  //no frame: the memo has no style, its Windows frame stayed light
  TMemoAccess(FMemo).BorderStyle := bsNone;

  FBar := TScrollBar.Create(Self);
  FBar.Kind := sbVertical;
  FBar.Visible := False;
  FBar.TabStop := False;
  FBar.Parent := FMemo.Parent;
  FBar.OnScroll := BarScroll;

  FOldProc := FMemo.WindowProc;
  FMemo.WindowProc := MemoProc;

  //text, size and font change in many ways: compared a few times a second
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 250;
  FTimer.OnTimer := Tick;
  FTimer.Enabled := True;
end;

function TJMemoScrollBar.LineHeight : Integer;
var
  DC : HDC;
  Old : HGDIOBJ;
  TM : TTextMetric;
begin
  Result := 0;
  DC := GetDC(0);
  try
    Old := SelectObject(DC, TMemoAccess(FMemo).Font.Handle);
    if GetTextMetrics(DC, TM) then
      Result := TM.tmHeight;
    SelectObject(DC, Old);
  finally
    ReleaseDC(0, DC);
  end;
  if Result < 1 then
    Result := 1;
end;

procedure TJMemoScrollBar.UpdateBar;
var
  First, Count, Page, Need : Integer;
begin
  if FUpdating or not FMemo.HandleAllocated then
    Exit;
  //the text must not run under the bar (also after the memo got a new window)
  Need := FBar.Width;
  //(and a little space on the left, the frame is gone)
  if SendMessage(FMemo.Handle, EM_GETMARGINS, 0, 0) <> MakeLong(3, Need) then
    SendMessage(FMemo.Handle, EM_SETMARGINS, EC_LEFTMARGIN or EC_RIGHTMARGIN, MakeLong(3, Need));

  First := SendMessage(FMemo.Handle, EM_GETFIRSTVISIBLELINE, 0, 0);
  Count := SendMessage(FMemo.Handle, EM_GETLINECOUNT, 0, 0);
  Page := FMemo.ClientHeight div LineHeight;
  if Page < 1 then
    Page := 1;
  PlaceBar;
  if (First = FLastFirst) and (Count = FLastCount) and (Page = FLastPage) and
     (FBar.Visible = (FMemo.Visible and (Count > Page))) then
    Exit;
  FUpdating := True;
  try
    if (Count <> FLastCount) or (Page <> FLastPage) or
       (FBar.Visible <> (FMemo.Visible and (Count > Page))) then
    begin
      FBar.Visible := FMemo.Visible and (Count > Page);
      if FBar.Visible then
      begin
        FBar.PageSize := 0;
        FBar.Min := 0;
        FBar.Max := Count - 1;
        FBar.PageSize := Page;
        FBar.LargeChange := Page;
        FBar.SmallChange := 1;
      end;
    end;
    if FBar.Visible and (FBar.Position <> First) then
      FBar.Position := First;
    FLastFirst := First;
    FLastCount := Count;
    FLastPage := Page;
  finally
    FUpdating := False;
  end;
end;

procedure TJMemoScrollBar.PlaceBar;
var
  R : TRect;
  B : Integer;
begin
  if FMemo.Parent = nil then
    Exit;
  if FBar.Parent <> FMemo.Parent then
    FBar.Parent := FMemo.Parent;
  //inside the memo's border, over its right edge
  B := (FMemo.Width - FMemo.ClientWidth) div 2;
  R := Rect(FMemo.Left + FMemo.Width - B - GetSystemMetrics(SM_CXVSCROLL),
            FMemo.Top + B,
            FMemo.Left + FMemo.Width - B,
            FMemo.Top + FMemo.Height - B);
  if (FBar.Left <> R.Left) or (FBar.Top <> R.Top) or
     (FBar.Width <> R.Width) or (FBar.Height <> R.Height) then
  begin
    FBar.SetBounds(R.Left, R.Top, R.Width, R.Height);
    FBar.BringToFront;
  end;
end;

procedure TJMemoScrollBar.MemoProc(var Msg : TMessage);
var
  Lines : Integer;
begin
  //the memo has no scroll bar of its own any more: the mouse wheel scrolls
  //it here (3 lines per notch, as Windows does)
  if Msg.Msg = WM_MOUSEWHEEL then
  begin
    Lines := -SmallInt(HiWord(Msg.WParam)) div WHEEL_DELTA * 3;
    if Lines = 0 then
      if SmallInt(HiWord(Msg.WParam)) > 0 then Lines := -1 else Lines := 1;
    if FMemo.HandleAllocated then
      SendMessage(FMemo.Handle, EM_LINESCROLL, 0, Lines);
    Msg.Result := 0;
    UpdateBar;
    Exit;
  end;
  FOldProc(Msg);
  case Msg.Msg of
    WM_KEYDOWN, WM_CHAR, WM_LBUTTONUP, WM_MOUSEMOVE, WM_SIZE, WM_SETTEXT,
    WM_VSCROLL, EM_LINESCROLL, EM_SCROLLCARET, EM_SETSEL, EM_REPLACESEL,
    WM_WINDOWPOSCHANGED, WM_SHOWWINDOW, CM_VISIBLECHANGED :
      if not FUpdating then
        UpdateBar;
  end;
end;

procedure TJMemoScrollBar.BarScroll(Sender : TObject; ScrollCode : TScrollCode;
  var ScrollPos : Integer);
var
  First : Integer;
begin
  if FUpdating or not FMemo.HandleAllocated then
    Exit;
  First := SendMessage(FMemo.Handle, EM_GETFIRSTVISIBLELINE, 0, 0);
  if ScrollPos <> First then
  begin
    FUpdating := True;
    try
      SendMessage(FMemo.Handle, EM_LINESCROLL, 0, ScrollPos - First);
    finally
      FUpdating := False;
    end;
    FLastFirst := SendMessage(FMemo.Handle, EM_GETFIRSTVISIBLELINE, 0, 0);
  end;
end;

procedure TJMemoScrollBar.Tick(Sender : TObject);
begin
  if FMemo.Showing then
    UpdateBar
  else if FBar.Visible then
    FBar.Visible := False;
end;

function FindMemoScrollBar(Memo : TCustomMemo) : TJMemoScrollBar;
var
  i : Integer;
begin
  Result := nil;
  for i := 0 to Memo.ComponentCount - 1 do
    if Memo.Components[i] is TJMemoScrollBar then
      Exit(TJMemoScrollBar(Memo.Components[i]));
end;

procedure AddMemoScrollBar(Memo : TCustomMemo);
begin
  if not TStyleManager.IsCustomStyleActive or (Memo.Parent = nil) then
    Exit;
  if not (TMemoAccess(Memo).ScrollBars in [ssVertical, ssBoth]) then
    Exit;
  if FindMemoScrollBar(Memo) = nil then
    TJMemoScrollBar.CreateFor(Memo);
end;

var
  _TrackColour : TColor = clNone;
  _TrackStyle : String = '';

//The style keeps no colour value for its scroll bars, they are pictures in
//the style file: a piece of the track is drawn once into a small bitmap and
//the colour in its middle is taken.
function StyleScrollTrackColour : TColor;
var
  Bmp : Graphics.TBitmap;
  Details : TThemedElementDetails;
begin
  Result := clNone;
  if not TStyleManager.IsCustomStyleActive then
    Exit;
  if (_TrackColour <> clNone) and (_TrackStyle = TStyleManager.ActiveStyle.Name) then
    Exit(_TrackColour);
  Bmp := Graphics.TBitmap.Create;
  try
    Bmp.PixelFormat := pf24bit;
    Bmp.SetSize(17, 60);
    //(magenta first: shows whether the style drew anything at all)
    Bmp.Canvas.Brush.Color := clFuchsia;
    Bmp.Canvas.FillRect(Rect(0, 0, 17, 60));
    Details := StyleServices.GetElementDetails(tsUpperTrackVertNormal);
    StyleServices.DrawElement(Bmp.Canvas.Handle, Details, Rect(0, 0, 17, 60));
    Result := Bmp.Canvas.Pixels[8, 30];
    //TEST ONLY: what was measured
    AddToLog('TrackColour ' + TStyleManager.ActiveStyle.Name + ': track=$' +
             IntToHex(ColorToRGB(Result), 6) +
             ' corner=$' + IntToHex(ColorToRGB(Bmp.Canvas.Pixels[1, 1]), 6));
    Bmp.Canvas.FillRect(Rect(0, 0, 17, 60));
    StyleServices.DrawElement(Bmp.Canvas.Handle,
      StyleServices.GetElementDetails(tsThumbBtnVertNormal), Rect(0, 0, 17, 60));
    AddToLog('TrackColour thumb=$' + IntToHex(ColorToRGB(Bmp.Canvas.Pixels[8, 30]), 6));
    if Result = clFuchsia then
      Result := StyleServices.GetSystemColor(clBtnFace);
  finally
    Bmp.Free;
  end;
  _TrackColour := Result;
  _TrackStyle := TStyleManager.ActiveStyle.Name;
end;

procedure SetMemoVScroll(Memo : TCustomMemo);
var
  Bar : TJMemoScrollBar;
begin
  if Memo = nil then
    Exit;
  if TStyleManager.IsCustomStyleActive and (Memo.Parent <> nil) then
  begin
    Bar := FindMemoScrollBar(Memo);
    if Bar = nil then
      TJMemoScrollBar.CreateFor(Memo)      //sets ScrollBars to ssNone
    else
    begin
      TMemoAccess(Memo).ScrollBars := ssNone;
      Bar.UpdateBar;
    end;
  end
  else
    TMemoAccess(Memo).ScrollBars := ssVertical;
end;

procedure AddStyleScrollBars(VT : TVirtualStringTree);
var
  i : Integer;
begin
  if (VT = nil) or (VT.Parent = nil) or VTStyledScrollBars or
     not TStyleManager.IsCustomStyleActive then
    Exit;
  for i := 0 to VT.ComponentCount - 1 do
    if VT.Components[i] is TJVTScrollBars then
      Exit;
  VT.StyleElements := VT.StyleElements - [seClient, seFont];
  TJVTScrollBars.CreateFor(VT);
end;

procedure KeepOwnColours(Ctrl : TControl);
var
  i : Integer;
begin
  if Ctrl = nil then
    Exit;
  Ctrl.StyleElements := Ctrl.StyleElements - [seClient, seFont];
  //text fields: no style at all.  The style's scroll bars of a memo are extra
  //windows, and one of them stayed as a dark bar in the middle of the media
  //panel (where the memo's scroll bar was before the form got its size).
  if Ctrl is TCustomMemo then
  begin
    Ctrl.StyleElements := [];
    //...and a dark scroll bar of the style of its own (see TJMemoScrollBar)
    AddMemoScrollBar(TCustomMemo(Ctrl));
  end;
  //the thumbnails: the style's scroll bars made scrolling jerk badly
  if SameText(Ctrl.ClassName, 'TJvImagesViewer') then
    Ctrl.StyleElements := [];
  if Ctrl is TWinControl then
    for i := 0 to TWinControl(Ctrl).ControlCount - 1 do
      KeepOwnColours(TWinControl(Ctrl).Controls[i]);
end;

{-----------------------------------------------------------------------------}

function ColourBrightness(aColor : TColor) : Integer;
var
  c : Longint;
begin
  c := ColorToRGB(aColor);
  Result := ((c and $FF) * 299 + ((c shr 8) and $FF) * 587 + ((c shr 16) and $FF) * 114) div 1000;
end;

{-----------------------------------------------------------------------------}

function ReadableTextColour(Fore, Back : TColor; Mode : Integer) : TColor;
var
  DarkBack : Boolean;
begin
  Result := Fore;
  if Mode = rtOff then
    Exit;
  if Abs(ColourBrightness(Fore) - ColourBrightness(Back)) >= 100 then
    Exit;
  DarkBack := ColourBrightness(Back) < 128;
  if Mode = rtGrey then
  begin
    if DarkBack then
      Result := $00B0B0B0
    else
      Result := $00505050;
  end
  else
  begin
    if DarkBack then
      Result := clWhite
    else
      Result := clBlack;
  end;
end;

{-----------------------------------------------------------------------------}

// these 2 functions are written by Werner Lehmann and come from the
// VT support newsgroup.
procedure SetObject(Tree: TBaseVirtualTree; Node: PVirtualNode; Obj: TObject);
var
  Data: pointer;
begin
  assert(Node <> nil);
  Data := Tree.GetNodeData(Node);
  assert(Data <> nil);
  TObject(Data^) := Obj;
end;

//------------------------------------------------------------------------------

function GetObject(Tree: TBaseVirtualTree; Node: PVirtualNode): TObject;
var
  Data: pointer;
begin
  if (Node <> nil) then
  begin
    Data := Tree.GetNodeData(Node);
    if Data = nil then
      Result := nil
    else
      Result := TObject(Data^);
  end
  else
    Result := nil
end;

{-----------------------------------------------------------------------------}

function VTMin(const A, B: Integer): Integer;  {save us linking in math.pas}
begin
  if A < B then
    Result := A
  else
    Result := B;
end;

{-----------------------------------------------------------------------------}

{TJVTConfig code}

{-----------------------------------------------------------------------------}

constructor TJVTConfig.Create();
begin
  inherited Create;
  _Font := TFont.Create;
  _iReadableText := rtBlackWhite;
end;

{-----------------------------------------------------------------------------}

constructor TJVTConfig.Create(Tree : PVirtualStringTree; Cap : String; TmpWallPaper : PString);
begin
  inherited Create();
  _Caption := Cap;
  _VT := Tree;
  _Font := TFont.Create;
  _BGImage := TmpWallPaper;
  _iReadableText := rtBlackWhite;
end;

{-----------------------------------------------------------------------------}

destructor TJVTConfig.Destroy();
begin
  FreeAndNil(_Font);
  inherited Destroy();
end;

{-----------------------------------------------------------------------------}

Function TJVTConfig.GetBGImage() : String;
begin
  Result := _BGImage^;
end;

{-----------------------------------------------------------------------------}

procedure TJVTConfig.SetBGImage(value : String);
begin
  _BGImage^ := Value;
end;

{-----------------------------------------------------------------------------}

Procedure TJVTConfig.Configure();
var
  i : Integer;
  HasBars : Boolean;
begin
  _VT^.Font.Assign(_Font);
  //the column headers are drawn by Windows (light), so their text keeps the
  //normal dark colour - with the list's text colour (e.g. light on a dark
  //list) it could not be read.
  //(with a VCL style the style draws the headers, then their text follows it)
  if not TStyleManager.IsCustomStyleActive then
    _VT^.Header.Font.Color := clWindowText;
  KeepOwnColours(_VT^);
  //the lists also keep the normal Windows border and scroll bars: the style's
  //own scroll bars made dragging the scroll bar of a long list very slow.
  //with a style the list keeps its border and column headers in the style
  //(seBorder); its own scroll bars are off then (TJVTScrollBars), so the
  //slow style scroll bars of the list don't come back.
  if TStyleManager.IsCustomStyleActive then
    _VT^.StyleElements := [seBorder]
  else
    _VT^.StyleElements := [];
  //...with a style, separate scroll bars of the style next to it (fast and
  //dark, see TJVTScrollBars) - made once per list.
  if TStyleManager.IsCustomStyleActive and not VTStyledScrollBars and
     (_VT^.Parent <> nil) then
  begin
    HasBars := False;
    for i := 0 to _VT^.ComponentCount - 1 do
      if _VT^.Components[i] is TJVTScrollBars then
        HasBars := True;
    if not HasBars then
      TJVTScrollBars.CreateFor(_VT^);
  end
  else if (_VT^.Parent <> nil) and (_KeyDiagDone.IndexOf(_VT^) < 0) then
  begin
    //TEST ONLY: key measurement without style for comparison
    _KeyDiagDone.Add(_VT^);
    TKeyDiag.Create(_VT^, nil);
  end;
  _VT^.Colors.FocusedSelectionColor := _ColourFocus;
  _VT^.Colors.FocusedSelectionBorderColor := _ColourFocus;
  _VT^.Colors.UnfocusedSelectionColor := _ColourUnfocus;
  _VT^.Colors.UnfocusedSelectionBorderColor := _ColourUnfocus;
  _VT^.Colors.HotColor := _ColourHotTrack;
  _VT^.Color := _ColourBackground;
  //the +/- buttons of the folder list: in the list's background with the text
  //colour (a white box stood out on dark backgrounds).
  _VT^.ButtonFillMode := fmTreeColor;
  _VT^.Colors.TreeLineColor := _Font.Color;
  //text of selected rows: the selection colours are free, so the text is kept
  //readable on them (if wanted).  A selected row of a list that isn't active
  //shows the list's text colour (VirtualTrees' default was a dark colour).
  RememberReadable(_VT^.Name, _iReadableText);
  _VT^.Colors.SelectionTextColor := ReadableTextColour(clHighlightText, _ColourFocus, _iReadableText);
  _VT^.Colors.UnfocusedColor := ReadableTextColour(_Font.Color, _ColourUnfocus, _iReadableText);

  with _VT^.TreeOptions do
  begin
    if _bShowGridlines then
      PaintOptions := (PaintOptions + [toShowHorzGridLines, toShowVertGridLines])
    else
      PaintOptions := (PaintOptions - [toShowHorzGridLines, toShowVertGridLines]);

    if _bRowSelect then
      SelectionOptions := (SelectionOptions + [toFullRowSelect])
    else
      SelectionOptions := (SelectionOptions - [toFullRowSelect]);

    if _bHotTrack then
      PaintOptions := PaintOptions+[TohotTrack]
    else
      PaintOptions := PaintOptions-[TohotTrack];

    if _bEnableBGImage then
      PaintOptions := PaintOptions + [toShowBackground]
    else
      PaintOptions := PaintOptions - [toShowBackground]

  end; //end of WITH block

  _VT^.ShowHint := _bShowHints;
  _VT^.SelectionCurveRadius := _iSelectionCurve;

//  _VT^.Header.Style := HSThickButtons;
  //hsXPStyle
  //hsFlatButtons
  //hsplates
  //hsThickButtons

end;

{-----------------------------------------------------------------------------}

Procedure TJVTConfig.LoadFromIni(var Ini : TMemIniFile);
var
  tmpFont : TFont;
begin
  _bShowGridlines := Ini.ReadBool(_VT^.Name, 'ShowGridlines', False);
  _bRowSelect := Ini.ReadBool(_VT^.Name, 'RowSelect', True);
  _bHotTrack := Ini.ReadBool(_VT^.Name, 'HotTrack', False);
  _bShowHints := Ini.ReadBool(_VT^.Name, 'ShowHints', False);
  _bEnableBGImage := Ini.ReadBool(_VT^.Name, 'EnableBGImage', False);
  if (_BGImage <> nil) and (_BGImage^ = '') then
    _BGImage^ := Ini.ReadString(_VT^.Name, 'BGImage', '');

  _iSelectionCurve := Ini.ReadInteger(_VT^.Name, 'SelectionCurve', 10);
  _iReadableText := Ini.ReadInteger(_VT^.Name, 'ReadableText', rtBlackWhite);
  RememberReadable(_VT^.Name, _iReadableText);

  _ColourFocus := StringToColor( Ini.ReadString(_VT^.Name, 'ColourFocus', 'clHighLight') );
  _ColourUnFocus := StringToColor( Ini.ReadString(_VT^.Name, 'ColourUnFocus', 'clBtnShadow') );
  _ColourHotTrack := StringToColor( Ini.ReadString(_VT^.Name, 'ColourHotTrack', 'clBlue') );
  _ColourBackground := StringToColor( Ini.ReadString(_VT^.Name, 'ColourBackground', 'cl3DLight') );

  tmpFont := TFont.Create;
  try
    ujWindowsMisc.GetWindowsFont(tmpFont, jwfMessage);
   // _Font.Assign(tmpFont);

    _Font.Name := ini.ReadString(_VT^.Name,'FontName', tmpFont.Name);
    if Ini.ValueExists(_VT^.Name,'FontColour') then
      _Font.Color := StringToColor( ini.ReadString(_VT^.Name,'FontColour', 'clBlack') )
    else
      _Font.Color := tmpFont.Color;

    _Font.Size := ini.ReadInteger(_VT^.Name,'FontSize', tmpFont.Size);

    if ini.ReadBool(_VT^.Name, 'FontBold', (fsbold in tmpFont.Style) ) then
      _Font.Style := _Font.Style + [fsBold];
    if ini.ReadBool(_VT^.Name, 'FontItalic', (fsItalic in TmpFont.Style)) then
      _Font.Style := _Font.Style + [fsItalic];
    if ini.ReadBool(_VT^.Name, 'FontUnderline', (fsUnderline in TmpFont.Style)) then
      _Font.Style := _Font.Style + [fsUnderline];
    if ini.ReadBool(_VT^.Name, 'FontStrike', (fsStrikeout in TmpFont.Style)) then
      _Font.Style := _Font.Style + [fsStrikeOut];
    
  finally
    FreeAndNil(tmpFont);
  end;
end;

{-----------------------------------------------------------------------------}

Procedure TJVTConfig.LoadFromTree();
begin

  //check there is a caption
  if _Caption = '' then
    _Caption := _VT^.Name;

  _Font.Assign(_VT^.Font);
  _ColourFocus := _VT^.Colors.FocusedSelectionColor;
  _ColourUnfocus := _VT^.Colors.UnfocusedSelectionColor;
  _ColourHotTrack := _VT^.Colors.HotColor;
  _ColourBackground := _VT^.Color;

  _bShowGridlines := (toShowHorzGridLines in _VT^.TreeOptions.PaintOptions);
  _bRowSelect := (toFullRowSelect in _VT^.TreeOptions.SelectionOptions);
  _bHotTrack := (toHotTrack in _VT^.TreeOptions.PaintOptions);
  _bShowHints := _VT^.ShowHint;
  _bEnableBGImage := (toShowBackground in _VT^.TreeOptions.PaintOptions);
  _iSelectionCurve := _VT^.SelectionCurveRadius;
  _iReadableText := RememberedReadable(_VT^.Name);

end;

{-----------------------------------------------------------------------------}

Procedure TJVTConfig.SaveToIni(var Ini : TMemIniFile);
begin
  Ini.WriteBool(_VT^.Name, 'ShowGridlines', _bShowGridlines);
  Ini.WriteBool(_VT^.Name, 'RowSelect', _bRowSelect);
  Ini.WriteBool(_VT^.Name, 'HotTrack', _bHotTrack);
  Ini.WriteBool(_VT^.Name, 'ShowHints', _bShowHints);
  Ini.WriteBool(_VT^.Name, 'EnableBGImage', _bEnableBGImage);
  if _BGImage <> nil then
    Ini.WriteString(_VT^.Name, 'BGImage', _BGImage^);

  Ini.WriteString(_VT^.Name, 'ColourFocus', ColorToString(_ColourFocus));
  Ini.WriteString(_VT^.Name, 'ColourUnFocus', ColorToString(_ColourUnfocus));
  Ini.WriteString(_VT^.Name, 'ColourHotTrack', ColorToString(_ColourHotTrack));
  Ini.WriteString(_VT^.Name, 'ColourBackground', ColorToString(_ColourBackground));

  ini.WriteString(_VT^.Name,'FontName', _font.Name);
  ini.WriteString(_VT^.Name,'FontColour', ColorToString(_Font.Color));
  ini.writeInteger(_VT^.Name,'FontSize', _Font.Size);

  ini.WriteBool(_VT^.Name, 'FontBold', (fsbold in _font.Style));
  ini.WriteBool(_VT^.Name, 'FontItalic', (fsItalic in _font.Style));
  ini.WriteBool(_VT^.Name, 'FontUnderline', (fsUnderLine in _font.Style));
  ini.WriteBool(_VT^.Name, 'FontStrike', (fsStrikeOut in _font.Style));

  ini.WriteInteger(_VT^.Name, 'SelectionCurve', _iSelectionCurve);
  ini.WriteInteger(_VT^.Name, 'ReadableText', _iReadableText);
  RememberReadable(_VT^.Name, _iReadableText);
end;

{-----------------------------------------------------------------------------}


initialization
  _ReadableModes := TStringList.Create;
  _KeyDiagDone := TList.Create;

finalization
  FreeAndNil(_ReadableModes);
  FreeAndNil(_KeyDiagDone);

end.
