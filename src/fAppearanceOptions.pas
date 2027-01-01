unit fAppearanceOptions;

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms,
  Dialogs, ExtDlgs, StdCtrls, ExtCtrls, VirtualTrees, VirtualTrees.Types, ComCtrls, Contnrs, Spin,
  fjWinFontForm, JvBrowseFolder;

type
  TFrmAppearanceOptions = class(TjWinFontForm)
    pgAppearance: TPageControl;
    TabLayout: TTabSheet;
    ChkSidebarTabs: TCheckBox;
    grpLayout: TGroupBox;
    ImgNormal: TImage;
    ImgPanBottom: TImage;
    ImgDirOnTop: TImage;
    ImgVertical: TImage;
    RadNormal: TRadioButton;
    RadVertical: TRadioButton;
    RadDirOnTop: TRadioButton;
    RadImgToBottom: TRadioButton;
    BtnOK: TButton;
    BtnCancel: TButton;
    TabTreeConfig: TTabSheet;
    GrpColours: TGroupBox;
    colHotTrack: TColorBox;
    colUnSelected: TColorBox;
    colSelected: TColorBox;
    colBackground: TColorBox;
    BtnColourDefaults: TButton;
    GrpOptions: TGroupBox;
    Label4: TLabel;
    ChkGridlines: TCheckBox;
    ChkHotTrack: TCheckBox;
    ChkRowSelect: TCheckBox;
    chkShowHints: TCheckBox;
    TxtBGImagePath: TEdit;
    chkBGImage: TCheckBox;
    BtnImageFind: TButton;
    PanHeader: TPanel;
    Image1: TImage;
    lblHeader: TLabel;
    GrpFont: TGroupBox;
    lblFontStyle: TLabel;
    lblFontSize: TLabel;
    lblFontName: TLabel;
    ShpFontColour: TShape;
    BtnFontChange: TButton;
    VTTrees: TVirtualStringTree;
    TxtSelectionCurve: TSpinEdit;
    ChkEmuRealIcons: TCheckBox;
    GrpROMOptions: TGroupBox;
    ChkCol: TCheckBox;
    ChkIncVersion: TCheckBox;
    ChkListImages: TCheckBox;
    GrpColView: TGroupBox;
    VTShowCols: TVirtualStringTree;
    ChkToolRealIcons: TCheckBox;
    RadGrpDirExpand: TRadioGroup;
    TabMediaPanel: TTabSheet;
    lblMediaHint: TLabel;
    GrpMediaColours: TGroupBox;
    colMediaBack: TColorBox;
    colMediaTextBack: TColorBox;
    BtnMediaDefaults: TButton;
    GrpMediaFont: TGroupBox;
    lblMediaFontStyle: TLabel;
    lblMediaFontSize: TLabel;
    lblMediaFontName: TLabel;
    ShpMediaFontColour: TShape;
    BtnMediaFontChange: TButton;
    chkMediaClassicText: TCheckBox;
    procedure chkMediaClassicTextClick(Sender: TObject);
    procedure BtnMediaDefaultsClick(Sender: TObject);
    procedure BtnMediaFontChangeClick(Sender: TObject);
    procedure TxtBGImagePathChange(Sender: TObject);

    procedure VTTreesFocusChanging(Sender: TBaseVirtualTree; OldNode,
      NewNode: PVirtualNode; OldColumn, NewColumn: TColumnIndex;
      var Allowed: Boolean);
    procedure VTTreesGetText(Sender: TBaseVirtualTree; Node: PVirtualNode;
      Column: TColumnIndex; TextType: TVSTTextType; var CellText: string);
    procedure BtnColourDefaultsClick(Sender: TObject);
    procedure BtnImageFindClick(Sender: TObject);
    procedure BtnFontChangeClick(Sender: TObject);
    procedure BtnOKClick(Sender: TObject);
    procedure VTShowColsGetText(Sender: TBaseVirtualTree; Node: PVirtualNode;
      Column: TColumnIndex; TextType: TVSTTextType; var CellText: string);
    procedure FormCreate(Sender: TObject);
  private
    { Private declarations }
    _Trees : TObjectList;
    //Media Panel page: colours of the corner icons (made at run time)
    GrpMediaIcons : TGroupBox;
    colMediaIconBack : TColorBox;
    colMediaIcon : TColorBox;
    //'hard to read text' (rtOff / rtBlackWhite / rtGrey) of the lists and the media panel
    cmbListReadable : TComboBox;
    cmbMediaReadable : TComboBox;
    //scrolling the ROM list: 0 show every image, 1 skip slow images
    cmbMediaScroll : TComboBox;
    //cards (Card View, thumbnails): lighter area behind the picture
    chkCardPicArea : TCheckBox;
    //VCL style (dark mode), item 0 = normal Windows look
    cmbStyle : TComboBox;
    //Media Panel page: image behind the text fields (made at run time)
    GrpMediaTextBG : TGroupBox;
    chkMediaTextBG : TCheckBox;
    TxtMediaTextBG : TEdit;
    BtnMediaTextBG : TButton;
    procedure BuildMediaTextBGControls();
    procedure BtnMediaTextBGClick(Sender : TObject);
    procedure BuildStyleControls();
    function MakeReadableBox(aParent : TWinControl; const aCaption, aHint : String;
      aLeft, aTop, aBoxLeft, aWidth : Integer) : TComboBox;
    function MakeChoiceBox(aParent : TWinControl; const aCaption, aHint, aItems : String;
      aLeft, aTop, aBoxLeft, aWidth, aDefault : Integer) : TComboBox;
    procedure BuildMediaIconControls();
    procedure colMediaTextBackChange(Sender: TObject);
    procedure FontChange(Own: TComponent; Name, Size, Style: TLabel;
      Colour: TShape);
    Procedure LoadVTConfig(Index : Integer);
    Procedure SaveVTConfig(Index : Integer);
    Procedure ShowMediaFont(aFont : TFont);
    Procedure LoadMediaPanel();
    Procedure SaveMediaPanel();
  public
    { Public declarations }
  end;

