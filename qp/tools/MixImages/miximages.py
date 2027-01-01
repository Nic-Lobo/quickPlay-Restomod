#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
miximages.py - mix images for QuickPlay (snap, box, cart and marquee in one picture)

Creates a uniform 1280x960 game view from images with the same name in
the folders for screenshots, boxes, cartridges and marquees and saves it in the folder for
mix images next to them (existing files are overwritten). This file is the shared core of the layout editor
(miximages_gui.py) and can also be run on its own without a window.

The names of the folders are the ones set in QuickPlay: Utilities -> Media
Folders (dats\\MediaFolders.ini, see load_folders); --output gives another name
for the output folder for one run.

The layout (positions, sizes, options) comes from miximages.ini in this
folder. It holds a [Default] layout, one [System: <name>] layout per system
that was saved in the editor, and [Preset: <name>] layouts. Without the ini
file the built-in default below is used.

What the layout does:
  * Box and cartridge always use the same areas (box_area / cart_area).
  * Original files stay unchanged.
  * Landscape boxes are shown like the others. Only with landscape_boxes there
    are special settings for them: they (2D and 3D) are rotated by 90 degrees
    with box_rotate, to the right with box_rotate_right, else to the left.
    2D boxes that are not rotated are treated as covers (e.g. CD):
    scanned spines left/right are detected and cut off (remove_spines), and
    the cover can be brought to a fixed format (cd_keep_aspect_ratio /
    cd_display_ratio). This overrides box_keep_aspect_h/_v for these covers.
  * Small screenshots are enlarged pixel-sharp (nearest neighbour by an integer
    factor, then a minimal adjustment to the target size).
  * box_3d uses the 3D box instead of the box, in the same area. Games without
    a 3D box get the normal one. 3D boxes are never cut or squeezed.
  * marquee shows the marquee (logo) of the game at the top right of marquee_area.
    marquee_outline draws a line in the lightened colour of the frame around it,
    so that dark marquees can be read.
  * Box, cartridge and marquee are all optional. If all are missing, only the
    screenshot is copied.

Version: 2027-01-01-outline

Usage:
    python miximages.py "<media folder>" [--system "<QuickPlay system>"]
                        [--output "<folder name>"] [--ask]
    (<media folder> contains the folders for screenshots, boxes ...)

--system is the system of the selected game (%SYSTEM% of QuickPlay).
Without it the system is detected from the folder names (the folder above
the media folder, then the media folder itself) with the rules of
..\\Infoscraper_QP\\infoscraper_qp.py, the same as in the Multi-Directory Scan.

Requires:
    pip install Pillow
