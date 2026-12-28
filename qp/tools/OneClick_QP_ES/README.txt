=====================================================================
  1 Click QP to ES  -  README
=====================================================================

Purpose: sets up a new QuickPlay from an existing ES-DE installation:
emulators, lists, game info and media panel. Nothing is copied or
linked, QuickPlay uses the folders of ES-DE. ES-DE is only read.

WARNING: QuickPlay starts from scratch. The folders data, dats and
history are replaced. The old ones go to backup\OneClick_<time>.
The tool asks before it changes anything.

BEFORE THE FIRST START
  tools\paths.ini, section [Paths]:  ESDir=<ES-DE folder>
  RetroArch is looked for in <ESDir>\Emulators; if it is not there, the
  tool asks for it.

START
  oneclick_tool.bat, or the entry in the Tools tab of QuickPlay
  (QuickPlay is closed and started again).

WHAT IT DOES (the same rules as in QuickPlay)
  Emulators     RetroArch entries of EFind\*.ini, as "Select recommended"
                in the Emulator Finder
  Lists         data\quickplay\<System>, one for each ROM folder with
                games, with folder mirror. System: dats\system_mapping.csv,
                dats\SystemAliases.ini, names in dats\systems.dat.
                File types: dats\SystemFileExts.ini.
                A second folder of a system gets the number (2).
  Media folders the names of ES-DE in dats\MediaFolders.ini
  Media panel   the tabs of mediapanel_template.ini for every system, with
                the media folders that exist, and the tab Info. Tabs in
                [TabsOff] of the template (Marquees) are not enabled.
  Game info     Infoscraper QP for every list, only with local files
                (gamelist.xml, LaunchBox if LaunchBoxDir is set)
  Icons         icons\assign_icons.py gives each list the icon of its system
  System images images\SysImages\<System>.png from the ES-DE theme
                linear-es-de (as Get System Images), only for the systems
                that get a list. Pictures that are already there stay.
                Needs Pillow (pip install Pillow), else they are skipped.
  System info   the texts of tools\SystemInfo\texts\en (Get System Info) as
                Additional Information, only for the systems that get a
                list. No internet needed; a missing text is reported.
  Arcade (MAME) Emulator: the RetroArch core that ES-DE uses - the one chosen
                in ES-DE (gamelist.xml), else the launch command in
                ROMs\mame\systeminfo.txt. EFind needs an entry for it.
                Names: from the gamelist.xml instead of the ROM names.

NOT DONE, BUT REPORTED
  - ROM folders without a QuickPlay system
  - subfolders of the ROM folders
  - systems without a RetroArch entry, cores that are not installed

UNDO
  Close QuickPlay, delete data, dats and history, and move the three
  folders from backup\OneClick_<time> back.
  If the tool fails, it puts them back itself.

FILES
  oneclick_qp_es.py         the tool
  mediapanel_template.ini   tabs of the media panel
  oneclick.log              log of the last run
  The tool also needs tools\Infoscraper_QP, tools\SystemImages,
  tools\SystemInfo and icons\assign_icons.py.
