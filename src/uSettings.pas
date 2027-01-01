//------------------------------------------------------------------------
// UNIT information
//------------------------------------------------------------------------
{

This unit contains the Settings Class, which is used to store all of
QuickPlays variables and settings, and has code to maintain these settings.
Also contains code to create default files such as Types and System

}

unit uSettings;

interface

uses Messages, SysUtils, Classes, StdCtrls, Dialogs, forms, graphics, Inifiles, VirtualTrees, VirtualTrees.Types,
     uQPMiscTypes;

Type

  TQPPaths = packed record
    AppDir : String;
    CfgDir : String;
    ROMSDir : String;
    SearchDir : String;
    QPTempDir : String;
    EFindDir : String;
    BinDir   : String;
    FavsFile : TFileName;
    SettingsFile : TFileName;
    GoodMergeFile : TFileName;
    SystemsFile : TFileName;
    GameTypeFile : TFileName;
    LanguageFile : TFileName;
    SysFileExtFile : TFileName;
    ToolsFile : TFileName;
    EmulatorsFile : TFileName;
    MediaPanelCfgFile : TFileName;
    QPNodeFile : TFileName;
    QPElectronFile : TFileName;

  end;

  TQPBackgroundCfg = packed record
    DirBG : TFileName;
    ROMBG : TFileName;
    SearchBG : TFileName;
    EmuBG : TFileName;
    ToolBG : TFileName;
    DefaultROMBG : Boolean;
  end;

  TQPSettings = Class
    Private

      //WallPaper settings.
      _BG : TQPBackgroundCfg;

      _bAutoDel : boolean;      //Automatically delete ROMs linked to a deleted Emu (off by default)
      _bMiniOnRun : boolean;    //Minimise on running a ROM
      _bOldMini : boolean;      //use old minimising code (depreciated, will be removed soon)
      _bUseRunDLG : boolean;    //always use the Run dialog when running a game
      _bClearFilter : boolean;  //clear the ROMs filter when changing directory.
      _bJoy : boolean;          //joystick support
      //media panel (global for all systems and tabs)
      _bVideoEnabled : Boolean;       //play videos in image tabs at all
      _iVideoDelay : Integer;         //seconds a screenshot is shown before its video
      _bRandomEnabled : Boolean;      //select a random game when there's no input
      _iRandomDelay : Integer;        //seconds without input before that
      _bVideoSound : Boolean;         //play the videos with sound
      _bVideoInBackground : Boolean;  //videos keep playing when QuickPlay isn't in front
      _MediaBackColor : TColor;       //background around images and videos
      _MediaTextBackColor : TColor;   //background of the text fields
      _MediaTextFont : TFont;         //font of the text fields
      _bMediaClassicText : Boolean;   //text fields white with black text, as in QuickPlay 4.7
      _bMediaTextBGEnabled : Boolean; //image (tiles) behind the text fields (uMediaTextBack)
      _MediaTextBGImage : String;     //that image
      _iMediaReadableText : Integer;  //rtOff / rtBlackWhite / rtGrey (uJVirtualTree)
      _iMediaScrollImages : Integer;  //scrolling the ROM list: 0 every image, 1 skip slow ones
      _bCardPicArea : Boolean;        //cards (Card View, thumbnails): lighter area behind the picture
      _MediaIconBackColor : TColor;   //corner icons (manual, video) of image tabs
      _MediaIconColor : TColor;
      _iSysInfoHeight : Integer;      //height of the system information text (0 = not set)
      _iMediaInfoHeight : Integer;    //height of the info text below images (0 = not set)
      _bRememberROM : boolean;  //remember the last selected ROM when closing and reopening.

      _bUseRealEmuIcons : Boolean;
      _bUseRealToolIcons : Boolean;
      _sMameExtrasDir: string;   //root directory for mame assets like icons and ini files
      _sMameXMLPath: String;     //location of the last scanned full mame xml file path (--listxml output of mame proper)
      _sMameXMLVersion: String;  //qpNode writes this here, the version string in the xml
      _sMametoolMameExeName: String; //the emu name of the Mame executable last selected in mame options
      _sMametoolMameExePath: String; //the filename of the Mame executable last selected in mame options
      _sMameFileManagerFilePath: String; //Path to an output of the program MameFileManger, essentially a mame filter file of rommames
      _sMessIconDir : String;    //icons dir for system/romlist icons in sidebar roms panel.
      _bMameFilePaths : boolean; //print filepaths or not in MAME romdatas
      _sMameFilePathsRomsType : String; //do we have 7z or zipped MAME roms
      _sMameZipType : String; //do we have non-merged, split or merged MAME roms
      _sMameRomPath : String;  //the bare rompath that node obtains from mame's ini file
      _sMameRomPathTypeRomsPath : String; //user selected path for mame 'Roms' - derived from MameRomPath
      _sMameRomPathTypeChdsPath : String; //user selected path for mame 'Chds' - derived from MameRomPath
      _sMameRomPathTypeSoftlistRomsPath : String;  //user selected path for mame 'SoftlistRoms' - derived from MameRomPath
      _sMameRomPathTypeSoftlistChdsPath : String;  //user selected path for mame 'SoftlistChds' - derived from MameRomPath

      //and here's all the checkboxes in the mame printer
      _bMameOptBios : boolean;
      _bMameOptCasino: boolean;
      _bMameOptClones: boolean;
      _bMameOptMature: boolean;
      _bMameOptMechanical: boolean;
      _bMameOptMess: boolean;
      _bMameOptPreliminary: boolean;
      _bMameOptPrintClub: boolean;
      _bMameOptSimulator: boolean;
      _bMameOptTableTop: boolean;
      _bMameOptQuiz: boolean;
      _bMameOptUtilities: boolean;
      _bMameOptCompany: boolean;
      _bMameOptGenre: boolean;
      _bMameOptNPlayers: boolean;
      _bMameOptRating: boolean;
      _bMameOptSeries: boolean;
      _bMameOptVersion: boolean;
      _bMameOptYear:  boolean;


      _bSaveCols : boolean;     //save column widths and positions.
      _bRomImages : boolean;    //allow ICONS in the ROMs listing.
      _bIncVersion : boolean;   //include an emulator version string in the rom listing.
      _iIconSize : integer;    //size for each rom in roms list view
      _iIconSizeDir : integer; //size for emu icons


      //variable to store whether QuickPlay can write to this disk
      _AllowWrite : Boolean;
      _NoDats : Boolean;
      _DatsUpToDate : Boolean;

      {Main Config Variables}
      _ShowTabsInSideBar : Boolean;
      _FolderExpandMode : TQPFolderExpandMode;

      _CheckForUpdatesOnStart : Boolean;

      // Ratings
      _qprRatingsMode : TQPRatingsMode;
      _RatingsRangeLow : Integer;
      _RatingsRangeHigh : Integer;
      _RatingsCustom : TStringList;

      procedure SetTabsInSideBar(value : Boolean);

    Public

      Paths : TQPPaths;
      RunOptions : TQPRunOptions;

      Constructor Create;
      destructor Destroy;override;
      procedure BackupData(UseName : TFileName);
      Procedure CreateDefaultIni(Reset : boolean; Path : String);
      procedure CreateGoodCodes(path : string);
      procedure CreateLanguage(path : string);
      procedure CreateSysDat(path: string);
      procedure CreateSysFileExt(path: string);
      procedure CreateTools(path: string);
      procedure CreateEmulators(path: string);
      procedure CreateMediaPanelCfg(path: string);
      procedure CreateTypeDat(path : string);
      procedure CreateSystemMapping(path : string);
      Function ExtractModeToPath(Mode : TQPExtractDest) : String;
      Procedure HideShowCol(Directory : String);
      procedure LoadDimensions(Layout : Integer);
      procedure LoadIni();
      Procedure LoadLastROM();
      procedure RestoreData(DataFile : TFileName);
      procedure PathSetup();
      procedure CreateToolFiles(const SubDir : String = '');
      procedure Ratings(var strList : TStrings);overload;
      procedure Ratings(Cmb : TComboBox);overload;
      Procedure SaveAllSettings();
      procedure SaveDefaultColumns(cols : array of Boolean);
      procedure SaveUISettings();
      Procedure SaveCurrentROM(Dir : String; ROM : TObject);
      Procedure SetupWindow();

      //property to say whether file write access is allowed.
      Property AllowWrite : Boolean Read _AllowWrite write _AllowWrite;

      //Wallpaper setttings
      Property Backgrounds : TQPBackgroundCfg read _bg write _bg;

      //General Properties
      Property CheckForUpdatesOnStart : Boolean read _CheckForUpdatesOnStart write _CheckForUpdatesOnStart;
      Property AutoDelRoms : boolean Read _bAutoDel Write _bAutoDel;
      Property MiniOnRun : Boolean Read _bMiniOnRun Write _bMiniOnRun;
      Property UseOldMini : Boolean Read _bOldMini Write _bOldMini;
      Property UseRunDlg : Boolean Read _bUseRunDLG Write _bUseRunDLG;
      Property RememberLast : Boolean Read _bRememberROM write _bRememberROM;
      Property UseImagesForROMs : Boolean Read _bRomImages Write _bRomImages;
      Property ClearFilter : Boolean Read _bClearFilter Write _bClearFilter;
      Property Joy : Boolean Read _bJoy Write _bJoy;
      Property VideoEnabled : Boolean Read _bVideoEnabled Write _bVideoEnabled;
      Property VideoDelay : Integer Read _iVideoDelay Write _iVideoDelay;
      Property RandomEnabled : Boolean Read _bRandomEnabled Write _bRandomEnabled;
      Property RandomDelay : Integer Read _iRandomDelay Write _iRandomDelay;
      Property VideoSound : Boolean Read _bVideoSound Write _bVideoSound;
      Property VideoInBackground : Boolean Read _bVideoInBackground Write _bVideoInBackground;
      Property MediaBackColor : TColor Read _MediaBackColor Write _MediaBackColor;
      Property MediaTextBackColor : TColor Read _MediaTextBackColor Write _MediaTextBackColor;
      Property MediaTextFont : TFont Read _MediaTextFont;
      Property MediaClassicText : Boolean Read _bMediaClassicText Write _bMediaClassicText;
      Property MediaTextBGEnabled : Boolean Read _bMediaTextBGEnabled Write _bMediaTextBGEnabled;
      Property MediaTextBGImage : String Read _MediaTextBGImage Write _MediaTextBGImage;
      //the image behind the text fields if it is to be shown, else ''
      Function MediaTextBackImage() : String;
      Property MediaReadableText : Integer Read _iMediaReadableText Write _iMediaReadableText;
      Property MediaScrollImages : Integer Read _iMediaScrollImages Write _iMediaScrollImages;
      Property CardPicArea : Boolean Read _bCardPicArea Write _bCardPicArea;
      Procedure StyleMediaText(Memo : TMemo);
      Property MediaIconBackColor : TColor Read _MediaIconBackColor Write _MediaIconBackColor;
      Property MediaIconColor : TColor Read _MediaIconColor Write _MediaIconColor;
      Property SysInfoHeight : Integer Read _iSysInfoHeight Write _iSysInfoHeight;
      Property MediaInfoHeight : Integer Read _iMediaInfoHeight Write _iMediaInfoHeight;
      Procedure LoadMediaPanelSettings(Ini : TMemIniFile);
      Procedure SaveMediaPanelSettings(Ini : TMemIniFile);
      Property SaveColumnSize : Boolean Read _bSaveCols Write _bSaveCols;
      Property AddVersion : Boolean Read _bIncVersion Write _bIncVersion;
      Property IconSize : Integer Read _iIconSize Write _iIconSize;
      Property IconSizeDir : Integer Read _iIconSizeDir Write _iIconSizeDir;

      Property FolderExpandMode : TQPFolderExpandMode read _FolderExpandMode write _FolderExpandMode;
      Property ShowTabsInSideBar : Boolean read _ShowTabsInSideBar write SetTabsInSideBar;

      Property UseRealEmuIcons : Boolean read _bUseRealEmuIcons write _bUseRealEmuIcons;
      Property UseRealToolIcons : Boolean read _bUseRealToolIcons write _bUseRealToolIcons;
      Property MameExtrasDir : string read _sMameExtrasDir write _sMameExtrasDir;
      Property MameXMLPath : string read _sMameXMLPath write _sMameXMLPath;
      Property MameXMLVersion : string read _sMameXMLVersion write _sMameXMLVersion;
      Property MametoolMameExeName : string read _sMametoolMameExeName write _sMametoolMameExeName;
      Property MametoolMameExePath : string read _sMametoolMameExePath write _sMametoolMameExePath;
      Property MameFileManagerFilePath : string read _sMameFileManagerFilePath write _sMameFileManagerFilePath;
      Property MessIconDir : string read _sMessIconDir write _sMessIconDir;
      Property MameFilePaths : Boolean read _bMameFilePaths write _bMameFilePaths;
      Property MameFilePathsRomsType : string read _sMameFilePathsRomsType write _sMameFilePathsRomsType;
      Property MameZipType : string read _sMameZipType write _sMameZipType ;
      Property MameRomPath : string read _SMameRomPath write _sMameRomPath ;
      Property MameRomPathTypeRomsPath : string read _sMameRomPathTypeRomsPath write _sMameRomPathTypeRomsPath ;
      Property MameRomPathTypeChdsPath : string read _sMameRomPathTypeChdsPath write _sMameRomPathTypeChdsPath ;
      Property MameRomPathTypeSoftlistRomsPath : string read _sMameRomPathTypeSoftlistRomsPath write _sMameRomPathTypeSoftlistRomsPath ;
      Property MameRomPathTypeSoftlistChdsPath : string read _sMameRomPathTypeSoftlistChdsPath write _sMameRomPathTypeSoftlistChdsPath ;

      //and here's all the check boxes in the mame printer
      property MameOptBios : Boolean read _bMameOptBios write _bMameOptBios;
      property MameOptCasino : Boolean read _bMameOptCasino write _bMameOptCasino;
      property MameOptClones : Boolean read _bMameOptClones write _bMameOptClones;
      property MameOptMature : Boolean read _bMameOptMature write _bMameOptMature;
      property MameOptMechanical : Boolean read _bMameOptMechanical write _bMameOptMechanical;
      property MameOptMess : Boolean read _bMameOptMess write _bMameOptMess;
      property MameOptPreliminary : Boolean read _bMameOptPreliminary write _bMameOptPreliminary;
      property MameOptPrintClub : Boolean read _bMameOptPrintClub write _bMameOptPrintClub;
      property MameOptSimulator : Boolean read _bMameOptSimulator write _bMameOptSimulator;
      property MameOptTableTop : Boolean read _bMameOptTableTop write _bMameOptTableTop;
      property MameOptQuiz : Boolean read _bMameOptQuiz write _bMameOptQuiz;
      property MameOptUtilities : Boolean read _bMameOptUtilities write _bMameOptUtilities;
      property MameOptCompany : Boolean read _bMameOptCompany write _bMameOptCompany;
      property MameOptGenre  : Boolean read _bMameOptGenre write _bMameOptGenre;
      property MameOptNPlayers : Boolean read _bMameOptNPlayers write _bMameOptNPlayers;
      property MameOptRating : Boolean read _bMameOptRating write _bMameOptRating;
      property MameOptSeries : Boolean read _bMameOptSeries write _bMameOptSeries;
      property MameOptVersion : Boolean read _bMameOptVersion write _bMameOptVersion;
      property MameOptYear : Boolean read _bMameOptYear write _bMameOptYear;



      Property NoDats : Boolean Read _NoDats Write _NoDats;
      Property DatsCurrent : Boolean Read _DatsUpToDate write _DatsUpToDate;
      //Ratings properties.
      Property RatingsMode : TQPRatingsMode read _qprRatingsMode write _qprRatingsMode;
      Property RatingsLow : Integer read _RatingsRangeLow write _RatingsRangeLow;
      Property RatingsHigh : Integer read _RatingsRangeHigh write _RatingsRangeHigh;
      Property RatingsCustom : TStringList Read _RatingsCustom write _RatingsCustom;
  end;


