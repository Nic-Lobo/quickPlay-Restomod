unit uMediaSystemClass;

interface

uses SysUtils, Classes, Contnrs, IniFiles, uMediaTabClass;

type
  TJMediaSystem = class(Tobject)
  Protected
    _Caption : String;
    _ShowAddInfo : Boolean;
    _SysImage : TFilename;
    _AddInfo : TStringList;
    
    _Tabs : TObjectList;

    Function GetTabCount() : Integer;
    Function GetTab(index : Integer) : TJMediaTab;
    procedure SetTab(index : Integer; aTab : TJMediaTab);
  public
    Constructor Create();overload;
    Constructor Create(inCaption : String);overload;
    Destructor Destroy();override;

    Function AddNewTab() : Integer;
    procedure DeleteTab(dIndex : Integer);
    Function IndexOf(TabName : String) : Integer;
    procedure MoveTab(CurIndex : Integer; NewIndex : Integer);

    procedure LoadFromIni(Ini : TMemIniFile);
    procedure SaveToIni(Ini : TMemIniFile);

    //tab handling code.
    Property TabCount : Integer read GetTabCount;
    property Tabs[Index: Integer]: TJMediaTab read GetTab write SetTab;

    Property Caption : String read _Caption write _Caption;
    Property ShowInfo : Boolean read _ShowAddInfo write _ShowAddInfo;
    Property SystemImage : TFileName read _SysImage write _SysImage;
    Property AdditionalInfo : TStringList read _AddInfo write _AddInfo;
  end;

implementation

uses JCLStrings, uRelPath;

{-----------------------------------------------------------------------------}

// The video folders of a tab live in the system's -CFG section as
// VideoPaths<n>, like the InfoTab<n> keys, so the binary tab stream format is
// unchanged.  The same for the corner icons: IconManual<n>, IconVideo<n>,
// IconDelay<n> (only stored when they differ from on/on/1000 ms).  (Delay and sound are global settings; old VideoDelay<n> and
// VideoSound<n> keys are removed the next time the config is saved.)
procedure LoadVideoSettings(Ini : TMemIniFile; const cfgSection, TabKey : String; aTab : TJMediaTab);
var
  tmpList : TStringList;
  i : Integer;
begin
  aTab.VideoPaths.Clear;
  tmpList := TStringList.Create;
  try
    tmpList.Delimiter := '|';
    tmpList.StrictDelimiter := True;
    tmpList.DelimitedText := Ini.ReadString(cfgSection, 'VideoPaths' + TabKey, '');
    for i := 0 to tmpList.Count-1 do
      if Trim(tmpList[i]) <> '' then
        aTab.VideoPaths.Add(LoadPath(Trim(tmpList[i])));
  finally
    FreeAndNil(tmpList);
  end;

  //icons in the corner of image tabs for a manual / a video of the game
  aTab.IconManual := Ini.ReadBool(cfgSection, 'IconManual' + TabKey, True);
  aTab.IconVideo := Ini.ReadBool(cfgSection, 'IconVideo' + TabKey, True);
  aTab.IconDelay := Ini.ReadInteger(cfgSection, 'IconDelay' + TabKey, 1000);
  if aTab.IconDelay < 0 then
    aTab.IconDelay := 0;
end;

procedure SaveVideoSettings(Ini : TMemIniFile; const cfgSection, TabKey : String; aTab : TJMediaTab);
var
  i : Integer;
  Joined : String;
begin
  //the icon settings (only written when they differ from the defaults)
  if not aTab.IconManual then
    Ini.WriteBool(cfgSection, 'IconManual' + TabKey, False);
  if not aTab.IconVideo then
    Ini.WriteBool(cfgSection, 'IconVideo' + TabKey, False);
  if aTab.IconDelay <> 1000 then
    Ini.WriteInteger(cfgSection, 'IconDelay' + TabKey, aTab.IconDelay);

  if aTab.VideoPaths.Count = 0 then
    Exit;
  //'|' can't be part of a Windows path, so it's a safe separator.
  Joined := '';
  for i := 0 to aTab.VideoPaths.Count-1 do
  begin
    if i > 0 then
      Joined := Joined + '|';
    Joined := Joined + StorePath(aTab.VideoPaths[i]);
  end;
  Ini.WriteString(cfgSection, 'VideoPaths' + TabKey, Joined);
end;

{-----------------------------------------------------------------------------}
{ TJMediaSystem }
{-----------------------------------------------------------------------------}

Constructor TJMediaSystem.Create();
begin
  inherited create();
  _AddInfo := TStringList.Create;
  _Tabs := TObjectList.Create(True);
end;

{-----------------------------------------------------------------------------}

Constructor TJMediaSystem.Create(inCaption : String);
begin
  inherited create();
  _AddInfo := TStringList.Create;
  _Tabs := TObjectList.Create(True);
  _Caption := inCaption;
end;

{-----------------------------------------------------------------------------}

Destructor TJMediaSystem.Destroy();
begin
  FreeAndNil(_AddInfo);
  FreeAndNil(_Tabs);
  inherited Destroy();
end;

{-----------------------------------------------------------------------------}

Function TJMediaSystem.GetTabCount() : Integer;
begin
  Result := _Tabs.Count;
end;

{-----------------------------------------------------------------------------}

Function TJMediaSystem.GetTab(index : Integer) : TJMediaTab;
begin
  Result := TJMediaTab(_Tabs[Index]);
end;

{-----------------------------------------------------------------------------}

procedure TJMediaSystem.SetTab(index : Integer; aTab : TJMediaTab);
begin
  _Tabs[Index] := aTab;
