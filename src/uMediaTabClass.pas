unit uMediaTabClass;

interface

uses SysUtils, Classes, Graphics, Comctrls, uMediaMiscTypes, uROM;

type

  TJMediaTab = class(TObject)
  Protected
    _Caption : String;
    _Enabled : Boolean;
    _Paths : TStringList;
    _Found : TStringList;
    _SearchType : TJSearchType;
    _TabType : TJTabType;
    _SearchInROMPath : Boolean;
    _MAMEUseParentForSearch : Boolean;
    _InfoTab : String; //caption of a text tab whose text is shown below the images ('' = off)
    _VideoPaths : TStringList; //folders searched for a video of the game (image tabs only)
    _IconManual : Boolean;     //icon in the corner when the game has a manual
    _IconVideo : Boolean;      //icon in the corner when the game has a video
    _IconDelay : Integer;      //ms after selecting a game before the icons are looked for

    _ThumbOpt : TJTabThumbNailOpt;
    _ImagesOpt : TJTabImagesOpt;
    _TextOpt : TFont;

    //versioned save to stream methods
    procedure LoadFromStreamVersion1(aStream : TStream);
    
  public
    Constructor Create();
    Destructor Destroy();override;
	  procedure PopulateTabSimple(useTab : TTabSheet);

    procedure PopulateTab(useTab : TTabSheet; ROMObj : TQPROM; SettingsPath : String);
    procedure MameDatLookup(DatType : String; useTab : TTabSheet; ROMObj : TQPROM; SettingsPath : String);
    procedure GetDatText(DatType : String; Lines : TStrings; ROMObj : TQPROM; SettingsPath : String);
    Function GetInfoText(Lines : TStrings; ROMObj : TQPROM; SettingsPath : String) : Boolean;
    Procedure SearchForFiles(withROM : TQPROM);
    Function GetSearchFilter(withROM : TQPROM) : String;
    Function FindVideo(withROM : TQPROM) : String;


    procedure LoadFromStream(aStream : TStream);
    procedure SaveToStream(aStream : TStream);

    Property Caption : String read _Caption write _Caption;
    Property Enabled : Boolean read _Enabled write _Enabled;
    Property FilesFound : TStringList read _Found write _Found;
    Property InfoTab : String read _InfoTab write _InfoTab;
    Property VideoPaths : TStringList read _VideoPaths write _VideoPaths;
    Property IconManual : Boolean read _IconManual write _IconManual;
    Property IconVideo : Boolean read _IconVideo write _IconVideo;
    Property IconDelay : Integer read _IconDelay write _IconDelay;
    Property MAMEuseParentForSearch : Boolean read _MAMEUseParentForSearch write _MAMEUseParentForSearch;
    Property Paths : TStringList read _Paths write _Paths;
    Property SearchInROMPath : Boolean read _SearchInROMPath write _SearchInROMPath;
    Property SearchType : TJSearchType read _SearchType write _SearchType;
    Property TabType : TJTabType read _TabType write _TabType;

    Property ImageOpt : TJTabImagesOpt read _ImagesOpt write _ImagesOpt;
    Property ThumbOpt : TJTabThumbNailOpt read _ThumbOpt write _ThumbOpt;
    Property TextOpt : TFont read _TextOpt write _TextOpt;

  end;

implementation

uses Windows, FindFile,
     JCLStrings,
     ftabImageViewer, ftabTextOnly, ftabThumbBrowser,
     uJFile, uJImages, uQPCompObj, uVideoPlayer, uRelPath;

// type for saving font to stream
type
  // The config file format comes from the pre-Unicode (ANSI) QuickPlay, so the
  // font is stored as an ANSI LOGFONT.  Keep writing it that way so old
  // QuickPlay versions can still read the settings.
  FontRec = packed record
    Color: TColor;
    LogFont: TLogFontA;
  end;
  FontRecW = packed record
    Color: TColor;
    LogFont: TLogFontW;
  end;

{-----------------------------------------------------------------------------}
{ TJMediaTab } 
{-----------------------------------------------------------------------------}