//height for a text box at the bottom of a media tab (see implementation).
function MediaInfoBoxHeight(Saved, Available, Default : Integer) : Integer;
//for WM_CTLCOLORSTATIC / WM_CTLCOLOREDIT of the form a media text field sits
//on: gives the field its colours (see implementation).  False if the message
//isn't for Memo.
function PaintMediaText(Memo : TMemo; var Msg : TWMCtlColor) : Boolean;
//background of a list with search results: the list's own background (colour
//and, if given, an image repeated over it) with the magnifier of LoupeFile
//(find.png) as a faint watermark in TextColor.  The picture holds one
//magnifier and is repeated by the list, as find.png was; with a tile image it
//is a whole number of tiles big, so the tiles still join without seams.
//False if LoupeFile can't be loaded (then Pic is unchanged).
function MakeSearchBackground(Pic : TPicture; const LoupeFile, TileFile : String;
  BackColor, TextColor : TColor) : Boolean;
//brightness of a colour, 0 (black) .. 255 (white).
function ColorBrightness(aColor : TColor) : Integer;
//Fore, or (Mode, see uJVirtualTree) black / white / grey if Fore can hardly
//be read on Back.
function ReadableTextColor(Fore, Back : TColor; Mode : Integer = 1) : TColor;

implementation

uses Windows, JCLFileUtils, JCLStrings, fMain, uJFile, uRom,
     JclSysInfo, uJUtilities, uQPConst, uJCompression, uJVirtualTree,
     uQPCompObj, ujMiscResourceStrs, uStyle, uMediaTextBack;

const
  // Restomod defaults for a new installation (no settings.ini values yet):
  // width and position of the 15 ROM list columns and the window size.
  DEF_COL_SIZE : array[0..14] of Integer =
    (242, 83, 284, 101, 159, 50, 97, 101, 76, 105, 52, 97, 94, 75, 90);
  DEF_COL_POS : array[0..14] of Integer =
    (0, 4, 11, 10, 9, 2, 7, 12, 5, 13, 8, 3, 1, 6, 14);
  DEF_WIN_LEFT = 364;
  DEF_WIN_TOP = 156;
  DEF_WIN_WIDTH = 1671;
  DEF_WIN_HEIGHT = 1125;


{-----------------------------------------------------------------------------}

procedure TQPSettings.SetTabsInSideBar(value : Boolean);
var
  i : Integer;
begin
  Self._ShowTabsInSideBar := Value;
  for i := 0 to MainFrm.pgSideBar.PageCount-1 do
    MainFrm.pgSideBar.Pages[i].TabVisible := Value;

  MainFrm.pgSideBar.ActivePageIndex := 0;
end;

{-----------------------------------------------------------------------------}

procedure TQPSettings.BackupData(UseName : TFileName);
var
  zFilter : TStrings;
begin
  zFilter := TStringList.Create;
  try
    zFilter.Add('data\*.*');
    zFilter.Add('dats\*.*');
    zFilter.Add('search\*.*');
    uQPCompObj.Compression.CompressDirectory(Paths.AppDir, UseName, zFilter);
  finally
    FreeAndNil(zFilter);
  end;
end;
{-----------------------------------------------------------------------------}

Procedure TQPSettings.CreateDefaultIni(Reset : boolean; Path : String);
Var
  Ini : TMemIniFile;
