=====================================================================
  Softlinks QP <-> ES-DE  -  README
=====================================================================

Purpose: ES-DE uses the ROM and media folders of QuickPlay directly,
through folder links (junctions). Nothing is copied.

INSTALLATION
  The folder is <QuickPlay>\tools\Softlinks_QP_ES\.
  The script finds the QuickPlay folder automatically
  (parent folder with dats\emulators.ini).
  Local paths are set in <QuickPlay>\tools\paths.ini, section [Paths]:
    ESDir=<ES-DE folder>        MediaDir=<media base folder>
    QPDir=<QuickPlay folder>    (only needed if it is not found)

CONTENTS
  create_softlinks.ps1         the script
  softlinks_test.bat           test run, changes nothing
  softlinks_run.bat            creates the links (close ES-DE and QP first)
  softlinks_analyse.bat        overview of all ROMData.dat -> softlinks_analysis.csv
  softlinks_tool.bat           as a QuickPlay tool: only the selected list, asks first
  systems_for_softlinks.txt    which QP folders are linked
  softlinks.ini                which ROM sets (No-Intro, TOSEC, Redump ...) are linked
                               or skipped
  ..\system_mapping.csv        central table in the tools folder (used by all tools):
                               QP system (column QP_name) -> ES short name (column ES_name);
                               systems without an ES counterpart have an empty ES_name
  <QP>\dats\MediaFolders.ini   [CurrentMediaFolders] media type = QP media folder,
                               [Frontend ES-DE] media type = ES-DE folder,
                               set in QuickPlay: Utilities -> Media Folders
  check_mapping.bat            compares the mapping with dats\systems.dat and shows
                               systems that differ (e.g. after renaming); changes nothing,
                               the result is also in check_mapping.log
  README.txt                   this file
Logs (softlinks_*.log) and softlinks_created_*.csv are written to the same folder.

FROM QUICKPLAY (Tools tab)
  Tool: path tools\Softlinks_QP_ES\softlinks_tool.bat,
  Supports Parameters on, parameter: "%ROMDATA%".
  Select a list in QuickPlay, double-click the tool: test run first,
  then a question (Y/N). QuickPlay may keep running, ES-DE must be closed.

STEPS
  1. softlinks_analyse.bat  -> look for suitable folders in softlinks_analysis.csv
  2. enter the folders in systems_for_softlinks.txt
  3. softlinks_test.bat     -> check the log
  4. close ES-DE and QuickPlay, softlinks_run.bat

AFTER RENAMING A SYSTEM
  Start check_mapping.bat. Red = QP_name is not (or no longer) in systems.dat,
  with a suggestion if a similar name is found -> correct it in the CSV.
  The "information only" list shows systems without an entry (mostly
  without an ES counterpart).

UNDO
  softlinks_created_<time>.csv lists all links that were created.
  Remove a link:  rmdir "<link>"   (deletes only the link, not the target)
  Renamed ES folders are called <name>_old.

---------------------------------------------------------------------
DETAILS
---------------------------------------------------------------------
a) List:  systems_for_softlinks.txt
   One line per QP folder (relative to <QuickPlay>\data),
   or just the folder name, if unique. # = comment.
     Console\1979 - Mattel Intellivision
   Only the ROMData.dat in exactly this folder is read
   (no subfolders).

b) Help with filling it:
     softlinks_analyse.bat  -> softlinks_analysis.csv
   For every ROMData.dat: system, ES name, number of games, ROM folder,
   chosen media folder (+ reason) and a note.
   Empty column "Note" = can be linked.

c) Test / run:
     softlinks_test.bat
     softlinks_run.bat

For each entry:
  1. First game line of the ROMData.dat -> emulator (field 6)
     -> emulators.ini system= -> ..\system_mapping.csv -> ES_name
  2. ROM folder = folder of the ROM in the first game line (field 5)
     The set is found by its name in this path. softlinks.ini, section
     [ROMSets], says which sets are linked (1) or skipped (0); as delivered
     Good and Merged are skipped ("non_merged" does NOT count as merged).
     Further sets: add a line.
  3. ROMs:  <ES>\ROMs\<ES_name>  ->  ROM folder
     systeminfo.txt is copied into the ROM folder first.
  4. Media: <ES>\ES-DE\downloaded_media\<ES_name>\<type> -> QP folder
     The types and folders are the ones set in QuickPlay (Utilities -> Media
     Folders, saved in dats\MediaFolders.ini), e.g.:

       ES-DE type      QP folder
       3dboxes         3dboxes
       backcovers      backs
       covers          boxes
       fanart          fanart
       manuals         manuals
       marquees        marquees
       physicalmedia   carts
       screenshots     snaps
       titlescreens    titles
       videos          videos
       miximages       miximages

     To use other QP folder names: QuickPlay, Utilities -> Media Folders.
     Types that are not in the file, have an empty name or no tick at "Link"
     ([Link] type=0 in dats\MediaFolders.ini) are not linked. A link made before stays: the
     test run shows it, delete it by hand (only the link).
     ES-DE can write into linked folders: if it creates its own miximages, it
     can overwrite the ones of the tool MixImages. Remove the tick to avoid it.
     Missing QP folders are created.

  Choice of the media folder below <MediaDir>\<System>\ :
     1. the set folder whose name is part of the ROM path (No-Intro, TOSEC,
        Gamebase ...; the system name itself does not count)
     2. else: media directly in the system folder (e.g. CD-i)
     3. else: exactly one set folder -> that one
     4. else: no subfolder -> the system folder
     5. several sets, none matches -> media are skipped,
        the ROMs are linked anyway
     6. only unknown folders -> they are reported, and the tool asks which
        folder to use (Enter = skip the media)
     Media folders are the ones set in Utilities -> Media Folders. In 3 and 5
     a set is a folder with at least one of them in it.
     To skip instead of asking: at the top of create_softlinks.ps1 set
     $UnknownFolders = 'Skip' (or start it with -UnknownFolders Skip).

Two ways to use QuickPlay and ES-DE together:
  - own folders for ROMs and media: this tool links them into ES-DE
  - QuickPlay uses the folders of an ES-DE installation: no links needed.
    The tool sees that the folders are already in ES-DE and changes nothing

Rules for existing ES folders:
  - existing link (junction or /D symlink) -> only the link is
    removed and created again, never the target
  - empty folder (only systeminfo.txt) -> is deleted
  - folder with content -> is renamed to <name>_old and reported
  - an ES system can only be used once; further entries
    for the same ES system are skipped

Link type: junction (mklink /J), no administrator rights needed.
  With the parameter -Symlink real /D links (run as administrator).

For each media type the test run shows how many games have a
matching file (ES-DE needs file name = ROM name).

ES paths are read from <ESDir>\ES-DE\settings\es_settings.xml,
else:
  ROMs:   <ESDir>\ROMs
  Media:  <ESDir>\ES-DE\downloaded_media

Open: systems that share one system in QP but are separate in ES
(naomi, naomi2, atomiswave).