implementation

uses JCLStrings, fMain, IniFiles, uJVirtualTree, uQPMiscTypes, uSettings, uStyle, uFolderDialog;

{$R *.dfm}

{-----------------------------------------------------------------------------}

procedure TFrmAppearanceOptions.FontChange(Own : TComponent; Name, Size, Style : TLabel; Colour : TShape);
var
  FontD : TFontDialog;
begin
  FontD := TFontDialog.Create(Self);
  try
    if Name.Caption <> '' then
      FontD.Font.Name := name.Caption
    else
      FontD.Font.Name := 'Tahoma';

    if Size.Caption <> '' then
      FontD.Font.Size := StrToInt(Size.Caption)
    else
      FontD.Font.Size := 8;

    FontD.Font.Color := Colour.Brush.Color;

    if pos('Bold', style.caption) <> 0 then
      FontD.Font.Style := FontD.font.Style + [fsbold];

    if pos('Italic', style.caption) <> 0 then
      FontD.Font.Style := FontD.font.Style + [fsItalic];

    if pos('Underline', style.caption) <> 0 then
      FontD.Font.Style := FontD.font.Style + [fsUnderLine];

    if pos('Strikethrough', style.caption) <> 0 then
      FontD.Font.Style := FontD.font.Style + [fsstrikeout];

    If ExecuteDialog(FontD) then
    Begin
      name.Caption := FontD.Font.Name;
      size.Caption := IntToStr(FontD.Font.Size);
      Colour.Brush.Color := FontD.Font.Color;

      Style.Caption := '';


      if FontD.Font.Style >= [fsBold] then
        style.Caption := Style.Caption + 'Bold ';

      if FontD.Font.Style >= [fsItalic] = true then
        Style.Caption := Style.Caption + 'Italic ';

      if FontD.Font.Style >= [fsUnderLine] = true then
        Style.Caption := Style.Caption + 'Underline ';

      if FontD.Font.Style >= [fsstrikeout] = true then
        Style.Caption := Style.Caption + 'Strikethrough';
    end;

  finally
    FreeAndNil(FontD);
  end;
end;

{-----------------------------------------------------------------------------}

Procedure TFrmAppearanceOptions.LoadVTConfig(Index : Integer);
var
  Cfg : TJVTConfig;
begin
  Cfg := TJVTConfig(_Trees[Index]);

  ChkBGImage.Checked := Cfg.EnableBGImage;
  TxtBGImagePath.Text := Cfg.BGImageValue;

  ChkShowHints.Checked := Cfg.ShowHints;
  ChkRowSelect.Checked := Cfg.RowSelect;
  ChkHotTrack.Checked := cfg.HotTrack;
  ChkGridlines.Checked := Cfg.ShowGridlines;

  TxtSelectionCurve.Value := Cfg.SelectionCurve;
  cmbListReadable.ItemIndex := Cfg.ReadableText;

  //Colour Setup
  ColBackground.Selected := Cfg.ColourBackground;
  ColSelected.Selected := cfg.ColourFocus;
  ColUnSelected.Selected := cfg.ColourUnfocus;
  ColHotTrack.Selected := cfg.ColourHotTrack;

  //font setup
  lblFontName.Caption := Cfg.VTFont.Name;
  shpFontColour.Brush.Color := Cfg.VTFont.Color;
  lblFontSize.Caption := IntToStr(Cfg.VTFont.Size);

  lblFontStyle.caption := '';
  if (fsBold in Cfg.VTFont.Style) then
    lblFontStyle.Caption := lblFontStyle.Caption + 'Bold ';

  if (fsItalic in Cfg.VTFont.Style) then
    lblFontStyle.Caption := lblFontStyle.Caption + 'Italic ';

  if (fsUnderLine in Cfg.VTFont.Style) then
    lblFontStyle.Caption := lblFontStyle.Caption + 'Underline ';

  if (fsStrikeOut in Cfg.VTFont.Style) then
    lblFontStyle.Caption := lblFontStyle.Caption + 'Strikethrough ';
    // end of ROM list setup code