Begin

  If (Reset = true) OR (FileExists(Path) = false) then
  Begin
    Ini := TMemIniFile.Create(Path);

    try
    Ini.Clear;

    //General Settings

    Ini.WriteBool('Main','ChkAutoDel',False);
    Ini.WriteBool('Main','ChkMinimise', True);
    Ini.WriteBool('Main', 'ChkOldMini', false);
    Ini.WriteBool('Main', 'ChkRunDlg', False);
    Ini.WriteBool('Main', 'ChkClearFilter', true);
    Ini.WriteBool('Main', 'ChkRememberROM', True);
    Ini.WriteBool('Main', 'ChkJoy', false);

    //ROM list options
    Ini.WriteBool('RomOptions','ChkCol',True);
    Ini.WriteBool('RomOptions','ChkRomGridlines',False);
    Ini.WriteBool('RomOptions','ChkRomHotTrack',False);
    Ini.WriteBool('RomOptions','ChkListImages',True);
    Ini.WriteBool('RomOptions','ChkRomRowSel',True);
    Ini.WriteBool('RomOptions','ChkRomHints', True);

    //Directory list options
    Ini.WriteBool('DirOptions', 'ChkDirGridlines', false);
    Ini.WriteBool('DirOptions', 'ChkDirHotTrack', false);
    Ini.WriteBool('DirOptions', 'ChkDirRowSel', false);
    Ini.WriteBool('DirOptions', 'ChkDirHints', true);

    //Media Options
    Ini.WriteBool('Main', 'ChkSearchROMdir', true);
    Ini.WriteBool('Main', 'ChkCloneSearch', true);
    Ini.WriteInteger('Main', 'SearchType', 1);

    //Mouse Options
    Ini.WriteBool('PadEmulation', 'ChkMouseEmu', False);
    Ini.WriteBool('PadEmulation', 'ChkPadAnalog', False);
    Ini.WriteInteger('PadEmulation', 'MouseCnt', 5);
    Ini.WriteInteger('PadEmulation', 'MouseRefresh', 10);

    //Version String
    Ini.WriteString('Version', 'QP', QPVer );
    if _AllowWrite then
      Ini.UpdateFile;

    //free the ini file object
    finally
      FreeAndNil(Ini);
    end;

  end;


End;

{-----------------------------------------------------------------------------}

procedure TQPSettings.CreateGoodCodes(path : string);
var
  lang : Tstringlist;
  tmpStream: TResourceStream;
begin

  if not _AllowWrite then
    Exit;

  lang := Tstringlist.Create;
  try

    tmpStream := TResourceStream.Create( HInstance, 'goodcodes_txt', 'TEXT' );
    try
      lang.LoadFromStream( tmpStream );
    finally
      FreeAndNil(tmpStream);
    end;

    lang.SaveToFile(path);
  finally
    FreeAndNil(lang);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TQPSettings.CreateLanguage(path : string);
var
  lang : Tstringlist;
  tmpStream: TResourceStream;
begin

  if not _AllowWrite then
    Exit;

  lang := Tstringlist.Create;
  try

    tmpStream := TResourceStream.Create( HInstance, 'language_txt', 'TEXT' );
    try
      lang.LoadFromStream( tmpStream );
    finally
      FreeAndNil(tmpStream);
    end;

    lang.SaveToFile(path);
  finally
    FreeAndNil(lang);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TQPSettings.CreateSysDat(path : string);
var
  dat : Tstringlist;
  tmpStream: TResourceStream;
begin

  if not _AllowWrite then
    Exit;

  dat := Tstringlist.Create;
  try
    tmpStream := TResourceStream.Create( HInstance, 'systems_txt', 'TEXT' );
    try
      dat.LoadFromStream( tmpStream );
    finally
      FreeAndNil(tmpStream);
    end;
    dat.SaveToFile(path);
  finally
    FreeAndNil(dat);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TQPSettings.CreateSysFileExt(path: string);
var
  dat : Tstringlist;
  tmpStream: TResourceStream;
begin

  if not _AllowWrite then
    Exit;

  dat := Tstringlist.Create;
  try
    tmpStream := TResourceStream.Create( HInstance, 'SysFileExt_txt', 'TEXT' );
    try
      dat.LoadFromStream( tmpStream );
    finally
      FreeAndNil(tmpStream);
    end;
    dat.SaveToFile(path);
  finally
    FreeAndNil(dat);
  end;
end;

{-----------------------------------------------------------------------------}
procedure TQPSettings.CreateTools(path: string);
var
  dat : Tstringlist;
  tmpStream: TResourceStream;
begin

  if not _AllowWrite then
    Exit;

  dat := Tstringlist.Create;
  try
    tmpStream := TResourceStream.Create( HInstance, 'Tools_txt', 'TEXT' );
    try
      dat.LoadFromStream( tmpStream );
    finally
      FreeAndNil(tmpStream);
    end;
    dat.SaveToFile(path);
  finally
    FreeAndNil(dat);
  end;
end;

{-----------------------------------------------------------------------------}
procedure TQPSettings.CreateEmulators(path: string);
var
  dat : Tstringlist;
  tmpStream: TResourceStream;
begin

  if not _AllowWrite then
    Exit;

  dat := Tstringlist.Create;
  try
    tmpStream := TResourceStream.Create( HInstance, 'Emulators_txt', 'TEXT' );
    try
      dat.LoadFromStream( tmpStream );
    finally
      FreeAndNil(tmpStream);
    end;
    dat.SaveToFile(path);
  finally
    FreeAndNil(dat);
  end;
end;
{-----------------------------------------------------------------------------}
procedure TQPSettings.CreateMediaPanelCfg(path: string);
var
  dat : Tstringlist;
  tmpStream: TResourceStream;
begin

  if not _AllowWrite then
    Exit;

  dat := Tstringlist.Create;
  try
    tmpStream := TResourceStream.Create( HInstance, 'Media_txt', 'TEXT' );
    try
      dat.LoadFromStream( tmpStream );
    finally
      FreeAndNil(tmpStream);
    end;
    dat.SaveToFile(path);
  finally
    FreeAndNil(dat);
  end;
end;
{-----------------------------------------------------------------------------}
// dats\system_mapping.csv: QuickPlay system -> its names in other frontends and
// scrapers, used by QuickPlay and the tools.  Made from the default.
procedure TQPSettings.CreateSystemMapping(path : string);
var
  tmpStream : TResourceStream;
begin
  if not _AllowWrite then
    Exit;

  tmpStream := TResourceStream.Create(HInstance, 'mapping_txt', 'TEXT');
  try
    tmpStream.SaveToFile(path);
  finally
    FreeAndNil(tmpStream);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TQPSettings.CreateTypeDat(path : string);
var
  Types : Tstringlist;
  tmpStream: TResourceStream;
begin

  if not _AllowWrite then
    Exit;

  Types := Tstringlist.Create;
  try

    tmpStream := TResourceStream.Create( HInstance, 'type_txt', 'TEXT' );
    try
      Types.LoadFromStream( tmpStream );
    finally
      FreeAndNil(tmpStream);
    end;

    Types.SaveToFile(path);
  finally
    FreeAndNil(Types);
  end;
end;

{-----------------------------------------------------------------------------}

Function TQPSettings.ExtractModeToPath(Mode : TQPExtractDest) : String;
begin
  Case Mode of
    qemROMDir : Result := '';
    qemQPDir : Result := Self.Paths.QPTempDir;
    qemSysTempDir : Result := JCLSysInfo.GetWindowsTempFolder();
  end;
end;

{-----------------------------------------------------------------------------}

Procedure TQPSettings.HideShowCol(Directory : String);
Var
  I : Integer;
  Ini : TMemIniFile;
  ColSet : Boolean;

Begin

  ColSet := False;

  If Directory <> '' then
  begin

    Ini := TMemIniFile.Create(Directory + 'folders.ini');
    Try

     If Ini.SectionExists('ColView') then
     begin
       For i := 0 to MainFrm.VTRoms.Header.Columns.Count-1 do
         if Ini.ReadBool('ColView', IntToStr(i), true) then
           MainFrm.VTRoms.Header.Columns.Items[i].Options := MainFrm.VTRoms.Header.Columns.Items[i].Options + [coVisible]
         Else
           MainFrm.VTRoms.Header.Columns.Items[i].Options := MainFrm.VTRoms.Header.Columns.Items[i].Options - [coVisible];

       ColSet := True;
     end;

    Finally
      Ini.Free;
    end;
  end;

  If not ColSet then
  begin
    Ini := TMemIniFile.Create(Paths.SettingsFile);
    Try

     For i := 0 to MainFrm.VTRoms.Header.Columns.Count-1 do
       if Ini.ReadBool('ColView', IntToStr(i), true) then
         MainFrm.VTRoms.Header.Columns.Items[i].Options := MainFrm.VTRoms.Header.Columns.Items[i].Options + [coVisible]
       Else
         MainFrm.VTRoms.Header.Columns.Items[i].Options := MainFrm.VTRoms.Header.Columns.Items[i].Options - [coVisible];

    Finally
      Ini.Free;
    end;
  end;
  
End;

{-----------------------------------------------------------------------------}

procedure TQPSettings.LoadDimensions(Layout : Integer);
var
  Ini : TmemIniFile;
  defaults : Array [0..3] of Integer;
begin

  //create sensible defaults for the type of layout sent in.
  Case Layout of
    qpwNormal :       begin
                        // Restomod defaults (window 1671 x 1125)
                        Defaults[0] := 649;    // ImgHorz
                        Defaults[1] := 1047;   // ImgVert
                        Defaults[2] := 287;    // DirHorz
                        Defaults[3] := 1047;   // DirVert
                      end;
    qpwVertical :     begin
                        Defaults[0] := 800;
                        Defaults[1] := 100;
                        Defaults[2] := 800;
                        Defaults[3] := 150;
                      end;
    qpwDirOnTop :     begin
                        Defaults[0] := 185;
                        Defaults[1] := 374;
                        Defaults[2] := 800;
                        Defaults[3] := 150;
                      end;
    qpwImgToBottom :  Begin
                        Defaults[0] := 800;
                        Defaults[1] := 100;
                        Defaults[2] := 161;
                        Defaults[3] := 374;
                      end;
  end;

  Ini := TMemIniFile.Create(Paths.SettingsFile);
  try
    MainFrm.SplitImgHorz := Ini.ReadInteger('Layout-'+IntToStr(Layout), 'ImgHorz', Defaults[0]);
    MainFrm.SplitImgVert := Ini.ReadInteger('Layout-'+IntToStr(Layout), 'ImgVert', Defaults[1]);
    MainFrm.SplitDirHorz := Ini.ReadInteger('Layout-'+IntToStr(Layout), 'DirHorz', Defaults[2]);
    MainFrm.SplitDirVert := Ini.ReadInteger('Layout-'+IntToStr(Layout), 'DirVert', Defaults[3]);
  finally
    FreeAndNil(Ini);
  end;
end;

{-----------------------------------------------------------------------------}

