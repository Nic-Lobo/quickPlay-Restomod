PNG to ICO
==========

Converts all PNG files of a folder to icons for QuickPlay, the same way as
get_system_icons.py in the folder above (which it needs): square, 16, 24, 32 and
48 pixels, 32 bit with transparency.

Use
  - copy the PNG files into this folder and start png_to_ico.bat, or
  - drop another folder onto png_to_ico.bat.
  Each <name>.png becomes <name>.ico in the same folder (an existing one is replaced).
  For QuickPlay copy the icons to <QuickPlay>\icons; name them like the system
  (e.g. "Atari 800.ico") so that assign_icons.bat finds them.

One colour instead of the colours of the pictures (e.g. for white icons):
  COLOUR at the top of png_to_ico.py, e.g. COLOUR = (0x7D, 0x87, 0x94).

Needs Python 3 with Pillow (pip install Pillow).
