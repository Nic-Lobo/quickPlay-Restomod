MixImages - mix images for QuickPlay
====================================

Puts the screenshot, the box (2D or 3D), the cartridge (or CD) and the marquee
(logo) of a game into one 1280x960 picture, e.g. for a "MixImages" tab in the media panel.

Folders (the media folder of a system, e.g. <MediaDir>\<System>\<Set>):
    media type     e.g.
    ScreenShots    snaps\       screenshots (required)
    Box            boxes\       boxes / covers     (optional, same file name)
    3DBoxes        3dboxes\     3D boxes           (optional, same file name)
    Cart           carts\       cartridges / discs (optional, same file name)
    Marquees       marquees\    marquees / logos   (optional, same file name)
    MixImages      miximages\   the results (existing pictures are overwritten)

The names of the folders are the ones set in QuickPlay: Utilities -> Media Folders
(dats\MediaFolders.ini: [CurrentMediaFolders] media type = folder). The tool finds QuickPlay in the folders above it, else with QPDir
in ..\paths.ini.

Another frontend can create mix images too, e.g. ES-DE in miximages. If its folder
is linked to the one of this tool, it can overwrite the pictures: remove the tick
at "Link" of MixImages in the same window then.

Needs Python 3 with Pillow:  pip install Pillow
(tkinter for the editor window comes with the Python installer from python.org)


Layout editor (create_miximages.bat -> miximages_gui.py)
--------------------------------------------------------
As QuickPlay tool (Tools tab): path tools\MixImages\create_miximages.bat,
"Supports Parameters" on, parameters:
    "%MEDIADIR:Screenshots%" "%SYSTEM%"
Select a game of the system and start the tool. The editor shows the mix image
of a game; with < and > you page through the games of the folder.

* Click an element (screenshot frame, box, cartridge, marquee) and drag it to move it;
  drag one of the white handles to change its size. Arrow keys move it by
  1 px (Shift: 10 px), Ctrl+arrow keys change its size. The fields X1/Y1/X2/Y2
  show the exact position.
* "Drawing order": which element lies in front.
* "Center horizontally" moves all elements together, so that the visible ones of the
  shown game have the same distance to the left and right edge of the mix image.
* "use 3D box" (Layout tab): the 3D box in the same area. Games without a 3D box
  get the normal one. Marquee "show": the logo at the top right of its area.
  Transparent borders of 3D boxes and marquees are cut off.
  Box and cartridge sit centred at the bottom of their area.
* Options: aspect ratio and frame of the screenshot, how box and cartridge fit into
  their area, shadow.
    Keep aspect      as big as possible with the same aspect ratio
    Stretch width    the same, but always as wide as the area
    Stretch height   the same, but always as high as the area
    Stretch all      fill the whole area
  3D boxes and marquees always keep their aspect ratio.
  Marquee outline: a line in the lightened colour of the frame around the marquee,
  for all marquees or only for those that are dark or have dark parts.
* Box, cartridge and marquee always use the same area, whatever the image looks like.
* Landscape boxes: without "Special settings for landscape boxes" they are shown
  like the others. With it they (2D and 3D) are rotated to the left or to the right
  (3D boxes: usually to the right, so that the spine is on the left), or not.
  2D boxes that are not rotated are covers (e.g. CD): they keep their aspect ratio
  or are brought to a fixed format (e.g. 1.00 = square), and scanned spines can be
  cut off. This overrides the setting in Options.
* "Save for this system" keeps the layout for this system only, "Save as
  default" for all systems without their own layout. "Delete system layout"
  removes the system's own layout, it uses the default again.
* Presets: "Standard 3D + marquee" and "Standard 2D" are always there, then come
  your own ones ("Save as...") and the layouts of all saved systems. To copy a
  layout, load e.g. "System: Sega Genesis" and use "Save for this system".
* "Generate all" creates the mix images of all games in the folder.

The system decides which layout is used. With "%SYSTEM%" it is the system of the
selected game (of its emulator in the list), e.g. Arcade NonMame. "Generate all"
uses this layout for the whole media folder. Without "%SYSTEM%" it is detected
from the folder names (<System>\<Set> or only <System>, e.g. atari7800 of ES-DE)
with the rules of the Multi-Directory Scan (dats\SystemAliases.ini, needs the
tool Infoscraper_QP).


Without window (create_miximages_nogui.bat -> miximages.py)
-----------------------------------------------------------
    create_miximages_nogui.bat "<screenshot folder>" ["<system>"]
    python miximages.py "<media folder>" [--system "<system>"]
                        [--output "<folder>"] [--ask]
Uses the layout saved in miximages.ini (the system's own, otherwise the default).


miximages.ini
-------------
Created by the editor in this folder. Sections [Default], [System: <name>] and
[Preset: <name>]; each holds the complete layout. Without the file the
built-in default layout is used. Layouts of older versions give
the same pictures as before: 3D box, marquee and its outline are off, the special
settings for landscape boxes on.