end;

{-----------------------------------------------------------------------------}

Procedure TFrmAppearanceOptions.SaveVTConfig(Index : Integer);
var
  Cfg : TJVTConfig;
  PBool : PBoolean;
begin
  Cfg := TJVTConfig(_Trees[Index]);

  Cfg.EnableBGImage := ChkBGImage.Checked;
  Cfg.BGImageValue := TxtBGImagePath.Text;

  if JCLStrings.StrCompare(CFG.VT.Name, 'VTRoms') = 0 then
  begin
    pBool := @MainFrm.Settings.Backgrounds.DefaultROMBG;
    pBool^ := Cfg.EnableBGImage;
  end;

  Cfg.ShowHints := ChkShowHints.Checked;
  Cfg.RowSelect := ChkRowSelect.Checked;
  cfg.HotTrack := ChkHotTrack.Checked;
  Cfg.ShowGridlines := ChkGridlines.Checked;

  Cfg.SelectionCurve := TxtSelectionCurve.Value;
  if cmbListReadable.ItemIndex >= 0 then
    Cfg.ReadableText := cmbListReadable.ItemIndex;

  //Colour Setup
  Cfg.ColourBackground := ColBackground.Selected;
  cfg.ColourFocus := ColSelected.Selected;
  cfg.ColourUnfocus := ColUnSelected.Selected;
  cfg.ColourHotTrack := ColHotTrack.Selected;

  //font setup
  Cfg.VTFont.Name := lblFontName.Caption;
  Cfg.VTFont.Color := shpFontColour.Brush.Color;
  Cfg.VTFont.Size := StrToInt(lblFontSize.Caption);

  Cfg.VTFont.Style := [];
  if pos('Bold', lblFontStyle.Caption) <> 0 then
    Cfg.VTFont.Style := Cfg.VTFont.Style + [fsbold];

  if pos('Italic', lblFontStyle.Caption) <> 0 then
    Cfg.VTFont.Style := Cfg.VTFont.Style + [fsItalic];

  if pos('Underline', lblFontStyle.Caption) <> 0 then
    Cfg.VTFont.Style := Cfg.VTFont.Style + [fsUnderLine];

  if pos('Strikethrough', lblFontStyle.Caption) <> 0 then
    Cfg.VTFont.Style := Cfg.VTFont.Style + [fsstrikeout];

end;

procedure TFrmAppearanceOptions.TxtBGImagePathChange(Sender: TObject);
begin

end;

{-----------------------------------------------------------------------------}

procedure TFrmAppearanceOptions.FormCreate(Sender: TObject);
var
  Ini : TMemInifile;
  Node : PVirtualNode;
  i : Integer;
