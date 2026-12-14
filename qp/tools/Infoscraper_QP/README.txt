INFOSCRAPER QP - fills the QuickPlay lists ROMData.dat and History.dat
=====================================================================
Sources: the gamelist.xml of ES-DE, LaunchBox (platform XMLs, e.g. written by Skraper, and the
LaunchBox metadata database) and/or ScreenScraper (www.screenscraper.fr).

INSTALLATION
  The folder is <QuickPlay>\tools\Infoscraper_QP\.
  Requirement: Python 3 (py or python in the PATH; tkinter for the window is part of the
  Python installer from python.org).
  The QuickPlay folder is found automatically (folder with dats\emulators.ini further up).
  Local paths are set in <QuickPlay>\tools\paths.ini, section [Paths]:
    ESDir=<ES-DE folder> (for the gamelist.xml), QPDir= only if QuickPlay is not found.
    LaunchBoxDir=<LaunchBox folder> (or its Data\Platforms folder) for the platform XMLs,
    e.g. written by Skraper in LaunchBox mode. A Windows shortcut (.lnk) does not work here.
  The systems come from the central table <QuickPlay>\tools\system_mapping.csv (shared by all
  tools). systems_for_softlinks.txt is searched in the Softlinks_QP_ES folder next to this one.

FROM QUICKPLAY (Tools tab) - THE WINDOW
  Tool: path tools\Infoscraper_QP\infoscraper_tool.bat, Supports Parameters on,
  parameter: "%ROMDATA%".
  Select a list in QuickPlay and start the tool. The window infoscraper_gui.py opens:

  Tab "Scraping"
    System     data folder, QP system, ES name, ScreenScraper ID, set, gamelist.xml,
               LaunchBox platform XML
    Settings   Source: local files only / local files + ScreenScraper / ScreenScraper only
               (default: local files only; saved when the window closes. Without local
               data in the work folder it is prepared again before scraping). History folder (found by name, similar
               names to choose, or a new folder) and what to do with an existing
               History.dat: merge or new. The hint above the history folder: grey = exact
               name or chosen by hand, orange = found by the ROM path or a new folder,
               red = no exact match / several folders / results that were not copied back.
               "Rename folder..." gives a NEW history folder another name (an existing one
               is not renamed - it is assigned to the system in QuickPlay).
               "Choose folder..." takes any folder below QP\history, e.g. an old Good set
               folder like GoodGEN_300_GM_V1. "Only games without an entry in the History.dat":
               all other games are not asked at ScreenScraper and keep their History.dat
               entry (only with merge; saved when closing). The local files (gamelist.xml,
               LaunchBox XML and database) still fill their EMPTY ROMData fields (e.g. year).
    1. Scrape                prepares the work folder (as infoscraper_qp.py, see below, next to
                             this script) when there is none yet or the history folder / the
                             History.dat mode changed - if it has results that were not copied
                             back, only after asking - and runs fill_quickplay.py there
    2. Copy back             like copy_back.bat: QuickPlay must be closed, files that differ
                             are backed up to Backup_<time> in the work folder first
    "Changes" shows how many lines of the ROMData.dat and how many entries of the
    History.dat differ from QuickPlay - after scraping and before copying back.
  Tab "Systems"
    Edit the central table tools\system_mapping.csv: QP system, ES name, SS ID, ScreenScraper
    name, LaunchBox platform, note. Other tools (softlinks, ES-DE start, system images) use the
    same table. "Current system"
    jumps to the row of the selected list (or adds one). "Choose from ScreenScraper list..."
    fetches the system list of ScreenScraper once (ss_systems.json) and takes the ID.
    "Save table" writes the CSV (close it in Excel first).
  Tab "Login"
    ScreenScraper user / password and DevID / DevPassword. Saved in infoscraper.ini in this
    folder and written into fill_quickplay.py of every work folder. "Test login" asks
    ScreenScraper. Do not pass infoscraper.ini on.

