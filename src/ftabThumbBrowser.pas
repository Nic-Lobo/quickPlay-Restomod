unit ftabThumbBrowser;

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, GraphicEx, Controls, Forms,
  Dialogs, ExtCtrls, StdCtrls, ComCtrls, JvExForms, JvCustomItemViewer,
  JCLStrings,
  JvImagesViewer, uMediaMiscTypes, fJWinFontForm;

type
  //the thumbnails in the middle from left to right, starting at the top (JVCL's
  //AutoCenter would also centre them from top to bottom).  Size and gaps as in
  //the options: the free width goes to a margin on the left (see Centre).
  //Each one is drawn as a card, as in the Card View (uCardView).
  TJvImagesViewer = class(JvImagesViewer.TJvImagesViewer)
  private
    FCentre : Boolean;      //set by AddFilesToThumbnails
    FCentring : Boolean;
    FPicHeight : Integer;   //height of a card without its name (options)
    procedure Centre();
  protected
    procedure Resize; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure DrawItem(Index : Integer; State : TCustomDrawState; Canvas : TCanvas;
                       ItemRect, TextRect : TRect); override;
  end;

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
    //game controller (fMain.PadButton): focus the thumbnails (or the enlarged
    //picture); False if this tab shows nothing to focus
    function PadFocus() : Boolean;
    //one step (VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT, VK_PRIOR, VK_NEXT);
    //False if the selection could not move that way
    function PadStep(Key : Word) : Boolean;
    //A: as a double click on the selected thumbnail
    procedure PadOpen();
    //B: enlarged picture back to the thumbnails; False if there was none
    function PadBack() : Boolean;
  end;

implementation

uses ShellAPI, ujFile, uJImages, fMain, uQPCompObj, uSettings, uPngAlpha, uStyle, uCardView;

{$R *.dfm}

const
  CARD_GAP = 10;  //space above the first row and (at least) between the rows,
  CARD_PAD = 8;   //inside a card, as in uCardView

procedure TJvImagesViewer.Centre();
var
  W, CX, Cols, Margin : Integer;
begin
  if not FCentre or FCentring or (Count = 0) then
    Exit;
  //the whole width (with the margin), the columns as JVCL places them
  W := ClientWidth + Margins.Left;
  CX := Options.Width + Options.HorzSpacing;
  if CX <= 0 then
    Exit;
  //(JVCL counts a column that fits two thirds, then there is no margin)
  Cols := (Width + Margins.Left + CX div 3) div CX;
  if Cols > Count then
    Cols := Count;
  if Cols < 1 then
    Cols := 1;
  //JVCL starts half a gap from the left, the rest is the margin
  Margin := (W - Cols * CX - Options.HorzSpacing) div 2;
  if Margin < 0 then
    Margin := 0;
  if (Margin <> Margins.Left) or not AlignWithMargins then
  begin
    //(aligns the viewer again, which calls Resize)
    FCentring := True;
    try
      Margins.SetBounds(Margin, 0, 0, 0);
      AlignWithMargins := True;
    finally
      FCentring := False;
    end;
  end;
end;

procedure TJvImagesViewer.Resize;
begin
  inherited;
  Centre;
end;

procedure TJvImagesViewer.DoEnter;
begin
  inherited;
  Invalidate;  //the selected card has another colour with the focus
end;

procedure TJvImagesViewer.DoExit;
begin
  inherited;
  Invalidate;
end;

//replaces JVCL's drawing (a frame, the picture and the name below it)
procedure TJvImagesViewer.DrawItem(Index : Integer; State : TCustomDrawState; Canvas : TCanvas;
                                   ItemRect, TextRect : TRect);
var
  Item : TJvPictureItem;
  Pic : TGraphic;
  CardBack, CardText : TColor;
  R, P, T : TRect;
  W, H, X, Y, TextH : Integer;
  S : String;
