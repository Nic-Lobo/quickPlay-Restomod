# QuickPlay – NL Fork (Restomod Edition)

Fork des Emulator-Frontends QuickPlay (Delphi / VCL), weiterentwickelt von Nic-Lobo.
Repository: `Nic-Lobo/quickPlay-Restomod` (hieß früher `Nic-Lobo/quickPlay`).
Der Nutzer spricht Deutsch; Antworten auf Deutsch, Code, Kommentare, Commit-Texte und
Oberflächentexte in QuickPlay auf Englisch (wie der übrige Code).

## Arbeitsweise

- **Hauptlinie ist der Branch `restomod`** (Standard-Branch, hieß früher
  `feature/info-text-in-image-tabs`), nicht `master`
  (`master` ist noch der alte Stand des Original-QuickPlay).
- Gearbeitet wird **direkt auf `restomod`**.
  **Neue Branches nur nach Rücksprache** mit dem Nutzer. Gibt es doch einmal einen
  eigenen Branch, wird erst gemergt, wenn der Nutzer es getestet hat und es sagt.
- **Claude kann nicht kompilieren.** Der Nutzer baut selbst in Delphi (`src\QP.dproj`)
  und meldet Compilerfehler. Deshalb: sorgfältig schreiben, Methoden-Deklarationen und
  -Implementierungen abgleichen, `begin`/`end` prüfen, im Commit (bzw. PR) „nicht kompiliert“ vermerken.
- Der Nutzer hat wenig Git-Erfahrung: er arbeitet sonst nur mit `git pull` und
  `git checkout -- src/QP.dproj` (verwirft Delphis Änderungen an der Datei), Branches
  wechselt er normalerweise nicht.
  Git-Schritte für ihn kurz und konkret erklären, mit den genauen Befehlen.
- Lokale Arbeitskopie des Nutzers: `D:\WIP\Quickplay\Quickplay_master`.
  Dort gibt es oft uncommittete Änderungen (u. a. `QP.dproj`, `QP.RES`, die Delphi
  selbst schreibt) – nicht verwerfen.

## Code-Konventionen

- Neue Bedienelemente möglichst **zur Laufzeit erzeugen** (siehe `BuildEditorControls`
  in `fMediaPanelOptions.pas`) statt die `.dfm` zu ändern.
- `QP.dpr` / `QP.dproj` nur ändern, wenn es wirklich nötig ist (neue Units).
- Konfigurationsdateien bleiben im **alten ANSI-Format**, damit ältere QuickPlay-Versionen
  sie lesen können. Zusatzdaten nicht in bestehende Binärformate packen, sondern als eigene
  Schlüssel ablegen (so wie `InfoTab<n>` und `VideoPaths<n>` in der `-CFG`-Sektion).
- Die Media-Panel-Optionen ändern die Objekte direkt; Cancel lädt die Konfiguration neu,
  gespeichert wird nur mit OK (`fMain.actMediaOptionsExecute`).

## Wichtige Dateien und Formate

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
  1 Name, 2–4 (Parent/Zip/MAME-Name), **5 Pfad**, **6 Emulator**, 7 Firma, 8 Jahr,
  **9 Spieltyp**, 10 Bewertung, **11 Sprache**, … (Zeile 1 ist der Kopf
  `ROM DataFile Version : 1.1`).
- `efind\*.ini` – Vorlagen für „Find Emulators“, `System=`.

Pfade stehen in allen diesen Dateien (auch `folders.ini`, `settings.ini`) entweder absolut oder,
mit `settings.ini [Paths] Relative=1`, relativ zum QuickPlay-Ordner und dann immer mit `.\` oder
`..\` am Anfang. Im Speicher sind sie immer absolut: beim Lesen `LoadPath`, beim Schreiben
`StorePath` aus `uRelPath.pas` benutzen (Skripte in `tools\` müssen beides verstehen).

Der Systemname ist überall reiner Text-Schlüssel. Umbenennen nur über
**General Options → Core File Editor → „Rename...“**, nicht von Hand (sonst verwaisen
Emulatoren, Media-Panel-Sektionen usw.). Gleiches gilt für Spieltypen und Sprachen.

## Umgebung des Nutzers

- QuickPlay aktiv: `E:\Frontends\Quickplay`, Testinstallation: `D:\WIP\Quickplay\Test`
- EmulationStation (ES-DE) aktiv: `E:\Frontends\EmulationStation`
  (ROMs `…\ROMs`, Medien `…\ES-DE\downloaded_media`)
- Emulatoren: `E:\emulators`, Medien: `E:\emu media`, ROMs: `E:\emu roms`
- QP-Systemnamen = ES-DE-Anzeigenamen (`<fullname>`); Zuordnung zum ES-Kurznamen in
  `D:\WIP\Quickplay\QP und ES abgleichen\Systemnamen_Zuordnung.csv`.
- Medienordner unter `E:\emu media\<System>\<Set>\`: Sets `No-Intro`, `TOSEC`,
  `Good<xyz>` (ohne Versionsnummer); Medientypen klein und Mehrzahl:
  `snaps`, `titles`, `boxes`, `carts`, `backs`, `manuals`, `videos`, …
- Hilfsskripte (PowerShell, je mit TEST- und AUSFUEHREN-Batch) und eine Anleitung
  liegen in `D:\WIP\Quickplay\QP und ES abgleichen\`
  (`Anleitung_QP_ES_abgleichen.txt`). Verlinkung QP ↔ ES per Junction mit dem Skript
  aus `Softlinks_QP_ES\` (zum Einfügen in den QuickPlay-Ordner gedacht).
