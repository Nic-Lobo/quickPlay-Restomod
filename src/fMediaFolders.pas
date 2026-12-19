unit fMediaFolders;

{ The names of the media folders (snaps, boxes, ...) and their tabs in the media
  panel, for QuickPlay and the bundled tools.  No names in the code, they come from:

  tools\media_type_mapping.csv    the media types and their folders
    ES_type;QP_type               screenshots;snaps  (nothing after the ; : not used)
  tools\media_types.ini           what the types are for
    [MediaTabs]                   media type = tab (start values)
    [Roles]                       e.g. box=covers: the tools find the box pictures
  dats\MediaFolders.ini           what was chosen in the window, goes first
    [MediaFolders]                media type = folder on drive
    [MediaTabs]                   media type = tab, for Populate
    [Link]                        media type = 0: not linked by the tool Softlinks
    [MissingMedia]                only for the tool missing_media, see the comment

  The files in tools come from tools\defaults (TQPSettings.CreateToolFiles).

  The window (TFrmMediaFolders) has a row for each media type; it is step 3 of the
  welcome wizard and in the menu Utilities -> Media Folders.  It writes only
  dats\MediaFolders.ini: folders on disk, links and paths are not touched.

  Read once at start and after saving (LoadMediaFolders).  Used by Populate
  (fMediaPanelOptions), the Card View and the manual icon of the image tabs;
  the tools Softlinks_QP_ES, MixImages and missing_media read the files too.

  The form is made at run time (no .dfm). }

interface

uses Classes, Controls, Forms, StdCtrls;

type
  TMediaNames = array of String;    //one per media type, in the order of MediaTypes

//reads the files (aCfgDir: dats, aToolsDir: tools)
procedure LoadMediaFolders(const aCfgDir, aToolsDir : String);

//False: none of the files has a folder name
function MediaFoldersKnown : Boolean;

//the folder name for a media type, '' if it has none
function MediaFolderOf(const aType : String) : String;

//the folder of the (first) media type with this role ([Roles] in
//tools\media_types.ini), and the folders of all its types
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
    FFileName : String;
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
    constructor CreateFor(aOwner : TComponent; const aFileName : String; aTabs : TStrings);
    destructor Destroy; override;
  end;

implementation

uses Windows, SysUtils, Graphics, Dialogs, IniFiles, ujWindowsMisc;

const
  FILE_NAME = 'MediaFolders.ini';
  CSV_NAME = 'media_type_mapping.csv';
  TYPES_NAME = 'media_types.ini';
  SECTION = 'MediaFolders';
  SECTION_TABS = 'MediaTabs';
  SECTION_LINKS = 'Link';
  SECTION_ROLES = 'Roles';
  NO_TAB = '(none)';
  MISSING_TAB = ' (missing)';
  MAX_ROWS = 14;                    //more media types: the rows are scrolled

var
  CfgDir : String = '';
  ToolsDir : String = '';
  Folders : TStringList = nil;      //media type=folder (the csv, then dats)
  CsvFolders : TStringList = nil;   //media type=folder, only the csv
  DefTabs : TStringList = nil;      //media type=tab, start values
  Tabs : TStringList = nil;         //media type=tab, as chosen
  Links : TStringList = nil;        //media type=0/1, as chosen
  Roles : TStringList = nil;        //role=media type(s)

{-----------------------------------------------------------------------------}

//reads the types and folders.  The columns are found by their names.
procedure LoadCsv(const aFile : String; List : TStringList);
var
  Lines, Cells : TStringList;
  i, ColType, ColFolder : Integer;
  aFolder : String;
begin
  List.Clear;
  if not FileExists(aFile) then
    Exit;
  Lines := TStringList.Create;
  Cells := TStringList.Create;
  try
    Cells.Delimiter := ';';
    Cells.StrictDelimiter := True;
    Lines.LoadFromFile(aFile);
    ColType := -1;
    ColFolder := -1;
    for i := 0 to Lines.Count-1 do
    begin
      if (Trim(Lines[i]) = '') or (Copy(Trim(Lines[i]), 1, 1) = '#') then
        Continue;
      Cells.DelimitedText := Lines[i];
      if ColType = -1 then
      begin
        //the first line: the names of the columns
        ColType := Cells.IndexOf('ES_type');
        ColFolder := Cells.IndexOf('QP_type');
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
    FreeAndNil(Lines);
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

procedure LoadMediaFolders(const aCfgDir, aToolsDir : String);
var
  Ini : TMemIniFile;
  Own : TStringList;
  i, k : Integer;
begin
  CfgDir := IncludeTrailingPathDelimiter(aCfgDir);
  ToolsDir := IncludeTrailingPathDelimiter(aToolsDir);
  DefTabs.Clear;
  Roles.Clear;
  Tabs.Clear;
  Links.Clear;

  LoadCsv(ToolsDir + CSV_NAME, CsvFolders);
  Folders.Assign(CsvFolders);

  if FileExists(ToolsDir + TYPES_NAME) then
  begin
    Ini := TMemIniFile.Create(ToolsDir + TYPES_NAME);
    try
      ReadIniSection(Ini, SECTION_TABS, DefTabs);
      ReadIniSection(Ini, SECTION_ROLES, Roles);
    finally
      FreeAndNil(Ini);
    end;
  end;

  if FileExists(CfgDir + FILE_NAME) then
  begin
    Own := TStringList.Create;
    try
      Ini := TMemIniFile.Create(CfgDir + FILE_NAME);
      try
        ReadIniSection(Ini, SECTION, Own);
        ReadIniSection(Ini, SECTION_TABS, Tabs);
        ReadIniSection(Ini, SECTION_LINKS, Links);
      finally
        FreeAndNil(Ini);
      end;
      for i := 0 to Own.Count-1 do
      begin
        k := Folders.IndexOfName(Own.Names[i]);
        if k = -1 then
          Folders.Add(Own[i])
        else
          Folders[k] := Own[i];
      end;
    finally
      FreeAndNil(Own);
    end;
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

