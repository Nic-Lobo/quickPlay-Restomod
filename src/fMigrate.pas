unit fMigrate;

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms,
  Dialogs, StdCtrls, ComCtrls, Contnrs, FindFile, VirtualTrees, VirtualTrees.Types,
  IniFiles, fJWinFontForm;

type

  TQPArea = (TaROM, TaEmu, TaFav, TaMirror, TaMedia, TaFolderOpts, TaIPS);

  TQPProblem = class
  Private
    FProbDir : String;
    FFixDir : String;
    FArea : TQPArea;
  public
    Property ProbDir : String Read FProbDir Write FProbDir;
    Property FixDir : String Read FFixDir Write FFixDir;
    Property Area : TQPArea Read FArea Write FArea;
    Constructor create(Area : TQPArea; ProbDir, FixDir : String);
  end;

  TQPProbList = class(TObjectList)
  protected
    function GetItem(Index: Integer): TQPProblem;
    procedure SetItem(Index: Integer; AObject: TQPProblem);
    function GetROMCount():Integer;
    function GetEmuCount():Integer;
    function GetFavCount():Integer;
    function GetFolderOptCount():Integer;
    function GetMediaCount():Integer;
    function GetMirrorCount():Integer;
    function GetIPSCount: Integer;
  public
    property Items[Index: Integer]: TQPProblem read GetItem write SetItem; default;
    Property ROMcount : Integer Read GetROMCount;
    Property EmuCount : Integer Read GetEmuCount;
    Property FavCount : Integer Read GetFavCount;
    Property FolderOptCount : Integer read GetFolderOptCount;
    Property MirrorCount : Integer Read GetMirrorCount;
    Property MediaCount : Integer Read GetMediaCount;
    Property IPSCount : Integer read GetIPSCount;
  end;

  TFrmMigrate = class(TJWinFontForm)
    PCMigrate: TPageControl;
    TabWelcome: TTabSheet;
    TabResults: TTabSheet;
    lblWelcome: TLabel;
    lblDescription: TLabel;
    BtnScan: TButton;
    BtnCancel: TButton;
    VTMigrate: TVirtualStringTree;
    BtnOK: TButton;
    procedure VTMigrateInitNode(Sender: TBaseVirtualTree; ParentNode,
      Node: PVirtualNode; var InitialStates: TVirtualNodeInitStates);
    procedure VTMigratePaintText(Sender: TBaseVirtualTree;
      const TargetCanvas: TCanvas; Node: PVirtualNode; Column: TColumnIndex;
      TextType: TVSTTextType);
    procedure FormCreate(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure BtnScanClick(Sender: TObject);
    procedure VTMigrateGetText(Sender: TBaseVirtualTree;
      Node: PVirtualNode; Column: TColumnIndex; TextType: TVSTTextType;
      var CellText: string);
    procedure VTMigrateGetImageIndex(Sender: TBaseVirtualTree;
      Node: PVirtualNode; Kind: TVTImageKind; Column: TColumnIndex;
      var Ghosted: Boolean; var ImageIndex: Integer);
    procedure VTMigrateChange(Sender: TBaseVirtualTree;
      Node: PVirtualNode);
    procedure VTMigrateEditing(Sender: TBaseVirtualTree;
      Node: PVirtualNode; Column: TColumnIndex; var Allowed: Boolean);
    procedure VTMigrateNewText(Sender: TBaseVirtualTree;
      Node: PVirtualNode; Column: TColumnIndex; NewText: string);
    procedure BtnOKClick(Sender: TObject);
    procedure VTMigrateFreeNode(Sender: TBaseVirtualTree;
      Node: PVirtualNode);
    procedure VTMigrateExit(Sender: TObject);
  private
    { Private declarations }
    _Cached : Integer;
    ProbList : TQPProbList;
    //relative / full paths (made in CreateRelPathControls, not in the .dfm)
    BtnRelative, BtnAbsolute : TButton;
    LblRelative : TLabel;
    procedure CreateRelPathControls();
    procedure ShowRelPathState();
    procedure BtnRelPathClick(Sender: TObject);
    procedure ConvertAllPaths(Fixed : TStrings);
    procedure FixIPSPaths;

    procedure FixEmuPaths();
    procedure FixFavPaths();
    procedure FixFolOptPaths();
    procedure FixMediaPaths();
    procedure FixROMPaths();

    Function GetFixedString(inStr : String; ForType : TQPArea) : String;

    Procedure PathsToProblems(Paths : TStringList; PType : TQPArea);
    Procedure SetupTree();
  public
    { Public declarations }
  end;

implementation

uses fMain, uRom, JclFileUtils, StrUtils,
  uJVirtualTree, JCLStrings, uRomList, uRomUtils, uQPConst, uQPVTEditor, uJFile,
  uMediaSystemClass, uRelPath;

{$R *.dfm}

{-----------------------------------------------------------------------------}
{TQPProblem}
{-----------------------------------------------------------------------------}

Constructor TQPProblem.create(Area : TQPArea; ProbDir, FixDir : String);
begin
  FArea := Area;
  FProbDir := ProbDir;
  FFixDir := FixDir;
end;

{-----------------------------------------------------------------------------}
{TQPProbList}
{-----------------------------------------------------------------------------}

function TQPProbList.GetItem(Index: Integer): TQPProblem;
begin
  Result := TQPProblem(inherited Items[Index]);
end;

procedure TQPProbList.SetItem(Index: Integer; AObject: TQPProblem);
begin
  inherited Items[Index] := AObject;
end;

function TQPProbList.GetIPSCount: Integer;
var
  i : Integer;
begin
  Result := 0;
  For i := 0 to Count-1 do
    if Items[i].Area = taIPS then
      inc(Result);
end;

function TQPProbList.GetROMCount():Integer;
var
  i : Integer;
begin
  Result := 0;
  For i := 0 to Count-1 do
    if Items[i].Area = TaROM then
      inc(Result);
end;

function TQPProbList.GetEmuCount():Integer;
var
  i : Integer;
begin
  Result := 0;
  For i := 0 to Count-1 do
    if Items[i].Area = TaEmu then
      inc(Result);
end;

function TQPProbList.GetFavCount():Integer;
var
  i : Integer;
begin
  Result := 0;
  For i := 0 to Count-1 do
    if Items[i].Area = TaFav then
      inc(Result);
end;

function TQPProbList.GetMirrorCount():Integer;
var
  i : Integer;
begin
  Result := 0;
  For i := 0 to Count-1 do
    if Items[i].Area = TaMirror then
      inc(Result);
end;

function TQPProbList.GetMediaCount():Integer;
var
  i : Integer;
begin
  Result := 0;
  For i := 0 to Count-1 do
    if Items[i].Area = TaMedia then
      inc(Result);
end;

function TQPProbList.GetFolderOptCount():Integer;
var
  i : Integer;
begin
  Result := 0;
  For i := 0 to Count-1 do
    if Items[i].Area = TaFolderOpts then
      inc(Result);
end;

{-----------------------------------------------------------------------------}
{TFrmMigrate}
{-----------------------------------------------------------------------------}

{-----------------------------------------------------------------------------
  Cached variable explanation..

  Ok the cached variable.  Basically it CAN save us looping through all the problems,
  it works like this..  on the first run, all the problems are looped through to find
  the current path we want to modify.  the cached variable holds the result from this
  loop - in the hope that we can just use the same 'answer'.
-----------------------------------------------------------------------------}

Function TFrmMigrate.GetFixedString(inStr : String; ForType : TQPArea) : String;
var
  f : Integer;
begin
  //no problem fits: the path stays as it is.  (Without this the result was
  //undefined - the path of the entry before, or empty.)
  Result := inStr;

  //check to see if we can use the cached value.
  if (_cached > -1) and (AnsiContainsText(inStr, Problist[_cached].ProbDir)) then
  begin
    //change the path.
    Result := AnsiReplaceText(inStr, Problist[_cached].ProbDir, Problist[_cached].FixDir);
  end
  else
  For f := 0 to ProbList.Count-1 do
    if (Problist[f].Area = ForType) and (AnsiContainsText(inStr, Problist[f].ProbDir)) then
    begin
      //change the path
      Result := AnsiReplaceText(inStr, Problist[f].ProbDir, Problist[f].FixDir);
      _cached := f;
      break;
    end;

end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.FixEmuPaths();
var
  i : Integer;
begin
  //fix any emulators problems
  If Problist.EmuCount > 0 then
  begin

    With MainFrm do
    begin
      _Cached := -1;
      For i := 0 to EmuList.Count-1 do
        EmuList[i].Path := GetFixedString(EmuList[i].Path, taEmu);

      EmuList.SaveToFile(); //save the changes

    end;//end of with MainFrms.emulators

  end; // end check that there are emulators to fix.
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.FixFavPaths();
var
  i : Integer;
begin
  //fix any fav problems
  If ProbList.FavCount > 0 then
  begin

    With MainFrm do
    begin

      _Cached := -1;
      For i := 0 to FavList.Count-1 do
        FavList[i].Path := GetFixedString(FavList[i].Path, taFav);

      //save the changes to disk.
      FavList.SaveToFile();

    end;//end of WITH MainFrm.favourites

  end;  //end of check that there are favourites to fix.
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.FixFolOptPaths();
var
  i, e : Integer;
  Find : ThhFindFile;
  ini : TMemIniFile;
  TmpString : String;
begin
  //check if there any FOLDER OPTs OR mirror paths to fix.
  If (Problist.GetFolderOptCount > 0) or (ProbList.GetMirrorCount > 0) then
  begin

    Find := ThhFindFile.Create(Self);
    Try
      //set up the search parameters
      Find.Directory := MainFrm.Settings.Paths.ROMsDir;
      Find.Recurse := True;
      Find.Filter := 'folders.ini';

      //start the search
      Find.Execute;

      For i := 0 to Find.TotalFile-1 do
      begin

        Ini := TMemIniFile.Create(Find.Files[i]);
        try
          //sort out all the mirror parts first
          For e := 0 to ProbList.Count-1 do
          begin

              //if this problem is a mirror deal with it!
            If (ProbList[e].Area = TaMirror) and
               (Ini.ValueExists('Mirror', 'TxtDir')) and
               (AnsiContainsText(LoadPathList(Ini.ReadString('Mirror', 'TxtDir',''), ';'), Problist[e].ProbDir)) then
            begin
              TmpString := AnsiReplaceText(LoadPathList(Ini.ReadString('Mirror', 'TxtDir',''), ';'), Problist[e].ProbDir, Problist[e].FixDir);
              Ini.WriteString('Mirror', 'TxtDir', StorePathList(TmpString, ';'));
            end;

            //if this problem is a Folderopts DEAL with it!
            If (ProbList[e].Area = taFolderOpts) then
            begin

              //see if we need to change the Background path first.
              If (Ini.ValueExists('BkGround', 'TxtBKPath')) and
                 (AnsiContainsText(LoadPath(Ini.ReadString('BkGround', 'TxtBKPath','')), Problist[e].ProbDir)) then
              begin
                TmpString := AnsiReplaceText(LoadPath(Ini.ReadString('BkGround', 'TxtBKPath','')), Problist[e].ProbDir, Problist[e].FixDir);
                Ini.WriteString('BkGround', 'TxtBKPath', StorePath(TmpString));
              end;

              //see if we need to change the Real Icon path.
              If (Ini.ValueExists('RealIcon', 'Directory')) and
                 (AnsiContainsText(LoadPath(Ini.ReadString('RealIcon', 'Directory','')), Problist[e].ProbDir)) then
              begin
                TmpString := AnsiReplaceText(LoadPath(Ini.ReadString('RealIcon', 'Directory','')), Problist[e].ProbDir, Problist[e].FixDir);
                Ini.WriteString('RealIcon', 'Directory', StorePath(TmpString));
              end;

            end;

          end; //end of sorting out the mirror parts.

          //remember we need to update the inifile as this is a MEM one.
          Ini.UpdateFile;

        finally
          FreeAndNil(Ini);
        end;

      end; //end of Find file for loop

    Finally
      FreeAndNil(Find);
    end;

  end; //end of check that there are folder options/mirrors to fix.

end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.FixMediaPaths();
var
  i, ix, e : Integer;
  Sys : TJMediaSystem;
begin
  if ProbList.MediaCount > 0 then
  begin
    With MainFrm do
    begin

      //first off fix the emulator media paths.

      _Cached := -1;
      For i := 0 to EmuList.Count-1 do
        EmuList[i].ExeImage := GetFixedString(EmuList[i].ExeImage, taMedia);

      EmuList.SaveToFile(); //save the changes

      _Cached := -1;
      //now fix the tools media paths.
      For i := 0 to ToolList.Count-1 do
        ToolList[i].ExeImage := GetFixedString(ToolList[i].ExeImage, taMedia);
      ToolList.SaveToFile();

      _Cached := -1;
      //and now fix the actual media object paths.
      for i := 0 to MediaSearchObj.SystemCount-1 do
      begin
        Sys := MediaSearchObj.Systems[i];
        if Sys.SystemImage <> '' then
          Sys.SystemImage := GetFixedString(Sys.SystemImage, taMedia);

        for ix := 0 to sys.TabCount-1 do
          for e := 0 to sys.Tabs[ix].Paths.Count-1 do
            sys.Tabs[ix].Paths[e] := GetFixedString(sys.Tabs[ix].Paths[e], taMedia);

      end;
      MediaSearchObj.SaveSystems();

    end;//end of with MainFrm

  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.FixIPSPaths();
var
  i, e, f : Integer;
  TmpROMs : TQPROMList;
  RomFiles : TStringList;
begin
  If ProbList.IPSCount > 0 then
  begin
    //first we will fix the ROMs
    RomFiles := TStringList.Create;
    Try

      //set up our find object to get all the ROMs data files.
      uROMUtils.GetAllROMFiles(RomFiles);

      //create our temporary ROMs list, we will need it!
      TmpROMs := TQPROMlist.Create(MainFrm.Settings.AllowWrite);
      Try

        //begin looping through all the rom files.
        For i := 0 to RomFiles.Count-1 do
        begin

          //load this file into the tmproms objectlist.
          TmpROMS.LoadFromFile(RomFiles[i]);
          _Cached := -1;
          
          //now loop through each of the roms to get our list of incorrect paths.
          For e := 0 to TmpROMS.Count-1 do
          begin
            for f := 0 to TmpROMS[e].IPSCount - 1 do
              TmpROMS[e].IPS[f].IPSpath := GetFixedString(TmpROMS[e].IPS[f].IPSpath, taIPS);
          end;

          TmpRoms.FileName := RomFiles[i];
          TmpROMS.SaveToFile(); //save the changes to disk.

        end; //end of loop through all files.

      //free the tmproms romlist object.
      Finally
        FreeAndNil(TmpROMs);
      end;

    //free the find object.
    Finally
      FreeAndNil(RomFiles);
    end;

  end; //end of IPSCount check.
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.FixROMPaths();
var
  i, e : Integer;
  TmpROMs : TQPROMList;
  RomFiles : TStringList;
begin
  If ProbList.ROMcount > 0 then
  begin
    //first we will fix the ROMs
    RomFiles := TStringList.Create;
    Try

      //set up our find object to get all the ROMs data files.
      uROMUtils.GetAllROMFiles(RomFiles);

      //create our temporary ROMs list, we will need it!
      TmpROMs := TQPROMlist.Create(MainFrm.Settings.AllowWrite);
      Try

        //begin looping through all the rom files.
        For i := 0 to RomFiles.Count-1 do
        begin

          //load this file into the tmproms objectlist.
          TmpROMS.LoadFromFile(RomFiles[i]);
          _Cached := -1;
          
          //now loop through each of the roms to get our list of incorrect paths.
          For e := 0 to TmpROMS.Count-1 do
            TmpROMS[e].Path := GetFixedString(TmpROMS[e].Path, taROM);

          TmpRoms.FileName := RomFiles[i];
          TmpROMS.SaveToFile(); //save the changes to disk.

        end; //end of loop through all files.

      //free the tmproms romlist object.
      Finally
        FreeAndNil(TmpROMs);
      end;

    //free the find object.
    Finally
      FreeAndNil(RomFiles);
    end;

  end; //end of ROMcount check.
end;

{-----------------------------------------------------------------------------}

//Length of the start that both paths have in common, up to the last '\' or ':'.
//Does the same as PathCommonPrefix of the JCL, but that one reads one character
//behind the end of the shorter path: a range check error if the JCL is compiled
//with range checking, as QuickPlay is.
function CommonPathLength(const Path1, Path2 : String) : Integer;
var
  i, MinLen, LastSep : Integer;
begin
  MinLen := Length(Path1);
  if Length(Path2) < MinLen then
    MinLen := Length(Path2);

  Result := 0;
  LastSep := 0;
  for i := 1 to MinLen do
  begin
    if Path1[i] <> Path2[i] then
    begin
      Result := LastSep;
      Exit;
    end;
    Result := i;
    if (Path1[i] = '\') or (Path1[i] = ':') then
      LastSep := i;
  end;
end;

{-----------------------------------------------------------------------------}

//Give a list of paths, this function loops through the paths, pulls out the
//common paths and adds only those common paths to the internet problem list.

Procedure TFrmMigrate.PathsToProblems(Paths : TStringList; PType : TQPArea);
var
  Tmp : TStringList;
  TempDir : String;
  I, e, SamePos : Integer;
begin
  //now we need our second stringlist to hold common paths.
  Tmp := TStringList.Create;
  Try
    //set it up to ignore duplicate entries.
    Tmp.Sorted := True;
    Tmp.Duplicates := dupIgnore;

    //loop through all the paths found in the roms.
    For i := 0 to Paths.Count-1 do
    begin

      //first check that this isnt blank
      If Paths[i] = '' then
        continue;

      //set the tempdir variable equal to the current path.
      TempDir := Paths[i];

      //now loop through all the paths (again)
      For e := 0 to Paths.Count-1 do
      begin
        //we are trying to find the common start between our variable
        //and each entry in the paths stringlist.
        SamePos := CommonPathLength(TempDir, Paths[e]);
        //if there is a match then overwrite the temp variable with this match.
        If SamePos > 3 then
          TempDir := Copy(TempDir, 0, SamePos);

      end; //end of for loop

      //finally add the tempdir variable to our tmp stringlist.
      Tmp.Add(TempDir);

    end;

    //now loop through each entry in the tmp stringlist and create object.
    For i := 0 to Tmp.Count-1 do
      ProbList.Add(TQPProblem.create(PType, Tmp[i], Tmp[i]));

  Finally
    FreeAndNil(Tmp);
  end;
end;

{-----------------------------------------------------------------------------}

Procedure TFrmMigrate.SetupTree();
var
  Rnode, FNode, ENode, MirNode, MedNode, FolNode, CNode, IPSNode : PVirtualNode;
  I : Integer;
begin
  VTMigrate.BeginUpdate;

  VTMigrate.RootNodeCount := 7;
  //the ROM node is the first
  RNode := VTMigrate.GetFirst;
  //second is the Favourites
  FNode := VTMigrate.GetNext(RNode);
  //Emulators is next
  ENode := VTMigrate.GetNext(FNode);
  // Folder Options are next
  FolNode := VTMigrate.GetNext(Enode);
  //Media is Next
  MedNode := VTMigrate.GetNext(FolNode);
  //Mirrors are last
  MirNode := VTMigrate.GetNext(MedNode);
  //IPS Paths are last.
  IPSNode := VTMigrate.GetNext(mirNode);

  For i := 0 to Problist.Count-1 do
  begin

    case Problist[i].Area of
      TaROM    : CNode := VTMigrate.AddChild(RNode);
      TaFav    : CNode := VTMigrate.AddChild(FNode);
      TaEmu    : CNode := VTMigrate.AddChild(ENode);
      TaFolderOpts : CNode := VTMigrate.AddChild(FolNode);
      TaMedia  : CNode := VTMigrate.AddChild(MedNode);
      TaMirror : CNode := VTMigrate.AddChild(MirNode);
      taIPS    : CNode := VTMigrate.AddChild(IPSNode);
    else
      Cnode := nil;
    end;

    if CNode <> nil then
      SetObject(VTMigrate, CNode, Problist[i]);
  end;

  VTMigrate.FullExpand();

  VTMigrate.EndUpdate;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.FormCreate(Sender: TObject);
begin
  //create the objectlist for storing 'problems'
  ProbList := TQPProbList.Create(True);
  _Cached := -1;
  //set the node data size fo the virtual tree
  VTMigrate.NodeDataSize := SizeOf(Pointer);

  //set up the page control.
  TabWelcome.TabVisible := False;
  TabResults.TabVisible := False;

  PCMigrate.ActivePage := TabWelcome;

  CreateRelPathControls();
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.CreateRelPathControls();

  function MakeBtn(const aCaption, aHint : String; aLeft : Integer) : TButton;
  begin
    Result := TButton.Create(Self);
    Result.Parent := TabWelcome;
    Result.Left := aLeft;
    Result.Top := BtnScan.Top + BtnScan.Height + (BtnScan.Height div 3);
    Result.Width := BtnScan.Width * 3 div 2;
    Result.Height := BtnScan.Height;
    Result.Caption := aCaption;
    Result.Hint := aHint;
    Result.ShowHint := True;
    Result.OnClick := BtnRelPathClick;
  end;

begin
  BtnRelative := MakeBtn('Make all paths relative',
    'For a portable installation, eg on a USB stick: QuickPlay, emulators,' + #13#10 +
    'ROMs and media can be moved together and still find each other.',
    lblDescription.Left);
  BtnAbsolute := MakeBtn('Make all paths absolute',
    'Save full paths with drive letter (the normal setting).',
    BtnRelative.Left + BtnRelative.Width + (BtnScan.Height div 3));

  LblRelative := TLabel.Create(Self);
  LblRelative.Parent := TabWelcome;
  LblRelative.Left := BtnAbsolute.Left + BtnAbsolute.Width + (BtnScan.Height div 2);
  LblRelative.Top := BtnAbsolute.Top + (BtnScan.Height div 5);
  ShowRelPathState();
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.ShowRelPathState();
begin
  if StoreRelative then
    LblRelative.Caption := 'Paths are saved as: relative'
  else
    LblRelative.Caption := 'Paths are saved as: absolute';
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.BtnRelPathClick(Sender: TObject);
const
  MaxLines = 15;
var
  ToRelative : Boolean;
  OldCursor : TCursor;
  Fixed : TStringList;
  Msg : String;
  i : Integer;
begin
  if not MainFrm.Settings.AllowWrite then
  begin
    MessageDlg(QP_DRIVE_READ_ONLY, mtWarning, [mbOK], 0);
    Exit;
  end;

  ToRelative := (Sender = BtnRelative);
  if ToRelative then
    Msg := 'Save all paths relative to the QuickPlay folder?' + #13#10#13#10 +
      'Other versions of QuickPlay can''t read these files.'
  else
    Msg := 'Save all paths as full paths again?';
  if MessageDlg(Msg + #13#10#13#10 +
       'All ROM lists and settings are rewritten now. Please make a backup of ' +
       'the folders "data" and "dats" first.', mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;

  Fixed := TStringList.Create;
  try
    OldCursor := Screen.Cursor;
    Screen.Cursor := crHourGlass;
    try
      StoreRelative := ToRelative;
      ConvertAllPaths(Fixed);
    finally
      Screen.Cursor := OldCursor;
      ShowRelPathState();
    end;

    Msg := 'All paths are converted.';
    if ToRelative and (Fixed.Count > 0) then
    begin
      Msg := Msg + #13#10#13#10 + 'These still have a fixed drive:' + #13#10;
      for i := 0 to Fixed.Count-1 do
        if i < MaxLines then
          Msg := Msg + #13#10 + Fixed[i];
      if Fixed.Count > MaxLines then
        Msg := Msg + #13#10 + Format('... and %d more', [Fixed.Count - MaxLines]);
      Msg := Msg + #13#10#13#10 +
        'Files on another drive can''t be relative. In parameters use %QPDIR% ' +
        '(the QuickPlay folder), eg %QPDIR%..\..\emulators\cores.';
    end;
    MessageDlg(Msg, mtInformation, [mbOK], 0);
  finally
    FreeAndNil(Fixed);
  end;
end;

{-----------------------------------------------------------------------------}

//Loads and saves everything that holds paths: saving writes them the way
//StoreRelative says. Fixed gets a line for all that still has a fixed drive.
procedure TFrmMigrate.ConvertAllPaths(Fixed : TStrings);

  //a path on another drive, or text (parameters, commands) with a drive letter
  procedure Check(const What, Value : String; IsPath : Boolean = True);
  begin
    if (IsPath and IsOnOtherDrive(Value)) or
       ((not IsPath) and (Pos(':\', Value) > 0)) then
      if Fixed.IndexOf(What) = -1 then
        Fixed.Add(What);
  end;

  //True if the value has changed
  function ConvertKey(Ini : TMemIniFile; const FileName, Section, Key : String) : Boolean;
  var
    Old, New : String;
  begin
    Old := Ini.ReadString(Section, Key, '');
    New := LoadPathList(Old, ';');
    Check('Folder options: ' + ExtractFilePath(FileName), New);
    New := StorePathList(New, ';');
    Result := New <> Old;
    if Result then
      Ini.WriteString(Section, Key, New);
  end;

var
  Files : TStringList;
  Find : ThhFindFile;
  TmpROMs : TQPROMList;
  Ini : TMemIniFile;
  Sys : TJMediaSystem;
  i, e, f : Integer;
  What : String;
  Changed : Boolean;
begin
  //ROM lists
  Files := TStringList.Create;
  TmpROMs := TQPROMlist.Create(True);
  try
    uROMUtils.GetAllROMFiles(Files);
    for i := 0 to Files.Count-1 do
    begin
      TmpROMs.LoadFromFile(Files[i]);
      //an empty or unreadable list stays as it is
      if TmpROMs.Count = 0 then
        Continue;
      What := 'ROM list: ' + ExtractFilePath(Files[i]);
      for e := 0 to TmpROMs.Count-1 do
      begin
        Check(What, TmpROMs[e].Path);
        Check(What, TmpROMs[e].Parameters, False);
        for f := 0 to TmpROMs[e].IPSCount-1 do
          Check(What, TmpROMs[e].IPS[f].IPSpath);
      end;
      TmpROMs.SaveToFile();
    end;
  finally
    FreeAndNil(TmpROMs);
    FreeAndNil(Files);
  end;

  //folder options
  Find := ThhFindFile.Create(Self);
  try
    Find.Directory := MainFrm.Settings.Paths.ROMsDir;
    Find.Recurse := True;
    Find.Filter := 'folders.ini';
    Find.Execute;
    for i := 0 to Find.TotalFile-1 do
    begin
      Ini := TMemIniFile.Create(Find.Files[i]);
      try
        Changed := ConvertKey(Ini, Find.Files[i], 'Mirror', 'TxtDir');
        Changed := ConvertKey(Ini, Find.Files[i], 'BkGround', 'TxtBKPath') or Changed;
        Changed := ConvertKey(Ini, Find.Files[i], 'RealIcon', 'Directory') or Changed;
        if Changed then
          Ini.UpdateFile;
      finally
        FreeAndNil(Ini);
      end;
    end;
  finally
    FreeAndNil(Find);
  end;

  With MainFrm do
  begin
    for i := 0 to FavList.Count-1 do
      Check('Favourite: ' + FavList[i].Name, FavList[i].Path);
    FavList.SaveToFile();

    for i := 0 to EmuList.Count-1 do
    begin
      What := 'Emulator: ' + EmuList[i].Name;
      Check(What, EmuList[i].Path);
      Check(What, EmuList[i].CfgFile);
      Check(What, EmuList[i].ExeImage);
      Check(What + ' (parameters)', EmuList[i].Parameters, False);
      Check(What + ' (parameters)', EmuList[i].PreLaunchCmd, False);
      Check(What + ' (parameters)', EmuList[i].AfterLaunchCmd, False);
    end;
    EmuList.SaveToFile();

    for i := 0 to ToolList.Count-1 do
    begin
      //a tool path that starts with .. is treated like all other paths; one
      //below the QuickPlay folder (tools\...) is always saved relative
      if LoadPath(ToolList[i].RelativePath) <> ToolList[i].RelativePath then
      begin
        ToolList[i].Path := LoadPath(ToolList[i].RelativePath);
        ToolList[i].RelativePath := '';
      end;
      What := 'Tool: ' + ToolList[i].Name;
      Check(What, ToolList[i].Path);
      Check(What, ToolList[i].ExeImage);
      Check(What + ' (parameters)', ToolList[i].Parameters, False);
    end;
    ToolList.SaveToFile();

    for i := 0 to MediaSearchObj.SystemCount-1 do
    begin
      Sys := MediaSearchObj.Systems[i];
      What := 'Media panel: ' + Sys.Caption;
      Check(What, Sys.SystemImage);
      for e := 0 to Sys.TabCount-1 do
      begin
        for f := 0 to Sys.Tabs[e].Paths.Count-1 do
          Check(What, Sys.Tabs[e].Paths[f]);
        for f := 0 to Sys.Tabs[e].VideoPaths.Count-1 do
          Check(What, Sys.Tabs[e].VideoPaths[f]);
      end;
    end;
    MediaSearchObj.SaveSystems();

    //MAME paths, background images and the setting itself
    Settings.SaveAllSettings();
  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  FreeAndNil(ProbList);
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.BtnOKClick(Sender: TObject);
var
  i : Integer;
  OldCursor : TCursor;
begin

  //First change the hourglass - this could take a while!
  OldCursor := Screen.Cursor;
  Screen.Cursor := crHourGlass;
  Try

    //the first step is to go through our problems and see if the user has fixed any
    //if they havent fixed the problem, then delete it.
    For i := Problist.Count-1 downto 0 do
      if strCompare(Problist[i].ProbDir, Problist[i].FixDir)=0 then
        Problist.Delete(i); 

    //check to see if there are any problems left, if not then exit.
    //also there is no point continuing if the disk cannot be written to.
    If (Problist.Count = 0) or (MainFrm.Settings.AllowWrite = False) then
      Exit;

    FixROMPaths();
    FixEmuPaths();
    FixFavPaths();
    FixFolOptPaths();
    FixMediaPaths();
    FixIPSPaths();

  //return the cursor to normal
  Finally
    Screen.Cursor := OldCursor;
  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.BtnScanClick(Sender: TObject);
var
  Find : ThhFindFile;
  TmpROMs : TQPROMList;
  i, e, f : Integer;
  OldCursor : TCursor;
  Paths, MirTmp, IPS : TStringList;
  Ini : TMemIniFile;
begin

  //clear the problist objectlist
  ProbList.Clear;

  //First change the hourglass - this could take a while!
  OldCursor := Screen.Cursor;
  Screen.Cursor := crHourGlass;
  Try

    Paths := TStringList.Create;
    Try

      //disable duplicates so we dont fill our stringlist with the same thing!
      Paths.Sorted := True;
      Paths.CaseSensitive := False;
      Paths.Duplicates := dupIgnore;

      //first we will check the ROMs for any invalid directories.
      Find := thhFindFile.Create(Self);
      Try

        //set up our find object to get all the ROMs data files.
        Find.Directory := MainFrm.Settings.Paths.ROMsDir;
        Find.Recurse := True;
        Find.Filter := DefaultFileName;
        Find.Attributes := ([]);
        Find.Execute;

        //create our temporary ROMs list, we will need it!
        TmpROMs := TQPROMlist.Create(MainFrm.Settings.AllowWrite);
        Try
          IPS := TStringList.Create;
          try
          //begin looping through all the rom files.
          For i := 0 to Find.TotalFile-1 do
          begin

            //load this file into the tmproms objectlist.
            TmpROMS.LoadFromFile(Find.Files[i]);
            //now loop through each of the roms to get our list of incorrect paths.
            For e := 0 to TmpROMS.Count-1 do
            begin
              Paths.Add(ExtractFilePath(TmpROMS[e].Path));
              for f := 0 to TmpROMs[e].IPSCount - 1 do
                IPS.Add(ExtractFilePath(TmpROMS[e].IPS[f].IPSpath));
            end;

          end;

          PathsToProblems(Paths, TaROM);
          PathsToProblems(IPS, taIPS);
          finally
            FreeAndNil(IPS);
          end;
          
        //we have finished with teh tmproms objectlist.
        Finally
          FreeAndNil(TmpROMS);
        end;

        //END of ROMs checking.

        //now check the folder options.

        //Reuse the find file object to search for Ini Files.

        //clear the stringlist.
        Paths.Clear;

        //-------------------------------------------

         //now check the emulators for any problems in it.
        For i := 0 to MainFrm.EmuList.Count-1 do
        Paths.Add(ExtractFilePath(MainFrm.EmuList[i].Path));

        PathsToProblems(Paths, TaEmu);

        //clear teh paths stringlist
        Paths.Clear;

        //-------------------------------------------
        // now check folder options

        Find.Filter := 'folders.ini';
        Find.Execute;

        //we need to create a seperate stringlist to hold mirror results,
        //the media results will be held in our 'paths' stringlist.
        MirTmp := TStringList.Create;
        try

          For i := 0 to Find.TotalFile-1 do
          begin
            Ini := TMemIniFile.Create(Find.Files[i]);
            Try

              Paths.Add(LoadPath(Ini.ReadString('BkGround', 'TxtBKPath', '')));
              Paths.Add(LoadPath(Ini.ReadString('RealIcon', 'Directory', '')));
              MirTmp.Add(LoadPathList(Ini.ReadString('Mirror', 'TxtDir', ''), ';'));

            Finally
              FreeAndNil(Ini);
            end;
          end;

          //now convert both stringlists into 'problems'
          PathsToProblems(Paths, taFolderOpts);
          PathsToProblems(MirTmp, TaMirror);
          
        finally
          FreeAndNil(MirTmp);
        end;

      //Free our find object.
      Finally
        FreeAndNil(Find);
      end;

      //end of Folder Options scanning

      //clear the Paths stringlist.
      Paths.Clear;

      //-------------------------------------------

      //now check the favourites.
      For i := 0 to MainFrm.FavList.Count-1 do
        Paths.Add(ExtractFilePath(MainFrm.FavList[i].Path));

      PathsToProblems(Paths, taFav);

      Paths.Clear;

      //-------------------------------------------
      //now check the media panel paths.

      for i := 0 to Mainfrm.MediaSearchObj.SystemCount-1 do
      begin
        //add the system image.
        Paths.Add(MainFrm.MediaSearchObj.Systems[i].SystemImage);
        for e := 0 to MainFrm.MediaSearchObj.Systems[i].TabCount-1 do
          Paths.AddStrings(MainFrm.MediaSearchObj.Systems[i].Tabs[e].Paths);
      end;

      //check any media paths specified for emulators
      for i := 0 to MainFrm.EmuList.Count-1 do
        Paths.Add(MainFrm.EmuList[i].ExeImage);

      //finally check for any tools media paths.
      for i := 0 to MainFrm.ToolList.Count-1 do
        Paths.Add(MainFrm.ToolList[i].ExeImage);

      PathsToProblems(Paths, taMedia);

      //end of checking media paths.

    //free the paths stringlist
    Finally
      FreeAndNil(Paths);
    end;

    SetupTree();

    PcMigrate.ActivePage := TabResults;
    BtnOK.Visible := True;

  //put the cursor back.
  Finally
    Screen.Cursor := OldCursor;
  end;

end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.VTMigrateFreeNode(Sender: TBaseVirtualTree;
  Node: PVirtualNode);
begin
  SetObject(Sender, Node, nil);
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.VTMigrateGetText(Sender: TBaseVirtualTree;
  Node: PVirtualNode; Column: TColumnIndex; TextType: TVSTTextType;
  var CellText: string);
begin
  if TextType = ttNormal then
    case Column of
      0:
        if Sender.GetNodeLevel(node) = 0 then
        begin
          // root nodes
          Case Node.Index of
            0 : CellText := QP_ROMS;
            1 : CellText := QP_FAV;
            2 : CellText := QP_EMU;
            3 : CellText := QP_MIGRATE_MISC;
            4 : CellText := QP_MIGRATE_MEDIA;
            5 : CellText := QP_MIGRATE_MIRROR;
            6 : CellText := QP_MIGRATE_IPS;
          end;
            
        end
        else
          CellText := TQPProblem(GetObject(Sender, Node)).ProbDir;

      1: if Sender.GetNodeLevel(node) = 0 then
           CellText := ''
         else
           CellText := TQPProblem(GetObject(Sender, Node)).FixDir;
    end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.VTMigrateGetImageIndex(Sender: TBaseVirtualTree;
  Node: PVirtualNode; Kind: TVTImageKind; Column: TColumnIndex;
  var Ghosted: Boolean; var ImageIndex: Integer);
begin
  if (Column = 0) and (Sender.GetNodeLevel(node) = 0) then
  begin
    // root nodes
    if (Kind = ikNormal) or (Kind = ikSelected) then
    Case Node.Index of
      0: ImageIndex := 0;
      1: ImageIndex := 13;
      2: ImageIndex := 2;
      3: ImageIndex := 15;
      4: ImageIndex := 31;
      5: ImageIndex := 0;
      6: ImageIndex := 20;
    end;

  end
  else
    ImageIndex := -1;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.VTMigrateChange(Sender: TBaseVirtualTree;
  Node: PVirtualNode);
begin
  with Sender do
  begin
    // Start immediate editing as soon as another node gets focused.
    if Assigned(Node) and (Sender.GetNodeLevel(node) > 0) and not (tsIncrementalSearching in TreeStates) then
    begin
      // Note: the test whether a node can really be edited is done in the OnEditing event.
      EditNode(Node, 1);
    end;
  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.VTMigrateEditing(Sender: TBaseVirtualTree;
  Node: PVirtualNode; Column: TColumnIndex; var Allowed: Boolean);
begin
  Allowed := (Column = 1);
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.VTMigrateNewText(Sender: TBaseVirtualTree;
  Node: PVirtualNode; Column: TColumnIndex; NewText: string);
var
  Prob : TQPProblem;
begin
  If (Assigned(Node)) and (NewText <> '') then
  begin
    //assign the selected node to a temporary variable.
    Prob := TQPProblem(GetObject(Sender, Node));

    //if the fix dir ends with a delimiter we need to make sure the
    //users selected directory also does AND vice versa.
    If (IsPathDelimiter(Prob.ProbDir, Length(Prob.ProbDir)) ) then
      Prob.FixDir := IncludeTrailingPathDelimiter(NewText)
    else
      Prob.FixDir := ExcludeTrailingPathDelimiter(NewText);

  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.VTMigrateExit(Sender: TObject);
begin
  if VTMigrate.IsEditing then
    VTMigrate.EndEditNode;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.VTMigratePaintText(Sender: TBaseVirtualTree;
  const TargetCanvas: TCanvas; Node: PVirtualNode; Column: TColumnIndex;
  TextType: TVSTTextType);
begin
  if (Node <> nil) and (Sender.GetNodeLevel(Node) = 0 ) then
  begin
    TargetCanvas.Font.Style := [fsBold];
  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmMigrate.VTMigrateInitNode(Sender: TBaseVirtualTree; ParentNode,
  Node: PVirtualNode; var InitialStates: TVirtualNodeInitStates);
begin
  if Node <> nil then
    if Sender.GetNodeLevel(Node) = 0 then
      Sender.NodeHeight[Node] := 24
    else
      Sender.NodeHeight[Node] := 20;
end;

{-----------------------------------------------------------------------------}

end.
