#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
miximages.py - mix images for QuickPlay (snap + box + cart in one picture)

Creates a uniform 1280x960 game view from images with the same name in
the folders for screenshots, boxes and cartridges (e.g. snaps/, boxes/ and
carts/) and saves it in the output folder next to them (existing files are
overwritten). This file is the shared core of the layout editor
(miximages_gui.py) and can also be run on its own without a window.

The names of these folders come from <QuickPlay>/dats/MediaFolders.ini (set in
QuickPlay: Utilities -> Media Folders): screenshots, covers, physicalmedia.
The output folder is miximages/ or the name in miximages.ini ([Output] folder=...,
set in the layout editor); --output gives another name for one run.

The layout (positions, sizes, options) comes from miximages.ini in this
folder. It holds a [Default] layout, one [System: <name>] layout per system
that was saved in the editor, and [Preset: <name>] layouts. Without the ini
file the built-in default below is used.

What the layout does:
  * Box and cartridge always use the same areas (box_area / cart_area).
  * Landscape boxes are rotated 90 degrees counter-clockwise (box_rotate),
    landscape cartridges only with cart_rotate. Original files stay unchanged.
  * Landscape boxes that are not rotated are treated as covers (e.g. CD):
    scanned spines left/right are detected and cut off (remove_spines), and
    the cover can be brought to a fixed format (cd_keep_aspect_ratio /
    cd_display_ratio). This overrides box_keep_aspect_h/_v for these covers.
  * Small screenshots are enlarged pixel-sharp (nearest neighbour by an integer
    factor, then a minimal adjustment to the target size).
  * Box and cartridge are both optional. If both are missing, only the
    screenshot is copied.

Version: 2026-12-14-upscale

Usage:
    python miximages.py "<media folder>" [--system "<QuickPlay system>"]
                        [--output "<folder name>"] [--ask]
    (<media folder> contains the folders for screenshots, boxes and cartridges)

Without --system the system name is taken from the folder
(<MediaDir>\\<System>\\<Set> with MediaDir from ..\\paths.ini, otherwise the
name of the folder above the media folder).

Requires:
    pip install Pillow
