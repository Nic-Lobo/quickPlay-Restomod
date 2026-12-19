unit fMediaFolders;

{ The names of the media folders (snaps, boxes, ...) and their tabs in the media
  panel, for QuickPlay and the bundled tools.  No names in the code, they come from:

  dats\media_type_mapping.csv     the media types and their folders
    ES_type;QP_type               screenshots;snaps  (nothing after the ; : not used)
  dats\MediaFolders.ini           everything else about the types
    [MediaTabs]                   media type = tab, for Populate
    [Link]                        media type = 0: not linked by the tool Softlinks
    [Roles]                       e.g. manual=manuals: the folder for the manual icon
    [MissingMedia]                only for the tool missing_media, see the comment
    [Custom]                      media type = own folder name, kept while the
                                  folders are named like the tabs or types

  Missing files are made from the defaults (MediaTypes_txt and MediaFolders_txt in
  defaults.RES, see 'Defaults Resource').

  The window (TFrmMediaFolders) has a row for each media type; it is step 3 of the
  welcome wizard and in the menu Utilities -> Media Folders.  It writes only these
  two files: folders on disk, links and paths are not touched.

  Read once at start and after saving (LoadMediaFolders).  Used by Populate
  (fMediaPanelOptions), the Card View and the manual icon of the image tabs;
  the tools Softlinks_QP_ES and missing_media read the files too.

  The form is made at run time (no .dfm). }

interface

uses Classes, Controls, Forms, StdCtrls;

type
  TMediaNames = array of String;    //one per media type, in the order of MediaTypes

//reads the files in aCfgDir (dats).  aAllowWrite: makes the missing ones
procedure LoadMediaFolders(const aCfgDir : String; aAllowWrite : Boolean);

//False: no media type has a folder name
function MediaFoldersKnown : Boolean;

//the folder name for a media type, '' if it has none
function MediaFolderOf(const aType : String) : String;

//the folder of the (first) media type with this role ([Roles] in
//dats\MediaFolders.ini), and the folders of all its types
function MediaFolderOfRole(const aRole : String) : String;
procedure GetFoldersOfRole(const aRole : String; List : TStrings);

//the tab of the media panel for a folder name, and the folder name for a tab.
//'' if there is none.
function MediaTabOf(const aFolder : String) : String;
function MediaFolderOfTab(const aTab : String) : String;

//all folder names in the order of the file, each once.  PicturesOnly: without
//the ones of the roles manual and video.
procedure GetMediaFolders(List : TStrings; PicturesOnly : Boolean = False);

//shows the window.  aTabs: the tabs that can be chosen.  True: new names were
//saved (and loaded)
function EditMediaFolders(aOwner : TComponent; aAllowWrite : Boolean; aTabs : TStrings) : Boolean;

type
  TFrmMediaFolders = class(TForm)
  private
    FRadQP, FRadCustom, FRadFrontend : TRadioButton;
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
    function NamesLikeTypes : TMediaNames;
    procedure OKClick(Sender : TObject);
    function NamesValid : Boolean;
    procedure SaveNames;
  public
    constructor CreateFor(aOwner : TComponent; aTabs : TStrings);
    destructor Destroy; override;
  end;

implementation

uses Windows, SysUtils, Graphics, Dialogs, IniFiles, ujWindowsMisc;

const
  FILE_NAME = 'MediaFolders.ini';
  CSV_NAME = 'media_type_mapping.csv';
  FILE_RES = 'MediaFolders_txt';    //the defaults in defaults.RES
  CSV_RES = 'MediaTypes_txt';
  COL_TYPE = 'ES_type';
  COL_FOLDER = 'QP_type';
  SECTION_TABS = 'MediaTabs';
  SECTION_LINKS = 'Link';
  SECTION_ROLES = 'Roles';
  SECTION_CUSTOM = 'Custom';
  NO_TAB = '(none)';
  MISSING_TAB = ' (missing)';
  MAX_ROWS = 14;                    //more media types: the rows are scrolled

var
  CfgDir : String = '';
  Readable : Boolean = False;       //False: a file could not be read
  Folders : TStringList = nil;      //media type=folder
  Tabs : TStringList = nil;         //media type=tab
  Links : TStringList = nil;        //media type=0/1
  Roles : TStringList = nil;        //role=media type(s)
  OwnNames : TStringList = nil;     //media type=own folder name, see [Custom]