begin
  //the card: picture and name together, at the top of its cell (see
  //AddFilesToThumbnails; JVCL's rectangles lie VertSpacing below that)
  TextH := 0;
  R := ItemRect;
  if Options.ShowCaptions then
  begin
    TextH := TextRect.Bottom - TextRect.Top;
    if Options.Layout = tlTop then
      R.Top := TextRect.Top;
  end;
  Dec(R.Top, Options.VertSpacing);
  R.Bottom := R.Top + FPicHeight + TextH;
  //not to be seen: nothing is drawn, and its picture is not loaded
  if (R.Bottom <= 0) or (R.Top >= ClientHeight) then
    Exit;

  P := R;
  InflateRect(P, -CARD_PAD, -CARD_PAD);
  T := P;
  if Options.ShowCaptions then
  begin
    if Options.Layout = tlTop then
    begin
      T.Bottom := T.Top + TextH;
      P.Top := T.Bottom + CARD_PAD div 2;
    end
    else
    begin
      T.Top := T.Bottom - TextH;
      P.Bottom := T.Top - CARD_PAD div 2;
    end;
  end;
  Item := Items[Index];
  CardColours(MainFrm.VTRoms, ColorToRGB(StyleColour(Color)), ColorToRGB(StyleColour(Font.Color)),
              cdsSelected in State, Focused, CardBack, CardText);
  DrawCardFrame(Canvas, R, P, CardBack, CardText);

  //the picture (reading Picture loads it) fills its place, small ones are made
  //bigger as in the Card View.  The icons of other files (pdf, url) only get smaller.
  Pic := nil;
  if Item.Picture <> nil then
    Pic := Item.Picture.Graphic;
  if (Pic <> nil) and (Pic.Width > 0) and (Pic.Height > 0) and
     (P.Right > P.Left) and (P.Bottom > P.Top) then
  begin
    W := Pic.Width;
    H := Pic.Height;
    if ujImages.HasImageFileExt(Item.Hint) or
       (W > P.Right - P.Left) or (H > P.Bottom - P.Top) then
    begin
      if Int64(W) * (P.Bottom - P.Top) > Int64(H) * (P.Right - P.Left) then
      begin
        H := MulDiv(H, P.Right - P.Left, W);
        W := P.Right - P.Left;
      end
      else
      begin
        W := MulDiv(W, P.Bottom - P.Top, H);
        H := P.Bottom - P.Top;
      end;
    end;
    X := (P.Left + P.Right - W) div 2;
    Y := (P.Top + P.Bottom - H) div 2;
    if Pic is TIcon then  //TIcon can't be stretched
      DrawIconEx(Canvas.Handle, X, Y, TIcon(Pic).Handle, W, H, 0, 0, DI_NORMAL)
    else
      Canvas.StretchDraw(Rect(X, Y, X + W, Y + H), Pic);
  end;

  if Options.ShowCaptions then
  begin
    S := Item.Caption;
    if S = '' then
      S := ExtractFileName(Item.FileName);
    Canvas.Font := Font;
    Canvas.Font.Color := CardText;
    Canvas.Font.Style := [fsBold];
    Canvas.Brush.Style := bsClear;
    DrawText(Canvas.Handle, PChar(S), Length(S), T,
             DT_SINGLELINE or DT_END_ELLIPSIS or DT_NOPREFIX or DT_LEFT or DT_VCENTER);
    Canvas.Brush.Style := bsSolid;
  end;
end;

