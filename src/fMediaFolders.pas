unit fMediaFolders;

{ The names of the media folders (snaps, boxes, ...), for QuickPlay and the
  bundled tools.  They are kept in one place, dats\MediaFolders.ini:

    [MediaFolders]        ES-DE media type = folder on drive
    screenshots=snaps     (nothing after the = : type not used, not linked)
    ...
    [MediaTabs]           ES-DE media type = tab of the media panel, for Populate
    covers=Box            (nothing after the = : no tab)
    ...
    [LinkToES]            ES-DE media type = 0: not linked to ES-DE by the tool
    miximages=0           Softlinks (1 or no entry: linked)
    ...
    [MissingMedia]        only for the tool missing_media, see the comment there

  The window (TFrmMediaFolders) offers two sets of names and own ones; it is
  step 3 of the welcome wizard and in the menu Utilities -> Media Folders.
  It writes only the names: folders on disk and paths are not touched.

  Read once at start and after saving (LoadMediaFolders).  Used by Populate
  (fMediaPanelOptions), the Card View and the manual icon of the image tabs;
  the tools Softlinks_QP_ES, MixImages and missing_media read the file too.

  The form is made at run time (no .dfm). }

interface

uses Classes, Controls, Forms, StdCtrls;

const
  MEDIA_TYPE_COUNT = 11;

type
  TMediaFolderNames = array[0..MEDIA_TYPE_COUNT-1] of String;

const
  //the ES-DE media types (folders in downloaded_media)
  MEDIA_TYPES : TMediaFolderNames =
    ('screenshots', 'titlescreens', 'covers', 'backcovers', 'physicalmedia',
     '3dboxes', 'fanart', 'manuals', 'marquees', 'videos', 'miximages');

//reads dats\MediaFolders.ini (aCfgDir: the folder of settings.ini)
procedure LoadMediaFolders(const aCfgDir : String);

//False: there is no MediaFolders.ini yet
function MediaFoldersKnown : Boolean;

//the folder name for an ES-DE media type, '' if it has none
function MediaFolderOf(const aType : String) : String;

//the tab of the media panel for a folder name, and the folder name for a tab,
//as chosen in the window ([MediaTabs]).  '' if there is none.
function MediaTabOf(const aFolder : String) : String;
function MediaFolderOfTab(const aTab : String) : String;

//all folder names in the order of the file, each once.  PicturesOnly: without
//manuals and videos.
procedure GetMediaFolders(List : TStrings; PicturesOnly : Boolean = False);

//the folder with the manuals; 'manuals' as long as there is no MediaFolders.ini
function ManualsFolder : String;

//shows the window.  aTabs: the tabs that can be chosen.  True: new names were
//saved (and loaded)
function EditMediaFolders(aOwner : TComponent; const aCfgDir : String;
  aAllowWrite : Boolean; aTabs : TStrings) : Boolean;

type
  TFrmMediaFolders = class(TForm)
  private
    FFileName : String;
    FRadQP, FRadES, FRadCustom : TRadioButton;
    FTabs : TStringList;            //the tabs that can be chosen
    FCombos : array[0..MEDIA_TYPE_COUNT-1] of TComboBox;
    FEdits : array[0..MEDIA_TYPE_COUNT-1] of TEdit;
    FLinks : array[0..MEDIA_TYPE_COUNT-1] of TCheckBox;
    FCustom : TMediaFolderNames;    //own names (kept while a set is shown)
    FShowing : Boolean;             //the fields are being filled
    procedure BuildControls;
    procedure ShowNames(const Names : TMediaFolderNames; CanEdit : Boolean);
    procedure ChoiceClick(Sender : TObject);
    procedure EditChange(Sender : TObject);
    procedure ComboChange(Sender : TObject);
    procedure FillCombo(Index : Integer);
    function TabOf(Index : Integer) : String;
    function NamesLikeTabs : TMediaFolderNames;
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
  SECTION = 'MediaFolders';
  SECTION_TABS = 'MediaTabs';
  SECTION_LINKS = 'LinkToES';
  NO_TAB = '(none)';
  MISSING_TAB = ' (missing)';

  //the tabs as long as none were chosen (same order as MEDIA_TYPES)
  DEFAULT_TABS : TMediaFolderNames =
    ('ScreenShots', 'Titles', 'Box', 'Back', 'Cart', '', '', '', 'Marquees', '', 'MixImages');

  //the ES-DE names, and the start values of own names (same order).  The set
  //'QuickPlay' is made of the chosen tabs, see NamesLikeTabs.  The tool MixImages
  //saves its pictures in the folder of miximages.
  NAMES_ES : TMediaFolderNames =
    ('screenshots', 'titlescreens', 'covers', 'backcovers', 'physicalmedia',
     '3dboxes', 'fanart', 'manuals', 'marquees', 'videos', 'miximages');
  NAMES_CUSTOM : TMediaFolderNames =
    ('snaps', 'titles', 'boxes', 'backs', 'carts',
     '3dboxes', 'fanart', 'manuals', 'marquees', 'videos', 'miximages');

