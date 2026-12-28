#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
theme_switcher.py - colour and font presets for QuickPlay

25 presets (17 of them predefined). A preset can set every
appearance setting that QuickPlay keeps in dats\\settings.ini: colours, fonts,
row heights and background images of the five lists, the colours and text font
of the media panel, and the style (dark mode) of the window. Settings that a preset does not set ("Set" not ticked)
stay as they are, so "Big" only makes the fonts and rows bigger.

QuickPlay writes all its settings when it closes, so it has to be closed while
a preset is applied. If it is running, the switcher closes it, writes the
settings and starts it again.

Presets:          themes.ini in this folder (made on the first change)
Original look:    saved in themes.ini [Backup] before the first "Apply";
                  "Restore original" writes it back.

Usage:
    pythonw theme_switcher.py ["<QuickPlay folder>"]
    (without a folder: the QuickPlay installation this tools folder belongs to,
     or QPDir= in tools\\paths.ini)

Only needs Python 3 with tkinter (part of the Python installer for Windows).
"""

import os
import re
import shutil
import subprocess
import sys
import time
import traceback

TITLE = "QuickPlay Theme Switcher"
SCRIPTDIR = os.path.dirname(os.path.abspath(__file__))
PRESET_FILE = os.path.join(SCRIPTDIR, "themes.ini")
PRESET_COUNT = 25


# ------------------------------------------------------------
# The settings a preset can change
# ------------------------------------------------------------

# (section in settings.ini, title).  QuickPlay reads the section names
# without regard to case.
LISTS = [
    ("VTRoms", "ROM List"),
    ("VTDir", "Folder List"),
    ("VTSearches", "Searches"),
    ("VTEmus", "Emulators"),
    ("vtTools", "Tools"),
]

# kind:  tcolor_s = colour written as Delphi colour string ($00BBGGRR or clName)
#        tcolor_i = colour written as number (TColor as signed integer)
#        font, int, bool, file
#        style = VCL style: name of a styles\*.vsf file without extension, '' = none
LIST_FIELDS = [
    ("ColourBackground", "Background", "tcolor_s"),
    ("FontColour", "Text", "tcolor_s"),
    ("ColourFocus", "Selection", "tcolor_s"),
    ("ColourUnFocus", "Selection (list not active)", "tcolor_s"),
    ("ColourHotTrack", "Text under the mouse (hot track)", "tcolor_s"),
    ("FontName", "Font", "font"),
    ("FontSize", "Font size", "int"),
    ("FontBold", "Bold", "bool"),
    ("EnableBGImage", "Show background image", "bool"),
    ("BGImage", "Background image", "file"),
    ("ReadableText", "Selection text hard to read", "readable"),
]

# extra settings on a list's page: (section, key, title, kind)
LIST_EXTRAS = {
    "VTRoms": [("VTRoms", "IconSize", "Row height (0-40)", "int")],
    "VTDir": [("VTDir", "IconSizeDir", "Row height (24-36)", "int")],
}

MEDIA_FIELDS = [
    ("MediaPanel", "BackColor", "Background of images and videos", "tcolor_i"),
    ("MediaPanel", "TextBackColor", "Background of the text fields", "tcolor_i"),
    ("MediaPanel", "EnableTextBGImage", "Text fields: show background image", "bool"),
    ("MediaPanel", "TextBGImage", "Text fields: background image", "file"),
    ("MediaPanel", "TextFontColor", "Text", "tcolor_i"),
    ("MediaPanel", "TextFontName", "Font", "font"),
    ("MediaPanel", "TextFontSize", "Font size", "int"),
    ("MediaPanel", "IconBackColor", "Corner icons: background", "tcolor_i"),
    ("MediaPanel", "IconColor", "Corner icons: symbol", "tcolor_i"),
    ("MediaPanel", "ClassicTextFields", "Original white text fields (QuickPlay 4.7)", "bool"),
    ("MediaPanel", "ReadableText", "Text hard to read", "readable"),
]


# shown as one row: the image and its 'on' switch (two settings in settings.ini
# and in the presets, one row in the window: the image row gets the 'on' box)
IMAGE_SWITCH = {"BGImage": "EnableBGImage", "TextBGImage": "EnableTextBGImage"}
SWITCH_KEYS = set(IMAGE_SWITCH.values())


# the rest of the window (title bar, menus, tabs, bars, dialogs)
WINDOW_FIELDS = [
    ("Windows", "VCLStyle", "Style (dark mode)", "style"),
]


def all_fields():
    """[(section, key, title, kind)] of every setting, in page order."""
    result = []
    for section, _title in LISTS:
        for key, title, kind in LIST_FIELDS:
            result.append((section, key, title, kind))
        result.extend(LIST_EXTRAS.get(section, []))
    result.extend(MEDIA_FIELDS)
    result.extend(WINDOW_FIELDS)
    return result


# Copying between pages: the list settings by key.  The media panel takes part
# with the settings it has: (setting it gives, settings it receives).
MEDIA_TAB = "MediaPanel"
MEDIA_COPY = {
    "ColourBackground": ("MediaPanel.TextBackColor",
                         ["MediaPanel.BackColor", "MediaPanel.TextBackColor"]),
    "FontColour": ("MediaPanel.TextFontColor", ["MediaPanel.TextFontColor"]),
    "FontName": ("MediaPanel.TextFontName", ["MediaPanel.TextFontName"]),
    "FontSize": ("MediaPanel.TextFontSize", ["MediaPanel.TextFontSize"]),
}
TAB_TITLES = dict(LISTS)
TAB_TITLES[MEDIA_TAB] = "Media Panel"
WINDOW_TAB = "Windows"
PAGE_TITLES = dict(TAB_TITLES)          # TAB_TITLES: the pages that share settings
PAGE_TITLES[WINDOW_TAB] = "Style"


def copy_page(values, source, target):
    """Copies the settings of page source to page target (list sections or
    MEDIA_TAB) inside the preset values.  A setting that isn't set on the
    source page is not set on the target page either.  Row heights stay."""
    for key, _t, _kind in LIST_FIELDS:
        if source == MEDIA_TAB:
            if key not in MEDIA_COPY:
                continue
            src = MEDIA_COPY[key][0]
        else:
            src = f"{source}.{key}"
        if target == MEDIA_TAB:
            if key not in MEDIA_COPY:
                continue
            dsts = MEDIA_COPY[key][1]
        else:
            dsts = [f"{target}.{key}"]
        for dst in dsts:
            if dst == src:
                continue
            if src in values:
                values[dst] = values[src]
            else:
                values.pop(dst, None)


MEDIA_TEXT_FIELDS = ("MediaPanel.TextBackColor", "MediaPanel.TextFontColor",
                     "MediaPanel.TextFontName", "MediaPanel.TextFontSize")
CLASSIC_FIELD = "MediaPanel.ClassicTextFields"


def text_fields_need_modern(values, current):
    """True if the preset sets the look of the media panel's text fields while
    'Original white text fields' would stay on - then they would be ignored."""
    if CLASSIC_FIELD in values:
        return False
    if not any(f in values for f in MEDIA_TEXT_FIELDS):
        return False
    return (current.get(CLASSIC_FIELD) or "0") == "1"


FIELDS = all_fields()
FIELD_BY_ID = {f"{s}.{k}": (s, k, t, kind) for s, k, t, kind in FIELDS}

# what QuickPlay uses when a key is missing (None: depends on Windows)
QP_DEFAULTS = {
    "ColourBackground": "cl3DLight", "ColourFocus": "clHighlight",
    "ColourUnFocus": "clBtnShadow", "ColourHotTrack": "clBlue",
    "FontColour": "clWindowText", "FontName": "Segoe UI", "FontSize": "9",
    "FontBold": "0", "EnableBGImage": "0", "BGImage": "",
    "IconSize": "20", "IconSizeDir": "24",
    "BackColor": "clBtnFace", "TextBackColor": "clBtnFace",
    "IconBackColor": "clBtnFace", "IconColor": "#303030",
    "TextFontName": "Tahoma", "TextFontSize": "8", "TextFontColor": "clWindowText",
    "ClassicTextFields": "0", "ReadableText": "1", "VCLStyle": "",
    "EnableTextBGImage": "0", "TextBGImage": "",
}

# 'ReadableText' (QuickPlay): what happens to text that can hardly be read
READABLE_CHOICES = ["Leave as set", "Black / white", "Grey"]

# 'VCLStyle' (QuickPlay): '' or the name of a .vsf file in the folder styles
NO_STYLE = "Windows (no style)"
STYLE_MISSING = "  (not in the folder styles)"


def list_styles(qp_dir):
    """names of the VCL styles of this QuickPlay (styles\\*.vsf), as QuickPlay
    lists them in Appearance Options -> Layout"""
    try:
        files = os.listdir(os.path.join(qp_dir, "styles"))
    except OSError:
        return []
    return sorted((os.path.splitext(f)[0] for f in files if f.lower().endswith(".vsf")),
                  key=str.lower)


def style_available(qp_dir, name):
    return not name or name.lower() in (s.lower() for s in list_styles(qp_dir))


def _lists(values):
    """the same values for all five lists"""
    result = {}
    for section, _title in LISTS:
        for key, value in values.items():
            result[f"{section}.{key}"] = value
    return result


BUILTIN_LIST = [
    # QuickPlay as after a fresh installation (its built-in defaults)
    ("Default", {
        **_lists({"ColourBackground": "cl3DLight", "FontColour": "clWindowText",
                  "ColourFocus": "clHighlight", "ColourUnFocus": "clBtnShadow",
                  "ColourHotTrack": "clBlue", "FontName": "Segoe UI", "FontSize": "9",
                  "FontBold": "0", "EnableBGImage": "0", "BGImage": "",
                  "ReadableText": "1"}),
        "VTRoms.IconSize": "20", "VTDir.IconSizeDir": "24",
        "MediaPanel.BackColor": "clBtnFace", "MediaPanel.TextBackColor": "clBtnFace",
        "MediaPanel.TextFontColor": "clWindowText", "MediaPanel.TextFontName": "Tahoma",
        "MediaPanel.TextFontSize": "8", "MediaPanel.IconBackColor": "clBtnFace",
        "MediaPanel.IconColor": "#303030", "MediaPanel.ClassicTextFields": "0",
        "MediaPanel.ReadableText": "1", "Windows.VCLStyle": "",
        "MediaPanel.EnableTextBGImage": "0", "MediaPanel.TextBGImage": "",
    }),
    ("Big Fonts", {
        **_lists({"FontSize": "12"}),
        "VTRoms.IconSize": "30", "VTDir.IconSizeDir": "32",
        "MediaPanel.TextFontSize": "11",
    }),
    # font sizes and row heights as after a fresh installation
    ("Normal Fonts", {
        **_lists({"FontSize": "9"}),
        "VTRoms.IconSize": "20", "VTDir.IconSizeDir": "24",
        "MediaPanel.TextFontSize": "8",
    }),
    ("Dark", {
        **_lists({"ColourBackground": "#1e1e1e", "FontColour": "#e0e0e0",
                  "ColourFocus": "#2f6db5", "ColourUnFocus": "#505050",
                  "ColourHotTrack": "#7cc0ff", "EnableBGImage": "0"}),
        "MediaPanel.BackColor": "#1e1e1e", "MediaPanel.TextBackColor": "#1e1e1e",
        "MediaPanel.TextFontColor": "#e0e0e0", "MediaPanel.IconBackColor": "#2d2d2d",
        "MediaPanel.IconColor": "#e0e0e0", "MediaPanel.ClassicTextFields": "0",
    }),
    ("Blue", {
        **_lists({"ColourBackground": "#13253b", "FontColour": "#e6eef8",
                  "ColourFocus": "#2e6fbf", "ColourUnFocus": "#3a5a80",
                  "ColourHotTrack": "#8cc8ff", "EnableBGImage": "0"}),
        "MediaPanel.BackColor": "#13253b", "MediaPanel.TextBackColor": "#13253b",
        "MediaPanel.TextFontColor": "#e6eef8", "MediaPanel.IconBackColor": "#1d3550",
        "MediaPanel.IconColor": "#e6eef8", "MediaPanel.ClassicTextFields": "0",
    }),
    # with the seamless tiles in backgrounds\ (paths relative to the QuickPlay folder)
    ("Carbon (tiled BG)", {
        **_lists({"ColourBackground": "#1d2126", "FontColour": "#e4e8ee",
                  "ColourFocus": "#b33a3a", "ColourUnFocus": "#3c434c",
                  "ColourHotTrack": "#ff8a80", "EnableBGImage": "1",
                  "BGImage": r"tools\ThemeSwitcher\backgrounds\carbon.png"}),
        "MediaPanel.BackColor": "#1d2126", "MediaPanel.TextBackColor": "#1d2126",
        "MediaPanel.TextFontColor": "#e4e8ee", "MediaPanel.IconBackColor": "#292e35",
        "MediaPanel.IconColor": "#e4e8ee", "MediaPanel.ClassicTextFields": "0",
    }),
    ("Abyss (tiled BG)", {
        **_lists({"ColourBackground": "#0e2236", "FontColour": "#d8ecff",
                  "ColourFocus": "#1f6f9f", "ColourUnFocus": "#2c5070",
                  "ColourHotTrack": "#7fd4ff", "EnableBGImage": "1",
                  "BGImage": r"tools\ThemeSwitcher\backgrounds\deep_sea.png"}),
        "MediaPanel.BackColor": "#0e2236", "MediaPanel.TextBackColor": "#0e2236",
        "MediaPanel.TextFontColor": "#d8ecff", "MediaPanel.IconBackColor": "#12304a",
        "MediaPanel.IconColor": "#d8ecff", "MediaPanel.ClassicTextFields": "0",
    }),
    ("Starfield (tiled BG)", {
        **_lists({"ColourBackground": "#0a0814", "FontColour": "#e6e0ff",
                  "ColourFocus": "#5b3fa8", "ColourUnFocus": "#2e2648",
                  "ColourHotTrack": "#ffd27f", "EnableBGImage": "1",
                  "BGImage": r"tools\ThemeSwitcher\backgrounds\starfield.png"}),
        "MediaPanel.BackColor": "#0d0a1a", "MediaPanel.TextBackColor": "#0d0a1a",
        "MediaPanel.TextFontColor": "#e6e0ff", "MediaPanel.IconBackColor": "#1c1630",
        "MediaPanel.IconColor": "#e6e0ff", "MediaPanel.ClassicTextFields": "0",
    }),
    ("Scanlines (tiled BG)", {
        **_lists({"ColourBackground": "#1c2a21", "FontColour": "#9cffb8",
                  "ColourFocus": "#238a4e", "ColourUnFocus": "#3a5a46",
                  "ColourHotTrack": "#e8ff9a", "EnableBGImage": "1",
                  "BGImage": r"tools\ThemeSwitcher\backgrounds\scanlines.png"}),
        "MediaPanel.BackColor": "#1c2a21", "MediaPanel.TextBackColor": "#1c2a21",
        "MediaPanel.TextFontColor": "#9cffb8", "MediaPanel.IconBackColor": "#26382c",
        "MediaPanel.IconColor": "#9cffb8", "MediaPanel.ClassicTextFields": "0",
    }),
    ("Circuit Board (tiled BG)", {
        **_lists({"ColourBackground": "#10261a", "FontColour": "#d9f2c8",
                  "ColourFocus": "#a07a2a", "ColourUnFocus": "#2f4a37",
                  "ColourHotTrack": "#ffe08a", "EnableBGImage": "1",
                  "BGImage": r"tools\ThemeSwitcher\backgrounds\circuit_board.png"}),
        "MediaPanel.BackColor": "#10261a", "MediaPanel.TextBackColor": "#10261a",
        "MediaPanel.TextFontColor": "#d9f2c8", "MediaPanel.IconBackColor": "#1d3a28",
        "MediaPanel.IconColor": "#d9f2c8", "MediaPanel.ClassicTextFields": "0",
    }),
    ("Arcade Carpet (tiled BG)", {
        **_lists({"ColourBackground": "#140e22", "FontColour": "#f2eaff",
                  "ColourFocus": "#b02a66", "ColourUnFocus": "#3a2a55",
                  "ColourHotTrack": "#4fe3e0", "EnableBGImage": "1",
                  "BGImage": r"tools\ThemeSwitcher\backgrounds\arcade_carpet.png"}),
        "MediaPanel.BackColor": "#160f26", "MediaPanel.TextBackColor": "#160f26",
        "MediaPanel.TextFontColor": "#f2eaff", "MediaPanel.IconBackColor": "#2a1d44",
        "MediaPanel.IconColor": "#f2eaff", "MediaPanel.ClassicTextFields": "0",
    }),
    ("Brushed Metal (tiled BG)", {
        **_lists({"ColourBackground": "#3a3f45", "FontColour": "#f0f3f6",
                  "ColourFocus": "#4a7fb5", "ColourUnFocus": "#5a6470",
                  "ColourHotTrack": "#ffd27f", "EnableBGImage": "1",
                  "BGImage": r"tools\ThemeSwitcher\backgrounds\brushed_metal.png"}),
        "MediaPanel.BackColor": "#2c3136", "MediaPanel.TextBackColor": "#2c3136",
        "MediaPanel.TextFontColor": "#f0f3f6", "MediaPanel.IconBackColor": "#3a4048",
        "MediaPanel.IconColor": "#f0f3f6", "MediaPanel.ClassicTextFields": "0",
    }),
    ("Blueprint (tiled BG)", {
        **_lists({"ColourBackground": "#0f2b4a", "FontColour": "#e8f1ff",
                  "ColourFocus": "#3d7cc9", "ColourUnFocus": "#24476e",
                  "ColourHotTrack": "#ffe08a", "EnableBGImage": "1",
                  "BGImage": r"tools\ThemeSwitcher\backgrounds\blueprint.png"}),
        "MediaPanel.BackColor": "#0f2b4a", "MediaPanel.TextBackColor": "#0f2b4a",
        "MediaPanel.TextFontColor": "#e8f1ff", "MediaPanel.IconBackColor": "#1a3c63",
        "MediaPanel.IconColor": "#e8f1ff", "MediaPanel.ClassicTextFields": "0",
    }),
    ("Synthwave (tiled BG)", {
        **_lists({"ColourBackground": "#120922", "FontColour": "#f5e6ff",
                  "ColourFocus": "#c2307a", "ColourUnFocus": "#3d2460",
                  "ColourHotTrack": "#3ff0f0", "EnableBGImage": "1",
                  "BGImage": r"tools\ThemeSwitcher\backgrounds\synthwave_grid.png"}),
        "MediaPanel.BackColor": "#140a24", "MediaPanel.TextBackColor": "#140a24",
        "MediaPanel.TextFontColor": "#f5e6ff", "MediaPanel.IconBackColor": "#2a1548",
        "MediaPanel.IconColor": "#f5e6ff", "MediaPanel.ClassicTextFields": "0",
    }),
    ("Brick Wall (tiled BG)", {
        **_lists({"ColourBackground": "#3a221c", "FontColour": "#f2e4d8",
                  "ColourFocus": "#a8462e", "ColourUnFocus": "#5a3a30",
                  "ColourHotTrack": "#ffcf6a", "EnableBGImage": "1",
                  "BGImage": r"tools\ThemeSwitcher\backgrounds\brick_wall.png"}),
        "MediaPanel.BackColor": "#2a1814", "MediaPanel.TextBackColor": "#2a1814",
        "MediaPanel.TextFontColor": "#f2e4d8", "MediaPanel.IconBackColor": "#3e2620",
        "MediaPanel.IconColor": "#f2e4d8", "MediaPanel.ClassicTextFields": "0",
    }),
    ("Slate (tiled BG)", {
        **_lists({"ColourBackground": "#454b52", "FontColour": "#f2f4f6",
                  "ColourFocus": "#5c7a8f", "ColourUnFocus": "#5e666f",
                  "ColourHotTrack": "#a8dcff", "EnableBGImage": "1",
                  "BGImage": r"tools\ThemeSwitcher\backgrounds\slate.png"}),
        "MediaPanel.BackColor": "#3a4046", "MediaPanel.TextBackColor": "#3a4046",
        "MediaPanel.TextFontColor": "#f2f4f6", "MediaPanel.IconBackColor": "#4a5158",
        "MediaPanel.IconColor": "#f2f4f6", "MediaPanel.ClassicTextFields": "0",
    }),
    ("Topographic (tiled BG)", {
        **_lists({"ColourBackground": "#14281d", "FontColour": "#e2f0e0",
                  "ColourFocus": "#4f8a5b", "ColourUnFocus": "#2e4a39",
                  "ColourHotTrack": "#f0e08a", "EnableBGImage": "1",
                  "BGImage": r"tools\ThemeSwitcher\backgrounds\topographic.png"}),
        "MediaPanel.BackColor": "#14281d", "MediaPanel.TextBackColor": "#14281d",
        "MediaPanel.TextFontColor": "#e2f0e0", "MediaPanel.IconBackColor": "#22402e",
        "MediaPanel.IconColor": "#e2f0e0", "MediaPanel.ClassicTextFields": "0",
    }),
]
# the dark ones (Dark and all after it) also switch the window to the dark style
# that comes with QuickPlay
DARK_STYLE = "Carbon"
for _name, _values in BUILTIN_LIST[3:]:
    _values["Windows.VCLStyle"] = DARK_STYLE
# the text fields of the media panel get the same background image as the
# lists (on with it, off with it)
for _name, _values in BUILTIN_LIST:
    if "VTRoms.EnableBGImage" in _values:
        _values["MediaPanel.EnableTextBGImage"] = _values["VTRoms.EnableBGImage"]
        _values["MediaPanel.TextBGImage"] = _values.get("VTRoms.BGImage", "")
BUILTIN_PRESETS = {i: p for i, p in enumerate(BUILTIN_LIST, 1)}


def resolve_image_path(qp_dir, value):
    """background image of a preset: a path relative to the QuickPlay folder
    (as the delivered presets use) becomes a full path."""
    value = (value or "").strip()
    if value and not os.path.isabs(value) and not re.match(r"^[A-Za-z]:", value):
        if os.sep == "/":                   # outside Windows (tests)
            value = value.replace("\\", "/")
        return os.path.normpath(os.path.join(qp_dir, value))
    return value


# ------------------------------------------------------------
# Delphi colours
# ------------------------------------------------------------

# Windows system colours: name -> GetSysColor index (TColor = $FF000000 + index)
SYS_COLORS = {
    "clScrollBar": 0, "clBackground": 1, "clActiveCaption": 2, "clInactiveCaption": 3,
    "clMenu": 4, "clWindow": 5, "clWindowFrame": 6, "clMenuText": 7, "clWindowText": 8,
    "clCaptionText": 9, "clActiveBorder": 10, "clInactiveBorder": 11,
    "clAppWorkSpace": 12, "clHighlight": 13, "clHighlightText": 14, "clBtnFace": 15,
    "clBtnShadow": 16, "clGrayText": 17, "clBtnText": 18, "clInactiveCaptionText": 19,
    "clBtnHighlight": 20, "cl3DDkShadow": 21, "cl3DLight": 22, "clInfoText": 23,
    "clInfoBk": 24, "clHotLight": 26, "clGradientActiveCaption": 27,
    "clGradientInactiveCaption": 28, "clMenuHighlight": 29, "clMenuBar": 30,
}
# colours of a standard Windows 10 theme, for the preview outside Windows
SYS_FALLBACK = {
    0: 0xC8C8C8, 1: 0x000000, 2: 0x99B4D1, 3: 0xBFCDDB, 4: 0xF0F0F0, 5: 0xFFFFFF,
    6: 0x646464, 7: 0x000000, 8: 0x000000, 9: 0x000000, 10: 0xB4B4B4, 11: 0xF4F7FC,
    12: 0xABABAB, 13: 0x0078D7, 14: 0xFFFFFF, 15: 0xF0F0F0, 16: 0xA0A0A0,
    17: 0x6D6D6D, 18: 0x000000, 19: 0x000000, 20: 0xFFFFFF, 21: 0x696969,
    22: 0xE3E3E3, 23: 0x000000, 24: 0xFFFFE1, 26: 0x0066CC, 27: 0xB9D1EA,
    28: 0xD7E4F2, 29: 0x3399FF, 30: 0xF0F0F0,
}
# standard colours: name -> $00BBGGRR
STD_COLORS = {
    "clBlack": 0x000000, "clMaroon": 0x000080, "clGreen": 0x008000, "clOlive": 0x008080,
    "clNavy": 0x800000, "clPurple": 0x800080, "clTeal": 0x808000, "clGray": 0x808080,
    "clSilver": 0xC0C0C0, "clRed": 0x0000FF, "clLime": 0x00FF00, "clYellow": 0x00FFFF,
    "clBlue": 0xFF0000, "clFuchsia": 0xFF00FF, "clAqua": 0xFFFF00, "clWhite": 0xFFFFFF,
    "clMoneyGreen": 0xC0DCC0, "clSkyBlue": 0xF0CAA6, "clCream": 0xF0FBFF,
    "clMedGray": 0xA4A0A0, "clLtGray": 0xC0C0C0, "clDkGray": 0x808080,
}
_NAME_CASE = {n.lower(): n for n in list(SYS_COLORS) + list(STD_COLORS)}

# the colours of QuickPlay's colour boxes, in their order (shown without "cl")
QP_PALETTE = ["clBlack", "clMaroon", "clGreen", "clOlive", "clNavy", "clPurple", "clTeal",
              "clGray", "clSilver", "clRed", "clLime", "clYellow", "clBlue", "clFuchsia",
              "clAqua", "clWhite", "clMoneyGreen", "clSkyBlue", "clCream", "clMedGray",
              ] + list(SYS_COLORS)
CUSTOM_LABEL = "(own colour)"


def canonical_name(name):
    return _NAME_CASE.get(name.strip().lower())


def sys_color_rgb(index):
    """0xRRGGBB of a Windows system colour"""
    if sys.platform == "win32":
        try:
            import ctypes
            bgr = ctypes.windll.user32.GetSysColor(index)
            return ((bgr & 0xFF) << 16) | (bgr & 0xFF00) | ((bgr >> 16) & 0xFF)
        except Exception:
            pass
    return SYS_FALLBACK.get(index, 0x808080)


def bgr_to_hex(bgr):
    return "#%02x%02x%02x" % (bgr & 0xFF, (bgr >> 8) & 0xFF, (bgr >> 16) & 0xFF)


def hex_to_bgr(text):
    v = int(text.strip().lstrip("#"), 16)
    return ((v & 0xFF) << 16) | (v & 0xFF00) | ((v >> 16) & 0xFF)


def is_valid_color(value):
    value = (value or "").strip()
    if canonical_name(value):
        return True
    return re.fullmatch(r"#[0-9a-fA-F]{6}", value) is not None


def parse_tcolor(text):
    """Delphi colour (name, $hex or number, as StringToColor reads it) ->
    preset value: '#rrggbb' or a system colour name.  None if unreadable."""
    text = (text or "").strip()
    if not text:
        return None
    name = canonical_name(text)
    if name:
        return name if name in SYS_COLORS else bgr_to_hex(STD_COLORS[name])
    try:
        if text.startswith("$"):
            v = int(text[1:], 16)
        elif text.lower().startswith("0x"):
            v = int(text[2:], 16)
        else:
            v = int(text)
    except ValueError:
        return None
    v &= 0xFFFFFFFF
    if (v & 0xFF000000) == 0xFF000000:
        index = v & 0xFF
        for n, i in SYS_COLORS.items():
            if i == index:
                return n
        return bgr_to_hex(sys_color_rgb(index))
    if v & 0xFF000000:        # clNone / clDefault and the like
        return None
    return bgr_to_hex(v)


def color_brightness_hex(rgb_hex):
    """brightness 0..255 of '#rrggbb'"""
    v = int(rgb_hex[1:], 16)
    return ((v >> 16) * 299 + ((v >> 8) & 0xFF) * 587 + (v & 0xFF) * 114) // 1000


def color_to_rgb_hex(value):
    """preset colour value -> '#rrggbb' for the screen"""
    name = canonical_name(value or "")
    if name in SYS_COLORS:
        rgb = sys_color_rgb(SYS_COLORS[name])
        return "#%06x" % rgb
    if name in STD_COLORS:
        return bgr_to_hex(STD_COLORS[name])
    if is_valid_color(value):
        return value.strip().lower()
    return "#808080"


def to_ini_value(kind, value):
    """preset value -> text for settings.ini"""
    value = (value or "").strip()
    if kind == "tcolor_s":
        name = canonical_name(value)
        if name:
            return name
        return "$%08X" % hex_to_bgr(value)
    if kind == "tcolor_i":
        name = canonical_name(value)
        if name in SYS_COLORS:
            v = 0xFF000000 | SYS_COLORS[name]
        elif name in STD_COLORS:
            v = STD_COLORS[name]
        else:
            v = hex_to_bgr(value)
        if v >= 0x80000000:
            v -= 0x100000000
        return str(v)
    if kind == "bool":
        return "1" if value in ("1", "true", "True") else "0"
    if kind in ("int", "readable"):
        return str(int(value))
    return value


def from_ini_value(kind, text):
    """text from settings.ini -> preset value (None if unreadable)"""
    if text is None:
        return None
    if kind in ("tcolor_s", "tcolor_i"):
        return parse_tcolor(text)
    if kind == "bool":
        return "1" if text.strip().lower() in ("1", "true", "-1") else "0"
    if kind in ("int", "readable"):
        try:
            return str(int(text.strip()))
        except ValueError:
            return None
    if kind == "style":
        return text.strip()
    return text


def check_value(kind, value):
    """error text, or '' if the value can be written"""
    value = (value or "").strip()
    if kind in ("tcolor_s", "tcolor_i"):
        return "" if is_valid_color(value) else "colour must be #rrggbb or a cl name"
    if kind == "int":
        return "" if re.fullmatch(r"-?\d+", value) else "number expected"
    if kind == "font":
        return "" if value else "font name expected"
    if kind == "readable":
        return "" if value in ("0", "1", "2") else "0, 1 or 2 expected"
    return ""


# ------------------------------------------------------------
# settings.ini as text: only the changed lines are touched
# ------------------------------------------------------------

_SECTION_RE = re.compile(r"^\s*\[(.*)\]\s*$")


class IniText:
    """An ini file edited line by line.  Keeps encoding, line ends, order,
    comments and all other keys exactly as they are."""

    def __init__(self, path):
        self.path = path
        raw = open(path, "rb").read() if os.path.exists(path) else b""
        if raw.startswith(b"\xef\xbb\xbf"):
            self.encoding = "utf-8-sig"
        elif raw.startswith(b"\xff\xfe") or raw.startswith(b"\xfe\xff"):
            self.encoding = "utf-16"
        else:
            self.encoding = "cp1252"   # ANSI, as QuickPlay writes it
        text = raw.decode(self.encoding, errors="replace")
        self.newline = "\r\n" if "\r\n" in text or not text else "\n"
        self.lines = text.splitlines()

    def _section_range(self, section):
        """(index of the header, index after the last line) or None"""
        start = None
        for i, line in enumerate(self.lines):
            m = _SECTION_RE.match(line)
            if m:
                if start is not None:
                    return start, i
                if m.group(1).strip().lower() == section.lower():
                    start = i
        return (start, len(self.lines)) if start is not None else None

    def _find_key(self, section, key):
        rng = self._section_range(section)
        if rng is None:
            return rng, None
        for i in range(rng[0] + 1, rng[1]):
            line = self.lines[i]
            if "=" in line and not line.lstrip().startswith(";"):
                if line.split("=", 1)[0].strip().lower() == key.lower():
                    return rng, i
        return rng, None

    def get(self, section, key):
        _rng, i = self._find_key(section, key)
        if i is None:
            return None
        return self.lines[i].split("=", 1)[1]

    def set(self, section, key, value):
        rng, i = self._find_key(section, key)
        if i is not None:
            name = self.lines[i].split("=", 1)[0]
            self.lines[i] = f"{name}={value}"
            return
        if rng is None:
            if self.lines and self.lines[-1].strip():
                self.lines.append("")
            self.lines.append(f"[{section}]")
            self.lines.append(f"{key}={value}")
            return
        last = rng[0]
        for j in range(rng[0] + 1, rng[1]):
            if self.lines[j].strip():
                last = j
        self.lines.insert(last + 1, f"{key}={value}")

    def delete(self, section, key):
        _rng, i = self._find_key(section, key)
        if i is not None:
            del self.lines[i]

    def save(self, path=None):
        text = self.newline.join(self.lines) + self.newline
        with open(path or self.path, "wb") as f:
            f.write(text.encode(self.encoding, errors="replace"))


# ------------------------------------------------------------
# Presets (themes.ini)
# ------------------------------------------------------------

def read_simple_ini(path):
    """{section: {key: value}} of a small UTF-8 ini file (keys keep their case)"""
    data = {}
    if not os.path.exists(path):
        return data
    section = None
    with open(path, "r", encoding="utf-8-sig", errors="replace") as f:
        for line in f:
            line = line.rstrip("\r\n")
            if not line.strip() or line.lstrip().startswith((";", "#")):
                continue
            m = _SECTION_RE.match(line)
            if m:
                section = m.group(1).strip()
                data.setdefault(section, {})
            elif section is not None and "=" in line:
                k, v = line.split("=", 1)
                data[section][k.strip()] = v
    return data


# order of the presets: 1 = Dark, Big, Blue first (until Dec. 2026),
# 2 = Default, Big Fonts, Normal Fonts, Dark, Blue, then the tiled ones
PRESET_LAYOUT = 2


def move_layout1_presets(data):
    """themes.ini of the first order: every preset moves to its new place, none
    is lost (Dark 1->4, Big 2->2, Blue 3->5, 4..15 -> 6..17, own 16..20 -> 18..22)."""
    def new_place(old):
        if old <= 3:
            return {1: 4, 2: 2, 3: 5}[old]
        return old + 2
    moved = {k: v for k, v in data.items() if not k.startswith("Preset")}
    for k, v in data.items():
        if k.startswith("Preset") and k[6:].isdigit():
            moved[f"Preset{new_place(int(k[6:]))}"] = v
    return moved


class PresetStore:
    def __init__(self, path=PRESET_FILE):
        self.path = path
        self.presets = []         # [(name, {field id: value})]
        self.modified = set()     # indexes of presets changed in the switcher
        self.backup = None        # {field id: value or None} - the original look
        self.warnings = []
        self.load()

    def load(self):
        """A predefined preset (1-17) comes from this script unless it was
        changed in the switcher (Modified=1 in themes.ini) - so new versions of
        the predefined presets arrive by themselves."""
        data = read_simple_ini(self.path)
        if data.get("Settings", {}).get("Layout", "1").strip() == "1":
            data = move_layout1_presets(data)
        self.presets = []
        self.modified = set()
        for n in range(1, PRESET_COUNT + 1):
            sec = data.get(f"Preset{n}")
            changed = sec is not None and sec.get("Modified", "0").strip() == "1"
            if n in BUILTIN_PRESETS and not changed:
                name, values = BUILTIN_PRESETS[n]
                self.presets.append((name, dict(values)))
                continue
            if sec is None:
                self.presets.append((f"Preset {n}", {}))
                continue
            name = sec.get("Name", f"Preset {n}").strip() or f"Preset {n}"
            values = {}
            for k, v in sec.items():
                if k in ("Name", "Modified"):
                    continue
                if k in FIELD_BY_ID:
                    values[k] = v
                else:
                    self.warnings.append(f"unknown setting {k} in Preset{n}")
            self.presets.append((name, values))
            if changed:
                self.modified.add(n - 1)
        if "Backup" in data:
            self.backup = {k: (None if v == "<none>" else v)
                           for k, v in data["Backup"].items() if k in FIELD_BY_ID}

    def save(self):
        out = ["; QuickPlay Theme Switcher presets (made by theme_switcher.py).",
               "; Colours: #rrggbb or a Delphi colour name (e.g. clBtnFace).",
               "; Settings that are missing stay as they are when a preset is applied.",
               "",
               "[Settings]",
               f"Layout={PRESET_LAYOUT}",
               ""]
        for n, (name, values) in enumerate(self.presets, 1):
            out.append(f"[Preset{n}]")
            out.append(f"Name={name}")
            if n - 1 in self.modified or n not in BUILTIN_PRESETS:
                out.append("Modified=1")
            for fid in FIELD_BY_ID:          # always in page order
                if fid in values:
                    out.append(f"{fid}={values[fid]}")
            out.append("")
        if self.backup is not None:
            out.append("; settings.ini values before the first 'Apply' (<none> = key was missing)")
            out.append("[Backup]")
            for fid in FIELD_BY_ID:
                if fid in self.backup:
                    v = self.backup[fid]
                    out.append(f"{fid}={'<none>' if v is None else v}")
            out.append("")
        tmp = self.path + ".tmp"
        with open(tmp, "w", encoding="utf-8", newline="\r\n") as f:
            f.write("\n".join(out))
        os.replace(tmp, self.path)


# ------------------------------------------------------------
# QuickPlay installation
# ------------------------------------------------------------

def find_qp(arg=""):
    """QuickPlay folder: the argument, the folder above this tools folder
    (the one with dats\\systems.dat) or QPDir= in tools\\paths.ini."""
    def is_qp(p):
        return p and os.path.isfile(os.path.join(p, "dats", "systems.dat"))
    if arg and is_qp(arg):
        return os.path.abspath(arg)
    p = SCRIPTDIR
    for _ in range(6):
        if is_qp(p):
            return p
        new = os.path.dirname(p)
        if new == p:
            break
        p = new
    for folder in (os.path.dirname(SCRIPTDIR), SCRIPTDIR):
        data = read_simple_ini(os.path.join(folder, "paths.ini"))
        qp = data.get("Paths", {}).get("QPDir", "").strip().strip('"')
        if is_qp(qp):
            return os.path.abspath(qp)
    return ""


def read_current(settings_path):
    """{field id: preset value or None} of the current settings.ini"""
    ini = IniText(settings_path)
    result = {}
    for fid, (section, key, _t, kind) in FIELD_BY_ID.items():
        result[fid] = from_ini_value(kind, ini.get(section, key))
    return result


def effective_value(fid, preset_values, current):
    """what QuickPlay will use after applying the preset"""
    if fid in preset_values:
        return preset_values[fid]
    if current.get(fid) is not None:
        return current[fid]
    return QP_DEFAULTS.get(fid.split(".", 1)[1], "")


def apply_values(settings_path, values, store):
    """Writes the preset values into settings.ini.  Before the first apply the
    original values of all settings are kept in the store's backup, and every
    time the previous settings.ini is copied to settings.ini.themebak."""
    ini = IniText(settings_path)
    if store.backup is None:
        store.backup = {fid: ini.get(s, k) for fid, (s, k, _t, _kind) in FIELD_BY_ID.items()}
        store.save()
    else:
        # settings that are newer than the backup (e.g. the style): keep their
        # value from before the first preset that changes them
        new = [fid for fid in values if fid not in store.backup]
        for fid in new:
            store.backup[fid] = ini.get(*FIELD_BY_ID[fid][:2])
        if new:
            store.save()
    shutil.copy2(settings_path, settings_path + ".themebak")
    qp_dir = os.path.dirname(os.path.dirname(os.path.abspath(settings_path)))
    for fid, value in values.items():
        section, key, _t, kind = FIELD_BY_ID[fid]
        if kind == "file":
            value = resolve_image_path(qp_dir, value)
        ini.set(section, key, to_ini_value(kind, value))
    ini.save()


def restore_backup(settings_path, store):
    ini = IniText(settings_path)
    shutil.copy2(settings_path, settings_path + ".themebak")
    for fid, value in store.backup.items():
        section, key, _t, _kind = FIELD_BY_ID[fid]
        if value is None:
            ini.delete(section, key)
        else:
            ini.set(section, key, value)
    ini.save()


# ------------------------------------------------------------
# Running QuickPlay (Windows)
# ------------------------------------------------------------

def qp_processes(qp_dir):
    """[(pid, exe path)] of the programs running from the QuickPlay folder"""
    if sys.platform != "win32":
        return []
    import ctypes
    from ctypes import wintypes

    class PROCESSENTRY32W(ctypes.Structure):
        _fields_ = [("dwSize", wintypes.DWORD), ("cntUsage", wintypes.DWORD),
                    ("th32ProcessID", wintypes.DWORD),
                    ("th32DefaultHeapID", ctypes.c_size_t),
                    ("th32ModuleID", wintypes.DWORD), ("cntThreads", wintypes.DWORD),
                    ("th32ParentProcessID", wintypes.DWORD),
                    ("pcPriClassBase", ctypes.c_long), ("dwFlags", wintypes.DWORD),
                    ("szExeFile", ctypes.c_wchar * 260)]

    k32 = ctypes.windll.kernel32
    k32.CreateToolhelp32Snapshot.restype = wintypes.HANDLE
    k32.OpenProcess.restype = wintypes.HANDLE
    snap = k32.CreateToolhelp32Snapshot(2, 0)        # TH32CS_SNAPPROCESS
    if not snap or snap == wintypes.HANDLE(-1).value:
        return []
    found = []
    want = os.path.normcase(os.path.abspath(qp_dir))
    try:
        entry = PROCESSENTRY32W()
        entry.dwSize = ctypes.sizeof(entry)
        ok = k32.Process32FirstW(snap, ctypes.byref(entry))
        while ok:
            pid = entry.th32ProcessID
            h = k32.OpenProcess(0x1000, False, pid)  # PROCESS_QUERY_LIMITED_INFORMATION
            if h:
                try:
                    buf = ctypes.create_unicode_buffer(1024)
                    size = wintypes.DWORD(1024)
                    if k32.QueryFullProcessImageNameW(h, 0, buf, ctypes.byref(size)):
                        exe = buf.value
                        if os.path.normcase(os.path.dirname(exe)) == want:
                            found.append((pid, exe))
                finally:
                    k32.CloseHandle(h)
            ok = k32.Process32NextW(snap, ctypes.byref(entry))
    finally:
        k32.CloseHandle(snap)
    return found


def close_windows_of(pids):
    """asks the programs to close (as if their window was closed)"""
    if sys.platform != "win32" or not pids:
        return
    import ctypes
    from ctypes import wintypes
    user32 = ctypes.windll.user32
    pids = set(pids)
    handles = []

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def callback(hwnd, _lparam):
        pid = wintypes.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        if pid.value in pids and user32.IsWindowVisible(hwnd):
            handles.append(hwnd)
        return True

    user32.EnumWindows(callback, 0)
    for hwnd in handles:
        user32.PostMessageW(hwnd, 0x0010, 0, 0)        # WM_CLOSE


# ------------------------------------------------------------
# Window
# ------------------------------------------------------------

try:
    import tkinter as tk
    from tkinter import colorchooser, filedialog, font as tkfont, messagebox, simpledialog, ttk
except ImportError:          # the functions above still work without tkinter
    tk = None


PREVIEW_W, PREVIEW_H = 300, 330


class FieldRow:
    """One setting on a page: 'Set' box, title and the value widget(s)."""

    def __init__(self, app, parent, row, fid):
        self.app = app
        self.fid = fid
        _s, _k, title, kind = FIELD_BY_ID[fid]
        self.kind = kind
        # an image with its 'on' switch in the same row (IMAGE_SWITCH)
        self.on_fid = f"{_s}.{IMAGE_SWITCH[_k]}" if _k in IMAGE_SWITCH else None
        self.set_var = tk.BooleanVar()
        self.value_var = tk.StringVar()
        self.check = ttk.Checkbutton(parent, variable=self.set_var, command=self.on_set)
        self.check.grid(row=row, column=0, sticky="w")
        ttk.Label(parent, text=title).grid(row=row, column=1, sticky="w", padx=(0, 8))
        box = ttk.Frame(parent)
        box.grid(row=row, column=2, sticky="ew", pady=1)
        box.columnconfigure(1, weight=1)
        self.widgets = []
        if kind in ("tcolor_s", "tcolor_i"):
            self.swatch = tk.Label(box, width=3, relief="solid", borderwidth=1)
            self.swatch.grid(row=0, column=0, padx=(0, 4))
            self.swatch.bind("<Button-1>", lambda e: self.pick_color())
            entry = ttk.Entry(box, textvariable=self.value_var, width=16)
            entry.grid(row=0, column=1, sticky="w")
            button = ttk.Button(box, text="...", width=3, command=self.pick_color)
            button.grid(row=0, column=2, padx=(4, 0))
            self.widgets += [entry, button]
            # quick choice: the colours QuickPlay offers itself
            self.palette_var = tk.StringVar()
            self.palette = ttk.Combobox(box, textvariable=self.palette_var, state="readonly",
                                        width=22, height=16, values=[n[2:] for n in QP_PALETTE],
                                        postcommand=lambda: self.palette.after_idle(
                                            self.colour_palette_list))
            self.palette.grid(row=0, column=3, padx=(6, 0))
            self.palette.bind("<<ComboboxSelected>>", self.on_palette)
            box.columnconfigure(1, weight=0)
            box.columnconfigure(4, weight=1)
        elif kind == "font":
            combo = ttk.Combobox(box, textvariable=self.value_var, values=app.font_names,
                                 width=26)
            combo.grid(row=0, column=0, columnspan=2, sticky="w")
            self.widgets.append(combo)
        elif kind == "int":
            spin = ttk.Spinbox(box, textvariable=self.value_var, from_=0, to=72, width=6)
            spin.grid(row=0, column=0, sticky="w")
            self.widgets.append(spin)
        elif kind == "bool":
            self.bool_var = tk.BooleanVar()
            cb = ttk.Checkbutton(box, text="on", variable=self.bool_var,
                                 command=lambda: self.value_var.set(
                                     "1" if self.bool_var.get() else "0"))
            cb.grid(row=0, column=0, sticky="w")
            self.widgets.append(cb)
        elif kind == "readable":
            self.choice_var = tk.StringVar()
            combo = ttk.Combobox(box, textvariable=self.choice_var, values=READABLE_CHOICES,
                                 state="readonly", width=16)
            combo.grid(row=0, column=0, sticky="w")
            combo.bind("<<ComboboxSelected>>", lambda e: self.value_var.set(
                str(READABLE_CHOICES.index(self.choice_var.get()))))
            self.widgets.append(combo)
        elif kind == "style":
            self.choice_var = tk.StringVar()
            combo = ttk.Combobox(box, textvariable=self.choice_var, state="readonly", width=34,
                                 postcommand=lambda: combo.configure(
                                     values=[NO_STYLE] + list_styles(app.qp_dir)))
            combo.grid(row=0, column=0, sticky="w")
            combo.bind("<<ComboboxSelected>>", lambda e: self.value_var.set(
                "" if self.choice_var.get() == NO_STYLE else self.choice_var.get()))
            self.widgets.append(combo)
        elif kind == "file":
            if self.on_fid:
                self.on_var = tk.BooleanVar()
                on_box = ttk.Checkbutton(box, text="on", variable=self.on_var,
                                         command=self.on_switch)
                on_box.grid(row=0, column=0, sticky="w", padx=(0, 6))
                self.widgets.append(on_box)
            entry = ttk.Entry(box, textvariable=self.value_var, width=30)
            entry.grid(row=0, column=1, sticky="ew")
            button = ttk.Button(box, text="...", width=3, command=self.pick_file)
            button.grid(row=0, column=2, padx=(4, 0))
            self.widgets += [entry, button]
        self.value_var.trace_add("write", lambda *a: self.on_value())

    # the value shown is the preset's value, or (greyed) the current one
    def show(self, preset_values, current):
        self.app.loading = True
        try:
            is_set = self.fid in preset_values or \
                (self.on_fid is not None and self.on_fid in preset_values)
            self.set_var.set(is_set)
            self.value_var.set(effective_value(self.fid, preset_values, current) or "")
            if self.on_fid:
                self.on_var.set(effective_value(self.on_fid, preset_values, current) == "1")
            if self.kind == "bool":
                self.bool_var.set(self.value_var.get() == "1")
            self.update_state()
        finally:
            self.app.loading = False

    def update_state(self):
        state = "normal" if self.set_var.get() else "disabled"
        for w in self.widgets:
            try:
                if state == "normal" and isinstance(w, ttk.Combobox) and \
                        self.kind in ("readable", "style"):
                    w.configure(state="readonly")
                else:
                    w.configure(state=state)
            except tk.TclError:
                pass
        if self.kind == "readable":
            v = self.value_var.get()
            self.choice_var.set(READABLE_CHOICES[int(v)] if v in ("0", "1", "2") else "")
        if self.kind == "style":
            v = self.value_var.get()
            self.choice_var.set((v or NO_STYLE) + (
                "" if style_available(self.app.qp_dir, v) else STYLE_MISSING))
        if hasattr(self, "swatch"):
            value = self.value_var.get()
            self.swatch.configure(background=color_to_rgb_hex(value)
                                  if is_valid_color(value) else "#808080")
            name = canonical_name(value)
            if not name:      # an own colour that happens to be a palette colour
                for n in STD_COLORS:
                    if n in QP_PALETTE and is_valid_color(value) and \
                            bgr_to_hex(STD_COLORS[n]) == value.strip().lower():
                        name = n
                        break
            self.palette_var.set(name[2:] if name in QP_PALETTE else CUSTOM_LABEL)
            self.palette.configure(state="readonly" if self.set_var.get() else "disabled")

    def colour_palette_list(self):
        """shows every colour of the opened list in its own colour"""
        try:
            popdown = str(self.palette.tk.call("ttk::combobox::PopdownWindow", self.palette))
            lb = popdown + ".f.l"
            for i, name in enumerate(QP_PALETTE):
                back = color_to_rgb_hex(name)
                fore = "#000000" if color_brightness_hex(back) >= 128 else "#ffffff"
                self.palette.tk.call(lb, "itemconfigure", i, "-background", back,
                                     "-foreground", fore)
        except tk.TclError:
            pass          # then the list is just not coloured

    def on_palette(self, _event=None):
        label = self.palette_var.get()
        for n in QP_PALETTE:
            if n[2:] == label:
                self.value_var.set(n)
                break

    def on_set(self):
        self.update_state()
        self.app.field_changed(self)

    def on_value(self):
        if self.kind == "bool" and hasattr(self, "bool_var"):
            self.bool_var.set(self.value_var.get() == "1")
        self.update_state()
        if not self.app.loading:
            self.app.field_changed(self)

    def on_switch(self):
        if not self.app.loading:
            self.app.field_changed(self)

    def pick_color(self):
        if not self.set_var.get():
            self.set_var.set(True)
            self.update_state()
        start = color_to_rgb_hex(self.value_var.get())
        result = colorchooser.askcolor(color=start, parent=self.app.root,
                                       title=FIELD_BY_ID[self.fid][2])
        if result and result[1]:
            self.value_var.set(result[1].lower())

    def pick_file(self):
        path = filedialog.askopenfilename(
            parent=self.app.root, title="Background image",
            filetypes=[("Images", "*.bmp *.jpg *.jpeg *.png *.gif"), ("All files", "*.*")])
        if path:
            self.value_var.set(os.path.normpath(path))


class SwitcherApp:

    def __init__(self, root, qp_dir):
        self.root = root
        self.qp_dir = qp_dir
        self.settings_path = os.path.join(qp_dir, "dats", "settings.ini")
        self.store = PresetStore()
        self.current = read_current(self.settings_path)
        self.index = 0
        self.loading = False
        self.rows = []
        self.copy_targets = []        # [(combobox, variable)] - "Copy to" preset lists
        self.restart_exe = None
        self.wait_until = 0
        self.pending = None           # ("apply", values) or ("restore", None)
        families = sorted({f for f in tkfont.families(root) if not f.startswith("@")},
                          key=str.lower)
        self.font_names = families
        self.build_ui()
        self.fill_preset_list()
        self.select_preset(0)
        self.root.protocol("WM_DELETE_WINDOW", self.on_close)
        if self.store.warnings:
            self.set_info("themes.ini: " + "; ".join(self.store.warnings[:3]))

    # --- building the window ---

    def build_ui(self):
        self.root.title(f"{TITLE} - {self.qp_dir}")
        self.root.columnconfigure(1, weight=1)
        self.root.rowconfigure(0, weight=1)

        left = ttk.Frame(self.root, padding=(8, 8, 4, 8))
        left.grid(row=0, column=0, sticky="ns")
        ttk.Label(left, text="Presets").grid(row=0, column=0, sticky="w")
        self.preset_list = tk.Listbox(left, height=PRESET_COUNT, width=30,
                                      exportselection=False, activestyle="none")
        self.preset_list.grid(row=1, column=0, sticky="nsew")
        self.preset_list.bind("<<ListboxSelect>>", self.on_preset_selected)
        self.preset_list.bind("<Double-ButtonRelease-1>", self.on_preset_double_click)
        buttons = ttk.Frame(left)
        buttons.grid(row=2, column=0, sticky="ew", pady=(6, 0))
        buttons.columnconfigure(0, weight=1)
        ttk.Button(buttons, text="Rename...", command=self.rename_preset).grid(
            row=0, column=0, sticky="ew")
        ttk.Button(buttons, text="Take current look", command=self.take_current).grid(
            row=1, column=0, sticky="ew", pady=(4, 0))
        self.restore_button = ttk.Button(buttons, text="Restore original look",
                                         command=self.restore)
        self.restore_button.grid(row=2, column=0, sticky="ew", pady=(4, 0))
        ttk.Label(left, text="Ticked settings are set by the\npreset, all others stay as they\n"
                  "are (shown grey).", foreground="#555555", justify="left").grid(
            row=3, column=0, sticky="w", pady=(10, 0))

        middle = ttk.Frame(self.root, padding=(4, 8, 4, 8))
        middle.grid(row=0, column=1, sticky="nsew")
        middle.rowconfigure(0, weight=1)
        middle.columnconfigure(0, weight=1)
        self.notebook = ttk.Notebook(middle)
        self.notebook.grid(row=0, column=0, sticky="nsew")
        for section, title in LISTS:
            page = ttk.Frame(self.notebook, padding=8)
            page.columnconfigure(2, weight=1)
            self.notebook.add(page, text=title)
            r = 0
            ttk.Label(page, text="Set", foreground="#555555").grid(row=r, column=0, sticky="w")
            r += 1
            for key, _t, _kind in LIST_FIELDS:
                if key in SWITCH_KEYS:      # in the row of its image
                    continue
                self.rows.append(FieldRow(self, page, r, f"{section}.{key}"))
                r += 1
            for s, key, _t, _kind in LIST_EXTRAS.get(section, []):
                self.rows.append(FieldRow(self, page, r, f"{s}.{key}"))
                r += 1
            self.add_copy_row(page, r, section)
        page = ttk.Frame(self.notebook, padding=8)
        page.columnconfigure(2, weight=1)
        self.notebook.add(page, text="Media Panel")
        ttk.Label(page, text="Set", foreground="#555555").grid(row=0, column=0, sticky="w")
        r = 1
        for s, key, _t, _kind in MEDIA_FIELDS:
            if key in SWITCH_KEYS:          # in the row of its image
                continue
            self.rows.append(FieldRow(self, page, r, f"{s}.{key}"))
            r += 1
        self.add_copy_row(page, r, MEDIA_TAB)
        page = ttk.Frame(self.notebook, padding=8)
        page.columnconfigure(2, weight=1)
        self.notebook.add(page, text=PAGE_TITLES[WINDOW_TAB])
        ttk.Label(page, text="Set", foreground="#555555").grid(row=0, column=0, sticky="w")
        for r, (s, key, _t, _kind) in enumerate(WINDOW_FIELDS, 1):
            self.rows.append(FieldRow(self, page, r, f"{s}.{key}"))
        ttk.Label(page, foreground="#555555", justify="left", wraplength=460, text=(
            "The style changes the window, menus, tabs, bars and dialogs of QuickPlay. The "
            "lists and the media panel keep the colours of the other pages. Not shown in "
            "the preview.\n\nThe styles are the .vsf files in the folder styles of QuickPlay "
            "(see readme.txt there).")).grid(
            row=len(WINDOW_FIELDS) + 1, column=1, columnspan=2, sticky="w", pady=(10, 0))
        self.add_copy_row(page, len(WINDOW_FIELDS) + 2, WINDOW_TAB)

        right = ttk.LabelFrame(self.root, text="Preview", padding=6)
        right.grid(row=0, column=2, sticky="n", padx=(4, 8), pady=8)
        self.preview = tk.Canvas(right, width=PREVIEW_W, height=PREVIEW_H,
                                 highlightthickness=0, background="#f0f0f0")
        self.preview.grid(row=0, column=0)

        bottom = ttk.Frame(self.root, padding=(8, 0, 8, 8))
        bottom.grid(row=1, column=0, columnspan=3, sticky="ew")
        bottom.columnconfigure(0, weight=1)
        self.info_var = tk.StringVar()
        ttk.Label(bottom, textvariable=self.info_var, foreground="#555555").grid(
            row=0, column=0, sticky="w")
        self.apply_button = ttk.Button(bottom, text="Apply preset", command=self.apply)
        self.apply_button.grid(row=0, column=1, padx=4)
        ttk.Button(bottom, text="Close", command=self.on_close).grid(row=0, column=2)

    def add_copy_row(self, page, row, tab):
        """'Copy to all tabs' on the left, 'Copy to' with a list of the other
        presets on the right (copies this page into that preset)."""
        page.rowconfigure(row, weight=1)
        if tab in TAB_TITLES:
            ttk.Button(page, text="Copy to all tabs",
                       command=lambda: self.copy_to_tabs(tab, None)).grid(
                row=row, column=0, columnspan=2, sticky="sw", pady=(10, 0))
        box = ttk.Frame(page)
        box.grid(row=row, column=2, sticky="se", pady=(10, 0))
        var = tk.StringVar()
        ttk.Label(box, text="Copy page to preset").grid(row=0, column=0, padx=(0, 4))
        combo = ttk.Combobox(box, textvariable=var, state="readonly", width=18)
        combo.grid(row=0, column=1)
        ttk.Button(box, text="Copy", command=lambda: self.copy_to_preset(tab, var.get())).grid(
            row=0, column=2, padx=(4, 0))
        self.copy_targets.append((combo, var))

    def fill_copy_targets(self):
        """the other presets in the 'Copy page to preset' lists"""
        names = [f"{n}  {name}" for n, (name, _v) in enumerate(self.store.presets, 1)
                 if n - 1 != self.index]
        for combo, var in self.copy_targets:
            combo.configure(values=names)
            if var.get() not in names:
                var.set("")

    def page_fields(self, tab):
        """the settings shown on a page"""
        if tab == MEDIA_TAB:
            return [f"{s}.{k}" for s, k, _t, _kind in MEDIA_FIELDS]
        if tab == WINDOW_TAB:
            return [f"{s}.{k}" for s, k, _t, _kind in WINDOW_FIELDS]
        return ([f"{tab}.{k}" for k, _t, _kind in LIST_FIELDS] +
                [f"{s}.{k}" for s, k, _t, _kind in LIST_EXTRAS.get(tab, [])])

    def copy_to_preset(self, tab, choice):
        if not choice:
            messagebox.showinfo(TITLE, "Choose the preset to copy to.", parent=self.root)
            return
        target = int(choice.split()[0]) - 1
        tname = self.store.presets[target][0]
        if not messagebox.askyesno(
                TITLE, f"Copy the page \"{PAGE_TITLES[tab]}\" of \"{self.store.presets[self.index][0]}\" "
                f"to preset {target + 1} \"{tname}\"?\n\nThe settings of this page in "
                f"\"{tname}\" are replaced.", parent=self.root):
            return
        source = self.values()
        dest = self.store.presets[target][1]
        for fid in self.page_fields(tab):
            if fid in source:
                dest[fid] = source[fid]
            else:
                dest.pop(fid, None)
        self.mark_changed(target)
        self.save_presets()
        self.set_info(f"\"{PAGE_TITLES[tab]}\" copied to preset {target + 1} \"{tname}\".")

    def set_info(self, text):
        self.info_var.set(text)

    # --- presets ---

    def fill_preset_list(self):
        self.preset_list.delete(0, "end")
        for n, (name, _values) in enumerate(self.store.presets, 1):
            self.preset_list.insert("end", f"{n:2d}  {name}")
        self.preset_list.selection_clear(0, "end")
        self.preset_list.selection_set(self.index)
        self.restore_button.configure(
            state="normal" if self.store.backup is not None else "disabled")
        self.fill_copy_targets()

    def on_preset_selected(self, _event=None):
        sel = self.preset_list.curselection()
        if sel and sel[0] != self.index:
            self.select_preset(sel[0])

    def select_preset(self, index):
        self.index = index
        values = self.store.presets[index][1]
        for row in self.rows:
            row.show(values, self.current)
        self.draw_preview()
        self.fill_copy_targets()
        self.set_info(f"{len(values)} settings set by \"{self.store.presets[index][0]}\".")

    def values(self):
        return self.store.presets[self.index][1]

    def field_changed(self, row):
        values = self.values()
        self.mark_changed()
        if row.set_var.get():
            values[row.fid] = row.value_var.get().strip()
            if row.on_fid:
                values[row.on_fid] = "1" if row.on_var.get() else "0"
            self.turn_off_classic(values)
        else:
            values.pop(row.fid, None)
            if row.on_fid:
                values.pop(row.on_fid, None)
            self.loading = True
            row.value_var.set(effective_value(row.fid, values, self.current) or "")
            if row.on_fid:
                row.on_var.set(effective_value(row.on_fid, values, self.current) == "1")
            self.loading = False
            row.update_state()
        self.draw_preview()
        self.save_presets()

    def turn_off_classic(self, values):
        """The media panel's text settings only count without the original white
        text fields (QuickPlay 4.7), which are on at the moment: the preset then
        turns them off too."""
        if text_fields_need_modern(values, self.current):
            values[CLASSIC_FIELD] = "0"
            for row in self.rows:
                if row.fid == CLASSIC_FIELD:
                    row.show(values, self.current)
            self.set_info("'Original white text fields' is on in QuickPlay - the preset "
                          "now turns it off, else the text settings would be ignored.")

    def mark_changed(self, index=None):
        self.store.modified.add(self.index if index is None else index)

    def save_presets(self):
        try:
            self.store.save()
        except OSError as e:
            self.set_info(f"Could not save themes.ini: {e}")

    def on_preset_double_click(self, event):
        """Double click on a preset applies it (not below the last one, and not
        while QuickPlay is being closed for another one)."""
        box = self.preset_list.bbox(self.index)
        if box and box[1] <= event.y < box[1] + box[3] and self.pending is None:
            self.apply()

    def rename_preset(self):
        name = simpledialog.askstring(TITLE, "Name of the preset:", parent=self.root,
                                      initialvalue=self.store.presets[self.index][0])
        if name and name.strip():
            self.store.presets[self.index] = (name.strip().replace("\n", " "), self.values())
            self.mark_changed()
            self.save_presets()
            self.fill_preset_list()

    def take_current(self):
        name = self.store.presets[self.index][0]
        if not messagebox.askyesno(
                TITLE, f"Fill \"{name}\" with the current look of QuickPlay (all settings)?\n\n"
                "Tip: QuickPlay saves changed settings when it closes.", parent=self.root):
            return
        self.current = read_current(self.settings_path)
        values = {}
        for fid in FIELD_BY_ID:
            v = effective_value(fid, {}, self.current)
            if v is not None and v != "":
                values[fid] = v
            elif FIELD_BY_ID[fid][3] in ("file", "style"):
                values[fid] = ""
        self.store.presets[self.index] = (name, values)
        self.mark_changed()
        self.save_presets()
        self.select_preset(self.index)

    def copy_to_tabs(self, source, targets):
        """copies the settings of page source to the targets (None: all others)"""
        if targets is None:
            targets = [t for t in TAB_TITLES if t != source]
        values = self.values()
        for target in targets:
            copy_page(values, source, target)
        self.mark_changed()
        self.turn_off_classic(values)
        self.save_presets()
        self.select_preset(self.index)
        names = ", ".join(TAB_TITLES[t] for t in targets) if len(targets) < 3 else "all tabs"
        extra = (" (media panel: background, text and font)"
                 if MEDIA_TAB in targets or source == MEDIA_TAB else "")
        self.set_info(f"Copied {TAB_TITLES[source]} to {names}{extra}. Row heights stay.")

    # --- preview ---

    def ev(self, fid):
        return effective_value(fid, self.values(), self.current)

    def draw_preview(self):
        c = self.preview
        c.delete("all")
        col = lambda fid: color_to_rgb_hex(self.ev(fid))

        def font(name_fid, size_fid, bold_fid=None):
            try:
                size = max(6, min(30, int(self.ev(size_fid) or 9)))
            except ValueError:
                size = 9
            weight = "bold" if bold_fid and self.ev(bold_fid) == "1" else "normal"
            return tkfont.Font(family=self.ev(name_fid) or "Segoe UI", size=size, weight=weight)

        # ROM list
        list_h = 165
        c.create_rectangle(0, 0, PREVIEW_W, list_h, fill=col("VTRoms.ColourBackground"),
                           outline="#808080")
        self.preview_tile(c, list_h)
        f = font("VTRoms.FontName", "VTRoms.FontSize", "VTRoms.FontBold")
        self._fonts = [f]
        try:
            row_h = max(int(self.ev("VTRoms.IconSize") or 20), f.metrics("linespace") + 4)
        except ValueError:
            row_h = 20
        games = ["Ikaruga (Japan)", "Battle Tanks (USA)", "Crosswords (Europe)",
                 "Defender (World)", "Elite (UK)", "Frogger (USA)"]
        y = 2
        for i, game in enumerate(games):
            if y + row_h > list_h:
                break
            text_color = col("VTRoms.FontColour")
            if i == 1:
                c.create_rectangle(2, y, PREVIEW_W - 2, y + row_h - 1,
                                   fill=col("VTRoms.ColourFocus"), outline="")
                text_color = "#ffffff"
            elif i == 3:
                c.create_rectangle(2, y, PREVIEW_W - 2, y + row_h - 1,
                                   fill=col("VTRoms.ColourUnFocus"), outline="")
            elif i == 2:
                text_color = col("VTRoms.ColourHotTrack")
            c.create_text(8, y + row_h // 2, text=game, anchor="w", fill=text_color, font=f)
            y += row_h
        c.create_text(PREVIEW_W - 6, list_h - 4, anchor="se", fill="#888888",
                      text="selected / hot track / inactive", font=("Segoe UI", 7))

        # media panel
        top = list_h + 6
        c.create_rectangle(0, top, PREVIEW_W, PREVIEW_H, fill=col("MediaPanel.BackColor"),
                           outline="#808080")
        c.create_rectangle(40, top + 8, PREVIEW_W - 40, top + 88, fill="#5a6e8c", outline="")
        c.create_text(PREVIEW_W // 2, top + 48, text="screenshot", fill="#dde4ee")
        # corner icon
        ix, iy = PREVIEW_W - 62, top + 10
        c.create_rectangle(ix, iy, ix + 18, iy + 18, fill=col("MediaPanel.IconBackColor"),
                           outline=col("MediaPanel.IconColor"))
        c.create_polygon(ix + 6, iy + 4, ix + 14, iy + 9, ix + 6, iy + 14,
                         fill=col("MediaPanel.IconColor"))
        classic = self.ev("MediaPanel.ClassicTextFields") == "1"
        text_back = "#ffffff" if classic else col("MediaPanel.TextBackColor")
        text_col = "#000000" if classic else col("MediaPanel.TextFontColor")
        c.create_rectangle(4, top + 96, PREVIEW_W - 4, PREVIEW_H - 4, fill=text_back,
                           outline="#a0a0a0")
        tf = (tkfont.Font(family="Tahoma", size=8) if classic else
              font("MediaPanel.TextFontName", "MediaPanel.TextFontSize"))
        self._fonts.append(tf)
        c.create_text(10, top + 100, anchor="nw", fill=text_col, font=tf, width=PREVIEW_W - 20,
                      text="Ikaruga\nTreasure, 2002\nShoot'em Up")

    def preview_tile(self, c, height):
        """the ROM list's background image, repeated as QuickPlay does"""
        self._tile = None
        if self.ev("VTRoms.EnableBGImage") != "1":
            return
        path = resolve_image_path(self.qp_dir, self.ev("VTRoms.BGImage"))
        if not path or not os.path.isfile(path):
            return
        try:
            img = tk.PhotoImage(file=path)      # PNG and GIF
        except tk.TclError:
            return
        if img.width() < 1 or img.height() < 1:
            return
        self._tile = img
        for y in range(0, height, img.height()):
            for x in range(0, PREVIEW_W, img.width()):
                c.create_image(x, y, image=img, anchor="nw")
        c.create_rectangle(0, height, PREVIEW_W, height + img.height(),
                           fill=c.cget("background"), outline="")

    # --- applying ---

    def check_values(self, values):
        errors = []
        for fid, value in values.items():
            kind = FIELD_BY_ID[fid][3]
            msg = check_value(kind, value)
            if msg:
                errors.append(f"{fid}: {msg}")
        return errors

    def apply(self):
        values = dict(self.values())
        if not values:
            messagebox.showinfo(TITLE, "This preset doesn't set anything yet.", parent=self.root)
            return
        errors = self.check_values(values)
        if errors:
            messagebox.showerror(TITLE, "Please correct:\n\n" + "\n".join(errors[:12]),
                                 parent=self.root)
            return
        style = values.get("Windows.VCLStyle", "")
        if not style_available(self.qp_dir, style):
            if not messagebox.askyesno(
                    TITLE, f"The style \"{style}\" is not in the folder styles of QuickPlay, so "
                    "the window will have the normal Windows look.\n\nApply the preset anyway?",
                    parent=self.root):
                return
        self.start_job(("apply", values))

    def restore(self):
        if self.store.backup is None:
            return
        if not messagebox.askyesno(TITLE, "Set the colours, fonts and style back to how they were "
                                   "before the first preset was applied?", parent=self.root):
            return
        self.start_job(("restore", None))

    def start_job(self, job):
        running = qp_processes(self.qp_dir)
        if running:
            if not messagebox.askyesno(
                    TITLE, "QuickPlay is running. It saves its settings when it closes and "
                    "would overwrite the theme.\n\nClose QuickPlay, apply the theme and start "
                    "QuickPlay again?", parent=self.root):
                return
            self.restart_exe = running[0][1]
            self.pending = job
            close_windows_of([pid for pid, _exe in running])
            self.wait_until = time.time() + 60
            self.set_busy(True)
            self.set_info("Waiting for QuickPlay to close...")
            self.root.after(500, self.wait_for_qp)
        else:
            self.restart_exe = None
            self.run_job(job)

    def set_busy(self, busy):
        state = "disabled" if busy else "normal"
        self.apply_button.configure(state=state)
        self.restore_button.configure(
            state="disabled" if busy or self.store.backup is None else "normal")

    def wait_for_qp(self):
        if qp_processes(self.qp_dir):
            if time.time() < self.wait_until:
                self.root.after(500, self.wait_for_qp)
                return
            self.set_busy(False)
            self.pending = None
            messagebox.showwarning(TITLE, "QuickPlay did not close (maybe a question is open "
                                   "in it). Close it yourself and apply again.",
                                   parent=self.root)
            self.set_info("Nothing was changed.")
            return
        job, self.pending = self.pending, None
        time.sleep(0.3)                  # let the file system settle
        self.run_job(job)
        self.set_busy(False)

    def run_job(self, job):
        kind, values = job
        try:
            if kind == "apply":
                apply_values(self.settings_path, values, self.store)
                text = f"\"{self.store.presets[self.index][0]}\" applied."
            else:
                restore_backup(self.settings_path, self.store)
                text = "Original look restored."
        except Exception as e:
            messagebox.showerror(TITLE, f"settings.ini could not be written:\n{e}",
                                 parent=self.root)
            return
        self.current = read_current(self.settings_path)
        self.fill_preset_list()
        self.select_preset(self.index)
        if self.restart_exe:
            try:
                subprocess.Popen([self.restart_exe], cwd=os.path.dirname(self.restart_exe))
                text += " QuickPlay was started again."
            except OSError as e:
                text += f" QuickPlay could not be started: {e}"
            self.restart_exe = None
        else:
            text += " Start QuickPlay to see it."
        self.set_info(text)

    def on_close(self):
        if self.pending is not None:
            if not messagebox.askyesno(TITLE, "Still waiting for QuickPlay to close. "
                                       "Cancel and close?", parent=self.root):
                return
        self.save_presets()
        self.root.destroy()


def main():
    if tk is None:
        print("tkinter is missing. Install Python from python.org (tcl/tk is included).")
        return 1
    if sys.platform == "win32":
        try:      # sharp text on high-DPI screens
            import ctypes
            ctypes.windll.shcore.SetProcessDpiAwareness(1)
        except Exception:
            pass
    root = tk.Tk()
    arg = sys.argv[1].strip().strip('"') if len(sys.argv) > 1 else ""
    qp_dir = find_qp(arg)
    if not qp_dir or not os.path.isfile(os.path.join(qp_dir, "dats", "settings.ini")):
        root.withdraw()
        messagebox.showerror(TITLE, "QuickPlay (dats\\settings.ini) was not found.\n\n"
                             "Start the switcher from the QuickPlay tools folder or set "
                             "QPDir= in tools\\paths.ini.")
        return 1

    def report_error(exc_type, exc_value, exc_tb):
        text = "".join(traceback.format_exception(exc_type, exc_value, exc_tb))
        messagebox.showerror(TITLE, f"Unexpected error:\n\n{text[-1500:]}")

    root.report_callback_exception = report_error
    SwitcherApp(root, qp_dir)
    root.mainloop()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