//procedure to set up the window size and other related settings
procedure TQPSettings.LoadIni();
var
  Ini : TMemIniFile;
  I : Integer;
  AllPos: Boolean;
  tmpStream : TMemoryStream;
  Cfg : TJVTConfig;
  nTargetPos : Integer;
  SavedPos : array of Integer;
begin

  with MainFrm do
  begin

    Ini := TMemIniFile.Create(Paths.SettingsFile);
    try

      //check that all dat files are up to date.
      If StrCompare(Ini.ReadString('Version', 'QP', ''), '3.8.1') = 0 then   //todo - check this
        _DatsUpToDate := False;

      MainFrm.WindowLayout := Ini.ReadInteger('Windows', 'WindowLayout', qpwNormal);

      // SET UP VARIABLES

      _CheckForUpdatesOnStart := Ini.ReadBool('Main', 'CheckForUpdatesOnStart', True);

      //Load the AutoDelete roms linked to deleted emulator option
      _bAutoDel := Ini.ReadBool('Main','ChkAutoDel', False);

      //Load the Minimise when running a rom value
      _bMiniOnRun := Ini.ReadBool('Main','ChkMinimise', True);

      //this variable allows you to use the OLD style minimising.
      _bOldMini := Ini.ReadBool('Main', 'ChkOldMini', false);

      //load the use Run Rom Dialog when launching a game
      _bUseRunDLG := Ini.ReadBool('Main', 'ChkRunDlg', True);

      //clear filter variable - boolean
      _bClearFilter := Ini.ReadBool('Main', 'ChkClearFilter', true);

      //clear joy variable - boolean
      _bJoy := Ini.ReadBool('Main', 'ChkJoy', false);

      //media panel: video and the look of images and text fields
      LoadMediaPanelSettings(Ini);

      //remember ROM variable
      _bRememberROM := Ini.ReadBool('Main', 'ChkRememberROM', True);

      // temporary directory extraction setting.
      RunOptions.ExtractMode := TQPExtractDest(Ini.ReadInteger('Main', 'TempExtrDir', 1));

      //power scheme changing setting
      RunOptions.GeneralPowerScheme := Ini.ReadString('Main', 'PwrScheme', QP_DONT_CHANGE);

      _bUseRealEmuIcons := Ini.ReadBool('IconThread', 'Emus', True);
      _bUseRealToolIcons := Ini.ReadBool('IconThread', 'Tools' , True);

      //MAME Settings
      _sMameExtrasDir := Ini.ReadString('MAME', 'MameExtrasPath', '');
      _sMameXMLPath := Ini.ReadString('MAME', 'MameXMLPath', '');
      _sMameXMLVersion := Ini.ReadString('MAME', 'MameXMLVersion', '');
      _sMametoolMameExeName := Ini.ReadString('MAME', 'MametoolMameExeName', '');
      _sMametoolMameExePath := Ini.ReadString('MAME', 'MametoolMameExePath', '');
      _sMameFileManagerFilePath := Ini.ReadString('MAME', 'MameFileManagerFilePath', '');
      _bMameFilePaths := Ini.ReadBool('MAME', 'MameFilePaths', False);
      _sMameZipType := Ini.ReadString('MAME', 'MameZipType', '');
      _sMameFilePathsRomsType := Ini.ReadString('MAME', 'MameFilePathsRomsType', '');
      _SMameRomPath := Ini.ReadString('MAME', 'MameRomPath', '')  ;
      _sMameRomPathTypeRomsPath := Ini.ReadString('MAME', 'MameRomPathTypeRomsPath', '')  ;
      _sMameRomPathTypeChdsPath := Ini.ReadString('MAME', 'MameRomPathTypeChdsPath', '')  ;
      _sMameRomPathTypeSoftlistRomsPath := Ini.ReadString('MAME', 'MameRomPathTypeSoftlistRomsPath', '')  ;
      _sMameRomPathTypeSoftlistChdsPath := Ini.ReadString('MAME', 'MameRomPathTypeSoftlistChdsPath', '')  ;

      //and here's all the checkobxes from the mame printer
      _bMameOptBios := Ini.ReadBool('MAME', 'MameOptBios', True);
      _bMameOptCasino := Ini.ReadBool('MAME', 'MameOptCasino', True);
      _bMameOptClones := Ini.ReadBool('MAME', 'MameOptClones', True);
      _bMameOptMature := Ini.ReadBool('MAME', 'MameOptMature', True);
      _bMameOptMechanical := Ini.ReadBool('MAME', 'MameOptMechanical', True);
      _bMameOptMess := Ini.ReadBool('MAME', 'MameOptMess', True);
      _bMameOptPreliminary := Ini.ReadBool('MAME', 'MameOptPreliminary', True);
      _bMameOptPrintClub := Ini.ReadBool('MAME', 'MameOptPrintClub', True);
      _bMameOptSimulator := Ini.ReadBool('MAME', 'MameOptSimulator', True);
      _bMameOptTableTop := Ini.ReadBool('MAME', 'MameOptTableTop', True);
      _bMameOptQuiz := Ini.ReadBool('MAME', 'MameOptQuiz', True);
      _bMameOptUtilities := Ini.ReadBool('MAME', 'MameOptUtilities', True);
      _bMameOptCompany := Ini.ReadBool('MAME', 'MameOptCompany', False);
      _bMameOptGenre := Ini.ReadBool('MAME', 'MameOptGenre', False);
      _bMameOptNPlayers := Ini.ReadBool('MAME', 'MameOptNPlayers', False);
      _bMameOptRating := Ini.ReadBool('MAME', 'MameOptRating', False);
      _bMameOptSeries := Ini.ReadBool('MAME', 'MameOptSeries', False);
      _bMameOptVersion := Ini.ReadBool('MAME', 'MameOptVersion', False);
      _bMameOptYear := Ini.ReadBool('MAME', 'MameOptYear', False);

      //Ratings settings
      _qprRatingsMode := TQPRatingsMode(Ini.ReadInteger('Ratings', 'Mode', 1));
      Self._RatingsRangeLow := Ini.ReadInteger('Ratings', 'low', 1);
      Self._RatingsRangeHigh := Ini.ReadInteger('Ratings', 'high', 100);
      tmpStream := TMemoryStream.Create;
      try
        Ini.ReadBinaryStream('Ratings', 'Custom', tmpStream);
        tmpStream.Position := 0;
        Self._RatingsCustom.LoadFromStream(tmpStream);
      finally
        FreeAndNil(tmpStream);
      end;

      //sidebar settings.
      Self.ShowTabsInSideBar := Ini.ReadBool('Sidebar', 'ShowTabs', True);
      Self._FolderExpandMode := TQPFolderExpandMode(Ini.ReadInteger('Main', 'DirExpandMode', 1));

      {------------------------------------}
      // Set up all the treeviews now.

      //set up the image bkgrounds
      
      _bg.DefaultROMBG := Ini.ReadBool('vtroms', 'EnableBGImage', False);

      Cfg := TJVTConfig.Create;
      try
        Cfg.VT := @MainFrm.VTRoms;
        Cfg.PBGImage := @_bg.ROMBG;
        Cfg.LoadFromIni(Ini);
        Cfg.Configure;

        Cfg.VT := @MainFrm.VTdir;
        Cfg.PBGImage := @_bg.DirBG;
        Cfg.LoadFromIni(Ini);
        Cfg.Configure;

        Cfg.VT := @MainFrm.VTSearches;
        Cfg.PBGImage := @_bg.SearchBG;
        Cfg.LoadFromIni(Ini);
        Cfg.Configure;

        Cfg.VT := @MainFrm.VTEmus;
        Cfg.PBGImage := @_bg.EmuBG;
        Cfg.LoadFromIni(Ini);
        Cfg.Configure;
        
        Cfg.VT := @MainFrm.vtTools;
        Cfg.PBGImage := @_bg.ToolBG;
        Cfg.LoadFromIni(Ini);
        Cfg.Configure;
      finally
        FreeAndNil(Cfg);
      end;

      //Load the Save Column Sizes option
      _bSaveCols := Ini.ReadBool('RomOptions','ChkCol', True);

      VTRoms.Header.SortColumn := Ini.ReadInteger('Windows', 'SortColumn', 0);
      If Ini.ReadBool('Windows', 'SortAsc', true) then
        VTRoms.Header.SortDirection := sdAscending
      else
        VTRoms.Header.SortDirection := sdDescending;

      //Set the column positions.

      with MainFrm.VTRoms do
      Begin

      //check we have a list of column positions
      AllPos := true;
      For I := 0 to Header.Columns.Count-1 do
        If Ini.ValueExists('ColPos', IntToStr(I)) = false then
          AllPos := False;

      //no saved column order at all (new installation): use the defaults
      if (not AllPos) and (not Ini.SectionExists('ColPos')) and
         (Header.Columns.Count = Length(DEF_COL_POS)) then
      begin
        For nTargetPos := 0 to Header.Columns.Count-1 do
          For I := 0 to Header.Columns.Count-1 do
            if DEF_COL_POS[I] = nTargetPos then
            begin
              Header.Columns.Items[I].Position := nTargetPos;
              Break;
            end;
      end;

      if AllPos then
      begin
        //Setting Position moves the other columns along, so setting them in
        //column order scrambled the saved layout.  Instead place the columns
        //from left to right: the one saved at position 0 first, then 1, ...
        SetLength(SavedPos, Header.Columns.Count);
        For I := 0 to Header.Columns.Count-1 do
          SavedPos[I] := Ini.ReadInteger('ColPos', IntToStr(i), I);

        For nTargetPos := 0 to Header.Columns.Count-1 do
          For I := 0 to Header.Columns.Count-1 do
            if SavedPos[I] = nTargetPos then
            begin
              Header.Columns.Items[I].Position := nTargetPos;
              Break;
            end;
      end;

      //no saved column sizes at all (new installation): use the defaults
      if (not Ini.SectionExists('ColSize')) and
         (Header.Columns.Count = Length(DEF_COL_SIZE)) then
        For i := 0 to Header.Columns.Count-1 do
          Header.Columns[i].Width := DEF_COL_SIZE[i];

      //If Column Save is turned on then load the sizes from Ini
      if _bSaveCols then
        For i := 0 to Header.Columns.Count-1 do
          If Ini.ValueExists('ColSize', IntToStr(i)) then
            Header.Columns[i].Width := Ini.ReadInteger('ColSize', IntToStr(i), 50);

      //set up which columns to show and which to hide.
      HideShowCol(MainFrm.GetSelectedFolder);

      _bIncVersion := Ini.ReadBool('RomOptions', 'ChkIncVersion', false);

      _iIconSize := Ini.ReadInteger('VTRoms', 'IconSize', 20);
      _iIconSizeDir := Ini.ReadInteger('VTDir', 'IconSizeDir', 24);

      //Load the Images in listview option
      _bRomImages := Ini.ReadBool('RomOptions','ChkListImages', True);

      end; //end of With MainFrm.VTRoms

      {------------------------------------}

      // SET UP THE MISC APPEARANCE OPTIONS
      
      // set up visiblility of the Directory Toolbar
      If (not Ini.ReadBool('Windows', 'ShowDBar', true)) and
         (MainFrm.TBDir.Visible) then
        ActDBarVisible.Execute;

      //set up the visibility of the ROM toolbar
      If (not Ini.ReadBool('Windows', 'ShowRBar', true)) and
         (MainFrm.TBRoms.Visible) then
        ActRBarVisible.Execute;

      //set up the visibility of the ROM toolbar
      If (not Ini.ReadBool('Windows', 'ShowFilter', true)) and
         (MainFrm.PanFilter.Visible) then
        ActFilterVisible.Execute;

      //set up the rom image panel
      If (not Ini.ReadBool('Windows', 'ShowImg', True)) and
         (MainFrm.pgMediaPanel.Visible) then
        ActImgVisible.Execute;

    finally
      FreeAndNil(Ini);
    end;

  end; //end of WITH MainFrm statement

