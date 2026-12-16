unit uMediaPanelClasses;

interface

uses Forms, SysUtils, Classes, ComCtrls, ExtCtrls, Contnrs, uMediaMiscTypes, uMediaSystemClass,
     uROM, uEmu, uTools;

const
  TABEMU = 8500;
  TABTOOL = 8250;
  TABSYS = 8000;
  TABQUICKPLAY = 9000;

type

  //a page of the media panel: form on it, Tag and caption of the tab sheet
  TMediaPage = record
    FormClass : TFormClass;
    Tag : Integer;
    Caption : String;
  end;
  TMediaPages = array of TMediaPage;

  TJMediaSearch = class(TObject)
  protected
    _pgc : TPageControl;
    _Systems : TObjectList;
    _TabArray : array of TTabRec;

    //Cache and internal search variables.
    _CacheLoadedSystem : String;
    _CacheLoadedEmu : String;
    _CacheROM : TQPROM;
    _CacheEmu : TQPEmu;
    _CacheTool : TQPTool;

    _CfgDir : String;
    _SystemsFile : TFileName;
    _SystemsCfg : TFileName;

    _AddEmuTab : Boolean;
    _TabFile : TFileName;
    _TabNavigation : TJTabNavigationType;
    _AutoMove : Boolean;
    _TimePerTab : Integer;
    _DefaultFolderImg : TJMediaFolderImg;
    _ShowInfoText : Boolean; //show the info text below images (session only)
    _LastLoadMs : Cardinal;    //how long the last ROM took to show (ms) in tabs that were there
    _LastRebuildMs : Cardinal; //...and the last one that needed new tabs, see ExpectedLoadTime

    //scrolling through ROMs of several systems: only the tab that is shown is
    //filled, the other tabs follow when the scrolling stops (see FinishTabs)
    _TabsPending : Boolean;
    _TabsTimer : TTimer;

    _ForceRebuild : Boolean; //options changed: new tabs, even if the old ones would fit

    procedure AddPanel(fclass : TFormClass; NewTag : Integer; Caption : String);
    procedure PutForm(Sheet : TTabSheet; fclass : TFormClass);
    function WantedPages(Sys : TJMediaSystem; Emu : TQPEmu; Tool : TQPTool) : TMediaPages;
    function PagesFit(const Wanted : TMediaPages) : Boolean;
    function FindKeptPage(const Wanted : TMediaPages; out PageIndex, WantedIndex : Integer) : Boolean;
    procedure RebuildPages(Sys : TJMediaSystem; const Wanted : TMediaPages; Keep : TTabSheet; KeepIndex : Integer);
    procedure FinishTabs();
    procedure TabsTimerTimer(Sender : TObject);
    procedure PopulateInfoText(Sys : TJMediaSystem; TabIndex : Integer; useTab : TTabSheet);

    //Functions for properties
    Function GetSystem(Index : Integer) : TJMediaSystem;
    procedure SetSystem(Index : Integer; value : TJMediaSystem);
    Function GetTab(Index : Integer) : TTabRec;
    procedure SetTab(Index : Integer; aTab : TTabRec);
    Function GetSystemCount() : Integer;
    Function GetTabCount() : Integer;
  public
    constructor Create(StorageDir : String);
    destructor Destroy();override;

    //tab handling functions.
    procedure AddDefaultTab(Caption : String; DefaultType : TJTabType);
    procedure BuildPageControl(SysOnly : String);overload;
    procedure BuildPageControl(ROM : PQPROM; EMU : PQPEmu; Tool : pQPtool);overload;
    //milliseconds the media of a ROM of this emulator will probably take to load
    //and draw (as the last one did) - the ROM list skips slow images (e.g. big
    //PNGs) while it is scrolled fast.
    function ExpectedLoadTime(Emu : TQPEmu) : Cardinal;
    procedure DoTabChange(Sender : TObject);
    //stops the videos of all image tabs (eg when a game or a tool is started)
    procedure StopAllVideos();
    procedure DoResize(Sender: TObject);
    procedure CreateDefaultTabFile(aFile : TFileName);
    procedure DeleteDefaultTab(Index : Integer);
    procedure PopulateTab(ActiveTab : Integer; TabIndex : Integer);
    procedure PopulateIcons(aSystem : TJMediaSystem; TabIndex : Integer; aPage : TTabSheet);
    procedure LoadTabs();
    procedure SaveTabs();

    //system handling functions
    Function SystemIndexOf(Sys : String) : Integer;
    Function ShownMediaDir(TabCaption : String; ROM : TQPROM; Emu : TQPEmu) : String;
    procedure LoadSystems();
    procedure SaveSystems();

    // media core functions
    procedure LoadConfig();
    procedure SaveConfig();

    property Systems[Index: Integer]: TJMediaSystem read GetSystem write SetSystem; default;
    property Tabs[Index: Integer]: TTabRec read GetTab write SetTab;

    Property AddEmuTab : Boolean read _AddEmuTab write _AddEmuTab;
    Property AutoMove : Boolean read _AutoMove write _AutoMove;
    Property TimePerTab : Integer read _TimePerTab write _TimePerTab;

    Property PageControl : TPageControl read _pgc write _pgc;
    Property SystemCount : Integer read GetSystemCount;
    Property TabCount : Integer read GetTabCount;
    Property TabNavigation : TJTabNavigationType read _TabNavigation write _TabNavigation;
    Property DefaultFolderImg : TJMediaFolderImg read _DefaultFolderImg write _DefaultFolderImg;
    Property ShowInfoText : Boolean read _ShowInfoText write _ShowInfoText;
  end;

implementation

uses fMain, Windows, Messages, Controls, StdCtrls, Vcl.Themes, uJVirtualTree, IniFiles, Graphics, JCLStrings, ftabImageViewer, ftabTextOnly,
  ftabThumbBrowser, ftabQuickPlay, ftabSysEmu, uMediaTabClass, ujImages;

{-----------------------------------------------------------------------------}

