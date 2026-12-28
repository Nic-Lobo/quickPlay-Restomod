#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
system_tab_icons.py - window for the images, icons and information of the systems in QuickPlay

    System Images   Get: pictures of an ES-DE theme -> images\\SysImages\\<QP system>.png
                    Set: enters them as system image in dats\\MediaPanelCfg.ini
    System Icons    Get: icons of a RetroArch icon set -> icons\\<QP system>.ico
                    Set: gives the folders of the list tree the icon of their system
                    (icons\\assign_icons.py)
    System Info     Get: articles of Wikipedia -> texts\\<language>\\<QP system>.txt
                    Set: enters them as Additional Information in dats\\MediaPanelCfg.ini

Get only makes the files, Set only enters what is in the folder. Both ask before existing files
or entries are replaced. MediaPanelCfg.ini is backed up first (MediaPanelCfg.ini.bak_<time>).

The folders for Get are saved in tools\\paths.ini (SystemImagesDir, SystemIconsDir) if they are
not the default ones.

The work is done in get_system_images.py, get_system_icons.py and get_system_info.py.
"""
import contextlib
import datetime
import importlib.util
import io
import os
import queue
import re
import shutil
import sys
import threading

sys.dont_write_bytecode = True     # keep the tool folder clean

import tkinter as tk                                                     # noqa: E402
from tkinter import filedialog, messagebox, ttk                          # noqa: E402

import get_system_info as gt                                             # noqa: E402
import infoscraper_qp as sq                                              # noqa: E402
try:
    import get_system_icons as gc
    import get_system_images as gi
except SystemExit:                                 # they end themselves if Pillow is missing
    gc = gi = None

TITLE = "System Tab and Icons"
LANGUAGES = ("en", "de", "es", "fr", "it", "nl", "pl", "pt")
ICON_SET = os.path.join("assets", "xmb", "systematic", "png")            # below the RetroArch folder
PATHS_INI = os.path.join(os.path.dirname(gt.SCRIPTDIR), "paths.ini")
PICTURES = (".png", ".jpg", ".jpeg", ".gif", ".bmp")
ENC = gt.ENC


# ------------------------------------------------------------------ paths.ini
def read_paths():
    """{key in lower case: value} of tools\\paths.ini"""
    values = {}
    if os.path.isfile(PATHS_INI):
        with open(PATHS_INI, "r", encoding="utf-8-sig", errors="replace") as f:
            for z in f:
                if "=" in z and not z.lstrip().startswith((";", "#")):
                    k, v = z.split("=", 1)
                    values[k.strip().lower()] = v.strip().rstrip("\\/")
    return values


def save_path(key, value):
    """Sets one line of tools\\paths.ini, everything else stays."""
    if read_paths().get(key.lower(), "") == value:
        return
    text = ""
    if os.path.isfile(PATHS_INI):
        with open(PATHS_INI, "r", encoding="utf-8-sig", errors="surrogateescape", newline="") as f:
            text = f.read()
    lines = text.splitlines() or ["[Paths]"]
    for i, z in enumerate(lines):
        if re.match(r"\s*%s\s*=" % key, z, re.I):
            lines[i] = "%s=%s" % (key, value)
            break
    else:
        while lines and not lines[-1].strip():
            lines.pop()
        lines.append("%s=%s" % (key, value))
    with open(PATHS_INI, "w", encoding="utf-8", errors="surrogateescape", newline="") as f:
        f.write("\r\n".join(lines) + "\r\n")


def default_images(paths):
    """The pictures of the theme linear-es-de in the ES-DE folder (ESDir in paths.ini)"""
    es = paths.get("esdir", "")
    return (gi and es and gi.find_systemart(es, gi.THEME)) or ""


def default_icons(paths, qp):
    """The icon set systematic of the RetroArch in dats\\emulators.ini, else of the one of ES-DE"""
    folders = []
    ini = gt.ci_child(os.path.join(qp, "dats"), "emulators.ini")
    if ini:
        with open(ini, "r", encoding="cp1252", errors="replace") as f:
            folders = [os.path.dirname(x) for x in re.findall(
                r"^path=(.+[\\/]retroarch\.exe)", f.read(), re.I | re.M)]
    if paths.get("esdir"):
        folders += [os.path.join(paths["esdir"], "Emulators", n) for n in ("RetroArch-Win64", "RetroArch")]
    for folder in folders:
        if os.path.isdir(os.path.join(folder, ICON_SET)):
            return os.path.normpath(os.path.join(folder, ICON_SET))
    return ""


# ------------------------------------------------------------------ files of QuickPlay
def read_systems(qp):
    with open(gt.ci_child(os.path.join(qp, "dats"), "systems.dat"), "r", encoding=ENC) as f:
        return [z.strip() for z in f if z.strip()]


def cfg_file(qp):
    dats = os.path.join(qp, "dats")
    return gt.ci_child(dats, "MediaPanelCfg.ini") or os.path.join(dats, "MediaPanelCfg.ini")


def read_cfg(qp):
    if not os.path.isfile(cfg_file(qp)):
        return []
    with open(cfg_file(qp), "rb") as f:
        lines = [z.rstrip("\r") for z in f.read().decode(ENC).split("\n")]
    while lines and not lines[-1]:
        lines.pop()
    return lines


def write_cfg(qp, lines):
    """Writes MediaPanelCfg.ini, returns the name of the backup."""
    cfg, backup = cfg_file(qp), ""
    if os.path.isfile(cfg):
        backup = cfg + ".bak_" + datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
        shutil.copy2(cfg, backup)
    with open(cfg, "wb") as f:
        f.write(("\r\n".join(lines) + "\r\n").encode(ENC))
    return backup


def system_pictures(folder, systems):
    """{system: picture} of the files in this folder that are named like a system"""
    files = {}
    if os.path.isdir(folder):
        for name in sorted(os.listdir(folder)):
            base, ext = os.path.splitext(name)
            if ext.lower() in PICTURES:
                files.setdefault((base.lower(), ext.lower()), os.path.join(folder, name))
    result = {}
    for s in systems:
        for ext in PICTURES:
            path = files.get((gt.safe_name(s).lower(), ext))
            if path:
                result[s] = path.encode("cp1252", "replace").decode(ENC)     # the QuickPlay files are ANSI
                break
    return result


# ------------------------------------------------------------------ window
class Window:

    def __init__(self, root, qp):
        self.root, self.qp = root, qp
        self.messages = queue.Queue()
        self.busy = False
        self.buttons = []
        paths = read_paths()
        self.images_default = default_images(paths)
        self.icons_default = default_icons(paths, qp)
        self.images_source = tk.StringVar(value=paths.get("systemimagesdir") or self.images_default)
        self.icons_source = tk.StringVar(value=paths.get("systemiconsdir") or self.icons_default)
        self.lang = tk.StringVar(value=LANGUAGES[0])
        self.all = tk.BooleanVar(value=False)

        root.title(TITLE)
        root.geometry("780x620")
        root.minsize(620, 480)
        frame = ttk.Frame(root, padding=10)
        frame.pack(fill="both", expand=True)
        frame.columnconfigure(0, weight=1)
        frame.rowconfigure(3, weight=1)

        images = self.section(frame, 0, "System Images", self.get_images, self.images_folder, self.set_images)
        self.path_field(images, self.images_source, "Folder with the system pictures of an ES-DE theme")
        icons = self.section(frame, 1, "System Icons", self.get_icons, self.icons_folder, self.set_icons)
        self.path_field(icons, self.icons_source, "Folder with the system icons of RetroArch")
        info = self.section(frame, 2, "System Info (Wikipedia)", self.get_info, self.info_folder, self.set_info)
        ttk.Label(info, text="Language").pack(side="left")
        ttk.Combobox(info, textvariable=self.lang, values=LANGUAGES, width=5).pack(side="left", padx=(6, 18))
        ttk.Radiobutton(info, text="Systems of your lists", variable=self.all, value=False).pack(side="left")
        ttk.Radiobutton(info, text="All systems", variable=self.all, value=True).pack(side="left", padx=12)

        box = ttk.Frame(frame)
        box.grid(row=3, column=0, sticky="nsew", pady=(4, 0))
        box.columnconfigure(0, weight=1)
        box.rowconfigure(0, weight=1)
        self.text = tk.Text(box, height=10, wrap="word", state="disabled")
        self.text.grid(row=0, column=0, sticky="nsew")
        bar = ttk.Scrollbar(box, command=self.text.yview)
        bar.grid(row=0, column=1, sticky="ns")
        self.text.configure(yscrollcommand=bar.set)

        gt.log = self.later
        self.log("QuickPlay: " + qp)
        if gi is None:
            self.log("System Images and the Get of System Icons need Pillow:  pip install Pillow")
        self.poll()

    def section(self, parent, row, title, get, folder, enter):
        """Frame with the row for Get (left part returned) and the row Open folder / Set"""
        box = ttk.LabelFrame(parent, text=title, padding=8)
        box.grid(row=row, column=0, sticky="ew", pady=(0, 8))
        box.columnconfigure(0, weight=1)
        left = ttk.Frame(box)
        left.grid(row=0, column=0, sticky="ew")
        self.button(box, "Get", get).grid(row=0, column=1, padx=(8, 0))
        ttk.Button(box, text="Open folder", command=lambda: self.start(lambda: self.open_folder(folder()))).grid(
            row=1, column=0, sticky="w", pady=(6, 0))
        self.button(box, "Set", enter).grid(row=1, column=1, padx=(8, 0), pady=(6, 0))
        return left

    def button(self, parent, text, command):
        b = ttk.Button(parent, text=text, command=lambda: self.start(command))
        self.buttons.append(b)
        return b

    def path_field(self, parent, variable, title):
        ttk.Entry(parent, textvariable=variable).pack(side="left", fill="x", expand=True)
        ttk.Button(parent, text="...", width=3, command=lambda: self.browse(variable, title)).pack(
            side="left", padx=(4, 0))

    def browse(self, variable, title):
        folder = filedialog.askdirectory(parent=self.root, title=title, initialdir=variable.get() or None)
        if folder:
            variable.set(os.path.normpath(folder))

    # ---- output
    def log(self, text):
        self.text.configure(state="normal")
        self.text.insert("end", text + "\n")
        self.text.see("end")
        self.text.configure(state="disabled")

    def later(self, text):
        """Output of the working thread"""
        self.messages.put(text)

    def poll(self):
        while not self.messages.empty():
            message = self.messages.get()
            if message is None:
                self.busy = False
                for b in self.buttons:
                    b.configure(state="normal")
            else:
                self.log(message)
        self.root.after(100, self.poll)

    # ---- running
    def start(self, command):
        """Runs a button; an error is shown and does not end the window."""
        try:
            command()
        except (OSError, ValueError) as e:
            self.error(str(e))

    def error(self, text):
        self.log("ERROR: " + text)
        messagebox.showerror(TITLE, text, parent=self.root)

    def background(self, work):
        """Runs work in a thread, so that the window stays usable."""
        self.busy = True
        for b in self.buttons:
            b.configure(state="disabled")

        def run():
            try:
                work()
            except Exception as e:                           # shown in the window
                self.later("ERROR: " + (str(e) or repr(e)))
            self.messages.put(None)
        threading.Thread(target=run, daemon=True).start()

    def open_folder(self, folder):
        os.makedirs(folder, exist_ok=True)
        os.startfile(folder)

    def wanted(self, items, existing, what):
        """The items to get: asks if some of the files are already there. None: cancelled."""
        if not existing:
            return items
        answer = messagebox.askyesnocancel(
            TITLE, "%d of %d %s are already in the folder.\n\nReplace them?\n\n"
            "Yes: replace all\nNo: only add the missing ones" % (len(existing), len(items), what),
            default="no", parent=self.root)
        if answer is None:
            self.log("Cancelled.")
            return None
        return items if answer else [x for x in items if x not in existing]

    def replace_entries(self, entries, other, what):
        """entries without those in other, if they are to stay. None: cancelled."""
        if not other:
            return entries
        answer = messagebox.askyesnocancel(
            TITLE, "%d systems already have another %s, e.g. %s.\n\nReplace it?\n\n"
            "Yes: replace\nNo: only systems without one" % (len(other), what, ", ".join(other[:3])),
            default="no", parent=self.root)
        if answer is None:
            self.log("Cancelled.")
            return None
        return entries if answer else {s: x for s, x in entries.items() if s not in other}

    def finish_set(self, title, lines, count):
        if not count:
            self.log(title + ": nothing to enter.")
            return
        backup = write_cfg(self.qp, lines)
        self.log("%s: %d systems entered.%s" % (title, count, "  Backup: " + backup if backup else ""))
        self.log("Restart QuickPlay to see it. Do not press OK in the Media Panel Options before.")

    # ---- images and icons
    def images_folder(self):
        return os.path.join(self.qp, "images", "SysImages")

    def icons_folder(self):
        return os.path.join(self.qp, "icons")

    def get_files(self, title, tool, make, variable, default, key):
        """Get of images and icons: tool.plan says which files, make writes one of them."""
        if tool is None:
            raise ValueError("Python needs Pillow:  pip install Pillow")
        source = variable.get().strip().strip('"').rstrip("\\/")
        if not os.path.isdir(source):
            raise ValueError("Folder not found: " + (source or "(empty)"))
        plan, missing = tool.plan(source, self.qp, read_systems(self.qp))
        self.log("\n%s: %d files, no picture for %d systems." % (title, len(plan), len(missing)))
        if not plan:
            raise ValueError("No system pictures in this folder: " + source)
        save_path(key, "" if source == default else source)
        plan = self.wanted(plan, [x for x in plan if os.path.isfile(x[2])], "files")
        if plan is None:
            return

        def work():
            errors = 0
            for system, src, dest in plan:
                os.makedirs(os.path.dirname(dest), exist_ok=True)
                try:
                    make(src, dest)
                except Exception as e:                       # one bad picture does not stop the rest
                    errors += 1
                    self.later("   ERROR %s: %s" % (system, e))
            self.later("%s: %d files made, %d errors." % (title, len(plan) - errors, errors))
        self.background(work)

    def get_images(self):
        self.get_files("System Images", gi, gi and gi.convert, self.images_source, self.images_default,
                       "SystemImagesDir")

    def get_icons(self):
        self.get_files("System Icons", gc, gc and gc.make_icon, self.icons_source, self.icons_default,
                       "SystemIconsDir")

    def set_images(self):
        if gi is None:
            raise ValueError("Python needs Pillow:  pip install Pillow")
        pictures = system_pictures(self.images_folder(), read_systems(self.qp))
        self.log("\nSystem Images: %d pictures with a system in the folder." % len(pictures))
        if not pictures:
            return
        lines = read_cfg(self.qp)
        old = gi.read_sysimages(lines)
        entries = {s: p for s, p in pictures.items() if old.get(s.lower(), "").lower() != p.lower()}
        other = [s for s in entries if old.get(s.lower()) and os.path.isfile(old[s.lower()])]
        entries = self.replace_entries(entries, other, "system image")
        if entries is not None:
            self.finish_set("System Images", gi.set_sysimages(lines, list(entries.items())), len(entries))

    def set_icons(self):
        script = os.path.join(self.icons_folder(), "assign_icons.py")
        if not os.path.isfile(script):
            raise ValueError("Not found: " + script)
        if sq.qp_running() and not messagebox.askokcancel(
                TITLE, "QuickPlay is running and could save the old icons of the folders again.\n"
                "It is better to close it first.\n\nGo on anyway?", icon="warning", default="cancel",
                parent=self.root):
            return
        spec = importlib.util.spec_from_file_location("assign_icons", script)
        tool = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(tool)
        # a list without games: the system in the folder name with the common rules of the system detection
        systems, names = read_systems(self.qp), gt.Names(self.qp)

        def name_system(folder, icons):
            system = sq.detect_system(folder, systems, names.es, names.aliases)
            return system if system in icons else ""
        tool.name_system = name_system
        output = io.StringIO()

        def ask(_text):
            """The question of the script: folders that already have another icon"""
            found = re.search(r"Folders with another icon: (\d+)", output.getvalue())
            return messagebox.askyesno(TITLE, "%s folders already have another icon.\n\nReplace it?" % (
                found.group(1) if found else "Some"), default="no", parent=self.root)
        tool.ask = ask
        try:
            with contextlib.redirect_stdout(output):
                tool.main()
        except SystemExit as e:
            raise ValueError(str(e))
        finally:
            self.log("\nSystem Icons:\n" + output.getvalue().rstrip())

    # ---- info
    def language(self):
        lang = self.lang.get().strip().lower()
        if not re.match(r"^[a-z][a-z-]{1,11}$", lang):
            raise ValueError("Not a language: " + lang)
        return lang

    def info_folder(self):
        return os.path.join(gt.SCRIPTDIR, "texts", self.language())

    def info_systems(self):
        systems = read_systems(self.qp)
        if not self.all.get():
            used = gt.used_systems(self.qp, systems)
            systems = [s for s in systems if s.lower() in used]
            if not systems:
                raise ValueError("QuickPlay has no lists yet. Choose All systems.")
        return systems

    def get_info(self):
        lang, systems = self.language(), self.info_systems()
        self.log("\nSystem Info: %d systems, language %s" % (len(systems), lang))
        systems = self.wanted(systems, [s for s in systems if os.path.isfile(gt.text_file(s, lang))], "texts")
        if not systems:
            if systems is not None:
                self.log("Nothing to get.")
            return

        def work():
            count, errors = gt.get_texts(self.qp, systems, lang)
            self.later("System Info: %d texts made, %d errors." % (count, errors))
        self.background(work)

    def set_info(self):
        lang, texts = self.language(), {}
        for s in self.info_systems():
            path = gt.text_file(s, lang)
            text = gt.read_text(path) if os.path.isfile(path) else ""
            if text.strip():
                texts[s] = text
        self.log("\nSystem Info: %d texts in the folder %s." % (len(texts), lang))
        if not texts:
            return
        lines = read_cfg(self.qp)
        old = gt.read_info(lines)
        entries = {s: t for s, t in texts.items() if old.get(s.lower()) != gt.ansi(t)}
        entries = self.replace_entries(entries, [s for s in entries if s.lower() in old], "text")
        if entries is not None:
            self.finish_set("System Info", gt.set_info(lines, entries), len(entries))


def main():
    root = tk.Tk()
    qp = gt.find_qp()
    if not qp:
        root.withdraw()
        messagebox.showerror(TITLE, "QuickPlay folder not found - set QPDir= in tools\\paths.ini")
        return
    Window(root, qp)
    root.mainloop()


if __name__ == "__main__":
    main()
