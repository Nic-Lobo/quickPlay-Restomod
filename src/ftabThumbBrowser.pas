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

{ With a VCL style (dark mode): a dark scroll bar for the thumbnails.  They switch
  their own Windows scroll bar on by themselves and it stays light, so a normal
  TScrollBar (drawn by the style) lies exactly over it.  The thumbnails keep
  their size, so their columns don't change. }
type
  TThumbScrollBar = class(TComponent)
  private
    FView : TJvImagesViewer;
    FOld : TWndMethod;
    FBar : TScrollBar;
    FTimer : TTimer;       //range and position change in many ways: compared
    FApply : TTimer;       //dragging: shows the newest position
    FPending : Integer;    //position to show, -1: none
    FLastApply : Cardinal;
    FTracking : Boolean;
    FUpdating : Boolean;
    procedure ScrollTo(Pos : Integer);
    procedure UpdateBar;
    procedure BarScroll(Sender : TObject; ScrollCode : TScrollCode; var ScrollPos : Integer);
    procedure TimerTick(Sender : TObject);
    procedure ApplyTick(Sender : TObject);
    procedure Proc(var Msg : TMessage);
  public
    constructor CreateFor(View : TJvImagesViewer);
  end;

  //access to the protected BorderStyle
  TViewAccess = class(TJvImagesViewer);

constructor TThumbScrollBar.CreateFor(View : TJvImagesViewer);
begin
  inherited Create(View);  //freed with the thumbnails
  FView := View;
  FPending := -1;
  TViewAccess(View).BorderStyle := bsNone;  //its frame stayed light

  FBar := TScrollBar.Create(Self);
  FBar.Kind := sbVertical;
  FBar.Visible := False;
  FBar.TabStop := False;
  FBar.Parent := View.Parent;
  FBar.OnScroll := BarScroll;

  FApply := TTimer.Create(Self);
  FApply.Enabled := False;
  FApply.Interval := 15;
  FApply.OnTimer := ApplyTick;

  FTimer := TTimer.Create(Self);
  FTimer.Interval := 250;
  FTimer.OnTimer := TimerTick;

  FOld := View.WindowProc;
  View.WindowProc := Proc;
end;

procedure TThumbScrollBar.ScrollTo(Pos : Integer);
begin
  FApply.Enabled := False;
  FPending := -1;
  FLastApply := GetTickCount;
  if Pos = FView.VertScrollBar.Position then
    Exit;
  FUpdating := True;
  try
    FView.ScrollBy(0, Pos - FView.VertScrollBar.Position);
    FView.Invalidate;
    FView.Update;
  finally
    FUpdating := False;
  end;
end;

procedure TThumbScrollBar.UpdateBar;
var
  R : TRect;
  BarWidth, Border, Page, Range : Integer;
begin
  if FUpdating or FTracking or (csDestroying in FView.ComponentState) or
     not FView.HandleAllocated then
    Exit;
  FUpdating := True;
  try
    //only where the thumbnails show their own one
    if not FView.Visible or
       (GetWindowLong(FView.Handle, GWL_STYLE) and WS_VSCROLL = 0) then
    begin
      FBar.Visible := False;
      Exit;
    end;

    BarWidth := GetSystemMetrics(SM_CXVSCROLL);
    Border := (FView.Width - FView.ClientWidth - BarWidth) div 2;
    if Border < 0 then
      Border := 0;
    R := Rect(FView.Left + FView.Width - Border - BarWidth, FView.Top + Border,
              FView.Left + FView.Width - Border, FView.Top + FView.Height - Border);
    if not EqualRect(FBar.BoundsRect, R) then
    begin
      FBar.BoundsRect := R;
      //(Windows may have drawn the light one over it while the size changed)
      FBar.BringToFront;
      FBar.Invalidate;
    end;

    Page := FView.ClientHeight;
    Range := FView.VertScrollBar.Range;
    if (Page > 0) and (Range > Page) and
       ((FBar.Max <> Range - 1) or (FBar.PageSize <> Page)) then
    begin
      FBar.PageSize := 0;
      FBar.Max := Range - 1;
      FBar.PageSize := Page;
      FBar.LargeChange := Page;
      FBar.SmallChange := FView.VertScrollBar.Increment;
    end;
    if FBar.Position <> FView.VertScrollBar.Position then
      FBar.Position := FView.VertScrollBar.Position;

    if not FBar.Visible then
    begin
      FBar.Visible := True;
      FBar.BringToFront;
    end;
  finally
    FUpdating := False;
  end;
end;

procedure TThumbScrollBar.BarScroll(Sender : TObject; ScrollCode : TScrollCode;
  var ScrollPos : Integer);
begin
  if FUpdating then
    Exit;
  if ScrollCode = scTrack then
  begin
    //at most one step every 15 ms; a position that comes sooner is kept and
    //shown by the timer (the newest one wins).
    FTracking := True;
    if GetTickCount - FLastApply < 15 then
    begin
      FPending := ScrollPos;
      FApply.Enabled := True;
    end
    else
      ScrollTo(ScrollPos);
    Exit;
  end;
  FTracking := False;
  ScrollTo(ScrollPos);
end;

procedure TThumbScrollBar.ApplyTick(Sender : TObject);
begin
  FApply.Enabled := False;
  if FPending >= 0 then
    ScrollTo(FPending);
end;

procedure TThumbScrollBar.TimerTick(Sender : TObject);
begin
  if (FView.Parent <> nil) and FView.Parent.Showing then
    UpdateBar;
end;

procedure TThumbScrollBar.Proc(var Msg : TMessage);
begin
  //the edge of the window: without a frame that is only the light scroll bar,
  //which is covered.  Not drawn at all, else it flashed up now and then.
  if Msg.Msg = WM_NCPAINT then
  begin
    Msg.Result := 0;
    Exit;
  end;
  FOld(Msg);
  case Msg.Msg of
    WM_VSCROLL, WM_MOUSEWHEEL, CM_MOUSEWHEEL, WM_KEYDOWN, WM_SIZE,
    WM_WINDOWPOSCHANGED, WM_SHOWWINDOW, CM_VISIBLECHANGED :
      UpdateBar;
  end;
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

  //dark mode: dark scroll bar
  if TStyleManager.IsCustomStyleActive then
    TThumbScrollBar.CreateFor(jvThumb);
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
  //does nothing, so they keep the Windows scroll bar (TThumbScrollBar covers it).
  TStyleManager.Engine.RegisterStyleHook(TJvImagesViewer, TStyleHook);

end.
