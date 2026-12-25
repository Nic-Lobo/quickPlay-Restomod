unit fOptions;

interface

uses
  Windows, Sysutils, Classes, Controls, Forms, graphics,
  Dialogs, StdCtrls, Buttons, ExtCtrls, ComCtrls, VirtualTrees, VirtualTrees.Types,
  Mask, GraphicEX, JvExMask, JvSpin, Spin, Menus, fJWinFontForm;
                      
type
  TPrefForm = class(TJWinFontForm)
    BtnOk: TButton;
    BtnCancel: TButton;
    PgeOptions: TPageControl;
    TabGeneral: TTabSheet;
    GrpGeneral: TGroupBox;
    ChkRunDlg: TCheckBox;
    ChkMinimise: TCheckBox;
    ChkAutoDel: TCheckBox;
    ChkClearFilter: TCheckBox;
    ChkJoy: TCheckBox;
    GrpMedia: TGroupBox;
    lblVideoDelay: TLabel;
    lblVideoSeconds: TLabel;
    lblRandomAfter: TLabel;
    lblRandomSeconds: TLabel;
    ChkVideoEnabled: TCheckBox;
    TxtVideoDelay: TSpinEdit;
    ChkVideoSound: TCheckBox;
    ChkRandomEnabled: TCheckBox;
    TxtRandomDelay: TSpinEdit;
    GrpDefaultIni: TPanel;
    BtnDelReg: TButton;
    GrpReset: TPanel;
    LblResetTots: TLabel;
    BtnReset: TButton;
    ChkRememberROM: TCheckBox;
    ChkOldMini: TCheckBox;
    TabRatings: TTabSheet;
    radRatingsRange: TRadioButton;
    radRatingsStars: TRadioButton;
    radRatingsDefault: TRadioButton;
    RadRatingsCustom: TRadioButton;
    TxtRangeLow: TSpinEdit;
    TxtRangeHigh: TSpinEdit;
    lbllowtohigh: TLabel;
    MemoRatingsCustom: TMemo;
    lblCustomInstructions: TLabel;
    PanHeader: TPanel;
    lblHeader: TLabel;
    Image1: TImage;
    TabSheet1: TTabSheet;
    BtnSystem: TButton;
    BtnEditGoodMerge: TButton;
    BtnEditLang: TButton;
    BtnEditTypes: TButton;
    memoFile: TMemo;
    BtnTextSave: TButton;
    TabSysFileExt: TTabSheet;
    LstSysFileExt: TListBox;
    GrpSysFileExt: TGroupBox;
    MemoFileExts: TMemo;
    ChkFileExtCompression: TCheckBox;
    PopupSysFileExt: TPopupMenu;
    MnuRefresh: TMenuItem;
    BtnSysFileExtSave: TButton;
    lblSysFileEditor: TLabel;
    CmbPwrSchemes: TComboBox;
    TabEmuOpt: TTabSheet;
    CmbExtractDest: TComboBox;
    lblUncompress: TLabel;
    lblGlobalDesc: TLabel;
    lblPowerScheme: TLabel;
    chkUpdatesOnStart: TCheckBox;
    procedure chkUpdatesOnStartClick(Sender: TObject);
    procedure BtnSysFileExtSaveClick(Sender: TObject);
    procedure LstSysFileExtClick(Sender: TObject);
    procedure MnuRefreshClick(Sender: TObject);
    procedure BtnTextSaveClick(Sender: TObject);
    procedure BtnEditGoodMergeClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure BtnOKClick(Sender: TObject);
    procedure BtnSystemClick(Sender: TObject);
    procedure BtnResetClick(Sender: TObject);
    procedure BtnDelRegClick(Sender: TObject);
    procedure BtnEditLangClick(Sender: TObject);
    procedure BtnEditTypesClick(Sender: TObject);
    procedure GenericChangeForRatings(Sender : TObject);
  private
    _LoadedFile : TFileName;
    _DataChanged : Boolean;
    BtnRename : TButton;
    ChkVideoBackground : TCheckBox;  //made at run time, in the 'Media Panel' group
    procedure LoadSystemsFileExtList();
    Procedure ShowSettings();
    procedure UpdateRenameButton();
    procedure BtnRenameClick(Sender: TObject);
    function RenameSystem(const OldName, NewName : String) : String;
    function RenameRomField(const OldName, NewName : String; IsLanguage : Boolean) : Integer;
    function RemovedSystemsInUse() : String;
    { Private declarations }
  public
    { Public declarations }
    Procedure SaveSettings();
    //True if a rename changed emulators, media panel settings or ROM lists,
    //so the main window has to reload them.
    Property DataChanged : Boolean read _DataChanged;
  end;

