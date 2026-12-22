=====================================================================
  Get System Images  -  README
=====================================================================

Takes the system pictures of an ES-DE theme, converts them to PNG with a
transparent background and enters them as system image (SysImage) of
each system in the QuickPlay media panel.
A background colour instead: BACKGROUND at the top of get_system_images.py,
e.g. BACKGROUND = (0xC8, 0xC8, 0xC8) for grey.

  Source : <ESDir>\themes\linear-es-de\system\systemart\<es name>.webp
           (also <ESDir>\ES-DE\themes\...; ESDir from tools\paths.ini)
  Names  : QP system -> ES short name from the central table dats\system_mapping.csv
  Target : <QuickPlay>\images\SysImages\<QP system>.png (folder is created)
  Config : <QuickPlay>\dats\MediaPanelCfg.ini, [<system>-CFG] SysImage=<file>
           (backup first: MediaPanelCfg.ini.bak_<time>)

Only systems in dats\systems.dat are used. Systems that already have
another existing system image are only changed if you answer Y.

FROM QUICKPLAY (Tools tab)
  Tool: path tools\SystemImages\get_system_images.bat, no parameters.
  Afterwards restart QuickPlay to see the images. Until then do not press
  OK in the Media Panel options - that would save the old entries again.

OTHER THEME
  get_system_images.bat --theme <theme folder name>
  (the theme must have the folder system\systemart)

REQUIRES
  Python 3 with Pillow:  pip install Pillow