Constructor TJMediaTab.Create();
begin
  inherited Create();
  _Paths := TStringList.Create;
  _Found := TStringList.Create;
  _TextOpt := TFont.Create;
  _VideoPaths := TStringList.Create;
  _IconManual := True;
  _IconVideo := True;
  _IconDelay := 1000;

  //create sensible default values where appropriate.
  _Enabled := False;
  _SearchType := jstExactMatch;
  _TabType := jtabImages;

  _ThumbOpt.Width := 300;
  _ThumbOpt.Height := 300;
  _ThumbOpt.HorizontalGap := 4;
  _ThumbOpt.VerticalGap := 4;
  _ThumbOpt.ShowCaption := True;
  _ThumbOpt.CaptionOnTop := False;

  _ImagesOpt.SlideShowEnabled := True;
  _ImagesOpt.SlideShowTimeout := 2;
  _ImagesOpt.ShowControlBar := True;
end;

{-----------------------------------------------------------------------------}

Destructor TJMediaTab.Destroy();
begin
  FreeAndNil(_Paths);
  FreeAndNil(_Found);
  FreeAndNil(_TextOpt);
  FreeAndNil(_VideoPaths);
  inherited Destroy();
end;

{-----------------------------------------------------------------------------}

procedure TJMediaTab.LoadFromStream(aStream : TStream);
var
  Version : Integer;
begin
  //get the version information from the stream.
  aStream.ReadBuffer(Version, SizeOf(Integer));

  //now call the relevant load version code.
  Case Version of
    1: LoadFromStreamVersion1(aStream);
    else
      Exception.Create('Invalid Stream version number');
  end;
end;

{-----------------------------------------------------------------------------}

procedure TJMediaTab.LoadFromStreamVersion1(aStream : TStream);
var
  Len, i : Integer;
  tmpStream : TMemoryStream;
  fRec : Fontrec;
  fRecW : FontRecW;
  AnsiCaption : AnsiString;
begin
  // Load version 1 type streams.  The version information has already been
  // read so start streaming in data.

  // _Caption: stored as ANSI bytes (Len = number of bytes)
  _Caption := '';
  aStream.ReadBuffer(Len, SizeOf(Integer));
  if Len > 0 then
  begin
    SetLength(AnsiCaption, Len);
    aStream.ReadBuffer(AnsiCaption[1], Len);
    _Caption := String(AnsiCaption);
  end;

  aStream.ReadBuffer(_Enabled , SizeOf(Boolean));
  aStream.ReadBuffer(_MAMEUseParentForSearch , SizeOf(Boolean));
  aStream.ReadBuffer(_SearchType , SizeOf(TJSearchType));
  aStream.ReadBuffer(_TabType , SizeOf(TJTabType));
  aStream.ReadBuffer(_SearchInROMPath , SizeOf(Boolean));

  //load in the paths.
  tmpStream := TMemoryStream.Create;
  try
    _Paths.Clear;
    aStream.ReadBuffer(Len, SizeOf(Integer));
    if Len > 0 then
    begin

     // aStream.ReadBuffer(tmpStream, Len);
     tmpStream.CopyFrom(aStream, Len);
      tmpStream.Position := 0;
      _Paths.LoadFromStream(tmpStream, TEncoding.ANSI);
      for i := 0 to _Paths.Count-1 do
        _Paths[i] := LoadPath(_Paths[i]);
    end;
  finally
    FReeAndNil(tmpStream);
  end;

  aStream.ReadBuffer(_ThumbOpt, SizeOf(TJTabThumbNailOpt));
  aStream.ReadBuffer(_ImagesOpt, SizeOf(TJTabImagesOpt));

  aStream.ReadBuffer(Len, SizeOf(Integer));
  if Len = SizeOf(fRec.LogFont) then
  begin
    aStream.ReadBuffer(fRec, SizeOf(fRec));
    _TextOpt.Handle := CreateFontIndirectA(fRec.LogFont);
    _TextOpt.Color := fRec.Color;
  end
  else if Len = SizeOf(fRecW.LogFont) then
  begin
    aStream.ReadBuffer(fRecW, SizeOf(fRecW));
    _TextOpt.Handle := CreateFontIndirectW(fRecW.LogFont);
    _TextOpt.Color := fRecW.Color;
  end;