implementation

uses fMain, fTxtEditor, uJUtilities, uRomList, inifiles, uRomUtils, uQPConst, uEmu, uEmuList,
  uSettings, uQPMiscTypes, ujPowerSchemes;

{$R *.DFM}
{-----------------------------------------------------------------------------}

procedure TPrefForm.LoadSystemsFileExtList();
begin
  LstSysFileExt.Items.Clear;
  LstSysFileExt.Items.LoadFromFile(MainFrm.Settings.Paths.SystemsFile);
end;

{-----------------------------------------------------------------------------}

Procedure TPrefForm.SaveSettings();
begin

    //General Options
    With MainFrm do
    begin
      Settings.CheckForUpdatesOnStart := chkUpdatesOnStart.Checked;
      Settings.AutoDelROMs := ChkAutoDel.Checked;
      Settings.MiniOnRun := ChkMinimise.Checked;
      Settings.UseOldMini := ChkOldMini.Checked;
      Settings.UseRunDlg := ChkRunDlg.Checked;
      Settings.ClearFilter := ChkClearFilter.Checked;
      Settings.Joy := ChkJoy.Checked;
      Settings.VideoEnabled := ChkVideoEnabled.Checked;
      Settings.VideoDelay := TxtVideoDelay.Value;
      Settings.RandomEnabled := ChkRandomEnabled.Checked;
      Settings.RandomDelay := TxtRandomDelay.Value;
      Settings.VideoSound := ChkVideoSound.Checked;
      Settings.VideoInBackground := ChkVideoBackground.Checked;
      Settings.RememberLast := ChkRememberROM.Checked;

      Settings.RunOptions.ExtractMode := TQPExtractDest(CmbExtractDest.ItemIndex);
      Settings.RunOptions.GeneralPowerScheme := CmbPwrSchemes.Text;

      if RadRatingsDefault.Checked then
        Settings.RatingsMode := qprDefault
      else if RadRatingsStars.Checked then
        Settings.RatingsMode := qprStars
      else if RadRatingsRange.Checked then
      begin
        Settings.RatingsMode := qprNumeric;
        Settings.RatingsLow := TxtRangeLow.Value;
        Settings.RatingsHigh := TxtRangeHigh.Value;
      end
      else if RadRatingsCustom.Checked then
      begin
        Settings.RatingsMode := qprCustom;
        Settings.RatingsCustom.Clear;
        Settings.RatingsCustom.AddStrings(memoRatingsCustom.Lines);
      end
      else //it should NEVER get this far.. revert to default.
        Settings.RatingsMode := qprDefault;

      //now call the SAVE method for the settings variable.
      Settings.SaveAllSettings();
    end;
end;

{-----------------------------------------------------------------------------}

Procedure TPrefForm.ShowSettings();
var
  Tmp : TStrings;
