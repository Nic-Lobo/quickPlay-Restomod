# QuickPlay – NL Fork (Restomod Edition)

Fork des Emulator-Frontends QuickPlay (Delphi / VCL), weiterentwickelt von Nic-Lobo.
Repository: `Nic-Lobo/quickPlay-Restomod` (hieß früher `Nic-Lobo/quickPlay`).
Der Nutzer spricht Deutsch; Antworten auf Deutsch, Code, Kommentare, Commit-Texte und
Oberflächentexte in QuickPlay auf Englisch (wie der übrige Code).

## Arbeitsweise

- **Hauptlinie ist der Branch `restomod`** (Standard-Branch), nicht `master`
  (`master` ist noch der alte Stand des Original-QuickPlay).
- Gearbeitet wird **direkt auf `restomod`**.
  **Neue Branches nur nach Rücksprache** mit dem Nutzer. Gibt es doch einmal einen
  eigenen Branch, wird erst gemergt, wenn der Nutzer es getestet hat und es sagt.
  - In `restomod` übernommen: `feature/dark-style`, `feature/card-view` (dort nicht weiterarbeiten).
  - Noch offen: `relative-paths` (portables QuickPlay, alle Pfade relativ). Korrekturen aus
    `restomod` kommen per Merge dorthin, nie durch Kopieren einzelner Dateien.
- **Claude committet und pusht nicht.** Geänderte Dateien werden in die lokale Arbeitskopie
  des Nutzers kopiert (nur diese, mit Windows-Zeilenenden); er testet, committet und lädt selbst hoch.
  Git-Befehle nur auf Nachfrage nennen, dann mit einzelnen Dateien bei `git add`, nie `git add -A`.
  Vor dem Kopieren prüfen, ob die Dateien dort noch dem Stand von `restomod` entsprechen.
- Vor der Arbeit den neuesten Stand holen: es laufen oft mehrere Sitzungen parallel, und der
  Nutzer ändert selbst Dateien auf GitHub.
- **Claude kann nicht kompilieren.** Der Nutzer baut selbst in Delphi 13 (`src\QP.dproj`)
  und meldet Compilerfehler. Deshalb: sorgfältig schreiben, Methoden-Deklarationen und
  -Implementierungen abgleichen, `begin`/`end` prüfen, und dem Nutzer sagen, was nicht kompiliert ist.
- Der Nutzer holt Änderungen mit `git pull`; blockiert `QP.dproj`, vorher
  `git checkout -- src/QP.dproj` (verwirft Delphis Änderungen an der Datei).
- Lokale Arbeitskopie des Nutzers: `D:\WIP\Quickplay\Quickplay_master`.
  Dort gibt es oft uncommittete Änderungen (u. a. `QP.dproj`, `QP.RES`, die Delphi
  selbst schreibt) – nicht verwerfen.
- **So wenig wie möglich am QuickPlay-Kern ändern.** Zusatzfunktionen gehören eher in
  externe Tools (`qp\tools`, Reiter Tools) oder in eine eigene Unit.
- Vorher fragen, wenn eine Änderung die Wartung aufwendiger macht (z. B. zusätzliche
  Spalten in Tabellen, fest eingebaute Namenslisten).
- Fehler, die nebenbei auffallen, melden und erst nach Rücksprache mit beheben.

## Code-Konventionen

- Neue Bedienelemente möglichst **zur Laufzeit erzeugen** (siehe `BuildEditorControls`
  in `fMediaPanelOptions.pas`) statt die `.dfm` zu ändern.
- `QP.dpr` / `QP.dproj` nur ändern, wenn es wirklich nötig ist (neue Units).
- Konfigurationsdateien bleiben im **alten ANSI-Format**, damit ältere QuickPlay-Versionen
  sie lesen können. Zusatzdaten nicht in bestehende Binärformate packen, sondern als eigene
  Schlüssel ablegen (so wie `InfoTab<n>` und `VideoPaths<n>` in der `-CFG`-Sektion).
- Die Media-Panel-Optionen ändern die Objekte direkt; Cancel lädt die Konfiguration neu,
  gespeichert wird nur mit OK (`fMain.actMediaOptionsExecute`).
- Quelldateien sind teils Latin-1 (z. B. `¬` in `uRom.pas`): beim Bearbeiten Kodierung und
  Zeilenenden erhalten, nicht nach UTF-8 umwandeln.
