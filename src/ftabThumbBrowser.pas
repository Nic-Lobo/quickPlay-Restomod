unit ftabThumbBrowser;

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, GraphicEx, Controls, Forms,
  Dialogs, ExtCtrls, StdCtrls, JvExForms, JvCustomItemViewer,
  JCLStrings,
  JvImagesViewer, uMediaMiscTypes, fJWinFontForm;

type
  TtabThumbBrowser = class(TJWinFontForm)
    jvThumb: TJvImagesViewer;
    imgViewer: TImage;
    PanImageArea: TPanel;
    SplitInfo: TSplitter;
    memoInfo: TMemo;
    procedure imgViewerDblClick(Sender: TObject);
    procedure jvThumbDblClick(Sender: TObject);
    procedure SplitInfoMoved(Sender : TObject);
    procedure FormCreate(Sender: TObject);
  private
    { Private declarations }
    procedure WMCtlColorStatic(var Msg : TWMCtlColor); message WM_CTLCOLORSTATIC;
    procedure WMCtlColorEdit(var Msg : TWMCtlColor); message WM_CTLCOLOREDIT;
  public
    { Public declarations }
    Procedure AddFilesToThumbnails(FileList : TStrings; Opt : TJTabThumbNailOpt);
    procedure ShowInfoText(inText : TStrings; useFont : TFont);
    procedure HideInfoText();
  end;

implementation

uses ShellAPI, Vcl.Themes, ujFile, uJImages, fMain, uQPCompObj, uSettings, uPngAlpha, uJVirtualTree;

{$R *.dfm}

{ With a VCL style (dark mode) every scroll step of the thumbnails sends about
  four WM_NCPAINT (frame and scroll bars), and each costs ~0.5 ms: dragging
  the scroll bar spent most of its time there and jerked.  While the scroll
  box is dragged the frame is not repainted; Windows draws the moving scroll
  box itself.  When the drag ends the frame is repainted once. }
type
  TThumbNCFilter = class(TComponent)
  private
    FCtrl : TWinControl;
    FOld : TWndMethod;
    FTracking : Boolean;
    FPending : Boolean;
    FLastApply : Int64;
    FFreq : Int64;
    FPendMsg : TMessage;
    FHasPend : Boolean;
    FTimer : TTimer;
    function NowMs : Int64;
    procedure ApplyPending;
    procedure TimerTick(Sender : TObject);
    procedure Proc(var Msg : TMessage);
  public
    constructor CreateFor(C : TWinControl);
  end;

constructor TThumbNCFilter.CreateFor(C : TWinControl);
begin
  inherited Create(C);  //freed with the thumbnails
  FCtrl := C;
  QueryPerformanceFrequency(FFreq);
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 15;
  FTimer.OnTimer := TimerTick;
  FOld := C.WindowProc;
  C.WindowProc := Proc;
end;

function TThumbNCFilter.NowMs : Int64;
var
  C : Int64;
begin
  QueryPerformanceCounter(C);
  Result := C * 1000 div FFreq;
end;

procedure TThumbNCFilter.ApplyPending;
var
  M : TMessage;
begin
  FTimer.Enabled := False;
  if FHasPend then
  begin
    FHasPend := False;
    FLastApply := NowMs;
    M := FPendMsg;
    FOld(M);
  end;
end;

procedure TThumbNCFilter.TimerTick(Sender : TObject);
begin
  ApplyPending;
end;

procedure TThumbNCFilter.Proc(var Msg : TMessage);
begin
  case Msg.Msg of
    WM_VSCROLL, WM_HSCROLL :
      case LoWord(Msg.WParam) of
        SB_THUMBTRACK :
          begin
            FTracking := True;
            //at most one scroll step every 15 ms; a step that comes sooner
            //is kept and shown by the timer (the newest one wins).
            if NowMs - FLastApply < 15 then
            begin
              FPendMsg := Msg;
              FHasPend := True;
              FTimer.Enabled := True;
              Msg.Result := 0;
              Exit;
            end;
            FHasPend := False;
            FLastApply := NowMs;
          end;
        SB_ENDSCROLL :
          if FTracking then
          begin
            ApplyPending;
            FTracking := False;
            FOld(Msg);
            if FPending and FCtrl.HandleAllocated then
              RedrawWindow(FCtrl.Handle, nil, 0, RDW_FRAME or RDW_INVALIDATE or RDW_NOCHILDREN);
            FPending := False;
            Exit;
          end;
      end;
    WM_NCPAINT :
      if FTracking then
      begin
        FPending := True;
        Msg.Result := 0;
        Exit;
      end;
    WM_CANCELMODE, WM_CAPTURECHANGED :
      if FTracking then
      begin
        ApplyPending;
        FTracking := False;
        FOld(Msg);
        if FPending and FCtrl.HandleAllocated then
          RedrawWindow(FCtrl.Handle, nil, 0, RDW_FRAME or RDW_INVALIDATE or RDW_NOCHILDREN);
        FPending := False;
        Exit;
      end;
  end;
  FOld(Msg);
