{
  Emulator Class.
  Contains code related to emulators.  Most functions are
  self-explanatory.

  Emulators are stored in a TObjectList.
}

unit uEmuUtils;

interface

Uses SysUtils, Classes, Windows, uEmuList, uEmu;

procedure EmuMirrorChange(OldName, NewName: String);
Function FileExtsForSystem(inSystem : String) : String;
function NewListDataCheck(Old, New: TQPEmuList):boolean;
function NormaliseSystemName(const S : String) : String;
procedure LoadShortNames(Lst : TStrings);

type
  // Detects the QuickPlay system from a folder name (a short name in
  // dats\system_mapping.csv, all words of a system name, or
  // dats\SystemAliases.ini) and picks the emulator for a system
  // (the recommended EFind entry, else the first one).  Used by the
  // Multi-Directory Scan, Scan for ROMs (F8) and Add a ROM (F7).
  TQPSystemDetector = class
  private
    SysWords : TStringList;        // QP system names, Objects = TStringList of their words
    Aliases : TStringList;         // normalised folder name = system name
    ShortNames : TStringList;      // system name = short name, see LoadShortNames
    RecEmus : TStringList;         // names of recommended EFind entries
    procedure LoadData;
  public
    constructor Create;
    destructor Destroy; override;
    function DetectSystem(const FolderName : String) : String;
    // the folder itself, else its parent folder (e.g. ...\Sega Genesis\roms)
    function DetectFromDir(const Dir : String) : String;
    function PickEmulator(const ASystem : String) : String;
  end;

implementation

uses FindFile, IniFiles, JCLStrings, fMain, fEmuChanges, uRomUtils, uQPConst,
  uQPCompObj, uQPMiscTypes;

Procedure EmuMirrorChange(OldName, NewName : String);
Var
  Find : ThhFindFile;
  I : Integer;
  Ini : TMemIniFile;
Begin
  Find := ThhFindFile.Create(nil);
  Try

    Find.Directory := MainFrm.Settings.Paths.ROMsDir;
    Find.Recurse := True;
    Find.Filter := 'folders.ini';
    Find.Execute;

    For i := 0 to Find.TotalFile-1 do
    Begin

      Ini := TMemIniFile.Create(Find.Files[i]);
      Try
        If StrCompare(Ini.ReadString('Mirror', 'CmbEmu', '' ), OldName)=0 then
        Begin
          Ini.WriteString('Mirror', 'CmbEmu', NewName);
          if MainFrm.Settings.AllowWrite then
            Ini.UpdateFile;
        end;
      Finally
        FreeAndNil(Ini);
      end;

    End;

  Finally
    FreeAndNil(Find);
  end;
End;

{-----------------------------------------------------------------------------}

Function FileExtsForSystem(inSystem : String) : String;
var
  IniExt : TMemIniFile;
  Values : TStringlist;
  e : Integer;
begin
   Result := '';
   IniExt := TmemIniFile.Create(MainFrm.Settings.Paths.SysFileExtFile);
   try
    if IniExt.ReadBool(inSystem, 'addCompression', True) then
      Result := uQPCompObj.Compression.SupportedFileExtsForFind;

    Values := TStringList.Create;
    try
      if IniExt.SectionExists(inSystem) then
        IniExt.ReadSection(inSystem, Values);

      for e := 0 to Values.Count-1 do
      begin
        if Not AnsiSameText(Values[e], 'addCompression') then
          Result := Result + IniExt.ReadString(inSystem, Values[e], '') + ';'
      end;
      
    finally
      FreeAndNil(Values);
    end;
   finally
     FreeAndNil(IniExt);
   end;
end;

{-----------------------------------------------------------------------------}

function NewListDataCheck(Old, New : TQPEmuList):Boolean;
var
  I, e : Integer;
  ConfirmFrm : TEmuChangeFrm;
  CurChange : TQPChange;
  PathFound, NameSame : Boolean;