begin

  with MainFrm do
  begin
    //general options
    CmbPwrSchemes.Clear;
    CmbPwrSchemes.Items.Add(QP_DONT_CHANGE);

    Tmp := TStringList.Create;
    try
      ujPowerSchemes.PowerSchemesToStrings(Tmp);
      CmbPwrSchemes.Items.AddStrings(Tmp);
      CmbPwrSchemes.ItemIndex := CmbPwrSchemes.Items.IndexOf(Settings.RunOptions.GeneralPowerScheme);
    finally
      FreeAndNil(Tmp);
    end;

    chkUpdatesOnStart.Checked := Settings.CheckForUpdatesOnStart;
    ChkAutoDel.Checked := Settings.AutoDelRoms;
    ChkMinimise.Checked := Settings.MiniOnRun;
    ChkOldMini.Checked := Settings.UseOldMini;
    ChkRunDlg.Checked := Settings.UseRunDlg;
    ChkClearFilter.Checked := Settings.ClearFilter;
    ChkJoy.Checked := Settings.Joy;
    ChkVideoEnabled.Checked := Settings.VideoEnabled;
    TxtVideoDelay.Value := Settings.VideoDelay;
    ChkRandomEnabled.Checked := Settings.RandomEnabled;
    TxtRandomDelay.Value := Settings.RandomDelay;
    ChkVideoSound.Checked := Settings.VideoSound;
    ChkVideoBackground.Checked := Settings.VideoInBackground;
    ChkRememberROM.Checked := Settings.RememberLast;

    CmbExtractDest.ItemIndex := Integer(Settings.RunOptions.ExtractMode);

    Case MainFrm.Settings.RatingsMode of
      qprDefault : RadRatingsDefault.Checked := True;
      qprStars : RadRatingsStars.Checked := True;
      qprNumeric : RadRatingsRange.Checked := True;
      qprCustom : RadRatingsCustom.Checked := True;
    end;
    Self.TxtRangeLow.Value := Settings.RatingsLow;
    Self.TxtRangeHigh.Value := Settings.RatingsHigh;
    memoRatingsCustom.Lines.AddStrings(Settings.RatingsCustom);

  end; //end of WITH statement

end;

{-----------------------------------------------------------------------------}

procedure TPrefForm.BtnOKClick(Sender: TObject);
begin
  SaveSettings();
end;

{-----------------------------------------------------------------------------}

procedure TPrefForm.BtnSystemClick(Sender: TObject);
begin
  memoFile.Lines.Clear;

  if not FileExists(MainFrm.Settings.Paths.SystemsFile) then
    MainFrm.Settings.CreateSysDat(MainFrm.Settings.Paths.SystemsFile);
    
  memoFile.Lines.LoadFromFile(MainFrm.Settings.Paths.SystemsFile);
  _LoadedFile := MainFrm.Settings.Paths.SystemsFile;
  UpdateRenameButton();
end;

{-----------------------------------------------------------------------------}

procedure TPrefForm.BtnResetClick(Sender: TObject);
var
  i, e : integer;
  ROMFiles : TSTringList;
  TmpList : TQPROMList;
begin
  ROMFiles := TStringList.Create;
  Try
    uROMUtils.GetAllROMFiles(ROMFiles);

    TmpList := TQPROMlist.Create(MainFrm.Settings.AllowWrite);
    try
      for i := 0 to ROMFiles.Count-1 do
      begin

        TmpList.LoadFromFile(ROMFiles[i]);
        for e := 0 to TmpList.Count-1 do
          TmpList[e].NumPlay := 0;

        TmpList.SaveToFile();

      end;  //end of FOR block

      TmpList.Clear;
      
    finally
      FreeAndNil(TmpList);
    end;
                      
  Finally
    FreeAndNil(ROMFiles);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TPrefForm.BtnDelRegClick(Sender: TObject);
begin
  //sets the options of this page to their defaults (as for a new installation).
  //Nothing is saved yet: OK keeps them, Cancel keeps the old ones.  (Before, the
  //whole settings.ini was overwritten while QuickPlay kept its settings, so OK
  //wrote them back and Cancel lost e.g. the MAME paths at the next start.)
  chkUpdatesOnStart.Checked := True;
  ChkAutoDel.Checked := False;
  ChkMinimise.Checked := True;
  ChkOldMini.Checked := False;
  ChkRunDlg.Checked := False;
  ChkClearFilter.Checked := True;
  ChkRememberROM.Checked := True;
  ChkJoy.Checked := False;

  ChkVideoEnabled.Checked := True;
  TxtVideoDelay.Value := 3;
  ChkVideoSound.Checked := False;
  ChkVideoBackground.Checked := True;
  ChkRandomEnabled.Checked := False;
  TxtRandomDelay.Value := 30;
end;

{-----------------------------------------------------------------------------}