// While the tabs of the media panel are rebuilt (another system), nothing of it
// is drawn: otherwise the new, still empty tab sheets showed white for a moment.
// Afterwards what changed is drawn in one go, at once.  (WM_SETREDRAW did not
// help: the page control handles it itself and its tab sheets still painted.)
var
  _PaintLocked : Boolean = False;

procedure SetRedraw(Ctrl : TWinControl; OnOff : Boolean);
begin
  if OnOff then
  begin
    if not _PaintLocked then
      Exit;
    LockWindowUpdate(0);
    _PaintLocked := False;
    if (Ctrl <> nil) and Ctrl.HandleAllocated then
      RedrawWindow(Ctrl.Handle, nil, 0, RDW_UPDATENOW or RDW_ALLCHILDREN);
  end
  else if (Ctrl <> nil) and Ctrl.HandleAllocated and not _PaintLocked then
    _PaintLocked := LockWindowUpdate(Ctrl.Handle);
end;

{-----------------------------------------------------------------------------}

// With a VCL style (dark mode) a new tab gets the colours of the media panel
// before it is shown.  Otherwise it has the light Windows colours until it is
// filled, and flashed white (also when another tab is selected).
procedure PresetColours(Panel : TForm);
var
  i : Integer;
  Area : TComponent;
begin
  if not TStyleManager.IsCustomStyleActive then
    Exit;
  //(the QuickPlay tab sets its colours itself when it is created)
  if not (Panel is TTabQuickPlay) then
    Panel.Color := MainFrm.Settings.MediaBackColor;
  Area := Panel.FindComponent('PanImageArea');
  if Area is TPanel then
  begin
    TPanel(Area).ParentBackground := False;
    TPanel(Area).Color := MainFrm.Settings.MediaBackColor;
  end;
  if Panel is TtabThumbBrowser then
    TtabThumbBrowser(Panel).jvThumb.Color := MainFrm.Settings.MediaBackColor;
  for i := 0 to Panel.ComponentCount - 1 do
    if Panel.Components[i] is TMemo then
      MainFrm.Settings.StyleMediaText(TMemo(Panel.Components[i]));
end;

{-----------------------------------------------------------------------------}

constructor TJMediaSearch.Create(StorageDir : String);
begin
  inherited Create();

  _cfgDir := StorageDir;
  _ShowInfoText := True;
  _SystemsFile := StorageDir + 'systems.dat';
  _SystemsCfg := StorageDir + 'MediaPanelCfg.ini';

  _CacheLoadedSystem := 'FUCKINGNULL';
  _CacheLoadedEmu := 'FUCKINGNULL';

  _Tabfile := StorageDir + 'DefaultTabs.dat';
  if Not FileExists(_TabFile) then
    Self.CreateDefaultTabFile(_TabFile);

  _Systems := TObjectList.Create(True);

  _TabsTimer := TTimer.Create(nil);
  _TabsTimer.Enabled := False;
  _TabsTimer.Interval := 250;   //longer than a step of a held key or pad button
  _TabsTimer.OnTimer := TabsTimerTimer;

  LoadConfig();
  LoadTabs();
  LoadSystems();


end;

{-----------------------------------------------------------------------------}

destructor TJMediaSearch.Destroy();
begin
  FreeAndNil(_TabsTimer);
  FreeAndNil(_CacheROM);
  FreeAndNil(_CacheEmu);
  FreeAndNil(_CacheTool);
  SetLength(_TabArray, 0);
  _TabArray := nil;
  FreeAndNil(_Systems);
  inherited Destroy();
end;

{-----------------------------------------------------------------------------}
// Code for properties.
{-----------------------------------------------------------------------------}

Function TJMediaSearch.GetSystem(Index : Integer) : TJMediaSystem;
begin
  Result := TJMediaSystem(_Systems[Index]);
end;

{-----------------------------------------------------------------------------}

procedure TJMediaSearch.SetSystem(Index : Integer; value : TJMediaSystem);
begin
  _Systems[Index] := Value;
end;

{-----------------------------------------------------------------------------}

Function TJMediaSearch.GetTab(Index : Integer) : TTabRec;
begin
  Result := _TabArray[Index];
end;
{-----------------------------------------------------------------------------}

procedure TJMediaSearch.SetTab(Index : Integer; aTab : TTabRec);
begin
  _TabArray[Index] := aTab;
end;

{-----------------------------------------------------------------------------}

Function TJMediaSearch.GetSystemCount() : Integer;
begin
  Result := _Systems.Count;
end;

{-----------------------------------------------------------------------------}

Function TJMediaSearch.GetTabCount() : Integer;
begin
  Result := Length(_TabArray);
end;

{-----------------------------------------------------------------------------}
// Core code.
{-----------------------------------------------------------------------------}

//Adds a new tab record to the internal tablist.
procedure TJMediaSearch.AddDefaultTab(Caption : String; DefaultType : TJTabType);
var
  i : Integer;
  Exists : Boolean;
begin
  //check that the name isnt currently in use.
  Exists := False;
  for i := 0 to High(_TabArray) do
    if JCLStrings.StrCompare( _TabArray[i].Name, Caption ) = 0 then
    begin
      Exists := True;
      break;
    end;

  if not Exists then
  begin
    //expand the array
    SetLength(_TabArray, Length(_TabArray)+1);
    i := High(_TabArray);
    _TabArray[i].Name := Caption;
    _TabArray[i].DefaultType := DefaultType;   
  end 
  else
    Exception.Create('A tab with this name already exists');
end;

{-----------------------------------------------------------------------------}

// puts a new form on a page of the media panel
procedure TJMediaSearch.PutForm(Sheet : TTabSheet; fclass : TFormClass);
var
  NewPanel: TForm;
begin
  NewPanel := fclass.Create(Sheet);
  NewPanel.Hide;
  NewPanel.BorderStyle := bsNone;
  PresetColours(NewPanel);
  NewPanel.Parent := Sheet;
  NewPanel.Align := alClient;
  //its colours come from Appearance Options -> Media Panel, not a VCL style
  KeepOwnColours(NewPanel);
  NewPanel.Show;