end;

Procedure TtabThumbBrowser.AddFilesToThumbnails(FileList : TStrings; Opt : TJTabThumbNailOpt);
var
  i : Integer;
  NewImg : TjvPictureItem;
  MyBmp : TBitmap;
  ImgStream : TMemoryStream;
  //Extended Graphicformats
  AExGraphicClass: TGraphicExGraphicClass;
  AExGraphic: TGraphicExGraphic;
  //Standard Graphicformats
  AGraphicClass : TGraphicClass;
  AGraphic : TGraphic;
  zipName, ImgName : String;
begin
  //background around the thumbnails (Appearance Options -> Media Panel), as in the image tabs
  PanImageArea.ParentBackground := False;
  PanImageArea.Color := MainFrm.Settings.MediaBackColor;
  jvThumb.Color := MainFrm.Settings.MediaBackColor;
  //the file names below the thumbnails: text colour of the media panel's text
  //fields (Appearance Options -> Media Panel), readable on the background.
  if MainFrm.Settings.MediaClassicText then
    jvThumb.Font.Color := ReadableTextColor(clWindowText, MainFrm.Settings.MediaBackColor,
                                            MainFrm.Settings.MediaReadableText)
  else
    jvThumb.Font.Color := ReadableTextColor(MainFrm.Settings.MediaTextFont.Color,
                                            MainFrm.Settings.MediaBackColor,
                                            MainFrm.Settings.MediaReadableText);

  ImgViewer.Proportional := True;
  ImgViewer.Stretch := True;
  //clear existing images.
  if FileList.Count = 0 then
  begin
    //no files were found.. shit one.
    jvThumb.Clear;
    imgViewer.Picture.LoadFromFile(uPngAlpha.NoImageFile(MainFrm.Settings.Paths.AppDir));
    ImgViewer.Show;
    jvThumb.Hide;
  end
  else
  if (FileList.Count = 1) and (ujimages.HasImageFileExt(FileList[0])) and (JCLStrings.Strcompare('.zip', ExtractFileExt(FileList.Names[i])) <> 0 ) then
  begin
    //theres only ONE image, display this.

    ImgViewer.OnDblClick := nil;  //disable the dblclick handler, no point in it.
    ImgViewer.Picture.LoadFromFile(FileList[0]);
    jvThumb.Hide;
    imgViewer.Show;
  end
  else
    if (FileList.Count > 0) then
    begin

      //configure the thumbnail viewer.
      jvThumb.Options.Height := Opt.Height;
      jvThumb.Options.Width := Opt.Width;
      jvThumb.Options.ShowCaptions := Opt.ShowCaption;
      jvThumb.Options.HorzSpacing := Opt.HorizontalGap;
      jvThumb.Options.VertSpacing := Opt.VerticalGap;
      if Opt.CaptionOnTop then
        jvThumb.Options.Layout := tlTop
      else
        jvThumb.Options.Layout := tlBottom;

      ImgViewer.OnDblClick := imgViewerDblClick; //re-enable the dbl click handler.
      jvThumb.BeginUpdate;
      try
        jvThumb.Count := FileList.Count;

        for i := 0 to FileList.Count-1 do
        begin
          if FileList.Names[i] <> '' then
          begin
            //the image is inside a zip file, in the format ZIPFILE=IMAGENAME
            ImgStream := TMemoryStream.Create;
            try
              ZipName := FileList.Names[i];
              ImgName := FileList.ValueFromIndex[i];
              uQPCompObj.Compression.UnCompressFileToStream(zipName, ImgName, ImgStream);
              if ImgStream.Size > 0 then
              begin
                AExGraphicClass := GraphicEx.FileFormatList.GraphicFromContent(ImgStream);
                if AExGraphicClass <> Nil then
                begin
                  AExGraphic := AExGraphicClass.Create;
                  try
                    //Load Extended Graphicformats
                    AExGraphic.LoadFromStream(ImgStream);
                    NewImg := jvThumb.Items[i];
                    // the full path is stored in Hint, this is a hack because when you try to set the filename
                    // the component tries to load it as a picture - and its not a picture!
                    NewImg.Hint := ImgName;
                    NewImg.Picture.Graphic := AExGraphic;
                    newImg.Caption := ImgName;
                  finally
                    FreeAndNil(AExGraphic);
                  end;
                end
                else
                begin
                  //Check for Standard Graphicformats
                  AGraphicClass := GraphicEx.FileFormatList.GraphicFromExtension(ujFile.GetVirtualFileExtension(ImgName));
                  if AGraphicClass <> Nil then
                  begin
                    AGraphic := AGraphicClass.Create;
                    try
                      //Load Standard Graphicformats
                      AGraphic.LoadFromStream(ImgStream);
                      NewImg := jvThumb.Items[i];
                      // the full path is stored in Hint, this is a hack because when you try to set the filename
                      // the component tries to load it as a picture - and its not a picture!
                      NewImg.Hint := ImgName;
                      NewImg.Picture.Graphic := AExGraphic;
                      newImg.Caption := ImgName;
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
          begin

            if ujImages.HasImageFileExt(FileList[i]) then
            begin
              //Add the image to the thumbs tree
              NewImg := jvThumb.Items[i];
              NewImg.Hint := FileList[i];
              NewImg.FileName := FileList[i];
            end
            else
            begin
              MyBmp := TBitmap.Create;
              try
                if ujFile.GetEXEIconAsBmp(MyBmp, FileList[i]) then
                begin
                  NewImg := jvThumb.Items[i];
                  // the full path is stored in Hint, this is a hack because when you try to set the filename
                  // the component tries to load it as a picture - and its not a picture!
                  NewImg.Hint := FileList[i];
                  NewImg.Picture.Bitmap.Assign(myBmp);
                  newImg.Caption := ExtractFileName(FileList[i]);
                end;
              finally
                FreeAndNil(MyBmp);
              end;
            end; //end of if file has image extension.

          end; //end of IF file in zip file

        end;

      finally
        //always make sure endupdate is called.
        jvThumb.EndUpdate;
      end;
      
    imgViewer.Hide;
    jvThumb.Show;
  end;        