begin

  _Trees := TObjectList.Create(True);

  With MainFrm do
  begin
    _Trees.Add(TJVTConfig.Create(@VTRoms, 'ROM List', @Settings.Backgrounds.RomBG));
    _Trees.Add(TJVTConfig.Create(@VTdir, 'Folder List', @Settings.Backgrounds.DirBG));
    _Trees.Add(TJVTConfig.Create(@VTSearches, 'Searches List', @Settings.Backgrounds.SearchBG));
    _Trees.Add(TJVTConfig.Create(@VTEmus, 'Emulators List', @Settings.Backgrounds.EmuBG));
    _Trees.Add(TJVTConfig.Create(@vtTools, 'Tools List', @Settings.Backgrounds.ToolBG));
  end;

  for i := 0 to _Trees.Count-1 do
    TJVTConfig(_Trees[i]).LoadFromTree();

  //any colour can be shown and kept (e.g. from the Theme Switcher), not only
  //the ones in the list - otherwise the box stays empty and OK saves black.
  colBackground.Style := colBackground.Style + [cbCustomColor];
  colHotTrack.Style := colHotTrack.Style + [cbCustomColor];
  colSelected.Style := colSelected.Style + [cbCustomColor];
  colUnSelected.Style := colUnSelected.Style + [cbCustomColor];

  //List Settings: text of selected rows, below 'Selection Curve'
  cmbListReadable := MakeReadableBox(GrpOptions, 'Selection text',
    'Text of selected rows (also of a list that is not active) when it can hardly '
    + 'be read on the selection colour: leave it, or black / white, or grey',
    10, TxtSelectionCurve.Top + TxtSelectionCurve.Height + 18, TxtSelectionCurve.Left,
    GrpOptions.ClientWidth - TxtSelectionCurve.Left - 12);

  VTTrees.RootNodeCount := _Trees.Count;
  VTTrees.FocusedNode := VTTrees.GetFirst;
  VTTrees.Selected[VTTrees.GetFirst] := True;

  Ini := TMemInifile.create(MainFrm.Settings.Paths.SettingsFile);
  try

    //set up the columns treeview
    VTShowCols.RootNodeCount := MainFrm.VTRoms.Header.Columns.Count;

    Node := VTShowCols.GetFirst;
    while Node <> nil do
    begin
      VTShowCols.CheckType[Node] := ctCheckBox;
      If Ini.ReadBool('ColView', IntToStr(Node.Index), true) then
        VTShowCols.CheckState[Node] := csCheckedNormal;
      Node := VTShowCols.GetNextSibling(Node);
    end;

  finally
    FreeAndNil(Ini);
  end;

  with MainFrm do
  begin
    // ROM list options
    ChkListImages.Checked := Settings.UseImagesForROMs;
    ChkIncVersion.Checked := Settings.AddVersion;
    ChkCol.Checked := Settings.SaveColumnSize;

    ChkSidebarTabs.Checked := Settings.ShowTabsInSideBar;
    ChkEmuRealIcons.Checked := Settings.UseRealEmuIcons;
    ChkToolRealIcons.Checked := Settings.UseRealToolIcons;


    // UI settings
    Case WindowLayout of
      qpwVertical : RadVertical.Checked := True;
      qpwDirOnTop : RadDirOnTop.Checked := True;
      qpwImgToBottom : RadImgToBottom.Checked := True;
      else
        RadNormal.Checked := True;
    end;

    Settings.ShowTabsInSideBar := ChkSidebarTabs.Checked;
    RadGrpDirExpand.ItemIndex := Integer(Settings.FolderExpandMode);

  end; //end of WITH block

  BuildMediaIconControls();
  BuildMediaTextBGControls();
  LoadMediaPanel();
  BuildStyleControls();

end;

{-----------------------------------------------------------------------------}

procedure TFrmAppearanceOptions.VTShowColsGetText(Sender: TBaseVirtualTree;
  Node: PVirtualNode; Column: TColumnIndex; TextType: TVSTTextType;
  var CellText: string);
begin
  CellText := MainFrm.VTRoms.Header.Columns.Items[Node.Index].Text;
end;

{-----------------------------------------------------------------------------}

procedure TFrmAppearanceOptions.BtnOKClick(Sender: TObject);
var
  aNode : PVirtualNode;
  Cols : Array of Boolean;
  i : Integer;
  Ini : TMemIniFile;
begin

  //save the currently selected tree options
  SaveVTConfig(VTTrees.FocusedNode.Index);

  with MainFrm do
  begin

    //configure and save all the trees

    ini := TMemIniFile.Create(Settings.Paths.SettingsFile);
    try
      for i := 0 to _Trees.Count-1 do
      begin
        TJVTConfig(_trees[i]).Configure;
        TJVTConfig(_trees[i]).SaveToIni(Ini);
      end;

      //VCL style: takes effect at the next start
      if cmbStyle.ItemIndex <= 0 then
        Ini.WriteString('Windows', 'VCLStyle', '')
      else
        Ini.WriteString('Windows', 'VCLStyle', cmbStyle.Text);

      if Settings.AllowWrite then
        Ini.UpdateFile();
    finally
      FreeAndNil(Ini);
    end;

    //ROM list options
      
    Settings.SaveColumnSize := ChkCol.Checked;
    Settings.UseImagesForROMs := ChkListImages.Checked;
    Settings.AddVersion := ChkIncVersion.Checked;
    Settings.ShowTabsInSideBar := ChkSidebarTabs.Checked;
    Settings.FolderExpandMode := TQPFolderExpandMode(RadGrpDirExpand.ItemIndex);

    Settings.UseRealEmuIcons := ChkEmuRealIcons.Checked;
    Settings.UseRealToolIcons := ChkToolRealIcons.Checked;

    //Save the default columns, put them in an array and save them
    SetLength(Cols, VTRoms.Header.Columns.Count);

    aNode := VTShowCols.GetFirst;
    while aNode <> nil do
    begin
      If VTShowCols.CheckState[aNode] = csCheckedNormal then
        Cols[aNode.Index] :=  True
      else
        Cols[aNode.Index] :=  false;
        aNode := VTShowCols.GetNext(aNode);
    end;

    Settings.SaveDefaultColumns(Cols);

      //UI settings

    if RadNormal.Checked then
      WindowLayout := qpwNormal
    else if RadVertical.Checked then
      WindowLayout := qpwVertical
    else if RadDirOnTop.Checked then
      WindowLayout := qpwDirOnTop
    else if RadImgToBottom.Checked then
      WindowLayout := qpwImgToBottom
    else
      WindowLayout := qpwNormal; //something went wrong put it back to normal..

    //media panel colours and text font
    SaveMediaPanel();

    //now save the settings
    Settings.SaveAllSettings();

  end;//end of WITH block
