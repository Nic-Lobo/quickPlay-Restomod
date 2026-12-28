# QuickPlay 4.8.0 – Restomod Edition (NL Fork)

A modernised fork of [QuickPlay](https://github.com/tonywoode/quickPlay), the powerful
Windows universal emulator frontend. It brings QuickPlay to current Delphi and adds
media and convenience features.

![QuickPlay Restomod Edition: ROM list with the media panel showing a mix image, game info text and ES-DE icon](Snapshot.png)

## What's new in the Restomod Edition

- **Builds with current Delphi:** Unicode fixes, current VirtualTreeView, ZIP via
  System.Zip, updated RAR/7z/ACE interfaces
- **Media panel:** a video plays in place of the screenshot;
  game info text below image tabs, corner icons for manuals,
  videos and external fullscreen app, transparent PNGs.
- **Card View:** games as cards with pictures (switch between list view and card view)
- **VCL style Support:** (Carbon style included); dark scroll bars, splitters, text
- **Enhanced Media panel Options:** copy settings between systems, "Populate" fills and enables the tabs that have
   images, "Path Overview" as search and replace tool for MediaPanelCfg.ini. Fix missing paths and empty tabs and recognize them by color. 
- **ES-DE integration:** system names as in ES-DE, scripts to link QuickPlay and ES-DE roms and media folders
- **Tools tab improvements:** start tools with the selected game as context
  (variables such as %SYSTEM%), own order with separators, hotkeys.
- **Bundled tools:** web search for the selected game, missing media check, create miximages, add info to datfiles and history,
  bulk import and setting of system images, system information from Wikipedia, show current media directory, start ES-DE with current system, 
- **Multi-Directory Scan reworked:** system detection when scanning roms, skip empty parent folders, auto rename folders after System
- **Emulator Finder:** all current Retroarch cores are integrated, option to choose recommended emulators
- **MAME Options:** "Mame arcade only" option
- **Core File Editor:** rename systems, including fixing dependencies
- **Game controller support** (XInput)
- **Not mentioned:** many, many small fixes and details

QuickPlay is not affiliated with ES-DE or LaunchBox. The tools work with your own installation, no files of these programs are included.

## Download

Builds of the Restomod Edition will be published under
[Releases](https://github.com/Nic-Lobo/quickPlay-Restomod/releases).
The original QuickPlay is available on [SourceForge](https://sourceforge.net/projects/quickplay/).

---

## Original QuickPlay

Powerful Windows universal emulator frontend with support for very many emulators, systems, and other frontends/collections

## Forum Pages

Join us at [QuickPlay Frontend](http://www.forums.quickplayfrontend.com/)

## I want to know more?

[QuickPlay Wiki](http://quickplay.sourceforge.net/wiki/index.php/Main_Page)

[QuickPlay Website](http://quickplay.sourceforge.net/)

## License

Distributed under the BSD-3 License; see qp/bsd.txt

The texts about the systems in qp/tools/SystemTab_Icons/texts are from Wikipedia and licensed under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/); see the README.txt there