procedure TPrefForm.BtnEditLangClick(Sender: TObject);
begin
  memoFile.Lines.Clear;

  if not FileExists(MainFrm.Settings.Paths.LanguageFile) then
    MainFrm.Settings.CreateLanguage(MainFrm.Settings.Paths.LanguageFile);

  memoFile.Lines.LoadFromFile(MainFrm.Settings.Paths.LanguageFile);
  _LoadedFile := MainFrm.Settings.Paths.LanguageFile;
  UpdateRenameButton();
end;

{-----------------------------------------------------------------------------}

procedure TPrefForm.BtnEditTypesClick(Sender: TObject);
begin
  memoFile.Lines.Clear;

  if not FileExists(MainFrm.Settings.Paths.GameTypeFile) then
    MainFrm.Settings.CreateTypeDat(MainFrm.Settings.Paths.GameTypeFile);
    
  memoFile.Lines.LoadFromFile(MainFrm.Settings.Paths.GameTypeFile);
  _LoadedFile := MainFrm.Settings.Paths.GameTypeFile;
  UpdateRenameButton();
end;

{-----------------------------------------------------------------------------}

procedure TPrefForm.FormCreate(Sender: TObject);
begin
  //'Media Panel' group: next to 'Play videos with sound' (before showsettings,
  //which sets it)
  ChkVideoBackground := TCheckBox.Create(Self);
  ChkVideoBackground.Parent := GrpMedia;
  ChkVideoBackground.SetBounds(TxtVideoDelay.Parent.ClientWidth div 2 + 4, ChkVideoSound.Top,
                               TxtVideoDelay.Parent.ClientWidth div 2 - 12, ChkVideoSound.Height);
  ChkVideoBackground.Caption := 'Keep playing in the background';
  ChkVideoBackground.Hint := 'Videos keep playing when another program is in front (a game or' + #13#10 +
                             'a tool started from QuickPlay always stops them)';
  ChkVideoBackground.ShowHint := True;
  ChkVideoBackground.TabOrder := ChkVideoSound.TabOrder + 1;

  PgeOptions.ActivePageIndex := 0;
  Self.LoadSystemsFileExtList();
  showsettings();

  //'Rename...' next to 'Save' in the core file editor
  BtnRename := TButton.Create(Self);
  BtnRename.Parent := BtnTextSave.Parent;
  BtnRename.Caption := '&Rename...';
  BtnRename.Width := BtnTextSave.Width + 20;
  BtnRename.Height := BtnTextSave.Height;
  BtnRename.Top := BtnTextSave.Top;
  BtnRename.Left := BtnTextSave.Left - BtnRename.Width - 8;
  BtnRename.Hint := 'Renames the entry in the line with the cursor everywhere it is used'#13#10 +
                    '(systems: emulators, media panel, file extensions; game types and' +
                    ' languages: all ROM lists)';
  BtnRename.ShowHint := True;
  BtnRename.OnClick := BtnRenameClick;
  BtnRename.Enabled := False;
end;

{-----------------------------------------------------------------------------}

procedure TPrefForm.GenericChangeForRatings(Sender : TObject);
begin
  TxtRangeLow.Enabled := RadRatingsRange.Checked;
  TxtRangeHigh.Enabled := RadRatingsRange.Checked;
  memoRatingsCustom.Enabled := RadRatingsCustom.Checked;
end;

{-----------------------------------------------------------------------------}

procedure TPrefForm.BtnEditGoodMergeClick(Sender: TObject);
begin
  memoFile.Lines.Clear;

  if not FileExists(MainFrm.Settings.Paths.GoodMergeFile) then
    MainFrm.Settings.CreateGoodCodes(MainFrm.Settings.Paths.GoodMergeFile);

  memoFile.Lines.LoadFromFile(MainFrm.Settings.Paths.GoodMergeFile);
  _LoadedFile := MainFrm.Settings.Paths.GoodMergeFile;
  UpdateRenameButton();
end;

{-----------------------------------------------------------------------------}

procedure TPrefForm.BtnTextSaveClick(Sender: TObject);
var
  InUse : String;