end;

{-----------------------------------------------------------------------------}

procedure TFrmAppearanceOptions.BtnFontChangeClick(Sender: TObject);
begin
  FontChange(Self, LblFontName, lblFontSize, lblFontStyle, ShpFontColour);
end;

{-----------------------------------------------------------------------------}

procedure TFrmAppearanceOptions.BtnImageFindClick(Sender: TObject);
var
  PicDlg : TOpenPictureDialog;
begin

  PicDlg := TOpenPictureDialog.Create(self);
  try

    if DirectoryExists(MainFrm.Settings.Paths.AppDir + 'images') then
      PicDlg.InitialDir := MainFrm.Settings.Paths.AppDir + 'images';

    PicDlg.Filter := 'GIF Images (*.gif)|*.gif|PNG Images (*.png)|*.png|Bitmap Images|*.bmp|All Files|*.*';
    if ExecuteDialog(PicDlg) then
      if (PicDlg.FileName <> '') AND (fileexists(PicDlg.FileName)) then
        TxtBGImagePath.Text := PicDlg.FileName;

  finally
    FreeAndNil(PicDlg);
  end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmAppearanceOptions.BtnColourDefaultsClick(Sender: TObject);
begin
  ColBackground.Selected := cl3DLight;
  ColSelected.Selected := clHighlight;
  ColUnselected.Selected := clBtnShadow;
  ColHotTrack.Selected := clBlue;
end;

{-----------------------------------------------------------------------------}

procedure TFrmAppearanceOptions.VTTreesGetText(Sender: TBaseVirtualTree;
  Node: PVirtualNode; Column: TColumnIndex; TextType: TVSTTextType;
  var CellText: string);
begin
  if (Node <> nil) and (Column=0) then
    CellText := TJVTConfig(_Trees[Node.Index]).Caption;
end;

{-----------------------------------------------------------------------------}

procedure TFrmAppearanceOptions.VTTreesFocusChanging(Sender: TBaseVirtualTree;
  OldNode, NewNode: PVirtualNode; OldColumn, NewColumn: TColumnIndex;
  var Allowed: Boolean);
begin
  if OldNode <> NewNode then
  begin
    if OldNode <> nil then
      Self.SaveVTConfig(OldNode.Index);
    Self.LoadVTConfig(NewNode.Index);
  end;
end;

{-----------------------------------------------------------------------------}

{-----------------------------------------------------------------------------}
{ Media Panel page: colours and text font for all systems and tabs            }
{-----------------------------------------------------------------------------}

Procedure TFrmAppearanceOptions.ShowMediaFont(aFont : TFont);
begin
  lblMediaFontName.Caption := aFont.Name;
  lblMediaFontSize.Caption := IntToStr(aFont.Size);
  ShpMediaFontColour.Brush.Color := aFont.Color;

  lblMediaFontStyle.Caption := '';
  if fsBold in aFont.Style then
    lblMediaFontStyle.Caption := lblMediaFontStyle.Caption + 'Bold ';
  if fsItalic in aFont.Style then
    lblMediaFontStyle.Caption := lblMediaFontStyle.Caption + 'Italic ';
  if fsUnderline in aFont.Style then
    lblMediaFontStyle.Caption := lblMediaFontStyle.Caption + 'Underline ';
  if fsStrikeOut in aFont.Style then
    lblMediaFontStyle.Caption := lblMediaFontStyle.Caption + 'Strikethrough ';
end;

{-----------------------------------------------------------------------------}

// 'Corner Icons' on the Media Panel page, right of the colours, below the hint:
// background and symbol colour of the manual / video icons of image tabs.
procedure TFrmAppearanceOptions.BuildMediaIconControls();

  function AddColour(const aCaption : String; aTop : Integer) : TColorBox;
  var
    Lbl : TLabel;
  begin
    Lbl := TLabel.Create(Self);
    Lbl.Parent := GrpMediaIcons;
    Lbl.Caption := aCaption;
    Lbl.Left := 9;
    Lbl.Top := aTop + 7;

    Result := TColorBox.Create(Self);
    Result.Parent := GrpMediaIcons;
    Result.Style := [cbStandardColors, cbExtendedColors, cbSystemColors, cbCustomColor];
    Result.SetBounds(colMediaBack.Left, aTop, colMediaBack.Width, colMediaBack.Height);
  end;