end;

{-----------------------------------------------------------------------------}

procedure TJMediaTab.SaveToStream(aStream : TStream);
var
  str1,str2,str3 : String;
  Version, Len, len2, i  : Integer;
  tmpStream : TMemoryStream;
  tmpPaths : TStringList;
  fRec : FontRec;
  AnsiCaption : AnsiString;
begin
  Version := 1;
  //save version information
  aStream.WriteBuffer(Version, SizeOf(Integer));

  //now stream out all the settings.  The caption is written as ANSI bytes,
  //as the original (pre-Unicode) QuickPlay did.
  AnsiCaption := AnsiString(_Caption);
  Len := Length(AnsiCaption);
  aStream.WriteBuffer(Len, SizeOf(Integer));
  if Len > 0 then
    aStream.WriteBuffer(AnsiCaption[1], Len);

  aStream.WriteBuffer(_Enabled, SizeOf(Boolean));
  aStream.WriteBuffer(_MAMEUseParentForSearch, SizeOf(Boolean));
  aStream.WriteBuffer(_SearchType, SizeOf(TJSearchType));
  aStream.WriteBuffer(_TabType, SizeOf(TJTabType));
  aStream.WriteBuffer(_SearchInROMPath, SizeOf(Boolean));

  //get the paths list in a stream
  tmpStream := TMemoryStream.Create;
  tmpPaths := TStringList.Create;
  try

    for i := 0 to _Paths.Count-1 do
      tmpPaths.Add(StorePath(_Paths[i]));
    tmpPaths.SaveToStream(tmpStream, TEncoding.ANSI);
    tmpStream.Position := 0;
    Len := tmpStream.Size;

    aStream.WriteBuffer(Len, SizeOf(Integer));
    if Len > 0 then
      aStream.CopyFrom(tmpStream, Len);
  finally
    FreeAndNil(tmpPaths);
    FreeAndNil(tmpStream);
  end;

  //save the thumboptions
  aStream.WriteBuffer(_ThumbOpt, SizeOf(TJTabThumbNailOpt));

  //save the image options
  aStream.WriteBuffer(_ImagesOpt, SizeOf(TJTabImagesOpt));

  //now save the font.
  Len := SizeOf(fRec.LogFont);
  if Windows.GetObjectA(_TextOpt.Handle, len, @fRec.LogFont) > 0 then
  begin
    aStream.WriteBuffer(Len, SizeOf(Integer));
    fRec.Color := _TextOpt.Color;
    aStream.WriteBuffer(fRec, SizeOf(fRec));
  end
  else
  begin
    //the font is nil, dont save a thing.
    Len := 0;
    aStream.WriteBuffer(Len, SizeOf(Integer));
  end;

end;

{-----------------------------------------------------------------------------}
procedure TJMediaTab.PopulateTabSimple(useTab : TTabSheet);
var
//ok added this function. try to call it from the main then see if we can populate an image.
  TmpStrings : TStrings;
  pth,fileName : string;
  i : Integer;
  found : TStringList;
  imagesOpt : TJTabImagesOpt;

begin
  imagesOpt.SlideShowEnabled := True;
  imagesOpt.SlideShowTimeout := 2;
  imagesOpt.ShowControlBar := True;
  found := TStringList.Create;
  found.LoadFromFile('D:\quickplay\src\images\a.bmp');
	TTabImageViewer(useTab.Controls[0]).LoadImages(found, imagesOpt);
end;

{-----------------------------------------------------------------------------}

// reads the entry for this ROM from a MAME style dat file (history.dat, mameinfo.dat,
// or a custom dat added in the tab's media paths) into Lines.
procedure TJMediaTab.GetDatText(DatType : String; Lines : TStrings; ROMObj : TQPROM; SettingsPath : String);
var
  pth,fileName : string;