- **Scrollen muss schnell bleiben:** nichts einbauen, was beim Blättern in der Liste bremst.
- **Dark Mode:** alles für die VCL-Styles liegt in `uStyle.pas`. Ohne Style darf sich am
  ursprünglichen Aussehen nichts ändern (`StyleActive` prüfen). Neues in beiden Ansichten bedenken.
- **Card View:** bleibt in `uCardView.pas`, mit dem übrigen Code so wenig wie möglich vermischt.
- Keine undokumentierten Windows-Funktionen.
- Skripte, Dateinamen und Meldungen der Tools auf Englisch; keine Pfade vom PC des Nutzers
  in Code und Tools (lokale Pfade stehen in `qp\tools\paths.ini`, im Repo leer).

### Typische Fehlerquellen

- Das Projekt baut mit Bereichs- und Überlaufprüfung: Zugriffe hinter das Ende eines
  Strings oder Arrays, die früher folgenlos blieben, brechen jetzt ab.
- VirtualTreeView ohne Spalten fragt `OnGetText` schon beim Anlegen des Fensters ab:
  die Daten dafür vorher erzeugen.
- `Result` einer String-Funktion ist nicht vorbelegt: immer zuerst setzen.
- Die Thumbnails (`TJvImagesViewer`) verwenden ihre Einträge beim Spielwechsel weiter:
  vor dem Füllen leeren.

## Wichtige Dateien und Formate

