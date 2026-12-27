=====================================================================
  Get System Info  -  README
=====================================================================

Gets the information about each system from Wikipedia (name, info table
and introduction), saves it as text file and enters the texts as
Additional Information of the systems in the QuickPlay media panel.

  Systems : dats\systems.dat
  Texts   : texts\<language>\<QP system>.txt in this folder
  Config  : <QuickPlay>\dats\MediaPanelCfg.ini, [<system>-CFG] AddInfo and
            ShowAddInfo (backup first: MediaPanelCfg.ini.bak_<time>)

HOW IT WORKS
  1. Choose the language (Enter = language of Windows). An article that
     does not exist in this language is taken from the English Wikipedia.
  2. Choose the systems:
     d  only the systems of your lists in <QuickPlay>\data (Enter); the
        system comes from the emulators of the games, for a list without
        games from the name of its folder
     a  all systems in dats\systems.dat
  3. Systems that already have a text are only changed if you answer Y.
  4. The text files are made. Before you answer the last question you can
     check, change or delete them; only then they are entered.
  The first line is the name above the info table in Wikipedia, or the QP
  system name if that is longer or the article has no table.
  Text files that are already there are kept, also your changes in them. To
  get a new text, delete the file and start the tool again. You can also
  write text files of your own (<QP system>.txt).

HOW THE ARTICLE IS FOUND
  By the QP system name, then by the other names of the system in
  dats\system_mapping.csv (LaunchBox, ScreenScraper) and dats\SystemAliases.ini.
  The rules of the system detection (as in the Multi-Directory Scan and
  Infoscraper QP) decide:
  - a name or an article that belongs to another system is not used
  - system names of your own are recognized (Chip 8 -> CHIP-8)
  The tool uses ..\Infoscraper_QP\infoscraper_qp.py for this.

WRONG OR NO ARTICLE
  The list shows the article of each system. Set another one in
  articles.txt (QP system=article) and delete the text file.

FROM QUICKPLAY (Tools tab)
  Tool: path tools\SystemInfo\get_system_info.bat, no parameters.
  Afterwards restart QuickPlay to see the texts. Until then do not press
  OK in the Media Panel options - that would save the old entries again.

LICENSE OF THE TEXTS
  The texts are from Wikipedia, CC BY-SA 4.0
  (https://creativecommons.org/licenses/by-sa/4.0/), shortened. The article
  is named at the end of each text; keep this line if you pass texts on.
  They are not covered by the BSD-3 license of QuickPlay, see
  texts\README.txt. The English texts come with QuickPlay.

REQUIRES
  Python 3 and an internet connection
  Some Python versions report an expired certificate. The tool then goes on
  without the certificate check and says so; "pip install certifi" avoids this.