end;

{-----------------------------------------------------------------------------}

// Adds a tab to the page control
procedure TJMediaSearch.AddPanel(fclass : TFormClass; NewTag : Integer; Caption : String);
var
  NewTab : TTabSheet;
begin
    if Assigned(fclass) then
    begin

      NewTab := TTabSheet.Create(_pgc);
      NewTab.PageControl := _pgc;
      NewTab.Tag := NewTag;
      NewTab.Caption := Caption;
      NewTab.BorderWidth := 0;
      NewTab.TabVisible := True;
      PutForm(NewTab, fclass);
    end;
end;

{-----------------------------------------------------------------------------}

// the pages of the media panel for a ROM of this system and emulator
function TJMediaSearch.WantedPages(Sys : TJMediaSystem; Emu : TQPEmu; Tool : TQPTool) : TMediaPages;
var
  i : Integer;
  Pages : TMediaPages;

  procedure Add(fclass : TFormClass; aTag : Integer; const aCaption : String);
  begin
    SetLength(Pages, Length(Pages) + 1);
    Pages[High(Pages)].FormClass := fclass;
    Pages[High(Pages)].Tag := aTag;
    Pages[High(Pages)].Caption := aCaption;
  end;

begin
  Pages := nil;
  if Emu.ShowExeTab then
    Add(TTabSysEmu, TABEMU, Emu.Name);

  if (Tool <> nil) and Tool.ShowExeTab then
    Add(TTabSysEmu, TABTOOL, Tool.Name);

  for i := 0 to Sys.TabCount-1 do
    if Sys.Tabs[i].Enabled then
      case Sys.Tabs[i].TabType of
        jtabImages : Add(TtabImageViewer, i, Sys.Tabs[i].Caption);
        jtabThumbnail : Add(TtabThumbBrowser, i, Sys.Tabs[i].Caption);
        jtabSystem : Add(TTabSysEmu, TABSYS, 'System');
        jtabMameInfo, jtabMameHistory, jtabMameCommand, jtabMameGameInit,
        jtabMameMessInfo, jtabMameStory, jtabMameSysinfo :
          Add(TtabTextOnly, i, Sys.Tabs[i].Caption);
      end;

  //SOME tab is needed
  if Length(Pages) = 0 then
    Add(TTabQuickPlay, TABQUICKPLAY, 'QuickPlay');
  Result := Pages;
end;

{-----------------------------------------------------------------------------}

// True if the pages that are there can be used: same kinds in the same order
function TJMediaSearch.PagesFit(const Wanted : TMediaPages) : Boolean;
var
  i : Integer;
begin
  Result := False;
  if _ForceRebuild or (_pgc.PageCount <> Length(Wanted)) then
    Exit;
  for i := 0 to _pgc.PageCount-1 do
    if (_pgc.Pages[i].ControlCount = 0) or
       (_pgc.Pages[i].Controls[0].ClassType <> Wanted[i].FormClass) then
      Exit;
  Result := True;
end;

{-----------------------------------------------------------------------------}

// While scrolling: can the tab that is shown also show the next ROM (same
// caption and kind)?  If its system doesn't have this tab: can its first tab be
// shown in a page that is there?
function TJMediaSearch.FindKeptPage(const Wanted : TMediaPages; out PageIndex, WantedIndex : Integer) : Boolean;
var
  i : Integer;

  function Fits(aPage, aWanted : Integer) : Boolean;
  begin
    Result := (JCLStrings.StrCompare(_pgc.Pages[aPage].Caption, Wanted[aWanted].Caption) = 0) and
              (_pgc.Pages[aPage].ControlCount > 0) and
              (_pgc.Pages[aPage].Controls[0].ClassType = Wanted[aWanted].FormClass) and
              //the system / emulator info is made anew for every system
              (Wanted[aWanted].FormClass <> TTabSysEmu) and
              (Wanted[aWanted].FormClass <> TTabQuickPlay);
  end;

begin
  Result := False;
  PageIndex := _pgc.ActivePageIndex;
  WantedIndex := 0;
  if _ForceRebuild or (PageIndex < 0) then
    Exit;
  for i := 0 to High(Wanted) do
    if JCLStrings.StrCompare(_pgc.Pages[PageIndex].Caption, Wanted[i].Caption) = 0 then
    begin
      WantedIndex := i;
      Result := Fits(PageIndex, i);
      Exit;
    end;

  for i := 0 to _pgc.PageCount-1 do
    if Fits(i, 0) then
    begin
      PageIndex := i;
      Result := True;
      Exit;
    end;
end;

{-----------------------------------------------------------------------------}

// makes the pages anew.  Keep (may be nil) stays with what it shows, as page
// KeepIndex.  Nothing is drawn until the caller calls SetRedraw(_pgc, True).
procedure TJMediaSearch.RebuildPages(Sys : TJMediaSystem; const Wanted : TMediaPages;
  Keep : TTabSheet; KeepIndex : Integer);
var
  i : Integer;
begin
  _TabsPending := False;
  _ForceRebuild := False;
  SetRedraw(_pgc, False);
  //erase all current tabs.
  for i := _pgc.PageCount-1 downto 0 do
    if _pgc.Pages[i] <> Keep then
      _pgc.Pages[i].Free;

  for i := 0 to High(Wanted) do
    if (Keep <> nil) and (i = KeepIndex) then
      Keep.Tag := Wanted[i].Tag
    else
    begin
      AddPanel(Wanted[i].FormClass, Wanted[i].Tag, Wanted[i].Caption); //at the end
      if _pgc.PageCount-1 <> i then
        _pgc.Pages[_pgc.PageCount-1].PageIndex := i;
      if Wanted[i].Tag = TABSYS then
        TTabSysEmu(_pgc.Pages[i].Controls[0]).Configure(Sys.SystemImage, Sys.ShowInfo, Sys.AdditionalInfo, '');
    end;

  if Keep <> nil then
  begin
    Keep.TabVisible := Length(Wanted) > 1;
    _pgc.ActivePage := Keep;
  end;
