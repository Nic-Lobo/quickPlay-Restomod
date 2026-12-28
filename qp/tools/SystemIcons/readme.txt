System Icons
============

Folder icons for the QuickPlay list tree, made from the system icons of RetroArch.

get_system_icons.bat
  Takes the system pictures of a RetroArch icon set and saves them as
  <QuickPlay>\icons\<system>.ico (16, 24, 32, 48 pixels). A "-content" picture
  becomes <system> - content.ico. Then every folder below data gets the icon of
  its system (the system of its game list, else the system in the folder name):
  the first folder of a system the system icon, its subfolders the content icon.
  Folders with another icon are only changed if you answer Y.
  Close QuickPlay before, restart it afterwards.

  Source: SOURCE at the top of get_system_icons.py, or the parameter --source.
  RetroArch has several sets in <RetroArch>\assets, e.g.
    xmb\systematic\png     colour, the most systems
    xmb\retrosystem\png    colour, simple shapes
    ozone\png\icons        white: set COLOUR, e.g. COLOUR = (0x7D, 0x87, 0x94)
  Pictures with another name than the system: OTHER_ICONS in the script.

convert\png_to_ico.bat
  Converts all PNG files of a folder to .ico in the same way (see convert\readme.txt).

The icons in <QuickPlay>\icons can be assigned again any time with
icons\assign_icons.bat. License of the RetroArch icons: CC BY 4.0 (see icons\readme.txt).

Needs Python 3 with Pillow (pip install Pillow).
