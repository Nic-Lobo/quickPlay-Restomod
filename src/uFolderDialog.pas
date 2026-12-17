unit uFolderDialog;

{ The modern Windows folder picker (the Explorer style 'Select Folder' dialog,
  IFileOpenDialog with FOS_PICKFOLDERS) in place of the old 'Browse for
  Folder' tree dialog (SHBrowseForFolder) that the JVCL components show.

  - ExecuteFolderDialog(jvBrowse) replaces jvBrowse.Execute: it takes the start
    folder and title from the JVCL dialog and puts the result back into its
    Directory property, so the calling code stays the same.
  - UseModernFolderDialogs(Form) makes the '...' button of every
    TJvDirectoryEdit on the form show the new dialog.  It's called for every
    form that becomes active (see TMainFrm), so new forms need nothing.

  File dialogs with a VCL style (dark mode): the style would show the old
  Windows XP dialog, half dark and half white.  ExecuteDialog and
  UseModernFileDialog (for TJvFilenameEdit, also done for every form that
  becomes active) show the modern one, as without a style.  ExecuteDialog does
  the same for the font dialog. }

interface

uses Classes, Windows, Dialogs, JvBrowseFolder, JvToolEdit;

//shows the folder picker; Directory is the start folder and, if the user
//pressed OK, the chosen folder.
function BrowseForFolder(var Directory : String; const Title : String = '') : Boolean;

//like Dlg.Execute, with the new dialog.
function ExecuteFolderDialog(Dlg : TJvBrowseForFolderDialog) : Boolean;

//the '...' buttons of all TJvDirectoryEdits owned by Owner show the new dialog,
//those of all TJvFilenameEdits the modern file dialog (see UseModernFileDialog).
procedure UseModernFolderDialogs(Owner : TComponent);

//like Dlg.Execute (open, save and font dialogs), never half painted by a VCL
//style.
function ExecuteDialog(Dlg : TCommonDialog; ParentWnd : HWND = 0) : Boolean;

//the same for the '...' button of a TJvFilenameEdit.
procedure UseModernFileDialog(Edit : TJvFilenameEdit);

implementation

uses SysUtils, Controls, uStyle;

type
  //sits on a TJvDirectoryEdit and shows the new dialog from its
  //OnBeforeDialog event (cancelling the JVCL one).
  TJFolderEditHook = class(TComponent)
  private
    _Edit : TJvDirectoryEdit;
    _OldBefore : TExecOpenDialogEvent;
  public
    procedure BeforeDialog(Sender : TObject; var AName : string; var AAction : Boolean);
  end;

  //sits on a TJvFilenameEdit: no style for dialogs while its dialog is open.
  TJFileEditHook = class(TComponent)
  private
    _Edit : TJvFilenameEdit;
    _OldBefore : TExecOpenDialogEvent;
    _OldAfter : TExecOpenDialogEvent;
    _Waiting : Boolean;  //the dialog is open, OnAfterDialog is ours
  public
    procedure BeforeDialog(Sender : TObject; var AName : string; var AAction : Boolean);
    procedure AfterDialog(Sender : TObject; var AName : string; var AAction : Boolean);
  end;

{-----------------------------------------------------------------------------}

function BrowseForFolder(var Directory : String; const Title : String = '') : Boolean;
var
  Dlg : TFileOpenDialog;
  Start : String;
begin
  Result := False;
  Dlg := TFileOpenDialog.Create(nil);
  try
    Dlg.Options := [fdoPickFolders, fdoPathMustExist, fdoForceFileSystem];
    if Title <> '' then
      Dlg.Title := Title;

    //start in the given folder, or the nearest one that still exists
    Start := ExcludeTrailingPathDelimiter(Trim(Directory));
    while (Start <> '') and not DirectoryExists(Start) do
    begin
      if ExtractFileDir(Start) = Start then
        Start := ''
      else
        Start := ExtractFileDir(Start);
    end;
    if Start <> '' then
    begin
      Dlg.DefaultFolder := Start;
      Dlg.FileName := Start;
    end;

    if Dlg.Execute then
    begin
      Directory := Dlg.FileName;
      Result := Directory <> '';
    end;
  finally
    FreeAndNil(Dlg);
  end;
end;

{-----------------------------------------------------------------------------}

function ExecuteFolderDialog(Dlg : TJvBrowseForFolderDialog) : Boolean;
var
  Dir, Title : String;