WITHOUT WINDOW (console, as before)
  infoscraper_console.bat "%ROMDATA%"   one list: creates the work folder and opens it in Explorer
  infoscraper_test.bat / infoscraper_run.bat for the whole list systems_for_infoscraper.txt:
  1. Enter the systems in systems_for_infoscraper.txt (one folder per line, relative to QP\data,
     e.g.  Console\1990 - Philips CD-I). If the list is empty, systems_for_softlinks.txt is used.
  2. infoscraper_test.bat   -> shows what would happen (changes nothing)
  3. infoscraper_run.bat    -> creates one work folder per entry (with its own copy_back.bat)
  4. start fill_quickplay.py in each work folder
  5. close QuickPlay, start copy_back.bat in the work folder
  Work folders created on the console can be opened in the window as well (same list).

LAUNCHBOX (local source, e.g. from Skraper)
  The tool looks through all XMLs in LaunchBox\Data\Platforms (not *.backup.xml) and takes the
  one with the most games of the list, compared by the ROM file name without extension
  (so "38 Ambush Alley.bat" matches "38 Ambush Alley.zip"). No name mapping is needed.
  "Local files" = gamelist.xml first, launchbox.xml fills empty fields and the games the
  gamelist.xml does not know. Used: Title, Notes, Developer, Publisher, Genre, ReleaseDate,
  MaxPlayers, rating (StarRatingFloat / CommunityStarRating, 0-5 stars).
  Games that are only in the LaunchBox XML but not in the list are not added to the History.dat.
  LaunchBox database (LaunchBox\Metadata\LaunchBox.Metadata.db, read only): when the work folder
  is prepared, the games of the platform are read from it (launchbox_db.json). It fills empty
  fields - above all year and players, which Skraper does not write - and gives a line for games
  no other source knows. Matched by the DatabaseID of the LaunchBox XML (only there when LaunchBox
  itself matched the game, Skraper does not write it), otherwise by title (LaunchBox XML,
  ROMData.dat, ROM name). The platform comes from the LaunchBox XML, or - if there is none for
  the list - from the column LB_platform of the central table; it is also found by the
  alternative names of the database.
  (fill_quickplay.py also has SS_FILL_MISSING_YEAR: games that still have no year are asked
  at ScreenScraper. The window leaves it off, the LaunchBox database gives the years.)

WHAT IS IN THE WORK FOLDER  (name = last part of the list entry)
  fill_quickplay.py   copy of the template, adjusted:
                           SS_SYSTEM_ID   from the central table system_mapping.csv
                           SOURCE_MODE    window: the chosen source; console: xml_then_screenscraper
                                          (if there is a gamelist.xml), else screenscraper
                           HISTORY_MODE   merge or rebuild (depending on the answer, see below)
                           SS_USER ... SS_DEVPASSWORD  from infoscraper.ini (if filled in there)
                         All other settings come unchanged from the template.
  gamelist.xml           from ES-DE (ES-DE\gamelists\<es name>\ or the ROM folder, the newer one wins)
  launchbox.xml          copy of the LaunchBox platform XML (if found)
  launchbox_db.json      year, players ... from the LaunchBox database (if found)
  ROMData.dat            copy from QP\data\<entry>
  History.dat            copy of the existing History.dat (only with "merge")
  copy_back.bat          copies ROMData.dat and History.dat of this system back to QuickPlay
  _info.txt              where the files are copied back to later
  _work.json             the same for the window
  ss_cache.json          remembered answers of ScreenScraper (a second run does not ask again)
  If a work folder is created again, existing files are backed up to _before_<time>.

NAME SEARCH
  If ScreenScraper finds nothing by file name / checksum, it searches by name: first the title
  of the ROMData.dat, then the file name (helps with MAME short names like "blckjack").

HOW THE SYSTEM NAME IS FOUND
  First game line of the ROMData.dat -> emulator -> emulators.ini (system=) = QP system.
  Row of the central table tools\system_mapping.csv with this QP system (letter case, spaces
  and punctuation do not matter), otherwise by the ES short name (e.g. cdimono1), otherwise a
  row whose name is the QP name with the manufacturer in front ("Action Max" ->
  "Worlds of Wonder Action Max"). From the row: ES name, SS ID, LaunchBox platform.

