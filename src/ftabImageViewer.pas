unit ftabImageViewer;

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms,
  Dialogs, ExtCtrls, uMediaMiscTypes, GraphicEx, StdCtrls, fJWinFontForm, uVideoPlayer, axctrls {,JvGif};  //enabling .gif in GrapghicEX's GraphicConfiguration.inc instead of using VTV's Gif support makes gifs work again....

type
  //where the change from screenshot to video is
  TJVideoPhase = (vphNone,      //no video, or waiting for the delay
                  vphStarting,  //the video is being opened (screenshot still shown)
                  vphWaitFrames,//it plays unseen, wait until it has pictures
                  vphPlaying);

  //small icon in the top right corner of the image: the game has a manual
  //(Kind 0) or a video (Kind 1), or its ROM folder is linked into ES-DE
  //(Kind 2).  A window of its own, so it's also above the video.
  TJMediaIcon = class(TCustomControl)
  protected
    procedure Paint; override;
  public
    Kind : Integer;
    BackColor : TColor;    //Appearance Options -> Media Panel -> Corner Icons
    SymbolColor : TColor;
    constructor Create(AOwner : TComponent); override;
    property OnClick;
  end;

  TtabImageViewer = class(TJWinFontForm)
    imgViewer: TImage;
    PanImgControls: TPanel;
    ImgBack: TImage;
    ImgNext: TImage;
    TimerImgs: TTimer;
    lblImageCount: TLabel;
    PanImageArea: TPanel;
    SplitInfo: TSplitter;
    memoInfo: TMemo;
    procedure ImgBackClick(Sender: TObject);
    procedure ImgNextClick(Sender: TObject);
    procedure TimerImgsTimer(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormCreate(Sender: TObject);
  private
    { Private declarations }
    _CurrentIndex : Integer;
    //video shown instead of the screenshot after a delay
    _Video : TJVideoPanel;
    _VideoTimer : TTimer;
    _VideoFile : String;
    _VideoSound : Boolean;
    _SlideShowWasOn : Boolean;
    _CountCaption : String;
    _WaitStart : Cardinal;
    _Phase : TJVideoPhase;
    //what to look for (only after a delay, so scrolling isn't slowed down)
    _VideoDirs : TStringList;
    _ManualDirs : TStringList;
    _SearchFilter : String;
    _MediaSearched : Boolean;
    _ManualFile : String;
    //corner icons for manual and video
    _IconManual, _IconVideo, _IconES : TJMediaIcon;
    _ESRomDir : String;     //ROM folder of the game, for the ES icon
    _ESLinked : Boolean;
    _IconTimer : TTimer;
    _ShowIconManual, _ShowIconVideo : Boolean;
    procedure ChangePicture(Index : Integer);
    procedure SearchMedia();
    function FindIn(Dirs : TStrings; VideosOnly : Boolean) : String;
    procedure IconTimerTimer(Sender : TObject);
    procedure ShowIcons();
    procedure HideIcons();
    procedure IconsToFront();
    procedure IconManualClick(Sender : TObject);
    procedure IconVideoClick(Sender : TObject);
    procedure IconESClick(Sender : TObject);
    procedure VideoTimerTimer(Sender : TObject);
    procedure VideoFailed(Sender : TObject);
    procedure VideoStarted(Sender : TObject);
    procedure VideoHidden(Sender : TObject);
    procedure SplitInfoMoved(Sender : TObject);
    procedure WMCtlColorStatic(var Msg : TWMCtlColor); message WM_CTLCOLORSTATIC;
    procedure WMCtlColorEdit(var Msg : TWMCtlColor); message WM_CTLCOLOREDIT;
  public
    { Public declarations }
    ImageList : TStringList;
    procedure LoadImages(inFiles : TStrings; Opt : TJTabImagesOpt);
    //where to look for a video of the game, and the file mask for the game
    procedure SetVideoSearch(VideoDirs : TStrings; const Filter : String);
    //where to look for a manual, which icons to show and after how many ms
    procedure SetIcons(ManualDirs : TStrings; ShowManual, ShowVideo : Boolean; DelayMs : Integer);
    //ROM folder of the game: the ES icon shows if it is linked into ES-DE (call before SetIcons)
    procedure SetESCheck(const RomDir : String);
    procedure StopVideo();
    procedure ShowInfoText(inText : TStrings; useFont : TFont);
    procedure HideInfoText();
  end;

implementation

uses Math, ShellAPI, fMain, ujImages, uQPCompObj, ujFile, uSettings, uPngAlpha, pngimage, uStyle;

{$R *.dfm}

{-----------------------------------------------------------------------------}

procedure TtabImageViewer.ChangePicture(Index : Integer);
var
  Ext:string;
  ImgStream : TMemoryStream;
  graphic : TOleGraphic;//for gifs
  //Extended Graphicformats
  AExGraphicClass: TGraphicExGraphicClass;
  AExGraphic: TGraphicExGraphic;
  //Standard Graphicformats
  AGraphicClass : TGraphicClass;
  AGraphic : TGraphic;
  Png : TPngImage;
begin
  if ImageList.Names[Index] <> '' then
  begin
    //the image is inside a zip file, in the format ZIPFILE=IMAGENAME
    ImgStream := TMemoryStream.Create;
    try
      uQPCompObj.Compression.UnCompressFileToStream(ImageList.Names[Index], ImageList.ValueFromIndex[Index], ImgStream);
      ImgStream.Position := 0;
      if (ImgStream.Size > 0) and uPngAlpha.IsPngStream(ImgStream) then
      begin
        //PNG: Delphi's loader keeps the transparency (GraphicEx makes it black)
        Png := TPngImage.Create;
        try
          Png.LoadFromStream(ImgStream);
          ImgViewer.Picture.Graphic := Png;
        finally
          FreeAndNil(Png);
        end;
      end
      else if ImgStream.Size > 0 then
      begin
        AExGraphicClass := GraphicEx.FileFormatList.GraphicFromContent(ImgStream);
        if AExGraphicClass <> Nil then
        begin
          AExGraphic := AExGraphicClass.Create;
          try
            //Load Extended Graphicformats
            AExGraphic.LoadFromStream(ImgStream);
            ImgViewer.Picture.Graphic := AExGraphic;
          finally
            FreeAndNil(AExGraphic);
          end;
        end
        else
        begin
          //Check for Standard Graphicformats
          AGraphicClass := GraphicEx.FileFormatList.GraphicFromExtension(ujFile.GetVirtualFileExtension(ImageList.ValueFromIndex[Index]));
          if AGraphicClass <> Nil then
          begin
            AGraphic := AGraphicClass.Create;
            try
              //Load Standard Graphicformats
              AGraphic.LoadFromStream(ImgStream);
              ImgViewer.Picture.Graphic := AGraphic;
            finally
              FreeAndNil(AGraphic);
            end;
          end;
        end;
      end;
    finally
      FreeAndNil(ImgStream);
    end;
  end
  else
  //its a straight image, just load it from disk.
  begin;
        imgViewer.Picture.LoadFromFile(ImageList[Index]);
  end;
  lblImageCount.Caption := Format('%d of %d', [Index+1, ImageList.Count]);
end;

{-----------------------------------------------------------------------------}

procedure TtabImageViewer.LoadImages(inFiles : TStrings; Opt : TJTabImagesOpt);
begin
  //a new game: stop the video of the last one and hide the icons;
  //SetVideoSearch / SetIcons start looking for the new one's.
  StopVideo;
  _VideoFile := '';
  _ManualFile := '';
  _MediaSearched := True; //nothing to look for until SetVideoSearch
  _IconTimer.Enabled := False;
  HideIcons;

  //background around the image and the video (Appearance Options -> Media Panel)
  PanImageArea.ParentBackground := False;
  PanImageArea.Color := MainFrm.Settings.MediaBackColor;
  //the next image at once, without the background in between
  PanImageArea.DoubleBuffered := True;
  _Video.Color := MainFrm.Settings.MediaBackColor;

  ImageList.Clear;
  ImageList.Assign(inFiles);

  if ImageList.Count = 0 then
  begin
    //no images found, load the 'no images thing'
    imgViewer.Picture.LoadFromFile(uPngAlpha.NoImageFile(MainFrm.Settings.Paths.AppDir));
    PanImgControls.Hide;
    TimerImgs.Enabled := False;
  end
  else
  begin
    //load the first image found.
    _CurrentIndex := 0;
    ChangePicture(_CurrentIndex);
    //the bar with the arrows and '1 of 3' only makes sense with more than one image.
    if Opt.ShowControlBar and (ImageList.Count > 1) then
      PanImgControls.Show
    else
      PanImgControls.Hide;

    if Opt.SlideShowEnabled then
    begin
      TimerImgs.Interval := Opt.SlideShowTimeout * 1000;
      TimerImgs.Enabled := True;
    end
    else
      TimerImgs.Enabled := False;
  end;

end;

{-----------------------------------------------------------------------------}

// shows text (eg game info from a dat file) in a memo below the images, like the
// system/folder view does.  The splitter lets the user resize it.
procedure TtabImageViewer.ShowInfoText(inText : TStrings; useFont : TFont);
begin
  //global font and background of the text fields (Appearance Options -> Media Panel)
  MainFrm.Settings.StyleMediaText(memoInfo);
  SetMemoVScroll(memoInfo);  //vertical scroll bar (of the style, if there is one)
  memoInfo.WordWrap := True;

  if Trim(inText.Text) <> '' then
    memoInfo.Lines.Assign(inText)
  else
  begin
    memoInfo.Lines.Clear;
    memoInfo.Lines.Add('No Information Found');
  end;

  //one height for the info text in all media tabs, saved when the splitter is moved.
  if not memoInfo.Visible then
  begin
    memoInfo.Height := MediaInfoBoxHeight(MainFrm.Settings.MediaInfoHeight, ClientHeight, ClientHeight * 2 div 5);
    memoInfo.Visible := True;
    //make sure the splitter sits directly above the memo.
    SplitInfo.Top := memoInfo.Top - SplitInfo.Height;
    SplitInfo.Visible := True;
  end
  else if (MainFrm.Settings.MediaInfoHeight > 0) and (memoInfo.Height <> MainFrm.Settings.MediaInfoHeight) then
  begin
    //another tab may have changed the height meanwhile.
    memoInfo.Height := MediaInfoBoxHeight(MainFrm.Settings.MediaInfoHeight, ClientHeight, memoInfo.Height);
    SplitInfo.Top := memoInfo.Top - SplitInfo.Height;
  end;

  //always start at the top of the text.
  memoInfo.SelStart := 0;
  memoInfo.Perform(EM_SCROLLCARET, 0, 0);
end;

{-----------------------------------------------------------------------------}

procedure TtabImageViewer.HideInfoText();
begin
  SplitInfo.Visible := False;
  memoInfo.Visible := False;
  memoInfo.Lines.Clear;
end;

{-----------------------------------------------------------------------------}

procedure TtabImageViewer.FormCreate(Sender: TObject);
begin
  ImageList := TStringList.Create;

  _Video := TJVideoPanel.Create(Self);
  _Video.Visible := False;
  _Video.Align := alClient;
  _Video.Parent := PanImageArea;
  _Video.OnFailed := VideoFailed;
  _Video.OnStarted := VideoStarted;
  _Video.OnHidden := VideoHidden;
  _Phase := vphNone;
  _Video.OnClick := ImgNextClick; //a click on the video goes back to the screenshots

  //remember the height of the info text for all media tabs.
  SplitInfo.OnMoved := SplitInfoMoved;

  _VideoTimer := TTimer.Create(Self);
  _VideoTimer.Enabled := False;
  _VideoTimer.OnTimer := VideoTimerTimer;

  _VideoDirs := TStringList.Create;
  _ManualDirs := TStringList.Create;
  _MediaSearched := True;

  _IconTimer := TTimer.Create(Self);
  _IconTimer.Enabled := False;
  _IconTimer.OnTimer := IconTimerTimer;

  _IconManual := TJMediaIcon.Create(Self);
  _IconManual.Kind := 0;
  _IconManual.Visible := False;
  _IconManual.Parent := PanImageArea;
  _IconManual.Anchors := [akTop, akRight];
  _IconManual.Hint := 'Open the manual';
  _IconManual.OnClick := IconManualClick;

  _IconVideo := TJMediaIcon.Create(Self);
  _IconVideo.Kind := 1;
  _IconVideo.Visible := False;
  _IconVideo.Parent := PanImageArea;
  _IconVideo.Anchors := [akTop, akRight];
  _IconVideo.Hint := 'Play the video';
  _IconVideo.OnClick := IconVideoClick;

  _IconES := TJMediaIcon.Create(Self);
  _IconES.Kind := 2;
  _IconES.Visible := False;
  _IconES.Parent := PanImageArea;
  _IconES.Anchors := [akTop, akRight];
  _IconES.Hint := 'Linked to ES-DE - start ES-DE in this system';
  _IconES.OnClick := IconESClick;

  ImgBack.Picture.LoadFromFile(AppImageFile(MainFrm.Settings.Paths.AppDir, 'back'));
  ImgNext.Picture.LoadFromFile(AppImageFile(MainFrm.Settings.Paths.AppDir, 'next'));
end;

{-----------------------------------------------------------------------------}

procedure TtabImageViewer.FormDestroy(Sender: TObject);
begin
  if _VideoTimer <> nil then
    _VideoTimer.Enabled := False;
  if _Video <> nil then
    _Video.StopVideo;
  if _IconTimer <> nil then
    _IconTimer.Enabled := False;
  FreeAndNil(_VideoDirs);
  FreeAndNil(_ManualDirs);
  FreeAndNil(ImageList);
end;

{-----------------------------------------------------------------------------}

procedure TtabImageViewer.TimerImgsTimer(Sender: TObject);
begin
  if ImageList.Count > 1 then
  begin
    //check whether moving to the next image will need to loop around in the list.
    if _CurrentIndex + 1 > ImageList.Count-1 then
      _CurrentIndex := 0
    else
      _CurrentIndex := _CurrentIndex +1;

    ChangePicture(_CurrentIndex);
  end
  else
    TimerImgs.Enabled := False;
end;

{-----------------------------------------------------------------------------}

procedure TtabImageViewer.ImgNextClick(Sender: TObject);
begin
  //the user wants to see the screenshots: no video (any more) for this game.
  _VideoTimer.Enabled := False;
  if _Phase <> vphNone then
  begin
    StopVideo;
    Exit;
  end;

  if ImageList.Count > 1 then
  begin
    TimerImgs.Enabled := False;
    //check whether moving to the next image will need to loop around in the list.
    if _CurrentIndex + 1 > ImageList.Count-1 then
      _CurrentIndex := 0
    else
      _CurrentIndex := _CurrentIndex +1;

    ChangePicture(_CurrentIndex);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TtabImageViewer.ImgBackClick(Sender: TObject);
begin
  //the user wants to see the screenshots: no video (any more) for this game.
  _VideoTimer.Enabled := False;
  if _Phase <> vphNone then
  begin
    StopVideo;
    Exit;
  end;

    if ImageList.Count > 1 then
  begin
    TimerImgs.Enabled := False;
    //check whether moving to the next image will need to loop around in the list.
    if _CurrentIndex - 1 < 0 then
      _CurrentIndex := ImageList.Count-1
    else
      _CurrentIndex := _CurrentIndex -1;

    ChangePicture(_CurrentIndex);
  end;
end;

{-----------------------------------------------------------------------------}

// shows FileName (a video of the game) in place of the screenshot once the
// screenshot has been shown for a while.  FileName = '' means no video.
// The delay and the sound are global settings (General Options).
// a new game: where its video may be and the file mask (eg 'sf2.*').  The
// folders are only searched when the video delay is over (or for the icons).
procedure TtabImageViewer.SetVideoSearch(VideoDirs : TStrings; const Filter : String);
var
  DelaySeconds : Integer;
begin
  StopVideo;
  _VideoDirs.Assign(VideoDirs);
  _SearchFilter := Filter;
  _MediaSearched := False;
  _VideoFile := '';
  _ManualFile := '';
  _VideoSound := MainFrm.Settings.VideoSound;

  //play it automatically? (videos switched off in General Options or with F3)
  if (_VideoDirs.Count = 0) or not MainFrm.VideosActive or not VideoPlaybackAvailable then
    Exit;

  DelaySeconds := MainFrm.Settings.VideoDelay;
  if DelaySeconds < 0 then
    DelaySeconds := 0;
  _VideoTimer.Interval := DelaySeconds * 1000 + 50;
  _VideoTimer.Enabled := True;
end;

{-----------------------------------------------------------------------------}

// where to look for a manual of the game, and which corner icons to show after
// DelayMs (the files are only looked for then, so scrolling stays fast).
procedure TtabImageViewer.SetIcons(ManualDirs : TStrings; ShowManual, ShowVideo : Boolean; DelayMs : Integer);
begin
  _ManualDirs.Assign(ManualDirs);
  _ShowIconManual := ShowManual and (_ManualDirs.Count > 0);
  _ShowIconVideo := ShowVideo and (_VideoDirs.Count > 0) and VideoPlaybackAvailable;
  _IconTimer.Enabled := False;
  HideIcons;
  if not (_ShowIconManual or _ShowIconVideo or (_ESRomDir <> '')) then
    Exit;
  if DelayMs < 10 then
    DelayMs := 10;
  _IconTimer.Interval := DelayMs;
  _IconTimer.Enabled := True;
end;

{-----------------------------------------------------------------------------}

// the file in Dirs that matches the game.  VideosOnly: the first video file.
// Otherwise (manuals) the best one of all: a PDF first, then other files
// (eg .cbz, pictures), .txt and .ini only if there's nothing else.
function TtabImageViewer.FindIn(Dirs : TStrings; VideosOnly : Boolean) : String;
var
  i, Rank, BestRank : Integer;
  Dir, Ext : String;
  SR : TSearchRec;
begin
  Result := '';
  BestRank := MaxInt;
  if _SearchFilter = '' then
    Exit;
  for i := 0 to Dirs.Count-1 do
  begin
    Dir := Trim(Dirs[i]);
    if Dir = '' then
      Continue;
    Dir := IncludeTrailingPathDelimiter(Dir);
    if not DirectoryExists(Dir) then
      Continue;
    if SysUtils.FindFirst(Dir + _SearchFilter, faAnyFile, SR) = 0 then
    try
      repeat
        if (SR.Attr and faDirectory) <> 0 then
          Continue;
        if VideosOnly then
        begin
          if uVideoPlayer.IsVideoFile(SR.Name) then
          begin
            Result := Dir + SR.Name;
            Exit;
          end;
        end
        else
        begin
          Ext := LowerCase(ExtractFileExt(SR.Name));
          if Ext = '.pdf' then
            Rank := 0
          else if (Ext = '.txt') or (Ext = '.ini') then
            Rank := 2
          else
            Rank := 1;
          if Rank < BestRank then
          begin
            BestRank := Rank;
            Result := Dir + SR.Name;
            if Rank = 0 then
              Exit; //a PDF: can't get better
          end;
        end;
      until SysUtils.FindNext(SR) <> 0;
    finally
      SysUtils.FindClose(SR);
    end;
  end;
end;

{-----------------------------------------------------------------------------}

// looks for the video and the manual of the game (once per game)
procedure TtabImageViewer.SearchMedia();
begin
  if _MediaSearched then
    Exit;
  _MediaSearched := True;
  _VideoFile := FindIn(_VideoDirs, True);
  _ManualFile := FindIn(_ManualDirs, False);
end;

{-----------------------------------------------------------------------------}

procedure TtabImageViewer.SetESCheck(const RomDir : String);
begin
  _ESRomDir := RomDir;
  _ESLinked := False;
end;

{-----------------------------------------------------------------------------}

procedure TtabImageViewer.IconTimerTimer(Sender : TObject);
begin
  //wait until this tab is actually on screen.
  if not PanImageArea.Showing then
    Exit;
  _IconTimer.Enabled := False;
  SearchMedia;
  //ES icon: checked once per ROM folder (MainFrm keeps the result)
  _ESLinked := (_ESRomDir <> '') and MainFrm.IsLinkedToES(_ESRomDir);
  ShowIcons;
end;

{-----------------------------------------------------------------------------}

// the icons in the top right corner: video rightmost, manual left of it
procedure TtabImageViewer.ShowIcons();
var
  X, Sz, Gap : Integer;

  procedure Place(Icon : TJMediaIcon; Show : Boolean);
  begin
    if not Show then
    begin
      Icon.Visible := False;
      Exit;
    end;
    Icon.SetBounds(X - Sz, Gap, Sz, Sz);
    Icon.Visible := True;
    Icon.BringToFront;
    X := X - Sz - Gap;
  end;

begin
  //colours from Appearance Options -> Media Panel
  _IconManual.BackColor := MainFrm.Settings.MediaIconBackColor;
  _IconManual.SymbolColor := MainFrm.Settings.MediaIconColor;
  _IconVideo.BackColor := MainFrm.Settings.MediaIconBackColor;
  _IconVideo.SymbolColor := MainFrm.Settings.MediaIconColor;
  _IconES.BackColor := MainFrm.Settings.MediaIconBackColor;
  _IconES.SymbolColor := MainFrm.Settings.MediaIconColor;
  _IconManual.Invalidate;
  _IconVideo.Invalidate;
  _IconES.Invalidate;

  Sz := MulDiv(32, Screen.PixelsPerInch, 96);
  Gap := MulDiv(6, Screen.PixelsPerInch, 96);
  X := PanImageArea.ClientWidth - Gap;
  Place(_IconVideo, _ShowIconVideo and (_VideoFile <> ''));
  Place(_IconManual, _ShowIconManual and (_ManualFile <> ''));
  Place(_IconES, _ESLinked);
  if _IconManual.Visible then
    _IconManual.Hint := 'Open the manual' + #13#10 + _ManualFile;
  if _IconVideo.Visible then
    _IconVideo.Hint := 'Play the video' + #13#10 + _VideoFile;
end;

{-----------------------------------------------------------------------------}

procedure TtabImageViewer.HideIcons();
begin
  if _IconManual <> nil then
    _IconManual.Visible := False;
  if _IconVideo <> nil then
    _IconVideo.Visible := False;
  if _IconES <> nil then
    _IconES.Visible := False;
end;

{-----------------------------------------------------------------------------}

// keep the icons above the video (it gets a new window for every video)
procedure TtabImageViewer.IconsToFront();
begin
  if _IconManual.Visible then
    _IconManual.BringToFront;
  if _IconVideo.Visible then
    _IconVideo.BringToFront;
  if _IconES.Visible then
    _IconES.BringToFront;
end;

{-----------------------------------------------------------------------------}

// start ES-DE in the system of the game (the tool with HotkeyCloses=ES-DE)
procedure TtabImageViewer.IconESClick(Sender : TObject);
begin
  MainFrm.RunToolForProcess('ES-DE');
end;

{-----------------------------------------------------------------------------}

procedure TtabImageViewer.IconManualClick(Sender : TObject);
begin
  if (_ManualFile <> '') and FileExists(_ManualFile) then
    ShellExecute(Handle, 'open', PChar(_ManualFile), nil,
                 PChar(ExtractFilePath(_ManualFile)), SW_SHOWNORMAL);
end;

{-----------------------------------------------------------------------------}

// play the video now (also when videos are switched off with F3)
procedure TtabImageViewer.IconVideoClick(Sender : TObject);
begin
  if _Phase <> vphNone then
    Exit;
  SearchMedia;
  if _VideoFile = '' then
    Exit;
  _VideoTimer.Enabled := False;
  _VideoTimer.Interval := 10;
  _VideoTimer.Enabled := True;
end;

{-----------------------------------------------------------------------------}

// the delay is over: the video is opened and starts playing unseen, while the
// screenshot stays.  Only when the video has pictures is it shown in place of
// the screenshot (see VideoStarted), so there's no black while it loads.
// The timer is the time limit for opening, then it checks for pictures.
procedure TtabImageViewer.VideoTimerTimer(Sender : TObject);
var
  Waited : Int64;
begin
  if _Phase = vphWaitFrames then
  begin
    if not PanImageArea.Showing then
    begin
      StopVideo;
      Exit;
    end;
    //the video has really run a little (or it's taking long): show it
    Waited := Int64(GetTickCount) - Int64(_WaitStart);
    if (_Video.PlayedMs >= 100) or (Waited < 0) or (Waited >= 1000) then
    begin
      _VideoTimer.Enabled := False;
      _Phase := vphPlaying;
      _Video.PlayWhileHidden := False;
      _CountCaption := lblImageCount.Caption;
      lblImageCount.Caption := 'Video';
      _Video.Visible := True;
      imgViewer.Visible := False;
      IconsToFront;
    end;
    Exit;
  end;

  if _Phase = vphStarting then
  begin
    //the video didn't start in time.
    VideoFailed(nil);
    Exit;
  end;

  //wait until this tab is actually on screen.
  if not PanImageArea.Showing then
    Exit;

  _VideoTimer.Enabled := False;
  SearchMedia; //only now, so scrolling isn't slowed down
  if (_VideoFile = '') or (_Phase <> vphNone) then
    Exit;

  //the slideshow pauses during the video.
  _SlideShowWasOn := TimerImgs.Enabled;
  TimerImgs.Enabled := False;

  _Phase := vphStarting;
  //a new window for every video: the old one would still hold the last
  //picture of the previous video.  It stays hidden until there are pictures.
  _Video.ResetWindow;
  _Video.PlayWhileHidden := True;
  if not _Video.PlayVideo(_VideoFile, _VideoSound) then
  begin
    VideoFailed(nil);
    Exit;
  end;

  //time limit for opening the file.
  _VideoTimer.Interval := 5000;
  _VideoTimer.Enabled := True;
end;

{-----------------------------------------------------------------------------}

// the video plays (unseen): check every few ms whether it has pictures yet.
procedure TtabImageViewer.VideoStarted(Sender : TObject);
begin
  if _Phase <> vphStarting then
    Exit;
  _Phase := vphWaitFrames;
  _WaitStart := GetTickCount;
  _VideoTimer.Enabled := False;
  _VideoTimer.Interval := 30;
  _VideoTimer.Enabled := True;
end;

{-----------------------------------------------------------------------------}

// another tab was selected: stop the video (selecting this tab again shows
// the screenshot and starts the video after the delay again).
procedure TtabImageViewer.VideoHidden(Sender : TObject);
begin
  StopVideo;
end;

{-----------------------------------------------------------------------------}

// the video can't be played (eg unsupported format): the screenshot stays.
procedure TtabImageViewer.VideoFailed(Sender : TObject);
begin
  _VideoFile := '';
  StopVideo;
end;

{-----------------------------------------------------------------------------}

procedure TtabImageViewer.StopVideo();
begin
  _VideoTimer.Enabled := False;
  _Video.PlayWhileHidden := False;
  if _Phase <> vphNone then
  begin
    if _Video.Visible then
    begin
      _Video.Visible := False;
      imgViewer.Visible := True;
      lblImageCount.Caption := _CountCaption;
    end;
    TimerImgs.Enabled := _SlideShowWasOn;
    _Phase := vphNone;
  end;
  _Video.StopVideo;
end;

{-----------------------------------------------------------------------------}

procedure TtabImageViewer.SplitInfoMoved(Sender : TObject);
begin
  MainFrm.Settings.MediaInfoHeight := memoInfo.Height;
end;

{-----------------------------------------------------------------------------}
{ TJMediaIcon }
{-----------------------------------------------------------------------------}

constructor TJMediaIcon.Create(AOwner : TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  Cursor := crHandPoint;
  ShowHint := True;
  Width := 32;
  Height := 32;
  BackColor := clSilver;
  SymbolColor := $00303030;
end;

{-----------------------------------------------------------------------------}

// a square in BackColor with a symbol in SymbolColor: a book (manual), a play
// triangle (video) or four arrows to the corners (full screen: another frontend)
procedure TJMediaIcon.Paint;
var
  W, H, i, M, Head, Tail : Integer;

  function PX(F : Double) : Integer;
  begin
    Result := Round(W * F);
  end;

  function PY(F : Double) : Integer;
  begin
    Result := Round(H * F);
  end;

  //an arrow to the corner X, Y.  DX, DY: the direction back to the centre
  procedure Arrow(X, Y, DX, DY : Integer);
  begin
    Canvas.MoveTo(X + DX * Tail, Y + DY * Tail);
    Canvas.LineTo(X, Y);
    Canvas.MoveTo(X + DX * Head, Y);
    Canvas.LineTo(X, Y);
    Canvas.LineTo(X, Y + DY * Head);
  end;

begin
  W := ClientWidth;
  H := ClientHeight;

  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := BackColor;
  Canvas.Pen.Color := SymbolColor;
  Canvas.Pen.Width := 1;
  Canvas.Rectangle(0, 0, W, H);

  Canvas.Pen.Color := SymbolColor;
  if Kind = 2 then
  begin
    //full screen
    Canvas.Pen.Width := Max(2, W div 14);
    M := PX(0.24);
    Head := PX(0.16);
    Tail := PX(0.19);
    Arrow(M, M, 1, 1);
    Arrow(W - M, M, -1, 1);
    Arrow(M, H - M, 1, -1);
    Arrow(W - M, H - M, -1, -1);
  end
  else if Kind = 1 then
  begin
    //play triangle
    Canvas.Brush.Color := SymbolColor;
    Canvas.Polygon([Point(PX(0.38), PY(0.26)), Point(PX(0.38), PY(0.74)), Point(PX(0.76), PY(0.50))]);
  end
  else
  begin
    //book: cover with spine and three lines of text
    Canvas.Pen.Width := Max(1, W div 16);
    Canvas.Brush.Style := bsClear;
    Canvas.Rectangle(PX(0.26), PY(0.20), PX(0.74), PY(0.80));
    Canvas.MoveTo(PX(0.36), PY(0.20));
    Canvas.LineTo(PX(0.36), PY(0.80));
    for i := 0 to 2 do
    begin
      Canvas.MoveTo(PX(0.45), PY(0.36 + i * 0.13));
      Canvas.LineTo(PX(0.65), PY(0.36 + i * 0.13));
    end;
    Canvas.Brush.Style := bsSolid;
    Canvas.Pen.Width := 1;
  end;
end;

{-----------------------------------------------------------------------------}

// colours of the text field (see PaintMediaText in uSettings)
procedure TtabImageViewer.WMCtlColorStatic(var Msg : TWMCtlColor);
begin
  if not PaintMediaText(memoInfo, Msg) then
    inherited;
end;

procedure TtabImageViewer.WMCtlColorEdit(var Msg : TWMCtlColor);
begin
  if not PaintMediaText(memoInfo, Msg) then
    inherited;
end;


end.