begin
  if _LoadedFile = '' then
    Exit;

  //systems that disappear from the list but are still used by emulators
  //lose their media panel settings etc.: warn and point to 'Rename...'.
  if SameText(_LoadedFile, MainFrm.Settings.Paths.SystemsFile) then
  begin
    InUse := RemovedSystemsInUse();
    if InUse <> '' then
      if MessageDlg('These systems are no longer in the list, but emulators still use them:' +
           #13#10#13#10 + InUse + #13#10 +
           'The emulators, media panel settings and file extensions keep the old name.' + #13#10 +
           'To rename a system use ''Rename...'' instead.' + #13#10#13#10 + 'Save anyway?',
           mtWarning, [mbYes, mbNo], 0) <> mrYes then
        Exit;
  end;

  memoFile.Lines.SaveToFile(_LoadedFile);
end;

procedure TPrefForm.chkUpdatesOnStartClick(Sender: TObject);
begin

end;

{-----------------------------------------------------------------------------}

procedure TPrefForm.MnuRefreshClick(Sender: TObject);
begin
  Self.LoadSystemsFileExtList();
end;

{-----------------------------------------------------------------------------}

procedure TPrefForm.LstSysFileExtClick(Sender: TObject);
var
  Ini : TMemIniFile;
  Values : TStrings;
  SelSys : String;
  i : integer;
begin

  memoFileExts.Lines.Clear;
  ChkFileExtCompression.Checked := True;

  if LstSysFileExt.ItemIndex = -1 then
    exit;
    
  SelSys := LstSysFileExt.Items[LstSysFileExt.ItemIndex];

  Ini := TMemIniFile.Create(MainFrm.Settings.Paths.SysFileExtFile);
  try
    ChkFileExtCompression.Checked := Ini.ReadBool(SelSys, 'addCompression', True);

    Values := TStringList.Create;
    try
      if Ini.SectionExists(SelSys) then
        Ini.ReadSection(SelSys, Values);

      for i := 0 to Values.Count-1 do
      begin
        if Not AnsiSameText(Values[i], 'addCompression') then
          MemoFileExts.Lines.Add(Ini.ReadString(SelSys, Values[i], ''));
      end;
      
    finally
      FreeAndNil(Values);
    end;
  finally
    FreeAndNil(ini);
  end;

end;

{-----------------------------------------------------------------------------}

procedure TPrefForm.BtnSysFileExtSaveClick(Sender: TObject);
var
  Ini : TMemIniFile;
  SelSys : String;
  i : Integer;
begin

  if LstSysFileExt.ItemIndex <> -1 then
  begin

    SelSys := LstSysFileExt.Items[LstSysFileExt.ItemIndex];
    Ini := TMemIniFile.Create(MainFrm.Settings.Paths.SysFileExtFile);
    try

      Ini.EraseSection(SelSys);

      Ini.WriteBool(SelSys, 'addCompression', ChkFileExtCompression.Checked);
      for i := 0 to memoFileExts.Lines.Count-1 do
      begin
        Ini.WriteString(SelSys, IntToStr(i), MemoFileExts.Lines[i]);
      end;

      //update the file.
      Ini.UpdateFile;
    finally
      FreeandNil(ini);
    end;

  end;

end;

{-----------------------------------------------------------------------------}
{ Renaming entries of the core files                                          }
{-----------------------------------------------------------------------------}

// moves all keys of an ini section to a new section name.  False if the
// file or the section doesn't exist.
function RenameIniSection(const FileName, OldSec, NewSec : String) : Boolean;
var
  Ini : TMemIniFile;
  Vals : TStringList;
  i : Integer;
begin
  Result := False;
  if not FileExists(FileName) then
    Exit;

  Ini := TMemIniFile.Create(FileName);
  Vals := TStringList.Create;
  try
    if not Ini.SectionExists(OldSec) then
      Exit;

    Ini.ReadSectionValues(OldSec, Vals);
    Ini.EraseSection(OldSec);
    //an old left over section with the new name is replaced
    if Ini.SectionExists(NewSec) then
      Ini.EraseSection(NewSec);
    for i := 0 to Vals.Count-1 do
      Ini.WriteString(NewSec, Vals.Names[i], Vals.ValueFromIndex[i]);
    Ini.UpdateFile;
    Result := True;
  finally
    FreeAndNil(Vals);
    FreeAndNil(Ini);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TPrefForm.UpdateRenameButton();
