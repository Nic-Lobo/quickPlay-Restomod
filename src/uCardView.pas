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

  Step 1: cards without pictures (the place for the picture is kept free).

  Settings: its own file dats\CardView.ini ([CardView] Enabled, CardWidth),
  so the rest of QuickPlay's settings stay untouched. }

interface

uses Winapi.Windows, Winapi.Messages, System.Classes, System.SysUtils, System.Types,
     Vcl.Controls, Vcl.Graphics, Vcl.StdCtrls, Vcl.Menus, Vcl.Forms,
     VirtualTrees, VirtualTrees.Types;

type
  //right click on a card (or the menu key): show the ROM list's menu for Node
  //(nil: no game under the mouse)
  TCardPopupEvent = procedure(Sender : TObject; Node : PVirtualNode;
                              const ScreenPos : TPoint) of object;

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
    procedure SetActive(Value : Boolean);
    procedure SetCardWidth(Value : Integer);
    procedure EnsureItems;
    procedure Layout;
    procedure UpdateBar;
    procedure SetTopY(Value : Integer);
    function Cols : Integer;
    function RowHeight : Integer;
    function ContentHeight : Integer;
    function CardRect(Index : Integer) : TRect;
    function IndexAt(X, Y : Integer) : Integer;
    function IndexOfNode(Node : PVirtualNode) : Integer;
    procedure SelectIndex(Index : Integer);
    procedure ScrollToIndex(Index : Integer);
    procedure DrawCard(Index : Integer; const R : TRect);
    procedure BarScroll(Sender : TObject; ScrollCode : TScrollCode; var ScrollPos : Integer);
    procedure MenuClick(Sender : TObject);
    procedure VTStructureChange(Sender : TBaseVirtualTree; Node : PVirtualNode;
                                Reason : TChangeReason);
    procedure VTFocusChanged(Sender : TBaseVirtualTree; Node : PVirtualNode;
                             Column : TColumnIndex);
    procedure SaveSettings;
    procedure WMEraseBkgnd(var Msg : TWMEraseBkgnd); message WM_ERASEBKGND;
    procedure WMGetDlgCode(var Msg : TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure Notification(AComponent : TComponent; Operation : TOperation); override;
    procedure Paint; override;
    procedure Resize; override;
    procedure KeyDown(var Key : Word; Shift : TShiftState); override;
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
    //focus the cards if they are shown, else the ROM list
    procedure FocusList;
    property Active : Boolean read FActive write SetActive;
    property CardWidth : Integer read FCardW write SetCardWidth;
    //Enter or double click on a card: start the focused game of the list
    property OnRun : TNotifyEvent read FOnRun write FOnRun;
    property OnPopup : TCardPopupEvent read FOnPopup write FOnPopup;
  end;

implementation

uses System.IniFiles, uRom, uJVirtualTree, uStyle;

const
  SETTINGS_FILE = 'CardView.ini';
  SECTION = 'CardView';
  DEF_CARD_WIDTH = 200;
  MIN_CARD_WIDTH = 120;
  MAX_CARD_WIDTH = 480;
  CARD_WIDTH_STEP = 20;   //Ctrl + mouse wheel
  GAP = 10;               //space between the cards
  PAD = 8;                //space inside a card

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

{-----------------------------------------------------------------------------}

constructor TQPCardView.CreateFor(aVT : TVirtualStringTree; const aCfgDir : String;
  aAllowWrite : Boolean);
var
  Ini : TMemIniFile;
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

  Visible := False;
  Parent := FVT.Parent;
  Align := alClient;
  TabStop := True;
  DoubleBuffered := True;
  ControlStyle := ControlStyle + [csOpaque];
  //everything is drawn here in the list's colours: no style for the cards
  //themselves (the scroll bar below keeps its style)
  StyleElements := [];

  FBar := TScrollBar.Create(Self);
  FBar.Kind := sbVertical;
  FBar.Parent := Self;
  FBar.Align := alRight;
  FBar.TabStop := False;
  FBar.Enabled := False;
  FBar.OnScroll := BarScroll;

  //(the ROM list uses neither event itself)
  FVT.OnStructureChange := VTStructureChange;
  FVT.OnFocusChanged := VTFocusChanged;

  FLoading := True;
  try
    Ini := TMemIniFile.Create(FSettingsFile);
    try
      CardWidth := Ini.ReadInteger(SECTION, 'CardWidth', DEF_CARD_WIDTH);
      Active := Ini.ReadBool(SECTION, 'Enabled', False);
    finally
      FreeAndNil(Ini);
    end;
  finally
    FLoading := False;
  end;
end;

{-----------------------------------------------------------------------------}

destructor TQPCardView.Destroy;
begin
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

  if FActive then
  begin
    WasFocused := FVT.Focused;
    FDirty := True;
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

  W := ClientWidth - FBar.Width - GAP;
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
  if not HandleAllocated then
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

  if (Page > 0) and (Content > Page) then
  begin
    FBar.PageSize := 0;
    FBar.Min := 0;
    FBar.Max := Content - 1;
    FBar.PageSize := Page;
    FBar.LargeChange := Page;
    FBar.SmallChange := RowHeight div 4 + 1;
    FBar.Position := FTopY;
    FBar.Enabled := True;
  end
  else
  begin
    FBar.Position := 0;
    FBar.PageSize := 0;
    FBar.Max := 0;
    FBar.Enabled := False;
  end;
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
  if FBar.Enabled and (FBar.Position <> FTopY) then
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

procedure TQPCardView.Paint;
var
  First, Last, i : Integer;
begin
  EnsureItems;
  Layout;
  if (FCols <> FBarCols) or (FCardH <> FBarCardH) or (ClientHeight <> FBarPage) or
     (FCount <> FBarCount) then
    UpdateBar;

  if FVT <> nil then
    Canvas.Brush.Color := ListColour(FVT.Color)
  else
    Canvas.Brush.Color := ListColour(clWindow);
  Canvas.Brush.Style := bsSolid;
  Canvas.FillRect(ClientRect);
  if (FVT = nil) or (FCount = 0) or (RowHeight <= 0) then
    Exit;

  //only the rows that can be seen
  First := (FTopY div RowHeight) * Cols;
  Last := ((FTopY + ClientHeight) div RowHeight + 1) * Cols - 1;
  if Last >= FCount then
    Last := FCount - 1;
  for i := First to Last do
    DrawCard(i, CardRect(i));
end;

procedure TQPCardView.DrawCard(Index : Integer; const R : TRect);
var
  ROM : TQPRom;
  Back, Text, CardBack, CardText : TColor;
  P, T : TRect;
  S, Info1, Info2 : String;
const
  TEXT_FLAGS = DT_SINGLELINE or DT_END_ELLIPSIS or DT_NOPREFIX or DT_LEFT or DT_VCENTER;
begin
  Back := ListColour(FVT.Color);
  Text := ListColour(FVT.Font.Color);
  if Index = FSel then
  begin
    if Focused then
    begin
      CardBack := ListColour(FVT.Colors.FocusedSelectionColor);
      CardText := ListColour(FVT.Colors.SelectionTextColor);
    end
    else
    begin
      CardBack := ListColour(FVT.Colors.UnfocusedSelectionColor);
      CardText := ListColour(FVT.Colors.UnfocusedColor);
    end;
  end
  else
  begin
    CardBack := Mix(Back, Text, 7);
    CardText := Text;
  end;

  //the card
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := CardBack;
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Color := Mix(CardBack, CardText, 20);
  Canvas.RoundRect(R.Left, R.Top, R.Right, R.Bottom, 8, 8);

  //the place for the picture (step 2)
  P := Rect(R.Left + PAD, R.Top + PAD, R.Right - PAD, R.Top + PAD + FPicH);
  Canvas.Brush.Color := Mix(CardBack, CardText, 12);
  Canvas.FillRect(P);

  ROM := TQPRom(GetObject(FVT, FItems[Index]));
  if ROM = nil then
    Exit;

  //details: company, then year and language
  Info1 := ROM.Company;
  Info2 := ROM.Year;
  if ROM.Language <> '' then
  begin
    if Info2 <> '' then
      Info2 := Info2 + '  ' + #$00B7 + '  ' + ROM.Language
    else
      Info2 := ROM.Language;
  end;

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
