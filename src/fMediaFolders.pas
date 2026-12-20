unit fMediaFolders;

{ The names of the media folders (snaps, boxes, ...) and their tabs in the media
  panel, for QuickPlay and the bundled tools.  No folder names in the code (only the media
  types below, TYPE_...), they come from:

  dats\MediaFolders.ini
    [CurrentMediaFolders]         media type = folder on drive (empty: not used);
                                  this section has the list of the media types
    [Frontend <name>]             media type = folder name in this frontend; one
                                  section for each entry of the list in the window
    [PopulateMediaTabs]           media type = tab, for Populate
    [PopulateAllFolders]          media types for the tab that gets all folders
    [Link]                        media type = 0: not linked by the tool Softlinks
    [MissingMedia]                only for the tool missing_media, see the comment
    [Custom]                      media type = own folder name, kept while the
                                  folders are named like the tabs or types

  If it is missing it is made from the default (MediaFolders_txt in defaults.RES,
  see 'Defaults Resource').

  The window (TFrmMediaFolders) has a row for each media type; it is step 3 of the
  welcome wizard and in the menu Utilities -> Media Folders.  It writes only
  this file: folders on disk, links and paths are not touched.

  Read once at start and after saving (LoadMediaFolders).  Used by Populate
  (fMediaPanelOptions), the Card View and the manual icon of the image tabs;
  the tools Softlinks_QP_ES, missing_media and MixImages read the file too.

  The form is made at run time (no .dfm). }

interface

uses Classes, Controls, Forms, StdCtrls, uMediaPanelClasses;

const
  //the media types that QuickPlay itself looks for
  TYPE_SCREENSHOTS = 'ScreenShots';
  TYPE_TITLES = 'Titles';
  TYPE_MANUALS = 'Manuals';
  TYPE_VIDEOS = 'Videos';

type
  TMediaNames = array of String;    //one per media type, in the order of MediaTypes

//reads the file in aCfgDir (dats).  aAllowWrite: makes it if it is missing
procedure LoadMediaFolders(const aCfgDir : String; aAllowWrite : Boolean);

//False: no media type has a folder name
function MediaFoldersKnown : Boolean;

//the folder name for a media type, '' if it has none
function MediaFolderOf(const aType : String) : String;

//the settings of Populate with folder names, as they are shown in the media panel
//options.  The file has media types instead: the folders follow Media Folders.
//TabLines: 'tab=folder' ([PopulateMediaTabs]).  aAllTab: the tab that gets all
//folders, AllFolders: its folders ([PopulateAllFolders])
procedure GetPopulate(TabLines : TStrings; out aAllTab : String; AllFolders : TStrings);
//Result: lines that can not be saved, '' if there are none
function SavePopulate(TabLines : TStrings; const aAllTab : String; AllFolders : TStrings) : String;
//all media types that have a tab with the same name
procedure GetDefaultPopulate(aMedia : TJMediaSearch; TabLines : TStrings);

//the (first) folder name for a tab, '' if there is none
function MediaFolderOfTab(const aTab : String) : String;

//all folder names in the order of the file, each once.  PicturesOnly: without
//the ones for manuals and videos.
procedure GetMediaFolders(List : TStrings; PicturesOnly : Boolean = False);

//shows the window.  aMedia: has the tabs that can be chosen.  True: new names
//were saved (and loaded)
function EditMediaFolders(aOwner : TComponent; aAllowWrite : Boolean; aMedia : TJMediaSearch) : Boolean;

type
  TFrmMediaFolders = class(TForm)
  private
    FRadQP, FRadCustom, FRadFrontend : TRadioButton;
    FCmbFrontend : TComboBox;       //title of the first column
    FTypes : array of TLabel;       //the names in the frontend
    FTabs : TStringList;            //the tabs that can be chosen
    FCombos : array of TComboBox;   //these: one per media type
    FEdits : array of TEdit;
    FLinks : array of TCheckBox;
    FCustom : TMediaNames;          //own names (kept while a set is shown)
    FShowing : Boolean;             //the fields are being filled
    procedure BuildControls;
    procedure ShowNames(const Names : TMediaNames; CanEdit : Boolean);
    procedure ChoiceClick(Sender : TObject);
    procedure EditChange(Sender : TObject);
    procedure ComboChange(Sender : TObject);
    procedure FillCombo(Index : Integer);
    function TabOf(Index : Integer) : String;
    function NamesLikeTabs : TMediaNames;
    function NamesLikeFrontend : TMediaNames;
    procedure ShowFrontend;
    procedure FrontendChange(Sender : TObject);
    procedure OKClick(Sender : TObject);
    function NamesValid : Boolean;
    procedure SaveNames;
  public
    constructor CreateFor(aOwner : TComponent; aTabs : TStrings);
    destructor Destroy; override;
  end;

implementation

uses Windows, SysUtils, Graphics, Dialogs, IniFiles, ujWindowsMisc, uMediaMiscTypes;