end;

{-----------------------------------------------------------------------------}

// the scrolling has stopped: the tabs of the ROM that is shown now
procedure TJMediaSearch.FinishTabs();
var
  SysIndex, PageIndex, WantedIndex : Integer;
  Sys : TJMediaSystem;
  Wanted : TMediaPages;
begin
  _TabsTimer.Enabled := False;
  if not _TabsPending then
    Exit;
  _TabsPending := False;
  if (_pgc = nil) or (_CacheEmu = nil) then
    Exit;
  SysIndex := SystemIndexOf(_CacheEmu.System);
  if SysIndex = -1 then
    Exit;
  Sys := GetSystem(SysIndex);
  Wanted := WantedPages(Sys, _CacheEmu, _CacheTool);
  try
    if FindKeptPage(Wanted, PageIndex, WantedIndex) and (PageIndex = _pgc.ActivePageIndex) then
      RebuildPages(Sys, Wanted, _pgc.Pages[PageIndex], WantedIndex)
    else
    begin
      RebuildPages(Sys, Wanted, nil, 0);
      if _pgc.PageCount = 1 then
        _pgc.Pages[0].TabVisible := False;
      PopulateTab(0, _pgc.Pages[0].Tag);
      _pgc.ActivePageIndex := 0;
    end;
  finally
    SetRedraw(_pgc, True);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TJMediaSearch.TabsTimerTimer(Sender : TObject);
begin
  FinishTabs();
end;

{-----------------------------------------------------------------------------}

procedure TJMediaSearch.BuildPageControl(SysOnly : String);
var
  i : Integer;
  SysIndex : Integer;
  Sys : TJMediaSystem;
begin
  if _pgc = nil then
  begin
    Exception.Create('Page Control not specified');
    exit;
  end;

  _TabsTimer.Enabled := False;
  _TabsPending := False;
  SetRedraw(_pgc, False);
  try
    //first step is to erase all current tabs.
    for i := _pgc.PageCount-1 downto 0 do
      _pgc.Pages[i].Free;

    _CacheLoadedSystem := '';
    _CacheLoadedEmu := '';
    FreeAndNil(_CacheEmu);
    FreeAndNil(_CacheROM);
    FreeAndNil(_CacheTool);

    SysIndex := Self.SystemIndexOf(SysOnly);
    if SysIndex <> -1 then
    begin
      Sys := TJMediaSystem(_Systems[SysIndex]);
      if FileExists(Sys.SystemImage) then
      begin
        AddPanel(tTabSysEmu, TABSYS, 'System');
        tTabSysEmu(_pgc.Pages[0].Controls[0]).Configure(Sys.SystemImage, Sys.ShowInfo, Sys.AdditionalInfo, '');
      end
      else
        AddPanel(TTabQuickPlay, TABQUICKPLAY, 'QuickPlay');
    end
    else
      //this system wasnt found, use the default QuickPlay Logo
      AddPanel(TTabQuickPlay, TABQUICKPLAY, 'QuickPlay');

    _pgc.Pages[0].TabVisible := False;
    //initialise the first tab.
    PopulateTab(0, _pgc.Pages[0].Tag);
    _pgc.ActivePageIndex := 0;
  finally
    SetRedraw(_pgc, True);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TJMediaSearch.BuildPageControl(ROM : PQPROM; EMU : PQPEmu; Tool : pQPtool);
var
  SysIndex, i : Integer;
  Sys : TJMediaSystem;
  UseQPTab : Boolean;
  CurrentTab : String;
  Moveto : Integer;
  StartTime : Cardinal;
  Rebuilt : Boolean;
  Wanted : TMediaPages;
  KeptPage, KeptWanted : Integer;