//the tab of a media type: the chosen one, else the start value
function TabOfType(const aType : String) : String;
begin
  if Tabs.IndexOfName(aType) <> -1 then
    Result := Tabs.Values[aType]
  else
    Result := DefTabs.Values[aType];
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
      Result := TabOfType(Folders.Names[i]);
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
    if SameText(TabOfType(Folders.Names[i]), aTab) then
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
  LoadMediaFolders(CfgDir, ToolsDir);
  if Folders.Count = 0 then
  begin
    MessageDlg('There are no media types: ' + ToolsDir + CSV_NAME + ' is missing or empty ' +
               '(columns ES_type;QP_type).', mtWarning, [mbOK], 0);
    Exit;
  end;
  Frm := TFrmMediaFolders.CreateFor(aOwner, CfgDir + FILE_NAME, aTabs);
  try
    Result := Frm.ShowModal = mrOk;
  finally
    FreeAndNil(Frm);
  end;
  if Result then
    LoadMediaFolders(CfgDir, ToolsDir);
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

//a new file: the comments and the section for the tool missing_media
procedure NewFileText(Lines : TStrings);
begin
  Lines.Clear;
  Lines.Add('; Names of the media folders, for QuickPlay and the bundled tools.');
  Lines.Add('; Written by QuickPlay: Utilities -> Media Folders');
  Lines.Add('');
  Lines.Add('; media type = folder on drive (empty: not used)');
  Lines.Add('[' + SECTION + ']');
  Lines.Add('');
  Lines.Add('; media type = tab of the media panel, for Populate (empty: no tab)');
  Lines.Add('[' + SECTION_TABS + ']');
  Lines.Add('');
  Lines.Add('; media type = linked into the other frontend by the tool Softlinks (1) or not (0)');
  Lines.Add('[' + SECTION_LINKS + ']');
  Lines.Add('');
  Lines.Add('[MissingMedia]');
  Lines.Add('; Only used by the tool missing_media: further folders to check, separated with ;');
  Lines.Add('ExtraFolders=');
end;

{-----------------------------------------------------------------------------}

constructor TFrmMediaFolders.CreateFor(aOwner : TComponent; const aFileName : String;
  aTabs : TStrings);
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
  FFileName := aFileName;
  FTabs := TStringList.Create;
  FTabs.Assign(aTabs);
  BuildControls;

  //what is used now; the names of the csv as own names if it is one of the sets
  SetLength(Current, Folders.Count);
  SetLength(FCustom, Folders.Count);
  for i := 0 to Folders.Count-1 do
  begin
    FillCombo(i);
    Current[i] := Folders.ValueFromIndex[i];
    FCustom[i] := CsvFolders.Values[Folders.Names[i]];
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

//the choices for a media type.  A chosen tab that does not exist (any more) is
//shown as missing; a start value that does not exist is not used.
procedure TFrmMediaFolders.FillCombo(Index : Integer);
var
  i, Found : Integer;
  Current : String;
begin
  Current := TabOfType(Folders.Names[Index]);
  Found := 0;
  FCombos[Index].Items.Clear;
  FCombos[Index].Items.Add(NO_TAB);
  for i := 0 to FTabs.Count-1 do
  begin
    FCombos[Index].Items.Add(FTabs[i]);
    if SameText(FTabs[i], Current) then
      Found := i + 1;
  end;
  if (Found = 0) and (Current <> '') and (Tabs.IndexOfName(Folders.Names[Index]) <> -1) then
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
    Result := TabOfType(Folders.Names[Index])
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
           'manual icon and the tools Softlinks, MixImages and Missing Media.',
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
  Lines : TStringList;
  i : Integer;
begin
  Lines := TStringList.Create;
  try
    if FileExists(FFileName) then
      Lines.LoadFromFile(FFileName)
    else
      NewFileText(Lines);
    for i := 0 to High(FEdits) do
      SetIniValue(Lines, SECTION, Folders.Names[i], Trim(FEdits[i].Text));
    for i := 0 to High(FEdits) do
      SetIniValue(Lines, SECTION_TABS, Folders.Names[i], TabOf(i));
    for i := 0 to High(FEdits) do
      SetIniValue(Lines, SECTION_LINKS, Folders.Names[i], ZERO_ONE[FLinks[i].Checked]);
    Lines.SaveToFile(FFileName);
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
  CsvFolders := TStringList.Create;
  DefTabs := TStringList.Create;
  Tabs := TStringList.Create;
  Links := TStringList.Create;
  Roles := TStringList.Create;

finalization
  FreeAndNil(Roles);
  FreeAndNil(Links);
  FreeAndNil(Tabs);
  FreeAndNil(DefTabs);
  FreeAndNil(CsvFolders);
  FreeAndNil(Folders);

end.
