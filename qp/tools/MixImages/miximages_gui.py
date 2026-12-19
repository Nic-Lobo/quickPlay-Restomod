#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
miximages_gui.py - layout editor for the MixImages tool of QuickPlay

Shows the mix image of a game of the current system and lets you move and
resize the screenshot frame, the box and the cartridge with the mouse. All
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
    (<media folder> contains the folders for screenshots, boxes and cartridges,
    named as set in QuickPlay: Utilities -> Media Folders)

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
ELEMENT_COLORS = {"screen": "#d98a00", "box": "#1f9e1f", "cart": "#0a7fd0"}
ELEMENT_NAMES = {"screen": "Screenshot frame", "box": "Box", "cart": "Cartridge"}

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
    return box_key if element == "box" else cart_key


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
    for element in reversed(layout["order"]):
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


# ------------------------------------------------------------
# The window
# ------------------------------------------------------------

class EditorApp:

    def __init__(self, root: tk.Tk, base_folder: Path, system: str, folders: dict):
        self.root = root
        self.system = system
        self.store = mx.LayoutStore()
        self.folders = folders
        self.media = mx.MediaSet(base_folder, folders, self.store.output_folder())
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
        self.image_cache = {}      # game key -> (snap, box, cart, frame colour)
        self.spine_cache = {}
        self.game_keys = []
        self.current_key = None
        self.worker = None
        self.stop_flag = threading.Event()
        self.messages = queue.Queue()

        self.vars = {}             # layout key (or (key, index)) -> tk variable
        self.rect_vars = []

        self.build_ui()
        self.fill_game_list()
        self.load_widgets()
        self.update_status()
        self.fit_window()
        self.root.protocol("WM_DELETE_WINDOW", self.on_close)
        for warning in self.store.warnings:
            self.set_info(f"miximages.ini: {warning}")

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
        ttk.Checkbutton(game, text="Only games with box or cartridge",
                        variable=self.only_with_var, command=self.fill_game_list).grid(
            row=1, column=0, columnspan=3, sticky="w", pady=(4, 0))
        self.used_label = ttk.Label(game, text="Uses: -", foreground="#555555")
        self.used_label.grid(row=2, column=0, columnspan=3, sticky="w")

        notebook = ttk.Notebook(side)
        notebook.grid(row=1, column=0, sticky="nsew", pady=8)
        notebook.add(self.build_layout_tab(notebook), text="Layout")
        notebook.add(self.build_options_tab(notebook), text="Options")
        notebook.add(self.build_cd_shadow_tab(notebook), text="Covers & shadow")
        notebook.add(self.build_advanced_tab(notebook), text="Advanced")

        # saving
        save = ttk.LabelFrame(side, text="Save layout", padding=6)
        save.grid(row=2, column=0, sticky="ew")
        save.columnconfigure(0, weight=1)
        save.columnconfigure(1, weight=1)
        self.layout_label = ttk.Label(save, text="", wraplength=230)
        self.layout_label.grid(row=0, column=0, sticky="w")
        ttk.Button(save, text="Change system...", command=self.change_system).grid(
            row=0, column=1, sticky="e")
        ttk.Button(save, text="Save for this system", command=self.save_system).grid(
            row=1, column=0, sticky="ew", padx=(0, 2), pady=2)
        ttk.Button(save, text="Save as default", command=self.save_default).grid(
            row=1, column=1, sticky="ew", padx=(2, 0), pady=2)
        ttk.Button(save, text="Undo changes", command=self.undo_changes).grid(
            row=2, column=0, sticky="ew", padx=(0, 2), pady=2)
        self.use_default_button = ttk.Button(save, text="Use default",
                                             command=self.use_default)
        self.use_default_button.grid(row=2, column=1, sticky="ew", padx=(2, 0), pady=2)
        presets = ttk.Frame(save)
        presets.grid(row=3, column=0, columnspan=2, sticky="ew", pady=(6, 0))
        presets.columnconfigure(1, weight=1)
        ttk.Label(presets, text="Preset").grid(row=0, column=0, sticky="w")
        self.preset_var = tk.StringVar()
        self.preset_combo = ttk.Combobox(presets, textvariable=self.preset_var,
                                         state="readonly", width=16)
        self.preset_combo.grid(row=0, column=1, columnspan=3, sticky="ew", padx=(4, 0))
        ttk.Button(presets, text="Load", command=self.load_preset).grid(
            row=1, column=1, sticky="ew", padx=(4, 2), pady=(2, 0))
        ttk.Button(presets, text="Save as...", command=self.save_preset).grid(
            row=1, column=2, sticky="ew", padx=2, pady=(2, 0))
        ttk.Button(presets, text="Delete", command=self.delete_preset).grid(
            row=1, column=3, sticky="ew", padx=(2, 0), pady=(2, 0))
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
        output = ttk.Frame(gen)
        output.grid(row=3, column=0, columnspan=2, sticky="ew", pady=(4, 0))
        output.columnconfigure(0, weight=1)
        self.output_label = ttk.Label(output, text=f"Output folder: {self.media.output.name}")
        self.output_label.grid(row=0, column=0, sticky="w")
        ttk.Button(output, text="Change...", command=self.change_output).grid(
            row=0, column=1, sticky="e")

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
        ttk.Checkbutton(parent, text=label, variable=var).grid(
            row=row, column=0, columnspan=columnspan, sticky="w", pady=1)
        self.vars[key] = var
        var.trace_add("write", lambda *a, k=key: self.on_var_changed(k))

    def build_layout_tab(self, parent) -> ttk.Frame:
        tab = ttk.Frame(parent, padding=8)
        self.sel_var = tk.StringVar(value=self.selected)
        for row, element in enumerate(mx.ELEMENTS):
            ttk.Radiobutton(tab, text=ELEMENT_NAMES[element], value=element,
                            variable=self.sel_var,
                            command=lambda: self.select(self.sel_var.get())).grid(
                row=row, column=0, columnspan=4, sticky="w")

        self.area_label = ttk.Label(tab, text="", foreground="#555555", wraplength=300)
        self.area_label.grid(row=3, column=0, columnspan=4, sticky="w", pady=(4, 4))

        for index, name in enumerate(("X1", "Y1", "X2", "Y2")):
            row, column = 4 + index // 2, (index % 2) * 2
            ttk.Label(tab, text=name).grid(row=row, column=column, sticky="w")
            var = tk.StringVar()
            ttk.Spinbox(tab, from_=-2000, to=4000, increment=1, textvariable=var,
                        width=7).grid(row=row, column=column + 1, sticky="w", padx=4, pady=1)
            var.trace_add("write", lambda *a: self.on_rect_changed())
            self.rect_vars.append(var)
        self.size_label = ttk.Label(tab, text="")
        self.size_label.grid(row=6, column=0, columnspan=4, sticky="w")

        order = ttk.LabelFrame(tab, text="Drawing order", padding=4)
        order.grid(row=7, column=0, columnspan=4, sticky="ew", pady=(8, 0))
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
            "(Shift: 10 px), Ctrl+arrow keys: size. Images sit centred at the "
            "bottom of their area.")).grid(row=8, column=0, columnspan=4, sticky="w",
                                           pady=(8, 0))
        return tab

    def build_options_tab(self, parent) -> ttk.Frame:
        tab = ttk.Frame(parent, padding=8)
        self.add_check(tab, 0, "Rotate landscape boxes", "box_rotate")
        ttk.Label(tab, text="Not rotated, they are landscape covers (see 'Covers & shadow').",
                  foreground="#555555", wraplength=300).grid(
            row=1, column=0, columnspan=2, sticky="w", padx=(20, 0))
        self.add_check(tab, 2, "Rotate landscape cartridges", "cart_rotate")
        ttk.Frame(tab).grid(row=3, column=0)

        ttk.Separator(tab).grid(row=4, column=0, columnspan=2, sticky="ew", pady=6)
        row = 5
        for element, name in (("box", "Box"), ("cart", "Cartridge")):
            ttk.Label(tab, text=f"{name}: keep aspect ratio").grid(
                row=row, column=0, columnspan=2, sticky="w")
            line = ttk.Frame(tab)
            line.grid(row=row + 1, column=0, columnspan=2, sticky="w", padx=(12, 0))
            for column, (text, suffix) in enumerate((("horizontally", "h"),
                                                     ("vertically", "v"))):
                key = f"{element}_keep_aspect_{suffix}"
                var = tk.BooleanVar()
                ttk.Checkbutton(line, text=text, variable=var).grid(
                    row=0, column=column, sticky="w", padx=(0, 12))
                self.vars[key] = var
                var.trace_add("write", lambda *a, k=key: self.on_var_changed(k))
            row += 2
        ttk.Label(tab, wraplength=300, foreground="#555555", justify="left", text=(
            "Both: fit into the area. Only horizontally: fill the width. "
            "Only vertically: fill the height. None: stretch to the area. "
            "The image never reaches out of its area. Landscape covers always "
            "keep their format.")).grid(
            row=row, column=0, columnspan=2, sticky="w")

        ttk.Separator(tab).grid(row=row + 1, column=0, columnspan=2, sticky="ew", pady=6)
        self.add_check(tab, row + 2, "Keep aspect ratio of the screenshot", "keep_aspect_ratio")
        self.add_number(tab, row + 3, "Frame border", "frame_border", 0, 200)
        self.add_number(tab, row + 4, "Frame corner radius", "frame_radius", 0, 200)
        return tab

    def build_cd_shadow_tab(self, parent) -> ttk.Frame:
        tab = ttk.Frame(parent, padding=8)
        ttk.Label(tab, text="Landscape covers (landscape boxes, not rotated)").grid(
            row=0, column=0, columnspan=2, sticky="w")
        self.add_check(tab, 1, "Remove scanned spines", "remove_spines")
        self.add_check(tab, 2, "Keep aspect ratio of the cover", "cd_keep_aspect_ratio")
        self.add_number(tab, 3, "Otherwise width/height", "cd_display_ratio",
                        0.2, 4.0, 0.01, True)
        ttk.Label(tab, wraplength=300, foreground="#555555", justify="left", text=(
            "Overrides 'Box: keep aspect ratio' on the Options tab: a landscape "
            "cover always fits into the box area in this format "
            "(e.g. 1.00 = square).")).grid(row=4, column=0, columnspan=2, sticky="w")

        ttk.Separator(tab).grid(row=5, column=0, columnspan=2, sticky="ew", pady=6)
        ttk.Label(tab, text="Shadow of box and cartridge").grid(
            row=6, column=0, columnspan=2, sticky="w")
        self.add_number(tab, 7, "Offset right", ("shadow_offset", 0), -100, 100)
        self.add_number(tab, 8, "Offset down", ("shadow_offset", 1), -100, 100)
        self.add_number(tab, 9, "Blur", "shadow_blur", 0, 100)
        self.add_number(tab, 10, "Opacity (0-255)", "shadow_opacity", 0, 255)
        return tab

    def build_advanced_tab(self, parent) -> ttk.Frame:
        tab = ttk.Frame(parent, padding=8)
        ttk.Label(tab, text="Spine detection (landscape covers)").grid(
            row=0, column=0, columnspan=2, sticky="w")
        self.add_number(tab, 1, "Cover ratio without spines", "cd_cover_ratio",
                        0.5, 3.0, 0.01, True)
        self.add_number(tab, 2, "Ratio tolerance", "spine_ratio_tolerance",
                        0.0, 0.5, 0.01, True)
        self.add_number(tab, 3, "Search width (share)", "spine_search_width",
                        0.01, 0.4, 0.01, True)
        self.add_number(tab, 4, "Edge strength (0-255)", "spine_edge_min", 1, 255)
        self.add_number(tab, 5, "Line length (share)", "spine_line_min",
                        0.1, 1.0, 0.05, True)
        ttk.Label(tab, wraplength=300, foreground="#555555", justify="left", text=(
            "The cover ratio is the real format of a scan without spines "
            "(Mega-CD: 1.18). It is only used to find the spines - to make the "
            "covers narrower, use 'Squeeze to width/height' on the Options tab.")
                  ).grid(row=6, column=0, columnspan=2, sticky="w", pady=(10, 0))
        return tab

    # --- games ---

    def fill_game_list(self) -> None:
        keys = self.media.keys()
        if self.only_with_var.get():
            with_media = [k for k in keys if k in self.media.boxes or k in self.media.carts]
            if with_media:
                keys = with_media
        self.game_keys = keys
        self.game_combo["values"] = [self.media.snaps[k].stem for k in keys]
        if not keys:
            self.current_key = None
            self.game_var.set(f"(no screenshots in {self.media.folders['screen']})")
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
        snap_path, box_path, cart_path = self.media.paths(key)
        snap = mx.load_image(snap_path)
        box = reduce_for_preview(mx.load_image(box_path))
        cart = reduce_for_preview(mx.load_image(cart_path))
        images = (snap, box, cart, mx.derive_frame_color(snap))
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
                snap, box, cart, frame_color = self.game_images(self.current_key)
                result = mx.render(snap, box, cart, self.layout, self.scale,
                                   self.spine_cache, self.current_key, frame_color)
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
        for element in self.layout["order"]:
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
        self.update_status()
        self.schedule_render()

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
            text="Back to front: " + ", ".join(ELEMENT_NAMES[e] for e in self.layout["order"]))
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

    def change_system(self) -> None:
        name = simpledialog.askstring(
            TITLE, "QuickPlay system name for this media folder\n"
                   "(chooses which layout is loaded and saved):",
            initialvalue=self.system, parent=self.root)
        if not name or name.strip() == self.system:
            return
        if not self.ask_save_changes():
            return
        self.system = name.strip()
        self.layout, self.source = self.store.layout_for_system(self.system)
        self.saved_layout = dict(self.layout)
        self.load_widgets()
        self.update_status()

    # --- presets ---

    def fill_presets(self) -> None:
        names = self.store.preset_names()
        self.preset_combo["values"] = names
        if self.preset_var.get() not in names:
            self.preset_var.set(names[0] if names else "")

    def load_preset(self) -> None:
        name = self.preset_var.get()
        if not name:
            return
        self.set_layout(self.store.preset_layout(name))
        self.set_info(f"Preset '{name}' loaded - save it for the system to keep it.")

    def save_preset(self) -> None:
        name = simpledialog.askstring(TITLE, "Name of the preset:",
                                      initialvalue=self.preset_var.get(), parent=self.root)
        if not name or not name.strip():
            return
        name = name.strip().replace("[", "(").replace("]", ")")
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

    def change_output(self) -> None:
        """Name of the output folder, for all systems (saved in miximages.ini)."""
        if self.worker is not None and self.worker.is_alive():
            messagebox.showinfo(TITLE, "Mix images are being created. Please wait or stop first.")
            return
        name = simpledialog.askstring(
            TITLE, "Name of the folder for the mix images (for all systems),\n"
            f"next to the folder {self.folders['screen']}.  Default: {mx.DEFAULT_OUTPUT}",
            initialvalue=self.media.output.name, parent=self.root)
        if name is None:
            return
        name = name.strip() or mx.DEFAULT_OUTPUT
        problem = mx.check_output_name(name, self.folders)
        if problem:
            messagebox.showerror(TITLE, problem)
            return
        try:
            self.store.save_output_folder(name)
        except OSError as error:
            messagebox.showerror(TITLE, f"Could not save miximages.ini:\n{error}")
            return
        self.media.output = self.media.base / name
        self.output_label.config(text=f"Output folder: {name}")
        self.set_info(f"Folder: {self.media.output}")
        note = mx.output_note(name, self.folders)
        if note:
            messagebox.showwarning(TITLE, note)

    def generate(self) -> None:
        keys = self.media.keys()
        if not keys:
            messagebox.showinfo(TITLE, "There are no screenshots in the folder "
                                f"{self.media.folders['screen']}.")
            return
        problem = mx.check_output_name(self.media.output.name, self.folders)
        if problem:
            messagebox.showerror(TITLE, f"Output folder: {problem}")
            return
        if not self.ask_save_changes():
            return
        text = (f"Create the mix images of {len(keys)} games in\n{self.media.output}?")
        if self.media.output.is_dir():
            text += "\n\nExisting images with the same name are overwritten."
        note = mx.output_note(self.media.output.name, self.folders)
        if note:
            text += f"\n\nWarning: {note}"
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
    base = Path(args[0].strip().strip('"')).expanduser().resolve()
    try:
        folders = mx.read_media_folders()
    except mx.MediaFoldersError as error:
        root.withdraw()
        messagebox.showerror(TITLE, str(error))
        return 1
    if not (base / folders["screen"]).is_dir():
        root.withdraw()
        messagebox.showerror(TITLE, f"Folder not found:\n{base / folders['screen']}")
        return 1
    notes = mx.folder_notes(folders)
    if notes:
        messagebox.showwarning(TITLE, "\n\n".join(notes))
    system = mx.guess_system(base, args[1] if len(args) > 1 else "")

    def report_error(exc_type, exc_value, exc_tb):
        text = "".join(traceback.format_exception(exc_type, exc_value, exc_tb))
        messagebox.showerror(TITLE, f"Unexpected error:\n\n{text[-1500:]}")

    root.report_callback_exception = report_error
    EditorApp(root, base, system, folders)
    root.mainloop()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