begin
  if _pgc = nil then
  begin
    Exception.Create('Page Control not specified');
    exit;
  end;

  //the time counts from here: in search results the ROMs often belong to
  //different systems, and then the tabs are rebuilt for every ROM - that is
  //the slow part, so 'Skip slow images' must see it too.
  StartTime := GetTickCount;

  UseQPTab := True;
  Rebuilt := False;
  KeptPage := -1;
  _TabsTimer.Enabled := False;

  CurrentTab := _pgc.ActivePage.Caption;

  try
    if (Emu = nil) or (Emu^ = nil) then
    begin

      //if the 'QP' tab is currently loaded, no need to carry on.
      if (_CacheLoadedSystem = '') and (_CacheLoadedEmu = '') then
        Exit;

      _CacheLoadedSystem := '';
      _CacheLoadedEmu := '';
      FreeAndNil(_CacheEmu);
      FreeAndNil(_CacheROM);
      FreeAndNil(_CacheTool);

      //first step is to erase all current tabs.  (nothing is drawn until the new
      //ones are filled, see SetRedraw)
      Rebuilt := True;
      _TabsPending := False;
      SetRedraw(_pgc, False);
      for i := _pgc.PageCount-1 downto 0 do
        _pgc.Pages[i].Free;

    end
    else
    begin

      //first of all get the system for this emulator.
      SysIndex := Self.SystemIndexOf(Emu^.System);

      if SysIndex > -1 then
      begin
        Sys := TJMediaSystem(_Systems[SysIndex]);

        if (JCLStrings.StrCompare(_CacheLoadedSystem, Sys.Caption) <> 0) or
           (JCLStrings.StrCompare(_CacheLoadedEmu, Emu^.Name) <> 0) then
        begin
          if (Tool <> nil) and (Tool^ <> nil) then
            Wanted := WantedPages(Sys, Emu^, Tool^)
          else
            Wanted := WantedPages(Sys, Emu^, nil);
          UseQPTab := False;

          if PagesFit(Wanted) then
          begin
            //Most systems have the same kinds of tabs: they stay and are only
            //filled with the new ROM.  Building them anew for every ROM made
            //scrolling uneven in folders with ROMs of several systems.
            _TabsPending := False;
            for i := 0 to High(Wanted) do
            begin
              _pgc.Pages[i].Tag := Wanted[i].Tag;
              if _pgc.Pages[i].Caption <> Wanted[i].Caption then
                _pgc.Pages[i].Caption := Wanted[i].Caption;
              //system / emulator info: a fresh form (it only hides what isn't
              //needed and would keep the image of the last system)
              if Wanted[i].FormClass = TTabSysEmu then
              begin
                SetRedraw(_pgc, False);
                _pgc.Pages[i].Controls[0].Free;
                PutForm(_pgc.Pages[i], TTabSysEmu);
                if Wanted[i].Tag = TABSYS then
                  TTabSysEmu(_pgc.Pages[i].Controls[0]).Configure(Sys.SystemImage, Sys.ShowInfo, Sys.AdditionalInfo, '');
              end;
            end;
          end
          else if FindKeptPage(Wanted, KeptPage, KeptWanted) then
          begin
            //other tabs, but this ROM can be shown in a tab that is there: only
            //that one is filled now, the tabs follow when the scrolling stops.
            _TabsPending := True;
            _pgc.Pages[KeptPage].Tag := Wanted[KeptWanted].Tag;
          end
          else
          begin
            Rebuilt := True;
            KeptPage := -1;
            RebuildPages(Sys, Wanted, nil, 0);
          end;

        end  //end of if emu has changed check
        else
          UseQPTab := False; //we arent changing the tabs, so it should already be there

        //populate the cache variables.

        _CacheLoadedSystem := Sys.Caption;
        _CacheLoadedEmu := Emu^.Name;

        if (Rom <> nil) and (ROM^ <> nil) then
        begin
          if _CacheROM = nil then
            _CacheROM := TQPROM.Create;
          _CacheROM.Assign(ROM^);
        end
        else
          FreeAndNil(_cacheROM);

        if _CacheEmu = nil then
          _CacheEmu := TQPEmu.Create;

        _CacheEmu.Assign(Emu^);

        if (Tool <> nil) and (Tool^ <> nil) then
        begin
          if _CacheTool = nil then
            _CacheTool := TQPTool.Create;
          _CacheTool.Assign(Tool^);
        end
        else
          FreeAndNil(_cacheTool);

      end; //end of valid sysindex found.

    end;  //end of if Emu^ = nil ELSE!

    //after checking for above tabs, check that SOME tab is added
    if (UseQPTab) and (_pgc.PageCount = 0) then
      AddPanel(TTabQuickPlay, TABQUICKPLAY, 'QuickPlay');

    if _pgc.PageCount = 1 then
    begin
      //no need for the tabs, or control bar
      _pgc.Pages[0].TabVisible := False;
    end;

    //initialise the first tab.
    Moveto := 0;
    for i := 0 to _pgc.PageCount - 1 do
    begin
      if JCLStrings.StrCompare(_pgc.Pages[i].Caption, CurrentTab)=0 then
      begin
        Moveto := i;
        Break;
      end;
    end;

    if _TabsPending then
    begin
      //only this page has the Tag of the new system
      if KeptPage >= 0 then
        Moveto := KeptPage
      else
        Moveto := _pgc.ActivePageIndex;
    end;

    PopulateTab(Moveto, _pgc.Pages[Moveto].Tag);

    _pgc.ActivePageIndex := Moveto;
  finally
    SetRedraw(_pgc, True);  //does nothing if the tabs stayed
  end;
  _TabsTimer.Enabled := _TabsPending;

  //draw it now: while a key is held, Windows would otherwise only draw when the
  //key is let go (it draws when no input is waiting), so a slow image stayed.
  _pgc.Update;
  //building new tabs is slow, the next ROM in the same tabs usually isn't: kept
  //apart, else the images after a change of the folder counted as slow too.
  if Rebuilt then
  begin
    _LastRebuildMs := GetTickCount - StartTime;
    _LastLoadMs := 0;
  end
  else
    _LastLoadMs := GetTickCount - StartTime;

end;

{-----------------------------------------------------------------------------}

function TJMediaSearch.ExpectedLoadTime(Emu : TQPEmu) : Cardinal;
var
  SameTabs : Boolean;
  SysIndex, PageIndex, WantedIndex : Integer;
  Wanted : TMediaPages;
begin
  //the same check as in BuildPageControl: do the tabs stay?
  if Emu = nil then
    SameTabs := (_CacheLoadedSystem = '') and (_CacheLoadedEmu = '')
  else
    SameTabs := (JCLStrings.StrCompare(_CacheLoadedSystem, Emu.System) = 0) and
                (JCLStrings.StrCompare(_CacheLoadedEmu, Emu.Name) = 0);
  if not SameTabs and (Emu <> nil) then
  begin
    SysIndex := SystemIndexOf(Emu.System);
    SameTabs := SysIndex = -1;
    if not SameTabs then
    begin
      Wanted := WantedPages(GetSystem(SysIndex), Emu, nil);
      SameTabs := PagesFit(Wanted) or FindKeptPage(Wanted, PageIndex, WantedIndex);
    end;
  end;
  if SameTabs then
    Result := _LastLoadMs
  else
    Result := _LastRebuildMs;
end;

{-----------------------------------------------------------------------------}
//don't miss in the function above this one where the types are added to the panel!
procedure TJMediaSearch.CreateDefaultTabFile(aFile : TFileName);
var
  tmpStr : TStringList;
