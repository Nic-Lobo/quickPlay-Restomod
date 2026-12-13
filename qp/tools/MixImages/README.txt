MixImages - mix images for QuickPlay
====================================

Puts the screenshot, the box and the cartridge (or CD) of a game into one
1280x960 picture, e.g. for a "MixImages" tab in the media panel.

Folders (the media folder of a system, e.g. <MediaDir>\<System>\<Set>):
    snaps\        screenshots (required)
    boxes\        boxes / covers       (optional, same file name as the snap)
    carts\        cartridges / discs   (optional, same file name as the snap)
    mix3images\   the results (existing pictures are overwritten)

Needs Python 3 with Pillow:  pip install Pillow
(tkinter for the editor window comes with the Python installer from python.org)


Layout editor (create_miximages.bat -> miximages_gui.py)
--------------------------------------------------------
As QuickPlay tool (Tools tab): path tools\MixImages\create_miximages.bat,
"Supports Parameters" on, parameters:
    "%MEDIADIR:Screenshots%" "%SYSTEM%"
Select a game of the system and start the tool. The editor shows the mix image
of a game; with < and > you page through the games of the folder.

* Click an element (screenshot frame, box, cartridge) and drag it to move it;
  drag one of the white handles to change its size. Arrow keys move it by
  1 px (Shift: 10 px), Ctrl+arrow keys change its size. The fields X1/Y1/X2/Y2
  show the exact position.
* "Drawing order": which element lies in front.
* Options: box type (cart = cartridge boxes, cd = CD covers), rotating of
  landscape boxes and cartridges, aspect ratio of the screenshot, frame.
  "Keep aspect ratio" of box and cartridge: both = fit into the area,
  only horizontally = fill the width, only vertically = fill the height,
  none = stretch to the area. Box and cartridge never reach out of their
  area (if needed they are squeezed in the other direction).
* CD & shadow: landscape CD covers (spines are cut off automatically; keep the
  aspect ratio or squeeze them, e.g. to 1.0 = square) and the shadow.
  With box type cd, landscape covers have their own areas: the editor shows
  and changes them whenever the game shown has a landscape cover.
* "Save for this system" keeps the layout for this system only, "Save as
  default" for all systems without their own layout. "Use default" removes
  the system's own layout. Presets are named layouts to load for other systems.
* "Generate all" creates the mix images of all games in the folder.

The system name decides which layout is used. Without "%SYSTEM%" it is taken
from the folder (<MediaDir>\<System>\... with MediaDir from ..\paths.ini,
otherwise the folder above the media folder); "Change system..." corrects it.


Without window (create_miximages_nogui.bat -> miximages.py)
-----------------------------------------------------------
    create_miximages_nogui.bat "<screenshot folder>" ["<system>"]
    python miximages.py "<media folder>" [--system "<system>"]
Uses the layout saved in miximages.ini (the system's own, otherwise the default).


miximages.ini
-------------
Created by the editor in this folder. Sections [Default], [System: <name>] and
[Preset: <name>]; each holds the complete layout. Without the file the
built-in default layout is used.
