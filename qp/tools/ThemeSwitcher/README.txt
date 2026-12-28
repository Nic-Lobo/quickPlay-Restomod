Theme Switcher - colour and font presets for QuickPlay
======================================================

25 presets for the look of QuickPlay. Predefined: Default (QuickPlay as
after a fresh installation), Big Fonts, Normal Fonts (font sizes and row
heights as after a fresh installation), Dark, Blue, and twelve with a tiled
background: Carbon, Abyss, Starfield, Scanlines, Circuit Board, Arcade
Carpet, Brushed Metal, Blueprint, Synthwave, Brick Wall, Slate and
Topographic; 18 to 25 are empty. The tiled ones use the seamless background tiles in the folder
backgrounds (QuickPlay repeats them over the whole list); they were made for
QuickPlay and are free to use (CC0). backgrounds\make_backgrounds.py makes
them (Python with numpy and Pillow) - only needed to change them.
Every preset can set all appearance settings that
QuickPlay keeps in dats\settings.ini:

* the five lists (ROMs, folders, searches, emulators, tools): background,
  text, selection, hot track, font, font size, bold, background image,
  and the row heights of the ROM and folder list
* the media panel: background of images and videos and of the text fields,
  a background image behind the text fields, text colour and font, corner
  icons, the original white text fields
* the style (dark mode) of the rest of the window: page "Style", a .vsf file
  from the folder styles of QuickPlay or "Windows (no style)"
* "hard to read" text (lists: text of selected rows; media panel: text and
  thumbnail names): leave as set, or black / white, or grey

Needs Python 3 with tkinter (part of the Python installer from python.org).

As QuickPlay tool (Tools tab): path tools\ThemeSwitcher\theme_switcher.bat,
no parameters. It can also be started directly (double click).


Using it
--------
* Choose a preset on the left. On the pages in the middle a ticked setting is
  set by the preset; settings that are not ticked stay as they are and show
  (grey) what QuickPlay uses now. "Big" for example only sets font sizes and
  row heights, so it can be applied after "Dark".
* Colours: click the coloured square or "...", or type #rrggbb or a Delphi
  colour name such as clBtnFace. The list next to it offers the colours of
  QuickPlay's own colour boxes; the Windows colours there (BtnFace,
  Highlight, ...) follow the Windows design. "(own colour)" = any other.
* "Copy to all tabs" (bottom left of a page) copies the settings of the
  page to all other pages of the preset. The media panel gets background,
  text colour, font and font size (the list background becomes the
  background of images and of the text); row heights stay per list.
  A setting that isn't ticked on the page isn't ticked on the other page
  afterwards either.
* "Copy page to preset" (bottom right): the settings of this page go to the
  same page of the preset chosen in the list (e.g. to start a new preset
  from the ROM list of "Dark").
* "Take current look": fills the preset with the current settings of
  QuickPlay - e.g. to keep your own look in one of the empty presets.
* Double click on a preset applies it, like the button "Apply preset".
* "Rename..." gives the preset another name.
* Style: tick it on the page "Style" and choose one. "Dark" and all presets
  after it set the dark style "Carbon" that comes with QuickPlay, "Default"
  sets no style; "Big Fonts" and "Normal Fonts" leave the style as it is.
* Background image: a path like tools\ThemeSwitcher\backgrounds\wood.png is
  taken from the QuickPlay folder; the preview shows the image repeated as
  in QuickPlay.
* "Restore original look": the settings as they were before the first preset
  was applied (only the colours, fonts, style etc. this switcher changes).
* "Apply preset" writes the settings. QuickPlay saves its settings when it
  closes, so it must not run while this happens: if it does, the switcher
  asks, closes it, writes the settings and starts it again.

All changes to the presets are saved at once in themes.ini (in this folder).
A predefined preset (1-17) that was never changed in the switcher always comes
in its newest version; once changed (or renamed) it stays as you made it
(Modified=1 in themes.ini - delete that line to get the predefined one back).
Before each change settings.ini is copied to dats\settings.ini.themebak.


Not covered
-----------
* Window background, menu bar, tabs, toolbars, the filter bar, column
  headers, the status bar and dialogs have no colours of their own in
  QuickPlay: they use the Windows colours, or those of the style.
* A ROM folder can have its own background image (Folder Options, saved in
  its folders.ini). It wins over the one of the ROM list, so turn it off there
  if it doesn't fit a dark preset.
