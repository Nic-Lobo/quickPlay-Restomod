unit uCardView;

{ Card View: the games of the ROM list as a grid of cards instead of rows
  (View -> Card View, Ctrl+K).

  The cards are only another way of showing the ROM list (VTRoms): they show
  its visible games in its order, and a card that is clicked selects that game
  in the list.  Filter, sorting, the media panel, the context menu and starting
  a game all stay the ROM list's.  Only the cards that can be seen are drawn,
  so a system with many games scrolls as fast as one with few.

  Colours and font are the ROM list's (Appearance Options).  With a VCL style
  (dark mode) the list's colours are kept as well (uStyle.KeepOwnColours), and
  the scroll bar is a normal TScrollBar that the style draws.

  Pictures: from the image tabs of the media panel for the media type
  CurrentPicture (the one chosen in the box); a game without it gets the first
  one it has of SearchOrder (e.g. 'Titles;ScreenShots').  The tab of a media type is the one with its name or its
  folder (see fMediaFolders, e.g. ...\snaps), on or off; without one the folder
  next to the other media folders of the system is used.  Another name
  in the settings is a tab's caption or the last folder of its path.  A system that
  has none of them: its first image tab.

  Typing searches the games by name, as in the ROM list (the same pause ends
  a search: IncrementalSearchTimeout of the list; the same letter again
  goes on to the next game with it).  Space without a search: OnInfoKey
  (the list shows/hides the game info with it).

  Filter bar (PlaceInFilterBar): a button to switch ('Cards' in the list,
  'List' with the cards), a box for the picture on the cards (the tabs
  of the media folders, see fMediaFolders: the choice is CurrentPicture), and the 'Row Height' slider
  becomes 'Card Size' while the cards are shown.

  Background: the ROM list's background picture (its folder's or the default
  one), tiled; it stands still while the cards scroll over it (the cards lie
  on it, not transparent).

  A game whose file is missing gets a red X on its picture, as the ROM list
  shows it (same check, ROM.Exists).  Only the paths and
  the search filter of that tab are read; the search itself and the loading
  run here, in a thread of their own (TCardLoader, GDI+), only for the cards
  that can be seen.  The scaled pictures are kept in a cache of their own
  (at most MAX_CACHE).  Pictures inside zip files are not shown (yet).

  Settings: its own file dats\CardView.ini ([CardView] Enabled, CardWidth,
  CurrentPicture, SearchOrder), so the rest of QuickPlay's settings stay untouched. }

interface

uses Winapi.Windows, Winapi.Messages, System.Classes, System.SysUtils, System.Types,
     System.Generics.Collections,
     Vcl.Controls, Vcl.Graphics, Vcl.StdCtrls, Vcl.Menus, Vcl.Forms,
     Vcl.ComCtrls, Vcl.Buttons,
     VirtualTrees, VirtualTrees.Types, uMediaSystemClass;

