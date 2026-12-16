unit uPngAlpha;

{ PNGs with transparency.

  GraphicEx registers its own PNG class, which turns the image into a plain
  bitmap: transparent parts become black.  Delphi's TPngImage keeps the alpha
  channel, so a TImage shows the background behind it.

  At start-up this unit makes TPicture load '.png' with TPngImage instead of
  GraphicEx (this covers Picture.LoadFromFile everywhere: screenshots, system
  images, thumbnails).  Images inside zip files are loaded from a stream; for
  those IsPngStream tells the image viewer to use TPngImage too. }

interface

uses Classes;

//True if the stream (from its current position) holds a PNG.  The position
//is left unchanged.
function IsPngStream(Stream : TStream) : Boolean;

//A picture in the QuickPlay folder: Name.png if there is one (may be
//transparent), else Name.jpg.
function AppImageFile(const AppDir, Name : String) : String;

//The image shown when a media tab finds nothing: noimagefound.png or .jpg.
function NoImageFile(const AppDir : String) : String;

implementation

uses SysUtils, Graphics, pngimage, GraphicEx;

const
  PngSignature : array[0..7] of Byte = ($89, $50, $4E, $47, $0D, $0A, $1A, $0A);

{-----------------------------------------------------------------------------}

function IsPngStream(Stream : TStream) : Boolean;
var
  Head : array[0..7] of Byte;
  Pos : Int64;
  i : Integer;
begin
  Result := False;
  if Stream = nil then
    Exit;
  Pos := Stream.Position;
  try
    if Stream.Read(Head, SizeOf(Head)) <> SizeOf(Head) then
      Exit;
    for i := 0 to High(Head) do
      if Head[i] <> PngSignature[i] then
        Exit;
    Result := True;
  finally
    Stream.Position := Pos;
  end;
end;

{-----------------------------------------------------------------------------}

function AppImageFile(const AppDir, Name : String) : String;
begin
  Result := IncludeTrailingPathDelimiter(AppDir) + Name + '.png';
  if not FileExists(Result) then
    Result := IncludeTrailingPathDelimiter(AppDir) + Name + '.jpg';
end;

{-----------------------------------------------------------------------------}

function NoImageFile(const AppDir : String) : String;
begin
  Result := AppImageFile(AppDir, 'noimagefound');
end;

{-----------------------------------------------------------------------------}

initialization
  //GraphicEx is initialised before this unit (it's in our uses), so its PNG
  //class is registered by now: take it out and make TPngImage the PNG loader.
  TPicture.UnregisterGraphicClass(TPNGGraphic);
  TPicture.RegisterFileFormat('png', 'Portable Network Graphics', TPngImage);

end.