const
  FILE_NAME = 'MediaFolders.ini';
  FILE_RES = 'MediaFolders_txt';    //the default in defaults.RES
  SECTION = 'CurrentMediaFolders';
  SECTION_FRONTEND = 'Frontend ';   //and its name
  SECTION_TABS = 'PopulateMediaTabs';
  SECTION_LINKS = 'Link';
  SECTION_ALL = 'PopulateAllFolders';
  KEY_TAB = 'Tab';
  KEY_ALL = 'Types';
  SECTION_CUSTOM = 'Custom';
  NO_TAB = '(none)';
  MISSING_TAB = ' (missing)';
  MAX_ROWS = 14;                    //more media types: the rows are scrolled

var
  CfgDir : String = '';
  Readable : Boolean = False;       //False: the file could not be read
  Folders : TStringList = nil;      //media type=folder
  Frontends : TStringList = nil;    //names, with the folders (TStringList) as objects
  Tabs : TStringList = nil;         //media type=tab
  Links : TStringList = nil;        //media type=0/1
  AllTab : String = '';             //[PopulateAllFolders]: the tab
  AllTypes : String = '';           //... and the media types, with ;
  OwnNames : TStringList = nil;     //media type=own folder name, see [Custom]

{-----------------------------------------------------------------------------}

procedure LoadDefault(Lines : TStrings);
var
  Stream : TResourceStream;
begin
  Stream := TResourceStream.Create(HInstance, FILE_RES, 'TEXT');
  try
    Lines.LoadFromStream(Stream);
  finally
    FreeAndNil(Stream);
  end;
end;

procedure ReadIniSection(Ini : TMemIniFile; const aSection : String; List : TStringList);
var
  Keys : TStringList;
  i : Integer;
begin
  List.Clear;
  Keys := TStringList.Create;
  try
    Ini.ReadSection(aSection, Keys);
    for i := 0 to Keys.Count-1 do
      List.Add(Trim(Keys[i]) + '=' + Trim(Ini.ReadString(aSection, Keys[i], '')));
  finally
    FreeAndNil(Keys);
  end;
end;

//the lines of a section (with its name), without the empty ones and the comments
//at the end (they belong to the next section)
procedure GetSection(Lines : TStrings; const aSection : String; List : TStrings);
var
  i : Integer;
  InSection : Boolean;
  S : String;
begin
  List.Clear;
  InSection := False;
  for i := 0 to Lines.Count-1 do
  begin
    if Copy(Trim(Lines[i]), 1, 1) = '[' then
      InSection := SameText(Trim(Lines[i]), '[' + aSection + ']');
    if InSection then
      List.Add(Lines[i]);
  end;
  while List.Count > 0 do
  begin
    S := Trim(List[List.Count-1]);
    if (S <> '') and (S[1] <> ';') then
      Break;
    List.Delete(List.Count-1);
  end;
end;

//adds a section as in the default if there is none.  True: added
function AddMissingSection(Lines : TStrings; const aSection : String) : Boolean;
var
  Defaults, Part : TStringList;
begin
  Defaults := TStringList.Create;
  Part := TStringList.Create;
  try
    GetSection(Lines, aSection, Part);
    Result := Part.Count = 0;
    if Result then
    begin
      LoadDefault(Defaults);
      GetSection(Defaults, aSection, Part);
      Lines.Add('');
      Lines.AddStrings(Part);
    end;
  finally
    FreeAndNil(Part);
    FreeAndNil(Defaults);
  end;
end;

//sets Key=Value in the section of an ini file given as text.  Everything else
//stays as it is (TMemIniFile would drop the comments).
procedure SetIniValue(Lines : TStrings; const aSection, aKey, aValue : String);
var
  i, P, InsertAt : Integer;
  InSection : Boolean;
  S : String;
begin
  InSection := False;
  InsertAt := -1;
  for i := 0 to Lines.Count-1 do
  begin
    S := Trim(Lines[i]);
    if S = '' then
      Continue;
    if S[1] = '[' then
    begin
      InSection := SameText(S, '[' + aSection + ']');
      if InSection then
        InsertAt := i + 1;
      Continue;
    end;
    if (not InSection) or (S[1] = ';') then
      Continue;
    InsertAt := i + 1;
    P := Pos('=', S);
    if (P > 0) and SameText(Trim(Copy(S, 1, P-1)), aKey) then
    begin
      Lines[i] := aKey + '=' + aValue;
      Exit;
    end;
  end;

  if InsertAt = -1 then
  begin
    Lines.Add('');
    Lines.Add('[' + aSection + ']');
    Lines.Add(aKey + '=' + aValue);
  end
  else
    Lines.Insert(InsertAt, aKey + '=' + aValue);
end;

//the names of the frontends ([Frontend <name>])
procedure GetFrontends(Lines, List : TStrings);
var
  i : Integer;
  S : String;
begin
  List.Clear;
  for i := 0 to Lines.Count-1 do
  begin
    S := Trim(Lines[i]);
    if SameText(Copy(S, 1, Length(SECTION_FRONTEND) + 1), '[' + SECTION_FRONTEND) and
       (S[Length(S)] = ']') then
      List.Add(Copy(S, Length(SECTION_FRONTEND) + 2, Length(S) - Length(SECTION_FRONTEND) - 2));
  end;
end;

//adds the default ones if there is none.  True: added
function AddMissingFrontends(Lines : TStrings) : Boolean;
var
  Defaults, Names : TStringList;
  i : Integer;