var
  Folders : TStringList = nil;      //media type=folder, as in the file
  Tabs : TStringList = nil;         //media type=tab, as in the file
  Links : TStringList = nil;        //media type=0/1, as in the file

{-----------------------------------------------------------------------------}

procedure LoadMediaFolders(const aCfgDir : String);
var
  Ini : TMemIniFile;
  Keys : TStringList;
  i : Integer;
begin
  Folders.Clear;
  Tabs.Clear;
  Links.Clear;
  if not FileExists(IncludeTrailingPathDelimiter(aCfgDir) + FILE_NAME) then
    Exit;
  Keys := TStringList.Create;
  try
    Ini := TMemIniFile.Create(IncludeTrailingPathDelimiter(aCfgDir) + FILE_NAME);
    try
      Ini.ReadSection(SECTION, Keys);
      for i := 0 to Keys.Count-1 do
        Folders.Add(Trim(Keys[i]) + '=' + Trim(Ini.ReadString(SECTION, Keys[i], '')));
      Keys.Clear;
      Ini.ReadSection(SECTION_TABS, Keys);
      for i := 0 to Keys.Count-1 do
        Tabs.Add(Trim(Keys[i]) + '=' + Trim(Ini.ReadString(SECTION_TABS, Keys[i], '')));
      Keys.Clear;
      Ini.ReadSection(SECTION_LINKS, Keys);
      for i := 0 to Keys.Count-1 do
        Links.Add(Trim(Keys[i]) + '=' + Trim(Ini.ReadString(SECTION_LINKS, Keys[i], '')));
    finally
      FreeAndNil(Ini);
    end;
  finally
    FreeAndNil(Keys);
  end;
end;

function MediaFoldersKnown : Boolean;
begin
  Result := Folders.Count > 0;
end;

function MediaFolderOf(const aType : String) : String;
begin
  Result := Folders.Values[aType];
end;

//the tab of a media type: the chosen one, else the default one
function TabOfType(const aType : String) : String;
var
  i : Integer;
begin
  Result := '';
  if Tabs.IndexOfName(aType) <> -1 then
    Result := Tabs.Values[aType]
  else
    for i := 0 to MEDIA_TYPE_COUNT-1 do
      if SameText(MEDIA_TYPES[i], aType) then
        Result := DEFAULT_TABS[i];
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

procedure GetMediaFolders(List : TStrings; PicturesOnly : Boolean);
var
  i, k : Integer;
  Name : String;
  Found : Boolean;
begin
  List.Clear;
  for i := 0 to Folders.Count-1 do
  begin
    if PicturesOnly and (SameText(Folders.Names[i], 'manuals') or
                         SameText(Folders.Names[i], 'videos')) then
      Continue;
    Name := Folders.ValueFromIndex[i];
    if Name = '' then
      Continue;
    Found := False;
    for k := 0 to List.Count-1 do
      if SameText(List[k], Name) then
        Found := True;
    if not Found then
      List.Add(Name);
  end;