begin
  BtnRename.Enabled := SameText(_LoadedFile, MainFrm.Settings.Paths.SystemsFile) or
                       SameText(_LoadedFile, MainFrm.Settings.Paths.GameTypeFile) or
                       SameText(_LoadedFile, MainFrm.Settings.Paths.LanguageFile);
end;

{-----------------------------------------------------------------------------}

// systems that are in systems.dat on disk, not in the editor any more, and
// used by an emulator.  One per line, '' if there are none.
function TPrefForm.RemovedSystemsInUse() : String;
var
  OnDisk, InMemo, Used : TStringList;
  i : Integer;
begin
  Result := '';
  OnDisk := TStringList.Create;
  InMemo := TStringList.Create;
  Used := TStringList.Create;
  try
    if FileExists(_LoadedFile) then
      OnDisk.LoadFromFile(_LoadedFile);
    for i := 0 to memoFile.Lines.Count-1 do
      InMemo.Add(Trim(memoFile.Lines[i]));

    Used.Sorted := True;
    Used.Duplicates := dupIgnore;
    for i := 0 to MainFrm.EmuList.Count-1 do
      if Trim(MainFrm.EmuList[i].System) <> '' then
        Used.Add(Trim(MainFrm.EmuList[i].System));

    for i := 0 to OnDisk.Count-1 do
      if (Trim(OnDisk[i]) <> '') and (InMemo.IndexOf(Trim(OnDisk[i])) = -1) and
         (Used.IndexOf(Trim(OnDisk[i])) <> -1) then
        Result := Result + '  ' + Trim(OnDisk[i]) + #13#10;
  finally
    FreeAndNil(Used);
    FreeAndNil(InMemo);
    FreeAndNil(OnDisk);
  end;
end;

{-----------------------------------------------------------------------------}

// replaces OldName with NewName in the column ColName of a table with ';'
// (UTF-8, first line = the column names).  Only that field of a line changes.
// Result: number of lines changed.
function RenameInTable(const FileName, ColName, OldName, NewName : String) : Integer;
var
  Lines, Cols : TStringList;
  Col, i, k, P, Start, Len : Integer;
  S : String;