`dats\` und `data\` entstehen erst beim Start von QuickPlay und sind nicht im Repo. Die
Vorgaben für neue Installationen liegen in `src\Defaults Resource\` und werden über
`src\defaults.RES` eingebunden (beides zusammen ändern).

- `dats\CardView.ini` – Einstellungen der Card View (bewusst nicht in `settings.ini`; `CurrentPicture` = Auswahl im Dropdown,
  `SearchOrder` = Ersatz für Spiele ohne dieses Bild; beides Medientypen).
- Medienordner: **keine Ordnernamen im Code**, nur die
  festen Medientypen (`ScreenShots`, `Titles`, `Box` …, `TYPE_…` in `fMediaFolders.pas`). `dats\MediaFolders.ini`
  (`[CurrentMediaFolders]` Typ=Ordner, zugleich die Liste der Medientypen,
  `[Frontend <Name>]` Typ=Ordner im Frontend für die Auswahlliste im Fenster, `[PopulateMediaTabs]`, `[Link]`,
  `[PopulateAllFolders]`, `[Custom]` eigene Namen, solange eine Vorgabe gewählt ist).
  Geschrieben vom Fenster „Media Folders“; fehlt sie, entsteht sie aus `src\Defaults Resource\`.
  Fenster und Lesen in `fMediaFolders.pas`; gilt für Populate (nichts davon in `settings.ini`),
  Card View, Handbuch-Icon, Softlinks, missing_media und MixImages. Abweichungen melden, nichts annehmen.
  `[MissingMedia] ExtraFolders` nur für missing_media. Oberfläche generisch („Frontend“), nicht „ES-DE“.
- `dats\systems.dat` – Systemliste (eine Zeile pro System, Reihenfolge = Anzeige).
- `dats\emulators.ini` – Emulatoren, `system=` verweist auf den Systemnamen.
- `dats\MediaPanelCfg.ini` – je System `[<System>-CFG]` (Klartext: `SysImage`, `ShowAddInfo`,
  `AddInfo` hex, `InfoTab<n>`, `VideoPaths<n>`) und `[<System>-TABS]` (je Tab ein
  Hex-Block, `TJMediaTab.SaveToStream`):
  `Version(4) | Länge(4)+Tabname | 5 Bytes (Enabled, MAMEParent, SearchType, TabType,
  SearchInROMPath) | Länge(4)+Pfadliste (ANSI, CRLF) | ThumbOpt | ImagesOpt | Font`.
  Die Pfadliste hat eine Längenangabe – nie per Suchen/Ersetzen im Hex-Teil ändern.
- `dats\SystemFileExts.ini` – je System `[<System>]`.
- `data\...\ROMData.dat` – ROM-Listen, Felder getrennt durch `¬` (0xAC):
  1 Name, 2 MAME-Name, 3 Parent, 4 Datei im ZIP, **5 Pfad**, **6 Emulator**, 7 Firma, 8 Jahr,
  **9 Spieltyp**, 10 Bewertung, **11 Sprache**, 12 Parameter, 13 Kommentar, 14 Anzahl Starts,
  15 Parameter-Modus, dann `<IPS>` … `</IPS>`, Spieler, GoodMerge-Standard (Zeile 1 ist der
  Kopf `ROM DataFile Version : 1.1`; maßgeblich ist `TQPROM.ToString`).
- `efind\*.ini` – Vorlagen für „Find Emulators“, `System=`.

Pfade stehen in allen diesen Dateien (auch `folders.ini`, `settings.ini`) entweder absolut oder,
mit `settings.ini [Paths] Relative=1`, relativ zum QuickPlay-Ordner und dann immer mit `.\` oder
`..\` am Anfang. Im Speicher sind sie immer absolut: beim Lesen `LoadPath`, beim Schreiben
`StorePath` aus `uRelPath.pas` benutzen (Skripte in `tools\` müssen beides verstehen).

Der Systemname ist überall reiner Text-Schlüssel. Umbenennen nur über
**General Options → Core File Editor → „Rename...“**, nicht von Hand (sonst verwaisen
Emulatoren, Media-Panel-Sektionen usw.). Gleiches gilt für Spieltypen und Sprachen.

## Tools (`qp\tools`)

- Dateien, die der Nutzer ändert, liegen im Repo nur unter `qp\tools\defaults\...` (gleicher
  Unterpfad). QuickPlay kopiert beim Start fehlende nach `qp\tools` und überschreibt nie
  (`TQPSettings.CreateToolFiles`); die Kopien stehen in `.gitignore`.
- `paths.ini` – gemeinsame lokale Pfade (`ESDir`, `MediaDir`, `LaunchBoxDir`, `QPDir`).
- `system_mapping.csv` – zentrale Zuordnung QP-System → ES-DE, ScreenScraper, LaunchBox,
  statt eigener Tabellen je Tool. Keine zusätzlichen Spalten ohne Rücksprache.
- Mitgeliefert: `ESDE`, `Infoscraper_QP`, `missing_media`, `MixImages`, `Multiloader`,
  `Softlinks_QP_ES`, `SystemImages`, `ThemeSwitcher`, `WebSearch`, `Show Media Directory.bat`.
- QuickPlay übergibt das gewählte Spiel über Variablen wie `%ROMDATA%`, `%GAMENAME%`,
  `%SYSTEM%`, `%MEDIADIR:<Tab>%` (siehe `uExe.pas`).

## Release

- Versionen: `4.8.0 beta N`, Tag `v4.8.0-beta.N`, als Pre-release auf GitHub.
  Anzeigename: `QPDisplayVer` in `fMain.PAS`; dazu `qp\readme.txt`, `qp\changelog.txt`, `README.md`.
- ZIP und Veröffentlichung macht der Nutzer; `makeRelease.bat` stammt vom Original und passt nicht.
- `Carbon.vsf` gehört ins Release-ZIP, aber nicht ins Repo (Lizenz, siehe `qp\styles\readme.txt`).
- In Copyright-Hinweisen „Nic Lobo“ schreiben.

## Umgebung des Nutzers

- QuickPlay aktiv: `E:\Frontends\Quickplay` (nicht zum Testen).
- **Der Testordner wechselt je nach Aufgabe** – den in der Anfrage genannten nehmen, sonst
  nachfragen. Üblich unter `D:\WIP\Quickplay\Test\`: `qp` (frische Installation) und
  `qp_configured` (Abbild der aktiven Installation). Der Branch `relative-paths` hat eine
  eigene Arbeitskopie samt Test in `D:\WIP\Quickplay\QP_relative Pfade\`.
- EmulationStation (ES-DE) aktiv: `E:\Frontends\EmulationStation`
  (ROMs `…\ROMs`, Medien `…\ES-DE\downloaded_media`)
- Emulatoren: `E:\emulators`, Medien: `E:\emu media`, ROMs: `E:\emu roms`,
  RetroArch: `E:\Frontends\RetroArch`, LaunchBox: `E:\Frontends\LaunchBox`
- QP-Systemnamen = ES-DE-Anzeigenamen (`<fullname>`); Systeme ohne ES-Gegenstück
  behalten ihren eigenen Namen (z. B. `Pinball`).
- Medienordner unter `E:\emu media\<System>\<Set>\`: Sets `No-Intro`, `TOSEC`,
  `Good<xyz>` (ohne Versionsnummer); Medientypen klein und Mehrzahl:
  `snaps`, `titles`, `boxes`, `carts`, `backs`, `manuals`, `videos`, …