begin

  Result := False;

  //this code takes 2 emulists as parameters and will compare them for
  //differences before saving the new emulist.

  //need to find emulators that have been deleted.
  //need to find emulators that have been renamed.

  //both cases we ignore newly added emulators.

  //create our confirm form to store changes
  ConfirmFrm := TEmuChangeFrm.Create(nil);
  Try

    For i := 0 to Old.Count-1 do
    Begin

      PathFound := False;
      NameSame := False;

      //check that an emulator has been deleted - ie there is no entry
      //with the same name OR the same Path.
      For e := 0 to New.Count-1 do
      begin

        If StrCompare(Old[i].Path, New[e].Path)=0 then
        Begin
          PathFound := True;
          If StrCompare(Old[i].Name, New[e].Name)=0 then
            NameSame := True;
          break;
        end;

      end;

      If PathFound then
      Begin
        If not NameSame then
          ConfirmFrm.ChangeList.Add(TQPChange.create('"' + Old[i].Name + QP_CHANGE_RENAME_1 + New[e].Name + QP_CHANGE_RENAME_2, true, 1, New[e].Name,Old[i].Name))
      end
      else
        //the emulator has been deleted!
        ConfirmFrm.ChangeList.Add(TQPChange.create('"' + Old[i].Name + QP_CHANGE_DELETED, MainFrm.Settings.AutoDelRoms, 2, Old[i].Name, ''));

    End;

    If ConfirmFrm.ChangeList.Count > 0 then
      ConfirmFrm.ShowModal;

    //now we have a list of changes to make.
    For i := 0 to ConfirmFrm.ChangeList.Count-1 do
    begin
      Result := True;
      CurChange := TQPChange(ConfirmFrm.ChangeList[i]);
      If CurChange.Checked then
        case CurChange.FuncType of

          //rename roms
          1: Begin
               uRomUtils.RenameEmulators(CurChange.OldName, CurChange.NewName);
               //MainFrm.Favourites.FavEmuChange(CurChange.OldName, CurChange.NewName);
               EmuMirrorChange(CurChange.OldName, CurChange.NewName);
             end; 

          //delete linked roms
          2: Begin
               uRomUtils.DeleteAllByEmulator(CurChange.NewName);
               //MainFrm.Favourites.FavEmuDel(CurChange.NewName);
             end;

        end;

    end;

    //free up the changelist
    ConfirmFrm.ChangeList.Clear;
    FreeAndNil(ConfirmFrm.ChangeList);

  //we have finished so free the confirm form.
  Finally
    FreeAndNil(ConfirmFrm);
  end;

  //and now we do the simple part - copy the new list to the old list.
  Old.Clear;
  Old.Capacity := New.Count;
  For i := 0 to New.Count-1 do
  begin
    if (New[i].Name = '') or (New[i].Path = '') then
      continue;
      
    New.Items[i].IconIndex := -1;
    Old.Add(TQPEmu.Create);
    Old.last.Assign(New.Items[i]);
  end;

  //save the changes to the emulator list.
  Old.SaveToFile();

end;

{-----------------------------------------------------------------------------}

{-----------------------------------------------------------------------------}
{ TQPSystemDetector }
{-----------------------------------------------------------------------------}

// lower case, accents removed, everything that is not a letter or digit
// becomes a space, multiple spaces are reduced to one.
function NormaliseSystemName(const S : String) : String;
const
  // a-grave .. c-cedilla (Latin-1 code points), mapped to AccTo
  AccFrom = #$E0#$E1#$E2#$E3#$E4#$E5#$E8#$E9#$EA#$EB#$EC#$ED#$EE#$EF#$F2#$F3#$F4#$F5#$F6#$F9#$FA#$FB#$FC#$FD#$FF#$F1#$E7;
  AccTo   = 'aaaaaaeeeeiiiiooooouuuuyync';
var
  i, p : Integer;
  c : Char;
  LastSpace : Boolean;
begin
  Result := '';
  LastSpace := True;
  for i := 1 to Length(S) do
  begin
    c := AnsiLowerCase(S[i])[1];
    p := Pos(c, AccFrom);
    if p > 0 then
      c := AccTo[p];
    if CharInSet(c, ['a'..'z', '0'..'9']) then
    begin
      Result := Result + c;
      LastSpace := False;
    end
    else if not LastSpace then
    begin
      Result := Result + ' ';
      LastSpace := True;
    end;
  end;
  Result := Trim(Result);
end;

{-----------------------------------------------------------------------------}

// The folder names of the systems in another frontend: adds a line
// system=short name for each line of dats\system_mapping.csv that has both
// (columns QP_name and ES_name).
procedure LoadShortNames(Lst : TStrings);
var
  Lines, Cols : TStringList;
  Stream : TFileStream;
  FileName : String;
  i, ColName, ColShort : Integer;
begin
  FileName := MainFrm.Settings.Paths.CfgDir + 'system_mapping.csv';
  if not FileExists(FileName) then
    Exit;
  Lines := TStringList.Create;
  Cols := TStringList.Create;
  try
    // the file may be open in a spreadsheet program
    Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    try
      Lines.LoadFromStream(Stream);
    finally
      FreeAndNil(Stream);
    end;
    if Lines.Count = 0 then
      Exit;
    Cols.Delimiter := ';';
    Cols.StrictDelimiter := True;
    Cols.DelimitedText := Lines[0];
    ColName := Cols.IndexOf('QP_name');
    ColShort := Cols.IndexOf('ES_name');
    if (ColName = -1) or (ColShort = -1) then
      Exit;
    for i := 1 to Lines.Count-1 do
    begin
      Cols.DelimitedText := Lines[i];
      if (Cols.Count > ColName) and (Cols.Count > ColShort) and (Trim(Cols[ColShort]) <> '') then
        Lst.Add(Trim(Cols[ColName]) + '=' + Trim(Cols[ColShort]));
    end;
  finally
    FreeAndNil(Cols);
    FreeAndNil(Lines);
  end;
