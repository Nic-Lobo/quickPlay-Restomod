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
  The system comes from the emulators of the list; ES name, ScreenScraper ID and LaunchBox platform
  come from the central table <QuickPlay>\dats\system_mapping.csv (shared by all tools).

FROM QUICKPLAY (Tools tab) - THE WINDOW
  Tool: path tools\Infoscraper_QP\infoscraper_tool.bat, Supports Parameters on,
  parameter format: "%ROMDATA%"  (the list selected in QuickPlay; no game has to be selected).
  The system comes from the emulators of the list (dats\emulators.ini). The older format
  "%ROMDATA%" "%SYSTEM%" still works, but needs a selected game.
  Select a list in QuickPlay and start the tool. The window infoscraper_gui.py opens; for a
  folder without games it starts with the tab "Multi scan":

  Tab "Scraping"
    System     data folder, QP system, ES name, ScreenScraper ID, set, gamelist.xml,
               LaunchBox platform XML
    Settings   Source: local files only / local files + ScreenScraper / ScreenScraper only
               (default: local files only; saved when the window closes).
               "Local files": tick which ones are used - ES gamelist.xml, LaunchBox XML,
               LaunchBox database. Each one only fills what the ones before it do not have;
               to get the texts of LaunchBox, untick ES. With "ScreenScraper only" the
               LaunchBox database can still fill gaps. History folder (found by
               name or by system and set, or a new folder) and what to do with an existing
               History.dat: merge or new (see EXISTING HISTORY.DAT). The hint above the history folder: grey = exact
               name or chosen by hand, orange = found by system and set or a new folder,
               red = several folders / results that were not copied back.
               "Rename folder..." gives a NEW history folder another name (an existing one
               is not renamed - it is assigned to the system in QuickPlay).
               "Choose folder..." takes any folder below QP\history, e.g. an old Good set
               folder like GoodGEN_300_GM_V1. "Only games without an entry in the History.dat":
               all other games are not asked at ScreenScraper and keep their History.dat
               entry (only with merge; saved when closing). The local files (gamelist.xml,
               LaunchBox XML and database) still fill their EMPTY ROMData fields (e.g. year).
    1. Scrape                prepares the work folder (as infoscraper_qp.py, see below, next to
                             this script) with the current files of QuickPlay, ES and LaunchBox
                             and runs fill_quickplay.py there. Asks first if there are results
                             that were not copied back and the history folder or the
                             History.dat mode changed
    2. Copy back             like copy_back.bat; a running QuickPlay is closed first and
                             started again afterwards (as in ThemeSwitcher). Files that differ
                             are backed up to Backup_<time> in the work folder first
    "Changes" shows how many lines of the ROMData.dat and how many entries of the
    History.dat differ from QuickPlay (changed, new) - after scraping and before copying back.
  Tab "Multi scan"   (infoscraper_multi.py)
    The same steps for several lists one after the other.
    Ticks      Tree of all lists as in QuickPlay, click on the column "Scan" (or press Space).
               At the first start all lists of level 2 are ticked (level 1 = Arcade, Console ...).
               "Tick only this level" ticks the lists of another level. The ticks and the decisions
               below are saved in multi_scan.json.
    Colours    red = still open, orange = please check, green = scraped / copied back.
               Scraping starts when no ticked list is red - settle it below the tree or untick it:
               - no history folder: "Choose folder..." or "Create a new history folder" (also for
                 several selected lists at once, Ctrl / Shift)
               - several systems in one list: choose one, "Use this system"
               - no local data: other source
    1. Scrape ticked lists       Runs without questions. A list that fails does not stop the others;
               if ScreenScraper refuses further queries (daily limit), the run ends.
    2. Copy all back to QuickPlay   All scraped lists at once, QuickPlay is closed only once.
    An existing History.dat is always merged. Lists that share a history folder go on with the
    History.dat of the list before.
  Tab "Systems"
    Edit the central table dats\system_mapping.csv: QP system, ES name, SS ID, ScreenScraper
    name, LaunchBox platform, note. Other tools (softlinks, ES-DE start, system images) use the
    same table. "Current system"
    jumps to the row of the selected list (or adds one). "Choose from ScreenScraper list..."
    fetches the system list of ScreenScraper once (ss_systems.json) and takes the ID.
    "Save table" writes the CSV (close it in Excel first).
  Tab "Login"
    ScreenScraper user / password and DevID / DevPassword. Saved in infoscraper.ini in this
    folder and written into fill_quickplay.py of every work folder. "Test login" asks
    ScreenScraper. Do not pass infoscraper.ini on.

WITHOUT WINDOW (console)
  infoscraper_console.bat as QuickPlay tool, parameter format "%ROMDATA%" "%SYSTEM%":
  creates the work folder of the list and opens it in Explorer. Then start fill_quickplay.py
  there, close QuickPlay and start copy_back.bat. The window can open this work folder as well.