begin
  Defaults := TStringList.Create;
  Names := TStringList.Create;
  try
    GetFrontends(Lines, Names);
    Result := Names.Count = 0;
    if Result then
    begin
      LoadDefault(Defaults);
      GetFrontends(Defaults, Names);
      for i := 0 to Names.Count-1 do
        AddMissingSection(Lines, SECTION_FRONTEND + Names[i]);
    end;
  finally
    FreeAndNil(Names);
    FreeAndNil(Defaults);
  end;
end;

//removes a section with its comments
procedure DeleteSection(Lines : TStrings; const aSection : String);
var
  i : Integer;
  InSection : Boolean;
begin
  InSection := False;
  i := 0;
  while i < Lines.Count do
  begin
    if Copy(Trim(Lines[i]), 1, 1) = '[' then
      InSection := SameText(Trim(Lines[i]), '[' + aSection + ']');
    if InSection then
      Lines.Delete(i)
    else
      Inc(i);
  end;
  while (Lines.Count > 0) and (Trim(Lines[Lines.Count-1]) = '') do
    Lines.Delete(Lines.Count-1);
end;

procedure LoadMediaFolders(const aCfgDir : String; aAllowWrite : Boolean);
var
  Ini : TMemIniFile;
  Lines, Part : TStringList;
  FileName : String;
  Changed, Replaced : Boolean;
  i : Integer;