begin
  GrpMediaIcons := TGroupBox.Create(Self);
  GrpMediaIcons.Parent := TabMediaPanel;
  GrpMediaIcons.Caption := 'Corner Icons';
  GrpMediaIcons.SetBounds(lblMediaHint.Left, GrpMediaFont.Top, GrpMediaColours.Width,
                          colMediaTextBack.Top + colMediaTextBack.Height + colMediaBack.Top);

  colMediaIconBack := AddColour('Background', colMediaBack.Top);
  colMediaIconBack.Hint := 'Background of the manual / video icons in the corner of image tabs';
  colMediaIconBack.ShowHint := True;
  colMediaIcon := AddColour('Symbol', colMediaTextBack.Top);
  colMediaIcon.Hint := 'Colour of the book / play symbol (and the frame) of the icons';
  colMediaIcon.ShowHint := True;

  //text that can hardly be read on its background (text fields, thumbnail names)
  cmbMediaReadable := MakeReadableBox(TabMediaPanel, 'Hard to read text',
    'Text of the text fields and the thumbnail names when it can hardly be read '
    + 'on the background: leave it, or black / white, or grey',
    GrpMediaIcons.Left + 9, GrpMediaIcons.Top + GrpMediaIcons.Height + 24,
    GrpMediaIcons.Left + colMediaBack.Left, colMediaBack.Width);

  //images while the ROM list is scrolled with a held key
  cmbMediaScroll := MakeChoiceBox(TabMediaPanel, 'While scrolling',
    'Show every image: each image is drawn, scrolling gets slower with big images.'
    + #13#10 + 'Skip slow images: small images show at every entry; big ones that '
    + 'are slow to load show every few entries, so the list keeps moving.',
    'Show every image|Skip slow images',
    GrpMediaIcons.Left + 9, cmbMediaReadable.Top + cmbMediaReadable.Height + 10,
    cmbMediaReadable.Left, cmbMediaReadable.Width, 1);

  chkCardPicArea := TCheckBox.Create(Self);
  chkCardPicArea.Parent := TabMediaPanel;
  chkCardPicArea.Caption := 'Cards: lighter area behind the picture';
  chkCardPicArea.Hint := 'Card View and thumbnails. Off: the whole card has one colour.';
  chkCardPicArea.ShowHint := True;
  chkCardPicArea.SetBounds(GrpMediaIcons.Left + 9, cmbMediaScroll.Top + cmbMediaScroll.Height + 12,
                           GrpMediaIcons.Width - 9, 22);
end;

{-----------------------------------------------------------------------------}

// 'Text Background Image' on the Media Panel page, below 'Text Font': an image
// shown (tiled) behind the text of all text fields, as a list's background.
procedure TFrmAppearanceOptions.BuildMediaTextBGControls();
begin
  GrpMediaTextBG := TGroupBox.Create(Self);
  GrpMediaTextBG.Parent := TabMediaPanel;
  GrpMediaTextBG.Caption := 'Text Background Image';
  GrpMediaTextBG.SetBounds(GrpMediaFont.Left, GrpMediaFont.Top + GrpMediaFont.Height + 20,
                           GrpMediaFont.Width, 96);

  chkMediaTextBG := TCheckBox.Create(Self);
  chkMediaTextBG.Parent := GrpMediaTextBG;
  chkMediaTextBG.Caption := 'Use Image for Background';
  chkMediaTextBG.Hint := 'Shows the image (repeated as tiles) behind the text of the text '
    + 'fields in the media panel. Not with the original white text fields.';
  chkMediaTextBG.ShowHint := True;
  chkMediaTextBG.SetBounds(9, 26, GrpMediaTextBG.Width - 18, 22);

  BtnMediaTextBG := TButton.Create(Self);
  BtnMediaTextBG.Parent := GrpMediaTextBG;
  BtnMediaTextBG.Caption := '...';
  BtnMediaTextBG.SetBounds(GrpMediaTextBG.Width - 9 - 33, 56, 33, 27);
  BtnMediaTextBG.OnClick := BtnMediaTextBGClick;

  TxtMediaTextBG := TEdit.Create(Self);
  TxtMediaTextBG.Parent := GrpMediaTextBG;
  TxtMediaTextBG.SetBounds(9, 57, BtnMediaTextBG.Left - 6 - 9, 25);
end;

{-----------------------------------------------------------------------------}

procedure TFrmAppearanceOptions.BtnMediaTextBGClick(Sender : TObject);
var
  PicDlg : TOpenPictureDialog;
begin
  PicDlg := TOpenPictureDialog.Create(Self);
  try
    if DirectoryExists(MainFrm.Settings.Paths.AppDir + 'images') then
      PicDlg.InitialDir := MainFrm.Settings.Paths.AppDir + 'images';
    PicDlg.Filter := 'Images (*.png;*.jpg;*.jpeg;*.bmp;*.gif)|*.png;*.jpg;*.jpeg;*.bmp;*.gif|All Files|*.*';
    if ExecuteDialog(PicDlg) then
      if (PicDlg.FileName <> '') and FileExists(PicDlg.FileName) then
        TxtMediaTextBG.Text := PicDlg.FileName;
  finally
    FreeAndNil(PicDlg);
  end;
