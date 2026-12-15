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

uses ShellAPI, Vcl.Themes, uJUtilities, ujFile, uJImages, fMain, uQPCompObj, uSettings, uPngAlpha, uJVirtualTree;

{$R *.dfm}

{ With a VCL style (dark mode) every scroll step of the thumbnails sends about
  four WM_NCPAINT (frame and scroll bars), and each costs ~0.5 ms: dragging
  the scroll bar spent most of its time there and jerked.  While the scroll
  box is dragged the frame is not repainted; Windows draws the moving scroll
  box itself.  When the drag ends the frame is repainted once. }
type
  TThumbNCFilter = class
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
    constructor Create(C : TWinControl);
  end;

constructor TThumbNCFilter.Create(C : TWinControl);
begin
  inherited Create;
  FCtrl := C;
  QueryPerformanceFrequency(FFreq);
  FTimer := TTimer.Create(nil);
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

{ ---- TEST ONLY (dark mode branch): measures where the time goes while the
  thumbnails are scrolled.  Writes one line per scroll drag to qp.log. ---- }
type
  TDiagKind = (dkPaint, dkErase, dkNCPaint, dkVScroll, dkOther);
  TScrollDiag = class
  private
    FCtrl : array[0..2] of TWinControl;
    FOld  : array[0..2] of TWndMethod;
    FTicks : array[0..2, TDiagKind] of Int64;
    FCount : array[0..2, TDiagKind] of Integer;
    FStart : Int64;
    FFreq : Int64;
    FActive : Boolean;
    FOtherId : array[0..15] of Cardinal;
    FOtherN : array[0..15] of Integer;
    procedure Handle(Idx : Integer; var Msg : TMessage);
    procedure Proc0(var Msg : TMessage);
    procedure Proc1(var Msg : TMessage);
    procedure Proc2(var Msg : TMessage);
    procedure Report;
  public
    constructor Create(C0, C1, C2 : TWinControl);
  end;

constructor TScrollDiag.Create(C0, C1, C2 : TWinControl);
begin
  inherited Create;
  QueryPerformanceFrequency(FFreq);
  FCtrl[0] := C0; FCtrl[1] := C1; FCtrl[2] := C2;
  FOld[0] := C0.WindowProc; C0.WindowProc := Proc0;
  FOld[1] := C1.WindowProc; C1.WindowProc := Proc1;
  FOld[2] := C2.WindowProc; C2.WindowProc := Proc2;
end;

procedure TScrollDiag.Proc0(var Msg : TMessage); begin Handle(0, Msg); end;
procedure TScrollDiag.Proc1(var Msg : TMessage); begin Handle(1, Msg); end;
procedure TScrollDiag.Proc2(var Msg : TMessage); begin Handle(2, Msg); end;

procedure TScrollDiag.Handle(Idx : Integer; var Msg : TMessage);
var
  K : TDiagKind;
  T0, T1 : Int64;
  J : Integer;
begin
  if (Idx = 0) and (Msg.Msg = WM_VSCROLL) and not FActive then
  begin
    FillChar(FTicks, SizeOf(FTicks), 0);
    FillChar(FCount, SizeOf(FCount), 0);
    FillChar(FOtherN, SizeOf(FOtherN), 0);
    QueryPerformanceCounter(FStart);
    FActive := True;
  end;
  if not FActive then
  begin
    FOld[Idx](Msg);
    Exit;
  end;
  case Msg.Msg of
    WM_PAINT      : K := dkPaint;
    WM_ERASEBKGND : K := dkErase;
    WM_NCPAINT    : K := dkNCPaint;
    WM_VSCROLL    : K := dkVScroll;
  else
    K := dkOther;
  end;
  QueryPerformanceCounter(T0);
  FOld[Idx](Msg);
  QueryPerformanceCounter(T1);
  Inc(FTicks[Idx, K], T1 - T0);
  Inc(FCount[Idx, K]);
  if (Idx = 0) and (K = dkOther) then
    for J := 0 to 15 do
      if (FOtherN[J] = 0) or (FOtherId[J] = Msg.Msg) then
      begin
        FOtherId[J] := Msg.Msg;
        Inc(FOtherN[J]);
        Break;
      end;
  if (Idx = 0) and (Msg.Msg = WM_VSCROLL) and (LoWord(Msg.WParam) = SB_ENDSCROLL) then
  begin
    Report;
    FActive := False;
  end;
end;

procedure TScrollDiag.Report;
const
  KName : array[TDiagKind] of String = ('Paint', 'Erase', 'NCPaint', 'VScroll', 'Other');
  CName : array[0..2] of String = ('Thumbs', 'Panel', 'Tab');
var
  I : Integer;
  K : TDiagKind;
  TNow : Int64;
  Line : String;
  function Ms(T : Int64) : String;
  begin
    Result := IntToStr(T * 1000 div FFreq);
  end;
begin
  QueryPerformanceCounter(TNow);
  Line := 'ScrollDiag style=' + TStyleManager.ActiveStyle.Name + ' total=' + Ms(TNow - FStart) + 'ms';
  for I := 0 to 2 do
  begin
    Line := Line + ' | ' + CName[I] + ':';
    for K := Low(TDiagKind) to High(TDiagKind) do
      if FCount[I, K] > 0 then
        Line := Line + ' ' + KName[K] + ' ' + IntToStr(FCount[I, K]) + 'x/' + Ms(FTicks[I, K]) + 'ms';
  end;
  Line := Line + ' | Other msgs:';
  for I := 0 to 15 do
    if FOtherN[I] > 0 then
      Line := Line + ' $' + IntToHex(FOtherId[I], 4) + '=' + IntToStr(FOtherN[I]);
  AddToLog(Line);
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
    TThumbNCFilter.Create(jvThumb);  //lives as long as the program

  //TEST ONLY: scroll measurement (see TScrollDiag)
  TScrollDiag.Create(jvThumb, PanImageArea, Self);  //lives as long as the program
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
