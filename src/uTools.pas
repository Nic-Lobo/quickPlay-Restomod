unit uTools;

interface

uses SysUtils, Classes, Contnrs, IniFiles, uExe;

type

  TQPTool = Class(TQPExe)
  private
    _VarName : String;
    _ToolRelativePath : String;
    _ToolStatedPath : String;
    _QPFolder : String;
    _ToolPathLoadedAsRelative : Boolean;
    _ReloadAfter : Boolean;
    _IsSeparator : Boolean;
    _Hotkey : String;
    _HotkeyCloses : String;

    procedure SetReloadAfter(Value : Boolean);
  public
    constructor Create;
    procedure Assign(InTool : TQPTool);
    procedure LoadFromIni(SectionName : String; var Ini : TMemIniFile);
    procedure SaveIntoIni(var Ini : TMemIniFile);

    Property VarName : String read _VarName write _VarName;
    //the tool changes QuickPlay's lists (eg ROMData.dat): QuickPlay waits for
    //the tool to end and then reloads everything. Saved as ReloadAfterRun.
    Property ReloadAfter : Boolean read _ReloadAfter write SetReloadAfter;
    //a separator line in the Tools sidebar, not a tool. Saved as Separator=1;
    //a tool whose name is made only of '-' counts as a separator, too.
    Property IsSeparator : Boolean read _IsSeparator write _IsSeparator;
    //key that starts the tool in QuickPlay, eg 'F11' ('' = none). Saved as Hotkey.
    Property Hotkey : String read _Hotkey write _Hotkey;
    //process name (eg 'ES-DE'): while it runs, the same key closes it from
    //anywhere. Saved as HotkeyCloses (only in Tools.ini, not in the dialog).
    Property HotkeyCloses : String read _HotkeyCloses write _HotkeyCloses;
  end;

  PQPTool = ^TQPTool;

implementation

uses uRelPath;

{------------------------------------------------------------------------------}
{ TQPTool }
{------------------------------------------------------------------------------}

constructor TQPTool.Create;
begin
  inherited Create();
  _WaitForEXEEnd := False;
  _ShellEx := False;
end;

{------------------------------------------------------------------------------}

procedure TQPTool.Assign(InTool : TQPTool);
begin
  inherited Assign(TQPExe(InTool));
  _VarName := InTool.VarName;
  SetReloadAfter(InTool.ReloadAfter);
  _IsSeparator := InTool.IsSeparator;
  _Hotkey := InTool.Hotkey;
  _HotkeyCloses := InTool.HotkeyCloses;
end;

{------------------------------------------------------------------------------}

procedure TQPTool.SetReloadAfter(Value : Boolean);
begin
  _ReloadAfter := Value;
  //reloading only makes sense once the tool is done
  _WaitForEXEEnd := Value;
end;

{------------------------------------------------------------------------------}

procedure TQPTool.LoadFromIni(SectionName : String; var Ini : TMemIniFile);
var
  CompStream : TMemoryStream;