type
  //right click on a card (or the menu key): show the ROM list's menu for Node
  //(nil: no game under the mouse)
  TCardPopupEvent = procedure(Sender : TObject; Node : PVirtualNode;
                              const ScreenPos : TPoint) of object;

  //where the pictures of a media type are looked for: the folders, with the
  //search settings of a tab (TJMediaTab)
  TMediaSource = record
    Tab : TObject;
    OwnTab : Boolean;         //False: only the search settings are the tab's
    Dirs : TArray<String>;
  end;

  //the media panel settings (tabs, paths) of the system of a game
  TCardMediaSystemEvent = function(Sender : TObject; Node : PVirtualNode) : TJMediaSystem of object;

  //a picture in the cache, scaled to the card
  TCardImage = class
  public
    Bmp : Vcl.Graphics.TBitmap;   //nil: the game has no picture
    LastUse : Cardinal;           //for throwing out the oldest ones
    destructor Destroy; override;
  end;

  TQPCardView = class(TCustomControl)
  private
    FVT : TVirtualStringTree;
    FBar : TScrollBar;
    FMenuItem : TMenuItem;
    FItems : array of PVirtualNode;  //the visible games of the list, in its order
    FCount : Integer;
    FDirty : Boolean;          //the list changed: FItems is built again before use
    FSel : Integer;            //index of the list's focused game in FItems, -1: none
    FTopY : Integer;           //scroll position in pixels
    FCardW, FCardH : Integer;  //size of a card
    FPicH : Integer;           //height of the picture on a card
    FNameH, FInfoH : Integer;  //height of the name line and of an info line
    FCols : Integer;           //cards per row
    FLeft : Integer;           //left edge of the first column (the rows are centred)
    //what the scroll bar was set up for (see UpdateBar)
    FBarCols, FBarCardH, FBarPage, FBarCount : Integer;
    FActive : Boolean;
    FSelecting : Boolean;      //the cards themselves change the list's focus
    FLoading : Boolean;        //reading the settings: nothing is saved
    FSettingsFile : String;
    FAllowWrite : Boolean;
    FOnRun : TNotifyEvent;
    FOnPopup : TCardPopupEvent;
    FOnGetMediaSystem : TCardMediaSystemEvent;
    //pictures
    FPicture : String;         //media type (or tab) chosen for the cards
    FSearchOrder : String;     //those for games without it, ';' between them
    FLoader : TThread;         //TCardLoader
    FCache : TObjectDictionary<String, TCardImage>;
    FGen : Integer;            //counts up when the cache is cleared
    FUse : Cardinal;           //counts the paints (TCardImage.LastUse)
    FImageW, FImageH : Integer;  //size the cached pictures were made for
    FNoImage : Vcl.Graphics.TBitmap;  //noimagefound.png/.jpg at that size
    FNoImageTried : Boolean;
    //quick search by typing
    FSearch : String;
    FSearchTick : Cardinal;
    FOnInfoKey : TNotifyEvent;
    //filter bar: switch button, size slider (shared with the row height)
    FButton : TSpeedButton;
    FImageBox : TComboBox;       //what is shown on the cards: names of the tabs
    FBoxTypes : TStringList;     //their media types
    FSlider : TTrackBar;
    FSliderLabel : TLabel;
    FSliderCaption : String;     //the slider's own caption (Row Height)
    FRowPos : Integer;           //the slider's own position while it is Card Size
    FOldSliderUp : TMouseEvent;
    //background picture of the ROM list, as a bitmap (made again when it changes)
    FBackSrc : TGraphic;
    FBackBmp : Vcl.Graphics.TBitmap;
    procedure SyncFilterBar;
    procedure ButtonClick(Sender : TObject);
    procedure ImageBoxChange(Sender : TObject);
    procedure ImageBoxDropDown(Sender : TObject);
    procedure SelectImageBox;
    procedure FillImageBox;
    procedure PaintBackground;
    procedure SliderMouseUp(Sender : TObject; Button : TMouseButton; Shift : TShiftState; X, Y : Integer);
    function SliderToWidth(Pos : Integer) : Integer;
    function WidthToSlider(Width : Integer) : Integer;
    procedure SetActive(Value : Boolean);
    procedure SetCardWidth(Value : Integer);
    procedure EnsureItems;
    procedure Layout;
    procedure UpdateBar;
    procedure SetTopY(Value : Integer);
    function VisibleRange(out First, Last : Integer) : Boolean;
    function VisibleImagesLoaded : Boolean;
    function Cols : Integer;
    function RowHeight : Integer;
    function ContentHeight : Integer;
    function CardRect(Index : Integer) : TRect;
    function IndexAt(X, Y : Integer) : Integer;
    function IndexOfNode(Node : PVirtualNode) : Integer;
    procedure SelectIndex(Index : Integer);
    procedure ScrollToIndex(Index : Integer);
    procedure DrawCard(Index : Integer; const R : TRect);
    procedure DrawMissingMark(const P : TRect);
    procedure BarScroll(Sender : TObject; ScrollCode : TScrollCode; var ScrollPos : Integer);
    procedure MenuClick(Sender : TObject);
    procedure VTStructureChange(Sender : TBaseVirtualTree; Node : PVirtualNode;
                                Reason : TChangeReason);
    procedure VTFocusChanged(Sender : TBaseVirtualTree; Node : PVirtualNode;
                             Column : TColumnIndex);
    procedure SaveSettings;
    function CardKey(Index : Integer) : String;
    function PicBackColour : TColor;
    function FindSources(Sys : TJMediaSystem) : TArray<TMediaSource>;
    procedure ForgetMissingImages;
    procedure RequestImages(First, Last : Integer);
    procedure StoreImage(const Key : String; Bmp : Vcl.Graphics.TBitmap);
    procedure TrimCache;
    procedure ClearImages;
    function NoImageBitmap : Vcl.Graphics.TBitmap;
    procedure ImageArrived(const Key : String; Gen, W, H : Integer; const Pixels : TBytes);
    procedure WMEraseBkgnd(var Msg : TWMEraseBkgnd); message WM_ERASEBKGND;
    procedure WMGetDlgCode(var Msg : TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure Notification(AComponent : TComponent; Operation : TOperation); override;
    procedure Paint; override;
    procedure Resize; override;
    procedure KeyDown(var Key : Word; Shift : TShiftState); override;
    procedure KeyPress(var Key : Char); override;
    procedure MouseDown(Button : TMouseButton; Shift : TShiftState; X, Y : Integer); override;
    procedure DblClick; override;
    function DoMouseWheel(Shift : TShiftState; WheelDelta : Integer;
                          MousePos : TPoint) : Boolean; override;
    procedure DoContextPopup(MousePos : TPoint; var Handled : Boolean); override;
    procedure DoEnter; override;
    procedure DoExit; override;
  public
    //lies over the ROM list (same parent); settings in CardView.ini in aCfgDir
    //(the folder of settings.ini)
    constructor CreateFor(aVT : TVirtualStringTree; const aCfgDir : String;
                          aAllowWrite : Boolean);
    destructor Destroy; override;
    //the menu item 'Card View' (Ctrl+K), inserted into Menu at Index
    procedure AddToMenu(Menu : TMenuItem; Index : Integer);
    //the list was filtered or sorted: the cards follow
    procedure ListChanged;
    //draw the cards now (another folder with a held key), waiting up to MaxMs
    //for the pictures of the cards that can be seen
    procedure DrawWithImages(MaxMs : Cardinal);
    //focus the cards if they are shown, else the ROM list
    procedure FocusList;
    //a step from the game controller (VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT,
    //VK_PRIOR, VK_NEXT).  False: nothing that way (left or right edge of a row),
    //so the caller can move on to the folder tree or the media panel.
    function PadKey(Key : Word) : Boolean;
    property Active : Boolean read FActive write SetActive;
    property CardWidth : Integer read FCardW write SetCardWidth;
    //Enter or double click on a card: start the focused game of the list
    property OnRun : TNotifyEvent read FOnRun write FOnRun;
    property OnPopup : TCardPopupEvent read FOnPopup write FOnPopup;
    //where the pictures of a game are (its system's media panel tabs)
    property OnGetMediaSystem : TCardMediaSystemEvent read FOnGetMediaSystem write FOnGetMediaSystem;
    //the filter bar above the list: the button 'Cards' after After, then
    //the slider (Row Height, Card Size while the cards are shown) and its label
    procedure PlaceInFilterBar(After : TControl; Slider : TTrackBar; SliderLabel : TLabel);
    //the media panel settings changed: all pictures are searched again
    procedure RefreshImages;
    //the names of the media folders changed (fMediaFolders)
    procedure MediaFoldersChanged;
    //Space without a quick search going on
    property OnInfoKey : TNotifyEvent read FOnInfoKey write FOnInfoKey;
  end;

var
  //a lighter area behind the picture of a card (Appearance Options -> Media
  //Panel); False: the whole card has one colour.  Set by fMain.
  CardPicArea : Boolean = True;

//the look of a card, also for the thumbnails of the media panel (ftabThumbBrowser):
//its colours (selected: those of the ROM list VT) on a background Back with text Text
procedure CardColours(VT : TVirtualStringTree; Back, Text : TColor; Selected, Focused : Boolean;
                      out CardBack, CardText : TColor);
//the empty card R with the place for the picture P
procedure DrawCardFrame(Canvas : TCanvas; const R, P : TRect; CardBack, CardText : TColor);

implementation

uses Winapi.CommCtrl, System.IniFiles, System.SyncObjs, System.Generics.Defaults, System.StrUtils, System.Math,
     Winapi.GDIPAPI, Winapi.GDIPOBJ,
     uRom, uJVirtualTree, uStyle, uMediaTabClass, uMediaMiscTypes, uPngAlpha,
     Vcl.Dialogs, fMediaFolders;

const
  SETTINGS_FILE = 'CardView.ini';
  SECTION = 'CardView';
  DEF_CARD_WIDTH = 200;
  MIN_CARD_WIDTH = 120;
  MAX_CARD_WIDTH = 480;
  CARD_WIDTH_STEP = 20;   //Ctrl + mouse wheel
  GAP = 10;               //space between the cards
  PAD = 8;                //space inside a card
  DEF_PICTURE = TYPE_TITLES;
  DEF_SEARCH_ORDER = TYPE_TITLES + ';' + TYPE_SCREENSHOTS;
  MAX_CACHE = 300;        //pictures kept (about 100 KB each at the default size)

{-----------------------------------------------------------------------------}

//a colour of the list as it is drawn (system colours, with a style its colours)
function ListColour(Colour : TColor) : TColor;
begin
  Result := ColorToRGB(StyleColour(Colour));
end;

//A mixed with B (Percent of B)
function Mix(A, B : TColor; Percent : Integer) : TColor;
begin
  A := ColorToRGB(A);
  B := ColorToRGB(B);
  Result := TColor(RGB((GetRValue(A) * (100 - Percent) + GetRValue(B) * Percent) div 100,
                (GetGValue(A) * (100 - Percent) + GetGValue(B) * Percent) div 100,
                (GetBValue(A) * (100 - Percent) + GetBValue(B) * Percent) div 100));
end;

procedure CardColours(VT : TVirtualStringTree; Back, Text : TColor; Selected, Focused : Boolean;
                      out CardBack, CardText : TColor);
begin
  if Selected then
  begin
    if Focused then
    begin
      CardBack := ListColour(VT.Colors.FocusedSelectionColor);
      CardText := ListColour(VT.Colors.SelectionTextColor);
    end
    else
    begin
      CardBack := ListColour(VT.Colors.UnfocusedSelectionColor);
      CardText := ListColour(VT.Colors.UnfocusedColor);
    end;
  end
  else
  begin
    CardBack := Mix(Back, Text, 7);
    CardText := Text;
  end;
end;

procedure DrawCardFrame(Canvas : TCanvas; const R, P : TRect; CardBack, CardText : TColor);
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := CardBack;
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Color := Mix(CardBack, CardText, 20);
  Canvas.RoundRect(R.Left, R.Top, R.Right, R.Bottom, 8, 8);
  if CardPicArea then
  begin
    Canvas.Brush.Color := Mix(CardBack, CardText, 12);
    Canvas.FillRect(P);
  end;
end;

//the settings had the names of the folders before: their media types, so the choice
//stays when a folder gets another name
function ToMediaTypes(const aNames : String) : String;
var
  Names : TStringList;
  i : Integer;
  Name : String;
begin
  Result := '';
  Names := TStringList.Create;
  try
    Names.StrictDelimiter := True;
    Names.Delimiter := ';';
    Names.DelimitedText := aNames;
    for i := 0 to Names.Count - 1 do
    begin
      Name := Trim(Names[i]);
      if Name = '' then
        Continue;
      if (not IsMediaType(Name)) and (TypeOfFolder(Name) <> '') then
        Name := TypeOfFolder(Name);
      if Result <> '' then
        Result := Result + ';';
      Result := Result + Name;
    end;
  finally
    FreeAndNil(Names);
  end;
end;

//TTrackBar keeps OnMouseUp protected (fMain has its own TTrackBar that
//shows it); this gives the Card View access to it
type
  TTrackBarAccess = class(Vcl.ComCtrls.TTrackBar);

//'A  .  B', or only the one that is there
function JoinInfo(const A, B : String) : String;
begin
  if (A <> '') and (B <> '') then
    Result := A + '  ' + #$00B7 + '  ' + B
  else
    Result := A + B;
end;

{-----------------------------------------------------------------------------}
{ Pictures: finding and scaling (also used in the loader thread, so only
  GDI+ and plain memory here, no VCL graphics) }

function IsImageFile(const Name : String) : Boolean;
var
  Ext : String;
begin
  Ext := LowerCase(ExtractFileExt(Name));
  Result := (Ext = '.png') or (Ext = '.jpg') or (Ext = '.jpeg') or (Ext = '.bmp') or
            (Ext = '.gif') or (Ext = '.tif') or (Ext = '.tiff');
end;

//the first picture that matches Filter (e.g. 'Name.*') in the folders, as the
//media panel searches (zip files are left out)
function FindImageFile(const Dirs : TArray<String>; const Filter : String) : String;
var
  Dir, Path : String;
  SR : TSearchRec;
begin
  Result := '';
  for Dir in Dirs do
  begin
    if (Dir = '') or SameText(ExtractFileExt(Dir), '.zip') or not DirectoryExists(Dir) then
      Continue;
    Path := IncludeTrailingPathDelimiter(Dir);
    if FindFirst(Path + Filter, faAnyFile, SR) = 0 then
    try
      repeat
        if ((SR.Attr and faDirectory) = 0) and IsImageFile(SR.Name) then
          Exit(Path + SR.Name);
      until FindNext(SR) <> 0;
    finally
      System.SysUtils.FindClose(SR);
    end;
  end;
end;

//loads a picture and scales it to fit into MaxW x MaxH (keeping its shape),
//on the colour Back; Pixels: W x H, 4 bytes each (blue, green, red, alpha)
function ScaleImageFile(const FileName : String; MaxW, MaxH : Integer; Back : TColor;
  out W, H : Integer; out Pixels : TBytes) : Boolean;
var
  Img : TGPImage;
  Bmp : TGPBitmap;
  G : TGPGraphics;
  Data : TBitmapData;
  IW, IH, y : Integer;
  C : Cardinal;
begin
  Result := False;
  W := 0;
  H := 0;
  Pixels := nil;
  if (MaxW < 1) or (MaxH < 1) then
    Exit;
  Img := TGPImage.Create(FileName);
  try
    if Img.GetLastStatus <> Ok then
      Exit;
    IW := Img.GetWidth;
    IH := Img.GetHeight;
    if (IW < 1) or (IH < 1) then
      Exit;
    if Int64(IW) * MaxH > Int64(IH) * MaxW then
    begin
      W := MaxW;
      H := Int64(IH) * MaxW div IW;
    end
    else
    begin
      H := MaxH;
      W := Int64(IW) * MaxH div IH;
    end;
    if W < 1 then
      W := 1;
    if H < 1 then
      H := 1;

    Bmp := TGPBitmap.Create(W, H, PixelFormat32bppARGB);
    try
      G := TGPGraphics.Create(Bmp);
      try
        G.SetInterpolationMode(InterpolationModeHighQualityBicubic);
        G.SetPixelOffsetMode(PixelOffsetModeHighQuality);
        C := ColorToRGB(Back);
        G.Clear(MakeColor(255, GetRValue(C), GetGValue(C), GetBValue(C)));
        G.DrawImage(Img, 0, 0, W, H);
      finally
        G.Free;
      end;
      if Bmp.LockBits(MakeRect(0, 0, W, H), ImageLockModeRead, PixelFormat32bppARGB, Data) <> Ok then
        Exit;
      try
        SetLength(Pixels, W * H * 4);
        for y := 0 to H - 1 do
          Move(PByte(NativeInt(Data.Scan0) + NativeInt(y) * Data.Stride)^, Pixels[y * W * 4], W * 4);
      finally
        Bmp.UnlockBits(Data);
      end;
      Result := True;
    finally
      Bmp.Free;
    end;
  finally
    Img.Free;
  end;
end;

//(main thread only)
function PixelsToBitmap(W, H : Integer; const Pixels : TBytes) : Vcl.Graphics.TBitmap;
var
  y : Integer;
begin
  Result := Vcl.Graphics.TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(W, H);
  for y := 0 to H - 1 do
    Move(Pixels[y * W * 4], Result.ScanLine[y]^, W * 4);
end;

{-----------------------------------------------------------------------------}
{ The loader thread: searches and scales the pictures of the cards that can be
  seen.  The cards hand it the whole list of what they still need at each paint
  (SetJobs), so pictures of cards that were scrolled away are not loaded. }

type
  //one image tab: where to look and for what
  TCardSource = record
    Filter : String;
    Dirs : TArray<String>;
  end;

  TCardJob = record
    Key : String;
    Sources : TArray<TCardSource>;  //in order: the first picture found is used
    MaxW, MaxH : Integer;
    Back : TColor;
    Gen : Integer;
  end;

  TCardLoader = class(TThread)
  private
    FView : TQPCardView;
    FLock : TCriticalSection;
    FWake : TEvent;
    FJobs : TList<TCardJob>;
    FCurrent : String;   //key of the picture being loaded now
    function NextJob(out Job : TCardJob) : Boolean;
    procedure Process(const Job : TCardJob);
  protected
    procedure Execute; override;
    procedure TerminatedSet; override;
  public
    constructor Create(aView : TQPCardView);
    destructor Destroy; override;
    procedure SetJobs(const Jobs : TArray<TCardJob>);
  end;

constructor TCardLoader.Create(aView : TQPCardView);
begin
  FView := aView;
  FLock := TCriticalSection.Create;
  FWake := TEvent.Create(nil, False, False, '');
  FJobs := TList<TCardJob>.Create;
  FreeOnTerminate := False;
  inherited Create(False);
end;

destructor TCardLoader.Destroy;
begin
  inherited Destroy;   //stops the thread and waits for it
  FreeAndNil(FJobs);
  FreeAndNil(FWake);
  FreeAndNil(FLock);
end;

procedure TCardLoader.TerminatedSet;
begin
  inherited TerminatedSet;
  FWake.SetEvent;
end;

procedure TCardLoader.SetJobs(const Jobs : TArray<TCardJob>);
var
  i : Integer;
begin
  FLock.Enter;
  try
    FJobs.Clear;
    for i := 0 to High(Jobs) do
      if Jobs[i].Key <> FCurrent then   //(already on its way)
        FJobs.Add(Jobs[i]);
  finally
    FLock.Leave;
  end;
  if Length(Jobs) > 0 then
    FWake.SetEvent;
end;

function TCardLoader.NextJob(out Job : TCardJob) : Boolean;
begin
  FLock.Enter;
  try
    Result := FJobs.Count > 0;
    if Result then
    begin
      Job := FJobs[0];
      FJobs.Delete(0);
      FCurrent := Job.Key;
    end
    else
      FCurrent := '';
  finally
    FLock.Leave;
  end;
end;

procedure TCardLoader.Execute;
var
  Job : TCardJob;
begin
  while not Terminated do
  begin
    if NextJob(Job) then
    begin
      Process(Job);
      FLock.Enter;
      try
        FCurrent := '';
      finally
        FLock.Leave;
      end;
    end
    else
      FWake.WaitFor(INFINITE);
  end;
end;

procedure TCardLoader.Process(const Job : TCardJob);
var
  FileName, Key : String;
  W, H, Gen, i : Integer;
  Pixels : TBytes;
  View : TQPCardView;
begin
  W := 0;
  H := 0;
  Pixels := nil;
  try
    FileName := '';
    for i := 0 to High(Job.Sources) do
    begin
      FileName := FindImageFile(Job.Sources[i].Dirs, Job.Sources[i].Filter);
      if FileName <> '' then
        Break;
    end;
    if (FileName = '') or
       not ScaleImageFile(FileName, Job.MaxW, Job.MaxH, Job.Back, W, H, Pixels) then
    begin
      W := 0;
      H := 0;
      Pixels := nil;
    end;
  except
    //a broken file: the card shows 'no image'
    W := 0;
    H := 0;
    Pixels := nil;
  end;
  if Terminated then
    Exit;
  View := FView;
  Key := Job.Key;
  Gen := Job.Gen;
  //to the cards in the main thread (removed again if they are freed first)
  Queue(procedure
        begin
          View.ImageArrived(Key, Gen, W, H, Pixels);
        end);
end;

{-----------------------------------------------------------------------------}

destructor TCardImage.Destroy;
begin
  FreeAndNil(Bmp);
  inherited Destroy;
end;

{-----------------------------------------------------------------------------}

constructor TQPCardView.CreateFor(aVT : TVirtualStringTree; const aCfgDir : String;
  aAllowWrite : Boolean);
var
  Ini : TMemIniFile;
  IsNew : Boolean;
begin
  inherited Create(aVT.Owner);    //freed with the form
  FVT := aVT;
  FVT.FreeNotification(Self);
  FSettingsFile := IncludeTrailingPathDelimiter(aCfgDir) + SETTINGS_FILE;
  FAllowWrite := aAllowWrite;
  FSel := -1;
  FDirty := True;
  FCardW := DEF_CARD_WIDTH;
  FBarCols := -1;
  FPicture := DEF_PICTURE;
  FSearchOrder := DEF_SEARCH_ORDER;
  FBoxTypes := TStringList.Create;
  FCache := TObjectDictionary<String, TCardImage>.Create([doOwnsValues]);

  Visible := False;
  Parent := FVT.Parent;
  Align := alClient;
  TabStop := True;
  DoubleBuffered := True;
  ControlStyle := ControlStyle + [csOpaque];
  //everything is drawn here in the list's colours: no style for the cards
  //themselves (the scroll bar below keeps its style)
  StyleElements := [];

  //the scroll bar lies next to the cards (same parent), not on them: on them
  //every paint of the cards (double buffered) went over it and it flashed
  //(as with the lists' scroll bars in uStyle)
  FBar := TScrollBar.Create(Self);
  FBar.Kind := sbVertical;
  FBar.Visible := False;
  FBar.Parent := FVT.Parent;
  FBar.SetBounds(FVT.Parent.ClientWidth - FBar.Width, FVT.Top, FBar.Width, FVT.Height);
  FBar.Align := alRight;
  FBar.TabStop := False;
  FBar.OnScroll := BarScroll;

  //(the ROM list uses neither event itself)
  FVT.OnStructureChange := VTStructureChange;
  FVT.OnFocusChanged := VTFocusChanged;

  FLoading := True;
  try
    Ini := TMemIniFile.Create(FSettingsFile);
    try
      CardWidth := Ini.ReadInteger(SECTION, 'CardWidth', DEF_CARD_WIDTH);
      //(older versions: one line ImageTabs, its first entry was the choice)
      FPicture := ToMediaTypes(Ini.ReadString(SECTION, 'ImageTabs', DEF_PICTURE));
      if Pos(';', FPicture) > 0 then
        FPicture := Copy(FPicture, 1, Pos(';', FPicture) - 1);
      FPicture := Trim(Ini.ReadString(SECTION, 'CurrentPicture', FPicture));
      FSearchOrder := Ini.ReadString(SECTION, 'SearchOrder', DEF_SEARCH_ORDER);
      IsNew := not Ini.ValueExists(SECTION, 'SearchOrder');
      Active := Ini.ReadBool(SECTION, 'Enabled', False);
    finally
      FreeAndNil(Ini);
    end;
  finally
    FLoading := False;
  end;
  //both lines can be seen in the file from the start
  if IsNew then
    SaveSettings;

  FLoader := TCardLoader.Create(Self);
end;

{-----------------------------------------------------------------------------}

destructor TQPCardView.Destroy;
begin
  //stop the loader first; pictures it already sent are dropped
  if FLoader <> nil then
  begin
    FLoader.Terminate;
    FLoader.WaitFor;
    TThread.RemoveQueuedEvents(FLoader);
    FreeAndNil(FLoader);
  end;
  //the list may still send events while it is freed after the cards
  if FVT <> nil then
  begin
    if TMethod(FVT.OnStructureChange).Data = Pointer(Self) then
      FVT.OnStructureChange := nil;
    if TMethod(FVT.OnFocusChanged).Data = Pointer(Self) then
      FVT.OnFocusChanged := nil;
    FVT.RemoveFreeNotification(Self);
    FVT := nil;
  end;
  FreeAndNil(FCache);
  FreeAndNil(FBoxTypes);
  FreeAndNil(FNoImage);
  FreeAndNil(FBackBmp);
  inherited Destroy;
end;

{-----------------------------------------------------------------------------}

procedure TQPCardView.Notification(AComponent : TComponent; Operation : TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation = opRemove then
  begin
    if AComponent = FVT then
    begin
      FVT := nil;
      FCount := 0;
      SetLength(FItems, 0);
    end;
    if AComponent = FMenuItem then
      FMenuItem := nil;
    //(freed by its parent panel when the window closes)
    if AComponent = FBar then
      FBar := nil;
    if AComponent = FButton then
      FButton := nil;
    if AComponent = FImageBox then
      FImageBox := nil;
    if AComponent = FSlider then
      FSlider := nil;
    if AComponent = FSliderLabel then
      FSliderLabel := nil;
  end;
end;

{-----------------------------------------------------------------------------}

procedure TQPCardView.AddToMenu(Menu : TMenuItem; Index : Integer);
begin
  if (Menu = nil) or (FMenuItem <> nil) then
    Exit;
  FMenuItem := TMenuItem.Create(Self);
  FMenuItem.Caption := 'Card View';
  FMenuItem.ShortCut := Vcl.Menus.ShortCut(Ord('K'), [ssCtrl]);
  FMenuItem.Checked := FActive;
  FMenuItem.OnClick := MenuClick;
  if (Index < 0) or (Index > Menu.Count) then
    Menu.Add(FMenuItem)
  else
    Menu.Insert(Index, FMenuItem);
end;

procedure TQPCardView.MenuClick(Sender : TObject);
begin
  Active := not Active;
end;

{-----------------------------------------------------------------------------}

procedure TQPCardView.SetActive(Value : Boolean);
var
  WasFocused : Boolean;
begin
  if (FVT = nil) or (Value = FActive) then
    Exit;
  FActive := Value;
  if FMenuItem <> nil then
    FMenuItem.Checked := FActive;
  SyncFilterBar;

  if FActive then
  begin
    WasFocused := FVT.Focused;
    FDirty := True;
    FBarCols := -1;   //the scroll bar is set up at the next paint
    Visible := True;
    BringToFront;
    FVT.Visible := False;
    //with a style: the list's own scroll bars go with it
    UpdateListScrollBars(FVT);
    EnsureItems;
    if FSel >= 0 then
      ScrollToIndex(FSel);
    Invalidate;
    if WasFocused and CanFocus then
      SetFocus;
  end
  else
  begin
    WasFocused := Focused;
    if FBar <> nil then
      FBar.Visible := False;
    FVT.Visible := True;
    UpdateListScrollBars(FVT);
    Visible := False;
    if FVT.FocusedNode <> nil then
      FVT.ScrollIntoView(FVT.FocusedNode, True);
    if WasFocused and FVT.CanFocus then
      FVT.SetFocus;
  end;

  if not FLoading then
    SaveSettings;
end;

{-----------------------------------------------------------------------------}

procedure TQPCardView.SetCardWidth(Value : Integer);
begin
  if Value < MIN_CARD_WIDTH then
    Value := MIN_CARD_WIDTH;
  if Value > MAX_CARD_WIDTH then
    Value := MAX_CARD_WIDTH;
  if Value = FCardW then
    Exit;
  FCardW := Value;
  if FActive and (FSlider <> nil) then
    FSlider.Position := WidthToSlider(FCardW);
  if HandleAllocated then
  begin
    Layout;
    UpdateBar;
    //the selected game stays in view
    if FSel >= 0 then
      ScrollToIndex(FSel);
    Invalidate;
  end;
  if not FLoading then
    SaveSettings;
end;

{-----------------------------------------------------------------------------}

procedure TQPCardView.SaveSettings;
var
  Ini : TMemIniFile;
begin
  if not FAllowWrite or (FSettingsFile = '') then
    Exit;
  try
    Ini := TMemIniFile.Create(FSettingsFile);
    try
      Ini.WriteBool(SECTION, 'Enabled', FActive);
      Ini.WriteInteger(SECTION, 'CardWidth', FCardW);
      Ini.WriteString(SECTION, 'CurrentPicture', FPicture);
      Ini.WriteString(SECTION, 'SearchOrder', FSearchOrder);
      Ini.DeleteKey(SECTION, 'ImageTabs');   //(older versions)
      Ini.UpdateFile;
    finally
      FreeAndNil(Ini);
    end;
  except
    //could not be written (e.g. read-only): QuickPlay goes on
  end;
end;

{-----------------------------------------------------------------------------}

procedure TQPCardView.ListChanged;
begin
  FDirty := True;
  if FActive then
    Invalidate;
end;

procedure TQPCardView.DrawWithImages(MaxMs : Cardinal);
var
  Start : UInt64;
  First, Last : Integer;
begin
  if not FActive or not HandleAllocated then
    Exit;
  //the pictures of the cards that can be seen are asked for first, so the
  //cards are drawn once, with them (not empty first).  Not yet possible before
  //the first Paint or after another card size: Paint sets that up.
  EnsureItems;
  Layout;
  if (FCardW - 2 * PAD = FImageW) and (FPicH = FImageH) and VisibleRange(First, Last) then
    RequestImages(First, Last)
  else
    Update;   //(Paint asks the loader for the pictures)
  //the loader hands its pictures over through TThread.Queue (ImageArrived);
  //Windows only draws when no key is waiting, so it is drawn here
  Start := GetTickCount64;
  while not VisibleImagesLoaded and (GetTickCount64 - Start < MaxMs) do
    CheckSynchronize(5);
  Update;
end;

//the cards that can be seen, as in Paint.  False: no cards
function TQPCardView.VisibleRange(out First, Last : Integer) : Boolean;
begin
  First := 0;
  Last := -1;
  Result := (FVT <> nil) and (FCount > 0) and (RowHeight > 0);
  if not Result then
    Exit;
  First := (FTopY div RowHeight) * Cols;
  Last := ((FTopY + ClientHeight) div RowHeight + 1) * Cols - 1;
  if Last >= FCount then
    Last := FCount - 1;
end;

function TQPCardView.VisibleImagesLoaded : Boolean;
var
  First, Last, i : Integer;
  Key : String;
begin
  Result := True;
  if (FCache = nil) or not VisibleRange(First, Last) then
    Exit;
  for i := First to Last do
  begin
    Key := CardKey(i);
    if (Key <> '') and not FCache.ContainsKey(Key) then
      Exit(False);
  end;
end;

procedure TQPCardView.VTStructureChange(Sender : TBaseVirtualTree; Node : PVirtualNode;
  Reason : TChangeReason);
begin
  //games added, removed, list cleared: only noted, the cards are built again
  //when they are next needed (nothing happens while the list is shown)
  FDirty := True;
  if FActive then
    Invalidate;
end;

procedure TQPCardView.VTFocusChanged(Sender : TBaseVirtualTree; Node : PVirtualNode;
  Column : TColumnIndex);
begin
  //another game was focused in the list (Find, random game, gamepad...)
  if FSelecting or not FActive then
    Exit;
  EnsureItems;
  FSel := IndexOfNode(Node);
  if FSel >= 0 then
    ScrollToIndex(FSel);
  Invalidate;
end;

{-----------------------------------------------------------------------------}

procedure TQPCardView.EnsureItems;
var
  Node : PVirtualNode;
begin
  if not FDirty then
    Exit;
  FDirty := False;
  FCount := 0;
  ForgetMissingImages;
  if FVT = nil then
  begin
    SetLength(FItems, 0);
    FSel := -1;
    Exit;
  end;
  //only the games themselves (first level), not the files inside an archive
  SetLength(FItems, FVT.RootNodeCount);
  Node := FVT.GetFirst;
  while (Node <> nil) and (FCount < Length(FItems)) do
  begin
    if FVT.IsVisible[Node] then
    begin
      FItems[FCount] := Node;
      Inc(FCount);
    end;
    Node := FVT.GetNextSibling(Node);
  end;
  FSel := IndexOfNode(FVT.FocusedNode);
end;

{-----------------------------------------------------------------------------}

function TQPCardView.IndexOfNode(Node : PVirtualNode) : Integer;
var
  i : Integer;
begin
  Result := -1;
  if (Node = nil) or (FVT = nil) then
    Exit;
  //a file inside an archive: its game
  while (Node <> nil) and (FVT.GetNodeLevel(Node) > 0) do
    Node := FVT.NodeParent[Node];
  for i := 0 to FCount - 1 do
    if FItems[i] = Node then
      Exit(i);
end;

{-----------------------------------------------------------------------------}

procedure TQPCardView.Layout;
var
  W : Integer;
begin
  if not HandleAllocated then
    Exit;
  if FVT <> nil then
    Canvas.Font.Assign(FVT.Font);
  Canvas.Font.Style := [fsBold];
  FNameH := Canvas.TextHeight('Ag');
  Canvas.Font.Style := [];
  if Canvas.Font.Size > 7 then
    Canvas.Font.Size := Canvas.Font.Size - 1;
  FInfoH := Canvas.TextHeight('Ag');

  //picture 4:3, below it the name and two lines of details
  FPicH := (FCardW - 2 * PAD) * 3 div 4;
  FCardH := PAD + FPicH + PAD + FNameH + 2 * FInfoH + PAD;

  W := ClientWidth - GAP;
  FCols := W div (FCardW + GAP);
  if FCols < 1 then
    FCols := 1;
  FLeft := GAP + (W - FCols * (FCardW + GAP)) div 2;
  if FLeft < GAP then
    FLeft := GAP;
end;

function TQPCardView.Cols : Integer;
begin
  Result := FCols;
  if Result < 1 then
    Result := 1;
end;

function TQPCardView.RowHeight : Integer;
begin
  Result := FCardH + GAP;
end;

function TQPCardView.ContentHeight : Integer;
begin
  Result := GAP + ((FCount + Cols - 1) div Cols) * RowHeight;
end;

function TQPCardView.CardRect(Index : Integer) : TRect;
var
  X, Y : Integer;
begin
  X := FLeft + (Index mod Cols) * (FCardW + GAP);
  Y := GAP + (Index div Cols) * RowHeight - FTopY;
  Result := Rect(X, Y, X + FCardW, Y + FCardH);
end;

function TQPCardView.IndexAt(X, Y : Integer) : Integer;
var
  Col, Row : Integer;
begin
  Result := -1;
  EnsureItems;
  if (FCount = 0) or (X < FLeft) or (Y + FTopY < GAP) then
    Exit;
  Col := (X - FLeft) div (FCardW + GAP);
  Row := (Y + FTopY - GAP) div RowHeight;
  if Col >= Cols then
    Exit;
  Result := Row * Cols + Col;
  if (Result >= FCount) or not PtInRect(CardRect(Result), Point(X, Y)) then
    Result := -1;
end;

{-----------------------------------------------------------------------------}

procedure TQPCardView.UpdateBar;
var
  Content, Page : Integer;
begin
  if not HandleAllocated or (FBar = nil) then
    Exit;
  Content := ContentHeight;
  Page := ClientHeight;
  FBarCols := FCols;
  FBarCardH := FCardH;
  FBarPage := Page;
  FBarCount := FCount;

  if FTopY > Content - Page then
    FTopY := Content - Page;
  if FTopY < 0 then
    FTopY := 0;

  if FActive and (Page > 0) and (Content > Page) then
  begin
    FBar.PageSize := 0;
    FBar.Min := 0;
    FBar.Max := Content - 1;
    FBar.PageSize := Page;
    FBar.LargeChange := Page;
    FBar.SmallChange := RowHeight div 4 + 1;
    FBar.Position := FTopY;
    if not FBar.Visible then
    begin
      //placed at the right edge beside the cards BEFORE it is shown: shown at
      //its first place (top left, reaching into the filter bar) it left a line
      //there in classic mode
      FBar.SetBounds(Parent.ClientWidth - FBar.Width, Top, FBar.Width, Height);
      FBar.Visible := True;
    end;
  end
  else if FBar.Visible then
    FBar.Visible := False;
end;

procedure TQPCardView.SetTopY(Value : Integer);
var
  MaxY : Integer;
begin
  MaxY := ContentHeight - ClientHeight;
  if Value > MaxY then
    Value := MaxY;
  if Value < 0 then
    Value := 0;
  if Value = FTopY then
    Exit;
  FTopY := Value;
  if (FBar <> nil) and FBar.Visible and (FBar.Position <> FTopY) then
    FBar.Position := FTopY;
  Invalidate;
end;

procedure TQPCardView.BarScroll(Sender : TObject; ScrollCode : TScrollCode;
  var ScrollPos : Integer);
begin
  SetTopY(ScrollPos);
  //dragging: show it at once, not only when the mouse stops
  if ScrollCode = scTrack then
    Update;
end;

procedure TQPCardView.ScrollToIndex(Index : Integer);
var
  Top : Integer;
begin
  if (Index < 0) or (FCardH = 0) then
    Exit;
  Top := GAP + (Index div Cols) * RowHeight;
  if Top - GAP < FTopY then
    SetTopY(Top - GAP)
  else if Top + FCardH + GAP > FTopY + ClientHeight then
    SetTopY(Top + FCardH + GAP - ClientHeight);
end;

{-----------------------------------------------------------------------------}

procedure TQPCardView.SelectIndex(Index : Integer);
var
  Node : PVirtualNode;
begin
  EnsureItems;
  if (FVT = nil) or (FCount = 0) then
    Exit;
  if Index < 0 then
    Index := 0;
  if Index >= FCount then
    Index := FCount - 1;
  ScrollToIndex(Index);
  Node := FItems[Index];
  if (Index = FSel) and (FVT.FocusedNode = Node) and (FVT.SelectedCount = 1) and
     FVT.Selected[Node] then
    Exit;
  FSel := Index;
  //the cards are drawn now, before the list selects the game: the media panel
  //is filled in the same step, and with a key held down Windows would not
  //get round to drawing the cards until the key is let go
  Invalidate;
  Update;
  //selected in the list: the media panel and all actions follow it
  FSelecting := True;
  try
    FVT.ClearSelection;
    FVT.FocusedNode := Node;
    FVT.Selected[Node] := True;
  finally
    FSelecting := False;
  end;
  Invalidate;
end;

{-----------------------------------------------------------------------------}
{ Pictures: cache }

function TQPCardView.CardKey(Index : Integer) : String;
var
  ROM : TQPRom;
begin
  Result := '';
  ROM := TQPRom(GetObject(FVT, FItems[Index]));
  if ROM <> nil then
    Result := ROM.Path + '|' + ROM.Name;
end;

//colour of the picture area of a card that is not selected (behind
//transparent pictures)
function TQPCardView.PicBackColour : TColor;
var
  Back, Text : TColor;
begin
  Back := ListColour(FVT.Color);
  Text := ListColour(FVT.Font.Color);
  Result := Mix(Back, Text, 7);
  if CardPicArea then
    Result := Mix(Result, Text, 12);
end;

//the last folder of a path, e.g. snaps
function LastFolder(const aPath : String) : String;
begin
  Result := ExtractFileName(ExcludeTrailingPathDelimiter(Trim(aPath)));
end;

//a tab of the media panel that has pictures (also one that is switched off)
function IsImageTab(aTab : TJMediaTab) : Boolean;
begin
  Result := (aTab <> nil) and (aTab.TabType in [jtabImages, jtabThumbnail]) and
            ((aTab.Paths.Count > 0) or aTab.SearchInROMPath);
end;

//the image tab of the system for a media type: the one with its name, else the
//one that starts with its folder (e.g. ...\snaps; a tab with several folders
//shows the pictures of the first one).  nil: there is none
function FindImageTab(Sys : TJMediaSystem; const aType : String) : TJMediaTab;
var
  t : Integer;
  Folder : String;
begin
  Result := nil;
  if (Sys = nil) or (aType = '') then
    Exit;
  for t := 0 to Sys.TabCount - 1 do
    if IsImageTab(Sys.Tabs[t]) and SameText(Sys.Tabs[t].Caption, MediaTabOf(aType)) then
      Exit(Sys.Tabs[t]);
  Folder := MediaFolderOf(aType);
  if Folder = '' then
    Folder := aType;
  for t := 0 to Sys.TabCount - 1 do
    if IsImageTab(Sys.Tabs[t]) and (Sys.Tabs[t].Paths.Count > 0) and
       SameText(LastFolder(Sys.Tabs[t].Paths[0]), Folder) then
      Exit(Sys.Tabs[t]);
end;

//where the system has the pictures of a media type.  Its tab, see FindImageTab.
//Without one: the folder of the media type next to the other media folders of the
//system (...\SNES\snaps -> ...\SNES\marquees), whether it exists is not checked.
//False: there is nothing to look for
function FindSource(Sys : TJMediaSystem; const aType : String; out Source : TMediaSource) : Boolean;
var
  Tab : TJMediaTab;
  t, p : Integer;
  Dir : String;

  function AlreadyIn(const aDir : String) : Boolean;
  var
    k : Integer;
  begin
    Result := False;
    for k := 0 to High(Source.Dirs) do
      if SameText(Source.Dirs[k], aDir) then
        Exit(True);
  end;

begin
  Source.Tab := FindImageTab(Sys, aType);
  Source.OwnTab := Source.Tab <> nil;
  Source.Dirs := nil;
  if Source.OwnTab then
  begin
    Tab := TJMediaTab(Source.Tab);
    for p := 0 to Tab.Paths.Count - 1 do
      Source.Dirs := Source.Dirs + [Trim(Tab.Paths[p])];
    Exit(True);
  end;

  if (Sys <> nil) and (MediaFolderOf(aType) <> '') then
    for t := 0 to Sys.TabCount - 1 do
    begin
      Tab := Sys.Tabs[t];
      if not IsImageTab(Tab) then
        Continue;
      for p := 0 to Tab.Paths.Count - 1 do
        if TypeOfFolder(LastFolder(Tab.Paths[p])) <> '' then
        begin
          Dir := ExtractFilePath(ExcludeTrailingPathDelimiter(Trim(Tab.Paths[p]))) + MediaFolderOf(aType);
          if AlreadyIn(Dir) then
            Continue;
          Source.Dirs := Source.Dirs + [Dir];
          if Source.Tab = nil then
            Source.Tab := Tab;
        end;
    end;
  Result := Source.Tab <> nil;
end;

//the sources for the chosen picture, then for the search order; if the system has
//none of them: its first image tab that is switched on
function TQPCardView.FindSources(Sys : TJMediaSystem) : TArray<TMediaSource>;
var
  Names : TStringList;
  i, t, p : Integer;
  Source : TMediaSource;
begin
  Result := nil;
  if Sys = nil then
    Exit;
  Names := TStringList.Create;
  try
    Names.StrictDelimiter := True;
    Names.Delimiter := ';';
    Names.DelimitedText := FSearchOrder;
    for i := Names.Count - 1 downto 0 do
      if SameText(Trim(Names[i]), FPicture) then
        Names.Delete(i);
    Names.Insert(0, FPicture);
    for i := 0 to Names.Count - 1 do
      if FindSource(Sys, Trim(Names[i]), Source) then
        Result := Result + [Source];
  finally
    FreeAndNil(Names);
  end;
  if Result = nil then
    for t := 0 to Sys.TabCount - 1 do
      if IsImageTab(Sys.Tabs[t]) and Sys.Tabs[t].Enabled then
      begin
        Source.Tab := Sys.Tabs[t];
        Source.OwnTab := True;
        Source.Dirs := nil;
        for p := 0 to Sys.Tabs[t].Paths.Count - 1 do
          Source.Dirs := Source.Dirs + [Trim(Sys.Tabs[t].Paths[p])];
        Result := [Source];
        Exit;
      end;
end;

//what the cards First..Last still need goes to the loader (replaces what it
//had: cards that were scrolled away are not loaded any more)
procedure TQPCardView.RequestImages(First, Last : Integer);
var
  Jobs : TList<TCardJob>;
  Job : TCardJob;
  ROM : TQPRom;
  Sys : TJMediaSystem;
  Sources : TArray<TMediaSource>;
  Tab : TJMediaTab;
  i, t : Integer;
  RomDir : String;
begin
  if (FLoader = nil) or (FVT = nil) then
    Exit;
  Jobs := TList<TCardJob>.Create;
  try
    for i := First to Last do
    begin
      Job.Sources := nil;
      Job.Key := CardKey(i);
      if (Job.Key = '') or FCache.ContainsKey(Job.Key) then
        Continue;
      ROM := TQPRom(GetObject(FVT, FItems[i]));
      Sys := nil;
      if Assigned(FOnGetMediaSystem) then
        Sys := FOnGetMediaSystem(Self, FItems[i]);
      Sources := FindSources(Sys);
      if Sources = nil then
      begin
        //no image tab for this system: no picture (until the list changes)
        StoreImage(Job.Key, nil);
        Continue;
      end;
      SetLength(Job.Sources, Length(Sources));
      for t := 0 to High(Sources) do
      begin
        Tab := TJMediaTab(Sources[t].Tab);
        Job.Sources[t].Filter := Tab.GetSearchFilter(ROM);
        Job.Sources[t].Dirs := Copy(Sources[t].Dirs);
        if Sources[t].OwnTab and Tab.SearchInROMPath then
        begin
          RomDir := ExtractFilePath(ROM.Path);
          if RomDir <> '' then
            Job.Sources[t].Dirs := Job.Sources[t].Dirs + [RomDir];
        end;
      end;
      Job.MaxW := FImageW;
      Job.MaxH := FImageH;
      Job.Back := PicBackColour;
      Job.Gen := FGen;
      Jobs.Add(Job);
    end;
    TCardLoader(FLoader).SetJobs(Jobs.ToArray);
  finally
    FreeAndNil(Jobs);
  end;
end;

procedure TQPCardView.ImageArrived(const Key : String; Gen, W, H : Integer; const Pixels : TBytes);
begin
  //made for another card size or before the cache was cleared
  if (Gen <> FGen) or (FCache = nil) then
    Exit;
  if (W > 0) and (H > 0) and (Length(Pixels) = W * H * 4) then
    StoreImage(Key, PixelsToBitmap(W, H, Pixels))
  else
    StoreImage(Key, nil);
  if FActive then
    Invalidate;
end;

procedure TQPCardView.StoreImage(const Key : String; Bmp : Vcl.Graphics.TBitmap);
var
  Item : TCardImage;
begin
  if FCache.TryGetValue(Key, Item) then
  begin
    FreeAndNil(Item.Bmp);
    Item.Bmp := Bmp;
  end
  else
  begin
    Item := TCardImage.Create;
    Item.Bmp := Bmp;
    FCache.Add(Key, Item);
  end;
  Item.LastUse := FUse;
  TrimCache;
end;

//too many pictures: the ones not seen for the longest time go
procedure TQPCardView.TrimCache;
var
  Items : TArray<TPair<String, TCardImage>>;
  i : Integer;
begin
  if FCache.Count <= MAX_CACHE then
    Exit;
  Items := FCache.ToArray;
  TArray.Sort<TPair<String, TCardImage>>(Items,
    TComparer<TPair<String, TCardImage>>.Construct(
      function(const A, B : TPair<String, TCardImage>) : Integer
      begin
        if A.Value.LastUse < B.Value.LastUse then
          Result := -1
        else if A.Value.LastUse > B.Value.LastUse then
          Result := 1
        else
          Result := 0;
      end));
  i := 0;
  while (FCache.Count > MAX_CACHE * 3 div 4) and (i < Length(Items)) do
  begin
    FCache.Remove(Items[i].Key);
    Inc(i);
  end;
end;

//'no picture' is not kept for good: after a change of the list (other folder,
//filter...) those games are searched again.  A picture that could not be
//read for a moment (file in use, system not known yet) comes back then.
procedure TQPCardView.ForgetMissingImages;
var
  Keys : TList<String>;
  Pair : TPair<String, TCardImage>;
  Key : String;
begin
  if FCache = nil then
    Exit;
  Keys := TList<String>.Create;
  try
    for Pair in FCache do
      if Pair.Value.Bmp = nil then
        Keys.Add(Pair.Key);
    for Key in Keys do
      FCache.Remove(Key);
  finally
    FreeAndNil(Keys);
  end;
end;

procedure TQPCardView.ClearImages;
begin
  Inc(FGen);
  if FCache <> nil then
    FCache.Clear;
  FreeAndNil(FNoImage);
  FNoImageTried := False;
  if FLoader <> nil then
    TCardLoader(FLoader).SetJobs(nil);
end;

//QuickPlay's 'no image' picture (noimagefound.png, else .jpg - the same one
//as the media panel, uPngAlpha.NoImageFile), scaled once to the card
function TQPCardView.NoImageBitmap : Vcl.Graphics.TBitmap;
var
  FileName : String;
  W, H : Integer;
  Pixels : TBytes;
begin
  if (FNoImage = nil) and not FNoImageTried then
  begin
    FNoImageTried := True;
    FileName := NoImageFile(ExtractFilePath(ParamStr(0)));
    try
      if FileExists(FileName) and
         ScaleImageFile(FileName, FImageW, FImageH, PicBackColour, W, H, Pixels) then
        FNoImage := PixelsToBitmap(W, H, Pixels);
    except
      FreeAndNil(FNoImage);
    end;
  end;
  Result := FNoImage;
end;

{-----------------------------------------------------------------------------}

//the ROM list's background picture (if it shows one), tiled, standing still
//behind the cards (not scrolling with them as in the list)
procedure TQPCardView.PaintBackground;
var
  G : TGraphic;
  X, Y : Integer;
begin
  if (FVT = nil) or not (toShowBackground in FVT.TreeOptions.PaintOptions) or
     (FVT.Background = nil) then
    Exit;
  G := FVT.Background.Graphic;
  if (G = nil) or G.Empty or (G.Width < 1) or (G.Height < 1) then
    Exit;
  //drawn once into a bitmap: a jpg is slow to draw again and again
  if (G <> FBackSrc) or (FBackBmp = nil) or (FBackBmp.Width <> G.Width) or
     (FBackBmp.Height <> G.Height) then
  begin
    FreeAndNil(FBackBmp);
    FBackBmp := Vcl.Graphics.TBitmap.Create;
    FBackBmp.SetSize(G.Width, G.Height);
    FBackBmp.Canvas.Draw(0, 0, G);
    FBackSrc := G;
  end;
  //the background stands still while the cards scroll over it
  Y := 0;
  while Y < ClientHeight do
  begin
    X := 0;
    while X < ClientWidth do
    begin
      Canvas.Draw(X, Y, FBackBmp);
      Inc(X, FBackBmp.Width);
    end;
    Inc(Y, FBackBmp.Height);
  end;
end;

procedure TQPCardView.Paint;
var
  First, Last, i : Integer;
begin
  EnsureItems;
  Layout;
  //other card size (or font): the pictures are made again
  if (FCardW - 2 * PAD <> FImageW) or (FPicH <> FImageH) then
  begin
    ClearImages;
    FImageW := FCardW - 2 * PAD;
    FImageH := FPicH;
  end;
  Inc(FUse);
  if (FCols <> FBarCols) or (FCardH <> FBarCardH) or (ClientHeight <> FBarPage) or
     (FCount <> FBarCount) then
    UpdateBar;

  if FVT <> nil then
    Canvas.Brush.Color := ListColour(FVT.Color)
  else
    Canvas.Brush.Color := ListColour(clWindow);
  Canvas.Brush.Style := bsSolid;
  Canvas.FillRect(ClientRect);
  PaintBackground;
  if (FVT = nil) or (FCount = 0) or (RowHeight <= 0) then
  begin
    if FLoader <> nil then
      TCardLoader(FLoader).SetJobs(nil);
    Exit;
  end;

  //only the rows that can be seen
  First := (FTopY div RowHeight) * Cols;
  Last := ((FTopY + ClientHeight) div RowHeight + 1) * Cols - 1;
  if Last >= FCount then
    Last := FCount - 1;
  for i := First to Last do
    DrawCard(i, CardRect(i));
  RequestImages(First, Last);
end;

//red circle with a white X in the top right corner of the picture
procedure TQPCardView.DrawMissingMark(const P : TRect);
var
  D, X, Y, M : Integer;
begin
  D := FCardW div 9;
  if D < 16 then
    D := 16;
  X := P.Right - D - 4;
  Y := P.Top + 4;
  M := D div 4;
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := TColor(RGB(200, 30, 30));
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Width := 1;
  Canvas.Pen.Color := clWhite;
  Canvas.Ellipse(X, Y, X + D, Y + D);
  Canvas.Pen.Width := 2;
  Canvas.MoveTo(X + M, Y + M);
  Canvas.LineTo(X + D - M, Y + D - M);
  Canvas.MoveTo(X + D - M - 1, Y + M);
  Canvas.LineTo(X + M - 1, Y + D - M);
  Canvas.Pen.Width := 1;
end;

procedure TQPCardView.DrawCard(Index : Integer; const R : TRect);
var
  ROM : TQPRom;
  CardBack, CardText : TColor;
  P, T : TRect;
  S, Info1, Info2 : String;
  Item : TCardImage;
  Pic : Vcl.Graphics.TBitmap;
const
  TEXT_FLAGS = DT_SINGLELINE or DT_END_ELLIPSIS or DT_NOPREFIX or DT_LEFT or DT_VCENTER;
begin
  //the card; the picture comes from the cache, else the place for it stays empty
  //until the loader brings it
  CardColours(FVT, ListColour(FVT.Color), ListColour(FVT.Font.Color), Index = FSel, Focused,
              CardBack, CardText);
  P := Rect(R.Left + PAD, R.Top + PAD, R.Right - PAD, R.Top + PAD + FPicH);
  DrawCardFrame(Canvas, R, P, CardBack, CardText);

  ROM := TQPRom(GetObject(FVT, FItems[Index]));
  if ROM = nil then
    Exit;

  Pic := nil;
  if FCache.TryGetValue(ROM.Path + '|' + ROM.Name, Item) then
  begin
    Item.LastUse := FUse;
    Pic := Item.Bmp;
    if Pic = nil then
      Pic := NoImageBitmap;
  end;
  if Pic <> nil then
    Canvas.Draw(P.Left + (P.Width - Pic.Width) div 2,
                P.Top + (P.Height - Pic.Height) div 2, Pic);

  //game file missing: red X, as in the ROM list (same check, kept in the ROM)
  if ROM.Exists = -1 then
  begin
    if FileExists(ROM.Path) or
       ((ROM.MAMEname <> '') and DirectoryExists(ExtractFilePath(ROM.Path))) then
      ROM.Exists := 1
    else
      ROM.Exists := 0;
  end;
  if ROM.Exists = 0 then
    DrawMissingMark(P);

  //details: company and year, then game type and rating
  Info1 := JoinInfo(ROM.Company, ROM.Year);
  Info2 := JoinInfo(ROM.GameType, ROM.Rating);

  Canvas.Brush.Style := bsClear;
  Canvas.Font.Assign(FVT.Font);
  Canvas.Font.Color := CardText;
  Canvas.Font.Style := [fsBold];
  T := Rect(R.Left + PAD, P.Bottom + PAD, R.Right - PAD, P.Bottom + PAD + FNameH);
  S := ROM.Name;
  DrawText(Canvas.Handle, PChar(S), Length(S), T, TEXT_FLAGS);

  Canvas.Font.Style := [];
  if Canvas.Font.Size > 7 then
    Canvas.Font.Size := Canvas.Font.Size - 1;
  Canvas.Font.Color := Mix(CardText, CardBack, 30);
  T.Top := T.Bottom;
  T.Bottom := T.Top + FInfoH;
  DrawText(Canvas.Handle, PChar(Info1), Length(Info1), T, TEXT_FLAGS);
  T.Top := T.Bottom;
  T.Bottom := T.Top + FInfoH;
  DrawText(Canvas.Handle, PChar(Info2), Length(Info2), T, TEXT_FLAGS);
  Canvas.Brush.Style := bsSolid;
end;

{-----------------------------------------------------------------------------}

procedure TQPCardView.Resize;
begin
  inherited Resize;
  Invalidate;
end;

procedure TQPCardView.WMEraseBkgnd(var Msg : TWMEraseBkgnd);
begin
  //Paint fills everything
  Msg.Result := 1;
end;

procedure TQPCardView.WMGetDlgCode(var Msg : TWMGetDlgCode);
begin
  inherited;
  Msg.Result := Msg.Result or DLGC_WANTARROWS or DLGC_WANTCHARS;
end;

procedure TQPCardView.DoEnter;
begin
  inherited DoEnter;
  Invalidate;   //selection colour of the focused list
end;

procedure TQPCardView.DoExit;
begin
  inherited DoExit;
  Invalidate;
end;

procedure TQPCardView.FocusList;
begin
  if FActive then
  begin
    if CanFocus then
      SetFocus;
  end
  else if (FVT <> nil) and FVT.CanFocus then
    FVT.SetFocus;
end;

{-----------------------------------------------------------------------------}

function TQPCardView.PadKey(Key : Word) : Boolean;
var
  K : Word;
begin
  Result := True;
  EnsureItems;
  if FCount = 0 then
    Exit(not (Key in [VK_LEFT, VK_RIGHT]));
  //no game selected yet: the first press just picks one
  if FSel < 0 then
  begin
    SelectIndex(0);
    Exit;
  end;
  case Key of
    VK_LEFT  : if FSel mod Cols = 0 then
                 Exit(False);
    VK_RIGHT : if (FSel mod Cols = Cols - 1) or (FSel = FCount - 1) then
                 Exit(False);
  end;
  K := Key;
  KeyDown(K, []);
end;

{-----------------------------------------------------------------------------}

procedure TQPCardView.KeyDown(var Key : Word; Shift : TShiftState);
var
  PageCards : Integer;
begin
  inherited KeyDown(Key, Shift);
  EnsureItems;
  if FCount = 0 then
    Exit;
  PageCards := (ClientHeight div RowHeight) * Cols;
  if PageCards < Cols then
    PageCards := Cols;
  case Key of
    VK_LEFT  : SelectIndex(FSel - 1);
    VK_RIGHT : SelectIndex(FSel + 1);
    VK_UP    : if FSel >= Cols then
                 SelectIndex(FSel - Cols)
               else if FSel < 0 then
                 SelectIndex(0);
    VK_DOWN  : if FSel < 0 then
                 SelectIndex(0)
               else if FSel + Cols < FCount then
                 SelectIndex(FSel + Cols)
               else if (FSel div Cols) < ((FCount - 1) div Cols) then
                 SelectIndex(FCount - 1);   //last row is shorter
    VK_PRIOR : SelectIndex(FSel - PageCards);
    VK_NEXT  : SelectIndex(FSel + PageCards);
    VK_HOME  : SelectIndex(0);
    VK_END   : SelectIndex(FCount - 1);
    VK_RETURN: if (FSel >= 0) and Assigned(FOnRun) then
                 FOnRun(Self);
  else
    Exit;
  end;
  Key := 0;
end;

{-----------------------------------------------------------------------------}
{ Filter bar }

procedure TQPCardView.PlaceInFilterBar(After : TControl; Slider : TTrackBar; SliderLabel : TLabel);
var
  Measure : Vcl.Graphics.TBitmap;
  W, i, Gap, Inset : Integer;
  Ctrl, Last : TControl;
  R : TRect;
begin
  if (After = nil) or (Slider = nil) or (SliderLabel = nil) then
    Exit;
  //After hidden (the folder box is): the last visible control left of it
  if not After.Visible and (After.Parent <> nil) then
  begin
    Last := nil;
    for i := 0 to After.Parent.ControlCount - 1 do
    begin
      Ctrl := After.Parent.Controls[i];
      if Ctrl.Visible and (Ctrl.Left < After.Left) and (Ctrl <> Slider) and
         (Ctrl <> SliderLabel) and (Ctrl <> FButton) and (Ctrl <> FImageBox) and
         ((Last = nil) or (Ctrl.Left + Ctrl.Width > Last.Left + Last.Width)) then
        Last := Ctrl;
    end;
    if Last <> nil then
      After := Last;
  end;
  if FSlider = nil then
  begin
    FSlider := Slider;
    FSlider.FreeNotification(Self);
    FSliderLabel := SliderLabel;
    FSliderLabel.FreeNotification(Self);
    FSliderCaption := FSliderLabel.Caption;
    FRowPos := FSlider.Position;
    //the slider sets the row height on mouse up: with the cards, their size
    FOldSliderUp := TTrackBarAccess(FSlider).OnMouseUp;
    TTrackBarAccess(FSlider).OnMouseUp := SliderMouseUp;
  end;

  if FButton = nil then
  begin
    //created hidden: at its first place (left, at 0) it left a line on the
    //bar in classic mode; shown once it has its own place (below)
    FButton := TSpeedButton.Create(Self);
    FButton.Visible := False;
    FButton.Parent := After.Parent;
    FButton.Hint := 'Card View / List (Ctrl+K)';
    FButton.ShowHint := True;
    FButton.OnClick := ButtonClick;
  end;
  if FImageBox = nil then
  begin
    FImageBox := TComboBox.Create(Self);
    FImageBox.Visible := False;
    FImageBox.Parent := After.Parent;
    FImageBox.Style := csDropDownList;
    FillImageBox;
    FImageBox.Hint := 'Picture on the cards';
    FImageBox.ShowHint := True;
    FImageBox.TabStop := False;
    FImageBox.OnChange := ImageBoxChange;
    FImageBox.OnDropDown := ImageBoxDropDown;
  end;

  //same font as the label of the slider (ArrangeFilterBar gives the bar one
  //font); both captions measured, so the button keeps its width
  FButton.Font.Assign(FSliderLabel.Font);
  if After is TComboBox then
    FImageBox.Font.Assign(TComboBox(After).Font)
  else
    FImageBox.Font.Assign(FSliderLabel.Font);
  Measure := Vcl.Graphics.TBitmap.Create;
  try
    Measure.Canvas.Font.Assign(FButton.Font);
    FButton.Width := Max(Measure.Canvas.TextWidth('Cards'), Measure.Canvas.TextWidth('List')) + 20;
    Measure.Canvas.Font.Assign(FImageBox.Font);
    W := 0;
    for i := 0 to FImageBox.Items.Count - 1 do
      W := Max(W, Measure.Canvas.TextWidth(FImageBox.Items[i]));
    FImageBox.Width := W + 32;
  finally
    FreeAndNil(Measure);
  end;
  FButton.Height := After.Height;
  FButton.Top := After.Top;
  //a clear gap after the filter fields and the same before the slider, so
  //button and box sit in the middle (90 % of the fields' height: scales with them)
  Gap := After.Height * 9 div 10;
  FButton.Left := After.Left + After.Width + Gap;
  FImageBox.Left := FButton.Left + FButton.Width + 6;
  FImageBox.Top := After.Top + (After.Height - FImageBox.Height) div 2;
  SelectImageBox;

  //slider and label move on to the right; the slider's own empty edge before
  //its channel counts as part of the gap, so the visible gaps are equal
  Inset := 0;
  if FSlider.HandleAllocated then
  begin
    R := Rect(0, 0, 0, 0);
    SendMessage(FSlider.Handle, TBM_GETCHANNELRECT, 0, LPARAM(@R));
    Inset := R.Left;
    if (Inset < 0) or (Inset > Gap) then
      Inset := 0;
  end;
  FSlider.Left := FImageBox.Left + FImageBox.Width + Gap - Inset;
  FSliderLabel.Left := FSlider.Left + FSlider.Width + 4;
  FButton.Visible := True;
  SyncFilterBar;   //(shows the picture box with the cards)
  //controls were moved after the bar was first drawn: draw it all again, so no
  //leftovers of the old places stay on screen
  if After.Parent is TWinControl then
    TWinControl(After.Parent).Invalidate;
end;

//the choices: all tabs with pictures that are set in Media Folders
procedure TQPCardView.FillImageBox;
var
  Names : TStringList;
begin
  if FImageBox = nil then
    Exit;
  Names := TStringList.Create;
  try
    GetPictureTypes(FBoxTypes, Names);
    FImageBox.Items.Assign(Names);
  finally
    FreeAndNil(Names);
  end;
end;

//the list opens: the tabs may have been changed in the meantime
procedure TQPCardView.ImageBoxDropDown(Sender : TObject);
begin
  FillImageBox;
  SelectImageBox;
end;

//the names of the media folders were changed: new choices, the chosen picture
//stays.  If it has no folder any more this is reported, it is not replaced.
procedure TQPCardView.MediaFoldersChanged;
var
  Measure : Vcl.Graphics.TBitmap;
  i, W : Integer;
begin
  if FImageBox <> nil then
  begin
    FillImageBox;
    SelectImageBox;
    //the box keeps its place and width until the next start: longer names can
    //be read in its list
    W := FImageBox.Width;
    Measure := Vcl.Graphics.TBitmap.Create;
    try
      Measure.Canvas.Font.Assign(FImageBox.Font);
      for i := 0 to FImageBox.Items.Count - 1 do
        W := Max(W, Measure.Canvas.TextWidth(FImageBox.Items[i]) + 32);
    finally
      FreeAndNil(Measure);
    end;
    SendMessage(FImageBox.Handle, CB_SETDROPPEDWIDTH, W, 0);
  end;
  RefreshImages;
  SaveSettings;     //(a file of an older version has the old folder names)

  if FActive and IsMediaType(FPicture) and (MediaFolderOf(FPicture) = '') then
    ShowMessage('Card View: there is no media folder for the picture "' + FPicture + '" any more.' +
                #13#10 + 'Please choose another one in the box next to the button ''List''.');
end;

//the box shows the chosen picture (an own one from the ini is added)
procedure TQPCardView.SelectImageBox;
var
  p : Integer;
begin
  if (FImageBox = nil) or (FPicture = '') then
    Exit;
  p := FBoxTypes.IndexOf(FPicture);
  if p < 0 then
  begin
    p := FBoxTypes.Add(FPicture);
    FImageBox.Items.Add(MediaTabOf(FPicture));
  end;
  FImageBox.ItemIndex := p;
  //the whole list is shown: a longer one opens scrolled down to the choice
  FImageBox.DropDownCount := Max(8, FImageBox.Items.Count);
end;

procedure TQPCardView.ImageBoxChange(Sender : TObject);
begin
  if (FImageBox = nil) or (FImageBox.ItemIndex < 0) then
    Exit;
  FPicture := FBoxTypes[FImageBox.ItemIndex];   //(the search order stays)
  SaveSettings;
  RefreshImages;
  //the keys go back to the cards
  if FActive then
    FocusList;
end;

procedure TQPCardView.SyncFilterBar;
begin
  //the button names what it switches to
  if FButton <> nil then
  begin
    if FActive then
      FButton.Caption := 'List'
    else
      FButton.Caption := 'Cards';
  end;
  //the picture choice only matters with the cards (its place stays free)
  if FImageBox <> nil then
    FImageBox.Visible := FActive;
  if (FSlider = nil) or (FSliderLabel = nil) then
    Exit;
  if FActive then
  begin
    if FSliderLabel.Caption <> 'Card Size' then
    begin
      FRowPos := FSlider.Position;
      FSliderLabel.Caption := 'Card Size';
    end;
    FSlider.Position := WidthToSlider(FCardW);
  end
  else if FSliderLabel.Caption <> FSliderCaption then
  begin
    FSliderLabel.Caption := FSliderCaption;
    FSlider.Position := FRowPos;
  end;
end;

procedure TQPCardView.ButtonClick(Sender : TObject);
begin
  Active := not Active;
  if FActive then
    FocusList;
end;

procedure TQPCardView.SliderMouseUp(Sender : TObject; Button : TMouseButton;
  Shift : TShiftState; X, Y : Integer);
begin
  if FActive then
    CardWidth := SliderToWidth(FSlider.Position)
  else if Assigned(FOldSliderUp) then
    FOldSliderUp(Sender, Button, Shift, X, Y);
end;

//slider 0..Max (steps of its Frequency) <-> card width MIN..MAX_CARD_WIDTH
function TQPCardView.SliderToWidth(Pos : Integer) : Integer;
begin
  Result := MIN_CARD_WIDTH;
  if (FSlider <> nil) and (FSlider.Max > FSlider.Min) then
    Result := MIN_CARD_WIDTH + (Pos - FSlider.Min) * (MAX_CARD_WIDTH - MIN_CARD_WIDTH) div
              (FSlider.Max - FSlider.Min);
end;

function TQPCardView.WidthToSlider(Width : Integer) : Integer;
var
  Step : Integer;
begin
  Result := 0;
  if (FSlider = nil) or (FSlider.Max <= FSlider.Min) then
    Exit;
  Result := FSlider.Min + Round((Width - MIN_CARD_WIDTH) * (FSlider.Max - FSlider.Min) /
            (MAX_CARD_WIDTH - MIN_CARD_WIDTH));
  Step := FSlider.Frequency;
  if Step > 1 then
    Result := Round(Result / Step) * Step;
  if Result < FSlider.Min then
    Result := FSlider.Min;
  if Result > FSlider.Max then
    Result := FSlider.Max;
end;

procedure TQPCardView.RefreshImages;
begin
  ClearImages;
  if FActive then
    Invalidate;
end;

{-----------------------------------------------------------------------------}

procedure TQPCardView.KeyPress(var Key : Char);
var
  Tick, Timeout : Cardinal;
  i, n, Start : Integer;
  Find : String;
  SameLetter : Boolean;
  ROM : TQPRom;
begin
  inherited KeyPress(Key);
  if (Key < ' ') and (Key <> #8) then
    Exit;
  EnsureItems;

  Tick := GetTickCount;
  Timeout := 1000;
  if FVT <> nil then
    Timeout := FVT.IncrementalSearchTimeout;
  if Tick - FSearchTick > Timeout then
    FSearch := '';
  FSearchTick := Tick;

  //Backspace: one letter less
  if Key = #8 then
  begin
    if FSearch <> '' then
      Delete(FSearch, Length(FSearch), 1);
    Key := #0;
    Exit;
  end;

  //Space as the first key: as in the list (game info on/off)
  if (Key = ' ') and (FSearch = '') then
  begin
    if Assigned(FOnInfoKey) then
      FOnInfoKey(Self);
    Key := #0;
    Exit;
  end;

  FSearch := FSearch + Key;
  Key := #0;
  if FCount = 0 then
    Exit;

  //the same letter again ('sss'): the next game with that letter
  SameLetter := (Length(FSearch) > 1) and (FSearch = StringOfChar(FSearch[1], Length(FSearch)));
  if SameLetter then
    Find := FSearch[1]
  else
    Find := FSearch;

  //the selected game itself as long as it still fits, else the next that fits
  Start := FSel;
  if Start < 0 then
    Start := 0
  else if SameLetter or (Length(FSearch) = 1) then
    Start := FSel + 1;
  for n := 0 to FCount - 1 do
  begin
    i := (Start + n) mod FCount;
    ROM := TQPRom(GetObject(FVT, FItems[i]));
    if (ROM <> nil) and StartsText(Find, ROM.Name) then
    begin
      SelectIndex(i);
      Exit;
    end;
  end;
end;

{-----------------------------------------------------------------------------}

procedure TQPCardView.MouseDown(Button : TMouseButton; Shift : TShiftState; X, Y : Integer);
var
  i : Integer;
begin
  if CanFocus and not Focused then
    SetFocus;
  inherited MouseDown(Button, Shift, X, Y);
  if Button in [mbLeft, mbRight] then
  begin
    i := IndexAt(X, Y);
    if i >= 0 then
      SelectIndex(i);
  end;
end;

procedure TQPCardView.DblClick;
var
  P : TPoint;
  i : Integer;
begin
  inherited DblClick;
  P := ScreenToClient(Mouse.CursorPos);
  i := IndexAt(P.X, P.Y);
  if (i >= 0) and (i = FSel) and Assigned(FOnRun) then
    FOnRun(Self);
end;

function TQPCardView.DoMouseWheel(Shift : TShiftState; WheelDelta : Integer;
  MousePos : TPoint) : Boolean;
begin
  Result := True;
  //Ctrl + mouse wheel: size of the cards
  if ssCtrl in Shift then
  begin
    if WheelDelta > 0 then
      CardWidth := FCardW + CARD_WIDTH_STEP
    else if WheelDelta < 0 then
      CardWidth := FCardW - CARD_WIDTH_STEP;
    Exit;
  end;
  //half a row per notch
  SetTopY(FTopY - (WheelDelta * RowHeight) div (2 * WHEEL_DELTA));
end;

procedure TQPCardView.DoContextPopup(MousePos : TPoint; var Handled : Boolean);
var
  i : Integer;
  P : TPoint;
begin
  Handled := True;
  if not Assigned(FOnPopup) then
    Exit;
  EnsureItems;
  if (MousePos.X = -1) and (MousePos.Y = -1) then
  begin
    //menu key: at the selected card
    i := FSel;
    if i >= 0 then
      P := CardRect(i).CenterPoint
    else
      P := Point(GAP, GAP);
  end
  else
  begin
    i := IndexAt(MousePos.X, MousePos.Y);
    P := MousePos;
  end;
  if i >= 0 then
    FOnPopup(Self, FItems[i], ClientToScreen(P))
  else
    FOnPopup(Self, nil, ClientToScreen(P));
end;

end.