begin
  Result := 0;
  if not FileExists(FileName) then
    Exit;
  Lines := TStringList.Create;
  Cols := TStringList.Create;
  try
    Lines.LoadFromFile(FileName, TEncoding.UTF8);
    if Lines.Count = 0 then
      Exit;
    Cols.Delimiter := ';';
    Cols.StrictDelimiter := True;
    Cols.DelimitedText := StringReplace(Lines[0], #$FEFF, '', []);
    Col := Cols.IndexOf(ColName);
    if Col = -1 then
      Exit;
    for i := 1 to Lines.Count-1 do
    begin
      S := Lines[i];
      //the field: after the Col-th ';' up to the next one
      Start := 1;
      k := 0;
      P := 1;
      while (k < Col) and (P <= Length(S)) do
      begin
        if S[P] = ';' then
        begin
          Inc(k);
          Start := P + 1;
        end;
        Inc(P);
      end;
      if k < Col then
        Continue;
      Len := 0;
      while (Start + Len <= Length(S)) and (S[Start + Len] <> ';') do
        Inc(Len);
      if SameText(Trim(Copy(S, Start, Len)), OldName) then
      begin
        Lines[i] := Copy(S, 1, Start - 1) + NewName + Copy(S, Start + Len, MaxInt);
        Inc(Result);
      end;
    end;
    if Result > 0 then
      Lines.SaveToFile(FileName, TEncoding.UTF8);
  finally
    FreeAndNil(Cols);
    FreeAndNil(Lines);
  end;
end;

// the folder name aliases (name=system) of OldName get NewName.  Line by line,
// so that the comments of the file stay.  Result: number of aliases changed.
function RenameAliases(const FileName, OldName, NewName : String) : Integer;
var
  Lines : TStringList;
  i, P : Integer;
  S : String;
begin
  Result := 0;
  if not FileExists(FileName) then
    Exit;
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(FileName, TEncoding.ANSI);
    for i := 0 to Lines.Count-1 do
    begin
      S := Lines[i];
      P := Pos('=', S);
      if (P > 1) and (Copy(TrimLeft(S), 1, 1) <> ';') and
         SameText(Trim(Copy(S, P + 1, MaxInt)), OldName) then
      begin
        Lines[i] := Copy(S, 1, P) + NewName;
        Inc(Result);
      end;
    end;
    if Result > 0 then
      Lines.SaveToFile(FileName, TEncoding.ANSI);
  finally
    FreeAndNil(Lines);
  end;
end;

// renames a system in the emulators, the media panel settings, the system
// file extensions, the system table (system_mapping.csv), the folder name
// aliases and (if wanted) the EFind files.  systems.dat itself is saved by the
// caller.  Returns a summary.
function TPrefForm.RenameSystem(const OldName, NewName : String) : String;
var
  i, nEmu, nMedia, nExt, nEFind, nTable, nAlias : Integer;
  MediaCfg : String;
  SR : TSearchRec;
  Ini : TMemIniFile;
  Sections : TStringList;
  Changed : Boolean;
  j : Integer;
begin
  nEmu := 0;
  nMedia := 0;
  nExt := 0;
  nEFind := 0;

  //emulators (in memory, then saved)
  for i := 0 to MainFrm.EmuList.Count-1 do
    if SameText(Trim(MainFrm.EmuList[i].System), OldName) then
    begin
      MainFrm.EmuList[i].System := NewName;
      Inc(nEmu);
    end;
  if nEmu > 0 then
    MainFrm.EmuList.SaveToFile();

  //media panel: [System-CFG] and [System-TABS]
  MediaCfg := MainFrm.Settings.Paths.CfgDir + 'MediaPanelCfg.ini';
  if RenameIniSection(MediaCfg, OldName + '-CFG', NewName + '-CFG') then
    Inc(nMedia);
  if RenameIniSection(MediaCfg, OldName + '-TABS', NewName + '-TABS') then
    Inc(nMedia);

  //file extensions: [System]
  if RenameIniSection(MainFrm.Settings.Paths.SysFileExtFile, OldName, NewName) then
    Inc(nExt);

  //the names of the system in other frontends and scrapers, and the folder names
  nTable := RenameInTable(MainFrm.Settings.Paths.CfgDir + 'system_mapping.csv', 'QP_name',
                          OldName, NewName);
  nAlias := RenameAliases(MainFrm.Settings.Paths.CfgDir + 'SystemAliases.ini', OldName, NewName);

  //EFind files (templates for finding emulators): System=
  if MessageDlg('Also change the system in the EFind files (templates used by ''Find Emulators'')?',
       mtConfirmation, [mbYes, mbNo], 0) = mrYes then
  begin
    if SysUtils.FindFirst(MainFrm.Settings.Paths.EFindDir + '*.ini', faAnyFile, SR) = 0 then
    try
      repeat
        if (SR.Attr and faDirectory) <> 0 then
          Continue;
        Ini := TMemIniFile.Create(MainFrm.Settings.Paths.EFindDir + SR.Name);
        Sections := TStringList.Create;
        try
          Changed := False;
          Ini.ReadSections(Sections);
          for j := 0 to Sections.Count-1 do
            if SameText(Trim(Ini.ReadString(Sections[j], 'System', '')), OldName) then
            begin
              Ini.WriteString(Sections[j], 'System', NewName);
              Inc(nEFind);
              Changed := True;
            end;
          if Changed then
            Ini.UpdateFile;
        finally
          FreeAndNil(Sections);
          FreeAndNil(Ini);
        end;
      until SysUtils.FindNext(SR) <> 0;
    finally
      SysUtils.FindClose(SR);
    end;
  end;

  Result := Format('%d emulators, %d media panel sections, %d file extension sections, ' +
                   '%d lines of system_mapping.csv, %d folder aliases and %d EFind entries changed.',
                   [nEmu, nMedia, nExt, nTable, nAlias, nEFind]);
end;

{-----------------------------------------------------------------------------}

// changes the game type or the language of all ROMs in all ROM lists.
// Returns the number of ROMs changed.
function TPrefForm.RenameRomField(const OldName, NewName : String; IsLanguage : Boolean) : Integer;
var
  ROMFiles : TStringList;
  TmpList : TQPROMList;
  i, e : Integer;
  Changed : Boolean;
  OldCursor : TCursor;
begin
  Result := 0;
  OldCursor := Screen.Cursor;
  Screen.Cursor := crHourGlass;
  ROMFiles := TStringList.Create;
  TmpList := TQPROMList.Create(MainFrm.Settings.AllowWrite);
  try
    uRomUtils.GetAllROMFiles(ROMFiles);
    for i := 0 to ROMFiles.Count-1 do
    begin
      TmpList.LoadFromFile(ROMFiles[i]);
      Changed := False;
      for e := 0 to TmpList.Count-1 do
        if IsLanguage then
        begin
          if SameText(TmpList[e].Language, OldName) then
          begin
            TmpList[e].Language := NewName;
            Changed := True;
            Inc(Result);
          end;
        end
        else if SameText(TmpList[e].GameType, OldName) then
        begin
          TmpList[e].GameType := NewName;
          Changed := True;
          Inc(Result);
        end;
      if Changed then
        TmpList.SaveToFile();
    end;
  finally
    FreeAndNil(TmpList);
    FreeAndNil(ROMFiles);
    Screen.Cursor := OldCursor;
  end;
end;

{-----------------------------------------------------------------------------}

procedure TPrefForm.BtnRenameClick(Sender: TObject);
var
  Line, i : Integer;
  OldName, NewName, What, Summary : String;
  IsSystems, IsLanguage : Boolean;
begin
  IsSystems := SameText(_LoadedFile, MainFrm.Settings.Paths.SystemsFile);
  IsLanguage := SameText(_LoadedFile, MainFrm.Settings.Paths.LanguageFile);
  if IsSystems then
    What := 'system'
  else if IsLanguage then
    What := 'language'
  else
    What := 'game type';

  Line := memoFile.CaretPos.Y;
  if (Line < 0) or (Line >= memoFile.Lines.Count) or (Trim(memoFile.Lines[Line]) = '') then
  begin
    ShowMessage('Click into the line of the ' + What + ' you want to rename first.');
    Exit;
  end;

  OldName := Trim(memoFile.Lines[Line]);
  NewName := OldName;
  if not InputQuery('Rename ' + What, 'New name for "' + OldName + '":', NewName) then
    Exit;
  NewName := Trim(NewName);
  if (NewName = '') or (NewName = OldName) then
    Exit;

  if IsSystems and ((Pos('[', NewName) > 0) or (Pos(']', NewName) > 0) or (Pos('=', NewName) > 0)) then
  begin
    ShowMessage('A system name can''t contain [ ] or =.');
    Exit;
  end;

  for i := 0 to memoFile.Lines.Count-1 do
    if (i <> Line) and SameText(Trim(memoFile.Lines[i]), NewName) then
    begin
      ShowMessage('"' + NewName + '" is already in the list.');
      Exit;
    end;

  if IsSystems then
    Summary := 'The emulators, the media panel settings, the file extensions, system_mapping.csv and ' +
               'the folder aliases of this system are changed too.'
  else
    Summary := 'All games with this ' + What + ' in all ROM lists are changed too.';
  if MessageDlg('Rename "' + OldName + '" to "' + NewName + '"?' + #13#10#13#10 + Summary + #13#10 +
       'The list is saved.', mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;

  //the list itself
  memoFile.Lines[Line] := NewName;
  memoFile.Lines.SaveToFile(_LoadedFile);

  //everything that uses the name
  if IsSystems then
  begin
    Summary := RenameSystem(OldName, NewName);
    LoadSystemsFileExtList();
  end
  else
    Summary := Format('%d games changed.', [RenameRomField(OldName, NewName, IsLanguage)]);

  _DataChanged := True;
  ShowMessage('"' + OldName + '" renamed to "' + NewName + '".' + #13#10 + Summary);
end;

end.