end;

{-----------------------------------------------------------------------------}

Procedure TQPSettings.LoadLastROM();
var
  Ini : TMemIniFile;
  Dir, ROM : String;
  SType : TQPRefresh;
begin

  If _bRememberROM then
  begin
    Ini := TMemIniFile.Create(Paths.SettingsFile);
    try
      Dir := Ini.ReadString('LastROM', 'Dir', '');
      ROM := Ini.ReadString('LastROM', 'ROM', '');
      SType := TQPRefresh(Ini.ReadInteger('LastROM', 'Type', 1));
      MainFrm.JumpToROM(Dir, ROM, SType);
    Finally
      FreeAndNil(Ini);
    end;
  end;

end;

{-----------------------------------------------------------------------------}

procedure TQPSettings.PathSetup;
//var
  //ReadOnly : Boolean;
begin

 // ReadOnly := ( DiskFree(0) = 0 );
 _AllowWrite := (not IsDriveReadOnly(Paths.AppDir));

  // The QuickPlay executable directory
  Paths.AppDir := extractfilepath(paramstr(0));

  //  The directories for the various DAT files which QuickPlay requires
  Paths.CfgDir := Paths.AppDir + 'dats\';
  //The Data directories, which contain the roms' databases
  Paths.ROMSDir := Paths.AppDir + 'data\';
  //Search Directory is were virtual folders are stored.
  Paths.SearchDir := Paths.AppDir + 'search\';

  //now check that both these directories exist AND are writeable!
  if (not _AllowWrite) and
     (DirectoryExists(Paths.CfgDir) = false) and
     (DirectoryExists(Paths.ROMSDir) = false)  then
  begin
    Paths.AppDir := IncludeTrailingPathDelimiter(GetWindowsTempFolder) + 'qp\';
    CreateDir(Paths.AppDir);
    //now CHANGE the 2 directory variables.
    Paths.CfgDir := Paths.AppDir + 'dats\';
    Paths.ROMSdir := Paths.AppDir + 'data\';
    Paths.SearchDir := Paths.AppDir + 'search\';
    //we need to move the efind files so they are writeable
    if not DirectoryExists(Paths.AppDir + 'efind\') then
      DirCopy(extractfilepath(paramstr(0))+'efind\', Paths.AppDir + 'efind\', True);
      DirCopy(extractfilepath(paramstr(0))+'bin\', Paths.AppDir + 'bin\', True); //why would these need moving from install dir? maybe this has been list in time
  end;

  Paths.BinDir := Paths.AppDir + 'bin\';
  Paths.EFindDir := Paths.AppDir + 'efind\';
  //set up the temp directory.
  Paths.QPTempDir := Paths.AppDir + 'temp\';
  if not DirectoryExists(Paths.QPTempDir) then
    CreateDir(Paths.QPTempDir);
    
  //now configure the rest of the filenames.
  Paths.FavsFile := Paths.CfgDir + 'favs.dat';
  Paths.SettingsFile := Paths.CfgDir + 'settings.ini';
  Paths.GoodMergeFile := Paths.CfgDir + 'GoodCodes.dat';
  Paths.SystemsFile := Paths.CfgDir + 'systems.dat';
  Paths.GameTypeFile := Paths.CfgDir + 'type.txt';
  Paths.LanguageFile := Paths.CfgDir + 'language.txt';
  Paths.SysFileExtFile := Paths.CfgDir + 'SystemFileExts.ini';
  Paths.ToolsFile := Paths.CfgDir + 'Tools.ini';
  Paths.EmulatorsFile := Paths.CfgDir + 'Emulators.ini';
  Paths.MediaPanelCfgFile := Paths.CfgDir + 'MediaPanelCfg.ini';
  Paths.QPNodeFile:= Paths.BinDir + 'QPNode.exe';
  Paths.QPElectronFile:= Paths.BinDir + 'QPElectron\' + 'QPElectron.exe';

  If (DirectoryExists(Paths.ROMSDir) = false) and
     (DirectoryExists(Paths.CfgDir) = false) then
    _NoDats := True
  else
    _NoDats := False;

  //If the DATs dir doesnt exist, it is created.
  if not directoryExists(Paths.CfgDir) then
    CreateDir(Paths.CfgDir);

  if not directoryExists(Paths.SearchDir) then
    CreateDir(Paths.SearchDir);

  //Check is the settings.ini file exists, if it doesnt - create it
  if not fileexists(Paths.SettingsFile) then
    CreateDefaultIni(false, Paths.SettingsFile);

  if not FileExists(Paths.GoodMergeFile) then
    CreateGoodCodes(Paths.GoodMergeFile);

  //Check is the system.dat file exists, if it doesnt - create it
  if not fileexists(Paths.SystemsFile) then
    CreateSysDat(Paths.SystemsFile);

  //check the language file exists, and if not create it
  if not FileExists(Paths.LanguageFile) then
    CreateLanguage(Paths.LanguageFile);

  //check the game type dat file exists, and if not create it
  if not FileExists(Paths.GameTypeFile) then
    CreateTypeDat(Paths.GameTypeFile);

  if not FileExists(Paths.SysFileExtFile) then
    CreateSysFileExt(Paths.SysFileExtFile);

  //Check is the Tools.ini file exists, if it doesnt - create it
  if not fileexists(Paths.ToolsFile) then
    CreateTools(Paths.ToolsFile);

  //Check is the Emulators.ini file exists, if it doesnt - create it
  if not fileexists(Paths.EmulatorsFile) then
    CreateEmulators(Paths.EmulatorsFile);

   //Check is the MediaPanelCfg.ini file exists, if it doesnt - create it
  if not fileexists(Paths.MediaPanelCfgFile) then
    CreateMediaPanelCfg(Paths.MediaPanelCfgFile);

  //the table of the systems in other frontends (system_mapping.csv)
  if not FileExists(Paths.CfgDir + 'system_mapping.csv') then
    CreateSystemMapping(Paths.CfgDir + 'system_mapping.csv');

  //make sure the Data directory exists.
  if not DirectoryExists(Paths.ROMSDir) then
  begin
    If not _NoDats then
      MessageDlg(QP_ROMS_DATA_DIR_NOT_FOUND, mtInformation, [mbOK], 0);
    if not CreateDir(Paths.ROMSDir) then //create the directory specified.
      raise Exception.Create(J_CREATE_DIR_FAILED);
    if not CreateDir(Paths.ROMSDir+'quickplay') then //create the directory specified.
      raise Exception.Create(J_CREATE_DIR_FAILED);
  end;

  //the files of the tools that the user changes (paths.ini, ...)
  CreateToolFiles();

 end;

{-----------------------------------------------------------------------------}

// Files of the bundled tools that belong to the user (paths.ini, tables, ...)
// come with QuickPlay only as tools\defaults\...  The ones that are missing in
// the tools folder are copied from there; existing ones are never overwritten,
// so a new version of the tools folder can be copied over the old one.
procedure TQPSettings.CreateToolFiles(const SubDir : String);
var
  SR : TSearchRec;
  Source, Target : String;
begin
  Source := Paths.AppDir + 'tools\defaults\' + SubDir;
  Target := Paths.AppDir + 'tools\' + SubDir;
  if (not _AllowWrite) or (not DirectoryExists(Source)) then
    Exit;
  if SysUtils.FindFirst(Source + '*', faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Attr and faDirectory) <> 0 then
      begin
        if (SR.Name <> '.') and (SR.Name <> '..') then
          CreateToolFiles(SubDir + SR.Name + '\');
      end
      else if not FileExists(Target + SR.Name) then
      begin
        SysUtils.ForceDirectories(Target);
        //True: fails if the file exists.  Can't be copied: the tool says so
        Windows.CopyFile(PChar(Source + SR.Name), PChar(Target + SR.Name), True);
      end;
    until SysUtils.FindNext(SR) <> 0;
  finally
    SysUtils.FindClose(SR);
  end;
end;

{-----------------------------------------------------------------------------}

constructor TQPSettings.Create;
begin

  inherited Create();

  _RatingsCustom := TStringList.Create;
  _MediaTextFont := TFont.Create;

  _DatsUpToDate := True;

  PathSetup;

  If not _AllowWrite then
    MessageDlg(QP_DRIVE_READ_ONLY, mtWarning, [mbOK], 0);

  //set up the window
  SetupWindow();

  //Set up the window size and other settings from the registry
  LoadIni();
end;

{-----------------------------------------------------------------------------}

destructor TQPSettings.Destroy;
begin
  FreeAndNil(_RatingsCustom);
  FreeAndNil(_MediaTextFont);
  inherited Destroy();
end;

{-----------------------------------------------------------------------------}

procedure TQPSettings.Ratings(Cmb : TComboBox);
var
  tmpList : TStrings;
begin
  tmpList := TStringList.Create;
  try
    Self.Ratings(tmpList);
    cmb.Items.AddStrings(tmpList);
  finally
    FreeandNil(tmpList);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TQPSettings.Ratings(var strList : TStrings);
var
  i : Integer;
begin
  //first clear the list.
  strList.Clear;
  Case _qprRatingsMode of
    qprDefault :
      begin
        strList.Add(QP_RATING_5);
        strList.Add(QP_RATING_4);
        strList.Add(QP_RATING_3);
        strList.Add(QP_RATING_2);
        strList.Add(QP_RATING_1);
      end;

    qprStars :
      begin
        strList.Add('*****');
        strList.Add('****');
        strList.Add('***');
        strList.Add('**');
        strList.Add('*');
      end;

    qprNumeric :
      begin
        if _RatingsRangeLow < _RatingsRangeHigh then
        begin
          for i := Self._RatingsRangeLow to _RatingsRangeHigh do
            StrList.Add(IntToStr(i));
        end
        else
        begin
          for i := Self._RatingsRangeLow downto _RatingsRangeHigh do
            StrList.Add(IntToStr(i));
        end;
      end;

    qprCustom :
      begin
        strList.AddStrings(SElf._RatingsCustom);
      end;
      
  end;
end;

{-----------------------------------------------------------------------------}

procedure TQPSettings.RestoreData(DataFile : TFileName);
begin

  //if we cant write to disk there's no point going on
  If _AllowWrite = false then
    raise EJWarning.Create(J_DRIVE_READ_ONLY_SHORT);

  //first we delete the QP Data directories.
  DelTree(Paths.ROMSDir);
  DelTree(Paths.CfgDir);
  DelTree(Paths.SearchDir);
  uQPCompObj.Compression.UnCompressFile(DataFile, Paths.AppDir, False, True, True);

end;
{-----------------------------------------------------------------------------}

Procedure TQPSettings.SaveAllSettings();
var
  Ini : TMemIniFile;
  TmpStream : TMemoryStream;
begin
  Ini := TMemIniFile.create(Paths.SettingsFile);
  try

    Ini.EraseSection('Main');

    //General Options
    Ini.WriteBool('Main', 'CheckForUpdatesOnStart', _CheckForUpdatesOnStart);
    Ini.WriteBool('Main', 'ChkAutoDel', _bAutoDel);
    Ini.WriteBool('Main', 'ChkMinimise', _bMiniOnRun);
    Ini.WriteBool('Main', 'ChkOldMini', _bOldMini);
    Ini.WriteBool('Main', 'ChkRunDlg', _bUseRunDLG);
    Ini.WriteBool('Main', 'ChkClearFilter', _bClearFilter);
    Ini.WriteBool('Main', 'ChkRememberROM', _bRememberROM);
    Ini.WriteBool('Main', 'ChkJoy', _bJoy);

    SaveMediaPanelSettings(Ini);

    Ini.WriteInteger('Main', 'TempExtrDir', Integer(RunOptions.ExtractMode));
    Ini.WriteString('Main', 'PwrScheme', RunOptions.GeneralPowerScheme);

    Ini.WriteBool('IconThread', 'Emus', _bUseRealEmuIcons);
    Ini.WriteBool('IconThread', 'Tools', self._bUseRealToolIcons);

    //MAME Options
    Ini.WriteString('MAME', 'MameExtrasPath', self._sMameExtrasDir);
    Ini.WriteString('MAME', 'MameXMLPath', self._sMameXMLPath);
    Ini.WriteString('MAME', 'MameXMLVersion', self._sMameXMLVersion);
    Ini.WriteString('MAME', 'MametoolMameExeName', self._sMametoolMameExeName);
    Ini.WriteString('MAME', 'MametoolMameExePath', self._sMametoolMameExePath);
    Ini.WriteString('MAME', 'MameFileManagerFilePath', self._sMameFileManagerFilePath);
    Ini.WriteBool('MAME', 'MameFilePaths', self._bMameFilePaths);
    Ini.WriteString('MAME', 'MameZipType', self._sMameZipType);
    Ini.WriteString('MAME',  'MameFilePathsRomsType', self._sMameFilePathsRomsType);
    Ini.WriteString('MAME', 'MameRomPath', self._sMameRomPath);
    Ini.WriteString('MAME', 'MameRomPathTypeRomsPath', self._sMameRomPathTypeRomsPath);
    Ini.WriteString('MAME', 'MameRomPathTypeChdsPath', self._sMameRomPathTypeChdsPath);
    Ini.WriteString('MAME', 'MameRomPathTypeSoftlistRomsPath', self._sMameRomPathTypeSoftlistRomsPath);
    Ini.WriteString('MAME', 'MameRomPathTypeSoftlistChdsPath', self._sMameRomPathTypeSoftlistChdsPath);


    //and here's all the checboxes from the mame printer
    Ini.WriteBool('MAME', 'MameOptBios', Self._bMameOptBios);
    Ini.WriteBool('MAME', 'MameOptCasino', Self._bMameOptCasino);
    Ini.WriteBool('MAME', 'MameOptClones', Self._bMameOptClones);
    Ini.WriteBool('MAME', 'MameOptMature', Self._bMameOptMature);
    Ini.WriteBool('MAME', 'MameOptMechanical', Self._bMameOptMechanical);
    Ini.WriteBool('MAME', 'MameOptMess', Self._bMameOptMess);
    Ini.WriteBool('MAME', 'MameOptPreliminary', Self._bMameOptPreliminary);
    Ini.WriteBool('MAME', 'MameOptPrintClub', Self._bMameOptPrintClub);
    Ini.WriteBool('MAME', 'MameOptSimulator', Self._bMameOptSimulator);
    Ini.WriteBool('MAME', 'MameOptTableTop', Self._bMameOptTableTop);
    Ini.WriteBool('MAME', 'MameOptQuiz', Self._bMameOptQuiz);
    Ini.WriteBool('MAME', 'MameOptUtilities', Self._bMameOptUtilities);
    Ini.WriteBool('MAME', 'MameOptCompany', Self._bMameOptCompany);
    Ini.WriteBool('MAME', 'MameOptGenre', Self._bMameOptGenre);
    Ini.WriteBool('MAME', 'MameOptNPlayers', Self._bMameOptNPlayers);
    Ini.WriteBool('MAME', 'MameOptRating', Self._bMameOptRating);
    Ini.WriteBool('MAME', 'MameOptSeries', Self._bMameOptSeries);
    Ini.WriteBool('MAME', 'MameOptVersion', Self._bMameOptVersion);
    Ini.WriteBool('MAME', 'MameOptYear', Self._bMameOptYear);

    //ROM list options
    Ini.WriteBool('RomOptions', 'chkIncVersion', _bIncVersion);
    Ini.WriteInteger('VTRoms', 'IconSize', _iIconSize);
    Ini.WriteInteger('VTDir', 'IconSizeDir', _iIconSizeDir);

    Ini.WriteBool('RomOptions', 'ChkCol', _bSaveCols);
    Ini.WriteBool('RomOptions', 'ChkListImages', _bRomImages);

    //Ratings Settings
    Ini.WriteInteger('Ratings', 'Mode', Integer(_qprRatingsMode));
    Ini.WriteInteger('Ratings', 'low', Self._RatingsRangeLow);
    Ini.WriteInteger('Ratings', 'high', Self._RatingsRangeHigh);
    tmpStream := TMemoryStream.Create;
    try
      _RatingsCustom.SaveToStream(tmpStream);
      tmpStream.Position := 0;
      Ini.WriteBinaryStream('Ratings', 'Custom', TmpStream);
    finally
      FreeAndNil(tmpStream);
    end;

 //   write wallpaper settings
    Ini.WriteString('VTDir', 'BGImage', _bg.DirBG);
    Ini.WriteString('VTROMS', 'BGImage', _bg.ROMBG);
    Ini.WriteString('VTSearch', 'BGImage', _bg.SearchBG);
    Ini.WriteString('VTEmus', 'BGImage', _bg.EmuBG);
    Ini.WriteString('VTTools', 'BGImage', _bg.ToolBG);

    Ini.WriteBool('Sidebar', 'ShowTabs', _ShowTabsInSideBar);
    Ini.WriteInteger('Main', 'DirExpandMode', Integer(_FolderExpandMode));

    // finally update the ini file on disk to reflect our changes.
    if MainFrm.Settings.AllowWrite then
      Ini.UpdateFile;
      
  finally
    FreeAndNil(Ini);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TQPSettings.SaveUISettings;
Var
  Ini : TMemIniFile;
  I : Integer;
begin

  //check that we are 'allowed' to write to the disk
  If not _AllowWrite then
    exit;

  //Create the IniFile object
  Ini := TMemIniFile.Create(Paths.SettingsFile);
  try

    //write the quickplay version to the ini file.
    Ini.WriteString('Version', 'QP', QPVer );

    //heights of the text boxes in the media panel (set with the splitters)
    Ini.WriteInteger('MediaPanel', 'SysInfoHeight', _iSysInfoHeight);
    Ini.WriteInteger('MediaPanel', 'InfoTextHeight', _iMediaInfoHeight);

    With MainFrm do
    Begin

    //Write the window size.
    if WindowState <> wsMaximized then
    begin
      Ini.WriteInteger('Windows','Top', Top);
      Ini.WriteInteger('Windows','Left', Left);
      Ini.WriteInteger('Windows','Width', Width);
      Ini.WriteInteger('Windows','Height', Height);
      Ini.WriteBool('Windows', 'IsMaximised', false);
    end
    else
      Ini.WriteBool('Windows', 'IsMaximised', true);

    Ini.WriteInteger('Windows', 'WindowLayout', MainFrm.WindowLayout);
    Ini.WriteInteger('Layout-'+IntToStr(MainFrm.WindowLayout), 'DirHorz', MainFrm.SplitDirHorz);
    Ini.WriteInteger('Layout-'+IntToStr(MainFrm.WindowLayout), 'ImgHorz', MainFrm.SplitImgHorz);
    Ini.WriteInteger('Layout-'+IntToStr(MainFrm.WindowLayout), 'DirVert', MainFrm.SplitDirVert);
    Ini.WriteInteger('Layout-'+IntToStr(MainFrm.WindowLayout), 'ImgVert', MainFrm.SplitImgVert);

    //Save the column widths.
    if _bSaveCols = true then
    Begin
      Ini.EraseSection('ColSize');
      For i := 0 to VTRoms.Header.Columns.Count-1 do
        Ini.WriteInteger('ColSize', IntToStr(i), VTRoms.Header.Columns[i].Width);
    end;

    //save the currently SORTED column value and its direction
    Ini.WriteInteger('Windows', 'SortColumn', VTRoms.Header.SortColumn);
    If VTRoms.Header.SortDirection = sdAscending then
      Ini.WriteBool('Windows', 'SortAsc', true)
    else
      Ini.WriteBool('Windows', 'SortAsc', false);

    //save the column positions
    Ini.EraseSection('ColPos');
    For I := 0 to VTRoms.Header.Columns.Count-1 do
    Begin
      Ini.WriteInteger('ColPos', IntToStr(I), VTRoms.Header.Columns.Items[i].Position);
    end;

    //save the status of the image panel
    Ini.WriteBool('Windows', 'ShowImg', pgMediaPanel.Visible);

    //save whether the ROM toolbar is visible
    Ini.WriteBool('Windows', 'ShowRBar', TBRoms.Visible);

    //save whether the Dir toolbar is visible
    Ini.WriteBool('Windows', 'ShowDBar', TBDir.Visible);

    //save whether the filter txtbox is visible
    Ini.WriteBool('Windows', 'ShowFilter', PanFilter.Visible);

    Ini.UpdateFile;

    end; //end of WITH MainFrm

  finally
    FreeAndNil(ini);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TQPSettings.SaveDefaultColumns(cols : array of Boolean);
var
  Ini : TMemIniFile;
  i : Integer;
begin
  //check that we are 'allowed' to write to the disk
  If not _AllowWrite then
    exit;

  Ini := TMemIniFile.Create(Paths.SettingsFile);
  Try
    //save the default columns
    Ini.EraseSection('ColView');
    for i := 0 to Length(Cols)-1 do
      Ini.WriteBool('ColView', IntToStr(i), Cols[i]);

    Ini.UpdateFile;
    
  finally
    FreeAndNil(Ini);
  end;
end;

{-----------------------------------------------------------------------------}

Procedure TQPSettings.SaveCurrentROM(Dir : String; ROM : TObject);
var
  Ini : TMemIniFile;
begin

  //check that we are 'allowed' to write to the disk
  If not _AllowWrite then
    exit;

  Ini := TMemIniFile.Create(Paths.SettingsFile);
  Try

    If Ini.ReadBool('Main', 'ChkRememberROM', false) then
    begin

      //save the current selected directory
      Ini.WriteString('LastROM', 'Dir', Dir);

      If ROM = nil then
      begin
        Ini.WriteString('LastROM', 'ROM', '');
        Ini.WriteInteger('LastROM', 'Type', 1);
      end
      else If TQPROM(ROM).ZipName <> '' then
      begin
        Ini.WriteString('LastROM', 'ROM', TQPROM(ROM).ZipName);
        Ini.WriteInteger('LastROM', 'Type', 3);
      end
      else if TQPROM(ROM).MAMEname <> '' then
      begin
        Ini.WriteString('LastROM', 'ROM', TQPROM(ROM).MAMEname);
        Ini.WriteInteger('LastROM', 'Type', 0);
      end
      else
      begin
        Ini.WriteString('LastROM', 'ROM', TQPROM(ROM).Path);
        Ini.WriteInteger('LastROM', 'Type', 2);
      end;

      
    end //end of Save Last ROM setting.
    else
      If Ini.SectionExists('LastROM') then
        Ini.EraseSection('LastROM');

    Ini.UpdateFile;
    
  Finally
    FreeAndNil(Ini);
  end;

end;
{-----------------------------------------------------------------------------}

Procedure TQPSettings.SetupWindow();
var
  Ini : TMemIniFile;
  Top, Left, Width, Height : Integer;
begin

   Ini := TMemIniFile.Create(Paths.SettingsFile);
   try
     //Set the window size to values stored in Ini File
     if Ini.ValueExists('Windows', 'Width') then
     begin
       Top := Ini.ReadInteger('Windows','Top', 130);
       Left := Ini.ReadInteger('Windows', 'Left', 200);
       Width := Ini.ReadInteger('Windows', 'Width', 800);
       Height := Ini.ReadInteger('Windows', 'Height', 450);
     end
     else
     begin
       //new installation: default position and size; on a smaller screen
       //at most the work area and centred
       Left := DEF_WIN_LEFT;
       Top := DEF_WIN_TOP;
       Width := DEF_WIN_WIDTH;
       Height := DEF_WIN_HEIGHT;
       if Width > Screen.WorkAreaWidth then
         Width := Screen.WorkAreaWidth;
       if Height > Screen.WorkAreaHeight then
         Height := Screen.WorkAreaHeight;
       if (Left + Width > Screen.WorkAreaLeft + Screen.WorkAreaWidth) or
          (Top + Height > Screen.WorkAreaTop + Screen.WorkAreaHeight) then
       begin
         Left := Screen.WorkAreaLeft + (Screen.WorkAreaWidth - Width) div 2;
         Top := Screen.WorkAreaTop + (Screen.WorkAreaHeight - Height) div 2;
       end;
     end;
     MainFrm.SetBounds(Left, Top, Width, Height);

     If Ini.ReadBool('Windows', 'IsMaximised', false) then
       MainFrm.WindowState := wsMaximized;

   finally
     FreeAndNil(Ini);
   end;
end;

{-----------------------------------------------------------------------------}

{-----------------------------------------------------------------------------}

function FontStyleToInt(Style : TFontStyles) : Integer;
begin
  Result := 0;
  if fsBold in Style then Result := Result or 1;
  if fsItalic in Style then Result := Result or 2;
  if fsUnderline in Style then Result := Result or 4;
  if fsStrikeOut in Style then Result := Result or 8;
end;

function IntToFontStyle(Value : Integer) : TFontStyles;
begin
  Result := [];
  if (Value and 1) <> 0 then Include(Result, fsBold);
  if (Value and 2) <> 0 then Include(Result, fsItalic);
  if (Value and 4) <> 0 then Include(Result, fsUnderline);
  if (Value and 8) <> 0 then Include(Result, fsStrikeOut);
end;

{-----------------------------------------------------------------------------}

// Media panel settings that apply to every system and tab: the video (General
// Options) and the colours and text font (Appearance Options).
Procedure TQPSettings.LoadMediaPanelSettings(Ini : TMemIniFile);
begin
  _bVideoEnabled := Ini.ReadBool('MediaPanel', 'VideoEnabled', True);
  _bRandomEnabled := Ini.ReadBool('MediaPanel', 'RandomEnabled', False);
  _iRandomDelay := Ini.ReadInteger('MediaPanel', 'RandomDelay', 30);
  if _iRandomDelay < 5 then
    _iRandomDelay := 5;
  _iVideoDelay := Ini.ReadInteger('MediaPanel', 'VideoDelay', 3);
  if _iVideoDelay < 0 then
    _iVideoDelay := 0;
  _bVideoSound := Ini.ReadBool('MediaPanel', 'VideoSound', False);
  _bVideoInBackground := Ini.ReadBool('MediaPanel', 'VideoInBackground', True);

  _MediaBackColor := TColor(Ini.ReadInteger('MediaPanel', 'BackColor', Integer(clBtnFace)));
  _MediaTextBackColor := TColor(Ini.ReadInteger('MediaPanel', 'TextBackColor', Integer(clBtnFace)));
  _MediaIconBackColor := TColor(Ini.ReadInteger('MediaPanel', 'IconBackColor', Integer(clBtnFace)));
  _MediaIconColor := TColor(Ini.ReadInteger('MediaPanel', 'IconColor', $00303030));

  _MediaTextFont.Name := Ini.ReadString('MediaPanel', 'TextFontName', 'Tahoma');
  _MediaTextFont.Size := Ini.ReadInteger('MediaPanel', 'TextFontSize', 8);
  _MediaTextFont.Color := TColor(Ini.ReadInteger('MediaPanel', 'TextFontColor', Integer(clWindowText)));
  _MediaTextFont.Style := IntToFontStyle(Ini.ReadInteger('MediaPanel', 'TextFontStyle', 0));
  _bMediaClassicText := Ini.ReadBool('MediaPanel', 'ClassicTextFields', False);
  _bMediaTextBGEnabled := Ini.ReadBool('MediaPanel', 'EnableTextBGImage', False);
  _MediaTextBGImage := Ini.ReadString('MediaPanel', 'TextBGImage', '');
  _iMediaReadableText := Ini.ReadInteger('MediaPanel', 'ReadableText', 1);
  _iMediaScrollImages := Ini.ReadInteger('MediaPanel', 'ScrollImages', 1);
  _bCardPicArea := Ini.ReadBool('MediaPanel', 'CardPictureArea', True);

  _iSysInfoHeight := Ini.ReadInteger('MediaPanel', 'SysInfoHeight', 0);
  _iMediaInfoHeight := Ini.ReadInteger('MediaPanel', 'InfoTextHeight', 0);
end;

{-----------------------------------------------------------------------------}

Procedure TQPSettings.SaveMediaPanelSettings(Ini : TMemIniFile);
begin
  Ini.WriteBool('MediaPanel', 'VideoEnabled', _bVideoEnabled);
  Ini.WriteBool('MediaPanel', 'RandomEnabled', _bRandomEnabled);
  Ini.WriteInteger('MediaPanel', 'RandomDelay', _iRandomDelay);
  Ini.WriteInteger('MediaPanel', 'VideoDelay', _iVideoDelay);
  Ini.WriteBool('MediaPanel', 'VideoSound', _bVideoSound);
  Ini.WriteBool('MediaPanel', 'VideoInBackground', _bVideoInBackground);

  Ini.WriteInteger('MediaPanel', 'BackColor', Integer(_MediaBackColor));
  Ini.WriteInteger('MediaPanel', 'TextBackColor', Integer(_MediaTextBackColor));
  Ini.WriteInteger('MediaPanel', 'IconBackColor', Integer(_MediaIconBackColor));
  Ini.WriteInteger('MediaPanel', 'IconColor', Integer(_MediaIconColor));

  Ini.WriteString('MediaPanel', 'TextFontName', _MediaTextFont.Name);
  Ini.WriteInteger('MediaPanel', 'TextFontSize', _MediaTextFont.Size);
  Ini.WriteInteger('MediaPanel', 'TextFontColor', Integer(_MediaTextFont.Color));
  Ini.WriteInteger('MediaPanel', 'TextFontStyle', FontStyleToInt(_MediaTextFont.Style));
  Ini.WriteBool('MediaPanel', 'ClassicTextFields', _bMediaClassicText);
  Ini.WriteBool('MediaPanel', 'EnableTextBGImage', _bMediaTextBGEnabled);
  Ini.WriteString('MediaPanel', 'TextBGImage', _MediaTextBGImage);
  Ini.WriteInteger('MediaPanel', 'ReadableText', _iMediaReadableText);
  Ini.WriteInteger('MediaPanel', 'ScrollImages', _iMediaScrollImages);
  Ini.WriteBool('MediaPanel', 'CardPictureArea', _bCardPicArea);

  Ini.WriteInteger('MediaPanel', 'SysInfoHeight', _iSysInfoHeight);
  Ini.WriteInteger('MediaPanel', 'InfoTextHeight', _iMediaInfoHeight);
end;

{-----------------------------------------------------------------------------}

// height for a text box at the bottom of a media tab: the saved height (if
// there is one), but always leaving some room for the image above it.
function MediaInfoBoxHeight(Saved, Available, Default : Integer) : Integer;
begin
  if Saved > 0 then
    Result := Saved
  else
    Result := Default;
  if (Available > 200) and (Result > Available - 80) then
    Result := Available - 80;
  if Result < 40 then
    Result := 40;
end;

{-----------------------------------------------------------------------------}

// look of a text field in the media panel (info text, History, MAME Info...):
// the colours and font from Appearance Options -> Media Panel, the text always
// readable on the background; or white with the standard black font, as in
// QuickPlay 4.7.
Procedure TQPSettings.StyleMediaText(Memo : TMemo);
begin
  if _bMediaClassicText then
  begin
    Memo.Font.Name := 'Tahoma';
    Memo.Font.Size := 8;
    Memo.Font.Style := [];
    Memo.Font.Color := clWindowText;
    Memo.Color := clWindow;
  end
  else
  begin
    Memo.Font.Assign(_MediaTextFont);
    Memo.Color := _MediaTextBackColor;
    Memo.Font.Color := ReadableTextColor(_MediaTextFont.Color, _MediaTextBackColor,
                                         _iMediaReadableText);
  end;
  StyleSplitters(Memo);
  //image behind the text: the field is drawn again when it scrolls
  if MediaTextBackImage() <> '' then
    AddMediaTextHook(Memo);
end;

{-----------------------------------------------------------------------------}

// the image behind the text fields (Appearance Options -> Media Panel): only
// when it is switched on and the fields are not the original white ones; a
// path without a drive is taken from the QuickPlay folder.
Function TQPSettings.MediaTextBackImage() : String;
begin
  Result := '';
  if not _bMediaTextBGEnabled or _bMediaClassicText then
    Exit;
  Result := Trim(_MediaTextBGImage);
  if (Result <> '') and (ExtractFileDrive(Result) = '') then
    Result := Paths.AppDir + Result;
end;

{-----------------------------------------------------------------------------}

function ColorBrightness(aColor : TColor) : Integer;
begin
  Result := ColourBrightness(aColor);
end;

{-----------------------------------------------------------------------------}

function ReadableTextColor(Fore, Back : TColor; Mode : Integer = 1) : TColor;
begin
  Result := ReadableTextColour(Fore, Back, Mode);
end;

{-----------------------------------------------------------------------------}

// A read-only memo asks its parent for its colours with WM_CTLCOLORSTATIC.
// The text fields of the media panel sit on forms placed in tab sheets, and
// there the colours set with Memo.Color / Memo.Font.Color did not arrive (white
// field, black text).  So the forms answer the message themselves.
function PaintMediaText(Memo : TMemo; var Msg : TWMCtlColor) : Boolean;
var
  Brush : HBRUSH;
begin
  Result := (Memo <> nil) and Memo.HandleAllocated and (Msg.ChildWnd = Memo.Handle);
  if Result then
  begin
    SetTextColor(Msg.ChildDC, ColorToRGB(Memo.Font.Color));
    SetBkColor(Msg.ChildDC, ColorToRGB(Memo.Color));
    Msg.Result := LRESULT(Memo.Brush.Handle);
    //image behind the text (uMediaTextBack): its tiles as the brush, the text
    //drawn transparent over them
    if (MainFrm <> nil) and (MainFrm.Settings <> nil) then
    begin
      Brush := MediaTextBackBrush(MainFrm.Settings.MediaTextBackImage(), Memo.Color);
      if Brush <> 0 then
      begin
        SetBkMode(Msg.ChildDC, TRANSPARENT);
        Msg.Result := LRESULT(Brush);
      end;
    end;
  end;
end;

{-----------------------------------------------------------------------------}

type
  TRGBRow = array[0..32767] of TRGBTriple;
  PRGBRow = ^TRGBRow;

function MakeSearchBackground(Pic : TPicture; const LoupeFile, TileFile : String;
  BackColor, TextColor : TColor) : Boolean;
const
  MaxAlpha = 77;   //the darkest part of the magnifier: 30 % text colour
var
  Big, Loupe : Graphics.TBitmap;
  Src, Tile : TPicture;
  x, y, lx, ly, MinLum, Lum, A : Integer;
  Row, LRow : PRGBRow;
  Fore : Longint;
  fr, fg, fb : Integer;
  Width, Height, LoupeX, LoupeY : Integer;
begin
  Result := False;
  if not FileExists(LoupeFile) then
    Exit;
  Big := Graphics.TBitmap.Create;
  Loupe := Graphics.TBitmap.Create;
  Src := TPicture.Create;
  Tile := TPicture.Create;
  try
    try
      //the magnifier as a 24 bit bitmap on white
      Src.LoadFromFile(LoupeFile);
      Loupe.PixelFormat := pf24bit;
      Loupe.Width := Src.Width;
      Loupe.Height := Src.Height;
      Loupe.Canvas.Brush.Color := clWhite;
      Loupe.Canvas.FillRect(Rect(0, 0, Loupe.Width, Loupe.Height));
      Loupe.Canvas.Draw(0, 0, Src.Graphic);

      //size of one piece: the magnifier, or the tiles that hold it
      Width := Loupe.Width;
      Height := Loupe.Height;
      if (TileFile <> '') and FileExists(TileFile) then
      begin
        Tile.LoadFromFile(TileFile);
        if (Tile.Width > 0) and (Tile.Height > 0) then
        begin
          Width := ((Loupe.Width + Tile.Width - 1) div Tile.Width) * Tile.Width;
          Height := ((Loupe.Height + Tile.Height - 1) div Tile.Height) * Tile.Height;
        end;
      end;
      LoupeX := (Width - Loupe.Width) div 2;
      LoupeY := (Height - Loupe.Height) div 2;

      //the list's background: colour, image repeated over it
      Big.PixelFormat := pf24bit;
      Big.Width := Width;
      Big.Height := Height;
      Big.Canvas.Brush.Color := BackColor;
      Big.Canvas.FillRect(Rect(0, 0, Width, Height));
      if (Tile.Width > 0) and (Tile.Height > 0) then
      begin
        y := 0;
        while y < Height do
        begin
          x := 0;
          while x < Width do
          begin
            Big.Canvas.Draw(x, y, Tile.Graphic);
            Inc(x, Tile.Width);
          end;
          Inc(y, Tile.Height);
        end;
      end;

      //darkest point of the magnifier = strongest watermark
      MinLum := 255;
      for y := 0 to Loupe.Height - 1 do
      begin
        LRow := Loupe.ScanLine[y];
        for x := 0 to Loupe.Width - 1 do
        begin
          Lum := (LRow[x].rgbtRed * 299 + LRow[x].rgbtGreen * 587 + LRow[x].rgbtBlue * 114) div 1000;
          if Lum < MinLum then
            MinLum := Lum;
        end;
      end;
      if MinLum >= 250 then
        Exit;

      //blend: the darker the magnifier's pixel, the more text colour
      Fore := ColorToRGB(TextColor);
      fr := Fore and $FF;
      fg := (Fore shr 8) and $FF;
      fb := (Fore shr 16) and $FF;
      for y := 0 to Loupe.Height - 1 do
      begin
        ly := LoupeY + y;
        if (ly < 0) or (ly >= Height) then
          Continue;
        LRow := Loupe.ScanLine[y];
        Row := Big.ScanLine[ly];
        for x := 0 to Loupe.Width - 1 do
        begin
          lx := LoupeX + x;
          if (lx < 0) or (lx >= Width) then
            Continue;
          Lum := (LRow[x].rgbtRed * 299 + LRow[x].rgbtGreen * 587 + LRow[x].rgbtBlue * 114) div 1000;
          A := (255 - Lum) * MaxAlpha div (255 - MinLum);
          if A <= 0 then
            Continue;
          Row[lx].rgbtRed := (Row[lx].rgbtRed * (255 - A) + fr * A) div 255;
          Row[lx].rgbtGreen := (Row[lx].rgbtGreen * (255 - A) + fg * A) div 255;
          Row[lx].rgbtBlue := (Row[lx].rgbtBlue * (255 - A) + fb * A) div 255;
        end;
      end;

      Pic.Assign(Big);
      Result := True;
    except
      Result := False;
    end;
  finally
    FreeAndNil(Tile);
    FreeAndNil(Src);
    FreeAndNil(Loupe);
    FreeAndNil(Big);
  end;
end;

{-----------------------------------------------------------------------------}

end.
