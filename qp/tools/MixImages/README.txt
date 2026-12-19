MixImages - mix images for QuickPlay
====================================

Puts the screenshot, the box and the cartridge (or CD) of a game into one
1280x960 picture, e.g. for a "MixImages" tab in the media panel.

Folders (the media folder of a system, e.g. <MediaDir>\<System>\<Set>):
    snaps\        screenshots (required)
    boxes\        boxes / covers       (optional, same file name as the snap)
    carts\        cartridges / discs   (optional, same file name as the snap)
    miximages\    the results (existing pictures are overwritten)
snaps, boxes and carts are examples: the names are the ones set in QuickPlay with
Utilities -> Media Folders (screenshots, covers, physicalmedia).

Output folder: miximages, or your own name: editor, "Output folder" -> Change...
(for all systems, saved in miximages.ini as [Output] folder=<name>).
ES-DE creates pictures in its own miximages folder. Softlinks does not link it as
long as miximages is empty in Utilities -> Media Folders. If you enter the output
folder there, ES-DE can overwrite the pictures of this tool; the tool warns you.
To show the results: enter MixImages=<output folder> in the Media Panel Options,
page "Populate settings". To check them with Missing Media:
ExtraFolders=<output folder> in <QuickPlay>\dats\MediaFolders.ini.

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
* Options: rotating of landscape boxes and cartridges, how box and cartridge
  keep their aspect ratio, aspect ratio of the screenshot, frame.
  "Keep aspect ratio" of box and cartridge: both = fit into the area,
  only horizontally = fill the width, only vertically = fill the height,
  none = stretch to the area. Box and cartridge never reach out of their
  area (if needed they are squeezed in the other direction).
* Box and cartridge always use the same area, whatever the image looks like.
* Covers & shadow: landscape boxes that are not rotated are landscape covers
  (e.g. CD). Scanned spines are cut off automatically, and the cover keeps its
  aspect ratio or is brought to a fixed format (e.g. 1.00 = square). This
  overrides "Box: keep aspect ratio". Below: the shadow.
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
                        [--output "<folder>"] [--ask]
Uses the layout saved in miximages.ini (the system's own, otherwise the default).


miximages.ini
-------------
Created by the editor in this folder. Sections [Default], [System: <name>] and
[Preset: <name>]; each holds the complete layout. Without the file the
built-in default layout is used.