{-----------------------------------------------------------------------------}

procedure LoadDefault(const aResource : String; Lines : TStrings);
var
  Stream : TResourceStream;
begin
  Stream := TResourceStream.Create(HInstance, aResource, 'TEXT');
  try
    Lines.LoadFromStream(Stream);
  finally
    FreeAndNil(Stream);
  end;
end;

//reads a file in dats; if it is missing the default is used (and saved)
procedure LoadLines(const aName, aResource : String; aAllowWrite : Boolean; Lines : TStrings);
begin
  Lines.Clear;
  if FileExists(CfgDir + aName) then
  try
    Lines.LoadFromFile(CfgDir + aName);
  except
    on E : Exception do
    begin
      //e.g. open in another program.  The defaults could be wrong here: no names
      Lines.Clear;
      Readable := False;
      MessageDlg('The media folders could not be read:' + #13#10 + E.Message, mtWarning, [mbOK], 0);
    end;
  end
  else
  begin
    LoadDefault(aResource, Lines);
    if aAllowWrite then
    try
      Lines.SaveToFile(CfgDir + aName);
    except
      //tried again at the next start
    end;
  end;
end;

//the cells of a line of the csv.  False: an empty line or a comment
function SplitCsvLine(const aLine : String; Cells : TStringList) : Boolean;
begin
  Result := (Trim(aLine) <> '') and (Copy(Trim(aLine), 1, 1) <> '#');
  Cells.Delimiter := ';';
  Cells.StrictDelimiter := True;
  Cells.DelimitedText := aLine;
end;

//the types and folders in the lines of the csv.  The columns are found by their names.
procedure ReadCsv(Lines : TStrings; List : TStringList);
var
  Cells : TStringList;
  i, ColType, ColFolder : Integer;
  aFolder : String;
begin
  List.Clear;
  Cells := TStringList.Create;
  try
    ColType := -1;
    ColFolder := -1;
    for i := 0 to Lines.Count-1 do
    begin
      if not SplitCsvLine(Lines[i], Cells) then
        Continue;
      if ColType = -1 then
      begin
        //the first line: the names of the columns
        ColType := Cells.IndexOf(COL_TYPE);
        ColFolder := Cells.IndexOf(COL_FOLDER);
        if (ColType = -1) or (ColFolder = -1) then
          Exit;
        Continue;
      end;
      if (ColType >= Cells.Count) or (Trim(Cells[ColType]) = '') then
        Continue;
      aFolder := '';
      if ColFolder < Cells.Count then
        aFolder := Trim(Cells[ColFolder]);
      if List.IndexOfName(Trim(Cells[ColType])) = -1 then
        List.Add(Trim(Cells[ColType]) + '=' + aFolder);
    end;
  finally
    FreeAndNil(Cells);
  end;
end;

//sets the folders in the lines of the csv.  Everything else stays as it is.
procedure SetCsvFolders(Lines, List : TStrings);
var
  Cells : TStringList;
  i, ColType, ColFolder : Integer;
begin
  Cells := TStringList.Create;
  try
    ColType := -1;
    ColFolder := -1;
    for i := 0 to Lines.Count-1 do
    begin
      if not SplitCsvLine(Lines[i], Cells) then
        Continue;
      if ColType = -1 then
      begin
        ColType := Cells.IndexOf(COL_TYPE);
        ColFolder := Cells.IndexOf(COL_FOLDER);
        if (ColType = -1) or (ColFolder = -1) then
          Exit;
        Continue;
      end;
      if (ColType >= Cells.Count) or (List.IndexOfName(Trim(Cells[ColType])) = -1) then
        Continue;
      while Cells.Count <= ColFolder do
        Cells.Add('');
      Cells[ColFolder] := List.Values[Trim(Cells[ColType])];
      Lines[i] := Cells.DelimitedText;
    end;
  finally
    FreeAndNil(Cells);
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

//the lines of a section (with its name), without the empty ones at the end
procedure GetSection(Lines : TStrings; const aSection : String; List : TStrings);
var
  i : Integer;
  InSection : Boolean;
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
  while (List.Count > 0) and (Trim(List[List.Count-1]) = '') do
    List.Delete(List.Count-1);
end;

procedure LoadMediaFolders(const aCfgDir : String; aAllowWrite : Boolean);
var
  Ini : TMemIniFile;
  Lines, Defaults, Section : TStringList;
begin
  CfgDir := IncludeTrailingPathDelimiter(aCfgDir);
  Readable := True;
  Lines := TStringList.Create;
  Defaults := TStringList.Create;
  Section := TStringList.Create;
  Ini := TMemIniFile.Create('');
  try
    LoadLines(CSV_NAME, CSV_RES, aAllowWrite, Lines);
    ReadCsv(Lines, Folders);

    LoadLines(FILE_NAME, FILE_RES, aAllowWrite, Lines);
    //a file without roles: adds the default ones
    GetSection(Lines, SECTION_ROLES, Section);
    if Readable and (Section.Count = 0) then
    begin
      LoadDefault(FILE_RES, Defaults);
      GetSection(Defaults, SECTION_ROLES, Section);
      Lines.Add('');
      Lines.AddStrings(Section);
      if aAllowWrite then
      try
        Lines.SaveToFile(CfgDir + FILE_NAME);
      except
        //tried again at the next start
      end;
    end;
    Ini.SetStrings(Lines);
    ReadIniSection(Ini, SECTION_TABS, Tabs);
    ReadIniSection(Ini, SECTION_LINKS, Links);
    ReadIniSection(Ini, SECTION_ROLES, Roles);
    ReadIniSection(Ini, SECTION_CUSTOM, OwnNames);
  finally
    FreeAndNil(Ini);
    FreeAndNil(Section);
    FreeAndNil(Defaults);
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

procedure GetFoldersOfRole(const aRole : String; List : TStrings);
var
  Types : TStringList;
  i : Integer;
begin
  List.Clear;
  Types := TStringList.Create;
  try
    Types.Delimiter := ';';
    Types.StrictDelimiter := True;
    Types.DelimitedText := Roles.Values[aRole];
    for i := 0 to Types.Count-1 do
      if MediaFolderOf(Trim(Types[i])) <> '' then
        List.Add(MediaFolderOf(Trim(Types[i])));
  finally
    FreeAndNil(Types);
  end;
end;

function MediaFolderOfRole(const aRole : String) : String;
var
  List : TStringList;
begin
  Result := '';
  List := TStringList.Create;
  try
    GetFoldersOfRole(aRole, List);
    if List.Count > 0 then
      Result := List[0];
  finally
    FreeAndNil(List);
  end;
end;

function MediaTabOf(const aFolder : String) : String;
var
  i : Integer;
begin
  Result := '';
  if aFolder = '' then
    Exit;
  for i := 0 to Folders.Count-1 do
    if SameText(Folders.ValueFromIndex[i], aFolder) then
    begin
      Result := Tabs.Values[Folders.Names[i]];
      Exit;
    end;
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
  Others, Part : TStringList;
begin
  List.Clear;
  Others := TStringList.Create;
  Part := TStringList.Create;
  try
    if PicturesOnly then
    begin
      GetFoldersOfRole('manual', Part);
      Others.AddStrings(Part);
      GetFoldersOfRole('video', Part);
      Others.AddStrings(Part);
    end;
    for i := 0 to Folders.Count-1 do
    begin
      Name := Folders.ValueFromIndex[i];
      if (Name <> '') and (not HasText(Others, Name)) and (not HasText(List, Name)) then
        List.Add(Name);
    end;
  finally
    FreeAndNil(Part);
    FreeAndNil(Others);
  end;
end;

{-----------------------------------------------------------------------------}

function EditMediaFolders(aOwner : TComponent; aAllowWrite : Boolean; aTabs : TStrings) : Boolean;
var
  Frm : TFrmMediaFolders;
begin
  Result := False;
  if not aAllowWrite then
  begin
    MessageDlg('The media folders can''t be saved, QuickPlay is on a read-only drive.',
               mtWarning, [mbOK], 0);
    Exit;
  end;

  //the files may have been changed by hand
  LoadMediaFolders(CfgDir, aAllowWrite);
  if not Readable then
    Exit;     //(was shown)
  if Folders.Count = 0 then
  begin
    MessageDlg('There are no media types: ' + CfgDir + CSV_NAME + ' is empty ' +
               '(columns ' + COL_TYPE + ';' + COL_FOLDER + ').', mtWarning, [mbOK], 0);
    Exit;
  end;
  Frm := TFrmMediaFolders.CreateFor(aOwner, aTabs);
  try
    Result := Frm.ShowModal = mrOk;
  finally
    FreeAndNil(Frm);
  end;
  if Result then
    LoadMediaFolders(CfgDir, aAllowWrite);
end;

{-----------------------------------------------------------------------------}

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
  else if SameNames(Current, NamesLikeTypes) then
    FRadFrontend.Checked := True
  else
  begin
    for i := 0 to High(Current) do
      FCustom[i] := Current[i];
    FRadCustom.Checked := True;
  end;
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
  i : Integer;
begin
  Result := NamesLikeTypes;
  for i := 0 to High(Result) do
    if TabOf(i) <> '' then
      Result[i] := TabOf(i);
end;

//the set 'Frontend': named like the media types
function TFrmMediaFolders.NamesLikeTypes : TMediaNames;
var
  i : Integer;
begin
  SetLength(Result, Folders.Count);
  for i := 0 to High(Result) do
    Result[i] := Folders.Names[i];
end;

procedure TFrmMediaFolders.BuildControls;
var
  Unit1, Margin, TabLeft, EditLeft, LinkLeft, Y, RowH, i, W, Rows : Integer;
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
  AddHead('Where are your media?', 0, W);
  Inc(Y, Unit1 * 7 div 4);
  AddLabel(Self, 'In your own folders: choose QuickPlay or Custom.  The tool Softlinks can link the ' +
           'ticked folders into another frontend.', Margin, Y, W, 2);
  Inc(Y, Unit1 * 3);
  AddLabel(Self, 'In the folders of another frontend: choose Frontend.  The paths in QuickPlay point ' +
           'to its folders, no links are needed.', Margin, Y, W, 2);
  Inc(Y, Unit1 * 7 div 2);
  AddLabel(Self, 'Used by Populate (Media Panel Options, path configuration), the Card View, the ' +
           'manual icon and the tools Softlinks and Missing Media.',
           Margin, Y, W, 2);
  Inc(Y, Unit1 * 4);

  FRadQP := AddRadio('&QuickPlay: own folders, named like the tabs');
  FRadCustom := AddRadio('&Custom: own folders, own names');
  FRadFrontend := AddRadio('&Frontend: folders of another frontend, named like the media types');
  Inc(Y, Unit1 div 2);

  AddHead('Media type', 0, TabLeft);
  AddHead('Tab in QuickPlay', TabLeft, EditLeft - TabLeft);
  AddHead('Folder on drive', EditLeft, LinkLeft - EditLeft);
  AddHead('Link', LinkLeft, Unit1 * 4);
  Inc(Y, Unit1 * 2);

  //the rows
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
    AddLabel(Box, Folders.Names[i], 0, i * RowH + 4, TabLeft, 1);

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
    ShowNames(NamesLikeTypes, False)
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
    for k := 0 to i-1 do
      if (TabOf(i) <> '') and SameText(TabOf(i), TabOf(k)) then
      begin
        MessageDlg('The tab "' + TabOf(i) + '" is used twice (' + Folders.Names[k] + ', ' +
                   Folders.Names[i] + ').', mtWarning, [mbOK], 0);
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
  Lines, List : TStringList;
  i : Integer;
begin
  Lines := TStringList.Create;
  List := TStringList.Create;
  try
    for i := 0 to High(FEdits) do
      List.Add(Folders.Names[i] + '=' + Trim(FEdits[i].Text));
    Lines.LoadFromFile(CfgDir + CSV_NAME);
    SetCsvFolders(Lines, List);
    Lines.WriteBOM := True;     //the tools read it as UTF-8
    Lines.SaveToFile(CfgDir + CSV_NAME, TEncoding.UTF8);

    Lines.Clear;
    Lines.LoadFromFile(CfgDir + FILE_NAME);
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
    FreeAndNil(List);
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
  Tabs := TStringList.Create;
  Links := TStringList.Create;
  Roles := TStringList.Create;
  OwnNames := TStringList.Create;

finalization
  FreeAndNil(OwnNames);
  FreeAndNil(Roles);
  FreeAndNil(Links);
  FreeAndNil(Tabs);
  FreeAndNil(Folders);

end.