end;

{-----------------------------------------------------------------------------}

constructor TQPSystemDetector.Create;
begin
  inherited;
  SysWords := TStringList.Create;
  SysWords.OwnsObjects := True;
  Aliases := TStringList.Create;
  ShortNames := TStringList.Create;
  RecEmus := TStringList.Create;
  RecEmus.Sorted := True;
  RecEmus.Duplicates := dupIgnore;
  RecEmus.CaseSensitive := False;
  LoadData;
end;

destructor TQPSystemDetector.Destroy;
begin
  FreeAndNil(SysWords);
  FreeAndNil(Aliases);
  FreeAndNil(ShortNames);
  FreeAndNil(RecEmus);
  inherited;
end;

{-----------------------------------------------------------------------------}

function TQPSystemDetector.DetectFromDir(const Dir : String) : String;
var
  D : String;
begin
  D := ExcludeTrailingPathDelimiter(Dir);
  Result := DetectSystem(ExtractFileName(D));
  if Result = '' then
    Result := DetectSystem(ExtractFileName(ExcludeTrailingPathDelimiter(ExtractFilePath(D))));
end;

// Loads the QP systems, the folder name aliases and the recommended
// EFind entries.  dats\SystemAliases.ini is created from the built-in
// default if it is missing.
procedure TQPSystemDetector.LoadData;
var
  Lst, Words, Sections : TStringList;
  i, j : Integer;
  AliasFile, Key : String;
  Ini : TMemIniFile;
  Res : TResourceStream;
  SR : TSearchRec;
begin
  // systems and their words
  if FileExists(MainFrm.Settings.Paths.SystemsFile) then
  begin
    Lst := TStringList.Create;
    try
      Lst.LoadFromFile(MainFrm.Settings.Paths.SystemsFile);
      for i := 0 to Lst.Count-1 do
        if Trim(Lst[i]) <> '' then
        begin
          Words := TStringList.Create;
          Words.Delimiter := ' ';
          Words.StrictDelimiter := True;
          Words.DelimitedText := NormaliseSystemName(Lst[i]);
          SysWords.AddObject(Trim(Lst[i]), Words);
        end;
    finally
      FreeAndNil(Lst);
    end;
  end;

  LoadShortNames(ShortNames);

  // aliases
  AliasFile := MainFrm.Settings.Paths.CfgDir + 'SystemAliases.ini';
  if (not FileExists(AliasFile)) and MainFrm.Settings.AllowWrite then
  begin
    try
      Res := TResourceStream.Create(HInstance, 'aliases_txt', 'TEXT');
      try
        Res.SaveToFile(AliasFile);
      finally
        FreeAndNil(Res);
      end;
    except
      // no built-in default: detection works without aliases
    end;
  end;
  if FileExists(AliasFile) then
  begin
    Ini := TMemIniFile.Create(AliasFile);
    Lst := TStringList.Create;
    try
      Ini.ReadSectionValues('Aliases', Lst);
      for i := 0 to Lst.Count-1 do
      begin
        Key := NormaliseSystemName(Lst.Names[i]);
        if (Key <> '') and (Trim(Lst.ValueFromIndex[i]) <> '') then
          Aliases.Values[Key] := Trim(Lst.ValueFromIndex[i]);
      end;
    finally
      FreeAndNil(Lst);
      FreeAndNil(Ini);
    end;
  end;

  // recommended EFind entries (Recommended=1)
  if FindFirst(MainFrm.Settings.Paths.EFindDir + '*.ini', faAnyFile, SR) = 0 then
  begin
    try
      repeat
        Ini := TMemIniFile.Create(MainFrm.Settings.Paths.EFindDir + SR.Name);
        Sections := TStringList.Create;
        try
          Ini.ReadSections(Sections);
          for j := 0 to Sections.Count-1 do
            if Ini.ReadBool(Sections[j], 'Recommended', False) then
              RecEmus.Add(Sections[j]);
        finally
          FreeAndNil(Sections);
          FreeAndNil(Ini);
        end;
      until FindNext(SR) <> 0;
    finally
      SysUtils.FindClose(SR);
    end;
  end;
end;

{-----------------------------------------------------------------------------}

// System for a folder name: exact short name, exact alias, then all words of a
// system name (the system with the most words wins), then an alias the name
// starts with, then a single word that is an alias.
function TQPSystemDetector.DetectSystem(const FolderName : String) : String;
var
  N, Key : String;
  FW, SW, Joined : TStringList;
  i, w, s, BestCount, BestLen, BestAlias : Integer;
  AllFound : Boolean;