begin

  tmpStr := TStringList.Create;
  try
    tmpStr.Capacity := 22;
    //Restomod order: the media tabs first, the folder names fit the
    //'Populate settings' (snaps, titles, carts, boxes, backs, mix3images).
    tmpStr.Add('MixImages=0');
    tmpStr.Add('ScreenShots=0');
    tmpStr.Add('Titles=0');
    tmpStr.Add('Cart=0');
    tmpStr.Add('Box=0');
    tmpStr.Add('Back=0');
    tmpStr.Add('Info=2');
    tmpStr.Add('Image Panel=3');
    tmpStr.Add('System Images=0');
    //the other tabs of the original QuickPlay
    tmpStr.Add('System Info=4');
    tmpStr.Add('General=3');
    tmpStr.Add('Flyers=0');
    tmpStr.Add('Game History=2');
    tmpStr.Add('Game Info=1');
    tmpStr.Add('MameCommand=6');
    tmpStr.Add('MameGameInit=7');
    tmpStr.Add('MameMessInfo=8');
    tmpStr.Add('MameStory=9');
    tmpStr.Add('MameSysinfo=10');
    tmpStr.Add('Marquees=0');
    tmpStr.Add('Samples=0');
    tmpStr.SaveToFile(aFile);
  finally
    FreeAndNil(tmpStr);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TJMediaSearch.DeleteDefaultTab(Index : Integer);
var
  i, ix : Integer;
  sys : TJMediaSystem;
begin
  //if the index passed isnt in the array, drop out.
  if (Index > High(_TabArray)) or (Index < Low(_TabArray)) then Exit;

  //loop through each system and remove the Tab if its present.
  for i := 0 to Self._Systems.Count-1 do
  begin
    Sys :=  TJMediaSystem(_Systems[i]);
    for ix := 0 to Sys.TabCount-1 do
    begin
      if JCLStrings.StrCompare(Sys.Tabs[ix].Caption, _TabArray[Index].Name) = 0 then
      begin
        Sys.DeleteTab(ix);
        Break;
      end;
    end;
  end;

  //if the index is last in the array, just chop it off the end.
  if Index = High(_TabArray) then
  begin
    SetLength(_TabArray, Length(_TabArray) - 1);
  end
  else
  begin
    //other remove the array element and move the array around a bit.
    Finalize(_TabArray[Index]);
    System.Move(_TabArray[Index +1], _TabArray[Index],
    (Length(_TabArray) - Index -1) * SizeOf(TTabRec) + 1);
    SetLength(_TabArray, Length(_TabArray) - 1);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TJMediaSearch.StopAllVideos();
var
  i : Integer;
begin
  if _Pgc = nil then
    Exit;
  for i := 0 to _Pgc.PageCount-1 do
    if (_Pgc.Pages[i].ControlCount > 0) and (_Pgc.Pages[i].Controls[0] is TtabImageViewer) then
      TtabImageViewer(_Pgc.Pages[i].Controls[0]).StopVideo;
end;

{-----------------------------------------------------------------------------}

procedure TJMediaSearch.DoTabChange(Sender : TObject);
var
  i : Integer;
begin
  //another tab was chosen before the tabs of the current ROM are there
  FinishTabs();

  //a video in a tab that isn't shown any more stops (coming back shows the
  //screenshot and starts the video again after the delay)
  for i := 0 to _Pgc.PageCount-1 do
    if (i <> _Pgc.ActivePageIndex) and (_Pgc.Pages[i].ControlCount > 0) and
       (_Pgc.Pages[i].Controls[0] is TtabImageViewer) then
      TtabImageViewer(_Pgc.Pages[i].Controls[0]).StopVideo;

  PopulateTab(_pgc.ActivePageIndex, _Pgc.Pages[_pgc.ActivePageIndex].Tag);
end;

{-----------------------------------------------------------------------------}
procedure TJMediaSearch.DoResize(Sender: TObject);
var test : TPageControl;
 test1 : Integer;
 test2 : TtabThumbBrowser;
 windowWidth : Integer;
 windowHeight : Integer;
 i  : integer ;

begin
//well the idea here was to get the image zize and media panel size.
//then if greater resize the image
// I can no get to the imaee?


//image := self.
//the media panel has change check the image size.

//   test1 := test.GetTabCount();
//  test := self.PageControl;
//    for i := 0 to test.PageCount -1  do
//    begin
//      //test1 := test.Pages[i].Height; // not the file size hight... just the page.
//       test1 := test.Pages[i].ImageIndex;
//        test1 :=    test.ParentWindow ;



      // test1 := test.Images[i]. ;
//      if  test.ExplicitHeight > test.Pages[i].Height then
//      begin
//       test1 := 0;
//      end;

//    end;


//  windowWidth := test.ExplicitWidth;   //width of the media window.
//  windowHeight := test.ExplicitHeight;   //hieght of the media window.
//   test1 := Sender.InstanceSize;


end;
{-----------------------------------------------------------------------------}

procedure TJMediaSearch.LoadConfig();
var
  Ini : TMemIniFile;
begin
  Ini := TMemIniFile.Create(_SystemsCfg);
  try

    _AddEmuTab := Ini.ReadBool('MediaSettings', 'AddEmuTab', True);
    _AutoMove := Ini.ReadBool('MediaSettings', 'AutoMove', False);
    _TimePerTab := Ini.ReadInteger('MediaSettings', 'TimePerTab', 10);
    //default: the system image of the ROMs' system (Restomod default)
    _DefaultFolderImg := TJMediaFolderImg(Ini.ReadInteger('MediaSettings', 'DefaultFolderImg', Integer(jfiROMSYS)));
    //_TabNavigation := TJTabNavigationType(Ini.readInteger('MediaSettings', 'TabNavigation', 0));

    //_CacheLoadedEmu := '';
    //_CacheLoadedSystem := '';
  finally
    FreeAndNil(Ini);
  end;

end;

{-----------------------------------------------------------------------------}

procedure TJMediaSearch.LoadSystems();
var
  Ini : TMemIniFile;
  inSys : TStringList;
  i, NewIndex : Integer;
begin

  _Systems.Clear;
  
  Ini := TMemIniFile.Create(_SystemsCfg);
  try

    inSys := TStringList.Create;
    try
      if FileExists(_SystemsFile) then
        inSys.LoadFromFile(_SystemsFile);

      _Systems.Capacity := InSys.Count;
    
      for i := 0 to inSys.Count-1 do
      begin
        newIndex := _Systems.Add(TJMediaSystem.Create(inSys[i]));
        TJMediaSystem(_Systems[newIndex]).LoadFromIni(ini);
      end;
      
    finally
      FreeAndNil(inSys);
    end;
    
  finally
    FreeAndNil(ini);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TJMediaSearch.LoadTabs();