end;

{-----------------------------------------------------------------------------}

function TFrmAppearanceOptions.MakeReadableBox(aParent : TWinControl;
  const aCaption, aHint : String; aLeft, aTop, aBoxLeft, aWidth : Integer) : TComboBox;
begin
  Result := MakeChoiceBox(aParent, aCaption, aHint, 'Leave as set|Black / white|Grey',
    aLeft, aTop, aBoxLeft, aWidth, 1);
end;

{-----------------------------------------------------------------------------}

// Layout page: the VCL style (dark mode) - the .vsf files in styles\
procedure TFrmAppearanceOptions.BuildStyleControls();
var
  i : Integer;
  Ini : TMemIniFile;
  Current : String;
  Lbl : TLabel;
begin
  //right column, below 'Use Real Tools Icons'
  cmbStyle := MakeChoiceBox(TabLayout, 'Style (dark mode)',
    'Look of windows, menus, tabs and bars. The styles are the .vsf files in the '
    + 'folder styles of QuickPlay. Takes effect at the next start.',
    'Windows (no style)', ChkToolRealIcons.Left,
    ChkToolRealIcons.Top + ChkToolRealIcons.Height + 20,
    ChkToolRealIcons.Left + 125, 200, 0);
  ListStyles(cmbStyle.Items);
  cmbStyle.Items.Insert(0, 'Windows (no style)');

  Ini := TMemIniFile.Create(MainFrm.Settings.Paths.SettingsFile);
  try
    Current := Trim(Ini.ReadString('Windows', 'VCLStyle', ''));
  finally
    FreeAndNil(Ini);
  end;
  cmbStyle.ItemIndex := 0;
  for i := 1 to cmbStyle.Items.Count - 1 do
    if SameText(cmbStyle.Items[i], Current) then
      cmbStyle.ItemIndex := i;

  Lbl := TLabel.Create(Self);
  Lbl.Parent := TabLayout;
  Lbl.Caption := '(takes effect at the next start)';
  Lbl.Left := cmbStyle.Left;
  Lbl.Top := cmbStyle.Top + cmbStyle.Height + 4;
end;

{-----------------------------------------------------------------------------}

// a drop down list with a label left of it; aItems separated by '|'
function TFrmAppearanceOptions.MakeChoiceBox(aParent : TWinControl;
  const aCaption, aHint, aItems : String;
  aLeft, aTop, aBoxLeft, aWidth, aDefault : Integer) : TComboBox;
var
  Lbl : TLabel;
  Rest : String;
  p : Integer;
begin
  Result := TComboBox.Create(Self);
  Result.Parent := aParent;
  Result.Style := csDropDownList;
  Result.SetBounds(aBoxLeft, aTop, aWidth, Result.Height);
  Rest := aItems;
  while Rest <> '' do
  begin
    p := Pos('|', Rest);
    if p = 0 then
    begin
      Result.Items.Add(Rest);
      Rest := '';
    end
    else
    begin
      Result.Items.Add(Copy(Rest, 1, p - 1));
      Delete(Rest, 1, p);
    end;
  end;
  Result.ItemIndex := aDefault;
  Result.Hint := aHint;
  Result.ShowHint := True;

  Lbl := TLabel.Create(Self);
  Lbl.Parent := aParent;
  Lbl.Caption := aCaption;
  Lbl.Left := aLeft;
  Lbl.Top := aTop + (Result.Height - Lbl.Height) div 2;
end;

{-----------------------------------------------------------------------------}

Procedure TFrmAppearanceOptions.LoadMediaPanel();
begin
  colMediaBack.Selected := MainFrm.Settings.MediaBackColor;
  colMediaTextBack.Selected := MainFrm.Settings.MediaTextBackColor;
  colMediaIconBack.Selected := MainFrm.Settings.MediaIconBackColor;
  colMediaIcon.Selected := MainFrm.Settings.MediaIconColor;
  ShowMediaFont(MainFrm.Settings.MediaTextFont);
  chkMediaClassicText.Checked := MainFrm.Settings.MediaClassicText;
  chkMediaTextBG.Checked := MainFrm.Settings.MediaTextBGEnabled;
  TxtMediaTextBG.Text := MainFrm.Settings.MediaTextBGImage;
  chkMediaClassicTextClick(nil);
  cmbMediaReadable.ItemIndex := MainFrm.Settings.MediaReadableText;
  cmbMediaScroll.ItemIndex := MainFrm.Settings.MediaScrollImages;
  chkCardPicArea.Checked := MainFrm.Settings.CardPicArea;
  colMediaTextBack.OnChange := colMediaTextBackChange;
