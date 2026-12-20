unit fScanRecursive;

{ Multi-Directory Scan

  NL fork changes:
  - The check box of a folder decides whether the folder is added to
    QuickPlay (it used to mean "contains GoodMerge ROMs").  Only checked
    folders are scanned.
  - GoodMerge is an own column (default: no), click to toggle.
  - New column System.  The system is detected from the folder name (a name in
    the column ES_name of tools\system_mapping.csv, all words of the QuickPlay
    system name, or an entry in dats\SystemAliases.ini);
    if nothing matches, the system of the parent folder is used.  The emulator
    follows the system: the recommended one (Recommended=1 in the EFind
    files) or else the first emulator of that system.
  - Without an emulator the scan now uses the file extensions of the system
    (SystemFileExts.ini), or of all systems if there is no system either;
    before it only found archives.
  - The folder name used in QuickPlay can be changed: click on the name, or
    right click -> Rename / Rename as parent folder / Reset name.  "Rename as
    parent folder" gives the folder the name of its parent and puts it in the
    place of the parent (e.g. No-Intro\Nintendo - SNES\roms becomes
    No-Intro\Nintendo - SNES).  Only the name in QuickPlay changes, never the
    folder on disk.
  - Checked folders keep the structure: parent folders that are not checked
    are created as empty folders in QuickPlay.
  - "Skip empty ROM folders": folders without ROMs, also in their subfolders,
    are not shown. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, Menus,
  VirtualTrees, VirtualTrees.Types, StdCtrls, Contnrs, JvBaseDlg, JvBrowseFolder,
  ComCtrls, Dialogs, JvComponent, Mask, JvExMask, JvToolEdit, fJWinFontForm,
  uQPVTEditor, uEmuUtils;

type

  TQPScanDir = class
  private
    FName,
    FPath,
    FEmulator : String;
    FGoodMerge : Boolean;
    FSystem : String;
    FOrgName : String;     // folder name on disk
    FAsParent : Boolean;   // "Rename as parent folder": takes the place of the parent in QP
    FSkipScan : Boolean;   // empty parent folder (no ROMs of its own): not scanned
  published
    Property Name : String Read FName Write FName;
    Property Path : String Read FPath Write FPath;
    Property Emulator : String Read FEmulator Write FEmulator;
    Property GoodMerge : Boolean read FGoodMerge write FGoodMerge;
    Property System : String read FSystem write FSystem;
    Property OrgName : String read FOrgName write FOrgName;
    Property AsParent : Boolean read FAsParent write FAsParent;
    Property SkipScan : Boolean read FSkipScan write FSkipScan;
    constructor create(name, path, emulator : String);
  end;

  // emulator combo that only lists the emulators of the folder's system
  TQPScanEmuEdit = class(TQPVTEdit)
  protected
    procedure DoCustomPrepare();override;
  end;

  TRecursiveFrm = class(TJWinFontForm)
    VTscan: TVirtualStringTree;
    ChkAutoMirror: TCheckBox;
    BtnOK: TButton;
    BtnCancel: TButton;
    Label1: TLabel;
    ProgScan: TProgressBar;
    ChkSetChild: TCheckBox;
    ComboBox1: TComboBox;
    TxtDir: TJvDirectoryEdit;
    procedure VTscanChecked(Sender: TBaseVirtualTree; Node: PVirtualNode);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure VTscanInitNode(Sender: TBaseVirtualTree; ParentNode,
      Node: PVirtualNode; var InitialStates: TVirtualNodeInitStates);
    procedure VTscanInitChildren(Sender: TBaseVirtualTree;
      Node: PVirtualNode; var ChildCount: Cardinal);
    procedure VTscanGetText(Sender: TBaseVirtualTree; Node: PVirtualNode;
      Column: TColumnIndex; TextType: TVSTTextType;
      var CellText: string);
    procedure VTscanCreateEditor(Sender: TBaseVirtualTree;
      Node: PVirtualNode; Column: TColumnIndex; out EditLink: IVTEditLink);
    procedure VTscanGetImageIndex(Sender: TBaseVirtualTree;
      Node: PVirtualNode; Kind: TVTImageKind; Column: TColumnIndex;
      var Ghosted: Boolean; var ImageIndex: Integer);
    procedure VTscanEditing(Sender: TBaseVirtualTree; Node: PVirtualNode;
      Column: TColumnIndex; var Allowed: Boolean);
    procedure VTscanKeyDown(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    procedure VTscanBeforeCellPaint(Sender: TBaseVirtualTree; TargetCanvas: TCanvas;
  Node: PVirtualNode; Column: TColumnIndex;  CellPaintMode: TVTCellPaintMode; CellRect: TRect);
    procedure VTscanFocusChanged(Sender: TBaseVirtualTree;
      Node: PVirtualNode; Column: TColumnIndex);
    procedure BtnOKClick(Sender: TObject);
    procedure VTscanFreeNode(Sender: TBaseVirtualTree; Node: PVirtualNode);
    procedure VTscanExit(Sender: TObject);
    procedure VTscanNewText(Sender: TBaseVirtualTree; Node: PVirtualNode;
      Column: TColumnIndex; NewText: string);
    procedure TxtDirAfterDialog(Sender: TObject; var Name: String;
      var Action: Boolean);
    procedure TxtDirKeyDown(Sender: TObject; var Key: Word;
      Shift: TShiftState);
  private
    { Private declarations }
    ScanList : TObjectList;
    RootDir : String;
    Detector : TQPSystemDetector;  // system / emulator from folder names (uEmuUtils)
    PopupNode : PVirtualNode;
    MnuScan : TPopupMenu;
    ChkSkipEmpty : TCheckBox;       // created at runtime
    ChkSysName : TCheckBox;         // created at runtime
    ChkSkipNoRoms : TCheckBox;      // created at runtime
    FAllExts : String;              // cache for AllKnownFileExts
    function  DirHasRomFiles(const Dir, ASystem : String) : Boolean;
    function  DirTreeHasRomFiles(const Dir, ASystem : String) : Boolean;
    procedure ChkSkipEmptyClick(Sender: TObject);
    procedure InitiateTree(RootPath : String);
    procedure RemoveNodeAndData(Node : PVirtualNode);
    function  DetectSystem(const FolderName : String) : String;
    function  PickEmulator(const ASystem : String) : String;
    procedure DetectForDir(ScanDir, ParentDir : TQPScanDir);
    function  QPRelPath(Node : PVirtualNode) : String;
    function  AllKnownFileExts : String;
    function  SystemHasFileExts(const ASystem : String) : Boolean;
    procedure VTscanMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure MnuRenameClick(Sender: TObject);
    procedure MnuRenameParentClick(Sender: TObject);
    procedure MnuResetNameClick(Sender: TObject);
    procedure MnuScanPopup(Sender: TObject);
  public
    { Public declarations }
    Property AddToDir : String Read RootDir Write RootDir;
  end;

implementation

uses JclStrings, uJVirtualTree, fMain, FindFile, IniFiles,
  uRom, uJFile, uRomList, uEmuList, uJCompression, uQPMiscTypes,
  uQPCompObj;

{$R *.dfm}

const
  COL_DIR = 0;
  COL_EMU = 1;   // second column of the .dfm
  COL_SYS = 2;   // added at runtime, shown between Directory and Emulator
  COL_GM  = 3;   // added at runtime

{-----------------------------------------------------------------------------}

{ TQPScanDir }

constructor TQPScanDir.create(name, path, emulator: String);
begin
  FName := name;
  FOrgName := name;
  FPath := Path;
  FEmulator := Emulator;
  FSystem := '';
  FGoodMerge := False;
  FAsParent := False;
  FSkipScan := False;
end;

{-----------------------------------------------------------------------------}

{ TQPScanEmuEdit }

procedure TQPScanEmuEdit.DoCustomPrepare();
var
  ScanDir : TQPScanDir;
begin
  ScanDir := TQPScanDir(GetObject(EditTree, EditNode));
  with Edit as TComboBox do
  begin
    Sorted := False;
    if (ScanDir <> nil) and (ScanDir.System <> '') then
      MainFrm.EmuList.EmusToStrings(Items, cfEmuBySys, ScanDir.System)
    else
      MainFrm.EmuList.EmusToStrings(Items, cfAllEmus);
    Items.Insert(0, '');   // no emulator
    ItemIndex := Items.IndexOf(EditTree.Text[EditNode, EditColumn]);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.InitiateTree(RootPath : String);
begin
  //now add a root node to the tree.
  VTScan.BeginUpdate;
  VTScan.Clear;
  ScanList.Clear;
  ScanList.Add(TQPScanDir.create('Root Directory', RootPath, ''));
  DetectForDir(TQPScanDir(ScanList[0]), nil);
  VTScan.RootNodeCount := 1;
  //VTScan.ValidateNode(VTScan.GetFirst, false);
  VTScan.FullExpand();
  VTScan.EndUpdate;
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.FormCreate(Sender: TObject);
var
  Extra, RowH : Integer;
  Col : TVirtualTreeColumn;
  Item : TMenuItem;
begin
  VTScan.NodeDataSize := SizeOf(Pointer);

  //create the objectlist
  ScanList := TObjectlist.Create(True);

  Detector := TQPSystemDetector.Create;

  // more room for the new columns
  Extra := 330;
  Self.ClientWidth := Self.ClientWidth + Extra;
  VTscan.Width := VTscan.Width + Extra;
  TxtDir.Width := TxtDir.Width + Extra;
  ProgScan.Width := ProgScan.Width + Extra;
  BtnOK.Left := BtnOK.Left + Extra;
  BtnCancel.Left := BtnCancel.Left + Extra;

  VTscan.Header.Columns[COL_DIR].Text := 'Directory (checked = add to QuickPlay)';
  VTscan.Header.Columns[COL_DIR].Width := 330;
  VTscan.Header.Columns[COL_EMU].Width := 230;

  Col := VTscan.Header.Columns.Add;            // COL_SYS
  Col.Text := 'System';
  Col.Width := 190;
  Col.Options := VTscan.Header.Columns[COL_EMU].Options;

  Col := VTscan.Header.Columns.Add;            // COL_GM
  Col.Text := 'GoodMerge';
  Col.Width := 75;
  Col.Options := VTscan.Header.Columns[COL_EMU].Options;

  // order on screen: Directory | System | Emulator | GoodMerge
  VTscan.Header.Columns[COL_SYS].Position := 1;
  VTscan.Header.Columns[COL_EMU].Position := 2;
  VTscan.Header.Columns[COL_GM].Position := 3;

  VTscan.TreeOptions.StringOptions := VTscan.TreeOptions.StringOptions + [toShowStaticText];

  // "Skip empty parent folders": No-Intro style sets have the ROMs in a
  // subfolder "roms" (plus e.g. "roms japan", "more") of the system folder
  ChkSkipEmpty := TCheckBox.Create(Self);
  ChkSkipEmpty.Parent := Self;
  ChkSkipEmpty.Left := ChkAutoMirror.Left + ChkAutoMirror.Width + 20;
  ChkSkipEmpty.Top := ChkAutoMirror.Top;
  ChkSkipEmpty.Width := Self.ClientWidth - ChkSkipEmpty.Left - 12;
  ChkSkipEmpty.Caption := 'Skip empty parent folders (their "roms" subfolder takes their place)';
  ChkSkipEmpty.Hint := 'A folder without ROMs of its own is not added.  If it has only one'
    + ' subfolder, or one called "roms", that subfolder gets its name and its place;'
    + ' the other subfolders stay below it.';
  ChkSkipEmpty.ShowHint := True;
  ChkSkipEmpty.Checked := True;
  ChkSkipEmpty.OnClick := ChkSkipEmptyClick;

  // "Name folders after their system": "No-Intro Atari 2600 (20240210)"
  // becomes "Atari 2600" in QuickPlay
  ChkSysName := TCheckBox.Create(Self);
  ChkSysName.Parent := Self;
  ChkSysName.Left := ChkSkipEmpty.Left;
  ChkSysName.Top := ChkSetChild.Top;
  ChkSysName.Width := ChkSkipEmpty.Width;
  ChkSysName.Caption := 'Name folders after their system';
  ChkSysName.Hint := 'A folder whose name contains a system is named after the system in'
    + ' QuickPlay, e.g. "No-Intro Atari 2600 (20240210)" becomes "Atari 2600".';
  ChkSysName.ShowHint := True;
  ChkSysName.Checked := False;
  ChkSysName.OnClick := ChkSkipEmptyClick;   // also rebuilds the tree

  // "Skip empty ROM folders": in a row of its own above the tree
  RowH := ChkSetChild.Top - ChkAutoMirror.Top;
  ChkSkipNoRoms := TCheckBox.Create(Self);
  ChkSkipNoRoms.Parent := Self;
  ChkSkipNoRoms.Left := ChkSkipEmpty.Left;
  ChkSkipNoRoms.Top := ChkSysName.Top + RowH;
  ChkSkipNoRoms.Width := ChkSkipEmpty.Width;
  ChkSkipNoRoms.Caption := 'Skip empty ROM folders';
  ChkSkipNoRoms.Hint := 'Folders without ROMs, also in their subfolders, are not shown.  ROMs are'
    + ' files with an extension that QuickPlay knows for the system of the folder.';
  ChkSkipNoRoms.ShowHint := True;
  ChkSkipNoRoms.Checked := False;
  ChkSkipNoRoms.OnClick := ChkSkipEmptyClick;   // also rebuilds the tree
  VTscan.Top := VTscan.Top + RowH;
  VTscan.Height := VTscan.Height - RowH;

  // clicks are handled in VTscanMouseUp (edit the clicked cell, popup menu)
  VTscan.OnFocusChanged := nil;
  VTscan.OnMouseUp := VTscanMouseUp;

  MnuScan := TPopupMenu.Create(Self);
  MnuScan.OnPopup := MnuScanPopup;
  Item := TMenuItem.Create(MnuScan);
  Item.Caption := 'Rename';
  Item.OnClick := MnuRenameClick;
  MnuScan.Items.Add(Item);
  Item := TMenuItem.Create(MnuScan);
  Item.Caption := 'Rename as parent folder';
  Item.OnClick := MnuRenameParentClick;
  MnuScan.Items.Add(Item);
  Item := TMenuItem.Create(MnuScan);
  Item.Caption := 'Reset name';
  Item.OnClick := MnuResetNameClick;
  MnuScan.Items.Add(Item);
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.FormDestroy(Sender: TObject);
begin
  ScanList.Clear;
  FreeAndNil(ScanList);
  FreeAndNil(Detector);
end;

{-----------------------------------------------------------------------------}

// detection itself: uEmuUtils.TQPSystemDetector (also used by F7 / F8)
function TRecursiveFrm.DetectSystem(const FolderName : String) : String;
begin
  Result := Detector.DetectSystem(FolderName);
end;

function TRecursiveFrm.PickEmulator(const ASystem : String) : String;
begin
  Result := Detector.PickEmulator(ASystem);
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.DetectForDir(ScanDir, ParentDir : TQPScanDir);
var
  OwnSys : String;
  i : Integer;
begin
  if ScanDir = nil then
    Exit;
  if ParentDir = nil then
    ScanDir.System := DetectSystem(ExtractFileName(ExcludeTrailingPathDelimiter(ScanDir.Path)))
  else
  begin
    OwnSys := DetectSystem(ScanDir.OrgName);
    ScanDir.System := OwnSys;
    if ScanDir.System = '' then
      ScanDir.System := ParentDir.System;   // includes the name of the parent folder

    // "Name folders after their system": only folders whose own name
    // contains the system (not the ones that inherit it from the parent)
    if (OwnSys <> '') and (ChkSysName <> nil) and ChkSysName.Checked then
    begin
      ScanDir.Name := OwnSys;
      // no characters that are not allowed in folder names ("Commodore Plus/4")
      for i := 1 to Length(ScanDir.FName) do
        if CharInSet(ScanDir.FName[i], ['\', '/', ':', '*', '?', '"', '<', '>', '|']) then
          ScanDir.FName[i] := '-';
    end;
  end;
  ScanDir.Emulator := PickEmulator(ScanDir.System);
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.VTscanInitNode(Sender: TBaseVirtualTree;
  ParentNode, Node: PVirtualNode;
  var InitialStates: TVirtualNodeInitStates);
var
  CurDir : TQPScanDir;
begin

  If VTScan.GetNodeLevel(Node) = 0 then
  Begin
    SetObject(Sender, Node, ScanList[0]);
    Include(InitialStates, ivsExpanded);
  end;

  CurDir := TQPScanDir(GetObject(Sender, Node));
  if CurDir = nil then
    CurDir := TQPScanDir(ScanList.Last);

  if HasSubDirs(CurDir.Path) then
  begin
    Include(InitialStates, ivsHasChildren);
    //Include(InitialStates, ivsExpanded);
  end;

  Sender.CheckType[Node] := ctCheckBox;
  Sender.CheckState[Node] := csUncheckedNormal;

end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.VTscanInitChildren(Sender: TBaseVirtualTree;
  Node: PVirtualNode; var ChildCount: Cardinal);
var
  ChildNode, MainNode : PvirtualNode;
  ChildDir : TQPScanDir;
  NewName : String;
  SR: TSearchRec;
  CurDir, NewDir : TQPScanDir;
begin
  If Node <> nil then
  begin
    CurDir := TQPScanDir(GetObject(Sender, Node));

  if (CurDir <> nil) and
     (FindFirst(IncludeTrailingPathDelimiter(CurDir.Path) + '*.*', faDirectory, SR) = 0) then
  begin
    try
      repeat
        if (SR.Name <> '.') and (SR.Name <> '..') then
        begin
          NewName := IncludeTrailingPathDelimiter(CurDir.Path) + SR.Name;
          if (SR.Attr and faDirectory <> 0) then
          begin
            NewDir := TQPScanDir.create(SR.Name, NewName, '');
            ScanList.Add(NewDir);
            DetectForDir(NewDir, CurDir);
            if (ChkSkipNoRoms <> nil) and ChkSkipNoRoms.Checked and
               (not DirTreeHasRomFiles(NewName, NewDir.System)) then
              ScanList.Remove(NewDir)   // frees it
            else
            begin
              ChildNode := Sender.AddChild(Node);
              SetObject(Sender, ChildNode, NewDir);
              Sender.ValidateNode(Node, False);
            end;
          end;
        end;
      until FindNext(SR) <> 0;
      ChildCount := Node.ChildCount;

      // "Skip empty parent folders": a folder without ROM files of its own
      // is not scanned; its only subfolder, or its subfolder "roms", takes
      // its name and its place in QuickPlay (other subfolders stay below it)
      if (ChkSkipEmpty <> nil) and ChkSkipEmpty.Checked and
         (Sender.GetNodeLevel(Node) > 0) and (ChildCount > 0) and
         (not DirHasRomFiles(CurDir.Path, CurDir.System)) then
      begin
        CurDir.SkipScan := True;
        MainNode := nil;
        if ChildCount = 1 then
          MainNode := Sender.GetFirstChild(Node)
        else
        begin
          ChildNode := Sender.GetFirstChild(Node);
          while (ChildNode <> nil) and (MainNode = nil) do
          begin
            ChildDir := TQPScanDir(GetObject(Sender, ChildNode));
            if (ChildDir <> nil) and
               (SameText(ChildDir.OrgName, 'roms') or SameText(ChildDir.OrgName, 'rom')) then
              MainNode := ChildNode;
            ChildNode := Sender.GetNextSibling(ChildNode);
          end;
        end;
        if MainNode <> nil then
        begin
          ChildDir := TQPScanDir(GetObject(Sender, MainNode));
          if ChildDir <> nil then
          begin
            ChildDir.Name := CurDir.Name;
            ChildDir.AsParent := True;
          end;
        end;
      end;

      // finally sort node
      if ChildCount > 0 then
        Sender.Sort(Node, 0, TVirtualStringTree(Sender).Header.SortDirection, False);
    finally
      FindClose(SR);
    end;
  end;
  end;
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.VTscanNewText(Sender: TBaseVirtualTree;
  Node: PVirtualNode; Column: TColumnIndex; NewText: string);

  Procedure RecursiveSetEmu(aNode : PvirtualNode; Emu : String);
  begin
    While aNode <> nil do
    begin
      TQPScanDir(GetObject(Sender, aNode)).Emulator := Emu;
      If Sender.ChildCount[aNode] > 0 then
        RecursiveSetEmu(Sender.GetFirstChild(aNode), Emu);
      aNode := Sender.GetNextSibling(aNode);
    end;//end of WHILE
  end;

  Procedure RecursiveSetSys(aNode : PvirtualNode; Sys, Emu : String);
  begin
    While aNode <> nil do
    begin
      TQPScanDir(GetObject(Sender, aNode)).System := Sys;
      TQPScanDir(GetObject(Sender, aNode)).Emulator := Emu;
      If Sender.ChildCount[aNode] > 0 then
        RecursiveSetSys(Sender.GetFirstChild(aNode), Sys, Emu);
      aNode := Sender.GetNextSibling(aNode);
    end;//end of WHILE
  end;

var
  ScanDir : TQPScanDir;
  i : Integer;
begin

  If (Node = nil) then
    Exit;
  ScanDir := TQPScanDir(GetObject(Sender, Node));
  if ScanDir = nil then
    Exit;

  case Column of
    COL_DIR:
      begin
        NewText := Trim(NewText);
        // no characters that are not allowed in folder names
        for i := 1 to Length(NewText) do
          if CharInSet(NewText[i], ['\', '/', ':', '*', '?', '"', '<', '>', '|']) then
            NewText[i] := '-';
        if NewText <> '' then
          ScanDir.Name := NewText;
      end;

    COL_SYS:
      begin
        ScanDir.System := NewText;
        ScanDir.Emulator := PickEmulator(NewText);
        if ChkSetChild.Checked then
          RecursiveSetSys(Sender.GetFirstChild(Node), ScanDir.System, ScanDir.Emulator);
      end;

    COL_EMU:
      begin
        ScanDir.Emulator := NewText;
        if ChkSetChild.Checked then
          RecursiveSetEmu(Sender.GetFirstChild(Node), NewText);
      end;
  end;
  Sender.Invalidate;

end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.VTscanGetText(Sender: TBaseVirtualTree;
  Node: PVirtualNode; Column: TColumnIndex; TextType: TVSTTextType;
  var CellText: string);
var
  ScanDir : TQPScanDir;
begin
  CellText := '';
  ScanDir := TQPScanDir(GetObject(Sender, Node));
  if ScanDir = nil then
    Exit;
  // static text (toShowStaticText) only in the directory column
  if (TextType <> ttNormal) and (Column <> COL_DIR) then
    Exit;
  Case Column of
  COL_DIR: if TextType = ttNormal then
             CellText := ScanDir.Name
           else
           begin
             // static text behind the name (toShowStaticText): shows renamed folders
             if ScanDir.AsParent then
               CellText := '[replaces parent: ' + ScanDir.OrgName + ']'
             else if (ScanDir.Name <> ScanDir.OrgName) and (Sender.GetNodeLevel(Node) > 0) then
               CellText := '[' + ScanDir.OrgName + ']';
           end;
  COL_EMU: CellText := ScanDir.Emulator;
  COL_SYS: CellText := ScanDir.System;
  COL_GM:  if ScanDir.GoodMerge then
             CellText := 'Yes'
           else
             CellText := 'No';
  end;
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.VTscanChecked(Sender: TBaseVirtualTree;
  Node: PVirtualNode);

  Procedure RecursiveSet(aNode : PvirtualNode; DoAdd : Boolean);
  begin
    While aNode <> nil do
    begin
      if DoAdd then
        Sender.CheckState[aNode] := csCheckedNormal
      else
        Sender.CheckState[aNode] := csUncheckedNormal;

      If Sender.ChildCount[aNode] > 0 then
        RecursiveSet(Sender.GetFirstChild(aNode), DoAdd);
      aNode := Sender.GetNextSibling(aNode);
    end;//end of WHILE
  end;

begin

  // the check box now means: add this folder to QuickPlay
  If (Node <> nil) and ChkSetChild.Checked then
  begin
    Sender.BeginUpdate;
    try
      RecursiveSet(Sender.GetFirstChild(Node), Sender.CheckState[Node] = csCheckedNormal);
    finally
      Sender.EndUpdate;
    end;
  end;
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.VTscanCreateEditor(Sender: TBaseVirtualTree;
  Node: PVirtualNode; Column: TColumnIndex; out EditLink: IVTEditLink);
begin
  case Column of
    COL_DIR: EditLink := TQPVTEdit.Create(qpeEdit);
    COL_SYS: EditLink := TQPVTEdit.Create(qpeComboSys);
    COL_EMU: EditLink := TQPScanEmuEdit.Create(qpeCombo);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.VTscanFreeNode(Sender: TBaseVirtualTree;
  Node: PVirtualNode);
begin
  SetObject(Sender, Node, nil);
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.VTscanGetImageIndex(Sender: TBaseVirtualTree;
  Node: PVirtualNode; Kind: TVTImageKind; Column: TColumnIndex;
  var Ghosted: Boolean; var ImageIndex: Integer);
begin
  If Column = COL_DIR then
    case Kind of
      ikNormal: ImageIndex := 0;
      ikSelected: ImageIndex := 1;
    end;
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.VTscanEditing(Sender: TBaseVirtualTree;
  Node: PVirtualNode; Column: TColumnIndex; var Allowed: Boolean);
begin
  // the root folder keeps its name: it is the folder selected in QuickPlay
  Allowed := (Column = COL_SYS) or (Column = COL_EMU) or
             ((Column = COL_DIR) and (Sender.GetNodeLevel(Node) > 0));
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.VTscanExit(Sender: TObject);
begin
  if VTScan.IsEditing then
    VTScan.EndEditNode;
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.VTscanKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  If (VTScan.FocusedNode <> nil) and (Key = VK_DELETE) then
  Begin

    VTScan.BeginUpdate;

    RemoveNodeAndData(VTScan.FocusedNode);

    VTScan.EndUpdate;

  End
  else if (VTScan.FocusedNode <> nil) and (Key = VK_F2) then
    VTScan.EditNode(VTScan.FocusedNode, COL_DIR);
end;

{-----------------------------------------------------------------------------}

// Left click on a cell: edit it (name, system, emulator) or toggle GoodMerge.
// Right click: popup menu with the rename functions.
procedure TRecursiveFrm.VTscanMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);

  Procedure RecursiveGM(aNode : PvirtualNode; GM : Boolean);
  begin
    While aNode <> nil do
    begin
      TQPScanDir(GetObject(VTscan, aNode)).GoodMerge := GM;
      If VTscan.ChildCount[aNode] > 0 then
        RecursiveGM(VTscan.GetFirstChild(aNode), GM);
      aNode := VTscan.GetNextSibling(aNode);
    end;
  end;

var
  Hit : THitInfo;
  ScanDir : TQPScanDir;
  P : TPoint;
begin
  VTscan.GetHitTestInfoAt(X, Y, True, Hit);
  if Hit.HitNode = nil then
    Exit;

  if Button = mbRight then
  begin
    PopupNode := Hit.HitNode;
    VTscan.FocusedNode := Hit.HitNode;
    VTscan.Selected[Hit.HitNode] := True;
    P := VTscan.ClientToScreen(Point(X, Y));
    MnuScan.Popup(P.X, P.Y);
    Exit;
  end;

  if Button <> mbLeft then
    Exit;
  // check box and expand button keep their normal function
  if (hiOnItemCheckbox in Hit.HitPositions) or (hiOnItemButton in Hit.HitPositions) then
    Exit;

  case Hit.HitColumn of
    COL_GM:
      begin
        ScanDir := TQPScanDir(GetObject(VTscan, Hit.HitNode));
        if ScanDir <> nil then
        begin
          ScanDir.GoodMerge := not ScanDir.GoodMerge;
          if ChkSetChild.Checked then
            RecursiveGM(VTscan.GetFirstChild(Hit.HitNode), ScanDir.GoodMerge);
          VTscan.Invalidate;
        end;
      end;
    COL_DIR, COL_SYS, COL_EMU:
      if (Hit.HitColumn <> COL_DIR) or (hiOnItemLabel in Hit.HitPositions) then
        VTscan.EditNode(Hit.HitNode, Hit.HitColumn);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.MnuScanPopup(Sender: TObject);
var
  Level : Integer;
begin
  if PopupNode = nil then
    Level := -1
  else
    Level := VTscan.GetNodeLevel(PopupNode);
  MnuScan.Items[0].Enabled := Level > 0;    // Rename
  MnuScan.Items[1].Enabled := Level > 1;    // Rename as parent folder (not for the root's children)
  MnuScan.Items[2].Enabled := Level > 0;    // Reset name
end;

procedure TRecursiveFrm.MnuRenameClick(Sender: TObject);
begin
  if PopupNode <> nil then
    VTscan.EditNode(PopupNode, COL_DIR);
end;

procedure TRecursiveFrm.MnuRenameParentClick(Sender: TObject);
var
  ScanDir, ParentDir : TQPScanDir;
begin
  if (PopupNode = nil) or (VTscan.GetNodeLevel(PopupNode) < 2) then
    Exit;
  ScanDir := TQPScanDir(GetObject(VTscan, PopupNode));
  ParentDir := TQPScanDir(GetObject(VTscan, PopupNode.Parent));
  if (ScanDir = nil) or (ParentDir = nil) then
    Exit;
  ScanDir.Name := ParentDir.Name;
  ScanDir.AsParent := True;
  VTscan.Invalidate;
end;

procedure TRecursiveFrm.MnuResetNameClick(Sender: TObject);
var
  ScanDir : TQPScanDir;
begin
  if PopupNode = nil then
    Exit;
  ScanDir := TQPScanDir(GetObject(VTscan, PopupNode));
  if ScanDir = nil then
    Exit;
  ScanDir.Name := ScanDir.OrgName;
  ScanDir.AsParent := False;
  VTscan.Invalidate;
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.RemoveNodeAndData(Node: PVirtualNode);
var
  Child : PVirtualNode;
begin

  ScanList.Remove(GetObject(VTScan, Node));

  If VTScan.ChildCount[Node] > 0 then
  Begin

    Child := VTScan.GetFirstChild(Node);
    While Child <> nil do
    Begin
      RemoveNodeAndData(Child);
      Child := VTScan.GetNextSibling(Child);
    End;

  end;

  if PopupNode = Node then
    PopupNode := nil;
  VTScan.DeleteNode(Node);
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.VTscanBeforeCellPaint(Sender: TBaseVirtualTree; TargetCanvas: TCanvas;
  Node: PVirtualNode; Column: TColumnIndex;  CellPaintMode: TVTCellPaintMode; CellRect: TRect);
begin
  // the cells used to be painted as combo boxes here; the columns are now
  // edited by clicking on them, so nothing to paint.
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.VTscanFocusChanged(Sender: TBaseVirtualTree;
  Node: PVirtualNode; Column: TColumnIndex);
begin
  // no longer used (see VTscanMouseUp); kept because the .dfm refers to it
end;

{-----------------------------------------------------------------------------}

// True if the folder itself (not its subfolders) holds files with the
// extensions of the system (all known extensions without a system).
function TRecursiveFrm.DirHasRomFiles(const Dir, ASystem : String) : Boolean;
var
  Filter, E : String;
  Exts : TStringList;
  SR : TSearchRec;
  i : Integer;
begin
  Result := False;
  if SystemHasFileExts(ASystem) then
    Filter := uEmuUtils.FileExtsForSystem(ASystem)
  else
  begin
    if FAllExts = '' then
      FAllExts := AllKnownFileExts;
    Filter := FAllExts;
  end;

  Exts := TStringList.Create;
  try
    Exts.Delimiter := ';';
    Exts.StrictDelimiter := True;
    Exts.DelimitedText := LowerCase(Filter);
    for i := 0 to Exts.Count-1 do
      Exts[i] := Trim(Exts[i]);
    Exts.Sorted := True;
    Exts.CaseSensitive := False;

    if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.*', faAnyFile, SR) = 0 then
    begin
      try
        repeat
          if (SR.Attr and faDirectory) = 0 then
          begin
            E := '*' + LowerCase(ExtractFileExt(SR.Name));
            if (E <> '*') and (Exts.IndexOf(E) <> -1) then
            begin
              Result := True;
              Break;
            end;
          end;
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
    end;
  finally
    FreeAndNil(Exts);
  end;
end;

{-----------------------------------------------------------------------------}

// True if the folder or one of its subfolders holds ROM files.  A subfolder
// has its own system, or the one of its parent (as in DetectForDir).
function TRecursiveFrm.DirTreeHasRomFiles(const Dir, ASystem : String) : Boolean;
var
  SR : TSearchRec;
  SubSys : String;
begin
  Result := DirHasRomFiles(Dir, ASystem);
  if Result then
    Exit;
  if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.*', faDirectory, SR) = 0 then
  try
    repeat
      if (SR.Attr and faDirectory <> 0) and (SR.Name <> '.') and (SR.Name <> '..') then
      begin
        SubSys := DetectSystem(SR.Name);
        if SubSys = '' then
          SubSys := ASystem;
        if DirTreeHasRomFiles(IncludeTrailingPathDelimiter(Dir) + SR.Name, SubSys) then
        begin
          Result := True;
          Break;
        end;
      end;
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.ChkSkipEmptyClick(Sender: TObject);
begin
  // the tree is built with this option: build it again
  if DirectoryExists(TxtDir.Text) then
    InitiateTree(TxtDir.Text);
end;

{-----------------------------------------------------------------------------}

// Relative path of a node in QuickPlay, built from the (possibly renamed)
// names.  "Rename as parent folder" puts the node in place of its parent.
function TRecursiveFrm.QPRelPath(Node : PVirtualNode) : String;
var
  ParentRel : String;
  ScanDir : TQPScanDir;
begin
  Result := '';
  if (Node = nil) or (VTscan.GetNodeLevel(Node) = 0) then
    Exit;
  ScanDir := TQPScanDir(GetObject(VTscan, Node));
  ParentRel := QPRelPath(Node.Parent);
  if ScanDir.AsParent then
    ParentRel := ExtractFilePath(ExcludeTrailingPathDelimiter(ParentRel));
  if ParentRel = '' then
    Result := ScanDir.Name
  else
    Result := IncludeTrailingPathDelimiter(ParentRel) + ScanDir.Name;
end;

{-----------------------------------------------------------------------------}

// True if SystemFileExts.ini has a section with file extensions for the system
function TRecursiveFrm.SystemHasFileExts(const ASystem : String) : Boolean;
var
  Ini : TMemIniFile;
begin
  Result := False;
  if (ASystem = '') or not FileExists(MainFrm.Settings.Paths.SysFileExtFile) then
    Exit;
  Ini := TMemIniFile.Create(MainFrm.Settings.Paths.SysFileExtFile);
  try
    Result := Ini.SectionExists(ASystem);
  finally
    FreeAndNil(Ini);
  end;
end;

{-----------------------------------------------------------------------------}

// archives plus the extensions of all systems in SystemFileExts.ini
function TRecursiveFrm.AllKnownFileExts : String;
var
  Ini : TMemIniFile;
  Sections, Values, Exts : TStringList;
  s, v : Integer;
  Ext : String;
begin
  Result := uQPCompObj.Compression.SupportedFileExtsForFind;
  if not FileExists(MainFrm.Settings.Paths.SysFileExtFile) then
    Exit;
  Ini := TMemIniFile.Create(MainFrm.Settings.Paths.SysFileExtFile);
  Sections := TStringList.Create;
  Values := TStringList.Create;
  Exts := TStringList.Create;
  try
    Exts.Sorted := True;
    Exts.Duplicates := dupIgnore;
    Exts.CaseSensitive := False;
    Ini.ReadSections(Sections);
    for s := 0 to Sections.Count-1 do
    begin
      Ini.ReadSection(Sections[s], Values);
      for v := 0 to Values.Count-1 do
        if not AnsiSameText(Values[v], 'addCompression') then
        begin
          Ext := Trim(Ini.ReadString(Sections[s], Values[v], ''));
          if Ext <> '' then
            Exts.Add(Ext);
        end;
    end;
    for s := 0 to Exts.Count-1 do
      Result := Result + Exts[s] + ';';
  finally
    FreeAndNil(Exts);
    FreeAndNil(Values);
    FreeAndNil(Sections);
    FreeAndNil(Ini);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.BtnOKClick(Sender: TObject);
var
  Ini : TMemIniFile;
  SavePath, BasePath : String;
  TmpList : TQPROMlist;
  OldCursor : TCursor;
  FFilter : String;
  AllExts : String;
  ForSys : String;
  FilterSave : TMemoryStream;
  FilterA : AnsiString;
  Node : PVirtualNode;
  ScanDir : TQPScanDir;
  UsedPaths : TStringList;
  n, EmuIdx : Integer;
begin

  //time to do all the hard work.
  //only the checked folders are added to QuickPlay.

  If ScanList.Count > 0 then
  Begin

    //the scanlist is not empty so begin
    //change the screen cursor
    OldCursor := Screen.Cursor;
    Screen.Cursor := crHourGlass;
    //use a try here so we can reset the cursor IF there is a problem
    try

    //ensure we got a valid directory to work with.
    If RootDir = '' then
      exit;

    //now set up the progress bar
    ProgScan.Position := 0;
    ProgScan.Max := ScanList.Count;
    AllExts := '';

    UsedPaths := TStringList.Create;
    TmpList := TQPROMlist.Create(MainFrm.Settings.AllowWrite);
    Try
      UsedPaths.CaseSensitive := False;

      Node := VTscan.GetFirst;
      while Node <> nil do
      begin
        ScanDir := TQPScanDir(GetObject(VTscan, Node));

        if (ScanDir <> nil) and (VTscan.CheckState[Node] = csCheckedNormal) and
           (not ScanDir.SkipScan) then
        begin

          //the directory for the new data file, from the names in QuickPlay
          BasePath := IncludeTrailingPathDelimiter(RootDir) + QPRelPath(Node);
          SavePath := BasePath;
          //two folders with the same name in QuickPlay: number the second one
          n := 2;
          while UsedPaths.IndexOf(ExcludeTrailingPathDelimiter(SavePath)) <> -1 do
          begin
            SavePath := ExcludeTrailingPathDelimiter(BasePath) + ' (' + IntToStr(n) + ')';
            Inc(n);
          end;
          UsedPaths.Add(ExcludeTrailingPathDelimiter(SavePath));

          //create the directory and the (unchecked) parent folders.
          If not DirectoryExists(SavePath) then
            ForceDirectories(SavePath);

          //works out the filter: extensions of the system, without a system
          //the extensions of all systems (before only archives were found)
          ForSys := ScanDir.System;
          if (ForSys = '') and (ScanDir.Emulator <> '') then
          begin
            EmuIdx := MainFrm.EmuList.IndexOfName(ScanDir.Emulator);
            if EmuIdx <> -1 then
              ForSys := MainFrm.EmuList[EmuIdx].System;
          end;

          FFilter := '';
          // without an own section FileExtsForSystem would only give archives
          if SystemHasFileExts(ForSys) then
            FFilter := uEmuUtils.FileExtsForSystem(ForSys);
          if FFilter = '' then
          begin
            if AllExts = '' then
              AllExts := AllKnownFileExts;
            FFilter := AllExts;
          end;

          TmpList.FileName := includeTrailingPathDelimiter(SavePath)+DefaultFileName;
          TmpList.AddFromDirs(ScanDir.Path, FFilter, False, False,
                              ScanDir.Emulator, '', lmNone, False);

          TmpList.Clear;

          Ini := TMemIniFile.Create(includeTrailingPathDelimiter(SavePath)+'folders.ini');
          try

            //now set up the directory mirroring if required.
            if ChkAutoMirror.Checked then
            begin

              Ini.Clear;
              Ini.WriteBool('Mirror', 'ChkMirror', true);
              Ini.WriteString('Mirror', 'TxtDir', ScanDir.Path);
              Ini.WriteString('Mirror', 'CmbEmu', ScanDir.Emulator);
              //save what is in FFilter into a stream and then dump into registry.
              FilterSave := TMemoryStream.Create;
              try
                JCLStrings.StrReplace(FFilter, ';', #13#10, [rfIgnoreCase, rfReplaceAll]);
                //stored as ANSI text, like the folder options dialog reads/writes it
                FilterA := AnsiString(FFilter);
                if Length(FilterA) > 0 then
                  FilterSave.WriteBuffer(FilterA[1], Length(FilterA));
                FilterSave.Position := 0;
                Ini.WriteBinaryStream('Mirror', 'LstFilter', FilterSave);
              finally
                FreeAndNil(FilterSave);
              end;

              if MainFrm.Settings.AllowWrite then
                Ini.UpdateFile;

            end;  //end of Directory Mirror setup.

            if ScanDir.GoodMerge then
            begin
              //GoodMerge Compatibility setting
              Ini.WriteBool('GoodMerge', 'GoodMergeCompat', true);
              Ini.WriteString('GoodMerge', 'pref1', '(U)');
              Ini.WriteString('GoodMerge', 'pref2', '(E)');
              Ini.WriteString('GoodMerge', 'pref3', '(J)');
              if MainFrm.Settings.AllowWrite then
                Ini.UpdateFile;
            end;

          Finally
            FreeAndNil(Ini);
          end;

        end; //end of IF checked

        //step the progress bar
        ProgScan.StepIt;
        Node := VTscan.GetNext(Node);
      end; //end of WHILE through the tree.

    Finally
      FreeAndNil(TmpList);
      FreeAndNil(UsedPaths);
    end;

    //restore the cursor
    Finally
      Screen.Cursor := OldCursor;
    end;

  End; //end of IF scanlist.count <> 0

end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.TxtDirAfterDialog(Sender: TObject;
  var Name: String; var Action: Boolean);
begin
  if Action then
    Self.InitiateTree(Name);
end;

{-----------------------------------------------------------------------------}

procedure TRecursiveFrm.TxtDirKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if (Key = VK_RETURN) and (DirectoryExists(TxtDir.Text)) then
    InitiateTree(TxtDir.Text);
end;

{-----------------------------------------------------------------------------}

end.
