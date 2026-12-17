unit uStyle;

{ Everything for the VCL styles (Appearance Options -> Layout -> Style, e.g. the
  dark "Carbon"): loading a style, and what QuickPlay's lists, text fields,
  thumbnails and symbols need to look right with one.

  Without a style (Windows look) nothing here changes anything: each routine
  that is called from other units checks that itself, see StyleActive. }

interface

uses Classes, Controls, Graphics, Forms, StdCtrls, VirtualTrees, JvImagesViewer;

type
  //sets font and colours of a text field in the media panel
  TStyleMemoProc = procedure(Memo : TMemo) of object;

  //True if a VCL style is used, False with the normal Windows look
  function StyleActive : Boolean;

  //sets the style named in settings.ini [Windows] VCLStyle=, from
  //styles\<name>.vsf in the QuickPlay folder.  Called once at the start, before
  //the windows are made (QP.dpr); empty = normal Windows look.
  procedure ApplyStyleFromSettings();
  //a system colour (clWindow...) as the style has it, for things that QuickPlay
  //draws itself; clBlue gets light on a dark style.  Without a style the colour
  //stays as it is.
  function StyleColour(Colour : TColor) : TColor;
  //the style paints only half of Windows' file dialogs (white list in a dark
  //frame) and needs the old Windows XP ones for it.  Between these two calls
  //dialogs are the normal ones of Windows.  Only for file and font dialogs: message
  //boxes would lose the style too.  See uFolderDialog.
  procedure SuspendStyledDialogs();
  procedure ResumeStyledDialogs();
  //names of the styles in styles\ (file names without .vsf)
  procedure ListStyles(List : TStrings);

  //the style would paint over the colours that QuickPlay sets itself (lists,
  //media panel): this keeps them for Ctrl and everything on it.
  procedure KeepOwnColours(Ctrl : TControl);
  //a list: own colours, border and headers of the style, fast scroll bars
  procedure StyleList(VT : TVirtualStringTree);
  //the list was shown or hidden (e.g. Card View): its separate scroll bars
  //(see StyleList) follow at once.  Without a style nothing happens.
  procedure UpdateListScrollBars(VT : TVirtualStringTree);
  //a text field that scrolls vertically: with a style it gets a scroll bar of
  //the style, else the Windows one
  procedure SetMemoVScroll(Memo : TCustomMemo);
  //the splitters next to a text field, as a line in the colour of the style
  procedure StyleSplitters(Memo : TCustomMemo);
  //a scroll bar of the style for the thumbnails
  procedure StyleThumbnails(View : TJvImagesViewer);
  //colours of a new tab of the media panel, before it is shown
  procedure PresetColours(Panel : TForm; Back : TColor; StyleMemo : TStyleMemoProc);
  //the image buttons of JVCL (TJvImgBtn) lost their icons with a style: they
  //are drawn the normal way again (light)
  procedure UnstyleImageButtons(Owner : TComponent);
  //a list with grey versions of the pictures of a 32 bit image list, for
  //disabled buttons and menu items on a dark background
  function MakeGreyImages(Owner : TComponent; Source : TImageList) : TImageList;

implementation

uses Winapi.Windows, Winapi.Messages, System.SysUtils, IniFiles, ExtCtrls, VirtualTrees.Types,
     Vcl.ImgList, Vcl.Themes, Vcl.Styles;

var
  //test switch (settings.ini [Windows] StyleListScrollBars=1): the lists keep
  //the scroll bars of the VCL style instead of the ones made here
  VTStyledScrollBars : Boolean = False;
  //what SuspendStyledDialogs switched off
  _DialogsSuspended : Boolean = False;
  _SavedSystemHooks : TStyleManager.TSystemHooks;

{-----------------------------------------------------------------------------}

function StyleActive : Boolean;
begin
  Result := TStyleManager.IsCustomStyleActive;
end;

{-----------------------------------------------------------------------------}

procedure ApplyStyleFromSettings();
var
  Ini : TMemIniFile;
  Name, FileName : String;
  Info : TStyleInfo;