begin
  //bugfix #38 - You can't have a batch file tool with a relative path in tools.ini as
  //  omitting fullpath confuses current dir for bats vis a vis CreateProcess in Delphi's sysUtils
  _QPFolder := getCurrentDir();
  _ToolStatedPath := Ini.ReadString(SectionName, 'Path','');
  //a path saved relative by QuickPlay itself (see uRelPath) is a normal full path
  if StoreRelative then
    _ToolStatedPath := LoadPath(_ToolStatedPath);
  _ToolRelativePath := ExtractRelativePath(_QPFolder, _ToolStatedPath);
  //a path is relative to the QP folder only if it has no drive and doesn't
  //start with \ . (ExtractRelativePath returns a path on another drive
  //unchanged, so 'C:\Windows\explorer.exe' used to become 'E:\QP\C:\Windows\...')
  _ToolPathLoadedAsRelative := (_ToolStatedPath <> '') and
    (ExtractFileDrive(_ToolStatedPath) = '') and (_ToolStatedPath[1] <> '\');
  _path := _ToolStatedPath;
  if _ToolPathLoadedAsRelative then
  begin
    _path := _QPFolder + '\' + _ToolStatedPath;
    _relativePath := _ToolStatedPath;
  end;
  _name := SectionName;

  _HomePage := Ini.ReadString(SectionName, 'HomePage','');
  _parameters := Ini.ReadString(SectionName, 'parameters', '');
  _CmdLine := Ini.ReadBool(SectionName, 'CmdLine', true);
  _VarName := Ini.ReadString(SectionName, 'VarName', '');
  SetReloadAfter(Ini.ReadBool(SectionName, 'ReloadAfterRun', False));
  _Hotkey := Ini.ReadString(SectionName, 'Hotkey', '');
  _HotkeyCloses := Ini.ReadString(SectionName, 'HotkeyCloses', '');
  _IsSeparator := Ini.ReadBool(SectionName, 'Separator', False) or
    ( (SectionName <> '') and (StringReplace(SectionName, '-', '', [rfReplaceAll]) = '') );
   _IconIndex := -1;
   
  //media settings
  _ShowExeTab := Ini.ReadBool(SectionName, 'ShowExeTab', False);
  _ExeImage := LoadPath(Ini.ReadString(SectionName, 'ExeImage', ''));
  _ShowAddInfo := Ini.ReadBool(SectionName, 'ShowAddInfo', False);

  CompStream := TMemoryStream.Create;
  try

    Ini.ReadBinaryStream(SectionName, 'AddInfo', CompStream);
    _AddInfo.LoadFromStream(CompStream);
    CompStream.Clear;

    Ini.ReadBinaryStream(SectionName, 'Compression', CompStream);
    _CompressSupport.LoadFromStream(CompStream);
    DiscoverNewCompression();
  finally
    FreeAndNil(CompStream);
  end;
end;

{------------------------------------------------------------------------------}

procedure TQPTool.SaveIntoIni(var Ini : TMemIniFile);
var
  CompStream : TMemoryStream;
begin
  //check that the emulator has a valid name AND a valid Path
  //a separator has no path
  if (_Name = '') or ((_Path = '') and not _IsSeparator) then
    exit;
  Ini.EraseSection(_Name);
  Ini.WriteString(_Name, 'Version', _Version);

  //if the toolpath is relative to QP's dir, write the relative path back to disk
  if ( _relativePath <> '' )
  then
    Ini.WriteString(_Name, 'path', _relativePath)
  else
    Ini.WriteString(_Name, 'path', StorePath(_path));

  Ini.WriteString(_Name, 'HomePage', _HomePage);
  Ini.WriteString(_Name, 'parameters', _parameters);
  Ini.WriteBool(_Name, 'CmdLine', _CmdLine);
  Ini.WriteString(_Name, 'VarName', _VarName);
  Ini.WriteBool(_Name, 'ReloadAfterRun', _ReloadAfter);
  if _IsSeparator then
    Ini.WriteBool(_Name, 'Separator', True);
  if _Hotkey <> '' then
    Ini.WriteString(_Name, 'Hotkey', _Hotkey);
  if _HotkeyCloses <> '' then
    Ini.WriteString(_Name, 'HotkeyCloses', _HotkeyCloses);

  //Media Settings
  Ini.WriteBool(_Name, 'ShowExeTab', _ShowExeTab);
  Ini.WriteString(_Name, 'ExeImage', StorePath(_ExeImage));
  Ini.WriteBool(_Name, 'ShowAddInfo', _ShowAddInfo);

  CompStream := TMemoryStream.Create;
  try
    Self._CompressSupport.SaveToStream(CompStream);
    CompStream.Position := 0;
    Ini.WriteBinaryStream(_Name,'Compression', CompStream);

    CompStream.Clear;
    _AddInfo.SaveToStream(CompStream);
    CompStream.Position := 0;
    Ini.WriteBinaryStream(_Name, 'AddInfo', CompStream);
  finally
    FreeAndNil(CompStream);
  end;
end;

end.