HISTORY FOLDER (QP\history\...)
  1. The same name as "<set> <QP system name>", the list entry, its last part, the QP system name
     or the name without the year, and the folder contains a History.dat -> "name matches", used without asking.
  2. Otherwise by the ROM path: going up from the ROM folder, the first folder whose name contains
     a word of systems.dat ("CD", "Game", "Games" do not count) is the set folder; if there is
     none, the first folder whose first word is the beginning of a history folder.
     - The system name of systems.dat is in it (e.g. "No-Intro Sega Genesis (20260221)"):
       the history folder must start with its first word ("No-Intro") and end with the system
       ("No-Intro Sega Genesis 32X" does not fit "Sega Genesis").
     - No system name in it (e.g. "GoodGen 3.0 Goodmerged"): the history folder must start with
       its first word ("GoodGen" -> "GoodGEN_300_GM_V1"); if several fit, the next word is added;
       if still several fit, those that end with the system.
     Dates in brackets and version numbers like 3.0 are ignored.
  3. Otherwise a folder whose name ends with the system name (e.g. "Redump Philips CDI" for
     "Philips CD-i"), not of another set and not of a longer system of systems.dat.
     One match: question Y/N. Several: choose by number.
     Folders with other names (e.g. old GoodTools folders like GoodGEN_300_GM_V1): window,
     "Choose folder..." next to the history folder.
     (In the window: preselected in the list "History folder" / to choose there.)
  4. Nothing found (or N): new folder named after the set folder up to the system name
     ("No-Intro Sega Genesis (20260221)" -> "No-Intro Sega Genesis"), else <set> <QP system name>. The set is read from the ROM path as for the softlinks
     (Good, No-Intro, TOSEC; also Redump). If no set is found, the folder is named after the system only.
  The new folder must then be assigned to the system once in QuickPlay.
  If a similar folder is not unique and no input is possible (e.g. Task Scheduler),
  the system is skipped so that no duplicate folders are created.

EXISTING HISTORY.DAT
  The console asks for each system:  [M]erge  [N]ew  [AM] always merge  [AN] always new
    merge : the existing History.dat is copied into the work folder, fill_quickplay only adds new entries
    new   : fill_quickplay builds the History.dat completely new (the old one is backed up when copying back)
  Without asking: infoscraper_run.bat --history merge   (or --history new)

COPYING BACK (copy_back.bat in the work folder, or "2. Copy back" in the window)
  - stops while QP.exe is running (otherwise QuickPlay overwrites the files when it closes)
  - copies ROMData.dat   -> QP\data\<entry>\ROMData.dat
  - copies History.dat   -> QP\history\<folder>\History.dat (the folder is created if needed)
  - files that already exist in the target and differ are backed up to Backup_<time> in the
    work folder first
  - files that are identical to the target (fill_quickplay has not run yet) are skipped

CENTRAL SYSTEM TABLE (tools\system_mapping.csv)
  Columns QP_name;ES_name;SS_ID;SS_name;LB_platform;Source. It contains all systems of the
  delivered systems.dat (QP names = ES-DE names, "manufacturer system") and a few more.
  ES_name: ES-DE short name (empty = no ES-DE counterpart). LB_platform: name of the platform in
  LaunchBox (there is no public platform ID in LaunchBox, the name is the key; several QP systems
  can share one platform, e.g. the arcade systems -> Arcade).
  Sources: ES-DE and Batocera EmulationStation source code (ScreenScraper mapping),
  Skyscraper platforms_idmap.csv, RomM (ScreenScraper platform list).
  "please check" in the column Source: only one source or an assumption. Systems without ID
  were not found in these sources - choose the ID in the window ("Choose from ScreenScraper
  list...") or look it up on screenscraper.fr. Non-game systems (Music, Video, ...) have no ID.
  If your QP system has another name, add a row for it (window: "Edit ID...").

UNDO
  Backups are in the work folder under Backup_<time>\ (ROMData.dat, History.dat).
  infoscraper_qp.py and the window only change files in the script folder; QuickPlay files are
  changed only by copying back.