end;


{-----------------------------------------------------------------------------}

// shows text (eg game info from a dat file) in a memo below the images, like the
// system/folder view does.  The splitter lets the user resize it.
procedure TtabThumbBrowser.ShowInfoText(inText : TStrings; useFont : TFont);
begin
  //global font and background of the text fields (Appearance Options -> Media Panel)
  MainFrm.Settings.StyleMediaText(memoInfo);
  SetMemoVScroll(memoInfo);  //vertical scroll bar (dark with a VCL style)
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

procedure TtabThumbBrowser.HideInfoText();
begin
  SplitInfo.Visible := False;
  memoInfo.Visible := False;
  memoInfo.Lines.Clear;
end;

procedure TtabThumbBrowser.FormCreate(Sender: TObject);
begin
  jvThumb.Clear;

  //the enlarged image (double-click on a thumbnail) fills the panel, keeping
  //its aspect ratio, also when it is smaller than the panel.
  imgViewer.AutoSize := False;
  imgViewer.Align := alClient;
  imgViewer.Center := True;
  imgViewer.Proportional := True;
  imgViewer.Stretch := True;

  //remember the height of the info text for all media tabs.
  SplitInfo.OnMoved := SplitInfoMoved;

  //dark mode: no frame repaints while the scroll box is dragged
  if TStyleManager.IsCustomStyleActive then
    TThumbNCFilter.CreateFor(jvThumb);
end;

procedure TtabThumbBrowser.jvThumbDblClick(Sender: TObject);
var
  theFile : String;
begin
  if jvThumb.SelectedIndex <> -1 then
  begin
    theFile := jvThumb.Items[jvThumb.SelectedIndex].Hint;
    if ujImages.HasImageFileExt(theFile) then
    begin
      //ImgViewer.Picture.LoadFromFile(theFile);
      ImgViewer.Picture.Assign(jvThumb.Items[jvThumb.SelectedIndex].Picture);
      jvThumb.Hide;
      ImgViewer.Show;
    end
    else
      ShellExecute(Handle, 'open', PChar(theFile), '', '', sw_Show);
  end;
end;

procedure TtabThumbBrowser.SplitInfoMoved(Sender : TObject);
begin
  MainFrm.Settings.MediaInfoHeight := memoInfo.Height;
end;

procedure TtabThumbBrowser.imgViewerDblClick(Sender: TObject);
begin
  ImgViewer.Hide;
  jvThumb.Show;
end;

{-----------------------------------------------------------------------------}

// colours of the text field (see PaintMediaText in uSettings)
procedure TtabThumbBrowser.WMCtlColorStatic(var Msg : TWMCtlColor);
begin
  if not PaintMediaText(memoInfo, Msg) then
    inherited;
end;

procedure TtabThumbBrowser.WMCtlColorEdit(var Msg : TWMCtlColor);
begin
  if not PaintMediaText(memoInfo, Msg) then
    inherited;
end;


initialization
  //with a VCL style (dark mode) the thumbnails get no style hook: the style's
  //scroll bars made dragging the scroll bar jerk badly.  The plain TStyleHook
  //does nothing, so the normal Windows scroll bars are used.
  TStyleManager.Engine.RegisterStyleHook(TJvImagesViewer, TStyleHook);

end.