begin
  CfgDir := IncludeTrailingPathDelimiter(aCfgDir);
  Readable := True;
  Replaced := False;
  Lines := TStringList.Create;
  Ini := TMemIniFile.Create('');
  try
    FileName := CfgDir + FILE_NAME;
    Changed := not FileExists(FileName);
    if Changed then
      LoadDefault(Lines)
    else
    try
      Lines.LoadFromFile(FileName);
    except
      on E : Exception do
      begin
        //e.g. open in another program.  The defaults could be wrong here: no names
        Lines.Clear;
        Readable := False;
        MessageDlg('The media folders could not be read:' + #13#10 + E.Message, mtWarning, [mbOK], 0);
      end;
    end;

    if Readable then
    begin
      //without the folders the rest is of no use: the default, the old file is kept
      Part := TStringList.Create;
      try
        GetSection(Lines, SECTION, Part);
        if Part.Count = 0 then
        begin
          LoadDefault(Lines);
          if aAllowWrite then
          begin
            SysUtils.DeleteFile(FileName + '.bak');
            Replaced := RenameFile(FileName, FileName + '.bak');
          end;
          Changed := Replaced;    //never overwrites the old file
        end;
      finally
        FreeAndNil(Part);
      end;
      //early versions: the section had another name
      for i := 0 to Lines.Count-1 do
        if SameText(Trim(Lines[i]), '[MediaTabs]') then
        begin
          Lines[i] := '[' + SECTION_TABS + ']';
          Changed := True;
        end;
      if AddMissingFrontends(Lines) then
        Changed := True;
      //... and there was a section that is not used any more
      for i := Lines.Count-1 downto 0 do
        if SameText(Trim(Lines[i]), '[Roles]') then
        begin
          DeleteSection(Lines, 'Roles');
          Changed := True;
          Break;
        end;
      for i := Lines.Count-1 downto 0 do
        if Pos('; role = media type', Lines[i]) = 1 then
          Lines.Delete(i);
      //... and the tab was missing in this one
      Part := TStringList.Create;
      try
        GetSection(Lines, SECTION_ALL, Part);
        if Part.IndexOfName(KEY_TAB) = -1 then
          DeleteSection(Lines, SECTION_ALL);
      finally
        FreeAndNil(Part);
      end;
      if AddMissingSection(Lines, SECTION_ALL) then
        Changed := True;
      if Changed and aAllowWrite then
      try
        Lines.SaveToFile(FileName);
      except
        //tried again at the next start
      end;
      if Replaced then
        MessageDlg('There was no section [' + SECTION + '] in ' + FileName + '.' + #13#10 +
                   'The file was made again, the old one is ' + FILE_NAME + '.bak.' + #13#10#13#10 +
                   'Please check Utilities -> Media Folders.', mtInformation, [mbOK], 0);
    end;

    Ini.SetStrings(Lines);
    ReadIniSection(Ini, SECTION, Folders);
    GetFrontends(Lines, Frontends);
    for i := 0 to Frontends.Count-1 do
    begin
      Part := TStringList.Create;
      Frontends.Objects[i] := Part;
      ReadIniSection(Ini, SECTION_FRONTEND + Frontends[i], Part);
    end;
    ReadIniSection(Ini, SECTION_TABS, Tabs);
    ReadIniSection(Ini, SECTION_LINKS, Links);
    AllTab := Ini.ReadString(SECTION_ALL, KEY_TAB, '');
    AllTypes := Ini.ReadString(SECTION_ALL, KEY_ALL, '');
    ReadIniSection(Ini, SECTION_CUSTOM, OwnNames);
  finally
    FreeAndNil(Ini);
    FreeAndNil(Lines);
  end;
end;

function MediaFoldersKnown : Boolean;
var
  i : Integer;
begin
  Result := False;
  for i := 0 to Folders.Count-1 do
    if Folders.ValueFromIndex[i] <> '' then
      Result := True;
end;

function MediaFolderOf(const aType : String) : String;
begin
  Result := Folders.Values[aType];
end;

procedure SplitTypes(const aTypes : String; List : TStringList);
begin
  List.Delimiter := ';';
  List.StrictDelimiter := True;
  List.DelimitedText := aTypes;
end;

//the media type with this folder, '' if there is none
function TypeOfFolder(const aFolder : String) : String;
var
  i : Integer;
begin
  Result := '';
  for i := 0 to Folders.Count-1 do
    if (Result = '') and (aFolder <> '') and SameText(Folders.ValueFromIndex[i], aFolder) then
      Result := Folders.Names[i];
end;

procedure GetPopulate(TabLines : TStrings; out aAllTab : String; AllFolders : TStrings);
var
  Types : TStringList;
  i : Integer;
begin
  TabLines.Clear;
  for i := 0 to Folders.Count-1 do
    if (Folders.ValueFromIndex[i] <> '') and (Tabs.Values[Folders.Names[i]] <> '') then
      TabLines.Add(Tabs.Values[Folders.Names[i]] + '=' + Folders.ValueFromIndex[i]);

  aAllTab := AllTab;
  AllFolders.Clear;
  Types := TStringList.Create;
  try
    SplitTypes(AllTypes, Types);
    for i := 0 to Types.Count-1 do
      if MediaFolderOf(Trim(Types[i])) <> '' then
        AllFolders.Add(MediaFolderOf(Trim(Types[i])));
  finally
    FreeAndNil(Types);
  end;
end;

function SavePopulate(TabLines : TStrings; const aAllTab : String; AllFolders : TStrings) : String;
var
  Lines, NewTabs, Types : TStringList;
  i, P : Integer;
  S, aType, NewTypes : String;
  Changed : Boolean;
begin
  Result := '';
  if not Readable then
    Exit;
  Lines := TStringList.Create;
  NewTabs := TStringList.Create;
  Types := TStringList.Create;
  try
    for i := 0 to TabLines.Count-1 do
    begin
      S := Trim(TabLines[i]);
      P := Pos('=', S);
      //without a tab or a folder: not filled
      if (S = '') or (P = 1) or ((P > 0) and (Trim(Copy(S, P+1, MaxInt)) = '')) then
        Continue;
      aType := '';
      if P > 0 then
        aType := TypeOfFolder(Trim(Copy(S, P+1, MaxInt)));
      if aType = '' then
        Result := Result + S + #13#10
      else if NewTabs.IndexOfName(aType) <> -1 then
        Result := Result + S + '   (only one tab for each folder)' + #13#10
      else
        NewTabs.Add(aType + '=' + Trim(Copy(S, 1, P-1)));
    end;

    NewTypes := '';
    for i := 0 to AllFolders.Count-1 do
    begin
      S := Trim(AllFolders[i]);
      if S = '' then
        Continue;
      aType := TypeOfFolder(S);
      if aType = '' then
        Result := Result + S + #13#10
      else
        NewTypes := NewTypes + ';' + aType;
    end;
    //types without a folder name were not shown: they stay
    SplitTypes(AllTypes, Types);
    for i := 0 to Types.Count-1 do
      if (Trim(Types[i]) <> '') and (MediaFolderOf(Trim(Types[i])) = '') then
        NewTypes := NewTypes + ';' + Trim(Types[i]);
    Delete(NewTypes, 1, 1);

    Changed := (Trim(aAllTab) <> AllTab) or (NewTypes <> AllTypes);
    Lines.LoadFromFile(CfgDir + FILE_NAME);
    for i := 0 to Folders.Count-1 do
    begin
      aType := Folders.Names[i];
      if (Folders.ValueFromIndex[i] = '') or (NewTabs.Values[aType] = Tabs.Values[aType]) then
        Continue;
      SetIniValue(Lines, SECTION_TABS, aType, NewTabs.Values[aType]);
      Changed := True;
    end;
    if not Changed then
      Exit;
    SetIniValue(Lines, SECTION_ALL, KEY_TAB, Trim(aAllTab));
    SetIniValue(Lines, SECTION_ALL, KEY_ALL, NewTypes);
    Lines.SaveToFile(CfgDir + FILE_NAME);
  finally
    FreeAndNil(Types);
    FreeAndNil(NewTabs);
    FreeAndNil(Lines);
  end;
  LoadMediaFolders(CfgDir, True);
end;

function MediaFolderOfTab(const aTab : String) : String;
var
  i : Integer;
begin
  Result := '';
  if aTab = '' then
    Exit;
  for i := 0 to Folders.Count-1 do
    if SameText(Tabs.Values[Folders.Names[i]], aTab) then
    begin
      Result := Folders.ValueFromIndex[i];
      Exit;
    end;
end;

function HasText(List : TStrings; const S : String) : Boolean;
var
  i : Integer;
begin
  Result := False;
  for i := 0 to List.Count-1 do
    if SameText(List[i], S) then
      Result := True;
end;

procedure GetMediaFolders(List : TStrings; PicturesOnly : Boolean);
var
  i : Integer;
  Name : String;
begin
  List.Clear;
  for i := 0 to Folders.Count-1 do
  begin
    Name := Folders.ValueFromIndex[i];
    if (Name = '') or HasText(List, Name) then
      Continue;
    if PicturesOnly and (SameText(Name, MediaFolderOf(TYPE_MANUALS)) or
                         SameText(Name, MediaFolderOf(TYPE_VIDEOS))) then
      Continue;
    List.Add(Name);
  end;
end;

{-----------------------------------------------------------------------------}

//the tabs that Populate fills (image and thumbnail tabs).  The default type of a
//tab is only for new systems: it also counts if a system uses it for pictures.
procedure GetPictureTabs(aMedia : TJMediaSearch; List : TStrings);
var
  i, k, n : Integer;
  IsPicture : Boolean;
begin
  List.Clear;
  for i := 0 to aMedia.TabCount-1 do
  begin
    IsPicture := aMedia.Tabs[i].DefaultType in [jtabImages, jtabThumbnail];
    for k := 0 to aMedia.SystemCount-1 do
    begin
      if IsPicture then
        Break;
      n := aMedia.Systems[k].IndexOf(aMedia.Tabs[i].Name);
      if n <> -1 then
        IsPicture := aMedia.Systems[k].Tabs[n].TabType in [jtabImages, jtabThumbnail];
    end;
    if IsPicture then
      List.Add(aMedia.Tabs[i].Name);
  end;
end;

procedure GetDefaultPopulate(aMedia : TJMediaSearch; TabLines : TStrings);
var
  TabNames : TStringList;
  i, k : Integer;
begin
  TabLines.Clear;
  TabNames := TStringList.Create;
  try
    GetPictureTabs(aMedia, TabNames);
    for i := 0 to Folders.Count-1 do
      for k := 0 to TabNames.Count-1 do
        if SameText(TabNames[k], Folders.Names[i]) and (Folders.ValueFromIndex[i] <> '') then
          TabLines.Add(TabNames[k] + '=' + Folders.ValueFromIndex[i]);
  finally
    FreeAndNil(TabNames);
  end;
end;

function EditMediaFolders(aOwner : TComponent; aAllowWrite : Boolean; aMedia : TJMediaSearch) : Boolean;
var
  Frm : TFrmMediaFolders;
  TabNames : TStringList;
begin
  Result := False;
  if not aAllowWrite then
  begin
    MessageDlg('The media folders can''t be saved, QuickPlay is on a read-only drive.',
               mtWarning, [mbOK], 0);
    Exit;
  end;

  //the file may have been changed by hand
  LoadMediaFolders(CfgDir, aAllowWrite);
  if not Readable then
    Exit;     //(was shown)
  if Folders.Count = 0 then
  begin
    MessageDlg('There are no media types: the section [' + SECTION + '] in ' + CfgDir +
               FILE_NAME + ' is empty.', mtWarning, [mbOK], 0);
    Exit;
  end;
  Frm := nil;
  TabNames := TStringList.Create;
  try
    GetPictureTabs(aMedia, TabNames);
    Frm := TFrmMediaFolders.CreateFor(aOwner, TabNames);
    Result := Frm.ShowModal = mrOk;
  finally
    FreeAndNil(Frm);
    FreeAndNil(TabNames);
  end;
  if Result then
    LoadMediaFolders(CfgDir, aAllowWrite);
end;

{-----------------------------------------------------------------------------}

{-----------------------------------------------------------------------------}

constructor TFrmMediaFolders.CreateFor(aOwner : TComponent; aTabs : TStrings);
var
  i : Integer;
  Current : TMediaNames;

  function SameNames(const A, B : TMediaNames) : Boolean;
  var
    k : Integer;
  begin
    Result := True;
    for k := 0 to High(A) do
      if not SameText(A[k], B[k]) then
        Result := False;
  end;

begin
  inherited CreateNew(aOwner);    //no .dfm
  FTabs := TStringList.Create;
  FTabs.Assign(aTabs);
  BuildControls;

  //what is used now; the own names are in [Custom] if it is one of the sets
  SetLength(Current, Folders.Count);
  SetLength(FCustom, Folders.Count);
  for i := 0 to Folders.Count-1 do
  begin
    FillCombo(i);
    Current[i] := Folders.ValueFromIndex[i];
    FCustom[i] := Current[i];
    if OwnNames.IndexOfName(Folders.Names[i]) <> -1 then
      FCustom[i] := OwnNames.Values[Folders.Names[i]];
  end;
  if SameNames(Current, NamesLikeTabs) then
    FRadQP.Checked := True
  else
  begin
    //is it the set of one of the frontends?
    for i := 0 to Frontends.Count-1 do
    begin
      FCmbFrontend.ItemIndex := i;
      if SameNames(Current, NamesLikeFrontend) then
      begin
        FRadFrontend.Checked := True;
        Break;
      end;
    end;
    if not FRadFrontend.Checked then
      FCmbFrontend.ItemIndex := 0;
  end;
  if not (FRadQP.Checked or FRadFrontend.Checked) then
  begin
    for i := 0 to High(Current) do
      FCustom[i] := Current[i];
    FRadCustom.Checked := True;
  end;
  ShowFrontend;
  ChoiceClick(nil);
end;

destructor TFrmMediaFolders.Destroy;
begin
  FreeAndNil(FTabs);
  inherited;
end;

//the choices for a media type.  A tab that does not exist (any more) is shown as
//missing.
procedure TFrmMediaFolders.FillCombo(Index : Integer);
var
  i, Found : Integer;
  Current : String;
begin
  Current := Tabs.Values[Folders.Names[Index]];
  Found := 0;
  FCombos[Index].Items.Clear;
  FCombos[Index].Items.Add(NO_TAB);
  for i := 0 to FTabs.Count-1 do
  begin
    FCombos[Index].Items.Add(FTabs[i]);
    if SameText(FTabs[i], Current) then
      Found := i + 1;
  end;
  if (Found = 0) and (Current <> '') then
    Found := FCombos[Index].Items.Add(Current + MISSING_TAB);
  FCombos[Index].ItemIndex := Found;
end;

//the chosen tab ('' = none).  A missing one is the last entry.
function TFrmMediaFolders.TabOf(Index : Integer) : String;
var
  i : Integer;
begin
  Result := '';
  i := FCombos[Index].ItemIndex;
  if i > FTabs.Count then
    Result := Tabs.Values[Folders.Names[Index]]
  else if i > 0 then
    Result := FTabs[i-1];
end;

//the set 'QuickPlay': named like the tabs, types without a tab like the type
function TFrmMediaFolders.NamesLikeTabs : TMediaNames;
var
  i, k : Integer;
begin
  SetLength(Result, Folders.Count);
  for i := 0 to High(Result) do
  begin
    Result[i] := TabOf(i);
    //no tab, or a tab with several folders: named like the media type
    for k := 0 to i-1 do
      if SameText(TabOf(i), TabOf(k)) then
        Result[i] := '';
    if Result[i] = '' then
      Result[i] := Folders.Names[i];
  end;
end;

//the set 'Frontend': the folders of the frontend chosen in the title
function TFrmMediaFolders.NamesLikeFrontend : TMediaNames;
var
  i : Integer;
begin
  SetLength(Result, Folders.Count);
  for i := 0 to High(Result) do
  begin
    Result[i] := '';
    if FCmbFrontend.ItemIndex >= 0 then
      Result[i] := TStringList(Frontends.Objects[FCmbFrontend.ItemIndex]).Values[Folders.Names[i]];
  end;
end;

//the first column: the folders of the frontend.  In brackets: it does not have
//this media type
procedure TFrmMediaFolders.ShowFrontend;
var
  i : Integer;
  Names : TMediaNames;
begin
  Names := NamesLikeFrontend;
  for i := 0 to High(FTypes) do
    if Names[i] <> '' then
      FTypes[i].Caption := Names[i]
    else
      FTypes[i].Caption := '(' + Folders.Names[i] + ')';
end;

procedure TFrmMediaFolders.FrontendChange(Sender : TObject);
begin
  ShowFrontend;
  if FRadFrontend.Checked then
    ChoiceClick(nil);
end;

procedure TFrmMediaFolders.BuildControls;
var
  Unit1, Margin, TabLeft, EditLeft, LinkLeft, Y, RowH, HeadTop, i, W, Rows : Integer;
  F : TFont;
  Lbl : TLabel;
  Btn : TButton;
  Box : TScrollBox;

  function AddLabel(aParent : TWinControl; const aCaption : String;
    X, aTop, aWidth, aLines : Integer) : TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := aParent;
    Result.AutoSize := False;
    Result.WordWrap := aLines > 1;
    Result.Caption := aCaption;
    Result.SetBounds(X, aTop, aWidth, aLines * (Unit1 * 3 div 2));
  end;

  procedure AddHead(const aCaption : String; X, aWidth : Integer);
  begin
    AddLabel(Self, aCaption, Margin + X, Y, aWidth, 1).Font.Style := [fsBold];
  end;

  function AddRadio(const aCaption : String) : TRadioButton;
  begin
    Result := TRadioButton.Create(Self);
    Result.Parent := Self;
    Result.Caption := aCaption;
    Result.SetBounds(Margin, Y, W, Unit1 * 3 div 2);
    Result.OnClick := ChoiceClick;
    Inc(Y, Unit1 * 2);
  end;

begin
  Caption := 'Media Folders';
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  F := TFont.Create;
  try
    GetWindowsFont(F, jwfMessage);
    Font.Assign(F);
  finally
    FreeAndNil(F);
  end;

  //all sizes follow the font
  Unit1 := Abs(Font.Height);
  if Unit1 < 11 then
    Unit1 := 11;
  Margin := Unit1 + 2;
  W := Unit1 * 47;
  RowH := Unit1 * 2 + 4;
  TabLeft := Unit1 * 12;
  EditLeft := Unit1 * 27;
  LinkLeft := Unit1 * 42;
  ClientWidth := W + 2 * Margin;

  Y := Margin;
  AddHead('Where is your media?', 0, W);
  Inc(Y, Unit1 * 7 div 4);
  AddLabel(Self, 'In your own folders: choose QuickPlay or Custom.  The tool Softlinks can link the ' +
           'ticked folders into another frontend.', Margin, Y, W, 2);
  Inc(Y, Unit1 * 3);
  AddLabel(Self, 'In the folders of another frontend: choose Frontend.  The paths in QuickPlay point ' +
           'to its folders, no links are needed.', Margin, Y, W, 2);
  Inc(Y, Unit1 * 7 div 2);
  AddLabel(Self, 'Used by Populate (Media Panel Options, path configuration), the Card View, the ' +
           'manual icon and the tools Softlinks, Missing Media and MixImages.',
           Margin, Y, W, 2);
  Inc(Y, Unit1 * 4);

  FRadQP := AddRadio('&QuickPlay: own folders, named like the tabs');
  FRadCustom := AddRadio('&Custom: own folders, own names');
  FRadFrontend := AddRadio('&Frontend: use the folders of the frontend selected below');
  Inc(Y, Unit1 div 2);

  HeadTop := Y;
  Inc(Y, 4);
  AddHead('Tab in QuickPlay', TabLeft, EditLeft - TabLeft);
  AddHead('Folder on drive', EditLeft, LinkLeft - EditLeft);
  AddHead('Link', LinkLeft, Unit1 * 4);
  Inc(Y, Unit1 * 5 div 2);

  //the rows
  SetLength(FTypes, Folders.Count);
  SetLength(FCombos, Folders.Count);
  SetLength(FEdits, Folders.Count);
  SetLength(FLinks, Folders.Count);
  Rows := Folders.Count;
  if Rows > MAX_ROWS then
    Rows := MAX_ROWS;
  Box := TScrollBox.Create(Self);
  Box.Parent := Self;
  Box.BorderStyle := bsNone;
  Box.HorzScrollBar.Visible := False;
  Box.SetBounds(Margin, Y, W, Rows * RowH);
  for i := 0 to Folders.Count-1 do
  begin
    FTypes[i] := AddLabel(Box, Folders.Names[i], 0, i * RowH + 4, TabLeft, 1);

    FCombos[i] := TComboBox.Create(Self);
    FCombos[i].Parent := Box;
    FCombos[i].Style := csDropDownList;
    FCombos[i].DropDownCount := 20;
    FCombos[i].SetBounds(TabLeft, i * RowH, EditLeft - TabLeft - Unit1, FCombos[i].Height);
    FCombos[i].OnChange := ComboChange;

    FEdits[i] := TEdit.Create(Self);
    FEdits[i].Parent := Box;
    FEdits[i].SetBounds(EditLeft, i * RowH, LinkLeft - EditLeft - Unit1, FEdits[i].Height);
    FEdits[i].OnChange := EditChange;

    FLinks[i] := TCheckBox.Create(Self);
    FLinks[i].Parent := Box;
    FLinks[i].Caption := '';
    FLinks[i].Checked := Links.Values[Folders.Names[i]] <> '0';
    FLinks[i].SetBounds(LinkLeft, i * RowH + 2, Unit1 * 2, Unit1 * 3 div 2);
  end;
  Inc(Y, Rows * RowH);

  //title of the first column
  FCmbFrontend := TComboBox.Create(Self);
  FCmbFrontend.Parent := Self;
  FCmbFrontend.Style := csDropDownList;
  FCmbFrontend.Font.Style := [fsBold];
  FCmbFrontend.SetBounds(Margin, HeadTop, TabLeft - Unit1, FCmbFrontend.Height);
  for i := 0 to Frontends.Count-1 do
    FCmbFrontend.Items.Add(Frontends[i]);
  FCmbFrontend.ItemIndex := 0;
  FCmbFrontend.OnChange := FrontendChange;
  FCmbFrontend.TabOrder := Box.TabOrder;

  Lbl := AddLabel(Self, 'Link: used by the tool Softlinks.  The other frontend can write into linked ' +
                  'folders, e.g. overwrite your mix images.' + #13#10 +
                  'Empty folder: the type is not used.  Only the settings are saved: folders on ' +
                  'disk, links and paths in the media panel are not changed.',
                  Margin, Y + 4, W, 4);
  Lbl.Font.Color := clGrayText;
  Inc(Y, Unit1 * 13 div 2);

  Btn := TButton.Create(Self);
  Btn.Parent := Self;
  Btn.Caption := 'Cancel';
  Btn.Cancel := True;
  Btn.ModalResult := mrCancel;
  Btn.SetBounds(Margin + W - Unit1 * 7, Y, Unit1 * 7, Unit1 * 2 + 4);

  Btn := TButton.Create(Self);
  Btn.Parent := Self;
  Btn.Caption := 'OK';
  Btn.Default := True;
  Btn.OnClick := OKClick;
  Btn.SetBounds(Margin + W - Unit1 * 14 - 8, Y, Unit1 * 7, Unit1 * 2 + 4);

  ClientHeight := Y + Unit1 * 2 + 4 + Margin;
end;

procedure TFrmMediaFolders.ShowNames(const Names : TMediaNames; CanEdit : Boolean);
var
  i : Integer;
begin
  FShowing := True;
  try
    for i := 0 to High(FEdits) do
    begin
      FEdits[i].Text := Names[i];
      FEdits[i].Enabled := CanEdit;
      FLinks[i].Enabled := not FRadFrontend.Checked;   //no links needed there
    end;
  finally
    FShowing := False;
  end;
end;

procedure TFrmMediaFolders.ChoiceClick(Sender : TObject);
begin
  //(not yet while the window is being made)
  if Length(FCustom) <> Length(FEdits) then
    Exit;
  if FRadQP.Checked then
    ShowNames(NamesLikeTabs, False)
  else if FRadFrontend.Checked then
    ShowNames(NamesLikeFrontend, False)
  else if FRadCustom.Checked then
    ShowNames(FCustom, True);
end;

//the folders of the set 'QuickPlay' follow the tabs
procedure TFrmMediaFolders.ComboChange(Sender : TObject);
begin
  if FRadQP.Checked then
    ShowNames(NamesLikeTabs, False);
end;

//own names are kept when another set is looked at
procedure TFrmMediaFolders.EditChange(Sender : TObject);
var
  i : Integer;
begin
  if FShowing or (not FRadCustom.Checked) then
    Exit;
  for i := 0 to High(FEdits) do
    if Sender = FEdits[i] then
      FCustom[i] := FEdits[i].Text;
end;

function TFrmMediaFolders.NamesValid : Boolean;
const
  //not allowed by Windows, or a separator in the settings (; | =)
  BAD_CHARS = '\/:*?"<>|;=';
var
  i, k : Integer;
  S, Other : String;
begin
  Result := False;
  for i := 0 to High(FEdits) do
  begin
    if FCombos[i].ItemIndex > FTabs.Count then
    begin
      MessageDlg('The tab "' + TabOf(i) + '" (' + Folders.Names[i] + ') does not exist in the media ' +
                 'panel.  Please choose another one or ' + NO_TAB + '.', mtWarning, [mbOK], 0);
      Exit;
    end;
    S := Trim(FEdits[i].Text);
    for k := 1 to Length(BAD_CHARS) do
      if Pos(BAD_CHARS[k], S) > 0 then
      begin
        MessageDlg('"' + S + '" (' + Folders.Names[i] + ') is not a folder name.  These characters ' +
                   'can''t be used:  ' + BAD_CHARS, mtWarning, [mbOK], 0);
        Exit;
      end;
    if (S <> '') and (S[Length(S)] = '.') then
    begin
      MessageDlg('"' + S + '" (' + Folders.Names[i] + ') is not a folder name: it ends with a dot.',
                 mtWarning, [mbOK], 0);
      Exit;
    end;
    for k := 0 to i-1 do
    begin
      Other := Trim(FEdits[k].Text);
      if (S <> '') and SameText(S, Other) then
      begin
        MessageDlg('The folder "' + S + '" is used twice (' + Folders.Names[k] + ', ' +
                   Folders.Names[i] + ').', mtWarning, [mbOK], 0);
        Exit;
      end;
    end;
  end;
  Result := True;
end;

procedure TFrmMediaFolders.SaveNames;
const
  ZERO_ONE : array[Boolean] of String = ('0', '1');
var
  Lines : TStringList;
  i : Integer;
begin
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(CfgDir + FILE_NAME);
    for i := 0 to High(FEdits) do
      SetIniValue(Lines, SECTION, Folders.Names[i], Trim(FEdits[i].Text));
    for i := 0 to High(FEdits) do
      SetIniValue(Lines, SECTION_TABS, Folders.Names[i], TabOf(i));
    for i := 0 to High(FEdits) do
      SetIniValue(Lines, SECTION_LINKS, Folders.Names[i], ZERO_ONE[FLinks[i].Checked]);
    //the own names are kept while one of the sets is used
    DeleteSection(Lines, SECTION_CUSTOM);
    if not FRadCustom.Checked then
    begin
      Lines.Add('');
      Lines.Add('[' + SECTION_CUSTOM + ']');
      Lines.Add('; media type = own folder name.  Not used now, only kept for the choice "Custom"');
      for i := 0 to High(FCustom) do
        Lines.Add(Folders.Names[i] + '=' + Trim(FCustom[i]));
    end;
    Lines.SaveToFile(CfgDir + FILE_NAME);
  finally
    FreeAndNil(Lines);
  end;
end;

procedure TFrmMediaFolders.OKClick(Sender : TObject);
begin
  if not NamesValid then
    Exit;
  try
    SaveNames;
  except
    on E : Exception do
    begin
      MessageDlg('The media folders could not be saved:' + #13#10 + E.Message, mtError, [mbOK], 0);
      Exit;
    end;
  end;
  ModalResult := mrOk;
end;

initialization
  Folders := TStringList.Create;
  Frontends := TStringList.Create;
  Frontends.OwnsObjects := True;
  Tabs := TStringList.Create;
  Links := TStringList.Create;
  OwnNames := TStringList.Create;

finalization
  FreeAndNil(OwnNames);
  FreeAndNil(Links);
  FreeAndNil(Tabs);
  FreeAndNil(Frontends);
  FreeAndNil(Folders);

end.
