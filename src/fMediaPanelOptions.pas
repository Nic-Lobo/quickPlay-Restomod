unit fMediaPanelOptions;

interface

uses
  Windows, Messages, SysUtils, Variants, Classes, Graphics, Controls, Forms,
  Dialogs, StdCtrls, Mask, JvExMask, JvSpin, ExtCtrls, ComCtrls, JvExStdCtrls,
  JvButton, JvCtrls, VirtualTrees, VirtualTrees.Types, uVTHeaderFix, uMediaPanelClasses, JvComponent, JvBaseDlg,
  JvBrowseFolder, Spin, JvToolEdit, activeX, uMediaMiscTypes, JvComponentBase,
  fJWinFontForm, CheckLst, uMediaTabClass, uMediaSystemClass;

type
  //one row of the 'Path Overview' page: a path of a tab (media or video) or a
  //system image, and where it belongs.
  TMPPathEntry = record
    Sys : Integer;      //index of the system
    Tab : Integer;      //index of the tab in the system (-1 = system image)
    Kind : Integer;     //0 = media path, 1 = video path, 2 = system image, 3 = empty tab
    Line : Integer;     //line in the tab's path list
    Path : String;
    NewPath : String;   //result of 'Find/Replace' ('' = no change)
    Missing : Boolean;
    Empty : Boolean;    //an enabled image/thumbnail tab without media paths
  end;

  TFrmMediaPanelOptions = class(TJWinFontForm)
    BtnOK: TButton;
    BtnCancel: TButton;
    PanHeader: TPanel;
    lblHeader: TLabel;
    Image1: TImage;
    VTTabs: TVirtualStringTree;
    pgMediaOptions: TPageControl;
    VTSystems: TVirtualStringTree;
    TabGeneral: TTabSheet;
    TabPaths: TTabSheet;
    ChkEmuTab: TCheckBox;
    pgConfig: TPageControl;
    TabSystemConfig: TTabSheet;
    TabTabConfig: TTabSheet;
    pgTabOptions: TPageControl;
    TabThumbnails: TTabSheet;
    lblThumbHeight: TLabel;
    lblThumbWidth: TLabel;
    lblThbHorzGap: TLabel;
    lblThbVertGap: TLabel;
    RadThumbBottom: TRadioButton;
    RadThumbOnTop: TRadioButton;
    ChkThumbCaption: TCheckBox;
    TabImages: TTabSheet;
    GrpPaths: TGroupBox;
    LstPaths: TListBox;
    BtnAddDir: TJvImgBtn;
    BtnAddCompress: TJvImgBtn;
    BtnDelMedia: TJvImgBtn;
    ChkCloneSearch: TCheckBox;
    jvBrowse: TJvBrowseForFolderDialog;
    CmbTabType: TComboBox;
    lblSystems: TLabel;
    lblTabs: TLabel;
    ChkEnableSlideshow: TCheckBox;
    lblTimeOut: TLabel;
    lblSeconds: TLabel;
    ChkShowControlBar: TCheckBox;
    TxtImageSlideTime: TSpinEdit;
    TabTextConfig: TTabSheet;
    CmbSearchMatch: TComboBox;
    ChkSearchROMdir: TCheckBox;
    btnDeleteDefaultTab: TJvImgBtn;
    btnAddDefaultTab: TJvImgBtn;
    BtnFontChange: TButton;
    ShpFontColour: TShape;
    lblFontName: TLabel;
    lblFontSize: TLabel;
    lblFontStyle: TLabel;
    TxtThumbVertGap: TSpinEdit;
    TxtThumbHorzGap: TSpinEdit;
    TxtThumbWidth: TSpinEdit;
    TxtThumbHeight: TSpinEdit;
    TxtSysImage: TJvFilenameEdit;
    lblSysImage: TLabel;
    ChkShowAddInfo: TCheckBox;
    MemoSysInfo: TMemo;
    lblSystemConfigHeader: TLabel;
    GrpFolderImg: TRadioGroup;
    GrpAutoMove: TGroupBox;
    TxtTimePerTab: TSpinEdit;
    ChkAutoMoveThroughTabs: TCheckBox;
    TabInfoConfig: TTabSheet;
    lblInfoTab: TLabel;
    lblInfoHint: TLabel;
    CmbInfoTab: TComboBox;
    TabVideoConfig: TTabSheet;
    lblVideoPaths: TLabel;
    lblVideoHint: TLabel;
    LstVideoPaths: TListBox;
    BtnAddVideoDir: TButton;
    BtnDelVideoDir: TButton;
    procedure BtnAddCompressClick(Sender: TObject);
    procedure VTTabsCompareNodes(Sender: TBaseVirtualTree; Node1,
      Node2: PVirtualNode; Column: TColumnIndex; var Result: Integer);
    procedure VTTabsDragDrop(Sender: TBaseVirtualTree; Source: TObject;
      DataObject: IDataObject; Formats: TFormatArray; Shift: TShiftState;
      Pt: TPoint; var Effect: Integer; Mode: TDropMode);
    procedure VTTabsDragOver(Sender: TBaseVirtualTree; Source: TObject;
      Shift: TShiftState; State: TDragState; Pt: TPoint; Mode: TDropMode;
      var Effect: Integer; var Accept: Boolean);
    procedure BtnOKClick(Sender: TObject);
    procedure TabSystemConfigExit(Sender: TObject);
    procedure VTTabsChecked(Sender: TBaseVirtualTree; Node: PVirtualNode);
    procedure TabTabConfigExit(Sender: TObject);
    procedure BtnFontChangeClick(Sender: TObject);
    procedure btnAddDefaultTabClick(Sender: TObject);
    procedure btnDeleteDefaultTabClick(Sender: TObject);
    procedure BtnDelMediaClick(Sender: TObject);
    procedure BtnAddDirClick(Sender: TObject);
    procedure BtnAddVideoDirClick(Sender: TObject);
    procedure BtnDelVideoDirClick(Sender: TObject);
    procedure VTTabsFocusChanging(Sender: TBaseVirtualTree; OldNode,
      NewNode: PVirtualNode; OldColumn, NewColumn: TColumnIndex;
      var Allowed: Boolean);
    procedure VTSystemsFocusChanging(Sender: TBaseVirtualTree; OldNode,
      NewNode: PVirtualNode; OldColumn, NewColumn: TColumnIndex;
      var Allowed: Boolean);
    procedure FormCreate(Sender: TObject);
    procedure VTSystemsGetImageIndex(Sender: TBaseVirtualTree;
      Node: PVirtualNode; Kind: TVTImageKind; Column: TColumnIndex;
      var Ghosted: Boolean; var ImageIndex: Integer);
    procedure FormShow(Sender: TObject);
    procedure VTTabsGetText(Sender: TBaseVirtualTree; Node: PVirtualNode;
      Column: TColumnIndex; TextType: TVSTTextType; var CellText: string);
    procedure VTSystemsGetText(Sender: TBaseVirtualTree; Node: PVirtualNode;
      Column: TColumnIndex; TextType: TVSTTextType; var CellText: string);
    procedure VTTabsInitNode(Sender: TBaseVirtualTree; ParentNode,
      Node: PVirtualNode; var InitialStates: TVirtualNodeInitStates);
  private
    { Private declarations }
    _CacheLastDir : String;
    _ms : TJMediaSearch;
    _SelectedSystem : Integer;
    _SelectedTab : Integer;
    _SelectedTabObj : TJMediaTab; //the tab shown; _SelectedTab follows it (tabs can be moved)
    _InfoTabNames : TStringList; //tab name for each entry of CmbInfoTab ('' = none)
    procedure SetEnabledTabs();
    procedure LoadSystemConfig();
    procedure SaveSystemConfig();
    procedure LoadTabConfig(Tab : PTabRec);
    procedure SaveTabConfig();
    procedure UpdateTextFont(WithFont : TFont);
    procedure LoadInfoTabChoices(CurrentTab : String; Selected : String);

    //editor additions: missing paths, path overview with find/replace, copy tabs.
  private
    _SysMissing : array of Boolean;
    _SysEmpty : array of Boolean; //an enabled image/thumbnail tab without paths
    _Entries : array of TMPPathEntry;
    _Seq : Integer;
    _CopyList : TCheckListBox;
    _CopySwapChk, _CopySettingsChk : TCheckBox;
    TabOverview : TTabSheet;
    TabPopulate : TTabSheet;
    MemPopMap, MemPopAll : TMemo;
    EdtPopAllTab : TEdit;
    BtnPopulate : TButton;
    _PopAutoMap, _PopAutoAll : String; //filled from the media folders, not changed by the user ('' = saved ones)
    //'Icons' page of image tabs (made at run time)
    TabIconConfig : TTabSheet;
    ChkIconManual, ChkIconVideo : TCheckBox;
    TxtIconDelay : TSpinEdit;
    EdtOvFilter, EdtOvFind, EdtOvReplace : TEdit;
    ChkOvMissing, ChkOvEnabled, ChkOvIgnoreCase, ChkOvEmpty : TCheckBox;
    LblOvCount : TLabel;
    LvPaths : TListView;
    BtnCopyTabs, BtnCopyFrom : TButton;
    procedure BuildEditorControls();
    procedure FitGeneralPage();
    function MakeRow(aParent : TWinControl) : TPanel;
    function MakeLabel(aParent : TWinControl; const aCaption : String) : TLabel;
    function MakeEdit(aParent : TWinControl; aWidth : Integer) : TEdit;
    function MakeCheck(aParent : TWinControl; const aCaption : String; aClick : TNotifyEvent) : TCheckBox;
    function MakeButton(aParent : TWinControl; const aCaption : String; aClick : TNotifyEvent) : TButton;
    function TextW(const S : String) : Integer;
    procedure FlushCurrent();
    procedure ReloadCurrentView();
    procedure RefreshSystemStatus(OnlySystem : Integer = -1);
    procedure UpdateSysImageColor();
    procedure FillOverview(MatchesOnly : Boolean);
    function ReplaceText(const S : String) : String;
    procedure GotoEntry(Index : Integer);
    procedure EditPathItem(LB : TListBox);
    procedure CopyTab(SrcTab, DstTab : TJMediaTab; SwapNames : Boolean; const FromSys, ToSys : String);
    procedure PgMediaOptionsChanging(Sender: TObject; var AllowChange: Boolean);
    procedure PgMediaOptionsChange(Sender: TObject);
    procedure PathListDrawItem(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
    procedure PathListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure PathListDblClick(Sender: TObject);
    procedure SyncSelectedTab();
    procedure FitPathListHeight(LB : TListBox);
    procedure TxtSysImageChange(Sender: TObject);
    procedure VTSystemsPaintText(Sender: TBaseVirtualTree; const TargetCanvas: TCanvas;
      Node: PVirtualNode; Column: TColumnIndex; TextType: TVSTTextType);
    procedure OvRefreshClick(Sender: TObject);
    procedure OvPreviewClick(Sender: TObject);
    procedure OvReplaceClick(Sender: TObject);
    procedure OvRemoveMissingClick(Sender: TObject);
    procedure OvExportClick(Sender: TObject);
    procedure LvPathsDblClick(Sender: TObject);
    procedure LvPathsCustomDrawItem(Sender: TCustomListView; Item: TListItem;
      State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure BtnCopyTabsClick(Sender: TObject);
    procedure BtnCopyFromClick(Sender: TObject);
    procedure BtnPopulateClick(Sender: TObject);
    procedure LoadPopulateSettings();
    procedure SavePopulateSettings();
    function PopulateFolderOf(const TabName : String) : String;
    function JoinedLines(Lines : TStrings) : String;
    function PopulateLineFor(const aFolder : String) : String;
    procedure GetPopulateAllFolders(List : TStrings);
    procedure BtnGetFoldersClick(Sender: TObject);
    procedure ShowCopyDialog(CopyFrom : Boolean);
    function CopyTabsBetween(Src, Dst : TJMediaSystem; const OnlyTab : String;
      SwapNames, SettingsOnly, SkipMissing : Boolean) : Integer;
    procedure OvDisableEmptyClick(Sender: TObject);
    procedure CopyDlgAllClick(Sender: TObject);
    procedure CopyDlgNoneClick(Sender: TObject);
    procedure CopyDlgSettingsOnlyClick(Sender: TObject);
    procedure CopyTabSettings(SrcTab, DstTab : TJMediaTab);
  public
    destructor Destroy; override;
    { Public declarations }
    Property MS : TJMediaSearch read _ms write _ms;
  end;

implementation

uses JCLStrings, IniFiles, fMain, fMediaAddDefaultTab, ujImages,
     uFolderDialog, uStyle, fMediaFolders;

{$R *.dfm}

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.SetEnabledTabs();
var
  aNode : PVirtualNode;
  _TabIndex : Integer;
  TabRec : PTabRec;
begin

  //Load which tabs are enabled/disabled for this system
  VTTabs.BeginUpdate;
  try

  aNode := VTTabs.GetFirst;
  while aNode <> nil do
  begin
    TabRec := VTTabs.GetNodeData(aNode);

    _TabIndex := MS.Systems[_SelectedSystem].IndexOf(TabRec^.Name);

    if (_TabIndex <> -1) and
       (MS.Systems[_SelectedSystem].Tabs[_TabIndex].Enabled) then
      VTTabs.CheckState[aNode] := csCheckedNormal
    else
      VTTabs.CheckState[aNode] := csUncheckedNormal;
   
    aNode := VTTabs.GetNextSibling(aNode);

  end; //end of while statement

  finally
    VTTabs.EndUpdate;
  end;
  
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.LoadSystemConfig();
begin
  ChkShowAddInfo.Checked := MS.Systems[_SelectedSystem].ShowInfo;
  TxtSysImage.FileName := MS.Systems[_SelectedSystem].SystemImage;
  memoSysInfo.Clear;
  memoSysInfo.Lines.AddStrings(MS.Systems[_SelectedSystem].AdditionalInfo);
  UpdateSysImageColor();
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.SaveSystemConfig();
begin
  MS.Systems[_SelectedSystem].ShowInfo := ChkShowAddInfo.Checked;
  MS.Systems[_SelectedSystem].SystemImage := TxtSysImage.FileName;
  MS.Systems[_SelectedSystem].AdditionalInfo.Clear;
  MS.Systems[_SelectedSystem].AdditionalInfo.AddStrings(memoSysInfo.Lines);
end;

{-----------------------------------------------------------------------------}

// the tabs of a system can be moved (enabling a tab, Copy from, ...), so
// _SelectedTab is looked up again from the tab object before it's used.
procedure TFrmMediaPanelOptions.SyncSelectedTab();
var
  i : Integer;
begin
  if (_SelectedTabObj = nil) or (MS = nil) or
     (_SelectedSystem < 0) or (_SelectedSystem >= MS.SystemCount) then
    Exit;
  _SelectedTab := -1;
  for i := 0 to MS.Systems[_SelectedSystem].TabCount-1 do
    if MS.Systems[_SelectedSystem].Tabs[i] = _SelectedTabObj then
    begin
      _SelectedTab := i;
      Break;
    end;
end;

procedure TFrmMediaPanelOptions.LoadTabConfig(Tab : PTabRec);
var
  MediaTab : TJMediaTab;
begin
  self._SelectedTab := MS.Systems[_SelectedSystem].IndexOf(Tab.Name);

  if _SelectedTab = -1 then
  begin
    //Not found, no configuration present.  Create config and set defaults.
    _SelectedTab := MS.Systems[_SelectedSystem].AddNewTab;
    MediaTab := MS.Systems[_SelectedSystem].Tabs[_SelectedTab];
    _SelectedTabObj := MediaTab;
    MediaTab.Caption := Tab.Name;

    if Tab.DefaultType = jTabSystem then
    begin
      MediaTab.TabType := jTabSystem;
      pgConfig.ActivePageIndex := 0;
      LoadSystemConfig();
    end
    else
    begin
      pgConfig.ActivePageIndex := 1;
      CmbTabType.ItemIndex := Integer(Tab.DefaultType);
      CmbSearchMatch.ItemIndex := 0;
      ChkCloneSearch.Checked := False;
      LstPaths.Clear;
      ChkSearchROMDir.Checked := False;
      pgTabOptions.ActivePageIndex := 0;

      //set the options values
      TxtThumbHeight.Value := 300;
      TxtThumbWidth.Value := 300;
      TxtThumbHorzGap.Value := 4;
      TxtThumbVertGap.Value := 4;
      RadThumbBottom.Checked := True;
      ChkThumbCaption.Checked := True;

      ChkEnableSlideshow.Checked := True;
      TxtImageSlideTime.Value := 5;
      ChkShowControlBar.Checked := True;

      LoadInfoTabChoices(MediaTab.Caption, '');

      LstVideoPaths.Clear;

      ChkIconManual.Checked := True;
      ChkIconVideo.Checked := True;
      TxtIconDelay.Value := 1000;

      updateTextFont(MediaTab.TextOpt);
    end;
  end
  else
  begin
    //Tab found, load configuration.
    MediaTab := MS.Systems[_SelectedSystem].Tabs[_SelectedTab];
    _SelectedTabObj := MediaTab;

    if MediaTab.Tabtype = jTabSystem then
    begin
      pgConfig.ActivePageIndex := 0;
      LoadSystemConfig();
    end
    else
    begin
      pgConfig.ActivePageIndex := 1;
      CmbTabType.ItemIndex := Integer(MediaTab.TabType);
      CmbSearchMatch.ItemIndex := Integer(MediaTab.SearchType);
      ChkCloneSearch.Checked := MediaTab.MAMEuseParentForSearch;
      ChkSearchROMDir.Checked := MediaTab.SearchInROMPath;
      LstPaths.Clear;
      LstPaths.Items.AddStrings(MediaTab.Paths);

      //now load the tab specific options.
      TxtThumbHeight.Value := MediaTab.ThumbOpt.Height;
      TxtThumbWidth.Value := MediaTab.ThumbOpt.Width;
      TxtThumbHorzGap.Value := MediaTab.ThumbOpt.HorizontalGap;
      TxtThumbVertGap.Value := MediaTab.ThumbOpt.VerticalGap;
      if MediaTab.ThumbOpt.CaptionOnTop then
        RadThumbOnTop.Checked := True
      else
        RadThumbBottom.Checked := True;

      ChkThumbCaption.Checked := MediaTab.ThumbOpt.ShowCaption;

      ChkEnableSlideshow.Checked := MediaTab.ImageOpt.SlideShowEnabled;
      TxtImageSlideTime.Value := MediaTab.ImageOpt.SlideShowTimeout;
      ChkShowControlBar.Checked := MediaTab.ImageOpt.ShowControlBar;

      LoadInfoTabChoices(MediaTab.Caption, MediaTab.InfoTab);

      LstVideoPaths.Clear;
      LstVideoPaths.Items.AddStrings(MediaTab.VideoPaths);

      ChkIconManual.Checked := MediaTab.IconManual;
      ChkIconVideo.Checked := MediaTab.IconVideo;
      TxtIconDelay.Value := MediaTab.IconDelay;

      updateTextFont(MediaTab.TextOpt);
    end;
  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.SaveTabConfig();
var
  MediaTab : TJMediaTab;
  ThumbOpt : TJTabThumbNailOpt;
  ImageOpt : TJTabImagesOpt;
begin
  SyncSelectedTab();
  if (_SelectedTab < 0) or (_SelectedTab >= MS.Systems[_SelectedSystem].TabCount) then
    Exit;
  MediaTab := MS.Systems[_SelectedSystem].Tabs[_SelectedTab];

  MediaTab.TabType := TJTabType(CmbTabType.ItemIndex);
  MediaTab.SearchType := TJSearchType(CmbSearchMatch.ItemIndex);
  MediaTab.MAMEuseParentForSearch := ChkCloneSearch.Checked;
  MediaTab.SearchInROMPath := ChkSearchROMDir.Checked;
  MediaTab.Paths.Clear;
  MediaTab.Paths.AddStrings(LstPaths.Items);

  //record properties can't be changed field by field, so fill a copy and assign it.
  ThumbOpt := MediaTab.ThumbOpt;
  ThumbOpt.Width := TxtThumbWidth.Value;
  ThumbOpt.Height := TxtThumbHeight.Value;
  ThumbOpt.VerticalGap := TxtThumbVertGap.Value;
  ThumbOpt.HorizontalGap := TxtThumbHorzGap.Value;
  ThumbOpt.ShowCaption := ChkThumbCaption.Checked;
  ThumbOpt.CaptionOnTop := RadThumbOnTop.Checked;
  MediaTab.ThumbOpt := ThumbOpt;

  ImageOpt := MediaTab.ImageOpt;
  ImageOpt.SlideShowEnabled := ChkEnableSlideShow.Checked;
  ImageOpt.SlideShowTimeout := TxtImageSlideTime.Value;
  ImageOpt.ShowControlBar := ChkShowControlBar.Checked;
  MediaTab.ImageOpt := ImageOpt;

  //item 0 is '(none)'
  if (CmbInfoTab.ItemIndex > 0) and (_InfoTabNames <> nil) and
     (CmbInfoTab.ItemIndex < _InfoTabNames.Count) then
    MediaTab.InfoTab := _InfoTabNames[CmbInfoTab.ItemIndex]
  else
    MediaTab.InfoTab := '';

  MediaTab.VideoPaths.Clear;
  MediaTab.VideoPaths.AddStrings(LstVideoPaths.Items);

  MediaTab.IconManual := ChkIconManual.Checked;
  MediaTab.IconVideo := ChkIconVideo.Checked;
  MediaTab.IconDelay := TxtIconDelay.Value;
end;

{-----------------------------------------------------------------------------}

// fills the 'Info' combo with all text tabs (dat file tabs) the selected system
// could use, so their text can be shown below the images of this tab.
procedure TFrmMediaPanelOptions.LoadInfoTabChoices(CurrentTab : String; Selected : String);
var
  i, j, SysTabIndex : Integer;
  TabType : TJTabType;
  TypeNames : TStringList;
  Shown : String;
begin
  if _InfoTabNames = nil then
    _InfoTabNames := TStringList.Create;
  _InfoTabNames.Clear;

  //the entries show the tab's type ('Game history dat file'), the tab names
  //are kept in _InfoTabNames.
  TypeNames := TStringList.Create;
  try
    for i := 0 to MS.TabCount-1 do
    begin
      if JCLStrings.StrCompare(MS.Tabs[i].Name, CurrentTab) = 0 then
        continue;

      //use the type configured for this system if there is one, else the default type.
      SysTabIndex := MS.Systems[_SelectedSystem].IndexOf(MS.Tabs[i].Name);
      if SysTabIndex <> -1 then
        TabType := MS.Systems[_SelectedSystem].Tabs[SysTabIndex].TabType
      else
        TabType := MS.Tabs[i].DefaultType;

      if JTabIsText(TabType) then
      begin
        _InfoTabNames.Add(MS.Tabs[i].Name);
        TypeNames.Add(CmbTabType.Items[Ord(TabType)]);
      end;
    end;

    //keep a saved choice visible even if that tab has since changed type.
    if (Selected <> '') and (_InfoTabNames.IndexOf(Selected) = -1) then
    begin
      _InfoTabNames.Add(Selected);
      TypeNames.Add(Selected);
    end;

    CmbInfoTab.Items.BeginUpdate;
    try
      CmbInfoTab.Items.Clear;
      CmbInfoTab.Items.Add('(none)');
      for i := 0 to TypeNames.Count-1 do
      begin
        Shown := TypeNames[i];
        //two tabs of the same type: add the tab name so they can be told apart
        for j := 0 to TypeNames.Count-1 do
          if (j <> i) and (TypeNames[j] = TypeNames[i]) then
          begin
            Shown := Shown + ' (' + _InfoTabNames[i] + ')';
            Break;
          end;
        CmbInfoTab.Items.Add(Shown);
      end;
    finally
      CmbInfoTab.Items.EndUpdate;
    end;

    _InfoTabNames.Insert(0, ''); //matches the '(none)' entry
    if Selected <> '' then
      CmbInfoTab.ItemIndex := _InfoTabNames.IndexOf(Selected)
    else
      CmbInfoTab.ItemIndex := 0;
  finally
    FreeAndNil(TypeNames);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.UpdateTextFont(WithFont : TFont);
begin
  lblFontName.Caption := withFont.Name;
  lblFontSize.Caption := IntToStr(withFont.Size);
  shpFontColour.Brush.Color := withFont.Color;

  lblFontStyle.Caption := '';
  if (fsBold in WithFont.Style) then
    lblFontStyle.Caption := lblFontStyle.Caption + 'Bold ';

  if (fsItalic in WithFont.Style) then
    lblFontStyle.Caption := lblFontStyle.Caption + 'Italic ';

  if (fsUnderLine in WithFont.Style) then
    lblFontStyle.Caption := lblFontStyle.Caption + 'Underline ';

  if (fsStrikeOut in WithFont.Style) then
    lblFontStyle.Caption := lblFontStyle.Caption + 'Strikethrough ';
end;

{-----------------------------------------------------------------------------}

destructor TFrmMediaPanelOptions.Destroy;
begin
  FreeAndNil(_InfoTabNames);
  inherited;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.FormCreate(Sender: TObject);
var
  i : Integer;
  Ini : TMemIniFile;
begin
  pgMediaOptions.ActivePageIndex := 0;

  pgConfig.ActivePageIndex := 0;
  for i := 0 to pgConfig.PageCount-1 do
    pgConfig.Pages[i].TabVisible := False;

  //the font of the text fields is a global setting now (Appearance Options ->
  //Media Panel), so the per tab 'Text' page isn't shown any more.
  TabTextConfig.TabVisible := False;

  //load in the CacheLastDir value.
  Ini := TMemIniFile.Create(MainFrm.Settings.Paths.SettingsFile);
  try
    _CacheLastDir := Ini.ReadString('MOCache', 'LastDir', '');
  finally
    FreeAndNil(Ini);
  end;

  BuildEditorControls();
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.FitGeneralPage();
var
  Bottom : Integer;

  procedure Fit(aControl : TControl);
  begin
    if Bottom - aControl.Top > 100 then
      aControl.Height := Bottom - aControl.Top;
  end;

begin
  pgMediaOptions.HandleNeeded;
  Bottom := TabGeneral.ClientHeight - MulDiv(8, Screen.PixelsPerInch, 96);
  Fit(VTSystems);
  Fit(VTTabs);
  Fit(pgConfig);

  //the system list needs no horizontal scroll bar; with it, the vertical
  //scroll range came out too short and the scroll bar jumped back before the
  //last system
  VTSystems.ScrollBarOptions.ScrollBars := ssVertical;
  VTSystems.UpdateScrollBars(True);
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.FormShow(Sender: TObject);
begin
  //the system list, the tab list and the configuration pages end a little
  //above the bottom of the page, whatever its real height is (it depends on
  //the Windows font scaling) - otherwise the last systems can't be reached
  FitGeneralPage();

  LoadPopulateSettings();   //(needs MS)

  if MS <> nil then
  begin
    //set the configuration options.
    ChkEmuTab.Checked := MS.AddEmuTab;
    ChkAutoMoveThroughTabs.Checked := MS.AutoMove;
    TxtTimePerTab.Value := MS.TimePerTab;
    GrpFolderImg.ItemIndex := Integer(MS.DefaultFolderImg);

    VTSystems.RootNodeCount := MS.SystemCount;

    //the font is final now: lines as high as the text (owner drawn lists)
    FitPathListHeight(LstPaths);
    FitPathListHeight(LstVideoPaths);

    VTTabs.NodeDataSize := SizeOf(TTabRec);
    VTTabs.RootNodeCount := MS.TabCount;

    VTSystems.Selected[VTSystems.GetFirst] := True;
    VTSystems.FocusedNode := VTSystems.GetFirst;

    RefreshSystemStatus();
  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.BtnAddDirClick(Sender: TObject);
begin
  //Set the initial directory.
  if (_CacheLastDir <> '') and (DirectoryExists(_CacheLastDir)) then
    jvBrowse.Directory := _CacheLastDir;

  if ExecuteFolderDialog(jvBrowse) then
    if jvBrowse.Directory <> '' then
    begin
      LstPaths.Items.Add(jvBrowse.Directory);
      _CacheLastDir := jvBrowse.Directory;
    end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.BtnAddVideoDirClick(Sender: TObject);
begin
  if (_CacheLastDir <> '') and (DirectoryExists(_CacheLastDir)) then
    jvBrowse.Directory := _CacheLastDir;

  if ExecuteFolderDialog(jvBrowse) then
    if (jvBrowse.Directory <> '') and (LstVideoPaths.Items.IndexOf(jvBrowse.Directory) = -1) then
    begin
      LstVideoPaths.Items.Add(jvBrowse.Directory);
      _CacheLastDir := jvBrowse.Directory;
    end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.BtnDelVideoDirClick(Sender: TObject);
begin
  if LstVideoPaths.ItemIndex <> -1 then
    LstVideoPaths.Items.Delete(LstVideoPaths.ItemIndex);
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.BtnDelMediaClick(Sender: TObject);
begin
  LstPaths.Items.Delete(LstPaths.itemindex);
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.VTSystemsFocusChanging(Sender: TBaseVirtualTree;
  OldNode, NewNode: PVirtualNode; OldColumn, NewColumn: TColumnIndex;
  var Allowed: Boolean);
begin
  if (NewNode <> nil) and (OldNode <> NewNode) then
  begin
    Allowed := True;
    
    Self._SelectedSystem := NewNode.Index;
    pgConfig.ActivePageIndex := 0;
    LoadSystemConfig();

    SetEnabledTabs();
    VTTabs.SortTree(0, sdAscending, True);
  end
  else
    Allowed := False;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.VTSystemsGetText(Sender: TBaseVirtualTree;
  Node: PVirtualNode; Column: TColumnIndex; TextType: TVSTTextType;
  var CellText: string);
begin
  if Node <> nil then
    CellText := MS.Systems[Node.Index].Caption;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.VTSystemsGetImageIndex(Sender: TBaseVirtualTree;
  Node: PVirtualNode; Kind: TVTImageKind; Column: TColumnIndex;
  var Ghosted: Boolean; var ImageIndex: Integer);
begin
  if Node <> nil then
    ImageIndex := 0;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.VTTabsInitNode(Sender: TBaseVirtualTree;
  ParentNode, Node: PVirtualNode; var InitialStates: TVirtualNodeInitStates);
var
  Data : PTabRec;
begin
  Sender.CheckType[Node] := ctCheckBox;
  Data := Sender.GetNodeData(Node);
  Data.Name := MS.Tabs[Node.Index].Name;
  Data.DefaultType := MS.Tabs[Node.Index].DefaultType;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.VTTabsGetText(Sender: TBaseVirtualTree;
  Node: PVirtualNode; Column: TColumnIndex; TextType: TVSTTextType;
  var CellText: string);
var
  Data : PTabRec;
begin
  if Node <> nil then
  begin
    Data := Sender.GetNodeData(Node);
    CellText := Data.Name;
  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.VTTabsFocusChanging(Sender: TBaseVirtualTree;
  OldNode, NewNode: PVirtualNode; OldColumn, NewColumn: TColumnIndex;
  var Allowed: Boolean);
var
  Data : PTabRec;
begin
  if (NewNode <> nil) then
  begin
    Allowed := True;
    Data := Sender.GetNodeData(NewNode);
    LoadTabConfig(Data);

    SetEnabledTabs();
    VTTabs.SortTree(0, sdAscending, True);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.btnDeleteDefaultTabClick(Sender: TObject);
var
  i : Integer;
  data : PTabRec;
begin
  if VTTabs.FocusedNode <> nil then
  begin
    VTTabs.BeginUpdate;
    try
      Data := VTTabs.GetNodeData(VTTabs.FocusedNode);

      for i := 0 to MS.TabCount-1 do
        if JCLStrings.StrCompare(MS.Tabs[i].Name, Data^.Name) = 0 then
        begin
          MS.DeleteDefaultTab(i);
          VTTabs.DeleteNode(VTTabs.FocusedNode);
          Break;
        end;

    finally
      VTTabs.EndUpdate;
    end;
  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.BtnAddCompressClick(Sender: TObject);
var
  OpenDlg : TOpenDialog;
begin
  //Set the initial directory.
  OpenDlg := TopenDialog.Create(Self);
  try

    OpenDlg.Filter := 'Zip Files (*.zip)|*.zip|Dat Files (*.dat)|*.dat';
    if (_CacheLastDir <> '') and (DirectoryExists(_CacheLastDir)) then
      OpenDlg.InitialDir := _CacheLastDir;

    if ExecuteDialog(OpenDlg) and (OpenDlg.FileName <> '') then
    begin
      LstPaths.Items.Add(OpenDlg.FileName);
      _CacheLastDir := ExtractfilePath(OpenDlg.FileName);
    end;
  finally
    FreeAndNil(OpenDlg);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.btnAddDefaultTabClick(Sender: TObject);
var
  Add : TFrmAddDefaultTab;
begin
  Add  := TFrmAddDefaultTab.Create(self);
  try
    if Add.ShowModal = MrOK then
    begin
      MS.AddDefaultTab(Add.TxtCaption.Text, TJTabType(Add.CmbType.ItemIndex));
      VTTabs.AddChild(nil);
    end;
  finally
    FreeAndNil(Add);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.BtnFontChangeClick(Sender: TObject);
var
  FontDlg : TFontDialog;
begin
  FontDlg := TFontDialog.Create(Self);
  try

    SyncSelectedTab();
    if (_SelectedSystem > -1) and (_SelectedTab > -1) then
      FontDlg.Font.Assign(MS.Systems[_SelectedSystem].Tabs[_SelectedTab].TextOpt);

    if ExecuteDialog(FontDlg) then
    begin
      MS.Systems[_SelectedSystem].Tabs[_SelectedTab].TextOpt.Assign(FontDlg.Font);
      UpdateTextFont(FontDlg.Font);
    end;

  finally
    FreeAndNil(FontDlg);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.TabTabConfigExit(Sender: TObject);
begin
  Self.SaveTabConfig();
  SetEnabledTabs();
  RefreshSystemStatus(_SelectedSystem);
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.VTTabsChecked(Sender: TBaseVirtualTree;
  Node: PVirtualNode);
var
  Index, i, LastEnabled : Integer;
  Tab : PTabRec;
  Sys : TJMediaSystem;
begin
  Tab := Sender.GetNodeData(Node);
  Sys := MS.Systems[_SelectedSystem];

  Index := MS.Systems[_SelectedSystem].IndexOf(Tab^.Name);

  if Index = -1 then
  begin
    Index := MS.Systems[_SelectedSystem].AddNewTab;
    MS.Systems[_SelectedSystem].Tabs[Index].Caption := Tab^.Name;
    MS.Systems[_SelectedSystem].Tabs[Index].TabType := Tab^.DefaultType;
  end;

  //by now index will point to either a previous tab, or a newly created one.
  if Sender.CheckState[Node] in [csCheckedNormal, csCheckedPressed] then
  begin
    //a tab that gets enabled goes behind the enabled tabs. It may have been
    //set up earlier (e.g. Game History in the default config) and would
    //otherwise jump to its old place, often the first.
    if not Sys.Tabs[Index].Enabled then
    begin
      LastEnabled := -1;
      for i := 0 to Sys.TabCount-1 do
        if (i <> Index) and Sys.Tabs[i].Enabled then
          LastEnabled := i;
      if Index < LastEnabled then
      begin
        Sys.MoveTab(Index, LastEnabled);
        Index := LastEnabled;
      end;
    end;
    Sys.Tabs[Index].Enabled := True;
  end
  else
    MS.Systems[_SelectedSystem].Tabs[Index].Enabled := False;

  Sender.SortTree(0, sdAscending, True);

  RefreshSystemStatus(_SelectedSystem);

end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.TabSystemConfigExit(Sender: TObject);
begin
  Self.SaveSystemConfig();
  RefreshSystemStatus(_SelectedSystem);
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.BtnOKClick(Sender: TObject);
var
  ini : TMemIniFile;
begin
  //change general media settings.
  MS.AutoMove := ChkAutoMoveThroughTabs.Checked;
  MS.TimePerTab := TxtTimePerTab.Value;
  MS.AddEmuTab := ChkEmuTab.Checked;
  MS.DefaultFolderImg := TJMediaFolderImg(GrpFolderImg.ItemIndex);

  Ini := TMemIniFile.Create(MainFrm.Settings.Paths.SettingsFile);
  try
    Ini.WriteString('MOCache', 'LastDir', _CacheLastDir);
    Ini.UpdateFile();
  finally
    FreeAndNil(Ini);
  end;

  SavePopulateSettings();

end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.VTTabsDragOver(Sender: TBaseVirtualTree;
  Source: TObject; Shift: TShiftState; State: TDragState; Pt: TPoint;
  Mode: TDropMode; var Effect: Integer; var Accept: Boolean);
begin
  if (Source = VTTabs) then
    if (Sender.CheckState[Sender.FocusedNode] <> csCheckedNormal) then
      Accept :=False
    else  Accept := True;             
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.VTTabsDragDrop(Sender: TBaseVirtualTree;
  Source: TObject; DataObject: IDataObject; Formats: TFormatArray;
  Shift: TShiftState; Pt: TPoint; var Effect: Integer; Mode: TDropMode);
var
  AttachMode : TVTNodeAttachMode;
  Index, DropIndex, NewIndex : Integer;
  tab, droptab : PTabRec;
begin
  if DataObject = nil then
  begin
    // VCL drag'n drop. 
    if Source = VTTabs then
    begin

      tab := Sender.GetNodeData(Sender.FocusedNode);
      Index := MS.Systems[_Selectedsystem].IndexOf(Tab^.Name);

      if (Sender.DropTargetNode = nil) or (Index = -1) then
        exit;

      //get the droptarget tab.
      DropTab := Sender.GetNodeData(Sender.DropTargetNode);
      DropIndex := MS.Systems[_SelectedSystem].IndexOf(DropTab^.Name);

      if (DropIndex = -1) or
         (MS.Systems[_SelectedSystem].Tabs[DropIndex].Enabled = False) then
        exit;

      NewIndex := -1;

      case Mode of
      dmAbove:
      begin
        AttachMode := amInsertBefore;
        NewIndex := DropIndex;
      end;
      dmOnNode, dmBelow:
      begin
        AttachMode := amInsertAfter;
        NewIndex := DropIndex+1;
      end;
      else
        if Assigned(Source) and (Source is TBaseVirtualTree) and (Sender <> Source) then
        begin
          AttachMode := amInsertBefore;
          NewIndex := DropIndex;
        end
        else
          AttachMode := amNowhere;
      end;

      // Since we know this is a Virtual Treeview we can ignore the drop event entirely and use VT mechanisms.
      Effect := DROPEFFECT_MOVE;

      //since by this point we have ruled out moving beyond the bounds of active tabs
      // the just go ahead and do the move.
      if (NewIndex > -1) and (NewIndex < MS.Systems[_SelectedSystem].TabCount) then
      begin
        MS.Systems[_SelectedSystem].MoveTab(Index, NewIndex);
        VTTabs.MoveTo(Sender.FocusedNode, Sender.DropTargetNode, AttachMode, False);
      end;
    end;
  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.VTTabsCompareNodes(Sender: TBaseVirtualTree;
  Node1, Node2: PVirtualNode; Column: TColumnIndex; var Result: Integer);
var
  tab1, tab2 : PTabRec;
  pos1, pos2 : Integer;
  On1, On2 : Boolean;

  //position in the tab list (DefaultTabs.dat)
  function DefIndex(const aName : String) : Integer;
  var
    n : Integer;
  begin
    Result := MaxInt;
    for n := 0 to MS.TabCount-1 do
      if MS.Tabs[n].Name = aName then
      begin
        Result := n;
        Exit;
      end;
  end;

begin
  // 0 = equal, <0 = node1 before node2, >0 = node1 after node2
  // enabled tabs first, in the order of the system; then all others in the
  // order of the tab list. (Before, disabled tabs that were set up for the
  // system came before the others, e.g. Game History at the top.)
  Result := 0;
  if (Node1 = nil) or (Node2 = nil) then
    Exit;

  tab1 := Sender.GetNodeData(Node1);
  tab2 := Sender.GetNodeData(Node2);
  pos1 := MS.Systems[_SelectedSystem].IndexOf(tab1^.Name);
  pos2 := MS.Systems[_SelectedSystem].IndexOf(tab2^.Name);
  On1 := (pos1 <> -1) and MS.Systems[_SelectedSystem].Tabs[pos1].Enabled;
  On2 := (pos2 <> -1) and MS.Systems[_SelectedSystem].Tabs[pos2].Enabled;

  if On1 and On2 then
    Result := pos1 - pos2
  else if On1 then
    Result := -1
  else if On2 then
    Result := 1
  else if DefIndex(tab1^.Name) < DefIndex(tab2^.Name) then
    Result := -1
  else if DefIndex(tab1^.Name) > DefIndex(tab2^.Name) then
    Result := 1;
end;

{-----------------------------------------------------------------------------}

{=============================================================================}
{ Editor additions                                                            }
{   - paths that don't exist are shown in red (path lists, system image,      }
{     systems list)                                                           }
{   - path lists: double-click/F2 edit, Ctrl+Up/Down move, Del remove         }
{   - 'Path Overview' page: all paths of all systems, filter, find/replace,   }
{     remove missing paths, export to CSV, double-click jumps to the entry    }
{   - 'Copy to...': copy the selected tab or all tabs to other systems        }
{=============================================================================}

// True if a configured path doesn't exist, neither as a folder nor as a file
// (system images, archives and dat files are files, media paths folders).
function PathMissing(const aPath : String) : Boolean;
var
  P : String;
begin
  P := Trim(aPath);
  if P = '' then
    Result := False
  else
    Result := not (DirectoryExists(P) or FileExists(P));
end;

// replaces '\FromSys\' with '\ToSys\' in a path (also at the end of the path).
function SwapSystemInPath(const aPath, FromSys, ToSys : String) : String;
var
  S : String;
begin
  if (FromSys = '') or (aPath = '') then
  begin
    Result := aPath;
    Exit;
  end;
  S := aPath + '\';
  S := StringReplace(S, '\' + FromSys + '\', '\' + ToSys + '\', [rfReplaceAll, rfIgnoreCase]);
  Result := Copy(S, 1, Length(S) - 1);
end;

const
  KindNames : array[0..3] of String = ('Media', 'Video', 'System image', 'Empty tab');

{-----------------------------------------------------------------------------}

// approximate width of a caption in the form font (no canvas needed while the
// form is created).
function TFrmMediaPanelOptions.TextW(const S : String) : Integer;
begin
  Result := Round(Length(S) * Abs(Font.Height) * 0.5) + 8;
end;

function TFrmMediaPanelOptions.MakeRow(aParent : TWinControl) : TPanel;
begin
  Inc(_Seq);
  Result := TPanel.Create(Self);
  Result.Parent := aParent;
  Result.BevelOuter := bvNone;
  Result.Top := 2000 + _Seq * 50;   //keeps the rows in creation order
  Result.Height := 38;
  Result.Align := alTop;
end;

function TFrmMediaPanelOptions.MakeLabel(aParent : TWinControl; const aCaption : String) : TLabel;
begin
  Inc(_Seq);
  Result := TLabel.Create(Self);
  Result.Parent := aParent;
  Result.Caption := aCaption;
  Result.Layout := tlCenter;
  Result.Left := 2000 + _Seq * 50;  //keeps the controls in creation order
  Result.AlignWithMargins := True;
  Result.Margins.Left := 8;
  Result.Align := alLeft;
end;

function TFrmMediaPanelOptions.MakeEdit(aParent : TWinControl; aWidth : Integer) : TEdit;
begin
  Inc(_Seq);
  Result := TEdit.Create(Self);
  Result.Parent := aParent;
  Result.Left := 2000 + _Seq * 50;
  Result.Width := aWidth;
  Result.AlignWithMargins := True;
  Result.Margins.Top := 6;
  Result.Margins.Bottom := 6;
  Result.Align := alLeft;
end;

function TFrmMediaPanelOptions.MakeCheck(aParent : TWinControl; const aCaption : String; aClick : TNotifyEvent) : TCheckBox;
begin
  Inc(_Seq);
  Result := TCheckBox.Create(Self);
  Result.Parent := aParent;
  Result.Caption := aCaption;
  Result.Left := 2000 + _Seq * 50;
  Result.Width := TextW(aCaption) + 24;
  Result.AlignWithMargins := True;
  Result.Margins.Left := 12;
  Result.Align := alLeft;
  Result.OnClick := aClick;
end;

function TFrmMediaPanelOptions.MakeButton(aParent : TWinControl; const aCaption : String; aClick : TNotifyEvent) : TButton;
begin
  Inc(_Seq);
  Result := TButton.Create(Self);
  Result.Parent := aParent;
  Result.Caption := aCaption;
  Result.Left := 2000 + _Seq * 50;
  Result.Width := TextW(aCaption) + 22;
  Result.AlignWithMargins := True;
  Result.Margins.Left := 6;
  Result.Align := alLeft;
  Result.OnClick := aClick;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMediaPanelOptions.BuildEditorControls();
var
  Row : TPanel;
  Lbl : TLabel;
  CW, CH : Integer;

  procedure AddColumn(const aCaption : String; aWidth : Integer);
  begin
    with LvPaths.Columns.Add do
    begin
      Caption := aCaption;
      Width := aWidth;
    end;
  end;

begin
  _Seq := 0;

  //path lists: red for missing paths, keyboard editing
  LstPaths.Style := lbOwnerDrawFixed;
  LstPaths.OnDrawItem := PathListDrawItem;
  LstPaths.OnKeyDown := PathListKeyDown;
  LstPaths.OnDblClick := PathListDblClick;
  LstPaths.TabStop := True;
  LstPaths.Hint := 'Red = folder or file does not exist'#13#10 +
                   'Double-click or F2: edit,  Ctrl+Up/Down: move,  Del: remove';
  LstPaths.ShowHint := True;

  LstVideoPaths.Style := lbOwnerDrawFixed;
  LstVideoPaths.OnDrawItem := PathListDrawItem;
  LstVideoPaths.OnKeyDown := PathListKeyDown;
  LstVideoPaths.OnDblClick := PathListDblClick;
  LstVideoPaths.Hint := LstPaths.Hint;
  LstVideoPaths.ShowHint := True;

  TxtSysImage.OnChange := TxtSysImageChange;

  VTSystems.OnPaintText := VTSystemsPaintText;
  VTSystems.Hint := 'Red = the system image or a path of an enabled tab does not exist' + #13#10 +
                    'Blue = an enabled image/thumbnail tab has no paths';
  VTSystems.ShowHint := True;

  //'Icons' page of the tab options: icons in the top right corner of image
  //tabs when the game has a manual / a video
  TabIconConfig := TTabSheet.Create(Self);
  TabIconConfig.PageControl := pgTabOptions;
  TabIconConfig.Caption := 'Icons';

  Row := MakeRow(TabIconConfig);
  ChkIconManual := MakeCheck(Row, 'Show an icon when the game has a manual (a click opens it)', nil);
  Row := MakeRow(TabIconConfig);
  ChkIconVideo := MakeCheck(Row, 'Show an icon when the game has a video (a click plays it)', nil);
  Row := MakeRow(TabIconConfig);
  MakeLabel(Row, 'Show the icons after');
  Inc(_Seq);
  TxtIconDelay := TSpinEdit.Create(Self);
  TxtIconDelay.Parent := Row;
  TxtIconDelay.Left := 2000 + _Seq * 50;
  TxtIconDelay.Width := 80;
  TxtIconDelay.MinValue := 0;
  TxtIconDelay.MaxValue := 10000;
  TxtIconDelay.Increment := 100;
  TxtIconDelay.AlignWithMargins := True;
  TxtIconDelay.Margins.Left := 8;
  TxtIconDelay.Margins.Top := 6;
  TxtIconDelay.Margins.Bottom := 6;
  TxtIconDelay.Align := alLeft;
  TxtIconDelay.Value := 1000;
  TxtIconDelay.Hint := 'Wait this long after a game is selected, so scrolling through' + #13#10 +
                       'the list isn''t slowed down by looking for the files';
  TxtIconDelay.ShowHint := True;
  MakeLabel(Row, 'ms');
  Row := MakeRow(TabIconConfig);
  Row.Height := 52;
  Lbl := MakeLabel(Row, 'Manuals are looked for in the ''' + ManualsFolder + ''' folders of all tabs of the system' + #13#10 +
                        '(e.g. ...\' + ManualsFolder + '\sf2.pdf), videos in the folders on the ''Video'' page.');
  Lbl.WordWrap := True;

  //'Populate' next to the tab buttons
  BtnPopulate := TButton.Create(Self);
  BtnPopulate.Parent := TabPaths;
  BtnPopulate.Caption := 'Populate';
  BtnPopulate.SetBounds(btnDeleteDefaultTab.Left + btnDeleteDefaultTab.Width + 6,
                        btnDeleteDefaultTab.Top,
                        TextW(BtnPopulate.Caption) + 16,
                        btnDeleteDefaultTab.Height);
  BtnPopulate.Hint := 'Fill the other enabled tabs of this system with the paths of the selected tab' + #13#10 +
                      '(e.g. ...\snaps -> ...\titles), see the page ''Populate settings''';
  BtnPopulate.ShowHint := True;
  BtnPopulate.OnClick := BtnPopulateClick;

  //'Copy to...' next to 'Populate'
  BtnCopyTabs := TButton.Create(Self);
  BtnCopyTabs.Parent := TabPaths;
  BtnCopyTabs.Caption := 'Copy to...';
  BtnCopyTabs.SetBounds(BtnPopulate.Left + BtnPopulate.Width + 6,
                        BtnPopulate.Top,
                        TextW(BtnCopyTabs.Caption) + 16,
                        btnDeleteDefaultTab.Height);
  BtnCopyTabs.Hint := 'Copy the selected tab (or all tabs) of this system to other systems';
  BtnCopyTabs.ShowHint := True;
  BtnCopyTabs.OnClick := BtnCopyTabsClick;

  //'Copy from...' next to 'Copy to...'
  BtnCopyFrom := TButton.Create(Self);
  BtnCopyFrom.Parent := TabPaths;
  BtnCopyFrom.Caption := 'Copy from...';
  BtnCopyFrom.SetBounds(BtnCopyTabs.Left + BtnCopyTabs.Width + 6,
                        BtnCopyTabs.Top,
                        TextW(BtnCopyFrom.Caption) + 16,
                        BtnCopyTabs.Height);
  BtnCopyFrom.Hint := 'Copy the selected tab (or all tabs) of another system to this system';
  BtnCopyFrom.ShowHint := True;
  BtnCopyFrom.OnClick := BtnCopyFromClick;

  //'Path Overview' page
  TabOverview := TTabSheet.Create(Self);
  TabOverview.PageControl := pgMediaOptions;
  TabOverview.Caption := 'Path Overview';

  Row := MakeRow(TabOverview);
  MakeLabel(Row, 'Filter:');
  EdtOvFilter := MakeEdit(Row, 200);
  EdtOvFilter.OnChange := OvRefreshClick;
  ChkOvMissing := MakeCheck(Row, 'Only missing paths', OvRefreshClick);
  ChkOvEnabled := MakeCheck(Row, 'Only enabled tabs', OvRefreshClick);
  ChkOvEmpty := MakeCheck(Row, 'Only empty tabs', OvRefreshClick);
  ChkOvEmpty.Hint := 'Enabled image/thumbnail tabs without media paths';
  ChkOvEmpty.ShowHint := True;
  MakeButton(Row, 'Refresh', OvRefreshClick);

  Row := MakeRow(TabOverview);
  MakeLabel(Row, 'Find:');
  EdtOvFind := MakeEdit(Row, 200);
  MakeLabel(Row, 'Replace with:');
  EdtOvReplace := MakeEdit(Row, 200);
  ChkOvIgnoreCase := MakeCheck(Row, 'Ignore case', nil);
  ChkOvIgnoreCase.Checked := True;

  Row := MakeRow(TabOverview);
  MakeButton(Row, 'Preview', OvPreviewClick);
  MakeButton(Row, 'Replace', OvReplaceClick);
  MakeButton(Row, 'Remove missing paths in list', OvRemoveMissingClick);
  MakeButton(Row, 'Disable empty tabs in list', OvDisableEmptyClick);
  MakeButton(Row, 'Export CSV...', OvExportClick);

  Row := MakeRow(TabOverview);
  Row.Height := 26;
  LblOvCount := MakeLabel(Row, '');
  LblOvCount.Font.Style := [fsBold];
  Lbl := MakeLabel(Row, '   Red = does not exist, blue = empty tab.  Double-click opens the entry in Path Configuration.');
  Lbl.Font.Color := clGrayText;

  LvPaths := TListView.Create(Self);
  LvPaths.Parent := TabOverview;
  LvPaths.Align := alClient;
  LvPaths.AlignWithMargins := True;
  LvPaths.ViewStyle := vsReport;
  LvPaths.ReadOnly := True;
  LvPaths.RowSelect := True;
  LvPaths.HideSelection := False;
  LvPaths.GridLines := True;
  LvPaths.OnDblClick := LvPathsDblClick;
  LvPaths.OnCustomDrawItem := LvPathsCustomDrawItem;
  AddColumn('System', 190);
  AddColumn('Tab', 120);
  AddColumn('Type', 90);
  AddColumn('Path', 330);
  AddColumn('New path', 250);
  AddColumn('Status', 70);

  //'Populate settings' page (global, saved with OK)
  TabPopulate := TTabSheet.Create(Self);
  TabPopulate.PageControl := pgMediaOptions;
  TabPopulate.Caption := 'Populate settings';

  Row := MakeRow(TabPopulate);
  MakeLabel(Row, 'Folder of each tab, one per line as  Tab name=folder  (e.g. ScreenShots=snaps):');

  Row := MakeRow(TabPopulate);
  with MakeButton(Row, 'Get global folders', BtnGetFoldersClick) do
  begin
    Hint := 'Takes the folder names from Utilities -> Media Folders: sets the folders of' + #13#10 +
            'the tabs, adds missing ones and shows the ones that are not among them.';
    ShowHint := True;
  end;
  MakeLabel(Row, 'Lines without a tab (=folder) are not used: enter the tab before the =.');

  MemPopMap := TMemo.Create(Self);
  MemPopMap.Parent := TabPopulate;
  MemPopMap.AlignWithMargins := True;
  MemPopMap.Top := Row.Top + Row.Height + 1;
  MemPopMap.Height := 170;
  MemPopMap.Align := alTop;
  MemPopMap.ScrollBars := ssVertical;
  MemPopMap.WordWrap := False;

  Row := MakeRow(TabPopulate);
  MakeLabel(Row, 'Tab that gets all folders below:');
  EdtPopAllTab := MakeEdit(Row, 200);

  Row := MakeRow(TabPopulate);
  MakeLabel(Row, 'Folders for this tab, one per line (in this order):');

  Row := MakeRow(TabPopulate);
  Row.Height := 46;
  Row.Align := alBottom;
  Lbl := MakeLabel(Row, 'Populate takes the paths of the selected tab that end with its folder and adds the matching' + #13#10 +
                        'existing folders to the other tabs. Disabled tabs with images in their folders are enabled.');
  Lbl.Font.Color := clGrayText;

  MemPopAll := TMemo.Create(Self);
  MemPopAll.Parent := TabPopulate;
  MemPopAll.AlignWithMargins := True;
  MemPopAll.Align := alClient;
  MemPopAll.ScrollBars := ssVertical;
  MemPopAll.WordWrap := False;

  pgMediaOptions.OnChanging := PgMediaOptionsChanging;
  pgMediaOptions.OnChange := PgMediaOptionsChange;

  //the window can be made bigger (the overview list and the two trees grow)
  CW := ClientWidth;
  CH := ClientHeight;
  BorderStyle := bsSizeable;
  BorderIcons := [biSystemMenu, biMaximize];
  ClientWidth := CW;     //the sizeable border is thicker: keep the inner size
  ClientHeight := CH;
  Constraints.MinWidth := Width;
  Constraints.MinHeight := Height;
  pgMediaOptions.Align := alNone;
  pgMediaOptions.Anchors := [akLeft, akTop, akRight, akBottom];
  BtnOK.Anchors := [akRight, akBottom];
  BtnCancel.Anchors := [akRight, akBottom];
  VTSystems.Anchors := [akLeft, akTop, akBottom];
  VTTabs.Anchors := [akLeft, akTop, akBottom];
end;

{-----------------------------------------------------------------------------}

// writes the values of the Path Configuration controls into the config objects.
procedure TFrmMediaPanelOptions.FlushCurrent();
begin
  if (MS = nil) or (MS.SystemCount = 0) or
     (_SelectedSystem < 0) or (_SelectedSystem >= MS.SystemCount) then
    Exit;

  if pgConfig.ActivePage = TabTabConfig then
  begin
    SyncSelectedTab();
    if (_SelectedTab >= 0) and (_SelectedTab < MS.Systems[_SelectedSystem].TabCount) then
      SaveTabConfig();
  end
  else if pgConfig.ActivePage = TabSystemConfig then
    SaveSystemConfig();
end;

// loads the Path Configuration controls again from the config objects
// (after they were changed on the overview page).
procedure TFrmMediaPanelOptions.ReloadCurrentView();
begin
  if (MS = nil) or (MS.SystemCount = 0) or
     (_SelectedSystem < 0) or (_SelectedSystem >= MS.SystemCount) then
    Exit;

  if (pgConfig.ActivePage = TabTabConfig) and (VTTabs.FocusedNode <> nil) then
    LoadTabConfig(VTTabs.GetNodeData(VTTabs.FocusedNode))
  else
    LoadSystemConfig();
  SetEnabledTabs();
end;

{-----------------------------------------------------------------------------}

// marks the systems with a missing system image or a missing path in an
// enabled tab (red) and the systems with an enabled image/thumbnail tab
// without any paths (blue). OnlySystem >= 0: check just that system.
procedure TFrmMediaPanelOptions.RefreshSystemStatus(OnlySystem : Integer = -1);
var
  s, t, l : Integer;
  Sys : TJMediaSystem;
  aTab : TJMediaTab;
  Missing, Empty : Boolean;
begin
  if MS = nil then
    Exit;

  if (Length(_SysMissing) <> MS.SystemCount) or (Length(_SysEmpty) <> MS.SystemCount) then
  begin
    SetLength(_SysMissing, MS.SystemCount);
    SetLength(_SysEmpty, MS.SystemCount);
    OnlySystem := -1;
  end;

  for s := 0 to MS.SystemCount-1 do
  begin
    if (OnlySystem >= 0) and (s <> OnlySystem) then
      Continue;
    Sys := MS.Systems[s];
    Missing := (Trim(Sys.SystemImage) <> '') and not FileExists(Sys.SystemImage);

    t := 0;
    while (not Missing) and (t < Sys.TabCount) do
    begin
      aTab := Sys.Tabs[t];
      if aTab.Enabled then
      begin
        for l := 0 to aTab.Paths.Count-1 do
          if PathMissing(aTab.Paths[l]) then
          begin
            Missing := True;
            Break;
          end;
        if not Missing then
          for l := 0 to aTab.VideoPaths.Count-1 do
            if PathMissing(aTab.VideoPaths[l]) then
            begin
              Missing := True;
              Break;
            end;
      end;
      Inc(t);
    end;

    _SysMissing[s] := Missing;

    Empty := False;
    for t := 0 to Sys.TabCount-1 do
    begin
      aTab := Sys.Tabs[t];
      if aTab.Enabled and (aTab.TabType in [jtabImages, jtabThumbnail]) and
         (aTab.Paths.Count = 0) then
      begin
        Empty := True;
        Break;
      end;
    end;
    _SysEmpty[s] := Empty;
  end;

  VTSystems.Invalidate;
end;

procedure TFrmMediaPanelOptions.UpdateSysImageColor();
begin
  //the style would paint over the red of a missing file
  if StyleActive then
    TxtSysImage.StyleElements := TxtSysImage.StyleElements - [seFont];
  if (Trim(TxtSysImage.FileName) <> '') and not FileExists(TxtSysImage.FileName) then
    TxtSysImage.Font.Color := clRed
  else
    TxtSysImage.Font.Color := StyleColour(clWindowText);
end;

procedure TFrmMediaPanelOptions.TxtSysImageChange(Sender: TObject);
begin
  UpdateSysImageColor();
end;

procedure TFrmMediaPanelOptions.VTSystemsPaintText(Sender: TBaseVirtualTree;
  const TargetCanvas: TCanvas; Node: PVirtualNode; Column: TColumnIndex;
  TextType: TVSTTextType);
begin
  if Node = nil then
    Exit;
  //red (missing paths) wins over blue (empty tabs)
  if (Integer(Node.Index) < Length(_SysMissing)) and _SysMissing[Node.Index] then
    TargetCanvas.Font.Color := clRed
  else if (Integer(Node.Index) < Length(_SysEmpty)) and _SysEmpty[Node.Index] then
    TargetCanvas.Font.Color := StyleColour(clBlue);
end;

{-----------------------------------------------------------------------------}
{ path lists }

// the owner drawn path lists don't adjust their line height to the font:
// without this the text is cut off at the bottom and the focus rectangle
// runs through the letters.
procedure TFrmMediaPanelOptions.FitPathListHeight(LB : TListBox);
begin
  LB.Canvas.Font.Assign(LB.Font);
  LB.ItemHeight := LB.Canvas.TextHeight('Wg') + 4;
end;

procedure TFrmMediaPanelOptions.PathListDrawItem(Control: TWinControl;
  Index: Integer; Rect: TRect; State: TOwnerDrawState);
var
  LB : TListBox;
  S : String;
begin
  LB := Control as TListBox;
  S := LB.Items[Index];
  //set all colours ourselves and draw the text opaque, so a selected line is
  //not drawn twice over itself (that made the text look blurred/bold)
  LB.Canvas.Brush.Style := bsSolid;
  if odSelected in State then
  begin
    LB.Canvas.Brush.Color := StyleColour(clHighlight);
    LB.Canvas.Font.Color := StyleColour(clHighlightText);
  end
  else
  begin
    LB.Canvas.Brush.Color := StyleColour(LB.Color);
    if PathMissing(S) then
      LB.Canvas.Font.Color := clRed
    else
      LB.Canvas.Font.Color := StyleColour(LB.Font.Color);
  end;
  LB.Canvas.FillRect(Rect);
  SetBkMode(LB.Canvas.Handle, OPAQUE);
  LB.Canvas.TextRect(Rect, Rect.Left + 2,
    Rect.Top + (Rect.Bottom - Rect.Top - LB.Canvas.TextHeight(S)) div 2, S);
end;

procedure TFrmMediaPanelOptions.EditPathItem(LB : TListBox);
var
  S : String;
begin
  if LB.ItemIndex < 0 then
    Exit;
  S := LB.Items[LB.ItemIndex];
  if InputQuery('Edit path', 'Folder or file:', S) and (Trim(S) <> '') then
    LB.Items[LB.ItemIndex] := Trim(S);
end;

procedure TFrmMediaPanelOptions.PathListDblClick(Sender: TObject);
begin
  EditPathItem(Sender as TListBox);
end;

procedure TFrmMediaPanelOptions.PathListKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
var
  LB : TListBox;
  i : Integer;
begin
  LB := Sender as TListBox;
  i := LB.ItemIndex;
  if i < 0 then
    Exit;

  if (ssCtrl in Shift) and (Key = VK_UP) then
  begin
    if i > 0 then
    begin
      LB.Items.Exchange(i, i-1);
      LB.ItemIndex := i-1;
    end;
    Key := 0;
  end
  else if (ssCtrl in Shift) and (Key = VK_DOWN) then
  begin
    if i < LB.Items.Count-1 then
    begin
      LB.Items.Exchange(i, i+1);
      LB.ItemIndex := i+1;
    end;
    Key := 0;
  end
  else if Key = VK_DELETE then
  begin
    LB.Items.Delete(i);
    if i < LB.Items.Count then
      LB.ItemIndex := i
    else
      LB.ItemIndex := LB.Items.Count-1;
    Key := 0;
  end
  else if Key = VK_F2 then
  begin
    EditPathItem(LB);
    Key := 0;
  end;
end;

{-----------------------------------------------------------------------------}
{ page change }

procedure TFrmMediaPanelOptions.PgMediaOptionsChanging(Sender: TObject;
  var AllowChange: Boolean);
begin
  //only when leaving Path Configuration: its controls hold the current values.
  if pgMediaOptions.ActivePage = TabPaths then
    FlushCurrent();
  AllowChange := True;
end;

procedure TFrmMediaPanelOptions.PgMediaOptionsChange(Sender: TObject);
begin
  if pgMediaOptions.ActivePage = TabOverview then
    FillOverview(False)
  else if pgMediaOptions.ActivePage = TabPaths then
  begin
    ReloadCurrentView();
    RefreshSystemStatus();
  end;
end;

{-----------------------------------------------------------------------------}
{ Path Overview }

function TFrmMediaPanelOptions.ReplaceText(const S : String) : String;
begin
  if EdtOvFind.Text = '' then
    Result := S
  else if ChkOvIgnoreCase.Checked then
    Result := StringReplace(S, EdtOvFind.Text, EdtOvReplace.Text, [rfReplaceAll, rfIgnoreCase])
  else
    Result := StringReplace(S, EdtOvFind.Text, EdtOvReplace.Text, [rfReplaceAll]);
end;

procedure TFrmMediaPanelOptions.FillOverview(MatchesOnly : Boolean);
var
  s, t, l, MissingCount, EmptyCount : Integer;
  Sys : TJMediaSystem;
  aTab : TJMediaTab;
  Flt : String;

  //'Only missing paths' / 'Only empty tabs': with both, both are shown
  function Wanted(IsMissing, IsEmpty : Boolean) : Boolean;
  begin
    if not ChkOvMissing.Checked and not ChkOvEmpty.Checked then
      Result := True
    else
      Result := (ChkOvMissing.Checked and IsMissing) or (ChkOvEmpty.Checked and IsEmpty);
  end;

  //an enabled image/thumbnail tab without media paths
  procedure AddEmptyEntry(aSys, aTabIdx : Integer);
  var
    E : TMPPathEntry;
    TabName : String;
    Item : TListItem;
  begin
    if MatchesOnly or not Wanted(False, True) then
      Exit;
    TabName := MS.Systems[aSys].Tabs[aTabIdx].Caption;
    if (Flt <> '') and
       (Pos(Flt, UpperCase(MS.Systems[aSys].Caption + #9 + TabName)) = 0) then
      Exit;

    E.Sys := aSys;
    E.Tab := aTabIdx;
    E.Kind := 3;
    E.Line := -1;
    E.Path := '';
    E.NewPath := '';
    E.Missing := False;
    E.Empty := True;
    SetLength(_Entries, Length(_Entries) + 1);
    _Entries[High(_Entries)] := E;
    Inc(EmptyCount);

    Item := LvPaths.Items.Add;
    Item.Caption := MS.Systems[aSys].Caption;
    Item.SubItems.Add(TabName);
    Item.SubItems.Add(KindNames[3]);
    Item.SubItems.Add('(no paths)');
    Item.SubItems.Add('');
    Item.SubItems.Add('empty');
    Item.Data := Pointer(NativeInt(High(_Entries)));
  end;

  procedure AddEntry(aSys, aTabIdx, aKind, aLine : Integer; const aPath : String; TabOn : Boolean);
  var
    E : TMPPathEntry;
    TabName : String;
    Item : TListItem;
  begin
    if Trim(aPath) = '' then
      Exit;
    E.Missing := PathMissing(aPath);
    E.Empty := False;
    if not Wanted(E.Missing, False) then
      Exit;
    if ChkOvEnabled.Checked and not TabOn then
      Exit;

    if aTabIdx >= 0 then
      TabName := MS.Systems[aSys].Tabs[aTabIdx].Caption
    else
      TabName := '';

    if (Flt <> '') and
       (Pos(Flt, UpperCase(MS.Systems[aSys].Caption + #9 + TabName + #9 + aPath)) = 0) then
      Exit;

    E.NewPath := '';
    if EdtOvFind.Text <> '' then
    begin
      E.NewPath := ReplaceText(aPath);
      if E.NewPath = aPath then
      begin
        E.NewPath := '';
        if MatchesOnly then
          Exit;
      end;
    end;

    E.Sys := aSys;
    E.Tab := aTabIdx;
    E.Kind := aKind;
    E.Line := aLine;
    E.Path := aPath;
    SetLength(_Entries, Length(_Entries) + 1);
    _Entries[High(_Entries)] := E;
    if E.Missing then
      Inc(MissingCount);

    Item := LvPaths.Items.Add;
    Item.Caption := MS.Systems[aSys].Caption;
    Item.SubItems.Add(TabName);
    Item.SubItems.Add(KindNames[aKind]);
    Item.SubItems.Add(aPath);
    Item.SubItems.Add(E.NewPath);
    if E.Missing then
      Item.SubItems.Add('missing')
    else
      Item.SubItems.Add('OK');
    Item.Data := Pointer(NativeInt(High(_Entries)));
  end;

begin
  if (MS = nil) or (LvPaths = nil) then
    Exit;

  Flt := UpperCase(Trim(EdtOvFilter.Text));
  MissingCount := 0;
  EmptyCount := 0;
  SetLength(_Entries, 0);

  Screen.Cursor := crHourGlass;
  LvPaths.Items.BeginUpdate;
  try
    LvPaths.Items.Clear;
    for s := 0 to MS.SystemCount-1 do
    begin
      Sys := MS.Systems[s];
      AddEntry(s, -1, 2, 0, Sys.SystemImage, True);
      for t := 0 to Sys.TabCount-1 do
      begin
        aTab := Sys.Tabs[t];
        for l := 0 to aTab.Paths.Count-1 do
          AddEntry(s, t, 0, l, aTab.Paths[l], aTab.Enabled);
        for l := 0 to aTab.VideoPaths.Count-1 do
          AddEntry(s, t, 1, l, aTab.VideoPaths[l], aTab.Enabled);
        if aTab.Enabled and (aTab.TabType in [jtabImages, jtabThumbnail]) and
           (aTab.Paths.Count = 0) then
          AddEmptyEntry(s, t);
      end;
    end;
  finally
    LvPaths.Items.EndUpdate;
    Screen.Cursor := crDefault;
  end;

  LblOvCount.Caption := Format('%d entries, %d missing, %d empty tabs',
                               [Length(_Entries), MissingCount, EmptyCount]);
end;

procedure TFrmMediaPanelOptions.OvRefreshClick(Sender: TObject);
begin
  FillOverview(False);
end;

procedure TFrmMediaPanelOptions.OvPreviewClick(Sender: TObject);
begin
  if EdtOvFind.Text = '' then
  begin
    ShowMessage('Enter the text to find first.');
    Exit;
  end;
  FillOverview(True);
end;

procedure TFrmMediaPanelOptions.OvReplaceClick(Sender: TObject);
var
  i, Count : Integer;
  E : TMPPathEntry;
begin
  if EdtOvFind.Text = '' then
  begin
    ShowMessage('Enter the text to find first.');
    Exit;
  end;

  //the entries shown in the list (with the current filters) are changed.
  FillOverview(True);
  Count := 0;
  for i := 0 to High(_Entries) do
    if _Entries[i].NewPath <> '' then
      Inc(Count);

  if Count = 0 then
  begin
    ShowMessage('Nothing found.');
    Exit;
  end;

  if MessageDlg(Format('Replace "%s" with "%s" in the %d paths shown?',
       [EdtOvFind.Text, EdtOvReplace.Text, Count]), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;

  for i := 0 to High(_Entries) do
  begin
    E := _Entries[i];
    if E.NewPath = '' then
      Continue;
    case E.Kind of
      0: MS.Systems[E.Sys].Tabs[E.Tab].Paths[E.Line] := E.NewPath;
      1: MS.Systems[E.Sys].Tabs[E.Tab].VideoPaths[E.Line] := E.NewPath;
      2: MS.Systems[E.Sys].SystemImage := E.NewPath;
    end;
  end;

  RefreshSystemStatus();
  FillOverview(False);
  ShowMessage(Format('%d paths changed.  Press OK in this window to save.', [Count]));
end;

procedure TFrmMediaPanelOptions.OvRemoveMissingClick(Sender: TObject);
var
  i, Count : Integer;
  E : TMPPathEntry;
begin
  FillOverview(False);
  Count := 0;
  for i := 0 to High(_Entries) do
    if _Entries[i].Missing and (_Entries[i].Kind in [0, 1]) then
      Inc(Count);

  if Count = 0 then
  begin
    ShowMessage('There are no missing media or video paths in the list.');
    Exit;
  end;

  if MessageDlg(Format('Remove the %d missing media and video paths shown from their tabs?'#13#10 +
       '(System images are not changed.)', [Count]), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;

  //backwards, so the line numbers of the remaining entries stay valid.
  for i := High(_Entries) downto 0 do
  begin
    E := _Entries[i];
    if not E.Missing or not (E.Kind in [0, 1]) then
      Continue;
    case E.Kind of
      0: MS.Systems[E.Sys].Tabs[E.Tab].Paths.Delete(E.Line);
      1: MS.Systems[E.Sys].Tabs[E.Tab].VideoPaths.Delete(E.Line);
    end;
  end;

  RefreshSystemStatus();
  FillOverview(False);
  ShowMessage(Format('%d paths removed.  Press OK in this window to save.', [Count]));
end;

// disables the empty tabs shown in the list (enabled image/thumbnail tabs
// without media paths)
procedure TFrmMediaPanelOptions.OvDisableEmptyClick(Sender: TObject);
var
  i, Count : Integer;
begin
  FillOverview(False);
  Count := 0;
  for i := 0 to High(_Entries) do
    if _Entries[i].Empty then
      Inc(Count);

  if Count = 0 then
  begin
    ShowMessage('There are no empty tabs in the list.');
    Exit;
  end;

  if MessageDlg(Format('Disable the %d empty tabs shown?'#13#10 +
       '(Their settings stay, they are just not shown in the media panel.)', [Count]),
       mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;

  for i := 0 to High(_Entries) do
    if _Entries[i].Empty then
      MS.Systems[_Entries[i].Sys].Tabs[_Entries[i].Tab].Enabled := False;

  RefreshSystemStatus();
  FillOverview(False);
  ShowMessage(Format('%d tabs disabled.  Press OK in this window to save.', [Count]));
end;

procedure TFrmMediaPanelOptions.OvExportClick(Sender: TObject);
var
  Dlg : TSaveDialog;
  Lines : TStringList;
  i, j : Integer;
  S : String;
begin
  Dlg := TSaveDialog.Create(Self);
  Lines := TStringList.Create;
  try
    Dlg.Filter := 'CSV files (*.csv)|*.csv';
    Dlg.DefaultExt := 'csv';
    Dlg.FileName := 'MediaPanelPaths.csv';
    if not ExecuteDialog(Dlg) then
      Exit;

    Lines.Add('System;Tab;Type;Path;New path;Status');
    for i := 0 to LvPaths.Items.Count-1 do
    begin
      S := LvPaths.Items[i].Caption;
      for j := 0 to LvPaths.Items[i].SubItems.Count-1 do
        S := S + ';' + LvPaths.Items[i].SubItems[j];
      Lines.Add(S);
    end;
    Lines.SaveToFile(Dlg.FileName, TEncoding.UTF8);
  finally
    FreeAndNil(Lines);
    FreeAndNil(Dlg);
  end;
end;

procedure TFrmMediaPanelOptions.LvPathsCustomDrawItem(Sender: TCustomListView;
  Item: TListItem; State: TCustomDrawState; var DefaultDraw: Boolean);
var
  i : Integer;
begin
  i := Integer(NativeInt(Item.Data));
  if (i >= 0) and (i <= High(_Entries)) then
  begin
    if _Entries[i].Missing then
      Sender.Canvas.Font.Color := clRed
    else if _Entries[i].Empty then
      Sender.Canvas.Font.Color := StyleColour(clBlue);
  end;
  DefaultDraw := True;
end;

procedure TFrmMediaPanelOptions.LvPathsDblClick(Sender: TObject);
begin
  if LvPaths.Selected <> nil then
    GotoEntry(Integer(NativeInt(LvPaths.Selected.Data)));
end;

// shows the system and tab of an overview entry on the Path Configuration page.
procedure TFrmMediaPanelOptions.GotoEntry(Index : Integer);
var
  E : TMPPathEntry;
  Node : PVirtualNode;
  Data : PTabRec;
  TabName : String;
begin
  if (Index < 0) or (Index > High(_Entries)) then
    Exit;
  E := _Entries[Index];

  pgMediaOptions.ActivePage := TabPaths;   //doesn't fire OnChange
  ReloadCurrentView();

  //the system
  Node := VTSystems.GetFirst;
  while (Node <> nil) and (Integer(Node.Index) <> E.Sys) do
    Node := VTSystems.GetNext(Node);
  if Node = nil then
    Exit;
  if VTSystems.FocusedNode <> Node then
  begin
    VTSystems.ClearSelection;
    VTSystems.FocusedNode := Node;
    VTSystems.Selected[Node] := True;
  end;
  VTSystems.ScrollIntoView(Node, True);

  if E.Tab < 0 then
  begin
    //system image
    pgConfig.ActivePageIndex := 0;
    LoadSystemConfig();
    Exit;
  end;

  //the tab
  TabName := MS.Systems[E.Sys].Tabs[E.Tab].Caption;
  Node := VTTabs.GetFirst;
  while Node <> nil do
  begin
    Data := VTTabs.GetNodeData(Node);
    if JCLStrings.StrCompare(Data^.Name, TabName) = 0 then
      Break;
    Node := VTTabs.GetNextSibling(Node);
  end;
  if Node <> nil then
  begin
    VTTabs.FocusedNode := nil;
    VTTabs.FocusedNode := Node;
    VTTabs.ClearSelection;
    VTTabs.Selected[Node] := True;
    if E.Kind = 1 then
      pgTabOptions.ActivePage := TabVideoConfig;
  end;
end;

{-----------------------------------------------------------------------------}
{ Populate }

const
  PopSection = 'MediaPanelPopulate';
  PopDefaultAllTab = 'Image Panel';
  //the media folders for the tab that gets all folders (types, see fMediaFolders)
  PopAllTypes : array[0..5] of String =
    ('screenshots', 'titlescreens', 'physicalmedia', 'covers', 'backcovers', 'manuals');

function TFrmMediaPanelOptions.JoinedLines(Lines : TStrings) : String;
var
  i : Integer;
begin
  Result := '';
  for i := 0 to Lines.Count-1 do
    if Trim(Lines[i]) <> '' then
    begin
      if Result <> '' then
        Result := Result + '|';
      Result := Result + Trim(Lines[i]);
    end;
end;

// the line of a media folder: with its tab (see MediaTabOf: titlescreens, titles,
// ... -> Titles) or the tab of the same name.  Without a tab ('=fanart') if there
// is none or the tab has a folder already - the user enters it.
function TFrmMediaPanelOptions.PopulateLineFor(const aFolder : String) : String;
var
  i : Integer;
  aTab : String;
begin
  Result := '=' + aFolder;
  if MS = nil then
    Exit;
  for i := 0 to MS.TabCount-1 do
  begin
    aTab := Trim(MS.Tabs[i].Name);
    if (SameText(aTab, MediaTabOf(aFolder)) or SameText(aTab, aFolder)) and
       (PopulateFolderOf(aTab) = '') then
    begin
      Result := aTab + '=' + aFolder;
      Exit;
    end;
  end;
end;

procedure TFrmMediaPanelOptions.GetPopulateAllFolders(List : TStrings);
var
  i : Integer;
begin
  List.Clear;
  for i := Low(PopAllTypes) to High(PopAllTypes) do
    if MediaFolderOf(PopAllTypes[i]) <> '' then
      List.Add(MediaFolderOf(PopAllTypes[i]));
end;

// the populate settings are global and live in the QuickPlay settings file
// (lines separated by '|').  As long as none are saved, they come from the
// media folders (dats\MediaFolders.ini).
procedure TFrmMediaPanelOptions.LoadPopulateSettings();
var
  Ini : TMemIniFile;
  List : TStringList;
  i : Integer;
begin
  Ini := TMemIniFile.Create(MainFrm.Settings.Paths.SettingsFile);
  try
    MemPopMap.Lines.Text := StringReplace(Ini.ReadString(PopSection, 'Map', ''),
                                          '|', #13#10, [rfReplaceAll]);
    EdtPopAllTab.Text := Ini.ReadString(PopSection, 'AllTab', PopDefaultAllTab);
    MemPopAll.Lines.Text := StringReplace(Ini.ReadString(PopSection, 'AllFolders', ''),
                                          '|', #13#10, [rfReplaceAll]);
  finally
    FreeAndNil(Ini);
  end;

  //nothing saved yet: from the media folders
  _PopAutoMap := '';
  _PopAutoAll := '';
  List := TStringList.Create;
  try
    if JoinedLines(MemPopMap.Lines) = '' then
    begin
      GetMediaFolders(List);
      for i := 0 to List.Count-1 do
        MemPopMap.Lines.Add(PopulateLineFor(List[i]));
      _PopAutoMap := JoinedLines(MemPopMap.Lines);
    end;
    if JoinedLines(MemPopAll.Lines) = '' then
    begin
      GetPopulateAllFolders(List);
      MemPopAll.Lines.Assign(List);
      _PopAutoAll := JoinedLines(MemPopAll.Lines);
    end;
  finally
    FreeAndNil(List);
  end;
end;

// 'Get global folders': the two lists against the media folders.
// - lines without a tab get their tab
// - tabs with a folder that is not among them (other names were chosen) get the
//   new folder, after asking
// - missing folders are added, other unknown ones are only shown
// Saved with OK as before.
procedure TFrmMediaPanelOptions.BtnGetFoldersClick(Sender: TObject);
var
  List, Global, Unknown, OldNames, NewNames : TStringList;
  i, k, P, Added, Filled : Integer;
  S, aTab, aFolder : String;

  function Has(Lst : TStrings; const aName : String) : Boolean;
  var
    k : Integer;
  begin
    Result := False;
    for k := 0 to Lst.Count-1 do
      if SameText(Trim(Lst[k]), aName) then
        Result := True;
  end;

begin
  if not MediaFoldersKnown then
  begin
    ShowMessage('The media folders are not set yet.  Close this window and set them with' + #13#10 +
                'Utilities -> Media Folders.');
    Exit;
  end;

  Added := 0;
  Filled := 0;
  List := TStringList.Create;
  Global := TStringList.Create;
  Unknown := TStringList.Create;
  OldNames := TStringList.Create;
  NewNames := TStringList.Create;
  try
    GetMediaFolders(Global);

    //tabs whose folder has another name now: ask
    S := '';
    for i := 0 to MemPopMap.Lines.Count-1 do
    begin
      P := Pos('=', MemPopMap.Lines[i]);
      if P = 0 then
        Continue;
      aTab := Trim(Copy(MemPopMap.Lines[i], 1, P-1));
      aFolder := Trim(Copy(MemPopMap.Lines[i], P+1, MaxInt));
      if (MediaFolderOfTab(aTab) <> '') and not Has(Global, aFolder) then
      begin
        OldNames.Add(aFolder);
        NewNames.Add(MediaFolderOfTab(aTab));
        List.Add(IntToStr(i));
        S := S + #13#10 + aTab + '=' + aFolder + '   ->   ' + aTab + '=' + MediaFolderOfTab(aTab);
      end;
    end;
    if S <> '' then
      if MessageDlg('These tabs have other folders than the global ones.  Change them?' + #13#10 + S,
                    mtConfirmation, [mbYes, mbNo], 0) = mrYes then
      begin
        for i := 0 to List.Count-1 do
        begin
          k := StrToInt(List[i]);
          P := Pos('=', MemPopMap.Lines[k]);
          MemPopMap.Lines[k] := Trim(Copy(MemPopMap.Lines[k], 1, P-1)) + '=' + NewNames[i];
        end;
        //the same folders without a tab are not needed any more
        for i := MemPopMap.Lines.Count-1 downto 0 do
        begin
          S := Trim(MemPopMap.Lines[i]);
          if (Copy(S, 1, 1) = '=') and Has(NewNames, Trim(Copy(S, 2, MaxInt))) then
            MemPopMap.Lines.Delete(i);
        end;
        //the tab that gets all folders
        for i := 0 to MemPopAll.Lines.Count-1 do
          for k := 0 to OldNames.Count-1 do
            if SameText(Trim(MemPopAll.Lines[i]), OldNames[k]) then
            begin
              if not Has(MemPopAll.Lines, NewNames[k]) then
                MemPopAll.Lines[i] := NewNames[k];
              Break;
            end;
        Inc(Filled, NewNames.Count);
      end;
    List.Clear;

    //lines without a tab
    for i := 0 to MemPopMap.Lines.Count-1 do
    begin
      S := Trim(MemPopMap.Lines[i]);
      if (Copy(S, 1, 1) <> '=') or not Has(Global, Trim(Copy(S, 2, MaxInt))) then
        Continue;
      aFolder := Trim(Copy(S, 2, MaxInt));
      if PopulateLineFor(aFolder) <> '=' + aFolder then
      begin
        MemPopMap.Lines[i] := PopulateLineFor(aFolder);
        Inc(Filled);
      end;
    end;

    //the folders of the tabs
    for i := 0 to MemPopMap.Lines.Count-1 do
    begin
      S := Trim(MemPopMap.Lines[i]);
      P := Pos('=', S);
      if P = 0 then
        Continue;
      List.Add(Trim(Copy(S, P+1, MaxInt)));
      if not Has(Global, List[List.Count-1]) then
        Unknown.Add(S);
    end;
    for i := 0 to Global.Count-1 do
      if not Has(List, Global[i]) then
      begin
        MemPopMap.Lines.Add(PopulateLineFor(Global[i]));
        Inc(Added);
      end;

    //the folders of the tab that gets all
    for i := 0 to MemPopAll.Lines.Count-1 do
    begin
      S := Trim(MemPopAll.Lines[i]);
      if (S <> '') and not Has(Global, S) then
        Unknown.Add(EdtPopAllTab.Text + ': ' + S);
    end;
    GetPopulateAllFolders(List);
    for i := 0 to List.Count-1 do
      if not Has(MemPopAll.Lines, List[i]) then
      begin
        MemPopAll.Lines.Add(List[i]);
        Inc(Added);
      end;

    S := Format('%d tabs set, %d folders added.', [Filled, Added]);
    if Unknown.Count > 0 then
      S := S + #13#10#13#10 + 'Not among the media folders (nothing was changed there):' +
           #13#10 + Unknown.Text;
    ShowMessage(S);
  finally
    FreeAndNil(NewNames);
    FreeAndNil(OldNames);
    FreeAndNil(Unknown);
    FreeAndNil(Global);
    FreeAndNil(List);
  end;
end;

procedure TFrmMediaPanelOptions.SavePopulateSettings();
var
  Ini : TMemIniFile;
  Map, All : String;
begin
  //lists that only show the media folders are not saved: they follow them
  Map := JoinedLines(MemPopMap.Lines);
  All := JoinedLines(MemPopAll.Lines);
  Ini := TMemIniFile.Create(MainFrm.Settings.Paths.SettingsFile);
  try
    if (_PopAutoMap = '') or (Map <> _PopAutoMap) then
      Ini.WriteString(PopSection, 'Map', Map);
    Ini.WriteString(PopSection, 'AllTab', Trim(EdtPopAllTab.Text));
    if (_PopAutoAll = '') or (All <> _PopAutoAll) then
      Ini.WriteString(PopSection, 'AllFolders', All);
    Ini.UpdateFile();
  finally
    FreeAndNil(Ini);
  end;
end;

// the folder assigned to a tab on the 'Populate settings' page ('' = none)
function TFrmMediaPanelOptions.PopulateFolderOf(const TabName : String) : String;
var
  i, P : Integer;
  L : String;
begin
  Result := '';
  for i := 0 to MemPopMap.Lines.Count-1 do
  begin
    L := MemPopMap.Lines[i];
    P := Pos('=', L);
    if (P > 0) and SameText(Trim(Copy(L, 1, P-1)), Trim(TabName)) then
    begin
      Result := Trim(Copy(L, P+1, MaxInt));
      Exit;
    end;
  end;
end;

// true if the folder holds at least one image (or a zip of images)
function FolderHasImages(const aFolder : String) : Boolean;
var
  SR : TSearchRec;
begin
  Result := False;
  if FindFirst(IncludeTrailingPathDelimiter(aFolder) + '*.*', faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Attr and faDirectory) = 0 then
        if HasImageFileExt(SR.Name) or SameText(ExtractFileExt(SR.Name), '.zip') then
        begin
          Result := True;
          Exit;
        end;
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;

// takes the paths of the selected tab that end with the tab's folder
// (e.g. E:\emu media\NES\No-Intro\snaps for ScreenShots=snaps) and adds the
// matching folders (E:\emu media\NES\No-Intro\titles, ...) to the other
// image/thumbnail tabs of the system (enabled or not). The 'all folders' tab
// gets every folder of the list. Existing paths stay, only existing folders
// are added. A disabled tab is enabled when one of its folders has images.
// Tabs of the list at the left that were never set up for this system are
// set up when one of their folders exists; the list itself is not changed.
procedure TFrmMediaPanelOptions.BtnPopulateClick(Sender: TObject);
var
  Sys : TJMediaSystem;
  SrcTab, aTab : TJMediaTab;
  Data : PTabRec;
  SrcName, SrcFolder, P, Cand : String;
  Bases, Folders : TStringList;
  i, t, f, b, k, Idx, Added, TabsChanged, Skipped, EnabledCnt : Integer;
  TabAdded, AnyExists : Boolean;
  DefTab : TTabRec;

  //the folders Populate puts into the tab aName
  procedure GetFolders(const aName : String; Lst : TStrings);
  var
    n : Integer;
  begin
    Lst.Clear;
    if SameText(Trim(aName), Trim(EdtPopAllTab.Text)) then
    begin
      for n := 0 to MemPopAll.Lines.Count-1 do
        if Trim(MemPopAll.Lines[n]) <> '' then
          Lst.Add(Trim(MemPopAll.Lines[n]));
    end
    else if PopulateFolderOf(aName) <> '' then
      Lst.Add(PopulateFolderOf(aName));
  end;

  function HasPath(Lst : TStrings; const aPath : String) : Boolean;
  var
    k : Integer;
  begin
    Result := False;
    for k := 0 to Lst.Count-1 do
      if SameText(ExcludeTrailingPathDelimiter(Trim(Lst[k])), aPath) then
      begin
        Result := True;
        Exit;
      end;
  end;

begin
  if (MS = nil) or (MS.SystemCount = 0) or
     (_SelectedSystem < 0) or (_SelectedSystem >= MS.SystemCount) then
    Exit;

  FlushCurrent();
  Sys := MS.Systems[_SelectedSystem];

  //the selected tab is the source
  SrcName := '';
  if (pgConfig.ActivePage = TabTabConfig) and (VTTabs.FocusedNode <> nil) then
  begin
    Data := VTTabs.GetNodeData(VTTabs.FocusedNode);
    if Sys.IndexOf(Data^.Name) <> -1 then
      SrcName := Data^.Name;
  end;
  if SrcName = '' then
  begin
    ShowMessage('Select a tab with paths first (e.g. ScreenShots).');
    Exit;
  end;
  SrcTab := Sys.Tabs[Sys.IndexOf(SrcName)];

  SrcFolder := PopulateFolderOf(SrcName);
  if SrcFolder = '' then
  begin
    ShowMessage('No folder is set for the tab "' + SrcName + '" on the page ''Populate settings''.');
    Exit;
  end;

  Bases := TStringList.Create;
  Folders := TStringList.Create;
  try
    //the base folders: paths of the source tab that end with \<SrcFolder>
    for i := 0 to SrcTab.Paths.Count-1 do
    begin
      P := ExcludeTrailingPathDelimiter(Trim(SrcTab.Paths[i]));
      if SameText(ExtractFileName(P), SrcFolder) and (Bases.IndexOf(ExtractFilePath(P)) = -1) then
        Bases.Add(ExtractFilePath(P));
    end;
    if Bases.Count = 0 then
    begin
      ShowMessage('No path of the tab "' + SrcName + '" ends with \' + SrcFolder + '.');
      Exit;
    end;

    //tabs of the list at the left that were never set up for this system
    //(QuickPlay sets a tab up when it's clicked): set them up now if one of
    //their folders exists. They are added in the order of the list.
    for k := 0 to MS.TabCount-1 do
    begin
      DefTab := MS.Tabs[k];
      if (Sys.IndexOf(DefTab.Name) <> -1) or
         not (DefTab.DefaultType in [jtabImages, jtabThumbnail]) then
        Continue;
      GetFolders(DefTab.Name, Folders);
      AnyExists := False;
      for f := 0 to Folders.Count-1 do
        for b := 0 to Bases.Count-1 do
          if not PathMissing(Bases[b] + Folders[f]) then
            AnyExists := True;
      if not AnyExists then
        Continue;

      Idx := Sys.AddNewTab;
      aTab := Sys.Tabs[Idx];
      aTab.Caption := DefTab.Name;
      aTab.TabType := DefTab.DefaultType;
      aTab.Enabled := False;
      //same search and display options as the selected tab
      aTab.SearchType := SrcTab.SearchType;
      aTab.MAMEuseParentForSearch := SrcTab.MAMEuseParentForSearch;
      aTab.SearchInROMPath := SrcTab.SearchInROMPath;
      aTab.ThumbOpt := SrcTab.ThumbOpt;
      aTab.ImageOpt := SrcTab.ImageOpt;
    end;

    Added := 0;
    TabsChanged := 0;
    Skipped := 0;
    EnabledCnt := 0;
    for t := 0 to Sys.TabCount-1 do
    begin
      aTab := Sys.Tabs[t];
      if (aTab = SrcTab) or not (aTab.TabType in [jtabImages, jtabThumbnail]) then
        Continue;

      //which folders go into this tab
      GetFolders(aTab.Caption, Folders);
      if Folders.Count = 0 then
        Continue;

      TabAdded := False;
      for f := 0 to Folders.Count-1 do
        for b := 0 to Bases.Count-1 do
        begin
          Cand := Bases[b] + Folders[f];
          if HasPath(aTab.Paths, Cand) then
            Continue;
          if PathMissing(Cand) then
          begin
            Inc(Skipped);
            Continue;
          end;
          aTab.Paths.Add(Cand);
          Inc(Added);
          TabAdded := True;
        end;
      if TabAdded then
        Inc(TabsChanged);

      //enable the tab if one of its folders has images
      if not aTab.Enabled then
        for i := 0 to aTab.Paths.Count-1 do
          if FolderHasImages(Trim(aTab.Paths[i])) then
          begin
            aTab.Enabled := True;
            Inc(EnabledCnt);
            Break;
          end;
    end;
  finally
    FreeAndNil(Folders);
    FreeAndNil(Bases);
  end;

  RefreshSystemStatus(_SelectedSystem);
  SetEnabledTabs();
  VTTabs.SortTree(0, sdAscending, True);
  ReloadCurrentView();
  ShowMessage(Format('%d paths added to %d tabs (%d folders do not exist and were skipped),' +
    ' %d tabs enabled.  Press OK in this window to save.', [Added, TabsChanged, Skipped, EnabledCnt]));
end;

{-----------------------------------------------------------------------------}
{ Copy tabs to other systems }

procedure TFrmMediaPanelOptions.CopyTab(SrcTab, DstTab : TJMediaTab;
  SwapNames : Boolean; const FromSys, ToSys : String);
var
  i : Integer;
begin
  CopyTabSettings(SrcTab, DstTab);

  DstTab.Paths.Clear;
  for i := 0 to SrcTab.Paths.Count-1 do
    if SwapNames then
      DstTab.Paths.Add(SwapSystemInPath(SrcTab.Paths[i], FromSys, ToSys))
    else
      DstTab.Paths.Add(SrcTab.Paths[i]);

  DstTab.VideoPaths.Clear;
  for i := 0 to SrcTab.VideoPaths.Count-1 do
    if SwapNames then
      DstTab.VideoPaths.Add(SwapSystemInPath(SrcTab.VideoPaths[i], FromSys, ToSys))
    else
      DstTab.VideoPaths.Add(SrcTab.VideoPaths[i]);
end;

//everything of a tab except the media paths and the video paths
//("Copy only settings": the paths of the target tab stay untouched)
procedure TFrmMediaPanelOptions.CopyTabSettings(SrcTab, DstTab : TJMediaTab);
begin
  DstTab.Caption := SrcTab.Caption;
  DstTab.Enabled := SrcTab.Enabled;
  DstTab.TabType := SrcTab.TabType;
  DstTab.SearchType := SrcTab.SearchType;
  DstTab.MAMEuseParentForSearch := SrcTab.MAMEuseParentForSearch;
  DstTab.SearchInROMPath := SrcTab.SearchInROMPath;
  DstTab.InfoTab := SrcTab.InfoTab;
  DstTab.ThumbOpt := SrcTab.ThumbOpt;
  DstTab.ImageOpt := SrcTab.ImageOpt;
  DstTab.TextOpt.Assign(SrcTab.TextOpt);
  DstTab.IconManual := SrcTab.IconManual;
  DstTab.IconVideo := SrcTab.IconVideo;
  DstTab.IconDelay := SrcTab.IconDelay;
end;

//"Copy only settings" and "Replace ..." can not be used together
procedure TFrmMediaPanelOptions.CopyDlgSettingsOnlyClick(Sender: TObject);
begin
  if (_CopySwapChk = nil) or (_CopySettingsChk = nil) then
    Exit;
  if _CopySettingsChk.Checked then
    _CopySwapChk.Checked := False;
  _CopySwapChk.Enabled := not _CopySettingsChk.Checked;
end;

procedure TFrmMediaPanelOptions.CopyDlgAllClick(Sender: TObject);
var
  i : Integer;
begin
  if _CopyList <> nil then
    for i := 0 to _CopyList.Items.Count-1 do
      _CopyList.Checked[i] := True;
end;

procedure TFrmMediaPanelOptions.CopyDlgNoneClick(Sender: TObject);
var
  i : Integer;
begin
  if _CopyList <> nil then
    for i := 0 to _CopyList.Items.Count-1 do
      _CopyList.Checked[i] := False;
end;

// copies the tabs of Src to Dst (OnlyTab <> '': just the tab with that name,
// otherwise all tabs, and Dst gets the same tab order). Missing tabs are created.
// Result: number of copied tabs.
function TFrmMediaPanelOptions.CopyTabsBetween(Src, Dst : TJMediaSystem;
  const OnlyTab : String; SwapNames, SettingsOnly, SkipMissing : Boolean) : Integer;
var
  k, Idx, n : Integer;
  SrcTab, DstTab : TJMediaTab;
  AnyNew : Boolean;

  function IsImageTab(aTab : TJMediaTab) : Boolean;
  begin
    Result := aTab.TabType in [jtabImages, jtabThumbnail];
  end;

  //the path as it would be in the target system
  function TargetPath(const aPath : String) : String;
  begin
    if SwapNames then
      Result := SwapSystemInPath(aPath, Src.Caption, Dst.Caption)
    else
      Result := aPath;
  end;

begin
  Result := 0;
  if (Src = nil) or (Dst = nil) or (Src = Dst) then
    Exit;

  for k := 0 to Src.TabCount-1 do
  begin
    if (OnlyTab <> '') and (Src.Tabs[k].Caption <> OnlyTab) then
      Continue;
    SrcTab := Src.Tabs[k];
    Idx := Dst.IndexOf(SrcTab.Caption);

    //'Skip missing folders': a tab whose paths would all be missing in the
    //target doesn't replace a tab the target already has
    if SkipMissing and not SettingsOnly and (Idx <> -1) and IsImageTab(SrcTab) and
       (SrcTab.Paths.Count > 0) then
    begin
      AnyNew := False;
      for n := 0 to SrcTab.Paths.Count-1 do
        if not PathMissing(TargetPath(SrcTab.Paths[n])) then
        begin
          AnyNew := True;
          Break;
        end;
      if not AnyNew then
        Continue;
    end;

    if Idx = -1 then
      Idx := Dst.AddNewTab;
    DstTab := Dst.Tabs[Idx];
    if SettingsOnly then
      CopyTabSettings(SrcTab, DstTab)
    else
      CopyTab(SrcTab, DstTab, SwapNames, Src.Caption, Dst.Caption);

    if SkipMissing then
    begin
      //no paths that don't exist ...
      if not SettingsOnly then
      begin
        for n := DstTab.Paths.Count-1 downto 0 do
          if PathMissing(DstTab.Paths[n]) then
            DstTab.Paths.Delete(n);
        for n := DstTab.VideoPaths.Count-1 downto 0 do
          if PathMissing(DstTab.VideoPaths[n]) then
            DstTab.VideoPaths.Delete(n);
      end;
      //... and no enabled tab without an existing path
      if DstTab.Enabled and IsImageTab(DstTab) then
      begin
        AnyNew := False;
        for n := 0 to DstTab.Paths.Count-1 do
          if not PathMissing(DstTab.Paths[n]) then
          begin
            AnyNew := True;
            Break;
          end;
        if not AnyNew then
          DstTab.Enabled := False;
      end;
    end;
    Inc(Result);
  end;

  //all tabs: same order as in the source system
  if OnlyTab = '' then
    for k := 0 to Src.TabCount-1 do
    begin
      Idx := Dst.IndexOf(Src.Tabs[k].Caption);
      if (Idx <> -1) and (Idx <> k) and (k < Dst.TabCount) then
        Dst.MoveTab(Idx, k);
    end;
end;

procedure TFrmMediaPanelOptions.BtnCopyTabsClick(Sender: TObject);
begin
  ShowCopyDialog(False);
end;

procedure TFrmMediaPanelOptions.BtnCopyFromClick(Sender: TObject);
begin
  ShowCopyDialog(True);
end;

// CopyFrom = False: copy tabs of this system to other systems ('Copy to...')
// CopyFrom = True : copy tabs of one other system to this system ('Copy from...')
procedure TFrmMediaPanelOptions.ShowCopyDialog(CopyFrom : Boolean);
var
  Dlg : TForm;
  PanTop, PanBtn : TPanel;
  RadOne, RadAll : TRadioButton;
  ChkSwap, ChkSettings, ChkSkip : TCheckBox;
  Lbl : TLabel;
  Btn : TButton;
  LstFrom : TListBox;
  Cur, Other : TJMediaSystem;
  CurTabName, OnlyTab : String;
  Data : PTabRec;
  i, CopiedTabs, CopiedSys : Integer;
begin
  if (MS = nil) or (MS.SystemCount < 2) then
    Exit;

  FlushCurrent();
  Cur := MS.Systems[_SelectedSystem];

  //the tab shown on the right, if any (for 'Copy from' it does not have to
  //exist in this system yet)
  CurTabName := '';
  if (pgConfig.ActivePage = TabTabConfig) and (VTTabs.FocusedNode <> nil) then
  begin
    Data := VTTabs.GetNodeData(VTTabs.FocusedNode);
    if CopyFrom or (Cur.IndexOf(Data^.Name) <> -1) then
      CurTabName := Data^.Name;
  end;

  CopiedTabs := 0;
  CopiedSys := 0;
  LstFrom := nil;
  Other := nil;

  Dlg := TForm.CreateNew(Self);
  try
    if CopyFrom then
      Dlg.Caption := 'Copy tabs from another system to ' + Cur.Caption
    else
      Dlg.Caption := 'Copy tabs to other systems';
    Dlg.BorderStyle := bsDialog;
    Dlg.Position := poOwnerFormCenter;
    Dlg.Font.Assign(Font);
    Dlg.ClientWidth := 620;
    Dlg.ClientHeight := 650;

    PanTop := TPanel.Create(Dlg);
    PanTop.Parent := Dlg;
    PanTop.BevelOuter := bvNone;
    PanTop.Height := 202;
    PanTop.Align := alTop;

    RadOne := TRadioButton.Create(Dlg);
    RadOne.Parent := PanTop;
    RadOne.SetBounds(12, 10, 590, 24);
    if CurTabName <> '' then
      RadOne.Caption := 'Only the selected tab: ' + CurTabName
    else
      RadOne.Caption := 'Only the selected tab (select a tab first)';
    RadOne.Enabled := CurTabName <> '';

    RadAll := TRadioButton.Create(Dlg);
    RadAll.Parent := PanTop;
    RadAll.SetBounds(12, 40, 590, 24);
    if CopyFrom then
      RadAll.Caption := 'All tabs of the chosen system (with their order)'
    else
      RadAll.Caption := 'All tabs of ' + Cur.Caption + ' (with their order)';

    RadOne.Checked := CurTabName <> '';
    RadAll.Checked := CurTabName = '';

    ChkSwap := TCheckBox.Create(Dlg);
    ChkSwap.Parent := PanTop;
    ChkSwap.SetBounds(12, 72, 590, 24);
    if CopyFrom then
      ChkSwap.Caption := 'Replace \<chosen system>\ in the paths with \' + Cur.Caption + '\'
    else
      ChkSwap.Caption := 'Replace \' + Cur.Caption + '\ in the paths with the name of the target system';
    ChkSwap.Checked := True;
    _CopySwapChk := ChkSwap;

    ChkSettings := TCheckBox.Create(Dlg);
    ChkSettings.Parent := PanTop;
    ChkSettings.SetBounds(12, 102, 590, 24);
    ChkSettings.Caption := 'Copy only settings (everything except the media and video paths)';
    ChkSettings.Hint := 'Missing tabs are created without paths, existing paths stay unchanged.' + #13#10 +
                        'Systems with empty tabs are shown in blue.';
    ChkSettings.ShowHint := True;
    ChkSettings.Checked := True; //default: copy only settings
    _CopySettingsChk := ChkSettings;
    ChkSettings.OnClick := CopyDlgSettingsOnlyClick;
    CopyDlgSettingsOnlyClick(ChkSettings); //unchecks and disables 'Replace ...'

    ChkSkip := TCheckBox.Create(Dlg);
    ChkSkip.Parent := PanTop;
    ChkSkip.SetBounds(12, 132, 590, 24);
    ChkSkip.Caption := 'Skip missing folders and don''t enable empty tabs';
    ChkSkip.Hint := 'Paths that don''t exist in the target system are not copied, and a tab' + #13#10 +
                    'without an existing path stays disabled. A tab whose paths would all be' + #13#10 +
                    'missing doesn''t replace the tab the target system already has.';
    ChkSkip.ShowHint := True;
    ChkSkip.Checked := True;

    Lbl := TLabel.Create(Dlg);
    Lbl.Parent := PanTop;
    Lbl.SetBounds(12, 170, 590, 22);
    if CopyFrom then
      Lbl.Caption := 'Copy from this system (tabs with the same name are overwritten):'
    else
      Lbl.Caption := 'Copy to these systems (tabs with the same name are overwritten):';

    PanBtn := TPanel.Create(Dlg);
    PanBtn.Parent := Dlg;
    PanBtn.BevelOuter := bvNone;
    PanBtn.Height := 52;
    PanBtn.Align := alBottom;

    if not CopyFrom then
    begin
      Btn := TButton.Create(Dlg);
      Btn.Parent := PanBtn;
      Btn.SetBounds(12, 10, 110, 32);
      Btn.Caption := 'Select all';
      Btn.OnClick := CopyDlgAllClick;

      Btn := TButton.Create(Dlg);
      Btn.Parent := PanBtn;
      Btn.SetBounds(128, 10, 110, 32);
      Btn.Caption := 'Select none';
      Btn.OnClick := CopyDlgNoneClick;
    end;

    Btn := TButton.Create(Dlg);
    Btn.Parent := PanBtn;
    Btn.SetBounds(Dlg.ClientWidth - 232, 10, 106, 32);
    Btn.Caption := 'Copy';
    Btn.Default := True;
    Btn.ModalResult := mrOk;

    Btn := TButton.Create(Dlg);
    Btn.Parent := PanBtn;
    Btn.SetBounds(Dlg.ClientWidth - 118, 10, 106, 32);
    Btn.Caption := 'Cancel';
    Btn.Cancel := True;
    Btn.ModalResult := mrCancel;

    if CopyFrom then
    begin
      //only one source system
      LstFrom := TListBox.Create(Dlg);
      LstFrom.Parent := Dlg;
      LstFrom.AlignWithMargins := True;
      LstFrom.Margins.Left := 12;
      LstFrom.Margins.Right := 12;
      LstFrom.Align := alClient;
      for i := 0 to MS.SystemCount-1 do
        if i <> _SelectedSystem then
          LstFrom.Items.AddObject(MS.Systems[i].Caption, TObject(Pointer(NativeInt(i))));
    end
    else
    begin
      _CopyList := TCheckListBox.Create(Dlg);
      _CopyList.Parent := Dlg;
      _CopyList.AlignWithMargins := True;
      _CopyList.Margins.Left := 12;
      _CopyList.Margins.Right := 12;
      _CopyList.Align := alClient;
      for i := 0 to MS.SystemCount-1 do
        if i <> _SelectedSystem then
          _CopyList.Items.AddObject(MS.Systems[i].Caption, TObject(Pointer(NativeInt(i))));
    end;

    if Dlg.ShowModal <> mrOk then
      Exit;

    if RadOne.Checked then
      OnlyTab := CurTabName
    else
      OnlyTab := '';

    if CopyFrom then
    begin
      if LstFrom.ItemIndex < 0 then
      begin
        ShowMessage('No system chosen, nothing was copied.');
        Exit;
      end;
      Other := MS.Systems[Integer(NativeInt(Pointer(LstFrom.Items.Objects[LstFrom.ItemIndex])))];
      if (OnlyTab <> '') and (Other.IndexOf(OnlyTab) = -1) then
      begin
        ShowMessage(Other.Caption + ' has no tab "' + OnlyTab + '", nothing was copied.');
        Exit;
      end;
      CopiedTabs := CopyTabsBetween(Other, Cur, OnlyTab, ChkSwap.Checked, ChkSettings.Checked,
                                    ChkSkip.Checked);
      if CopiedTabs > 0 then
        CopiedSys := 1;
    end
    else
      for i := 0 to _CopyList.Items.Count-1 do
      begin
        if not _CopyList.Checked[i] then
          Continue;
        Other := MS.Systems[Integer(NativeInt(Pointer(_CopyList.Items.Objects[i])))];
        Inc(CopiedTabs, CopyTabsBetween(Cur, Other, OnlyTab, ChkSwap.Checked, ChkSettings.Checked,
                                        ChkSkip.Checked));
        Inc(CopiedSys);
      end;
  finally
    _CopyList := nil;
    _CopySwapChk := nil;
    _CopySettingsChk := nil;
    FreeAndNil(Dlg);
  end;

  if CopiedSys > 0 then
  begin
    RefreshSystemStatus();
    if CopyFrom then
    begin
      //this system was changed: show the new values
      ReloadCurrentView();
      ShowMessage(Format('%d tab settings copied from %s.  Press OK in this window to save.',
        [CopiedTabs, Other.Caption]));
    end
    else
      ShowMessage(Format('%d tab settings copied to %d systems.  Press OK in this window to save.',
        [CopiedTabs, CopiedSys]));
  end;
end;

{-----------------------------------------------------------------------------}

end.
