#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
miximages_gui.py - layout editor for the MixImages tool of QuickPlay

Shows the mix image of a game of the current system and lets you move and
resize the screenshot frame, box, cartridge and marquee with the mouse. All
other options of miximages.py are check boxes and fields. Layouts are saved
in miximages.ini: per system, as default for all systems, or as named presets.
"Generate all" then creates the mix images of the whole media folder.

Mouse and keys in the preview:
    click            select an element (topmost first)
    drag             move it; drag a handle to resize
    arrow keys       move the selected element 1 px (Shift: 10 px)
    Ctrl+arrow keys  resize it 1 px (Shift: 10 px)

Usage:
    python miximages_gui.py "<media folder>" ["<QuickPlay system>"]
    (<media folder> contains the folders for screenshots, boxes ...)

Requires:
    pip install Pillow   (tkinter is part of the Python installer for Windows)
"""

import queue
import sys
import threading
import traceback
from pathlib import Path

try:
    import tkinter as tk
    from tkinter import messagebox, simpledialog, ttk
except ImportError:
    print("tkinter is missing. Install Python from python.org (tcl/tk is included).")
    sys.exit(1)

try:
    from PIL import Image, ImageTk
except ImportError:
    _root = tk.Tk()
    _root.withdraw()
    messagebox.showerror("MixImages",
                         "Pillow was not found.\n\nInstall it with:\n    pip install Pillow")
    sys.exit(1)

import miximages as mx


TITLE = "MixImages Layout Editor"

# element -> overlay colour
ELEMENT_COLORS = {"screen": "#d98a00", "box": "#1f9e1f", "cart": "#0a7fd0",
                  "marquee": "#b03ac0"}
ELEMENT_NAMES = {"screen": "Screenshot frame", "box": "Box", "cart": "Cartridge",
                 "marquee": "Marquee"}

# choice -> keep_aspect_h, keep_aspect_v
FIT_CHOICES = {"Keep aspect": (True, True), "Stretch width": (True, False),
               "Stretch height": (False, True), "Stretch all": (False, False)}

OUTLINE_CHOICES = {"Off": "off", "Dark marquees only": "dark", "All": "all"}

PREVIEW_BACKGROUND = "#e1e1e1"

HANDLES = ("nw", "n", "ne", "e", "se", "s", "sw", "w")
HANDLE_CURSORS = {
    "nw": "top_left_corner", "se": "bottom_right_corner",
    "ne": "top_right_corner", "sw": "bottom_left_corner",
    "n": "sb_v_double_arrow", "s": "sb_v_double_arrow",
    "e": "sb_h_double_arrow", "w": "sb_h_double_arrow",
    "move": "fleur",
}
MIN_SIZE = 16          # smallest width/height of an area (layout pixels)
HANDLE_SIZE = 5        # half size of a handle on screen (screen pixels)
PREVIEW_MAX_SIDE = 1400  # box/cart images are reduced to this for the preview
CACHE_GAMES = 12


# ------------------------------------------------------------
# Editing logic (no tkinter, so it can be tested on its own)
# ------------------------------------------------------------

def element_key(element: str, box_key: str, cart_key: str) -> str:
    """Layout key of the rectangle an element uses."""
    if element == "screen":
        return "frame"
    if element == "marquee":
        return "marquee_area"
    return box_key if element == "box" else cart_key


def visible_elements(layout: dict) -> list:
    """The elements in drawing order, the marquee only if it is switched on."""
    return [e for e in layout["order"] if e != "marquee" or layout["marquee"]]


def handle_points(rect) -> dict:
    x1, y1, x2, y2 = rect
    mx_, my_ = (x1 + x2) / 2, (y1 + y2) / 2
    return {"nw": (x1, y1), "n": (mx_, y1), "ne": (x2, y1), "e": (x2, my_),
            "se": (x2, y2), "s": (mx_, y2), "sw": (x1, y2), "w": (x1, my_)}


def apply_drag(rect, mode: str, dx: int, dy: int) -> tuple:
    """New rectangle after dragging by (dx, dy); mode 'move' or a handle name."""
    x1, y1, x2, y2 = rect
    if mode == "move":
        return (x1 + dx, y1 + dy, x2 + dx, y2 + dy)
    if "w" in mode:
        x1 = min(x1 + dx, x2 - MIN_SIZE)
    if "e" in mode:
        x2 = max(x2 + dx, x1 + MIN_SIZE)
    if "n" in mode:
        y1 = min(y1 + dy, y2 - MIN_SIZE)
    if "s" in mode:
        y2 = max(y2 + dy, y1 + MIN_SIZE)
    return (x1, y1, x2, y2)


def hit_test(layout: dict, box_key: str, cart_key: str, selected, x: float, y: float,
             handle_radius: float):
    """What is under the point (layout pixels)? Returns (element, mode) or None.
    The handles of the selected element come first, then the elements from the
    top of the drawing order down."""
    if selected:
        rect = layout[element_key(selected, box_key, cart_key)]
        for name, (hx, hy) in handle_points(rect).items():
            if abs(x - hx) <= handle_radius and abs(y - hy) <= handle_radius:
                return selected, name
    for element in reversed(visible_elements(layout)):
        x1, y1, x2, y2 = layout[element_key(element, box_key, cart_key)]
        if x1 <= x <= x2 and y1 <= y <= y2:
            return element, "move"
    return None


def move_in_order(order, element: str, step: int) -> tuple:
    """Moves an element in the drawing order: +1 = to the front, -1 = to the back,
    +9/-9 = all the way."""
    items = list(order)
    index = items.index(element)
    items.pop(index)
    if step >= 9:
        new_index = len(items)
    elif step <= -9:
        new_index = 0
    else:
        new_index = max(0, min(len(items), index + step))
    items.insert(new_index, element)
    return tuple(items)


def reduce_for_preview(image):
    if image is None or max(image.size) <= PREVIEW_MAX_SIDE:
        return image
    reduced = image.copy()
    reduced.thumbnail((PREVIEW_MAX_SIDE, PREVIEW_MAX_SIDE), Image.Resampling.LANCZOS)
    return reduced


def set_enabled(parent, enabled: bool) -> None:
    """Switches all controls in a frame on or off."""
    for child in parent.winfo_children():
        set_enabled(child, enabled)
        if isinstance(child, ttk.Widget):
            child.state(["!disabled" if enabled else "disabled"])


# ------------------------------------------------------------
# The window
# ------------------------------------------------------------

class EditorApp:

    def __init__(self, root: tk.Tk, base_folder: Path, system: str):
        self.root = root
        self.system = system
        self.store = mx.LayoutStore()
        self.media = mx.MediaSet(base_folder, mx.FOLDERS["output"])
        self.layout, self.source = self.store.layout_for_system(system)
        self.saved_layout = dict(self.layout)

        self.selected = "box"
        self.box_key, self.cart_key = "box_area", "cart_area"
        self.drag = None
        self.scale = 0.5
        self.offset = (0, 0)
        self.photo = None
        self.render_job = None
        self.updating = False      # True while widgets are filled from the layout
        self.image_cache = {}      # game key -> (images of media.paths, frame colour)
        self.spine_cache = {}
        self.game_keys = []
        self.current_key = None
        self.worker = None
        self.stop_flag = threading.Event()
        self.messages = queue.Queue()

        self.vars = {}             # layout key (or (key, index)) -> tk variable
        self.fit_vars = {}         # (keep_aspect_h key, _v key) -> tk variable
        self.rect_vars = []

        self.build_ui()
        self.fill_game_list()
        self.load_widgets()
        self.update_status()
        self.fit_window()
        self.root.protocol("WM_DELETE_WINDOW", self.on_close)
        for warning in self.store.warnings:
            self.set_info(f"miximages.ini: {warning}")
        if mx.unused_sources():
            self.set_info("\n".join(mx.unused_sources()))

    # --- building the window ---

    def build_ui(self) -> None:
        self.root.title(f"{TITLE} - {self.system}")

        self.root.columnconfigure(0, weight=1)
        self.root.rowconfigure(0, weight=1)

        self.canvas = tk.Canvas(self.root, background=PREVIEW_BACKGROUND, highlightthickness=0,
                                takefocus=1)
        self.canvas.grid(row=0, column=0, sticky="nsew")
        self.canvas.bind("<Configure>", lambda e: self.schedule_render(0))
        self.canvas.bind("<ButtonPress-1>", self.on_press)
        self.canvas.bind("<B1-Motion>", self.on_drag)
        self.canvas.bind("<ButtonRelease-1>", self.on_release)
        self.canvas.bind("<Motion>", self.on_hover)
        for key in ("Left", "Right", "Up", "Down"):
            self.canvas.bind(f"<{key}>", self.on_arrow)
            self.canvas.bind(f"<Shift-{key}>", self.on_arrow)
            self.canvas.bind(f"<Control-{key}>", self.on_arrow)
            self.canvas.bind(f"<Control-Shift-{key}>", self.on_arrow)

        side = ttk.Frame(self.root, padding=8)
        side.grid(row=0, column=1, sticky="ns")
        self.side = side
        side.columnconfigure(0, weight=1)

        # game selection
        game = ttk.LabelFrame(side, text="Game", padding=6)
        game.grid(row=0, column=0, sticky="ew")
        game.columnconfigure(1, weight=1)
        ttk.Button(game, text="<", width=3, command=lambda: self.step_game(-1)).grid(
            row=0, column=0)
        self.game_var = tk.StringVar()
        self.game_combo = ttk.Combobox(game, textvariable=self.game_var, state="readonly",
                                       width=30)
        self.game_combo.grid(row=0, column=1, sticky="ew", padx=4)
        self.game_combo.bind("<<ComboboxSelected>>", self.on_game_selected)
        ttk.Button(game, text=">", width=3, command=lambda: self.step_game(1)).grid(
            row=0, column=2)
        self.only_with_var = tk.BooleanVar(value=True)
        ttk.Checkbutton(game, text="Only games with box, cartridge or marquee",
                        variable=self.only_with_var, command=self.fill_game_list).grid(
            row=1, column=0, columnspan=3, sticky="w", pady=(4, 0))
        self.used_label = ttk.Label(game, text="Uses: -", foreground="#555555")
        self.used_label.grid(row=2, column=0, columnspan=3, sticky="w")

        notebook = ttk.Notebook(side)
        notebook.grid(row=1, column=0, sticky="nsew", pady=8)
        notebook.add(self.build_layout_tab(notebook), text="Layout")
        notebook.add(self.build_options_tab(notebook), text="Options")
        notebook.add(self.build_landscape_tab(notebook), text="Landscape boxes")

        # saving
        save = ttk.LabelFrame(side, text="Save layout", padding=6)
        save.grid(row=2, column=0, sticky="ew")
        save.columnconfigure(0, weight=1)
        save.columnconfigure(1, weight=1)
        self.layout_label = ttk.Label(save, text="", wraplength=320)
        self.layout_label.grid(row=0, column=0, columnspan=2, sticky="w")
        ttk.Button(save, text="Save for this system", command=self.save_system).grid(
            row=1, column=0, sticky="ew", padx=(0, 2), pady=2)
        ttk.Button(save, text="Save as default", command=self.save_default).grid(
            row=1, column=1, sticky="ew", padx=(2, 0), pady=2)
        ttk.Button(save, text="Undo changes", command=self.undo_changes).grid(
            row=2, column=0, sticky="ew", padx=(0, 2), pady=2)
        self.use_default_button = ttk.Button(save, text="Delete system layout",
                                             command=self.use_default)
        self.use_default_button.grid(row=2, column=1, sticky="ew", padx=(2, 0), pady=2)
        presets = ttk.Frame(save)
        presets.grid(row=3, column=0, columnspan=2, sticky="ew", pady=(6, 0))
        presets.columnconfigure(1, weight=1)
        ttk.Label(presets, text="Preset").grid(row=0, column=0, sticky="w")
        self.preset_var = tk.StringVar()
        self.preset_combo = ttk.Combobox(presets, textvariable=self.preset_var,
                                         state="readonly", width=16, height=20)
        self.preset_combo.grid(row=0, column=1, columnspan=3, sticky="ew", padx=(4, 0))
        ttk.Button(presets, text="Load", command=self.load_preset).grid(
            row=1, column=1, sticky="ew", padx=(4, 2), pady=(2, 0))
        ttk.Button(presets, text="Save as...", command=self.save_preset).grid(
            row=1, column=2, sticky="ew", padx=2, pady=(2, 0))
        self.delete_preset_button = ttk.Button(presets, text="Delete",
                                               command=self.delete_preset)
        self.delete_preset_button.grid(row=1, column=3, sticky="ew", padx=(2, 0), pady=(2, 0))
        self.preset_var.trace_add("write", lambda *a: self.update_preset_button())
        self.fill_presets()

        # generating
        gen = ttk.LabelFrame(side, text="Create mix images", padding=6)
        gen.grid(row=3, column=0, sticky="ew", pady=(8, 0))
        gen.columnconfigure(0, weight=1)
        self.generate_button = ttk.Button(gen, text="Generate all", command=self.generate)
        self.generate_button.grid(row=0, column=0, sticky="ew")
        self.stop_button = ttk.Button(gen, text="Stop", command=self.stop_flag.set,
                                      state="disabled")
        self.stop_button.grid(row=0, column=1, padx=(4, 0))
        self.progress = ttk.Progressbar(gen, mode="determinate")
        self.progress.grid(row=1, column=0, columnspan=2, sticky="ew", pady=(4, 0))
        self.info_label = ttk.Label(gen, text=f"Folder: {self.media.output}",
                                    wraplength=320, foreground="#555555")
        self.info_label.grid(row=2, column=0, columnspan=2, sticky="w", pady=(4, 0))
        ttk.Label(gen, text="The folder names are set in QuickPlay: Utilities -> Media Folders",
                  wraplength=320, foreground="#555555").grid(
            row=3, column=0, columnspan=2, sticky="w", pady=(4, 0))

    def fit_window(self) -> None:
        """Window as high as the side panel needs (but not higher than the screen)."""
        self.root.update_idletasks()
        need_h = self.side.winfo_reqheight() + 40  # room for longer status texts
        screen_w = self.root.winfo_screenwidth()
        screen_h = self.root.winfo_screenheight()
        height = min(max(760, need_h), screen_h - 80)
        width = min(max(1200, int(height * 1.3) + self.side.winfo_reqwidth()), screen_w - 40)
        self.root.geometry(f"{width}x{height}")
        self.root.minsize(min(1000, width), min(need_h, height))

    def add_number(self, parent, row, label, key, low, high, increment=1.0,
                   is_float=False, column=0):
        ttk.Label(parent, text=label).grid(row=row, column=column, sticky="w", pady=1)
        var = tk.StringVar()
        spin = ttk.Spinbox(parent, from_=low, to=high, increment=increment,
                           textvariable=var, width=8,
                           format="%.2f" if is_float else "%.0f")
        spin.grid(row=row, column=column + 1, sticky="w", padx=4, pady=1)
        self.vars[key] = var
        var.trace_add("write", lambda *a, k=key: self.on_var_changed(k))
        return spin

    def add_check(self, parent, row, label, key, columnspan=2):
        var = tk.BooleanVar()
        check = ttk.Checkbutton(parent, text=label, variable=var)
        check.grid(row=row, column=0, columnspan=columnspan, sticky="w", pady=1)
        self.vars[key] = var
        var.trace_add("write", lambda *a, k=key: self.on_var_changed(k))
        return check

    def add_choice(self, parent, row, label, key_h, key_v) -> None:
        """Drop-down list for a pair of keep_aspect_h/_v."""
        ttk.Label(parent, text=label).grid(row=row, column=0, sticky="w", pady=1)
        var = tk.StringVar()
        combo = ttk.Combobox(parent, textvariable=var, state="readonly", width=14,
                             values=list(FIT_CHOICES))
        combo.grid(row=row, column=1, sticky="w", padx=4, pady=1)
        self.fit_vars[(key_h, key_v)] = var

        def changed(_event=None):
            self.layout[key_h], self.layout[key_v] = FIT_CHOICES[var.get()]
            self.layout_changed()
        combo.bind("<<ComboboxSelected>>", changed)

    def build_layout_tab(self, parent) -> ttk.Frame:
        tab = ttk.Frame(parent, padding=8)
        elements = ttk.Frame(tab)
        elements.grid(row=0, column=0, columnspan=4, sticky="w")
        self.sel_var = tk.StringVar(value=self.selected)
        self.radios = {}
        for row, element in enumerate(mx.ELEMENTS):
            radio = ttk.Radiobutton(elements, text=ELEMENT_NAMES[element], value=element,
                                    variable=self.sel_var,
                                    command=lambda: self.select(self.sel_var.get()))
            radio.grid(row=row, column=0, sticky="w", padx=(0, 16))
            self.radios[element] = radio
        for element, text, key in (("box", "use 3D box (if there is one)", "box_3d"),
                                   ("marquee", "show", "marquee")):
            line = ttk.Frame(elements)
            line.grid(row=mx.ELEMENTS.index(element), column=1, sticky="w")
            check = self.add_check(line, 0, text, key)
            if not mx.FOLDERS[key]:
                check.config(text="no folder set for " + mx.MEDIA_TYPES[key], state="disabled")

        self.area_label = ttk.Label(tab, text="", foreground="#555555", wraplength=300)
        self.area_label.grid(row=4, column=0, columnspan=4, sticky="w", pady=(4, 4))

        for index, name in enumerate(("X1", "Y1", "X2", "Y2")):
            row, column = 5 + index // 2, (index % 2) * 2
            ttk.Label(tab, text=name).grid(row=row, column=column, sticky="w")
            var = tk.StringVar()
            ttk.Spinbox(tab, from_=-2000, to=4000, increment=1, textvariable=var,
                        width=7).grid(row=row, column=column + 1, sticky="w", padx=4, pady=1)
            var.trace_add("write", lambda *a: self.on_rect_changed())
            self.rect_vars.append(var)
        self.size_label = ttk.Label(tab, text="")
        self.size_label.grid(row=7, column=0, columnspan=4, sticky="w")

        center = ttk.Frame(tab)
        center.grid(row=8, column=0, columnspan=4, sticky="w", pady=(6, 0))
        ttk.Button(center, text="Center horizontally", command=self.center_horizontally).grid(
            row=0, column=0)
        ttk.Label(center, text="(all elements together)", foreground="#555555").grid(
            row=0, column=1, padx=(6, 0))

        order = ttk.LabelFrame(tab, text="Drawing order", padding=4)
        order.grid(row=9, column=0, columnspan=4, sticky="ew", pady=(8, 0))
        for column in range(4):
            order.columnconfigure(column, weight=1)
        for column, (text, step) in enumerate((("To front", 9), ("Forward", 1),
                                                ("Backward", -1), ("To back", -9))):
            ttk.Button(order, text=text, command=lambda s=step: self.change_order(s)).grid(
                row=0, column=column, sticky="ew", padx=1)
        self.order_label = ttk.Label(order, text="")
        self.order_label.grid(row=1, column=0, columnspan=4, sticky="w", pady=(4, 0))

        ttk.Label(tab, wraplength=300, foreground="#555555", justify="left", text=(
            "Drag to move, drag a handle to resize. Arrow keys: 1 px "
            "(Shift: 10 px), with Ctrl: size.")).grid(
            row=10, column=0, columnspan=4, sticky="w", pady=(8, 0))
        return tab

    def build_options_tab(self, parent) -> ttk.Frame:
        tab = ttk.Frame(parent, padding=8)
        ttk.Label(tab, text="Screenshot").grid(row=0, column=0, columnspan=2, sticky="w")
        self.add_check(tab, 1, "Keep aspect ratio", "keep_aspect_ratio")
        self.add_number(tab, 2, "Frame border", "frame_border", 0, 200)
        self.add_number(tab, 3, "Frame corner radius", "frame_radius", 0, 200)

        ttk.Separator(tab).grid(row=4, column=0, columnspan=2, sticky="ew", pady=6)
        ttk.Label(tab, text="Fit into the area").grid(row=5, column=0, columnspan=2, sticky="w")
        self.add_choice(tab, 6, "Box", "box_keep_aspect_h", "box_keep_aspect_v")
        self.add_choice(tab, 7, "Cartridge", "cart_keep_aspect_h", "cart_keep_aspect_v")
        ttk.Label(tab, text="3D boxes and marquees always keep their aspect ratio.",
                  foreground="#555555", wraplength=300).grid(
            row=8, column=0, columnspan=2, sticky="w")

        ttk.Separator(tab).grid(row=10, column=0, columnspan=2, sticky="ew", pady=6)
        ttk.Label(tab, text="Shadow of box, cartridge and marquee").grid(
            row=11, column=0, columnspan=2, sticky="w")
        self.add_number(tab, 12, "Offset right", ("shadow_offset", 0), -100, 100)
        self.add_number(tab, 13, "Offset down", ("shadow_offset", 1), -100, 100)
        self.add_number(tab, 14, "Blur", "shadow_blur", 0, 100)
        self.add_number(tab, 15, "Opacity (0-255)", "shadow_opacity", 0, 255)

        ttk.Separator(tab).grid(row=16, column=0, columnspan=2, sticky="ew", pady=6)
        ttk.Label(tab, text="Marquee outline").grid(row=17, column=0, sticky="w", pady=1)
        self.outline_var = tk.StringVar()
        self.outline_combo = ttk.Combobox(tab, textvariable=self.outline_var, width=18,
                                          state="readonly", values=list(OUTLINE_CHOICES))
        self.outline_combo.grid(row=17, column=1, sticky="w", padx=4, pady=1)
        self.outline_combo.bind("<<ComboboxSelected>>", self.on_outline_changed)
        self.outline_spin = self.add_number(tab, 18, "Width", "marquee_outline_width", 1, 40)
        return tab

    def build_landscape_tab(self, parent) -> ttk.Frame:
        """One frame inside the other: each is only active with the option above it."""
        tab = ttk.Frame(parent, padding=8)
        self.add_check(tab, 0, "Special settings for landscape boxes", "landscape_boxes")
        ttk.Label(tab, text="Off: landscape boxes are shown like the others.",
                  foreground="#555555", wraplength=300).grid(row=1, column=0, sticky="w")

        self.landscape_frame = ttk.Frame(tab)
        self.landscape_frame.grid(row=2, column=0, sticky="w", padx=(16, 0), pady=(6, 0))
        self.rotate_var = tk.StringVar()
        for row, (text, value) in enumerate((("Rotate to the left", "left"),
                                             ("Rotate to the right", "right"),
                                             ("Do not rotate (2D boxes: covers, e.g. CD)", ""))):
            ttk.Radiobutton(self.landscape_frame, text=text, value=value,
                            variable=self.rotate_var, command=self.on_rotate_changed).grid(
                row=row, column=0, sticky="w", pady=1)

        self.cover_frame = ttk.Frame(self.landscape_frame)
        self.cover_frame.grid(row=3, column=0, sticky="w", padx=(16, 0))
        self.add_check(self.cover_frame, 0, "Keep aspect ratio of the cover",
                       "cd_keep_aspect_ratio")
        self.ratio_spin = self.add_number(self.cover_frame, 1, "Otherwise width/height",
                                          "cd_display_ratio", 0.2, 4.0, 0.01, True)
        self.add_check(self.cover_frame, 2, "Remove scanned spines", "remove_spines")

        self.spine_frame = ttk.Frame(self.cover_frame)
        self.spine_frame.grid(row=3, column=0, columnspan=2, sticky="w", padx=(16, 0))
        self.add_number(self.spine_frame, 0, "Cover ratio without spines", "cd_cover_ratio",
                        0.5, 3.0, 0.01, True)
        self.add_number(self.spine_frame, 1, "Ratio tolerance", "spine_ratio_tolerance",
                        0.0, 0.5, 0.01, True)
        self.add_number(self.spine_frame, 2, "Search width (share)", "spine_search_width",
                        0.01, 0.4, 0.01, True)
        self.add_number(self.spine_frame, 3, "Edge strength (0-255)", "spine_edge_min", 1, 255)
        self.add_number(self.spine_frame, 4, "Line length (share)", "spine_line_min",
                        0.1, 1.0, 0.05, True)
        ttk.Label(self.spine_frame, wraplength=250, foreground="#555555", justify="left", text=(
            "The cover ratio is the real format of a scan without spines (Mega-CD: 1.18). "
            "It is only used to find the spines.")).grid(
            row=5, column=0, columnspan=2, sticky="w")
        return tab

    # --- games ---

    def fill_game_list(self) -> None:
        keys = self.media.keys()
        if self.only_with_var.get():
            with_media = [k for k in keys if any(self.media.paths(k)[1:])]
            if with_media:
                keys = with_media
        self.game_keys = keys
        self.game_combo["values"] = [self.media.snaps[k].stem for k in keys]
        if not keys:
            self.current_key = None
            self.game_var.set(f"(no screenshots in {mx.FOLDERS['screen']})")
            self.schedule_render(0)
            return
        if self.current_key not in keys:
            self.current_key = keys[0]
        self.game_combo.current(keys.index(self.current_key))
        self.schedule_render(0)

    def step_game(self, step: int) -> None:
        if not self.game_keys:
            return
        index = self.game_keys.index(self.current_key) if self.current_key in self.game_keys else 0
        index = (index + step) % len(self.game_keys)
        self.current_key = self.game_keys[index]
        self.game_combo.current(index)
        self.schedule_render(0)

    def on_game_selected(self, _event=None) -> None:
        index = self.game_combo.current()
        if 0 <= index < len(self.game_keys):
            self.current_key = self.game_keys[index]
            self.canvas.focus_set()
            self.schedule_render(0)

    def game_images(self, key):
        if key in self.image_cache:
            return self.image_cache[key]
        snap_path, *other_paths = self.media.paths(key)
        snap = mx.load_image(snap_path)
        others = [reduce_for_preview(mx.load_image(path)) for path in other_paths]
        images = (snap, *others, mx.derive_frame_color(snap))
        if len(self.image_cache) >= CACHE_GAMES:
            self.image_cache.pop(next(iter(self.image_cache)))
        self.image_cache[key] = images
        return images

    # --- preview ---

    def schedule_render(self, delay: int = 40) -> None:
        if self.render_job is not None:
            self.root.after_cancel(self.render_job)
        self.render_job = self.root.after(delay, self.render_preview)

    def render_preview(self) -> None:
        self.render_job = None
        width = max(50, self.canvas.winfo_width())
        height = max(50, self.canvas.winfo_height())
        margin = 16
        self.scale = max(0.05, min((width - 2 * margin) / mx.CANVAS_SIZE[0],
                                   (height - 2 * margin) / mx.CANVAS_SIZE[1]))
        view_w = int(round(mx.CANVAS_SIZE[0] * self.scale))
        view_h = int(round(mx.CANVAS_SIZE[1] * self.scale))
        self.offset = ((width - view_w) // 2, (height - view_h) // 2)

        self.canvas.delete("all")
        ox, oy = self.offset
        self.canvas.create_rectangle(ox, oy, ox + view_w, oy + view_h,
                                     fill=PREVIEW_BACKGROUND, outline="#9a9a9a", dash=(2, 4))

        labels = []
        if self.current_key is not None:
            try:
                snap, box, box_3d, cart, marquee, frame_color = self.game_images(
                    self.current_key)
                result = mx.render(snap, box, cart, self.layout, self.scale,
                                   self.spine_cache, self.current_key, frame_color,
                                   box_3d, marquee)
                keys_changed = (self.box_key, self.cart_key) != (result["box_key"],
                                                                  result["cart_key"])
                self.box_key, self.cart_key = result["box_key"], result["cart_key"]
                if keys_changed:
                    self.fill_rect_vars()   # the fields must show the area in use
                labels = result["labels"]
                self.photo = ImageTk.PhotoImage(result["image"])
                self.canvas.create_image(ox, oy, image=self.photo, anchor="nw")
            except Exception as error:  # show the problem, keep the editor usable
                self.canvas.create_text(ox + 20, oy + 20, anchor="nw", fill="#ff8080",
                                        text=f"Cannot show this game:\n{error}")
        self.used_label.config(text=("Uses: " + " + ".join(labels)) if labels else
                               "Uses: screenshot only")
        self.draw_overlays()
        self.update_area_label()
        # longer texts (e.g. the area description) can make the side panel
        # higher: grow the window if it no longer fits (only up to the screen)
        self.root.update_idletasks()
        if (self.side.winfo_reqheight() > self.root.winfo_height() and
                self.root.winfo_height() < self.root.winfo_screenheight() - 80):
            self.fit_window()

    def to_screen(self, x, y):
        return self.offset[0] + x * self.scale, self.offset[1] + y * self.scale

    def to_layout(self, x, y):
        return (x - self.offset[0]) / self.scale, (y - self.offset[1]) / self.scale

    def draw_overlays(self) -> None:
        self.canvas.delete("overlay")
        for element in visible_elements(self.layout):
            rect = self.layout[element_key(element, self.box_key, self.cart_key)]
            x1, y1 = self.to_screen(rect[0], rect[1])
            x2, y2 = self.to_screen(rect[2], rect[3])
            color = ELEMENT_COLORS[element]
            if element == self.selected:
                self.canvas.create_rectangle(x1, y1, x2, y2, outline=color, width=2,
                                             tags="overlay")
            else:
                self.canvas.create_rectangle(x1, y1, x2, y2, outline=color, width=1,
                                             dash=(4, 4), tags="overlay")
        rect = self.layout[element_key(self.selected, self.box_key, self.cart_key)]
        for hx, hy in handle_points(rect).values():
            sx, sy = self.to_screen(hx, hy)
            self.canvas.create_rectangle(sx - HANDLE_SIZE, sy - HANDLE_SIZE,
                                         sx + HANDLE_SIZE, sy + HANDLE_SIZE,
                                         fill="white", outline="black", tags="overlay")

    def update_area_label(self) -> None:
        key = element_key(self.selected, self.box_key, self.cart_key)
        texts = {
            "frame": "Screenshot frame (the screenshot sits 'frame border' px inside).",
            "box_area": "Box area (the same for every game).",
            "cart_area": "Cartridge area (the same for every game).",
            "marquee_area": "Marquee area (the same for every game).",
        }
        self.area_label.config(text=texts.get(key, key))

    # --- mouse and keys ---

    def handle_radius(self) -> float:
        return (HANDLE_SIZE + 2) / self.scale

    def on_press(self, event) -> None:
        self.canvas.focus_set()
        x, y = self.to_layout(event.x, event.y)
        hit = hit_test(self.layout, self.box_key, self.cart_key, self.selected, x, y,
                       self.handle_radius())
        if hit is None:
            self.drag = None
            return
        element, mode = hit
        if element != self.selected:
            self.select(element)
        key = element_key(element, self.box_key, self.cart_key)
        self.drag = {"key": key, "mode": mode, "start": (x, y),
                     "rect": self.layout[key]}

    def on_drag(self, event) -> None:
        if not self.drag:
            return
        x, y = self.to_layout(event.x, event.y)
        dx = int(round(x - self.drag["start"][0]))
        dy = int(round(y - self.drag["start"][1]))
        self.set_rect(self.drag["key"], apply_drag(self.drag["rect"], self.drag["mode"],
                                                   dx, dy))

    def on_release(self, _event) -> None:
        if self.drag:
            self.drag = None
            self.schedule_render(0)

    def on_hover(self, event) -> None:
        if self.drag:
            return
        x, y = self.to_layout(event.x, event.y)
        hit = hit_test(self.layout, self.box_key, self.cart_key, self.selected, x, y,
                       self.handle_radius())
        cursor = HANDLE_CURSORS.get(hit[1], "") if hit else ""
        try:
            self.canvas.config(cursor=cursor)
        except tk.TclError:
            self.canvas.config(cursor="")

    def on_arrow(self, event) -> str:
        step = 10 if event.state & 0x0001 else 1          # Shift
        resize = bool(event.state & 0x0004)               # Ctrl
        dx = {"Left": -step, "Right": step}.get(event.keysym, 0)
        dy = {"Up": -step, "Down": step}.get(event.keysym, 0)
        key = element_key(self.selected, self.box_key, self.cart_key)
        self.set_rect(key, apply_drag(self.layout[key], "se" if resize else "move", dx, dy))
        return "break"

    # --- changing the layout ---

    def select(self, element: str) -> None:
        self.selected = element
        self.sel_var.set(element)
        self.fill_rect_vars()
        self.draw_overlays()
        self.update_area_label()

    def set_rect(self, key: str, rect) -> None:
        self.layout[key] = tuple(int(v) for v in rect)
        self.fill_rect_vars()
        self.draw_overlays()
        self.update_status()
        self.schedule_render()

    def center_horizontally(self) -> None:
        """Moves all areas together, so that what is visible of this game (without
        shadow) has the same distance to the left and right edge of the mix image."""
        if self.current_key is None:
            return
        try:
            snap, box, box_3d, cart, marquee, frame_color = self.game_images(self.current_key)
            rects = mx.render(snap, box, cart, self.layout, 1.0, self.spine_cache,
                              self.current_key, frame_color, box_3d, marquee)["rects"]
        except Exception as error:
            self.set_info(f"Cannot center: {error}")
            return
        if not rects:
            return
        left = min(rect[0] for rect in rects.values())
        right = mx.CANVAS_SIZE[0] - max(rect[2] for rect in rects.values())
        move = int((right - left) / 2)
        for key in ("frame", "box_area", "cart_area", "marquee_area"):
            x1, y1, x2, y2 = self.layout[key]
            self.layout[key] = (x1 + move, y1, x2 + move, y2)
        self.fill_rect_vars()
        self.layout_changed()
        self.set_info(f"Centered: left {left + move} px, right {right - move} px.")

    def change_order(self, step: int) -> None:
        self.layout["order"] = move_in_order(self.layout["order"], self.selected, step)
        self.update_status()
        self.schedule_render(0)

    def fill_rect_vars(self) -> None:
        key = element_key(self.selected, self.box_key, self.cart_key)
        rect = self.layout[key]
        self.updating = True
        try:
            for var, value in zip(self.rect_vars, rect):
                var.set(str(value))
        finally:
            self.updating = False
        self.size_label.config(text=f"Size: {rect[2] - rect[0]} x {rect[3] - rect[1]} px")

    def on_rect_changed(self) -> None:
        if self.updating:
            return
        try:
            values = tuple(int(round(float(v.get()))) for v in self.rect_vars)
        except ValueError:
            return  # still typing
        key = element_key(self.selected, self.box_key, self.cart_key)
        x1, y1, x2, y2 = values
        if x2 - x1 < MIN_SIZE or y2 - y1 < MIN_SIZE:
            return
        self.layout[key] = values
        self.size_label.config(text=f"Size: {x2 - x1} x {y2 - y1} px")
        self.draw_overlays()
        self.update_status()
        self.schedule_render()

    def on_var_changed(self, key) -> None:
        if self.updating:
            return
        var = self.vars[key]
        try:
            if isinstance(key, tuple):
                name, index = key
                values = list(self.layout[name])
                values[index] = int(round(float(var.get())))
                self.layout[name] = tuple(values)
            else:
                raw = var.get()
                self.layout[key] = mx.parse_value(key, mx.format_value(raw))
        except (ValueError, tk.TclError):
            return  # still typing
        self.layout_changed()

    def on_rotate_changed(self) -> None:
        value = self.rotate_var.get()
        self.layout["box_rotate"] = bool(value)
        if value:
            self.layout["box_rotate_right"] = value == "right"
        self.layout_changed()

    def on_outline_changed(self, _event=None) -> None:
        self.layout["marquee_outline"] = OUTLINE_CHOICES[self.outline_var.get()]
        self.layout_changed()

    def layout_changed(self) -> None:
        self.update_states()
        self.update_status()
        self.schedule_render()

    def update_states(self) -> None:
        """Only settings that have an effect can be used."""
        layout = self.layout
        landscape = layout["landscape_boxes"]
        cover = landscape and not layout["box_rotate"]
        set_enabled(self.landscape_frame, landscape)
        set_enabled(self.cover_frame, cover)
        set_enabled(self.spine_frame, cover and layout["remove_spines"])
        self.ratio_spin.config(
            state="normal" if cover and not layout["cd_keep_aspect_ratio"] else "disabled")
        self.outline_combo.config(state="readonly" if layout["marquee"] else "disabled")
        self.outline_spin.config(
            state="normal" if layout["marquee"] and layout["marquee_outline"] != "off"
            else "disabled")
        self.radios["marquee"].config(state="normal" if layout["marquee"] else "disabled")
        if self.selected == "marquee" and not layout["marquee"]:
            self.select("box")

    def load_widgets(self) -> None:
        """Fills all fields from self.layout."""
        self.updating = True
        try:
            for key, var in self.vars.items():
                if isinstance(key, tuple):
                    name, index = key
                    var.set(str(self.layout[name][index]))
                elif isinstance(var, tk.BooleanVar):
                    var.set(bool(self.layout[key]))
                elif isinstance(mx.DEFAULT_LAYOUT[key], float):
                    var.set(f"{self.layout[key]:.2f}")
                else:
                    var.set(str(self.layout[key]))
        finally:
            self.updating = False
        for (key_h, key_v), var in self.fit_vars.items():
            fit = (self.layout[key_h], self.layout[key_v])
            var.set(next(name for name, value in FIT_CHOICES.items() if value == fit))
        self.outline_var.set(next(name for name, value in OUTLINE_CHOICES.items()
                                  if value == self.layout["marquee_outline"]))
        self.rotate_var.set("" if not self.layout["box_rotate"] else
                            "right" if self.layout["box_rotate_right"] else "left")
        self.update_states()
        self.fill_rect_vars()
        self.schedule_render(0)

    def set_layout(self, layout: dict) -> None:
        self.layout = mx.normalize_layout(layout)
        self.load_widgets()
        self.update_status()

    # --- status ---

    def is_dirty(self) -> bool:
        return self.layout != self.saved_layout

    def update_status(self) -> None:
        source = ("own layout" if self.source == "system" else "default layout")
        dirty = self.is_dirty()
        self.layout_label.config(
            text=f"{self.system}: {source}" + ("  (changed, not saved)" if dirty else ""))
        self.root.title(f"{TITLE} - {self.system}" + (" *" if dirty else ""))
        self.order_label.config(
            text="Back to front: " + ", ".join(ELEMENT_NAMES[e] for e in visible_elements(self.layout)))
        self.use_default_button.config(
            state="normal" if self.store.has_system(self.system) else "disabled")

    def set_info(self, text: str) -> None:
        self.info_label.config(text=text)

    # --- saving ---

    def save_system(self) -> bool:
        try:
            self.store.save_system(self.system, self.layout)
        except OSError as error:
            messagebox.showerror(TITLE, f"Could not save miximages.ini:\n{error}")
            return False
        self.source = "system"
        self.saved_layout = dict(self.layout)
        self.fill_presets()
        self.update_status()
        self.set_info(f"Layout saved for {self.system}.")
        return True

    def save_default(self) -> None:
        if not messagebox.askyesno(TITLE, "Save this layout as default?\n\nIt is used by "
                                   "every system that has no own layout."):
            return
        try:
            self.store.save_default(self.layout)
        except OSError as error:
            messagebox.showerror(TITLE, f"Could not save miximages.ini:\n{error}")
            return
        if self.source == "default":
            self.saved_layout = dict(self.layout)
        self.update_status()
        self.set_info("Default layout saved.")

    def undo_changes(self) -> None:
        self.set_layout(dict(self.saved_layout))
        self.set_info("Changes undone.")

    def use_default(self) -> None:
        if not self.store.has_system(self.system):
            return
        if not messagebox.askyesno(TITLE, f"Remove the own layout of {self.system}?\n\n"
                                   "The system then uses the default layout."):
            return
        try:
            self.store.remove_system(self.system)
        except OSError as error:
            messagebox.showerror(TITLE, f"Could not save miximages.ini:\n{error}")
            return
        self.layout, self.source = self.store.layout_for_system(self.system)
        self.saved_layout = dict(self.layout)
        self.fill_presets()
        self.load_widgets()
        self.update_status()
        self.set_info(f"{self.system} uses the default layout now.")

    def ask_save_changes(self) -> bool:
        """Asks about unsaved changes. Returns False if the user cancels."""
        if not self.is_dirty():
            return True
        answer = messagebox.askyesnocancel(
            TITLE, f"The layout of {self.system} has unsaved changes.\n\n"
                   "Save them for this system?")
        if answer is None:
            return False
        if answer:
            return self.save_system()
        return True

    # --- presets ---

    def fill_presets(self) -> None:
        names = self.store.preset_names()
        self.preset_combo["values"] = names
        if self.preset_var.get() not in names:
            self.preset_var.set(names[0] if names else "")

    def update_preset_button(self) -> None:
        name = self.preset_var.get()
        self.delete_preset_button.config(
            state="disabled" if not name or mx.is_fixed_preset(name) else "normal")

    def load_preset(self) -> None:
        name = self.preset_var.get()
        if not name:
            return
        self.set_layout(self.store.preset_layout(name))
        self.set_info(f"Preset '{name}' loaded - save it for the system to keep it.")

    def save_preset(self) -> None:
        name = self.preset_var.get()
        name = simpledialog.askstring(TITLE, "Name of the preset:", parent=self.root,
                                      initialvalue="" if mx.is_fixed_preset(name) else name)
        if not name or not name.strip():
            return
        name = name.strip().replace("[", "(").replace("]", ")")
        if mx.is_fixed_preset(name):
            messagebox.showinfo(TITLE, f"'{name}' is a fixed preset. Please use another name.")
            return
        if name in self.store.preset_names() and not messagebox.askyesno(
                TITLE, f"Overwrite the preset '{name}'?"):
            return
        try:
            self.store.save_preset(name, self.layout)
        except OSError as error:
            messagebox.showerror(TITLE, f"Could not save miximages.ini:\n{error}")
            return
        self.preset_var.set(name)
        self.fill_presets()
        self.set_info(f"Preset '{name}' saved.")

    def delete_preset(self) -> None:
        name = self.preset_var.get()
        if not name or not messagebox.askyesno(TITLE, f"Delete the preset '{name}'?"):
            return
        try:
            self.store.remove_preset(name)
        except OSError as error:
            messagebox.showerror(TITLE, f"Could not save miximages.ini:\n{error}")
            return
        self.preset_var.set("")
        self.fill_presets()
        self.set_info(f"Preset '{name}' deleted.")

    # --- generating ---

    def generate(self) -> None:
        keys = self.media.keys()
        if not keys:
            messagebox.showinfo(TITLE, "There are no screenshots in the folder "
                                f"{mx.FOLDERS['screen']}.")
            return
        problem = mx.check_output_name(self.media.output.name)
        if problem:
            messagebox.showerror(TITLE, f"Output folder: {problem}")
            return
        if not self.ask_save_changes():
            return
        text = (f"Create the mix images of {len(keys)} games in\n{self.media.output}?")
        if self.media.output.is_dir():
            text += "\n\nExisting images with the same name are overwritten."
        if not messagebox.askyesno(TITLE, text):
            return
        self.stop_flag.clear()
        self.generate_button.config(state="disabled")
        self.stop_button.config(state="normal")
        self.progress.config(maximum=len(keys), value=0)
        layout = dict(self.layout)
        self.worker = threading.Thread(target=self.generate_worker, args=(keys, layout),
                                       daemon=True)
        self.worker.start()
        self.root.after(100, self.poll_worker)

    def generate_worker(self, keys, layout) -> None:
        created = copied = 0
        errors = []
        for index, key in enumerate(keys, 1):
            if self.stop_flag.is_set():
                break
            try:
                line = mx.create_view(self.media, key, layout)
                if line.startswith("Copied"):
                    copied += 1
                else:
                    created += 1
            except Exception as error:  # one broken image must not stop the rest
                errors.append(f"{self.media.snaps[key].name}: {error}")
            self.messages.put(("progress", index, self.media.snaps[key].stem))
        self.messages.put(("done", created, copied, errors))

    def poll_worker(self) -> None:
        finished = None
        try:
            while True:
                message = self.messages.get_nowait()
                if message[0] == "progress":
                    self.progress.config(value=message[1])
                    self.set_info(f"{message[1]} / {self.progress['maximum']:.0f}: "
                                  f"{message[2]}")
                else:
                    finished = message
        except queue.Empty:
            pass
        if finished is None:
            self.root.after(100, self.poll_worker)
            return
        _, created, copied, errors = finished
        self.generate_button.config(state="normal")
        self.stop_button.config(state="disabled")
        stopped = " (stopped)" if self.stop_flag.is_set() else ""
        summary = (f"Done{stopped}. Created: {created} | Copied: {copied} | "
                   f"Errors: {len(errors)}")
        self.set_info(summary)
        text = summary + f"\n\nFolder: {self.media.output}"
        if errors:
            text += "\n\nErrors:\n" + "\n".join(errors[:15])
            if len(errors) > 15:
                text += f"\n... and {len(errors) - 15} more"
            messagebox.showwarning(TITLE, text)
        else:
            messagebox.showinfo(TITLE, text)

    # --- closing ---

    def on_close(self) -> None:
        if self.worker is not None and self.worker.is_alive():
            if not messagebox.askyesno(TITLE, "Mix images are still being created. "
                                       "Stop and close?"):
                return
            self.stop_flag.set()
        if not self.ask_save_changes():
            return
        self.root.destroy()


def main() -> int:
    if sys.platform == "win32":
        try:  # sharp text on high-DPI screens
            import ctypes
            ctypes.windll.shcore.SetProcessDpiAwareness(1)
        except Exception:
            pass

    root = tk.Tk()
    args = [a for a in sys.argv[1:]]
    if not args or not args[0].strip():
        root.withdraw()
        messagebox.showerror(TITLE, "No media folder given.\n\nStart it as a QuickPlay "
                             "tool with the parameter \"%MEDIADIR:Screenshots%\", or:\n"
                             "miximages_gui.py \"<media folder>\" [\"<system>\"]")
        return 1
    problem = mx.load_folders()
    if problem:
        root.withdraw()
        messagebox.showerror(TITLE, problem)
        return 1
    base = Path(args[0].strip().strip('"')).expanduser().resolve()
    if not (base / mx.FOLDERS["screen"]).is_dir():
        root.withdraw()
        messagebox.showerror(TITLE, f"Folder not found:\n{base / mx.FOLDERS['screen']}\n\n"
                             "The folder names are set in QuickPlay: Utilities -> Media Folders")
        return 1
    system = mx.guess_system(base, args[1] if len(args) > 1 else "")

    def report_error(exc_type, exc_value, exc_tb):
        text = "".join(traceback.format_exception(exc_type, exc_value, exc_tb))
        messagebox.showerror(TITLE, f"Unexpected error:\n\n{text[-1500:]}")

    root.report_callback_exception = report_error
    EditorApp(root, base, system)
    root.mainloop()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
