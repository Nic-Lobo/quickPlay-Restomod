unit uRelPath;

{ Relative paths ("portable" QuickPlay): in memory QuickPlay always works with
  full paths. Only the files in dats\ and data\ hold relative ones, so the
  conversion happens just where they are read (LoadPath) and written (StorePath).

  Relative paths start at the folder of QP.exe and always begin with .\ or ..\
    .\roms\game.zip               below the QuickPlay folder
    ..\..\emulators\mame.exe      elsewhere on the same drive
  Everything else (full paths, 'mame.cfg', './qp.exe', ...) is left as it is.
  A path on another drive can't be relative and stays a full path.

  Reading understands both kinds at any time. StoreRelative only decides how
  paths are written (settings.ini [Paths] Relative=, set in the migration wizard). }

interface

var
  //False: paths are saved as full paths, as QuickPlay always did
  StoreRelative : Boolean = False;
  //folder of QP.exe, with trailing \
  BaseDir : String;

  //path as read from a file -> full path
  function LoadPath(const P : String) : String;
  //the same for the path of a game: with StoreRelative also without the leading
  //.\ (QPNode.exe writes 'roms\mame\pacman.zip' into the lists it makes)
  function LoadRomPath(const P : String) : String;
  //full path -> path as it is written to a file
  function StorePath(const P : String) : String;

  //the same for several paths in one string, eg 'C:\a;C:\b;'
  function LoadPathList(const S : String; Sep : Char) : String;
  function StorePathList(const S : String; Sep : Char) : String;

  //True for a full path that can't be made relative (it is on another drive)
  function IsOnOtherDrive(const P : String) : Boolean;

implementation

uses SysUtils, StrUtils;

{-----------------------------------------------------------------------------}

//length of 'C:\' or '\\server\share\' at the start of P, 0 = not a full path
function RootLen(const P : String) : Integer;
var
  i : Integer;
begin
  Result := 0;
  if (Length(P) >= 3) and (P[2] = ':') and (P[3] = '\') then
    Result := 3
  else if Copy(P, 1, 2) = '\\' then
  begin
    i := PosEx('\', P, 3);
    if i > 0 then
      Result := PosEx('\', P, i + 1);
  end;
end;

{-----------------------------------------------------------------------------}

function MakeRelative(const P : String) : String;
var
  L, Common, Start, E : Integer;
begin
  Result := P;
  L := RootLen(P);
  if (L = 0) or (L <> RootLen(BaseDir)) or
     not AnsiSameText(Copy(P, 1, L), Copy(BaseDir, 1, L)) then
    Exit;

  //how many folders do both have in common?
  Common := L;
  Start := L + 1;
  E := PosEx('\', BaseDir, Start);
  while (E > 0) and
        AnsiSameText(Copy(P, Start, E - Start + 1), Copy(BaseDir, Start, E - Start + 1)) do
  begin
    Common := E;
    Start := E + 1;
    E := PosEx('\', BaseDir, Start);
  end;

  Result := Copy(P, Common + 1, MaxInt);
  if E = 0 then
    Result := '.\' + Result
  else
    //one ..\ for each remaining folder of BaseDir
    while E > 0 do
    begin
      Result := '..\' + Result;
      E := PosEx('\', BaseDir, E + 1);
    end;
end;

{-----------------------------------------------------------------------------}

function LoadPath(const P : String) : String;
var
  Rest : String;
  DirLen : Integer;
begin
  Result := P;
  if (Copy(P, 1, 2) <> '.\') and (Copy(P, 1, 3) <> '..\') then
    Exit;

  Rest := P;
  DirLen := Length(BaseDir);
  while True do
  begin
    if Copy(Rest, 1, 2) = '.\' then
      Delete(Rest, 1, 2)
    else if Copy(Rest, 1, 3) = '..\' then
    begin
      Delete(Rest, 1, 3);
      //one folder up, but not above the drive
      if DirLen > RootLen(BaseDir) then
        repeat
          Dec(DirLen);
        until (DirLen <= RootLen(BaseDir)) or (BaseDir[DirLen] = '\');
    end
    else
      Break;
  end;
  Result := Copy(BaseDir, 1, DirLen) + Rest;
end;

{-----------------------------------------------------------------------------}

function LoadRomPath(const P : String) : String;
begin
  if StoreRelative and (P <> '') and (P[1] <> '.') and (P[1] <> '\') and
     (Pos(':', P) = 0) and (Pos('/', P) = 0) then
    Result := BaseDir + P
  else
    Result := LoadPath(P);
end;

{-----------------------------------------------------------------------------}

function StorePath(const P : String) : String;
begin
  if StoreRelative then
    Result := MakeRelative(P)
  else
    Result := P;
end;

{-----------------------------------------------------------------------------}

function ConvertList(const S : String; Sep : Char; Load : Boolean) : String;
var
  Start, E : Integer;
  Part : String;
begin
  Result := '';
  Start := 1;
  repeat
    E := PosEx(Sep, S, Start);
    if E = 0 then
      Part := Copy(S, Start, MaxInt)
    else
      Part := Copy(S, Start, E - Start);
    if Load then
      Part := LoadPath(Part)
    else
      Part := StorePath(Part);
    Result := Result + Part;
    if E > 0 then
      Result := Result + Sep;
    Start := E + 1;
  until E = 0;
end;

function LoadPathList(const S : String; Sep : Char) : String;
begin
  Result := ConvertList(S, Sep, True);
end;

function StorePathList(const S : String; Sep : Char) : String;
begin
  Result := ConvertList(S, Sep, False);
end;

{-----------------------------------------------------------------------------}

function IsOnOtherDrive(const P : String) : Boolean;
begin
  Result := (RootLen(P) > 0) and (MakeRelative(P) = P);
end;

{-----------------------------------------------------------------------------}

initialization
  BaseDir := ExtractFilePath(ParamStr(0));

end.