begin
  Result := '';
  N := NormaliseSystemName(FolderName);
  if N = '' then
    Exit;

  // the folder has the short name of a system; used for several systems: the
  // first one in the table that QuickPlay has
  for i := 0 to ShortNames.Count-1 do
    if SameText(ShortNames.ValueFromIndex[i], Trim(FolderName)) then
    begin
      s := SysWords.IndexOf(ShortNames.Names[i]);
      if s <> -1 then
      begin
        Result := SysWords[s];
        Exit;
      end;
    end;

  // 1. exact alias
  i := Aliases.IndexOfName(N);
  if i <> -1 then
  begin
    Result := Aliases.ValueFromIndex[i];
    Exit;
  end;

  // 2. all words of a system name
  FW := TStringList.Create;
  Joined := TStringList.Create;
  try
    FW.Delimiter := ' ';
    FW.StrictDelimiter := True;
    FW.DelimitedText := N;
    // two folder words may also be one word of the system, e.g. "MSX 2" for "MSX2"
    for w := 0 to FW.Count-2 do
      Joined.Add(FW[w] + FW[w+1]);
    BestCount := 0;
    BestLen := 0;
    for i := 0 to SysWords.Count-1 do
    begin
      SW := TStringList(SysWords.Objects[i]);
      if SW.Count = 0 then
        Continue;
      // a folder word may also be two system words written together,
      // e.g. "Gameboy" for "Game Boy", "Odyssey2" for "Odyssey 2"
      AllFound := True;
      w := 0;
      while w < SW.Count do
      begin
        if (FW.IndexOf(SW[w]) <> -1) or (Joined.IndexOf(SW[w]) <> -1) then
          Inc(w)
        else if (w + 1 < SW.Count) and (FW.IndexOf(SW[w] + SW[w+1]) <> -1) then
          Inc(w, 2)
        else
        begin
          AllFound := False;
          Break;
        end;
      end;
      if AllFound and ((SW.Count > BestCount) or
         ((SW.Count = BestCount) and (Length(SysWords[i]) > BestLen))) then
      begin
        Result := SysWords[i];
        BestCount := SW.Count;
        BestLen := Length(SysWords[i]);
      end;
    end;
    if Result = '' then
    begin
      // 3. name starts with an alias (e.g. "Super Nintendo (2024)"), longest alias wins.
      //    Before the single words: "Nintendo - Super Famicom (2024)" has the word "famicom"
      BestAlias := -1;
      for i := 0 to Aliases.Count-1 do
      begin
        Key := Aliases.Names[i];
        if (Pos(Key + ' ', N) = 1) and
           ((BestAlias = -1) or (Length(Key) > Length(Aliases.Names[BestAlias]))) then
          BestAlias := i;
      end;
      // 4. a single word of the name is an alias (e.g. "NES", "N64" in
      //    "No-Intro Nintendo N64 (20260714)"), longest word wins
      if BestAlias = -1 then
      for w := 0 to FW.Count-1 do
      begin
        // words of 1-2 letters (e.g. "pc", "gb") are too vague here
        if Length(FW[w]) < 3 then
          Continue;
        i := Aliases.IndexOfName(FW[w]);
        if (i <> -1) and
           ((BestAlias = -1) or (Length(FW[w]) > Length(Aliases.Names[BestAlias]))) then
          BestAlias := i;
      end;
      if BestAlias <> -1 then
        Result := Aliases.ValueFromIndex[BestAlias];
    end;
  finally
    FreeAndNil(Joined);
    FreeAndNil(FW);
  end;
end;

{-----------------------------------------------------------------------------}

// Emulator for a system: the recommended one if there is one, else the first.
function TQPSystemDetector.PickEmulator(const ASystem : String) : String;
var
  Emus : TStringList;
  i, j : Integer;
begin
  Result := '';
  if ASystem = '' then
    Exit;
  Emus := TStringList.Create;
  try
    MainFrm.EmuList.EmusToStrings(Emus, cfEmuBySys, ASystem);
    if Emus.Count = 0 then
      Exit;
    Result := Emus[0];
    for i := 0 to Emus.Count-1 do
      for j := 0 to RecEmus.Count-1 do
        // emulator names can have a suffix (" 1", " Win32") added by QP
        if SameText(Emus[i], RecEmus[j]) or
           (Pos(AnsiLowerCase(RecEmus[j]) + ' ', AnsiLowerCase(Emus[i])) = 1) then
        begin
          Result := Emus[i];
          Exit;
        end;
  finally
    FreeAndNil(Emus);
  end;
end;



end.