end;

function ManualsFolder : String;
begin
  if MediaFoldersKnown then
    Result := MediaFolderOf('manuals')
  else
    Result := 'manuals';
end;

{-----------------------------------------------------------------------------}

function EditMediaFolders(aOwner : TComponent; const aCfgDir : String;
  aAllowWrite : Boolean; aTabs : TStrings) : Boolean;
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

  //the file may have been changed by hand
  LoadMediaFolders(aCfgDir);
  Frm := TFrmMediaFolders.CreateFor(aOwner, IncludeTrailingPathDelimiter(aCfgDir) + FILE_NAME, aTabs);
  try
    Result := Frm.ShowModal = mrOk;
  finally
    FreeAndNil(Frm);
  end;
  if Result then
    LoadMediaFolders(aCfgDir);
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
  Lines.Add('; ES-DE media type = folder on drive (empty: not used, not linked)');
  Lines.Add('[' + SECTION + ']');
  Lines.Add('');
  Lines.Add('; ES-DE media type = tab of the media panel, for Populate (empty: no tab)');
  Lines.Add('[' + SECTION_TABS + ']');
  Lines.Add('');
  Lines.Add('; ES-DE media type = linked to ES-DE by the tool Softlinks (1) or not (0)');
  Lines.Add('[' + SECTION_LINKS + ']');
  Lines.Add('');
  Lines.Add('[MissingMedia]');
  Lines.Add('; Only used by the tool missing_media: further folders to check.');
  Lines.Add('; Not used by QuickPlay, not linked to ES-DE. Separate them with ;');
  Lines.Add('; e.g. ExtraFolders=maps;flyers');
  Lines.Add('ExtraFolders=');
end;

{-----------------------------------------------------------------------------}

constructor TFrmMediaFolders.CreateFor(aOwner : TComponent; const aFileName : String;
  aTabs : TStrings);
var
  i : Integer;
  Now : TMediaFolderNames;

  function SameNames(const A, B : TMediaFolderNames) : Boolean;
  var
    k : Integer;
  begin
    Result := True;
    for k := 0 to MEDIA_TYPE_COUNT-1 do
      if not SameText(A[k], B[k]) then
        Result := False;
  end;

begin
  inherited CreateNew(aOwner);    //no .dfm
  FFileName := aFileName;
  FTabs := TStringList.Create;
  FTabs.Assign(aTabs);
  BuildControls;
  for i := 0 to MEDIA_TYPE_COUNT-1 do
    FillCombo(i);

  //what is saved now; without a file the first set is shown
  FCustom := NAMES_CUSTOM;
  if not MediaFoldersKnown then
    FRadQP.Checked := True
  else
  begin
    for i := 0 to MEDIA_TYPE_COUNT-1 do
      Now[i] := MediaFolderOf(MEDIA_TYPES[i]);
    if SameNames(Now, NamesLikeTabs) then
      FRadQP.Checked := True
    else if SameNames(Now, NAMES_ES) then
      FRadES.Checked := True
    else
    begin
      FCustom := Now;
      FRadCustom.Checked := True;
    end;
  end;
  ChoiceClick(nil);
end;

destructor TFrmMediaFolders.Destroy;
begin
  FreeAndNil(FTabs);
  inherited;
end;

//the choices for a media type.  A chosen tab that does not exist (any more) is
//shown as missing; a default one that does not exist is not used.
procedure TFrmMediaFolders.FillCombo(Index : Integer);
var
  i, Found : Integer;
  Current : String;
begin
  Current := TabOfType(MEDIA_TYPES[Index]);
  Found := 0;
  FCombos[Index].Items.Clear;
  FCombos[Index].Items.Add(NO_TAB);
  for i := 0 to FTabs.Count-1 do
  begin
    FCombos[Index].Items.Add(FTabs[i]);
    if SameText(FTabs[i], Current) then
      Found := i + 1;
  end;
  if (Found = 0) and (Current <> '') and (Tabs.IndexOfName(MEDIA_TYPES[Index]) <> -1) then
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
    Result := TabOfType(MEDIA_TYPES[Index])
  else if i > 0 then
    Result := FTabs[i-1];