"""

from pathlib import Path
import argparse
import configparser
import locale
import math
import sys
from typing import Optional

from PIL import Image, ImageDraw, ImageFilter, ImageOps

VERSION = "2026-12-14-upscale"

SCRIPT_DIR = Path(__file__).resolve().parent
INI_FILE = SCRIPT_DIR / "miximages.ini"
PATHS_INI = SCRIPT_DIR.parent / "paths.ini"

CANVAS_SIZE = (1280, 960)
DEFAULT_OUTPUT = "miximages"  # output folder, see LayoutStore.output_folder
IMAGE_EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".tif", ".tiff"}

ELEMENTS = ("screen", "box", "cart")


# ------------------------------------------------------------
# Default layout (used when miximages.ini has no [Default] section)
# ------------------------------------------------------------

DEFAULT_LAYOUT = {
    # drawing order, first = at the back
    "order": ("screen", "box", "cart"),

    # screenshot frame (x1, y1, x2, y2); the screenshot sits frame_border px inside
    "frame": (138, 0, 1280, 842),
    "frame_border": 13,
    "frame_radius": 12,
    # True = keep the aspect ratio of the screenshot (borders in the frame colour)
    "keep_aspect_ratio": False,

    # rotate landscape boxes / cartridges 90 degrees counter-clockwise;
    # landscape boxes that are not rotated are treated as covers (see below)
    "box_rotate": False,
    "cart_rotate": False,

    # how box and cartridge are fitted into their area:
    #   both True            = keep the aspect ratio, fit completely into the area
    #   only horizontally    = fill the area width, height follows the aspect ratio
    #   only vertically      = fill the area height, width follows the aspect ratio
    #   both False           = stretch to the area
    # The image never reaches out of its area: if the other side would be too
    # big, it is limited to the area (the image is squeezed in that direction).
    "box_keep_aspect_h": True,
    "box_keep_aspect_v": True,
    "cart_keep_aspect_h": True,
    "cart_keep_aspect_v": True,

    # areas (x1, y1, x2, y2), the same for every game; images are scaled to
    # fit, aligned at the bottom and centred horizontally
    "box_area": (0, 390, 353, 918),
    "cart_area": (280, 625, 532, 954),

    # landscape covers (landscape boxes that are not rotated). These settings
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

    # shadow of box and cart
    "shadow_offset": (6, 6),
    "shadow_blur": 5,
    "shadow_opacity": 120,
}

DEFAULT_SECTION = "Default"
OUTPUT_SECTION = "Output"
SYSTEM_PREFIX = "System: "
PRESET_PREFIX = "Preset: "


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
            if sorted(names) != sorted(ELEMENTS):
                raise ValueError(f"order: needs screen, box and cart: {text}")
            return names
        if len(parts) != len(default):
            raise ValueError(f"{key}: needs {len(default)} numbers: {text}")
        return tuple(int(round(float(p))) for p in parts)
    if isinstance(default, int):
        return int(round(float(text)))
    if isinstance(default, float):
        return float(text)
    return text.lower()


def normalize_layout(layout: dict) -> dict:
    """Full layout: missing keys from the default, areas with x1<x2 and y1<y2."""
    result = dict(DEFAULT_LAYOUT)
    for key, value in layout.items():
        if key in DEFAULT_LAYOUT:
            result[key] = value
    for key in ("frame", "box_area", "cart_area"):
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
        return sorted((s[len(PRESET_PREFIX):] for s in self.ini.sections()
                       if s.startswith(PRESET_PREFIX)), key=str.casefold)

    def preset_layout(self, name: str) -> dict:
        base = self.default_layout()
        base.update(self._section_layout(PRESET_PREFIX + name))
        return normalize_layout(base)

    def output_folder(self) -> str:
        """Name of the output folder ([Output] folder=), else the default."""
        return self.ini.get(OUTPUT_SECTION, "folder", fallback="").strip() or DEFAULT_OUTPUT

    # --- writing ---

    def save_output_folder(self, name: str) -> None:
        self.ini.remove_section(OUTPUT_SECTION)
        if name != DEFAULT_OUTPUT:
            self.ini.add_section(OUTPUT_SECTION)
            self.ini.set(OUTPUT_SECTION, "folder", name)
        self.write()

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
            handle.write("; [Default] applies to every system without its own [System: <name>].\n")
            handle.write(f"; [Output] folder=<name>: where the mix images are saved "
                         f"(default: {DEFAULT_OUTPUT}).\n\n")
            ordered.write(handle)
        temp.replace(self.path)


# ------------------------------------------------------------
# Folders and system name
# ------------------------------------------------------------

def read_path(key: str) -> Optional[Path]:
    """A folder from [Paths] in tools/paths.ini, None if it is not set."""
    if not PATHS_INI.is_file():
        return None
    ini = configparser.ConfigParser(interpolation=None)
    try:
        ini.read(PATHS_INI, encoding="utf-8-sig")
    except (configparser.Error, UnicodeDecodeError):
        return None
    value = ini.get("Paths", key, fallback="").strip().strip('"')
    return Path(value) if value else None


def read_media_dir() -> Optional[Path]:
    return read_path("MediaDir")


# ------------------------------------------------------------
# Names of the media folders (dats/MediaFolders.ini, written by QuickPlay)
# ------------------------------------------------------------

# ES-DE media type of each element
MEDIA_TYPES = {"screen": "screenshots", "box": "covers", "cart": "physicalmedia"}
HOW_TO_SET = "In QuickPlay: Utilities -> Media Folders"


class MediaFoldersError(Exception):
    """The media folders are not set (the message is for the user)."""


def find_quickplay() -> Optional[Path]:
    """The QuickPlay folder above this script, else QPDir from tools/paths.ini."""
    for folder in SCRIPT_DIR.parents:
        if (folder / "dats" / "systems.dat").is_file():
            return folder
    return read_path("QPDir")


def read_media_folders() -> dict:
    """{"screen": folder name, "box": ..., "cart": ...}; '' = not set (box, cart)."""
    quickplay = find_quickplay()
    if quickplay is None:
        raise MediaFoldersError("QuickPlay folder not found - set QPDir= in tools\\paths.ini")
    path = quickplay / "dats" / "MediaFolders.ini"
    if not path.is_file():
        raise MediaFoldersError(f"The media folders are not set.\n{HOW_TO_SET}\n(missing: {path})")
    data = path.read_bytes()
    try:
        text = data.decode("utf-8-sig")
    except UnicodeDecodeError:  # QuickPlay writes ANSI
        text = data.decode(locale.getpreferredencoding(False), errors="replace")
    ini = configparser.ConfigParser(interpolation=None, strict=False, delimiters=("=",))
    try:
        ini.read_string(text)
    except configparser.Error as error:
        raise MediaFoldersError(f"{path} can't be read:\n{error}") from error
    folders = {element: ini.get("MediaFolders", media_type, fallback="").strip()
               for element, media_type in MEDIA_TYPES.items()}
    # for the output folder: the one linked to miximages of ES-DE, and all others
    folders["es_miximages"] = ini.get("MediaFolders", "miximages", fallback="").strip()
    folders["in_use"] = [value.strip() for key, value in
                         (ini.items("MediaFolders") if ini.has_section("MediaFolders") else [])
                         if key != "miximages" and value.strip()]
    if not folders["screen"]:
        raise MediaFoldersError(f"No folder is set for the screenshots.\n{HOW_TO_SET}")
    return folders


def folder_notes(folders: dict) -> list:
    """What the user should know: box or cartridge folders without a name."""
    return [f"No folder is set for '{MEDIA_TYPES[element]}': the images have no {label}. {HOW_TO_SET}"
            for element, label in (("box", "box"), ("cart", "cartridge"))
            if not folders[element]]


def check_output_name(name: str, folders: dict) -> str:
    """'' if the name can be used for the output folder, else what is wrong with it."""
    if not name or name.strip() != name or name.endswith(".") or any(c in '\\/:*?"<>|' for c in name):
        return f"'{name}' is not a folder name."
    if name.casefold() in (used.casefold() for used in folders["in_use"]):
        return (f"'{name}' is the folder of other media (Utilities -> Media Folders). "
                "Its images would be overwritten.")
    return ""


def output_note(name: str, folders: dict) -> str:
    """Warning if ES-DE uses the output folder too, else ''."""
    if folders["es_miximages"] and name.casefold() == folders["es_miximages"].casefold():
        return (f"The output folder '{name}' is the one for miximages of ES-DE "
                "(Utilities -> Media Folders). If it is linked, ES-DE can overwrite these "
                "images with its own ones.")
    return ""


def guess_system(base_folder: Path, explicit: str = "") -> str:
    """System name: given name, else <MediaDir>\\<System>\\..., else the folder above."""
    explicit = (explicit or "").strip()
    if explicit:
        return explicit
    media_dir = read_media_dir()
    if media_dir is not None:
        try:
            relative = base_folder.resolve().relative_to(media_dir.resolve())
            if relative.parts:
                return relative.parts[0]
        except (ValueError, OSError):
            pass
    parent = base_folder.parent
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
    """The screenshots/boxes/cartridges of one media folder."""

    def __init__(self, base_folder: Path, folders: dict, output: str):
        self.base = Path(base_folder)
        self.folders = folders  # names, see read_media_folders
        self.snaps = self.images("screen")
        self.boxes = self.images("box")
        self.carts = self.images("cart")
        self.output = self.base / output

    def images(self, element: str) -> dict:
        name = self.folders[element]
        return image_index(self.base / name) if name else {}

    def keys(self) -> list:
        return sorted(self.snaps)

    def paths(self, key: str):
        return self.snaps.get(key), self.boxes.get(key), self.carts.get(key)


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


def prepare_box(box: Image.Image, layout: dict, spine_cache: Optional[dict] = None,
                cache_key=None):
    """Returns (image, label, is_cover). is_cover: a landscape box that is not
    rotated - it keeps its (possibly squeezed) format when it is fitted."""
    if box.width <= box.height:
        return box, "box", False
    if layout["box_rotate"]:
        return box.rotate(90, expand=True), "box, rotated", False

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


def prepare_cart(cart: Image.Image, layout: dict):
    if layout["cart_rotate"] and cart.width > cart.height:
        return cart.rotate(90, expand=True), "cart, rotated"
    return cart, "cart"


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
                      keep_v: bool = True) -> tuple:
    """Fit into the area, centre horizontally, align at the bottom, draw with
    shadow. Returns the rectangle used (canvas pixels)."""
    x1, y1, x2, y2 = scale_rect(area, scale)
    fitted = fit_image(image, x2 - x1, y2 - y1, keep_h, keep_v)
    x = x1 + ((x2 - x1) - fitted.width) // 2
    y = y2 - fitted.height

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
           frame_color=None) -> dict:
    """Draws one game view. Returns a dict with:
       image      - the picture (RGBA, CANVAS_SIZE * scale)
       labels     - what was used, e.g. ['box, rotated', 'cart']
       box_key    - layout key of the box area ('box_area')
       cart_key   - layout key of the cart area used
       rects      - {'screen'|'box'|'cart': rectangle drawn, in canvas pixels}
    """
    size = (max(1, int(round(CANVAS_SIZE[0] * scale))),
            max(1, int(round(CANVAS_SIZE[1] * scale))))
    canvas = Image.new("RGBA", size, (0, 0, 0, 0))

    labels = []
    is_cover = False
    prepared_box = prepared_cart = None
    if box is not None:
        prepared_box, label, is_cover = prepare_box(box, layout, spine_cache, cache_key)
        labels.append(label)
    if cart is not None:
        prepared_cart, label = prepare_cart(cart, layout)
        labels.append(label)
    box_key, cart_key = "box_area", "cart_area"
    # landscape covers keep their format (override of box_keep_aspect_h/_v)
    box_keep = (True, True) if is_cover else (layout["box_keep_aspect_h"],
                                              layout["box_keep_aspect_v"])

    rects = {}
    for element in layout["order"]:
        if element == "screen" and screenshot is not None:
            draw_screen(canvas, screenshot, layout, scale, frame_color)
            rects["screen"] = scale_rect(layout["frame"], scale)
        elif element == "box" and prepared_box is not None:
            rects["box"] = paste_with_shadow(canvas, prepared_box, layout[box_key],
                                             layout, scale, *box_keep)
        elif element == "cart" and prepared_cart is not None:
            rects["cart"] = paste_with_shadow(canvas, prepared_cart, layout[cart_key],
                                              layout, scale, layout["cart_keep_aspect_h"],
                                              layout["cart_keep_aspect_v"])

    return {"image": canvas, "labels": labels, "box_key": box_key,
            "cart_key": cart_key, "rects": rects}


def create_view(media: MediaSet, key: str, layout: dict) -> str:
    """Creates (or copies) the mix image of one game. Returns a status line."""
    snap_path, box_path, cart_path = media.paths(key)
    media.output.mkdir(parents=True, exist_ok=True)
    output_path = media.output / f"{snap_path.stem}.png"
    screenshot = load_image(snap_path)
    if box_path is None and cart_path is None:
        screenshot.save(output_path, "PNG")  # overwrites an existing file
        return f"Copied (neither box nor cart): {output_path.name}"
    result = render(screenshot, load_image(box_path), load_image(cart_path), layout)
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
        description="Creates mix images from screenshots, boxes and cartridges.")
    parser.add_argument("folder", nargs="?",
                        help="media folder with the folders for screenshots, boxes and cartridges")
    parser.add_argument("--system", default="",
                        help="QuickPlay system name (chooses the layout)")
    parser.add_argument("--output", default="",
                        help="name of the output folder for this run "
                             f"(else the one in miximages.ini, default: {DEFAULT_OUTPUT})")
    parser.add_argument("--ask", action="store_true",
                        help="ask before writing into an existing output folder")
    args = parser.parse_args()

    base_folder = (Path(args.folder).expanduser().resolve() if args.folder
                   else Path.cwd())
    try:
        folders = read_media_folders()
    except MediaFoldersError as error:
        print(f"Error: {error}", file=sys.stderr)
        return 1
    for note in folder_notes(folders):
        print(f"Note: {note}")
    if not (base_folder / folders["screen"]).is_dir():
        print(f"Error: folder not found: {base_folder / folders['screen']}", file=sys.stderr)
        return 1

    system = guess_system(base_folder, args.system)
    store = LayoutStore()
    for warning in store.warnings:
        print(f"Warning (miximages.ini): {warning}")
    layout, source = store.layout_for_system(system)
    print(f"System: {system}  (layout: {'own' if source == 'system' else 'default'})")
    print(f"Media folder: {base_folder}")

    output = args.output.strip() or store.output_folder()
    problem = check_output_name(output, folders)
    if problem:
        print(f"Error: output folder: {problem}", file=sys.stderr)
        return 1
    print(f"Output folder: {output}")
    note = output_note(output, folders)
    if note:
        print(f"WARNING: {note}")
    print()

    media = MediaSet(base_folder, folders, output)
    if not media.snaps:
        print(f"No screenshot images found in the folder {folders['screen']}.")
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
    print(f"Rotate landscape boxes: {'yes' if layout['box_rotate'] else 'no (landscape covers)'}")
    print(f"Done. Created: {created} | Copied: {copied} | Errors: {errors}")
    print(f"Results: {media.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