Procedure TtabThumbBrowser.AddFilesToThumbnails(FileList : TStrings; Opt : TJTabThumbNailOpt);
var
  i, Gap : Integer;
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
      jvThumb.FCentre := True;  //thumbnails in the middle of the panel
      jvThumb.Options.Width := Opt.Width;
      jvThumb.Options.ShowCaptions := Opt.ShowCaption;
      jvThumb.Options.HorzSpacing := Opt.HorizontalGap;
      //JVCL starts half a VertSpacing below the top and scrolls that away with the
      //thumbnails: twice CARD_GAP makes it the space above the first row.  The
      //rows lie Height + VertSpacing (and the name) apart, so Height is set to
      //what gives the gap between the cards; DrawItem draws them in their size.
      Gap := 2 * Opt.VerticalGap;
      if Gap < CARD_GAP then
        Gap := CARD_GAP;
      jvThumb.FPicHeight := Opt.Height;
      jvThumb.Options.VertSpacing := 2 * CARD_GAP;
      jvThumb.Options.Height := Opt.Height + Gap - 2 * CARD_GAP;
      jvThumb.Options.LazyRead := False;  //DrawItem itself leaves out those out of sight
      jvThumb.VertScrollBar.Margin := CARD_GAP;  //arrow keys back to the first row: its space too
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
          //the viewer keeps its items from the game before: empty them first.  Icons
          //(e.g. of .url files) and zipped images have no FileName, so their picture
          //and caption stayed if the next game's file was set to the same item.
          NewImg := jvThumb.Items[i];
          if (NewImg.Caption <> '') or (NewImg.FileName <> FileList[i]) then
          begin
            NewImg.FileName := '';
            NewImg.Picture := nil;
            NewImg.Caption := '';
            NewImg.Hint := '';
          end;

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
                      NewImg.Picture.Graphic := AGraphic;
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
                // the full path is stored in Hint, this is a hack because when you try to set the filename
                // the component tries to load it as a picture - and its not a picture!
                // (also without an icon, so that the file has its name and can be opened)
                NewImg.Hint := FileList[i];
                NewImg.Caption := ExtractFileName(FileList[i]);
                if ujFile.GetEXEIconAsBmp(MyBmp, FileList[i]) then
                  NewImg.Picture.Bitmap.Assign(myBmp);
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
    jvThumb.Centre;
  end;        
end;


{-----------------------------------------------------------------------------}

// shows text (eg game info from a dat file) in a memo below the images, like the
// system/folder view does.  The splitter lets the user resize it.
procedure TtabThumbBrowser.ShowInfoText(inText : TStrings; useFont : TFont);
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

  //no frame: it would start at the margin (Centre), not at the edge of the panel
  jvThumb.BorderStyle := bsNone;
  StyleThumbnails(jvThumb);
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
{ Game controller }

function TtabThumbBrowser.PadFocus() : Boolean;
begin
  Result := False;
  if not Showing then
    Exit;
  if jvThumb.Visible and jvThumb.CanFocus and (jvThumb.Count > 0) then
  begin
    jvThumb.SetFocus;
    if jvThumb.SelectedIndex < 0 then
      jvThumb.SelectedIndex := 0;
    jvThumb.ScrollIntoView(jvThumb.SelectedIndex);
    Result := True;
  end
  //a single picture, or one enlarged by A: the panel around it holds the focus
  else if imgViewer.Visible and PanImageArea.CanFocus then
  begin
    PanImageArea.SetFocus;
    Result := True;
  end;
end;

function TtabThumbBrowser.PadStep(Key : Word) : Boolean;
var
  Old, n, Steps : Integer;
begin
  Result := False;
  if not (jvThumb.Visible and jvThumb.Focused) or (jvThumb.Count = 0) then
    Exit;
  Old := jvThumb.SelectedIndex;
  if Old < 0 then
  begin
    jvThumb.SelectedIndex := 0;
    jvThumb.ScrollIntoView(0);
    Exit(True);
  end;
  //a page: a few rows at once (the viewer itself knows no page keys)
  Steps := 1;
  if Key = VK_PRIOR then
  begin
    Key := VK_UP;
    Steps := 3;
  end
  else if Key = VK_NEXT then
  begin
    Key := VK_DOWN;
    Steps := 3;
  end;
  for n := 1 to Steps do
    jvThumb.Perform(WM_KEYDOWN, Key, 0);
  Result := jvThumb.SelectedIndex <> Old;
end;

procedure TtabThumbBrowser.PadOpen();
begin
  if not jvThumb.Visible or (jvThumb.SelectedIndex < 0) then
    Exit;
  jvThumbDblClick(jvThumb);
  //the thumbnails were hidden for the enlarged picture: keep the focus here
  if imgViewer.Visible and PanImageArea.CanFocus then
    PanImageArea.SetFocus;
end;

function TtabThumbBrowser.PadBack() : Boolean;
begin
  //enlarged from the thumbnails (a single picture has no way back)
  Result := imgViewer.Visible and not jvThumb.Visible and Assigned(imgViewer.OnDblClick);
  if not Result then
    Exit;
  imgViewerDblClick(imgViewer);
  if jvThumb.CanFocus then
    jvThumb.SetFocus;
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


end.