begin
  Dir := Dlg.Directory;
  Title := Dlg.Title;
  if Title = '' then
    Title := Dlg.StatusText;
  Result := BrowseForFolder(Dir, Title);
  if Result then
    Dlg.Directory := Dir;
end;

{-----------------------------------------------------------------------------}

procedure TJFolderEditHook.BeforeDialog(Sender : TObject; var AName : string; var AAction : Boolean);
var
  Dir : String;
  Ok : Boolean;
begin
  //the form's own OnBeforeDialog first, it may change the start folder or cancel
  if Assigned(_OldBefore) then
    _OldBefore(Sender, AName, AAction);
  if not AAction then
    Exit;
  //the JVCL dialog must not come up as well
  AAction := False;

  Dir := AName;
  if Dir = '' then
    Dir := _Edit.InitialDir;

  Ok := BrowseForFolder(Dir, _Edit.DialogText);
  if _Edit.CanFocus then
    _Edit.SetFocus;

  //what JVCL does after its dialog: OnAfterDialog, then take the folder
  if Assigned(_Edit.OnAfterDialog) then
    _Edit.OnAfterDialog(_Edit, Dir, Ok);
  if Ok then
  begin
    _Edit.Text := Dir;
    if DirectoryExists(Dir) then
      _Edit.InitialDir := Dir;
  end;
end;

{-----------------------------------------------------------------------------}

function ExecuteDialog(Dlg : TCommonDialog; ParentWnd : HWND = 0) : Boolean;
begin
  SuspendStyledDialogs();
  try
    if ParentWnd <> 0 then
      Result := Dlg.Execute(ParentWnd)
    else
      Result := Dlg.Execute;
  finally
    ResumeStyledDialogs();
  end;
end;

{-----------------------------------------------------------------------------}

procedure TJFileEditHook.BeforeDialog(Sender : TObject; var AName : string; var AAction : Boolean);
begin
  //the form's own OnBeforeDialog first, it may cancel
  if Assigned(_OldBefore) then
    _OldBefore(Sender, AName, AAction);
  if not AAction then
    Exit;

  //JVCL always calls OnAfterDialog when the dialog is closed, also with Cancel.
  //(taken over only now: some forms set their event late, in OnShow)
  if not _Waiting then
  begin
    _OldAfter := _Edit.OnAfterDialog;
    _Edit.OnAfterDialog := AfterDialog;
    _Waiting := True;
  end;
  SuspendStyledDialogs();
end;

procedure TJFileEditHook.AfterDialog(Sender : TObject; var AName : string; var AAction : Boolean);
begin
  ResumeStyledDialogs();
  _Edit.OnAfterDialog := _OldAfter;
  _Waiting := False;
  if Assigned(_OldAfter) then
    _OldAfter(Sender, AName, AAction);
end;

{-----------------------------------------------------------------------------}

procedure UseModernFileDialog(Edit : TJvFilenameEdit);
var
  Hook : TJFileEditHook;
begin
  //without a style it is the modern dialog anyway
  if not StyleActive then
    Exit;
  //already done?
  if Assigned(Edit.OnBeforeDialog) and
     (TObject(TMethod(Edit.OnBeforeDialog).Data) is TJFileEditHook) then
    Exit;

  Hook := TJFileEditHook.Create(Edit); //freed with the edit
  Hook._Edit := Edit;
  Hook._OldBefore := Edit.OnBeforeDialog;
  Edit.OnBeforeDialog := Hook.BeforeDialog;
end;

{-----------------------------------------------------------------------------}

procedure UseModernFolderDialogs(Owner : TComponent);
var
  i : Integer;
  Edit : TJvDirectoryEdit;
  Hook : TJFolderEditHook;
begin
  if Owner = nil then
    Exit;
  for i := 0 to Owner.ComponentCount-1 do
    if Owner.Components[i] is TJvDirectoryEdit then
    begin
      Edit := TJvDirectoryEdit(Owner.Components[i]);
      //already done?
      if Assigned(Edit.OnBeforeDialog) and
         (TObject(TMethod(Edit.OnBeforeDialog).Data) is TJFolderEditHook) then
        Continue;

      Hook := TJFolderEditHook.Create(Edit); //freed with the edit
      Hook._Edit := Edit;
      Hook._OldBefore := Edit.OnBeforeDialog;
      Edit.OnBeforeDialog := Hook.BeforeDialog;
    end
    else if Owner.Components[i] is TJvFilenameEdit then
      UseModernFileDialog(TJvFilenameEdit(Owner.Components[i]));
end;

end.