end;

//the set 'QuickPlay': named like the tabs, types without a tab as in ES-DE
function TFrmMediaFolders.NamesLikeTabs : TMediaFolderNames;
var
  i : Integer;
begin
  for i := 0 to MEDIA_TYPE_COUNT-1 do
  begin
    Result[i] := NAMES_ES[i];
    if TabOf(i) <> '' then
      Result[i] := TabOf(i);
  end;
end;

procedure TFrmMediaFolders.BuildControls;
var
  Unit1, Margin, TabLeft, EditLeft, LinkLeft, Y, RowH, i, W : Integer;
  F : TFont;
  Lbl : TLabel;
  Btn : TButton;

  function AddLabel(const aCaption : String; X, aTop, aWidth, aLines : Integer) : TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := Self;
    Result.AutoSize := False;
    Result.WordWrap := aLines > 1;
    Result.Caption := aCaption;
    Result.SetBounds(X, aTop, aWidth, aLines * (Unit1 * 3 div 2));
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
  W := Unit1 * 51;
  RowH := Unit1 * 2 + 4;
  TabLeft := Margin + Unit1 * 12;
  EditLeft := Margin + Unit1 * 27;
  LinkLeft := Margin + Unit1 * 42;
  ClientWidth := W + 2 * Margin;

  Y := Margin;
  AddLabel('How are the folders with your screenshots, boxes, ... named, and in which tab ' +
           'of the media panel are they shown?' + #13#10 +
           'Used in QuickPlay by Populate (Media Panel Options, path configuration), by the ' +
           'choice of pictures in the Card View and by the manual icon.  Used by the tools ' +
           'Softlinks, MixImages and Missing Media.',
           Margin, Y, W, 5);
  Inc(Y, Unit1 * 8);

  FRadQP := AddRadio('&QuickPlay: named like the tabs of the media panel');
  FRadES := AddRadio('&ES-DE: named like the ES-DE media folders');
  FRadCustom := AddRadio('&Custom: own names');
  Inc(Y, Unit1 div 2);

  Lbl := AddLabel('ES-DE media type', Margin, Y, TabLeft - Margin, 1);
  Lbl.Font.Style := [fsBold];
  Lbl := AddLabel('Tab in QuickPlay', TabLeft, Y, EditLeft - TabLeft, 1);
  Lbl.Font.Style := [fsBold];
  Lbl := AddLabel('Folder on drive', EditLeft, Y, LinkLeft - EditLeft, 1);
  Lbl.Font.Style := [fsBold];
  Lbl := AddLabel('Link to ES-DE', LinkLeft, Y, W + Margin - LinkLeft, 1);
  Lbl.Font.Style := [fsBold];
  Inc(Y, Unit1 * 2);

  for i := 0 to MEDIA_TYPE_COUNT-1 do
  begin
    AddLabel(MEDIA_TYPES[i], Margin, Y + 4, TabLeft - Margin, 1);
    FCombos[i] := TComboBox.Create(Self);
    FCombos[i].Parent := Self;
    FCombos[i].Style := csDropDownList;
    FCombos[i].DropDownCount := 20;
    FCombos[i].SetBounds(TabLeft, Y, EditLeft - TabLeft - Unit1, FCombos[i].Height);
    FCombos[i].OnChange := ComboChange;
    FEdits[i] := TEdit.Create(Self);
    FEdits[i].Parent := Self;
    FEdits[i].SetBounds(EditLeft, Y, LinkLeft - EditLeft - Unit1, FEdits[i].Height);
    FEdits[i].OnChange := EditChange;
    FLinks[i] := TCheckBox.Create(Self);
    FLinks[i].Parent := Self;
    FLinks[i].Caption := '';
    FLinks[i].Checked := Links.Values[MEDIA_TYPES[i]] <> '0';
    FLinks[i].SetBounds(LinkLeft, Y + 2, Unit1 * 2, Unit1 * 3 div 2);
    Inc(Y, RowH);
  end;

  Lbl := AddLabel('Link to ES-DE: used by the tool Softlinks.  ES-DE can write into linked folders, ' +
                  'e.g. its own miximages over the ones of the tool MixImages.' + #13#10 +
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

procedure TFrmMediaFolders.ShowNames(const Names : TMediaFolderNames; CanEdit : Boolean);
var
  i : Integer;
begin
  FShowing := True;
  try
    for i := 0 to MEDIA_TYPE_COUNT-1 do
    begin
      FEdits[i].Text := Names[i];
      FEdits[i].Enabled := CanEdit;
    end;
  finally
    FShowing := False;
  end;
end;

procedure TFrmMediaFolders.ChoiceClick(Sender : TObject);
begin
  if FRadQP.Checked then
    ShowNames(NamesLikeTabs, False)
  else if FRadES.Checked then
    ShowNames(NAMES_ES, False)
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
  for i := 0 to MEDIA_TYPE_COUNT-1 do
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
  for i := 0 to MEDIA_TYPE_COUNT-1 do
  begin
    if FCombos[i].ItemIndex > FTabs.Count then
    begin
      MessageDlg('The tab "' + TabOf(i) + '" (' + MEDIA_TYPES[i] + ') does not exist in the media ' +
                 'panel.  Please choose another one or ' + NO_TAB + '.', mtWarning, [mbOK], 0);
      Exit;
    end;
    for k := 0 to i-1 do
      if (TabOf(i) <> '') and SameText(TabOf(i), TabOf(k)) then
      begin
        MessageDlg('The tab "' + TabOf(i) + '" is used twice (' + MEDIA_TYPES[k] + ', ' +
                   MEDIA_TYPES[i] + ').', mtWarning, [mbOK], 0);
        Exit;
      end;

    S := Trim(FEdits[i].Text);
    for k := 1 to Length(BAD_CHARS) do
      if Pos(BAD_CHARS[k], S) > 0 then
      begin
        MessageDlg('"' + S + '" (' + MEDIA_TYPES[i] + ') is not a folder name.  These characters ' +
                   'can''t be used:  ' + BAD_CHARS, mtWarning, [mbOK], 0);
        Exit;
      end;
    if (S <> '') and (S[Length(S)] = '.') then
    begin
      MessageDlg('"' + S + '" (' + MEDIA_TYPES[i] + ') is not a folder name: it ends with a dot.',
                 mtWarning, [mbOK], 0);
      Exit;
    end;
    for k := 0 to i-1 do
    begin
      Other := Trim(FEdits[k].Text);
      if (S <> '') and SameText(S, Other) then
      begin
        MessageDlg('The folder "' + S + '" is used twice (' + MEDIA_TYPES[k] + ', ' +
                   MEDIA_TYPES[i] + ').', mtWarning, [mbOK], 0);
        Exit;
      end;
    end;
  end;
  Result := True;
end;

procedure TFrmMediaFolders.SaveNames;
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
    for i := 0 to MEDIA_TYPE_COUNT-1 do
      SetIniValue(Lines, SECTION, MEDIA_TYPES[i], Trim(FEdits[i].Text));
    for i := 0 to MEDIA_TYPE_COUNT-1 do
      SetIniValue(Lines, SECTION_TABS, MEDIA_TYPES[i], TabOf(i));
    for i := 0 to MEDIA_TYPE_COUNT-1 do
      if FLinks[i].Checked then
        SetIniValue(Lines, SECTION_LINKS, MEDIA_TYPES[i], '1')
      else
        SetIniValue(Lines, SECTION_LINKS, MEDIA_TYPES[i], '0');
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
  Tabs := TStringList.Create;
  Links := TStringList.Create;

finalization
  FreeAndNil(Links);
  FreeAndNil(Tabs);
  FreeAndNil(Folders);

end.