LAUNCHBOX (local source, e.g. from Skraper)
  The platform XML is LaunchBox\Data\Platforms\<LB_platform>.xml (LB_platform of the central
  table); if there is no file with that name, the XML whose <Platform> is LB_platform.
  "Local files" = gamelist.xml first, launchbox.xml fills empty fields and the games the
  gamelist.xml does not know. Used: Title, Notes, Developer, Publisher, Genre, ReleaseDate,
  MaxPlayers, rating (StarRatingFloat / CommunityStarRating, 0-5 stars).
  Games that are only in the LaunchBox XML but not in the list are not added to the History.dat.
  LaunchBox database (LaunchBox\Metadata\LaunchBox.Metadata.db, read only): when the work folder
  is prepared, the games of the platform are read from it (launchbox_db.json). It fills empty
  fields - above all year and players, which Skraper does not write, and the description - and
  gives a line for games no other source knows. Matched by the DatabaseID of the LaunchBox XML (only there when LaunchBox
  itself matched the game, Skraper does not write it), otherwise by title (LaunchBox XML,
  ROMData.dat, ROM name). The platform is LB_platform of the central table (or the <Platform>
  of the XML); it is also found by the alternative names of the database.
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
  launchbox_db.json      year, players, description ... from the LaunchBox database (if found)
  ROMData.dat            copy from QP\data\<entry>
  History.dat            copy of the existing History.dat (only with "merge")
  copy_back.bat          copies ROMData.dat and History.dat of this system back to QuickPlay
  _info.txt              where the files are copied back to later
  _work.json             the same for the window
  ss_cache.json          remembered answers of ScreenScraper (a second run only asks again for games
                         that were not found; delete the file to ask for all games again)
  If a work folder is created again, existing files are backed up to _before_<time>.

NAME SEARCH
  If ScreenScraper finds nothing by file name / checksum, it searches by name: first the title
  of the ROMData.dat, then the file name (helps with MAME short names like "blckjack").

HOW THE SYSTEM IS FOUND
  It comes from the emulators of the list (every emulator belongs to exactly one system; if there
  are several, the one with the most games) or from QuickPlay (%SYSTEM%). Row of the
  central table dats\system_mapping.csv with this QP_name (letter case, spaces and punctuation
  do not matter). From the row: ES name, SS ID, LaunchBox platform. No row: add one on the
  tab "Systems" ("Edit ID...").

HISTORY FOLDER (QP\history\...)
  1. The same name as "<set> <QP system name>", the list entry, its last part, the QP system name
     or the name without the year, and the folder contains a History.dat -> "name matches", used without asking.
  2. Otherwise by system and set: the folder whose name has the system of the list and the same set
     as the ROM path (Good, No-Intro, TOSEC, Redump or none of them). The system is detected from the
     folder name as in the Multi-Directory Scan of QuickPlay: dats\system_mapping.csv, systems.dat and
     dats\SystemAliases.ini. If a folder is not found, add a line there, e.g.
     bbc=Acorn Computers BBC Micro  (finds "Tosec Acorn BBC").
     One match: preselected (console: question Y/N). Several: choose (console: by number).
     Folders for another system (e.g. GoodGEN_300_GM_V1 also has the 32X games): window,
     "Choose folder..." next to the history folder.
  3. Nothing found (or N): new folder named after the set folder up to the system name
     ("No-Intro Sega Genesis (20260221)" -> "No-Intro Sega Genesis"), else <set> <QP system name>. The set is read from the ROM path as for the softlinks
     (Good, No-Intro, TOSEC; also Redump). If no set is found, the folder is named after the system only.
  The new folder must then be assigned to the system once in QuickPlay.
  If the folder is not unique and no input is possible, the console skips the system so that
  no duplicate folders are created.

EXISTING HISTORY.DAT
  The console asks:  [M]erge  [N]ew  [AM] always merge  [AN] always new
    merge : the existing History.dat is copied into the work folder. fill_quickplay adds new entries, and
            in the existing ones what is missing: description, year, genre, developer, publisher,
            players, score - from the sources, then year, genre, players and score from the ROMData.dat.
            Nothing is overwritten. Entries in another format (e.g. the old Good sets) stay as they are.
    new   : fill_quickplay builds the History.dat completely new (the old one is backed up when copying back)
  Without asking: infoscraper_qp.py ... --history merge   (or --history new)

COPYING BACK (copy_back.bat in the work folder, or "2. Copy back" in the window)
  - stops while QP.exe is running (otherwise QuickPlay overwrites the files when it closes)
  - copies ROMData.dat   -> QP\data\<entry>\ROMData.dat
  - copies History.dat   -> QP\history\<folder>\History.dat (the folder is created if needed)
  - files that already exist in the target and differ are backed up to Backup_<time> in the
    work folder first
  - files that are identical to the target (fill_quickplay has not run yet) are skipped

CENTRAL SYSTEM TABLE (dats\system_mapping.csv)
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