var
  inFile : TStringList;
  i : Integer;
begin
  inFile := TStringList.Create;
  try
    if FileExists(_Tabfile) then
      inFile.LoadFromFile(_Tabfile);

    //get rid of any blank lines from the file.
    for i := inFile.Count-1 downto 0 do
      if inFile[i] = '' then
        inFile.Delete(i);

    //check for the existance of the system tab.  it should ALWAYS be in the file.
    if infile.IndexOf('System Info=4') = -1 then
    begin
      infile.Add('System Info=4');
      infile.SaveToFile(_Tabfile);
    end;

    //set the size of the tabs array.
    SetLength(_TabArray, inFile.Count);
    for i := 0 to inFile.Count-1 do
    begin
      _TabArray[i].Name := inFile.Names[i];
      _TabArray[i].DefaultType := TJTabType(StrToInt(inFile.ValueFromIndex[i]));
    end;
    
  finally
    FreeAndNil(inFile);
  end;
end;

{-----------------------------------------------------------------------------}

// image tabs: icons in the top right corner when the game has a manual or a
// video.  Manuals are looked for in every path of the system's tabs that ends
// with \manuals (as 'Populate' sets them up).  Only the folder names are put
// together here; the image tab looks for the files after the tab's icon delay.
procedure TJMediaSearch.PopulateIcons(aSystem : TJMediaSystem; TabIndex : Integer; aPage : TTabSheet);
var
  i, j : Integer;
  Dirs : TStringList;
  Dir : String;
  aTab : TJMediaTab;
begin
  if (aPage = nil) or (aPage.ControlCount = 0) or
     not (aPage.Controls[0] is TtabImageViewer) then
    Exit;
  aTab := aSystem.Tabs[TabIndex];

  Dirs := TStringList.Create;
  try
    for i := 0 to aSystem.TabCount-1 do
      for j := 0 to aSystem.Tabs[i].Paths.Count-1 do
      begin
        Dir := ExcludeTrailingPathDelimiter(Trim(aSystem.Tabs[i].Paths[j]));
        if SameText(ExtractFileName(Dir), 'manuals') and (Dirs.IndexOf(Dir) = -1) then
          Dirs.Add(Dir);
      end;

    //ES icon: is the game's ROM folder linked into ES-DE?
    if _CacheROM <> nil then
      TtabImageViewer(aPage.Controls[0]).SetESCheck(ExtractFilePath(_CacheROM.Path))
    else
      TtabImageViewer(aPage.Controls[0]).SetESCheck('');
    TtabImageViewer(aPage.Controls[0]).SetIcons(Dirs, aTab.IconManual, aTab.IconVideo, aTab.IconDelay);
  finally
    FreeAndNil(Dirs);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TJMediaSearch.PopulateTab(ActiveTab : Integer; TabIndex : Integer);
var
  SystemIndex : Integer;
begin
  // populate the tab with *WHATEVER* data it uses.
  // basically check the tabs array for what type of tab it is, and then
  // use that tab object to do the work.

  //we ignore system info tabs as these are populated when created.
  if (TabIndex = TABSYS) or (TabIndex = TABQUICKPLAY) then
    exit;

  if (tabIndex = TABTOOL) then
  begin
        tTabSysEmu(_pgc.Pages[ActiveTab].Controls[0]).Configure(_CacheTool.ExeImage, _CacheTool.ShowAddInfo, _CacheTool.AdditionalInfo, _CacheTool.HomePage)
  end;
  //check if the tab is a emulator or tools tab.
  if TabIndex = TABTOOL then
    tTabSysEmu(_pgc.Pages[ActiveTab].Controls[0]).Configure(_CacheTool.ExeImage, _CacheTool.ShowAddInfo, _CacheTool.AdditionalInfo, _CacheTool.HomePage)
  else if TabIndex = TABEMU then
    tTabSysEmu(_pgc.Pages[ActiveTab].Controls[0]).Configure(_CacheEmu.ExeImage, _CacheEmu.ShowAddInfo, _CacheEmu.AdditionalInfo, _CacheEmu.HomePage)
  else
  begin
    //its a rom tab.

    //get the system first.
    SystemIndex := SystemIndexOf(_CacheEmu.System);
    if SystemIndex <> -1 then
    begin
      TJMediaSystem(_Systems[SystemIndex]).Tabs[TabIndex].PopulateTab(_pgc.Pages[ActiveTab], _CacheROM, Self._CfgDir);
      PopulateInfoText(TJMediaSystem(_Systems[SystemIndex]), TabIndex, _pgc.Pages[ActiveTab]);
      PopulateIcons(TJMediaSystem(_Systems[SystemIndex]), TabIndex, _pgc.Pages[ActiveTab]);
    end;

  end;
end;

{-----------------------------------------------------------------------------}

// Image and thumbnail tabs can show the text of another (text) tab below the
// images, eg the game info from a dat file.  The text tab doesn't need to be
// enabled itself.
procedure TJMediaSearch.PopulateInfoText(Sys : TJMediaSystem; TabIndex : Integer; useTab : TTabSheet);
var
  MediaTab : TJMediaTab;
  InfoIndex, i : Integer;
  InfoText : TStringList;
  TmpTab : TJMediaTab;
  InfoFont : TFont;
  HasInfo : Boolean;