begin
  Ini := TMemIniFile.Create(ExtractFilePath(ParamStr(0)) + 'dats\settings.ini');
  try
    Name := Trim(Ini.ReadString('Windows', 'VCLStyle', ''));
    VTStyledScrollBars := Ini.ReadBool('Windows', 'StyleListScrollBars', False);
  finally
    FreeAndNil(Ini);
  end;
  if Name = '' then
    Exit;
  FileName := ExtractFilePath(ParamStr(0)) + 'styles\' + Name + '.vsf';
  if not FileExists(FileName) then
    Exit;
  try
    if TStyleManager.IsValidStyle(FileName, Info) then
    begin
      try
        TStyleManager.LoadFromFile(FileName);
      except
        //already registered (e.g. linked into the exe): just use it
      end;
      TStyleManager.TrySetStyle(Info.Name, False);
    end;
  except
    //a broken style file: stay with the normal look
  end;
end;

{-----------------------------------------------------------------------------}

procedure ListStyles(List : TStrings);
var
  SR : TSearchRec;
  Dir : String;
begin
  List.Clear;
  Dir := ExtractFilePath(ParamStr(0)) + 'styles\';
  if FindFirst(Dir + '*.vsf', faAnyFile, SR) = 0 then
  try
    repeat
      List.Add(ChangeFileExt(SR.Name, ''));
    until FindNext(SR) <> 0;
  finally
    System.SysUtils.FindClose(SR);
  end;
end;

{-----------------------------------------------------------------------------}
{ Lists }

type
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
    FLastShown : Boolean;   //the list was visible at the last update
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

  //access to the list's protected RangeX / RangeY (size of the content)
  TVTAccess = class(TVirtualStringTree);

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
       (FLast[3] = PageX) and (FLast[4] = -FVT.OffsetY) and (FLast[5] = -FVT.OffsetX) and
       (FLastShown = FVT.Visible) then
      Exit;
    //only the position changed (scrolling): just move the scroll boxes.  Each
    //change of a styled scroll bar redraws it, and setting all its values on
    //every step (cursor keys at the edge of the list) made scrolling slow.
    SizeChanged := not ((FLast[0] = RangeY) and (FLast[1] = RangeX) and
                        (FLast[2] = PageY) and (FLast[3] = PageX));
    if not FVT.Visible and (FV.Visible or FH.Visible) then
      SizeChanged := True;
    //shown again (e.g. after the Card View): the bars come back
    if FVT.Visible <> FLastShown then
      SizeChanged := True;
    FLastShown := FVT.Visible;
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

//The style's own scroll bars made dragging the scroll bar of a long list very
//slow.  So the list keeps only its border and column headers in the style
//(seBorder) and gets separate scroll bars (TJVTScrollBars), once per list.
procedure StyleList(VT : TVirtualStringTree);
var
  i : Integer;
begin
  if (VT = nil) or not StyleActive then
    Exit;
  KeepOwnColours(VT);
  VT.StyleElements := [seBorder];
  if VTStyledScrollBars or (VT.Parent = nil) then
    Exit;
  for i := 0 to VT.ComponentCount - 1 do
    if VT.Components[i] is TJVTScrollBars then
      Exit;
  TJVTScrollBars.CreateFor(VT);
end;

{-----------------------------------------------------------------------------}

procedure UpdateListScrollBars(VT : TVirtualStringTree);
var
  i : Integer;
begin
  if VT = nil then
    Exit;
  for i := 0 to VT.ComponentCount - 1 do
    if VT.Components[i] is TJVTScrollBars then
      TJVTScrollBars(VT.Components[i]).UpdateBars();
end;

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
  if not StyleActive or (Memo.Parent = nil) then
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
  if not StyleActive then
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
    //the scroll box (thumb): the light part of the scroll bar.  The track of
    //these styles has the colour of the frames.  Measured above the middle,
    //where some styles draw grip lines.
    Details := StyleServices.GetElementDetails(tsThumbBtnVertNormal);
    StyleServices.DrawElement(Bmp.Canvas.Handle, Details, Rect(0, 0, 17, 60));
    Result := Bmp.Canvas.Pixels[8, 12];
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
  if StyleActive and (Memo.Parent <> nil) then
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

{-----------------------------------------------------------------------------}

//With a style the text field has no frame: the splitter next to it is a line in
//the colour of the style's scroll box (the form's colour was light or
//invisible, the style's colour values black).
procedure StyleSplitters(Memo : TCustomMemo);
var
  i : Integer;
begin
  if not StyleActive or (Memo = nil) or (Memo.Parent = nil) then
    Exit;
  for i := 0 to Memo.Parent.ControlCount - 1 do
    if Memo.Parent.Controls[i] is TSplitter then
    begin
      TSplitter(Memo.Parent.Controls[i]).ParentColor := False;
      TSplitter(Memo.Parent.Controls[i]).Color := StyleScrollTrackColour;
    end;
