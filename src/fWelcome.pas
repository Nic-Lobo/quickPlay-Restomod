unit fWelcome;

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms,
  Dialogs, StdCtrls, ComCtrls, Buttons, fJWinFontForm;

type
  TFrmWelcome = class(TJWinFontForm)
    BtnExit: TButton;
    PCWelcome: TPageControl;
    TabWelcome: TTabSheet;
    TabEmus: TTabSheet;
    lblEmus: TLabel;
    BtnNext: TButton;
    TabROMS: TTabSheet;
    lblROMs: TLabel;
    BtnEFind: TBitBtn;
    BtnEmuMan: TBitBtn;
    lblemutext: TLabel;
    lblROMText: TLabel;
    BtnMultiDir: TBitBtn;
    TabDone: TTabSheet;
    lblDone: TLabel;
    lblComplete: TLabel;
    lblbigWelcome: TLabel;
    BtnPrevious: TButton;
    lblIntro: TLabel;
    procedure lblCompleteClick(Sender: TObject);
    procedure BtnPreviousClick(Sender: TObject);
    procedure BtnNextClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure BtnMultiDirClick(Sender: TObject);
    procedure BtnEFindClick(Sender: TObject);
    procedure BtnEmuManClick(Sender: TObject);
  private
    { Private declarations }
    TabMedia : TTabSheet;   //step 3, made at run time
    procedure BuildMediaPage;
    procedure BtnMediaClick(Sender: TObject);
  public
    { Public declarations }
  end;

implementation

uses fMain, fScanRecursive, fEmuFind, fEmulators, uEmuUtils;

{$R *.dfm}

{-----------------------------------------------------------------------------}

procedure TFrmWelcome.BtnPreviousClick(Sender: TObject);
begin
  PCWelcome.ActivePage := PCWelcome.FindNextPage(PCWelcome.ActivePage, false, false);
  BtnPrevious.Enabled := (PCWelcome.ActivePage <> TabWelcome);
  BtnNext.Enabled := (PCWelcome.ActivePage <> TabDone);
end;

{-----------------------------------------------------------------------------}

procedure TFrmWelcome.BtnNextClick(Sender: TObject);
begin
  PCWelcome.ActivePage := PCWelcome.FindNextPage(PCWelcome.ActivePage, true, false);
  BtnPrevious.Enabled := (PCWelcome.ActivePage <> TabWelcome);
  BtnNext.Enabled := (PCWelcome.ActivePage <> TabDone);
end;

{-----------------------------------------------------------------------------}

procedure TFrmWelcome.FormCreate(Sender: TObject);
var
  I : Integer;
begin
  BuildMediaPage;

  For i := 0 to PCWelcome.PageCount-1 do
    PCWelcome.Pages[i].TabVisible := False;

  PCWelcome.ActivePage := TabWelcome;
end;

{-----------------------------------------------------------------------------}

// step 3: the names of the media folders (fMediaFolders).  Looks like the page
// 'Add ROMs' before it.
procedure TFrmWelcome.BuildMediaPage;
var
  Title, Info : TLabel;
  Btn : TButton;
begin
  TabMedia := TTabSheet.Create(Self);
  TabMedia.PageControl := PCWelcome;
  TabMedia.Caption := 'TabMedia';
  TabMedia.PageIndex := TabDone.PageIndex;

  Title := TLabel.Create(Self);
  Title.Parent := TabMedia;
  Title.Font.Assign(lblROMs.Font);
  Title.Caption := 'Step 3 - Media Folders';
  Title.Left := lblROMs.Left;
  Title.Top := lblROMs.Top;

  Info := TLabel.Create(Self);
  Info.Parent := TabMedia;
  Info.AutoSize := False;
  Info.WordWrap := True;
  Info.SetBounds(lblROMText.Left, lblROMText.Top, lblROMText.Width, lblROMText.Height);
  Info.Caption := 'Screenshots, boxes and other media are kept in one folder per type.  ' +
    'Choose how these folders are named: like the tabs of QuickPlay, like the media ' +
    'folders of ES-DE, or with your own names, and in which tab they are shown.' + #13#10#13#10 +
    'Populate (Media Panel Options) and the bundled tools use these names.  You can change them later ' +
    'with ''Utilities/Media Folders''.';

  Btn := TButton.Create(Self);
  Btn.Parent := TabMedia;
  Btn.Caption := '&Media Folders...';
  Btn.SetBounds(BtnMultiDir.Left, BtnMultiDir.Top, BtnMultiDir.Width, BtnMultiDir.Height);
  Btn.OnClick := BtnMediaClick;
end;

procedure TFrmWelcome.BtnMediaClick(Sender: TObject);
begin
  if MainFrm.SetMediaFolders(Self) then
    BtnNext.Click;
end;

{-----------------------------------------------------------------------------}

procedure TFrmWelcome.lblCompleteClick(Sender: TObject);
begin

end;

{-----------------------------------------------------------------------------}

procedure TFrmWelcome.BtnMultiDirClick(Sender: TObject);
var
  multi : TRecursiveFrm;
begin
  Multi := TRecursiveFrm.Create(Self);
  try

    // add into the QuickPlay folder that QP creates for a new installation
    // (data\quickplay), like the Multi-Directory Scan from the menu does
    // into the selected folder
    Multi.AddToDir := MainFrm.Settings.Paths.ROMsDir + 'quickplay\';
    if not DirectoryExists(Multi.AddToDir) then
      ForceDirectories(Multi.AddToDir);
    if Multi.ShowModal = mrOK then
      BtnNext.Click;
    
  finally
    FreeAndNil(Multi);
  end;
  
end;

{-----------------------------------------------------------------------------}

procedure TFrmWelcome.BtnEFindClick(Sender: TObject);
var
  EFind : TEmuFinder;
begin
    EFind := TEmuFinder.create(self);
    try
      If Efind.ShowModal = mrok then
        BtnNext.Click;
    finally
      FreeAndNil(Efind);
    end;
end;

{-----------------------------------------------------------------------------}

procedure TFrmWelcome.BtnEmuManClick(Sender: TObject);
var
  Emu : TFrmEmuDlg;
begin
    Emu := TFrmEmuDlg.create(self);
    try

      //put a copy of the emulist into a temporary list
      Emu.EmuCopy.Assign(MainFrm.EmuList);

      If Emu.ShowModal = mrOk then
      begin
        MainFrm.EmuList.CopyFrom(Emu.EmuCopy, MainFrm.Settings.AutoDelRoms);
        BtnNext.Click;
      end;

    finally
      FreeAndNil(Emu);
    end;
end;

{-----------------------------------------------------------------------------}

end.