begin
  Lines.Clear;
  pth := SettingsPath ;   //default
  fileName := DatType + '.dat';//default
  if _Paths.Count > 0 then
  begin
    if (JCLStrings.Strcompare('.dat', ExtractFileExt(_Paths[0] )) =0 ) then
    begin
      fileName := ExtractFileName(_Paths[0]) ;   //load the specified dat file.
      pth :=   ExtractFilePath(_Paths[0]);
    end

    // see notepad++ for reading zips "thumb browser"
    // here is how its done, satisfy these vars.
    //       zContents.Clear;
    //       uQPCompObj.Compression.ListContentsOfFile(zContents, _Paths[i]);
    //else if (JCLStrings.Strcompare('.zip', ExtractFileExt(_Paths[i] )) =0 ) then
    //begin
    // fileName := ExtractFileName(_Paths[i]) ;
    // pth :=   ExtractFilePath(_Paths[i]);
    //end

    else
      pth := _Paths[0] + '\';    //user pref
  end;

  if FileExists(pth + fileName) then
    ROMObj.GetMAMEDatEntryFromFile(Lines, pth + fileName)
  else
  begin
    Lines.Add( DatType + ' File not found.  You can download it from:');
    Lines.Add('http://www.mameworld.info/mameinfo/');
    Lines.Add('and then copy the file to the DATS directory');
  end;
end;

{-----------------------------------------------------------------------------}

procedure TJMediaTab.MameDatLookup(DatType : String; useTab : TTabSheet; ROMObj : TQPROM; SettingsPath : String);
var
  TmpStrings : TStrings;
begin
  tmpStrings := TStringList.Create;
  try
    GetDatText(DatType, tmpStrings, ROMObj, SettingsPath);
    tTabTextOnly(useTab.Controls[0]).LoadText(tmpStrings, _TextOpt);
  finally
    FreeAndNil(tmpStrings);
  end;
end;

{-----------------------------------------------------------------------------}

// fills Lines with the text this tab would show for the ROM.  Returns False if
// this tab isn't a text tab (so can't be used as an info source).
Function TJMediaTab.GetInfoText(Lines : TStrings; ROMObj : TQPROM; SettingsPath : String) : Boolean;
begin
  Lines.Clear;
  Result := JTabIsText(_TabType) and (ROMObj <> nil);
  if Result then
    GetDatText(JTabDatName(_TabType), Lines, ROMObj, SettingsPath);
end;

{-----------------------------------------------------------------------------}

procedure TJMediaTab.PopulateTab(useTab : TTabSheet; ROMObj : TQPROM; SettingsPath : String);
var
  TmpStrings : TStrings;
  pth,fileName : string;
  i : Integer;
begin
  Case Self.TabType of
    jtabImages :
    begin
      SearchForFiles(ROMObj);
      //if its a FILE ON DISK, make sure its an image.
      for i := _Found.Count-1 downto 0 do
        if (_Found.Names[i] = '') and
           (ujImages.HasImageFileExt(_Found[i]) = False) then
          _Found.Delete(i);

       TTabImageViewer(useTab.Controls[0]).LoadImages(_Found, _ImagesOpt);
       //a video of the game (if there is one) replaces the screenshot after a few
       //seconds (delay and sound are global settings).
       //(the folders are only searched after a delay, so scrolling stays fast)
       TTabImageViewer(useTab.Controls[0]).SetVideoSearch(_VideoPaths, GetSearchFilter(ROMObj));
    end;
    //these also need adding to the panel un uMediaPanelClasses
    jtabMameInfo :  MameDatLookup('mameinfo', useTab, ROMObj, SettingsPath);
    jtabMameHistory : MameDatLookup('history', useTab, ROMObj, SettingsPath);
    jtabMameCommand : MameDatLookup('command', useTab, ROMObj, SettingsPath);
    jtabMameGameInit : MameDatLookup('gameinit', useTab, ROMObj, SettingsPath);
    jtabMameMessInfo : MameDatLookup('messinfo', useTab, ROMObj, SettingsPath);
    jtabMameStory : MameDatLookup('story', useTab, ROMObj, SettingsPath);
    jtabMameSysinfo : MameDatLookup('sysinfo', useTab, ROMObj, SettingsPath);

    jtabThumbnail :
    begin
      SearchForFiles(ROMObj);
      TtabThumbBrowser(useTab.Controls[0]).AddFilesToThumbnails(_Found, _ThumbOpt);
    end;
  end;
end;

{-----------------------------------------------------------------------------}