"""

from pathlib import Path
import argparse
import colorsys
import configparser
import math
import sys
from typing import Optional

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps

VERSION = "2027-01-01-outline"

SCRIPT_DIR = Path(__file__).resolve().parent
INI_FILE = SCRIPT_DIR / "miximages.ini"
PATHS_INI = SCRIPT_DIR.parent / "paths.ini"

CANVAS_SIZE = (1280, 960)
# folder names, filled by load_folders() ("" = not used), and their media types
# in MediaFolders.ini
FOLDERS = {"screen": "", "box": "", "box_3d": "", "cart": "", "marquee": "", "output": ""}
MEDIA_TYPES = {"screen": "ScreenShots", "box": "Box", "box_3d": "3DBoxes", "cart": "Cart",
               "marquee": "Marquees", "output": "MixImages"}
IMAGE_EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".tif", ".tiff"}

ELEMENTS = ("screen", "box", "cart", "marquee")


# ------------------------------------------------------------
# Default layout (used when miximages.ini has no [Default] section)
# ------------------------------------------------------------

DEFAULT_LAYOUT = {
    # drawing order, first = at the back
    "order": ("screen", "box", "cart", "marquee"),

    # screenshot frame (x1, y1, x2, y2); the screenshot sits frame_border px inside
    "frame": (138, 68, 1222, 892),
    "frame_border": 12,
    "frame_radius": 12,
    # True = keep the aspect ratio of the screenshot (borders in the frame colour)
    "keep_aspect_ratio": False,

    # 3D box instead of the box (games without a 3D box get the box); marquee
    "box_3d": True,
    "marquee": True,

    # special settings for landscape boxes (False: shown like the others):
    # rotate them by 90 degrees to the right (3D boxes: spine on the left) or to
    # the left; 2D boxes that are not rotated are treated as covers (see below)
    "landscape_boxes": False,
    "box_rotate": True,
    "box_rotate_right": True,

    # how box and cartridge are fitted into their area:
    #   both True            = keep the aspect ratio, fit completely into the area
    #   only horizontally    = the same, then stretch the width to the area
    #   only vertically      = the same, then stretch the height to the area
    #   both False           = stretch to the area
    # The image never reaches out of its area: if the other side would be too
    # big, it is limited to the area (the image is squeezed in that direction).
    "box_keep_aspect_h": True,
    "box_keep_aspect_v": True,
    "cart_keep_aspect_h": True,
    "cart_keep_aspect_v": True,

    # areas (x1, y1, x2, y2), the same for every game; images are scaled to
    # fit, aligned at the bottom and centred horizontally (marquee: top right)
    "box_area": (0, 334, 316, 932),
    "cart_area": (376, 692, 574, 932),
    "marquee_area": (655, 2, 1255, 232),

    # landscape covers (landscape_boxes without box_rotate). These settings
    # override box_keep_aspect_h/_v: the cover always keeps its format.
    "remove_spines": False,        # cut off scanned spines left/right
    "cd_keep_aspect_ratio": False, # False = bring to cd_display_ratio
    "cd_display_ratio": 1.0,       # width/height when squeezed (1.0 = square)

    # spine detection; cd_cover_ratio is the real format of a cover without
    # spines - do not change it to make covers smaller
    "cd_cover_ratio": 1.0,
    "spine_ratio_tolerance": 0.04,
    "spine_search_width": 0.12,
    "spine_edge_min": 40,
    "spine_line_min": 0.55,

    # outline of the marquee: off, dark (only dark marquees) or all
    "marquee_outline": "dark",
    "marquee_outline_width": 6,

    # shadow of box, cart and marquee
    "shadow_offset": (6, 6),
    "shadow_blur": 5,
    "shadow_opacity": 120,
}

OUTLINES = ("off", "dark", "all")
DARK_MARQUEE = 100  # brightness (0-255) that 80 % of a dark marquee do not reach
BLACK_PART = 40     # brightness (0-255) of parts that are nearly black ...
BLACK_SHARE = 0.025  # ... and their share of a marquee that is only partly dark

# presets that are always there (they cannot be changed or deleted)
BUILT_IN_PRESETS = {
    "Standard 3D + marquee": {},
    "Standard 2D": {
        "box_3d": False, "marquee": False,
        "frame": (138, 0, 1280, 842), "frame_border": 13,
        "box_area": (0, 390, 353, 918), "cart_area": (280, 625, 532, 954),
    },
}

DEFAULT_SECTION = "Default"
SYSTEM_PREFIX = "System: "
PRESET_PREFIX = "Preset: "


def is_fixed_preset(name: str) -> bool:
    """Built-in presets and layouts of systems cannot be changed or deleted as preset."""
    return name in BUILT_IN_PRESETS or name.startswith(SYSTEM_PREFIX)


# ------------------------------------------------------------
# Layout values <-> ini text
# ------------------------------------------------------------

def format_value(value) -> str:
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (tuple, list)):
        return ", ".join(str(v) for v in value)
    return str(value)


def parse_value(key: str, text: str):
    """Converts ini text to the type of the default value. Raises ValueError."""
    default = DEFAULT_LAYOUT[key]
    text = text.strip()
    if isinstance(default, bool):
        lowered = text.lower()
        if lowered in ("1", "true", "yes", "on"):
            return True
        if lowered in ("0", "false", "no", "off"):
            return False
        raise ValueError(f"{key}: not true/false: {text}")
    if isinstance(default, tuple):
        parts = [p.strip() for p in text.split(",") if p.strip()]
        if key == "order":
            names = tuple(p.lower() for p in parts)
            if "marquee" not in names:  # older layouts
                names += ("marquee",)
            if sorted(names) != sorted(ELEMENTS):
                raise ValueError(f"order: needs screen, box, cart and marquee: {text}")
            return names
        if len(parts) != len(default):
            raise ValueError(f"{key}: needs {len(default)} numbers: {text}")
        return tuple(int(round(float(p))) for p in parts)
    if isinstance(default, int):
        return int(round(float(text)))
    if isinstance(default, float):
        return float(text)
    if key == "marquee_outline" and text.lower() not in OUTLINES:
        raise ValueError(f"{key}: not {'/'.join(OUTLINES)}: {text}")
    return text.lower()


def normalize_layout(layout: dict) -> dict:
    """Full layout: missing keys from the default, areas with x1<x2 and y1<y2."""
    result = dict(DEFAULT_LAYOUT)
    for key, value in layout.items():
        if key in DEFAULT_LAYOUT:
            result[key] = value
    for key in ("frame", "box_area", "cart_area", "marquee_area"):
        x1, y1, x2, y2 = result[key]
        result[key] = (min(x1, x2), min(y1, y2), max(x1, x2), max(y1, y2))
    return result


# ------------------------------------------------------------
# miximages.ini
# ------------------------------------------------------------

class LayoutStore:
    """Layouts in miximages.ini: [Default], [System: <name>], [Preset: <name>]."""

    def __init__(self, path: Path = INI_FILE):
        self.path = Path(path)
        self.warnings = []
        self.ini = configparser.ConfigParser(interpolation=None)
        self.ini.optionxform = str.lower
        if self.path.is_file():
            self.ini.read(self.path, encoding="utf-8-sig")

    # --- reading ---

    def _section_layout(self, section: str) -> dict:
        layout = {}
        if not self.ini.has_section(section):
            return layout
        raw = dict(self.ini.items(section))
        for key, text in raw.items():
            if key not in DEFAULT_LAYOUT:
                continue
            try:
                layout[key] = parse_value(key, text)
            except ValueError as error:
                self.warnings.append(f"[{section}] {error}")
        # older layouts were made without 3D box and marquee: keep it that way
        for key in ("box_3d", "marquee"):
            if key not in raw:
                layout[key] = False
        if "marquee_outline" not in raw:
            layout["marquee_outline"] = "off"
        if "box_rotate_right" not in raw:  # 2D boxes were always rotated to the left
            layout["box_rotate_right"] = layout.get("box_3d", False)
        if "landscape_boxes" not in raw:  # the settings were always on
            layout["landscape_boxes"] = True
        # older layouts: box_type = cd meant "never rotate" and had own areas
        # for landscape covers - these become the (only) box and cart areas
        if raw.get("box_type", "").strip().lower() == "cd":
            layout["box_rotate"] = False
            for old, new, old_default in (("cd_box_area", "box_area", "0, 352, 294, 918"),
                                          ("cd_cart_area", "cart_area", "249, 626, 500, 954")):
                try:
                    layout[new] = parse_value(new, raw.get(old, old_default))
                except ValueError as error:
                    self.warnings.append(f"[{section}] {error}")
        return layout

    def default_layout(self) -> dict:
        return normalize_layout(self._section_layout(DEFAULT_SECTION))

    def layout_for_system(self, system: str):
        """Returns (layout, source) - source is 'system' or 'default'."""
        base = self.default_layout()
        if system and self.ini.has_section(SYSTEM_PREFIX + system):
            base.update(self._section_layout(SYSTEM_PREFIX + system))
            return normalize_layout(base), "system"
        return base, "default"

    def has_system(self, system: str) -> bool:
        return bool(system) and self.ini.has_section(SYSTEM_PREFIX + system)

    def preset_names(self) -> list:
        """The fixed presets, the own ones and the layouts of all systems ('System: <name>')."""
        systems = sorted((s for s in self.ini.sections() if s.startswith(SYSTEM_PREFIX)),
                         key=str.casefold)
        return list(BUILT_IN_PRESETS) + sorted((s[len(PRESET_PREFIX):] for s in self.ini.sections()
                       if s.startswith(PRESET_PREFIX)
                       and s[len(PRESET_PREFIX):] not in BUILT_IN_PRESETS), key=str.casefold) + systems

    def preset_layout(self, name: str) -> dict:
        if name in BUILT_IN_PRESETS:
            return normalize_layout(BUILT_IN_PRESETS[name])
        if name.startswith(SYSTEM_PREFIX):
            return self.layout_for_system(name[len(SYSTEM_PREFIX):])[0]
        base = self.default_layout()
        base.update(self._section_layout(PRESET_PREFIX + name))
        return normalize_layout(base)

    # --- writing ---

    def _put(self, section: str, layout: dict) -> None:
        if self.ini.has_section(section):
            self.ini.remove_section(section)
        self.ini.add_section(section)
        full = normalize_layout(layout)
        for key in DEFAULT_LAYOUT:
            self.ini.set(section, key, format_value(full[key]))

    def save_default(self, layout: dict) -> None:
        self._put(DEFAULT_SECTION, layout)
        self.write()

    def save_system(self, system: str, layout: dict) -> None:
        self._put(SYSTEM_PREFIX + system, layout)
        self.write()

    def remove_system(self, system: str) -> None:
        self.ini.remove_section(SYSTEM_PREFIX + system)
        self.write()

    def save_preset(self, name: str, layout: dict) -> None:
        self._put(PRESET_PREFIX + name, layout)
        self.write()

    def remove_preset(self, name: str) -> None:
        self.ini.remove_section(PRESET_PREFIX + name)
        self.write()

    def write(self) -> None:
        # Default first, then systems and presets in alphabetical order
        ordered = configparser.ConfigParser(interpolation=None)
        ordered.optionxform = str.lower
        names = self.ini.sections()
        names.sort(key=lambda s: (s != DEFAULT_SECTION,
                                  not s.startswith(SYSTEM_PREFIX), s.casefold()))
        for name in names:
            ordered.add_section(name)
            for key, value in self.ini.items(name):
                ordered.set(name, key, value)
        temp = self.path.with_suffix(".tmp")
        with open(temp, "w", encoding="utf-8", newline="\r\n") as handle:
            handle.write("; Layouts of the MixImages tool (edit them with miximages_gui.py).\n")
            handle.write("; [Default] applies to every system without its own [System: <name>].\n\n")
            ordered.write(handle)
        temp.replace(self.path)


# ------------------------------------------------------------
# Folders and system name
# ------------------------------------------------------------

def read_path(key: str) -> Optional[Path]:
    """A folder of ..\\paths.ini, None if it is not set."""
    if not PATHS_INI.is_file():
        return None
    ini = configparser.ConfigParser(interpolation=None)
    try:
        ini.read(PATHS_INI, encoding="utf-8-sig")
    except (configparser.Error, UnicodeDecodeError):
        return None
    value = ini.get("Paths", key, fallback="").strip().strip('"')
    return Path(value) if value else None


def find_media_ini() -> Optional[Path]:
    """dats\\MediaFolders.ini: QuickPlay folder above this script, else QPDir= in paths.ini."""
    for folder in SCRIPT_DIR.parents:
        if (folder / "dats" / "systems.dat").is_file():
            return folder / "dats" / "MediaFolders.ini"
    qp_dir = read_path("QPDir")
    return qp_dir / "dats" / "MediaFolders.ini" if qp_dir else None


def load_folders() -> str:
    """Fills FOLDERS from MediaFolders.ini. Returns '' or what is wrong.

    [CurrentMediaFolders] has the folder of each media type (Box=boxes).
    """
    help_text = "Start QuickPlay once and check Utilities -> Media Folders."
    path = find_media_ini()
    if path is None:
        return ("The QuickPlay folder was not found. Set QPDir in tools\\paths.ini.")
    if not path.is_file():
        return f"File not found: {path}\n{help_text}"
    ini = configparser.ConfigParser(interpolation=None, strict=False, delimiters=("=",),
                                    comment_prefixes=(";",), allow_no_value=True)
    try:  # QuickPlay writes it in the Windows (ANSI) encoding
        ini.read(path, encoding="mbcs" if sys.platform == "win32" else "latin-1")
    except (OSError, configparser.Error, UnicodeDecodeError) as error:
        return f"{path} could not be read:\n{error}"
    for element, media_type in MEDIA_TYPES.items():
        name = ini.get("CurrentMediaFolders", media_type, fallback="") or ""
        FOLDERS[element] = name.strip()
    for element, text in (("screen", "screenshots"), ("output", "mix images")):
        if not FOLDERS[element]:
            return (f"No folder is set for the {text} "
                    f"({MEDIA_TYPES[element]} in {path}).\n{help_text}")
    return ""


def unused_sources() -> list:
    """Messages for box and cartridge without a folder name."""
    return [f"No folder is set for {MEDIA_TYPES[element]}: the mix images are made without it."
            for element in ("box", "cart") if not FOLDERS[element]]


def check_output_name(name: str) -> str:
    """'' if the name can be used for the output folder, else what is wrong with it."""
    if not name or name.strip() != name or name.endswith(".") or any(c in '\\/:*?"<>|' for c in name):
        return f"'{name}' is not a folder name."
    if name.casefold() in [FOLDERS[e].casefold() for e in FOLDERS if e != "output"]:
        return f"'{name}' is one of the source folders. Its images would be overwritten."
    return ""


def detect_system(names: list) -> str:
    """QuickPlay system of the first folder name that has one, else ''. Uses the common
    system detection (detect_system in Infoscraper_QP\\infoscraper_qp.py)."""
    media_ini = find_media_ini()
    if media_ini is None:
        return ""
    folder = str(SCRIPT_DIR.parent / "Infoscraper_QP")
    if folder not in sys.path:
        sys.path.insert(0, folder)
    try:
        import infoscraper_qp as sq
    except ImportError:
        return ""
    qp = str(media_ini.parent.parent)
    systems, aliases = sq.read_systems(qp), sq.read_aliases(qp)
    mapping, _ = sq.read_mapping()
    for name in names:
        system = sq.detect_system(name, systems, mapping, aliases)
        if system:
            return system
    return ""


def guess_system(base_folder: Path, explicit: str = "") -> str:
    """System name: given name, else detected from <System>\\<Set> or <System>, else the
    name of the folder."""
    explicit = (explicit or "").strip()
    if explicit:
        return explicit
    media_dir = read_path("MediaDir")
    if media_dir is not None:
        try:
            relative = base_folder.resolve().relative_to(media_dir.resolve())
            if relative.parts:
                return detect_system(relative.parts[:2]) or relative.parts[0]
        except (ValueError, OSError):
            pass
    parent = base_folder.parent
    system = detect_system([parent.name, base_folder.name])
    if system:
        return system
    return parent.name if parent != base_folder and parent.name else base_folder.name


def image_index(folder: Path) -> dict:
    """{name in lower case: path} of the images in a folder."""
    result = {}
    if not folder.is_dir():
        return result
    for path in sorted(folder.iterdir(), key=lambda p: p.name.lower()):
        if path.is_file() and path.suffix.lower() in IMAGE_EXTENSIONS:
            result.setdefault(path.stem.casefold(), path)
    return result


class MediaSet:
    """The screenshots, boxes, cartridges and marquees of one media folder."""

    def __init__(self, base_folder: Path, output: str):
        self.base = Path(base_folder)
        self.snaps = self.images("screen")
        self.boxes = self.images("box")
        self.boxes_3d = self.images("box_3d")
        self.carts = self.images("cart")
        self.marquees = self.images("marquee")
        self.output = self.base / output

    def images(self, element: str) -> dict:
        return image_index(self.base / FOLDERS[element]) if FOLDERS[element] else {}

    def keys(self) -> list:
        return sorted(self.snaps)

    def paths(self, key: str):
        """(screenshot, box, 3D box, cartridge, marquee), None = no image."""
        return (self.snaps.get(key), self.boxes.get(key), self.boxes_3d.get(key),
                self.carts.get(key), self.marquees.get(key))


def load_image(path: Optional[Path]) -> Optional[Image.Image]:
    if path is None:
        return None
    with Image.open(path) as source:
        return ImageOps.exif_transpose(source).convert("RGBA")


# ------------------------------------------------------------
# Image preparation
# ------------------------------------------------------------

def crop_spines(image: Image.Image, layout: dict) -> Image.Image:
    """Cut off spines scanned along on the left/right of a CD cover.

      1. If the image is not clearly wider than a normal cover
         (cd_cover_ratio), there are no spines -> unchanged.
      2. Search the outer border strips for vertical lines (a hard edge over
         most of the image height): spine edges, maybe also frames in the picture.
      3. Choose the left/right cut whose result is closest to the cover
         aspect ratio - a frame in the picture would remove too much.
      4. If no combination fits well enough, the image stays unchanged.
    """
    gray = image.convert("L")
    w, h = gray.size
    if w < 20 or h < 20:
        return image

    target = layout["cd_cover_ratio"]
    tolerance = target * layout["spine_ratio_tolerance"]
    if w / h <= target + tolerance:
        return image

    data = gray.tobytes()
    zone = max(4, int(w * layout["spine_search_width"]))
    edge_min = layout["spine_edge_min"]
    line_min = layout["spine_line_min"]
    rows = range(0, h, 2)  # every 2nd line is enough

    def line_strength(x: int) -> float:
        # edge between column x and x+1, measured over 3 px (scans are soft)
        hits = 0
        for y in rows:
            i = y * w + x
            if abs(data[i + 2] - data[i - 1]) > edge_min:
                hits += 1
        return hits / len(rows)

    lefts = [0] + [x + 2 for x in range(1, zone) if line_strength(x) >= line_min]
    rights = [w] + [x for x in range(w - zone, w - 3) if line_strength(x) >= line_min]

    best = None
    for left in lefts:
        for right in rights:
            diff = abs((right - left) / h - target)
            key = (round(diff, 3), -(right - left))  # tie: cut off less
            if best is None or key < best[0]:
                best = (key, left, right, diff)

    _, left, right, diff = best
    if diff > tolerance or (left, right) == (0, w):
        return image
    return image.crop((left, 0, right, h))


def rotate_box(box: Image.Image, layout: dict) -> Image.Image:
    return box.rotate(-90 if layout["box_rotate_right"] else 90, expand=True)


def prepare_box(box: Image.Image, layout: dict, spine_cache: Optional[dict] = None,
                cache_key=None):
    """Returns (image, label, is_cover). is_cover: a landscape box that is not
    rotated - it keeps its (possibly squeezed) format when it is fitted."""
    if box.width <= box.height or not layout["landscape_boxes"]:
        return box, "box", False
    if layout["box_rotate"]:
        return rotate_box(box, layout), "box, rotated", False

    label = "landscape cover"
    result = box
    if layout["remove_spines"]:
        spine_params = (layout["cd_cover_ratio"], layout["spine_ratio_tolerance"],
                        layout["spine_search_width"], layout["spine_edge_min"],
                        layout["spine_line_min"])
        cropped = None
        if spine_cache is not None and cache_key is not None:
            cropped = spine_cache.get((cache_key, spine_params))
        if cropped is None:
            cropped = crop_spines(box, layout)
            if spine_cache is not None and cache_key is not None:
                spine_cache[(cache_key, spine_params)] = cropped
        if cropped.size != box.size:
            label += ", spine removed"
        result = cropped
    if not layout["cd_keep_aspect_ratio"]:
        new_w = max(1, round(result.height * layout["cd_display_ratio"]))
        if new_w != result.width:
            result = result.resize((new_w, result.height), Image.Resampling.LANCZOS)
            label += ", squeezed"
    return result, label, True


def trim(image: Image.Image) -> Image.Image:
    """Cut off transparent borders (3D boxes and marquees)."""
    bounds = image.getchannel("A").getbbox()
    return image.crop(bounds) if bounds else image


# ------------------------------------------------------------
# Drawing
# ------------------------------------------------------------

def scale_rect(rect, scale: float):
    return tuple(int(round(v * scale)) for v in rect)


def contain(image: Image.Image, width: int, height: int) -> Image.Image:
    """Largest size that fits into width x height with the same aspect ratio.
    Small images are enlarged as well."""
    width, height = max(1, width), max(1, height)
    if image.width <= width and image.height <= height:
        ratio = min(width / image.width, height / image.height)
        size = (max(1, round(image.width * ratio)), max(1, round(image.height * ratio)))
        if size == image.size:
            return image.copy()
        return image.resize(size, Image.Resampling.LANCZOS)
    result = image.copy()
    result.thumbnail((width, height), Image.Resampling.LANCZOS)
    return result


def scale_screenshot(image: Image.Image, target_w: int, target_h: int) -> Image.Image:
    """Small (pixel art) screenshots "sharp bilinear": nearest neighbour by an
    integer factor, then only a minimal adjustment to the exact size.
    Larger images are reduced with LANCZOS."""
    target_w, target_h = max(1, target_w), max(1, target_h)
    if image.width < target_w or image.height < target_h:
        factor = max(math.ceil(target_w / image.width),
                     math.ceil(target_h / image.height))
        big = image.resize((image.width * factor, image.height * factor),
                           Image.Resampling.NEAREST)
        if big.size == (target_w, target_h):
            return big
        return big.resize((target_w, target_h), Image.Resampling.BOX)
    return image.resize((target_w, target_h), Image.Resampling.LANCZOS)


def derive_frame_color(screenshot: Image.Image) -> tuple:
    sample = screenshot.convert("RGB")
    sample.thumbnail((180, 140), Image.Resampling.LANCZOS)

    quantized = sample.quantize(colors=24, method=Image.Quantize.MEDIANCUT)
    palette = quantized.getpalette()
    color_counts = quantized.getcolors(180 * 140) or []

    candidates = []
    for count, palette_index in color_counts:
        i = palette_index * 3
        r, g, b = palette[i:i + 3]
        maximum = max(r, g, b)
        minimum = min(r, g, b)
        saturation = (maximum - minimum) / maximum if maximum else 0
        brightness = (r + g + b) / 3
        if brightness < 35 or brightness > 235 or saturation < 0.18:
            continue
        candidates.append((count, r, g, b))

    if candidates:
        _, r, g, b = max(candidates, key=lambda item: item[0])
    else:
        r, g, b = (125, 135, 120)

    gray = (r + g + b) // 3
    mix = 0.48
    r = int(r * (1 - mix) + gray * mix)
    g = int(g * (1 - mix) + gray * mix)
    b = int(b * (1 - mix) + gray * mix)
    return (int(r * 0.78), int(g * 0.78), int(b * 0.78), 255)


def lighten(color: tuple) -> tuple:
    """A light version of a colour (the frame colour can be as dark as the marquee)."""
    hue, _, saturation = colorsys.rgb_to_hls(*(v / 255 for v in color[:3]))
    return tuple(round(v * 255) for v in
                 colorsys.hls_to_rgb(hue, 0.78, min(1.0, saturation * 1.3)))


def is_dark(image: Image.Image) -> bool:
    """True if 80 % of the visible part are darker than DARK_MARQUEE, or if there are
    nearly black parts with nothing bright near them (so not the black border or
    shadow of bright letters)."""
    small = image.resize((200, max(1, round(image.height * 200 / image.width))),
                         Image.Resampling.BOX)
    visible = small.getchannel("A").point(lambda v: 255 if v >= 128 else 0)
    gray = small.convert("L")
    counts = gray.histogram(visible)
    if sum(counts[:DARK_MARQUEE]) >= 0.8 * sum(counts):
        return True
    brightest_near = ImageChops.multiply(gray, visible).filter(ImageFilter.MaxFilter(13))
    black = brightest_near.histogram(visible)
    return sum(black[:BLACK_PART]) >= BLACK_SHARE * sum(counts)


def add_outline(image: Image.Image, area: tuple, width: float, color: tuple) -> Image.Image:
    """The image with a line around its visible part, both together fit into the area."""
    pad = math.ceil(width * 1.5)
    area_w, area_h = area[2] - area[0] - 2 * pad, area[3] - area[1] - 2 * pad
    if width <= 0 or area_w < 1 or area_h < 1:
        return image
    fitted = contain(image, area_w, area_h)
    mask = Image.new("L", (fitted.width + 2 * pad, fitted.height + 2 * pad), 0)
    mask.paste(fitted.getchannel("A"), (pad, pad))
    mask = mask.filter(ImageFilter.GaussianBlur(width / 2)).point(lambda v: min(255, v * 6))
    result = Image.new("RGBA", mask.size, color + (0,))
    result.putalpha(mask)
    result.alpha_composite(fitted, (pad, pad))
    return result


def draw_screen(canvas: Image.Image, screenshot: Image.Image, layout: dict,
                scale: float, frame_color=None) -> None:
    x1, y1, x2, y2 = scale_rect(layout["frame"], scale)
    if x2 - x1 < 2 or y2 - y1 < 2:
        return
    if frame_color is None:
        frame_color = derive_frame_color(screenshot)
    radius = max(0, int(round(layout["frame_radius"] * scale)))
    ImageDraw.Draw(canvas).rounded_rectangle((x1, y1, x2, y2), radius=radius,
                                             fill=frame_color)

    border = max(0, int(round(layout["frame_border"] * scale)))
    sx1, sy1, sx2, sy2 = x1 + border, y1 + border, x2 - border, y2 - border
    area_w, area_h = sx2 - sx1, sy2 - sy1
    if area_w < 1 or area_h < 1:
        return
    if layout["keep_aspect_ratio"]:
        ratio = min(area_w / screenshot.width, area_h / screenshot.height)
        target_w = max(1, round(screenshot.width * ratio))
        target_h = max(1, round(screenshot.height * ratio))
    else:
        target_w, target_h = area_w, area_h
    fitted = scale_screenshot(screenshot, target_w, target_h)
    canvas.alpha_composite(fitted, (sx1 + (area_w - target_w) // 2,
                                    sy1 + (area_h - target_h) // 2))


def fit_image(image: Image.Image, width: int, height: int,
              keep_h: bool, keep_v: bool) -> Image.Image:
    """Size of an image in its area (see box_keep_aspect_h/_v in DEFAULT_LAYOUT)."""
    width, height = max(1, width), max(1, height)
    if keep_h and keep_v:
        return contain(image, width, height)
    if keep_h:
        size = (width, min(height, round(image.height * width / image.width)))
    elif keep_v:
        size = (min(width, round(image.width * height / image.height)), height)
    else:
        size = (width, height)
    size = (max(1, size[0]), max(1, size[1]))
    if size == image.size:
        return image.copy()
    return image.resize(size, Image.Resampling.LANCZOS)


def paste_with_shadow(canvas: Image.Image, image: Image.Image, area: tuple,
                      layout: dict, scale: float, keep_h: bool = True,
                      keep_v: bool = True, top_right: bool = False) -> tuple:
    """Fit into the area, centre horizontally, align at the bottom (or put it at
    the top right), draw with shadow. Returns the rectangle used (canvas pixels)."""
    x1, y1, x2, y2 = scale_rect(area, scale)
    fitted = fit_image(image, x2 - x1, y2 - y1, keep_h, keep_v)
    x = x1 + ((x2 - x1) - fitted.width) // 2
    y = y2 - fitted.height
    if top_right:
        x, y = x2 - fitted.width, y1

    blur = layout["shadow_blur"] * scale
    off_x = int(round(layout["shadow_offset"][0] * scale))
    off_y = int(round(layout["shadow_offset"][1] * scale))
    opacity = max(0, min(255, layout["shadow_opacity"]))
    if opacity > 0:
        pad = int(blur * 3) + max(abs(off_x), abs(off_y)) + 8
        padded = Image.new("L", (fitted.width + pad * 2, fitted.height + pad * 2), 0)
        padded.paste(fitted.getchannel("A"), (pad, pad))
        mask = padded.filter(ImageFilter.GaussianBlur(blur)) if blur > 0 else padded
        shadow = Image.new("RGBA", mask.size, (0, 0, 0, 0))
        shadow.putalpha(mask.point(lambda v: v * opacity // 255))
        canvas.alpha_composite(shadow, (x + off_x - pad, y + off_y - pad))
    canvas.alpha_composite(fitted, (x, y))
    return (x, y, x + fitted.width, y + fitted.height)


def render(screenshot: Optional[Image.Image], box: Optional[Image.Image],
           cart: Optional[Image.Image], layout: dict, scale: float = 1.0,
           spine_cache: Optional[dict] = None, cache_key=None,
           frame_color=None, box_3d: Optional[Image.Image] = None,
           marquee: Optional[Image.Image] = None) -> dict:
    """Draws one game view. box_3d and marquee are only used if the layout has
    them switched on. Returns a dict with:
       image      - the picture (RGBA, CANVAS_SIZE * scale)
       labels     - what was used, e.g. ['box, rotated', 'cart']
       box_key    - layout key of the box area ('box_area')
       cart_key   - layout key of the cart area used
       rects      - {'screen'|'box'|'cart'|'marquee': rectangle drawn, in canvas pixels}
    """
    size = (max(1, int(round(CANVAS_SIZE[0] * scale))),
            max(1, int(round(CANVAS_SIZE[1] * scale))))
    canvas = Image.new("RGBA", size, (0, 0, 0, 0))

    labels = []
    is_cover = False
    prepared_box = prepared_marquee = None
    use_3d = layout["box_3d"] and box_3d is not None
    if use_3d:
        prepared_box = trim(box_3d)
        label = "3D box"
        if (layout["landscape_boxes"] and layout["box_rotate"]
                and prepared_box.width > prepared_box.height):
            prepared_box = rotate_box(prepared_box, layout)
            label += ", rotated"
        labels.append(label)
    elif box is not None:
        prepared_box, label, is_cover = prepare_box(box, layout, spine_cache, cache_key)
        labels.append(label)
    if cart is not None:
        labels.append("cart")
    if layout["marquee"] and marquee is not None:
        prepared_marquee = trim(marquee)
        outline = layout["marquee_outline"]
        if outline == "all" or outline == "dark" and is_dark(prepared_marquee):
            if frame_color is None and screenshot is not None:
                frame_color = derive_frame_color(screenshot)
            prepared_marquee = add_outline(
                prepared_marquee, scale_rect(layout["marquee_area"], scale),
                layout["marquee_outline_width"] * scale, lighten(frame_color or (128, 128, 128)))
        labels.append("marquee")
    box_key, cart_key = "box_area", "cart_area"
    # 3D boxes and landscape covers keep their format (override of box_keep_aspect_h/_v)
    box_keep = (True, True) if is_cover or use_3d else (layout["box_keep_aspect_h"],
                                              layout["box_keep_aspect_v"])

    rects = {}
    for element in layout["order"]:
        if element == "screen" and screenshot is not None:
            draw_screen(canvas, screenshot, layout, scale, frame_color)
            rects["screen"] = scale_rect(layout["frame"], scale)
        elif element == "box" and prepared_box is not None:
            rects["box"] = paste_with_shadow(canvas, prepared_box, layout[box_key],
                                             layout, scale, *box_keep)
        elif element == "cart" and cart is not None:
            rects["cart"] = paste_with_shadow(canvas, cart, layout[cart_key],
                                              layout, scale, layout["cart_keep_aspect_h"],
                                              layout["cart_keep_aspect_v"])
        elif element == "marquee" and prepared_marquee is not None:
            rects["marquee"] = paste_with_shadow(canvas, prepared_marquee,
                                                 layout["marquee_area"], layout, scale,
                                                 top_right=True)

    return {"image": canvas, "labels": labels, "box_key": box_key,
            "cart_key": cart_key, "rects": rects}


def create_view(media: MediaSet, key: str, layout: dict) -> str:
    """Creates (or copies) the mix image of one game. Returns a status line."""
    snap_path, box_path, box_3d_path, cart_path, marquee_path = media.paths(key)
    if not layout["box_3d"]:
        box_3d_path = None
    if not layout["marquee"]:
        marquee_path = None
    media.output.mkdir(parents=True, exist_ok=True)
    output_path = media.output / f"{snap_path.stem}.png"
    screenshot = load_image(snap_path)
    if not (box_path or box_3d_path or cart_path or marquee_path):
        screenshot.save(output_path, "PNG")  # overwrites an existing file
        return f"Copied (only a screenshot): {output_path.name}"
    result = render(screenshot, load_image(box_path), load_image(cart_path), layout,
                    box_3d=load_image(box_3d_path), marquee=load_image(marquee_path))
    result["image"].save(output_path, "PNG")  # overwrites an existing file
    return f"Created: {output_path.name} ({' + '.join(result['labels'])})"


# ------------------------------------------------------------
# Main program (without window)
# ------------------------------------------------------------

def main() -> int:
    print("=" * 50)
    print(f"  miximages.py  -  version {VERSION}")
    print("=" * 50)
    print()

    parser = argparse.ArgumentParser(
        description="Creates mix images from screenshots, boxes, cartridges and marquees.")
    parser.add_argument("folder", nargs="?",
                        help="media folder (with the folders for screenshots, boxes ...)")
    parser.add_argument("--system", default="",
                        help="QuickPlay system name (chooses the layout)")
    parser.add_argument("--output", default="",
                        help="name of the output folder for this run "
                             "(else the one set in QuickPlay, Utilities -> Media Folders)")
    parser.add_argument("--ask", action="store_true",
                        help="ask before writing into an existing output folder")
    args = parser.parse_args()

    problem = load_folders()
    if problem:
        print(f"Error: {problem}", file=sys.stderr)
        return 1
    for text in unused_sources():
        print(f"Note: {text}")

    base_folder = (Path(args.folder).expanduser().resolve() if args.folder
                   else Path.cwd())
    if not (base_folder / FOLDERS["screen"]).is_dir():
        print(f"Error: folder not found: {base_folder / FOLDERS['screen']}\n"
              "The folder names are set in QuickPlay: Utilities -> Media Folders", file=sys.stderr)
        return 1

    system = guess_system(base_folder, args.system)
    store = LayoutStore()
    for warning in store.warnings:
        print(f"Warning (miximages.ini): {warning}")
    layout, source = store.layout_for_system(system)
    print(f"System: {system}  (layout: {'own' if source == 'system' else 'default'})")
    print(f"Media folder: {base_folder}")
    if layout["box_3d"] and not FOLDERS["box_3d"]:
        print(f"Note: No folder is set for {MEDIA_TYPES['box_3d']}: the normal boxes are used.")
    if layout["marquee"] and not FOLDERS["marquee"]:
        print(f"Note: No folder is set for {MEDIA_TYPES['marquee']}: "
              "the mix images are made without it.")

    output = args.output.strip() or FOLDERS["output"]
    problem = check_output_name(output)
    if problem:
        print(f"Error: output folder: {problem}", file=sys.stderr)
        return 1
    print(f"Output folder: {output}")
    print()

    media = MediaSet(base_folder, output)
    if not media.snaps:
        print(f"No screenshot images found in the folder {FOLDERS['screen']}.")
        return 0

    if args.ask and media.output.is_dir():
        print(f"WARNING: the folder {output} already exists.")
        print("Existing images with the same name will be overwritten.")
        try:
            answer = input("Continue anyway? (Y/N) ").strip().lower()
        except EOFError:
            answer = ""
        if answer not in ("y", "yes"):
            print("Cancelled, nothing was changed.")
            return 0
        print()

    created = copied = errors = 0
    for key in media.keys():
        try:
            line = create_view(media, key, layout)
            print(line)
            if line.startswith("Copied"):
                copied += 1
            else:
                created += 1
        except Exception as error:  # one broken image must not stop the rest
            print(f"Error with {media.snaps[key].name}: {error}", file=sys.stderr)
            errors += 1

    print()
    landscape = ("like the others" if not layout["landscape_boxes"] else
                 "covers" if not layout["box_rotate"] else
                 "rotated to the " + ("right" if layout["box_rotate_right"] else "left"))
    print(f"Landscape boxes: {landscape}")
    print(f"Done. Created: {created} | Copied: {copied} | Errors: {errors}")
    print(f"Results: {media.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
