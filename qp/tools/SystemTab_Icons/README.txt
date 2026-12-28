=====================================================================
  System Tab and Icons  -  README
=====================================================================

One window for the images, icons and information of the systems.
Start: system_tab_icons.bat, or from the Tools tab in QuickPlay.

  Get          makes the files in the folder
  Open folder  shows this folder: check, change, add or delete files
  Set          enters the files of the folder in QuickPlay

Get and Set ask before existing files or other entries are replaced
(No = only the missing ones). Before MediaPanelCfg.ini is changed it is
saved as MediaPanelCfg.ini.bak_<time>.
Afterwards restart QuickPlay. Do not press OK in the Media Panel options
before - that would save the old entries again.

The folders for Get can be changed; they are saved in tools\paths.ini
(SystemImagesDir, SystemIconsDir).

SYSTEM IMAGES
  Get   pictures of an ES-DE theme as PNG with a transparent background
        Default: <ESDir>\themes\linear-es-de\system\systemart (ESDir from
        tools\paths.ini). Names: ES name in dats\system_mapping.csv.
        A background colour instead: BACKGROUND in get_system_images.py
  Folder images\SysImages\<QP system>.png
  Set   system image of the system in the media panel

SYSTEM ICONS
  Get   icons of a RetroArch icon set as .ico (16, 24, 32, 48 pixels);
        a "-content" picture becomes <system> - content.ico
        Default: <RetroArch>\assets\xmb\systematic\png (RetroArch from
        dats\emulators.ini or the ES-DE folder). Other sets, e.g.
          xmb\retrosystem\png    colour, simple shapes
          ozone\png\icons        white: set COLOUR in get_system_icons.py,
                                 e.g. COLOUR = (0x7D, 0x87, 0x94)
        Icons with another name than the system: OTHER_ICONS there
  Folder icons\<QP system>.ico
  Set   each folder of the list tree gets the icon of its system, its
        subfolders the content icon (icons\assign_icons.py). Close
        QuickPlay before.
  License of the RetroArch icons: CC BY 4.0 (see icons\readme.txt)
  convert\png_to_ico.bat converts your own PNG files.

SYSTEM INFO
  Get   info table and introduction of the Wikipedia articles. Choose the
        language and the systems: those of your lists (the system comes
        from the emulators of the games, else from the name of the folder)
        or all in dats\systems.dat. An article that does not exist in the
        language is taken from the English Wikipedia.
        The first line is the name above the info table, or the QP system
        name if that is longer or the article has no table.
  Folder texts\<language>\<QP system>.txt here; the English texts come with
        QuickPlay. You can also write texts of your own.
  Set   Additional Information of the system in the media panel

  How the article is found: by the QP system name, then by the other names
  in dats\system_mapping.csv (LaunchBox, ScreenScraper) and
  dats\SystemAliases.ini, with the rules of the system detection (as in the
  Multi-Directory Scan): a name or an article that belongs to another
  system is not used, system names of your own are recognized.
  Wrong or no article: set another one in articles.txt, then Get again.

  LICENSE OF THE TEXTS
  From Wikipedia, CC BY-SA 4.0
  (https://creativecommons.org/licenses/by-sa/4.0/), shortened. The article
  is named at the end of each text; keep this line if you pass texts on.
  They are not covered by the BSD-3 license of QuickPlay, see
  texts\README.txt.

REQUIRES
  Python 3 with Pillow (pip install Pillow); ..\Infoscraper_QP
  Some Python versions report an expired certificate of Wikipedia. The tool
  then goes on without the certificate check and says so;
  "pip install certifi" avoids this.