end;

{-----------------------------------------------------------------------------}
{ With a VCL style (dark mode): a dark scroll bar for the thumbnails.  They switch
  their own Windows scroll bar on by themselves and it stays light, so a normal
  TScrollBar (drawn by the style) lies exactly over it.  The thumbnails keep
  their size, so their columns don't change. }
type
  TThumbScrollBar = class(TComponent)
  private
    FView : TJvImagesViewer;
    FOld : TWndMethod;
    FBar : TScrollBar;
    FTimer : TTimer;       //range and position change in many ways: compared
    FApply : TTimer;       //dragging: shows the newest position
    FPending : Integer;    //position to show, -1: none
    FLastApply : Cardinal;
    FTracking : Boolean;
    FUpdating : Boolean;
    procedure ScrollTo(Pos : Integer);
    procedure UpdateBar;
    procedure BarScroll(Sender : TObject; ScrollCode : TScrollCode; var ScrollPos : Integer);
    procedure TimerTick(Sender : TObject);
    procedure ApplyTick(Sender : TObject);
    procedure Proc(var Msg : TMessage);
  public
    constructor CreateFor(View : TJvImagesViewer);
  end;

  //access to the protected BorderStyle
  TViewAccess = class(TJvImagesViewer);

constructor TThumbScrollBar.CreateFor(View : TJvImagesViewer);
begin
  inherited Create(View);  //freed with the thumbnails
  FView := View;
  FPending := -1;
  TViewAccess(View).BorderStyle := bsNone;  //its frame stayed light

  FBar := TScrollBar.Create(Self);
  FBar.Kind := sbVertical;
  FBar.Visible := False;
  FBar.TabStop := False;
  FBar.Parent := View.Parent;
  FBar.OnScroll := BarScroll;

  FApply := TTimer.Create(Self);
  FApply.Enabled := False;
  FApply.Interval := 15;
  FApply.OnTimer := ApplyTick;

  FTimer := TTimer.Create(Self);
  FTimer.Interval := 250;
  FTimer.OnTimer := TimerTick;

  FOld := View.WindowProc;
  View.WindowProc := Proc;
end;

procedure TThumbScrollBar.ScrollTo(Pos : Integer);
begin
  FApply.Enabled := False;
  FPending := -1;
  FLastApply := GetTickCount;
  if Pos = FView.VertScrollBar.Position then
    Exit;
  FUpdating := True;
  try
    FView.ScrollBy(0, Pos - FView.VertScrollBar.Position);
    FView.Invalidate;
    FView.Update;
  finally
    FUpdating := False;
  end;
end;

procedure TThumbScrollBar.UpdateBar;
var
  R : TRect;
  BarWidth, Border, Page, Range : Integer;
begin
  if FUpdating or FTracking or (csDestroying in FView.ComponentState) or
     not FView.HandleAllocated then
    Exit;
  FUpdating := True;
  try
    //only where the thumbnails show their own one
    if not FView.Visible or
       (GetWindowLong(FView.Handle, GWL_STYLE) and WS_VSCROLL = 0) then
    begin
      FBar.Visible := False;
      Exit;
    end;

    BarWidth := GetSystemMetrics(SM_CXVSCROLL);
    Border := (FView.Width - FView.ClientWidth - BarWidth) div 2;
    if Border < 0 then
      Border := 0;
    R := Rect(FView.Left + FView.Width - Border - BarWidth, FView.Top + Border,
              FView.Left + FView.Width - Border, FView.Top + FView.Height - Border);
    if not EqualRect(FBar.BoundsRect, R) then
    begin
      FBar.BoundsRect := R;
      //(Windows may have drawn the light one over it while the size changed)
      FBar.BringToFront;
      FBar.Invalidate;
    end;

    Page := FView.ClientHeight;
    Range := FView.VertScrollBar.Range;
    if (Page > 0) and (Range > Page) and
       ((FBar.Max <> Range - 1) or (FBar.PageSize <> Page)) then
    begin
      FBar.PageSize := 0;
      FBar.Max := Range - 1;
      FBar.PageSize := Page;
      FBar.LargeChange := Page;
      FBar.SmallChange := FView.VertScrollBar.Increment;
    end;
    if FBar.Position <> FView.VertScrollBar.Position then
      FBar.Position := FView.VertScrollBar.Position;

    if not FBar.Visible then
    begin
      FBar.Visible := True;
      FBar.BringToFront;
    end;
  finally
    FUpdating := False;
  end;
end;

procedure TThumbScrollBar.BarScroll(Sender : TObject; ScrollCode : TScrollCode;
  var ScrollPos : Integer);
begin
  if FUpdating then
    Exit;
  if ScrollCode = scTrack then
  begin
    //at most one step every 15 ms; a position that comes sooner is kept and
    //shown by the timer (the newest one wins).
    FTracking := True;
    if GetTickCount - FLastApply < 15 then
    begin
      FPending := ScrollPos;
      FApply.Enabled := True;
    end
    else
      ScrollTo(ScrollPos);
    Exit;
  end;
  FTracking := False;
  ScrollTo(ScrollPos);
end;

procedure TThumbScrollBar.ApplyTick(Sender : TObject);
begin
  FApply.Enabled := False;
  if FPending >= 0 then
    ScrollTo(FPending);
end;

procedure TThumbScrollBar.TimerTick(Sender : TObject);
begin
  if (FView.Parent <> nil) and FView.Parent.Showing then
    UpdateBar;
end;

procedure TThumbScrollBar.Proc(var Msg : TMessage);
begin
  //the edge of the window: without a frame that is only the light scroll bar,
  //which is covered.  Not drawn at all, else it flashed up now and then.
  if Msg.Msg = WM_NCPAINT then
  begin
    Msg.Result := 0;
    Exit;
  end;
  FOld(Msg);
  case Msg.Msg of
    WM_VSCROLL, WM_MOUSEWHEEL, CM_MOUSEWHEEL, WM_KEYDOWN, WM_SIZE,
    WM_WINDOWPOSCHANGED, WM_SHOWWINDOW, CM_VISIBLECHANGED :
      UpdateBar;
  end;
end;

procedure StyleThumbnails(View : TJvImagesViewer);
begin
  if StyleActive then
    TThumbScrollBar.CreateFor(View);
end;

{-----------------------------------------------------------------------------}
{ Colours and symbols }

procedure SuspendStyledDialogs();
begin
  if _DialogsSuspended or not StyleActive then
    Exit;
  _SavedSystemHooks := TStyleManager.SystemHooks;
  TStyleManager.SystemHooks := [];
  _DialogsSuspended := True;
end;

procedure ResumeStyledDialogs();
begin
  if not _DialogsSuspended then
    Exit;
  TStyleManager.SystemHooks := _SavedSystemHooks;
  _DialogsSuspended := False;
end;

{-----------------------------------------------------------------------------}

function Brightness(Colour : TColor) : Integer;  //0..255
begin
  Colour := ColorToRGB(Colour);
  Result := (GetRValue(Colour) * 299 + GetGValue(Colour) * 587 + GetBValue(Colour) * 114) div 1000;
end;

{-----------------------------------------------------------------------------}

function StyleColour(Colour : TColor) : TColor;
begin
  Result := Colour;
  if not StyleActive then
    Exit;
  if Colour = clBlue then
  begin
    if Brightness(StyleServices.GetSystemColor(clWindow)) < 128 then
      Result := $00FFC080;   //light blue
  end
  else
    Result := StyleServices.GetSystemColor(Colour);
end;

{-----------------------------------------------------------------------------}

procedure KeepOwnColours(Ctrl : TControl);
var
  i : Integer;
begin
  //(without a style nothing is changed)
  if (Ctrl = nil) or not StyleActive then
    Exit;
  //scroll bars on their own are there to be drawn by the style
  if Ctrl is TScrollBar then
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

// With a VCL style (dark mode) a new tab gets the colours of the media panel
// before it is shown.  Otherwise it has the light Windows colours until it is
// filled, and flashed white (also when another tab is selected).
procedure PresetColours(Panel : TForm; Back : TColor; StyleMemo : TStyleMemoProc);
var
  i : Integer;
  Area : TComponent;
begin
  if not StyleActive then
    Exit;
  //(the QuickPlay tab sets its colours itself when it is created)
  if not SameText(Panel.ClassName, 'TTabQuickPlay') then
    Panel.Color := Back;
  Area := Panel.FindComponent('PanImageArea');
  if Area is TPanel then
  begin
    TPanel(Area).ParentBackground := False;
    TPanel(Area).Color := Back;
  end;
  //the bar with the arrows: text in the colour of the style, but in the grey of
  //the arrows (back.png, next.png) if that is hard to read on the background
  Area := Panel.FindComponent('PanImgControls');
  if Area is TPanel then
  begin
    TPanel(Area).ParentBackground := False;
    TPanel(Area).Color := Back;
    TPanel(Area).Font.Color := StyleServices.GetStyleFontColor(sfTextLabelNormal);
    if Abs(Brightness(TPanel(Area).Font.Color) - Brightness(Back)) < 100 then
      TPanel(Area).Font.Color := $0094877D;
  end;
  for i := 0 to Panel.ComponentCount - 1 do
    if Panel.Components[i] is TMemo then
      StyleMemo(TMemo(Panel.Components[i]))
    else if Panel.Components[i] is TJvImagesViewer then
      TJvImagesViewer(Panel.Components[i]).Color := Back;
end;

{-----------------------------------------------------------------------------}

procedure UnstyleImageButtons(Owner : TComponent);
var
  i : Integer;
begin
  if (Owner = nil) or not StyleActive then
    Exit;
  for i := 0 to Owner.ComponentCount - 1 do
    if (Owner.Components[i] is TControl) and
       SameText(Owner.Components[i].ClassName, 'TJvImgBtn') then
      TControl(Owner.Components[i]).StyleElements := [];
end;

{-----------------------------------------------------------------------------}

function MakeGreyImages(Owner : TComponent; Source : TImageList) : TImageList;
var
  OnBlack, OnWhite, Bmp : Graphics.TBitmap;
  B, W, Px : PRGBQuad;
  i, x, y, Alpha, Light : Integer;

  function NewBitmap : Graphics.TBitmap;
  begin
    Result := Graphics.TBitmap.Create;
    Result.PixelFormat := pf32bit;
    Result.SetSize(Source.Width, Source.Height);
  end;

  procedure DrawOn(Dest : Graphics.TBitmap; Back : TColor);
  begin
    Dest.Canvas.Brush.Color := Back;
    Dest.Canvas.FillRect(Rect(0, 0, Dest.Width, Dest.Height));
    Source.Draw(Dest.Canvas, 0, 0, i);
  end;

begin
  Result := TImageList.Create(Owner);
  Result.ColorDepth := cd32Bit;
  Result.Width := Source.Width;
  Result.Height := Source.Height;
  OnBlack := NewBitmap;
  OnWhite := NewBitmap;
  Bmp := NewBitmap;
  try
    for i := 0 to Source.Count - 1 do
    begin
      //each picture is drawn on black and on white: where both look the same it
      //is solid, where they differ the background shines through.
      DrawOn(OnBlack, clBlack);
      DrawOn(OnWhite, clWhite);
      for y := 0 to Bmp.Height - 1 do
      begin
        B := OnBlack.ScanLine[y];
        W := OnWhite.ScanLine[y];
        Px := Bmp.ScanLine[y];
        for x := 0 to Bmp.Width - 1 do
        begin
          Alpha := 255 - (Integer(W^.rgbGreen) - Integer(B^.rgbGreen));
          if Alpha < 0 then Alpha := 0;
          if Alpha > 255 then Alpha := 255;
          Light := 0;
          if Alpha > 0 then
          begin
            Light := (B^.rgbRed * 30 + B^.rgbGreen * 59 + B^.rgbBlue * 11) * 255 div (Alpha * 100);
            if Light > 255 then Light := 255;
            //medium grey, that can be seen on light and dark
            Light := 95 + Light * 80 div 255;
          end;
          Px^.rgbRed := Light;
          Px^.rgbGreen := Light;
          Px^.rgbBlue := Light;
          Px^.rgbReserved := Alpha * 60 div 100;
          Inc(B);
          Inc(W);
          Inc(Px);
        end;
      end;
      Result.Add(Bmp, nil);
    end;
  finally
    OnBlack.Free;
    OnWhite.Free;
    Bmp.Free;
  end;
end;

{-----------------------------------------------------------------------------}

initialization
  //with a style the thumbnails get no style hook: the style's scroll bars made
  //dragging the scroll bar jerk badly.  The plain TStyleHook does nothing, so
  //they keep the Windows scroll bar (TThumbScrollBar covers it).
  TStyleManager.Engine.RegisterStyleHook(TJvImagesViewer, TStyleHook);

end.