end;

{-----------------------------------------------------------------------------}

Function TJMediaSystem.AddNewTab() : Integer;
begin
  Result := _Tabs.Add(TJMediaTab.Create);
end;

procedure TJMediaSystem.DeleteTab(dIndex : Integer);
begin
  _Tabs.Delete(dIndex);
end;

{-----------------------------------------------------------------------------}

Function TJMediaSystem.IndexOf(TabName : String) : Integer;
var
  i : Integer;
begin

  Result := -1;
  for i := 0 to _Tabs.Count-1 do
    if JCLStrings.StrCompare(TabName, TJMediaTab(_Tabs[i]).Caption)=0 then
    begin
      Result := i;
      Break;
    end;

end;

{-----------------------------------------------------------------------------}

procedure TJMediaSystem.MoveTab(CurIndex : Integer; NewIndex : Integer);
begin
  _Tabs.Move(CurIndex, NewIndex);
end;

{-----------------------------------------------------------------------------}

procedure TJMediaSystem.LoadFromIni(Ini : TMemIniFile);
var
  tmpStream : TMemoryStream;
  tmpNames : TStringList;
  i, newIndex : Integer;
  cfgSection, TabSection : String;
begin

  cfgSection := _Caption+'-CFG';
  tabSection := _Caption+'-TABS';

  //load system configuration information
  _ShowAddInfo := Ini.ReadBool(cfgSection, 'ShowAddInfo', False);
  _SysImage := LoadPath(Ini.ReadString(cfgSection, 'SysImage', ''));
  _AddInfo.Clear;
  tmpStream := TMemoryStream.Create;
  try
    Ini.ReadBinaryStream(cfgSection, 'AddInfo', tmpStream);
    tmpStream.Position := 0;
    if tmpStream.Size > 0 then
      _AddInfo.LoadFromStream(tmpStream);
  finally
    FreeAndNil(tmpStream);
  end;

  //load TAB settings
  _Tabs.Clear;

  if Ini.SectionExists(tabSection) then
  begin

    tmpNames := TStringList.Create;
    try

      ini.ReadSection(tabSection, tmpNames);

      tmpStream := TMemoryStream.Create;
      try

        for i := 0 to tmpNames.Count-1 do
        begin
          NewIndex := _Tabs.Add(TJMediaTab.Create);
          Ini.ReadBinaryStream(tabSection, tmpNames[i], tmpStream);
          tmpStream.Position := 0;
          TJMediaTab(_Tabs[NewIndex]).LoadFromStream(tmpStream);
          //which text tab to show below the images. Kept outside of the tab's binary
          //stream so older config files and older QuickPlay versions are unaffected.
          TJMediaTab(_Tabs[NewIndex]).InfoTab := Ini.ReadString(cfgSection, 'InfoTab' + tmpNames[i], '');
          //video settings are stored the same way (folders separated by '|').
          LoadVideoSettings(Ini, cfgSection, tmpNames[i], TJMediaTab(_Tabs[NewIndex]));
          tmpStream.Clear;
        end;

      finally
        FreeAndNil(tmpStream);
      end;


    finally
      FreeAndNil(tmpNames);
    end;
    
  end;

end;

{-----------------------------------------------------------------------------}

procedure TJMediaSystem.SaveToIni(Ini : TMemIniFile);
var
  i : Integer;
  tmpStream : TMemoryStream;
  cfgSection, tabSection : String;
  keyNames : TStringList;
begin

  cfgSection := _Caption+'-CFG';
  tabSection := _Caption+'-TABS';

  //save system configuration information
  Ini.WriteBool(cfgSection, 'ShowAddInfo', _ShowAddInfo);
  Ini.WriteString(cfgSection, 'SysImage', StorePath(_SysImage));

  tmpStream := TMemoryStream.Create;
  try
    _AddInfo.SaveToStream(tmpStream);
    tmpStream.Position := 0;
    if tmpStream.Size > 0 then
      Ini.WriteBinaryStream(cfgSection, 'AddInfo', tmpStream);
  finally
    FreeAndNil(tmpStream);
  end;

  //Save Tab information
  if Ini.SectionExists(tabSection) then
    Ini.EraseSection(tabSection);

  //remove old 'InfoTab' and 'Video' keys, the tabs may have been reordered or deleted.
  keyNames := TStringList.Create;
  try
    Ini.ReadSection(cfgSection, keyNames);
    for i := 0 to keyNames.Count-1 do
      if (Pos('InfoTab', keyNames[i]) = 1) or (Pos('Video', keyNames[i]) = 1) or
         (Pos('Icon', keyNames[i]) = 1) then
        Ini.DeleteKey(cfgSection, keyNames[i]);
  finally
    FreeAndNil(keyNames);
  end;

  tmpStream := TMemoryStream.Create;
  try

    for i := 0 to _Tabs.Count-1 do
    begin
      TJMediaTab(_Tabs[i]).SaveToStream(tmpStream);
      if TJMediaTab(_Tabs[i]).InfoTab <> '' then
        Ini.WriteString(cfgSection, 'InfoTab' + IntToStr(i), TJMediaTab(_Tabs[i]).InfoTab);
      SaveVideoSettings(Ini, cfgSection, IntToStr(i), TJMediaTab(_Tabs[i]));
      tmpStream.Position := 0;
      Ini.WriteBinaryStream(tabSection, IntToStr(i), tmpStream);
      tmpStream.Clear;
    end;

  finally
    FreeAndNil(tmpStream);
  end;

end;

{-----------------------------------------------------------------------------}
    
end.