end;

{-----------------------------------------------------------------------------}

// the original white text fields ignore text background and font.
procedure TFrmAppearanceOptions.chkMediaClassicTextClick(Sender: TObject);
begin
  colMediaTextBack.Enabled := not chkMediaClassicText.Checked;
  GrpMediaFont.Enabled := not chkMediaClassicText.Checked;
  BtnMediaFontChange.Enabled := not chkMediaClassicText.Checked;
  //(no image behind the white text fields either)
  if GrpMediaTextBG <> nil then
  begin
    GrpMediaTextBG.Enabled := not chkMediaClassicText.Checked;
    chkMediaTextBG.Enabled := not chkMediaClassicText.Checked;
    TxtMediaTextBG.Enabled := not chkMediaClassicText.Checked;
    BtnMediaTextBG.Enabled := not chkMediaClassicText.Checked;
  end;
end;

{-----------------------------------------------------------------------------}

// a new text background: change the font colour with it if the text could
// hardly be read on it any more (it can still be chosen with 'Change').
procedure TFrmAppearanceOptions.colMediaTextBackChange(Sender: TObject);
begin
  ShpMediaFontColour.Brush.Color :=
    ReadableTextColor(ShpMediaFontColour.Brush.Color, colMediaTextBack.Selected,
                      cmbMediaReadable.ItemIndex);
end;

{-----------------------------------------------------------------------------}

Procedure TFrmAppearanceOptions.SaveMediaPanel();
var
  aFont : TFont;
begin
  MainFrm.Settings.MediaBackColor := colMediaBack.Selected;
  MainFrm.Settings.MediaTextBackColor := colMediaTextBack.Selected;
  MainFrm.Settings.MediaIconBackColor := colMediaIconBack.Selected;
  MainFrm.Settings.MediaIconColor := colMediaIcon.Selected;
  MainFrm.Settings.MediaClassicText := chkMediaClassicText.Checked;
  MainFrm.Settings.MediaTextBGEnabled := chkMediaTextBG.Checked;
  MainFrm.Settings.MediaTextBGImage := Trim(TxtMediaTextBG.Text);
  if cmbMediaReadable.ItemIndex >= 0 then
    MainFrm.Settings.MediaReadableText := cmbMediaReadable.ItemIndex;
  if cmbMediaScroll.ItemIndex >= 0 then
    MainFrm.Settings.MediaScrollImages := cmbMediaScroll.ItemIndex;
  MainFrm.Settings.CardPicArea := chkCardPicArea.Checked;

  aFont := MainFrm.Settings.MediaTextFont;
  aFont.Name := lblMediaFontName.Caption;
  aFont.Size := StrToIntDef(lblMediaFontSize.Caption, 8);
  aFont.Color := ShpMediaFontColour.Brush.Color;
  aFont.Style := [];
  if Pos('Bold', lblMediaFontStyle.Caption) <> 0 then
    aFont.Style := aFont.Style + [fsBold];
  if Pos('Italic', lblMediaFontStyle.Caption) <> 0 then
    aFont.Style := aFont.Style + [fsItalic];
  if Pos('Underline', lblMediaFontStyle.Caption) <> 0 then
    aFont.Style := aFont.Style + [fsUnderline];
  if Pos('Strikethrough', lblMediaFontStyle.Caption) <> 0 then
    aFont.Style := aFont.Style + [fsStrikeOut];
end;

{-----------------------------------------------------------------------------}

procedure TFrmAppearanceOptions.BtnMediaFontChangeClick(Sender: TObject);
begin
  FontChange(Self, lblMediaFontName, lblMediaFontSize, lblMediaFontStyle, ShpMediaFontColour);
end;

{-----------------------------------------------------------------------------}

procedure TFrmAppearanceOptions.BtnMediaDefaultsClick(Sender: TObject);
var
  aFont : TFont;
begin
  colMediaBack.Selected := clBtnFace;
  colMediaTextBack.Selected := clBtnFace;
  colMediaIconBack.Selected := clBtnFace;
  colMediaIcon.Selected := $00303030;
  chkMediaClassicText.Checked := False;
  chkMediaTextBG.Checked := False;
  TxtMediaTextBG.Text := '';
  chkMediaClassicTextClick(nil);
  cmbMediaReadable.ItemIndex := 1;
  cmbMediaScroll.ItemIndex := 1;
  chkCardPicArea.Checked := True;
  aFont := TFont.Create;
  try
    aFont.Name := 'Tahoma';
    aFont.Size := 8;
    aFont.Color := clWindowText;
    aFont.Style := [];
    ShowMediaFont(aFont);
  finally
    FreeAndNil(aFont);
  end;
end;

{-----------------------------------------------------------------------------}

end.