begin
  if (useTab = nil) or (useTab.ControlCount = 0) then
    Exit;

  MediaTab := Sys.Tabs[TabIndex];
  if not (MediaTab.TabType in [jtabImages, jtabThumbnail]) then
    Exit;

  HasInfo := False;
  InfoFont := nil;
  InfoText := TStringList.Create;
  try
    if _ShowInfoText and (MediaTab.InfoTab <> '') and (_CacheROM <> nil) then
    begin
      InfoIndex := Sys.IndexOf(MediaTab.InfoTab);
      if (InfoIndex <> -1) and (InfoIndex <> TabIndex) then
      begin
        HasInfo := Sys.Tabs[InfoIndex].GetInfoText(InfoText, _CacheROM, _CfgDir);
        InfoFont := Sys.Tabs[InfoIndex].TextOpt;
      end
      else if InfoIndex = -1 then
      begin
        //the text tab was never configured for this system: use its default
        //type, which reads the default dat file from the settings dir.
        for i := 0 to High(_TabArray) do
          if JCLStrings.StrCompare(_TabArray[i].Name, MediaTab.InfoTab) = 0 then
          begin
            TmpTab := TJMediaTab.Create;
            try
              TmpTab.TabType := _TabArray[i].DefaultType;
              HasInfo := TmpTab.GetInfoText(InfoText, _CacheROM, _CfgDir);
            finally
              FreeAndNil(TmpTab);
            end;
            Break;
          end;
      end;
    end;


    if useTab.Controls[0] is TtabImageViewer then
    begin
      if HasInfo then
        TtabImageViewer(useTab.Controls[0]).ShowInfoText(InfoText, InfoFont)
      else
        TtabImageViewer(useTab.Controls[0]).HideInfoText;
    end
    else if useTab.Controls[0] is TtabThumbBrowser then
    begin
      if HasInfo then
        TtabThumbBrowser(useTab.Controls[0]).ShowInfoText(InfoText, InfoFont)
      else
        TtabThumbBrowser(useTab.Controls[0]).HideInfoText;
    end;
  finally
    FreeAndNil(InfoText);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TJMediaSearch.SaveConfig();
var
  Ini : TMemIniFile;
begin
  Ini := TMemIniFile.Create(_SystemsCfg);
  try

    Ini.WriteBool('MediaSettings', 'AddEmuTab', _AddEmuTab);
    Ini.WriteBool('MediaSettings', 'AutoMove', _AutoMove);
    Ini.WriteInteger('MediaSettings', 'TimePerTab', _TimePerTab);
    Ini.WriteInteger('MediaSettings', 'DefaultFolderImg', Integer(_DefaultFolderImg));
    //Ini.WriteInteger('MediaSettings', 'TabNavigation', Integer(_TabNavigation));

    Ini.UpdateFile;

    _CacheLoadedEmu := '';
    _CacheLoadedSystem := '';
    _ForceRebuild := True;

  finally
    FreeAndNil(Ini);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TJMediaSearch.SaveSystems();
var
  i : Integer;
  ini : TMemIniFile;
begin
  ini := TMemIniFile.Create(_SystemsCfg);
  try

    for i := 0 to _Systems.Count-1 do
      TJMediaSystem(_Systems[i]).SaveToIni(Ini);

    Ini.UpdateFile;
    
  finally
    FreeAndNil(Ini);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TJMediaSearch.SaveTabs();
var
  outFile : TStringList;
  i : Integer;
begin

  outFile := TStringList.Create;
  Try

    OutFile.Capacity := Length(_TabArray);
    for i := 0 to High(_TabArray) do
      OutFile.Add(_TabArray[i].Name + '=' + IntToStr( Integer(_TabArray[i].DefaultType) ) );

    OutFile.SaveToFile(_Tabfile);

  Finally
    FreeAndNil(outFile);
  end;
end;

{-----------------------------------------------------------------------------}

{ The folder of the file the tab TabCaption shows first for ROM, for the tool
  variable %MEDIADIR:<Tab>%. The tab searches its paths in order with the same
  search it uses for showing, so this works for tabs that aren't open, too.
  For an image inside a zip the zip file is returned. '' if the system has no
  such image or thumbnail tab or it finds nothing. The tab's list of found
  files stays as it was. }
Function TJMediaSearch.ShownMediaDir(TabCaption : String; ROM : TQPROM; Emu : TQPEmu) : String;
var
  SysIndex, TabIndex, i : Integer;
  Tab : TJMediaTab;
  OldFound : TStringList;
begin
  Result := '';
  if (ROM = nil) or (Emu = nil) then
    exit;

  SysIndex := Self.SystemIndexOf(Emu.System);
  if SysIndex = -1 then
    exit;

  TabIndex := Self.Systems[SysIndex].IndexOf(TabCaption);
  if TabIndex = -1 then
    exit;

  Tab := Self.Systems[SysIndex].Tabs[TabIndex];
  if (Tab.TabType <> jtabImages) and (Tab.TabType <> jtabThumbnail) then
    exit;

  OldFound := TStringList.Create;
  try
    OldFound.Assign(Tab.FilesFound);
    try
      Tab.SearchForFiles(ROM);
      for i := 0 to Tab.FilesFound.Count-1 do
      begin
        if Tab.FilesFound.Names[i] <> '' then
        begin
          //an image inside a zip: 'zipfile=image'
          Result := Tab.FilesFound.Names[i];
          Break;
        end
        else if (Tab.TabType <> jtabImages) or HasImageFileExt(Tab.FilesFound[i]) then
        begin
          //no trailing \ : "C:\dir\" would end the quotes early on a command line
          Result := ExcludeTrailingPathDelimiter(ExtractFilePath(Tab.FilesFound[i]));
          Break;
        end;
      end;
    finally
      Tab.FilesFound.Assign(OldFound);
    end;
  finally
    FreeAndNil(OldFound);
  end;
end;

{-----------------------------------------------------------------------------}

Function TJMediaSearch.SystemIndexOf(Sys : String) : Integer;
var
  i : Integer;
begin
  Result := -1;
  for i := 0 to _Systems.Count-1 do
    if JCLSTrings.StrCompare(Sys, TJMediaSystem(_Systems[i]).Caption) = 0 then
    begin
      Result := i;
      Break;
    end;
end;

{-----------------------------------------------------------------------------}


end.