Procedure TJMediaTab.SearchForFiles(withROM : TQPROM);
var
  FindObj : ThhFindFile;
  i, e : integer;
  fl : string;
  bl : bool;
  zContents : TStrings;
begin

  _Found.Clear;
  //_Found.Add('D:\Gaming\Emulation\Media\MAME\marquees\marquees.zip=005.png');
  FindObj := ThhFindFile.Create(nil);
  try
    FindObj.Recurse := False;
    FindObj.Filter := GetSearchFilter(withROM);

    zContents := TStringList.Create;
    try
      For i := 0 to _Paths.Count-1 do
      begin
        // could be used to search for a ziped screen shot, not a zip of them all
        //fl :=    _Paths[i] + '\' + withROM.name + '.zip';
        // if (FileExists( fl ) ) then

        //this is if you added a zip for a path, se we will not look in zip files.
        if (JCLStrings.Strcompare('.zip', ExtractFileExt(_Paths[i] )) =0 ) then
        begin
          //its a zip file.  check inside the archive for matches.
          zContents.Clear;
          uQPCompObj.Compression.ListContentsOfFile(zContents, _Paths[i]);
          //now we have a time consuming loop through all contents of the file.. ouch.
          for e := 0 to zContents.Count - 1 do
          begin
          //see if the zCont plus a * matches the filter.
             if CompareText (FindObj.Filter, ChangeFileExt(zContents[e], '')+'.*' ) = 0 then
             _Found.Add(_Paths[i] + '=' + zContents[e]);
          end;
        end
        else
        if DirectoryExists(_Paths[i]) then
        begin
          FindObj.Directory := _Paths[i];
          FindObj.Execute;
          _Found.AddStrings(FindObj.Files);
        end;
      end;
    finally
      FreeAndNil(zContents);
    end;

    //check if we are to search in the roms path too.
    if Self._SearchInROMPath then
    begin
      FindObj.Directory := ExtractFilePath(withROM.Path);
      if FindObj.Directory <> '' then
      begin
        FindObj.Execute;
        _Found.AddStrings(FindObj.Files);
      end;
    end;

  finally
    FreeAndNil(FindObj);
  end;
end;

{-----------------------------------------------------------------------------}

// the file mask (eg 'sf2.*') this tab searches its folders with for the ROM.
Function TJMediaTab.GetSearchFilter(withROM : TQPROM) : String;
begin
  If withROM.MAMEname <> '' then
  begin
    if (_MAMEUseParentForSearch) and (withROM.ParentName <> '') then
      Result := withROM.ParentName
    else
      Result := withROM.MAMEname;
  end
  else
    Result := withROM.FileNameNoExt;

  Case _SearchType of
    jstExactMatch: Result := Result+'.*';
    jstStartsWith: Result := Result+'*.*';
    jstInString: Result := '*' + Result + '*.*';
    jstAllFilesInDir : Result := '*.*';
  end;
end;

{-----------------------------------------------------------------------------}

// returns the first video file for the ROM found in the tab's video folders,
// or '' if there is none.  Same name matching as the images (eg sf2.mp4).
Function TJMediaTab.FindVideo(withROM : TQPROM) : String;
var
  i : Integer;
  Filter, Dir : String;
  SR : TSearchRec;
begin
  Result := '';
  if (withROM = nil) or (_VideoPaths.Count = 0) then
    Exit;

  Filter := GetSearchFilter(withROM);
  for i := 0 to _VideoPaths.Count-1 do
  begin
    Dir := IncludeTrailingPathDelimiter(Trim(_VideoPaths[i]));
    if (Dir = '\') or not DirectoryExists(Dir) then
      Continue;

    if SysUtils.FindFirst(Dir + Filter, faAnyFile, SR) = 0 then
    try
      repeat
        if ((SR.Attr and faDirectory) = 0) and uVideoPlayer.IsVideoFile(SR.Name) then
        begin
          Result := Dir + SR.Name;
          Exit;
        end;
      until SysUtils.FindNext(SR) <> 0;
    finally
      SysUtils.FindClose(SR);
    end;
  end;
end;

{-----------------------------------------------------------------------------}

end.
