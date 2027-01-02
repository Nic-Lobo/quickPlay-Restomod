#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
infoscraper_gui.py - window for the Infoscraper QP tool of QuickPlay

Does the steps of infoscraper_qp.py and fill_quickplay.py for one list:

    1. Scrape                prepares the work folder when needed (ROMData.dat, History.dat,
                             gamelist.xml / LaunchBox data and the adjusted fill_quickplay.py
                             next to this script, as infoscraper_qp.py) and runs
                             fill_quickplay.py there, output below
    2. Copy back             copies ROMData.dat and History.dat to QuickPlay (QuickPlay must
                             be closed; files that differ are backed up first)

Before copying back the window shows how many lines of the ROMData.dat and how many
entries of the History.dat change.

Other tabs:
    Multi scan          the same for several lists at once (infoscraper_multi.py)
    Systems             edit the central table dats\\system_mapping.csv (QP system -> ES short
                        name, ScreenScraper system ID, LaunchBox platform; used by all tools)
    Login               your ScreenScraper login data, saved in infoscraper.ini

The source (local files / ScreenScraper), the local files to use and "Only games without an entry in the
History.dat" are saved in infoscraper.ini when the window closes.

Usage:
    python infoscraper_gui.py ["<list relative to QP\\data>" ["<system>"]]
    As QuickPlay tool: infoscraper_tool.bat with the parameter "%ROMDATA%" (the selected list).
    Without a system it comes from the emulators of the list. Without a list (or with a folder
    that has no games) the window starts with the tab "Multi scan".
"""

import os
import queue
import re
import subprocess
import sys
import threading
import time
import traceback

sys.dont_write_bytecode = True     # keep the tool folder clean

try:
    import tkinter as tk
    from tkinter import filedialog, messagebox, simpledialog, ttk
except ImportError:
    print("tkinter is missing. Install Python from python.org (tcl/tk is included).")
    sys.exit(1)

import infoscraper_multi
import infoscraper_qp as sq


TITLE = "Infoscraper QP"

SOURCES = (("xml", "Local files only (see below)"),
           ("xml_then_screenscraper", "Local files, missing games from ScreenScraper"),
           ("screenscraper", "ScreenScraper only"))
SOURCE_NAMES = dict(SOURCES)
DEFAULT_SOURCE = "xml"
NEW_HISTORY = "New folder: "
SS_SYSTEMS_CACHE = "ss_systems.json"     # list of ScreenScraper systems (fetched once)
GREY = "#555555"
RED = "#b00000"
GREEN = "#1a7f1a"
AMBER = "#b35c00"        # "yellow" hint: dark orange, readable on the grey window


# ------------------------------------------------------------
# Helpers (no tkinter)
# ------------------------------------------------------------

def python_for_console():
    """python.exe instead of pythonw.exe for the scraping run (output is read from it)."""
    exe = sys.executable or "python"
    folder, name = os.path.split(exe)
    if name.lower() == "pythonw.exe":
        other = os.path.join(folder, "python.exe")
        if os.path.isfile(other):
            return other
    return exe


def entry_from_arg(arg, datadir):
    """'%ROMDATA%' of QuickPlay (relative to data) or a full folder / ROMData.dat path."""
    arg = (arg or "").strip().strip('"').strip()
    if not arg:
        return ""
    if os.path.isfile(arg):
        arg = os.path.dirname(arg)
    if os.path.isabs(arg):
        try:
            rel = os.path.relpath(arg, datadir)
            if not rel.startswith(".."):
                arg = rel
        except ValueError:
            pass
    return arg.replace("/", "\\").strip("\\")


def template_value(text, var):
    m = re.search(r'^%s\s*=\s*"((?:[^"\\]|\\.)*)"' % var, text, re.M)
    return m.group(1) if m else ""


def ssid_row_for(rows, qp_system, es=""):
    """Index of the row of the central table that belongs to the system (or -1)."""
    for i, r in enumerate(rows):
        if qp_system and (r.get("QP_name") or "").strip() == qp_system:
            return i
    n = sq.norm(qp_system or "")
    for i, r in enumerate(rows):
        if n and sq.norm(r.get("QP_name") or "") == n:
            return i
    return -1


def fill_module(login):
    """fill_quickplay.py as module with the login data set (for requests of the window)."""
    import importlib
    fq = importlib.import_module(os.path.splitext(sq.TEMPLATE)[0])
    fq.SS_USER, fq.SS_PASSWORD = login.get("user", ""), login.get("password", "")
    fq.SS_DEVID, fq.SS_DEVPASSWORD = login.get("devid", ""), login.get("devpassword", "")
    return fq


def fetch_ss_systems(login):
    """List of ScreenScraper systems [(id, name, other names)] from systemesListe.php."""
    fq = fill_module(login)
    if not (fq.SS_DEVID and fq.SS_DEVPASSWORD):
        raise RuntimeError("Please enter the developer login (DevID / DevPassword) on the Login tab.")
    resp = fq.ss_request("systemesListe.php") or {}
    result = []
    for s in resp.get("systemes") or []:
        noms = s.get("noms") or {}
        name = (noms.get("nom_eu") or noms.get("nom_us") or noms.get("nom_jp")
                or next((v for v in noms.values() if isinstance(v, str) and v), ""))
        others = []
        for v in noms.values():
            for o in (v.split(",") if isinstance(v, str) else []):
                o = o.strip()
                if o and o != name and o not in others:
                    others.append(o)
        try:
            result.append((int(s.get("id")), name, ", ".join(others)))
        except (TypeError, ValueError):
            continue
    result.sort()
    return result


def load_ss_systems():
    import json
    try:
        with open(os.path.join(sq.SCRIPTDIR, SS_SYSTEMS_CACHE), "r", encoding="utf-8") as f:
            return [tuple(x) for x in json.load(f)]
    except (OSError, ValueError):
        return []


def save_ss_systems(systems):
    import json
    with open(os.path.join(sq.SCRIPTDIR, SS_SYSTEMS_CACHE), "w", encoding="utf-8") as f:
        json.dump(systems, f, ensure_ascii=False, indent=0)


def test_login(login):
    """Short text about the account, or raises an exception."""
    fq = fill_module(login)
    if not (fq.SS_DEVID and fq.SS_DEVPASSWORD):
        raise RuntimeError("DevID and DevPassword are needed for every request.")
    if fq.SS_USER:
        resp = fq.ss_request("ssuserInfos.php") or {}
        u = resp.get("ssuser") or {}
        if not u:
            raise RuntimeError("no user data received - check user name and password")
        return ("Login OK: %s (level %s), requests today %s of %s, threads %s"
                % (u.get("id", fq.SS_USER), u.get("niveau", "?"), u.get("requeststoday", "?"),
                   u.get("maxrequestsperday", "?"), u.get("maxthreads", "?")))
    resp = fq.ss_request("systemesListe.php") or {}
    return ("Developer login OK (%d systems). Without your own user the daily limit is low."
            % len(resp.get("systemes") or []))


# ------------------------------------------------------------
# The window
# ------------------------------------------------------------

class ScrapingApp:

    def __init__(self, root, ctx, entry, qp_system):
        self.root = root
        self.ctx = ctx
        self.title, self.sources = TITLE, SOURCES       # for the tab "Multi scan"
        self.settings = sq.read_settings()
        self.info = None           # analysis of the current entry
        self.state = None          # _work.json of its work folder
        self.proc = None
        self.messages = queue.Queue()
        self.rows = sq.read_ssid_rows()
        self.table_dirty = False
        self.login_saved = self.login_values()
        self.sort_col, self.sort_rev = None, False
        self.waiting_qp = False    # copy back: waiting for QuickPlay to close

        self.build_ui()
        self.root.protocol("WM_DELETE_WINDOW", self.on_close)
        self.root.after(100, self.poll_messages)
        self.entry_var.set(entry)
        self.qp_system = qp_system
        self.select_entry()
        self.update_buttons()
        if not self.info or self.info["error"]:         # no list selected in QuickPlay
            self.notebook.select(self.multi.frame)

    def login_values(self):
        return {k: self.settings.get(k, "") for k in ("user", "password", "devid", "devpassword")}

    # --- building the window ---

    def build_ui(self):
        self.root.title(TITLE)
        self.root.columnconfigure(0, weight=1)
        self.root.rowconfigure(0, weight=1)
        self.notebook = ttk.Notebook(self.root)
        self.notebook.grid(row=0, column=0, sticky="nsew", padx=6, pady=6)
        self.notebook.add(self.build_scraping_tab(), text="Scraping")
        self.multi = infoscraper_multi.MultiTab(self)
        self.notebook.add(self.multi.frame, text="Multi scan")
        self.notebook.bind("<<NotebookTabChanged>>", lambda e: self.tab_changed())
        self.ids_tab = self.build_ids_tab()
        self.notebook.add(self.ids_tab, text="Systems")
        self.login_tab = self.build_login_tab()
        self.notebook.add(self.login_tab, text="Login")

    def tab_changed(self):
        if self.notebook.select() == str(self.multi.frame):
            self.root.after(50, self.multi.load)

    def build_scraping_tab(self):
        tab = ttk.Frame(self.notebook, padding=8)
        tab.columnconfigure(0, weight=1)
        tab.rowconfigure(5, weight=1)

        # list
        top = ttk.LabelFrame(tab, text="List (folder below QuickPlay\\data)", padding=6)
        top.grid(row=0, column=0, sticky="ew")
        top.columnconfigure(0, weight=1)
        self.entry_var = tk.StringVar()
        ttk.Label(top, textvariable=self.entry_var).grid(row=0, column=0, sticky="w")
        ttk.Button(top, text="Reload", command=self.select_entry).grid(row=0, column=2, padx=(4, 0))

        # system
        sysf = ttk.LabelFrame(tab, text="System", padding=6)
        sysf.grid(row=1, column=0, sticky="ew", pady=(6, 0))
        sysf.columnconfigure(1, weight=1)
        self.fields = {}
        for row, (key, label) in enumerate((("data", "Data folder"), ("games", "Games"),
                                            ("system", "QP system"), ("es", "ES name"),
                                            ("ssid", "ScreenScraper ID"), ("set", "Set"),
                                            ("gamelist", "gamelist.xml"), ("launchbox", "LaunchBox"))):
            ttk.Label(sysf, text=label).grid(row=row, column=0, sticky="w", padx=(0, 8))
            lab = ttk.Label(sysf, text="-", wraplength=640, justify="left")
            lab.grid(row=row, column=1, sticky="w")
            self.fields[key] = lab
        # the button spans all rows, so it does not make the row of the ID higher
        ttk.Button(sysf, text="Edit ID...", command=self.edit_current_id).grid(
            row=0, column=2, rowspan=8, sticky="ne", padx=(8, 0))

        # settings
        setf = ttk.LabelFrame(tab, text="Settings", padding=6)
        setf.grid(row=2, column=0, sticky="ew", pady=(6, 0))
        setf.columnconfigure(1, weight=1)
        ttk.Label(setf, text="Source").grid(row=0, column=0, sticky="nw", padx=(0, 8))
        src = self.settings.get("source") or DEFAULT_SOURCE
        self.source_var = tk.StringVar(value=src if src in SOURCE_NAMES else DEFAULT_SOURCE)
        line = ttk.Frame(setf)
        line.grid(row=0, column=1, columnspan=2, sticky="w")
        for i, (key, text) in enumerate(SOURCES):
            ttk.Radiobutton(line, text=text, value=key, variable=self.source_var,
                            command=self.update_buttons).grid(row=i, column=0, sticky="w")
        self.local_checks = []
        chosen = self.settings["local"].split(",")
        self.local_vars = {key: tk.BooleanVar(value=key in chosen) for key, *_ in sq.LOCAL_SOURCES}
        self.build_local_checks(line).grid(row=len(SOURCES), column=0, sticky="w", pady=(4, 0))
        self.source_note = ttk.Label(setf, text="", foreground=RED, wraplength=640, justify="left")
        self.source_note.grid(row=1, column=1, columnspan=2, sticky="w")

        # the hint about the history folder stands ABOVE the dropdown
        self.hist_note = ttk.Label(setf, text="", foreground=GREY, wraplength=640, justify="left")
        self.hist_note.grid(row=2, column=1, columnspan=2, sticky="w", pady=(6, 0))
        ttk.Label(setf, text="History folder").grid(row=3, column=0, sticky="w", padx=(0, 8))
        self.hist_var = tk.StringVar()
        self.hist_combo = ttk.Combobox(setf, textvariable=self.hist_var, state="readonly")
        self.hist_combo.grid(row=3, column=1, sticky="ew")
        self.hist_combo.bind("<<ComboboxSelected>>", lambda e: self.history_changed(user=True))
        hbtn = ttk.Frame(setf)
        hbtn.grid(row=3, column=2, sticky="e", padx=(4, 0))
        self.rename_button = ttk.Button(hbtn, text="Rename folder...", command=self.rename_history)
        self.rename_button.grid(row=0, column=0)
        ttk.Button(hbtn, text="Choose folder...", command=self.choose_history).grid(
            row=0, column=1, padx=(4, 0))
        ttk.Label(setf, text="Existing History.dat").grid(row=4, column=0, sticky="w", padx=(0, 8))
        line = ttk.Frame(setf)
        line.grid(row=4, column=1, columnspan=2, sticky="w")
        hm = self.settings.get("history") or "merge"
        self.hmode_var = tk.StringVar(value=hm if hm in ("merge", "new") else "merge")
        self.hmode_buttons = [
            ttk.Radiobutton(line, text="Merge (keep it, add new games and missing info)", value="merge",
                            variable=self.hmode_var),
            ttk.Radiobutton(line, text="New (create it completely new)", value="new",
                            variable=self.hmode_var)]
        for i, b in enumerate(self.hmode_buttons):
            b.grid(row=0, column=i, sticky="w", padx=(0, 12))
        ttk.Label(setf, text="Games").grid(row=5, column=0, sticky="w", padx=(0, 8), pady=(4, 0))
        self.only_new_var = tk.BooleanVar(value=self.settings.get("only_new", "").lower()
                                          in ("1", "true", "yes"))
        line = ttk.Frame(setf)
        line.grid(row=5, column=1, columnspan=2, sticky="w", pady=(4, 0))
        ttk.Checkbutton(line, text="Only games without an entry in the History.dat",
                        variable=self.only_new_var, command=self.update_buttons).grid(
            row=0, column=0, sticky="w")
        self.only_new_note = ttk.Label(line, text="", foreground=RED)
        self.only_new_note.grid(row=0, column=1, sticky="w", padx=(8, 0))

        # steps
        steps = ttk.LabelFrame(tab, text="Steps", padding=6)
        steps.grid(row=3, column=0, sticky="ew", pady=(6, 0))
        # the work folder is prepared by "Scrape" when needed (see ensure_prepared)
        self.scrape_button = ttk.Button(steps, text="1. Scrape", command=self.scrape)
        self.stop_button = ttk.Button(steps, text="Stop", command=self.stop_scrape)
        self.copy_button = ttk.Button(steps, text="2. Copy back to QuickPlay", command=self.copy_back)
        self.open_button = ttk.Button(steps, text="Open work folder", command=self.open_work)
        for i, b in enumerate((self.scrape_button, self.stop_button,
                               self.copy_button, self.open_button)):
            b.grid(row=0, column=i, padx=(0 if i == 0 else 4, 0))
        self.work_label = ttk.Label(steps, text="", foreground=GREY, wraplength=760, justify="left")
        self.work_label.grid(row=1, column=0, columnspan=5, sticky="w", pady=(4, 0))

        # changes
        ch = ttk.LabelFrame(tab, text="Changes (work folder compared with QuickPlay)", padding=6)
        ch.grid(row=4, column=0, sticky="ew", pady=(6, 0))
        ttk.Label(ch, text="ROMData.dat").grid(row=0, column=0, sticky="w", padx=(0, 8))
        ttk.Label(ch, text="History.dat").grid(row=1, column=0, sticky="w", padx=(0, 8))
        self.rom_result = ttk.Label(ch, text="-")
        self.rom_result.grid(row=0, column=1, sticky="w")
        self.hist_result = ttk.Label(ch, text="-")
        self.hist_result.grid(row=1, column=1, sticky="w")

        # log
        logf = ttk.Frame(tab)
        logf.grid(row=5, column=0, sticky="nsew", pady=(6, 0))
        logf.columnconfigure(0, weight=1)
        logf.rowconfigure(0, weight=1)
        self.log_text = tk.Text(logf, height=12, wrap="word", state="disabled",
                                font=("Consolas", 9) if sys.platform == "win32" else ("Courier", 9))
        self.log_text.grid(row=0, column=0, sticky="nsew")
        sb = ttk.Scrollbar(logf, command=self.log_text.yview)
        sb.grid(row=0, column=1, sticky="ns")
        self.log_text["yscrollcommand"] = sb.set
        return tab

    def build_ids_tab(self):
        tab = ttk.Frame(self.notebook, padding=8)
        tab.columnconfigure(0, weight=1)
        tab.rowconfigure(1, weight=1)

        bar = ttk.Frame(tab)
        bar.grid(row=0, column=0, sticky="ew")
        bar.columnconfigure(1, weight=1)
        ttk.Label(bar, text="Search").grid(row=0, column=0, padx=(0, 4))
        self.filter_var = tk.StringVar()
        self.filter_var.trace_add("write", lambda *a: self.fill_table())
        ttk.Entry(bar, textvariable=self.filter_var).grid(row=0, column=1, sticky="ew")
        self.only_missing_var = tk.BooleanVar(value=False)
        ttk.Checkbutton(bar, text="Only without ID", variable=self.only_missing_var,
                        command=self.fill_table).grid(row=0, column=2, padx=(8, 0))
        ttk.Button(bar, text="Current system", command=self.edit_current_id).grid(
            row=0, column=3, padx=(8, 0))

        tf = ttk.Frame(tab)
        tf.grid(row=1, column=0, sticky="nsew", pady=(6, 0))
        tf.columnconfigure(0, weight=1)
        tf.rowconfigure(0, weight=1)
        cols = sq.SSID_COLUMNS
        self.tree = ttk.Treeview(tf, columns=cols, show="headings", selectmode="browse")
        widths = {"QP_name": 220, "ES_name": 90, "SS_ID": 55, "SS_name": 150, "LB_platform": 170,
                  "Source": 260}
        titles = {"QP_name": "QP system", "ES_name": "ES name", "SS_ID": "SS ID",
                  "SS_name": "ScreenScraper name", "LB_platform": "LaunchBox platform",
                  "Source": "Source / note"}
        for c in cols:
            self.tree.heading(c, text=titles[c], command=lambda c=c: self.sort_table(c))
            self.tree.column(c, width=widths[c], stretch=(c == "Source"),
                             anchor="e" if c == "SS_ID" else "w")
        self.tree.grid(row=0, column=0, sticky="nsew")
        sb = ttk.Scrollbar(tf, command=self.tree.yview)
        sb.grid(row=0, column=1, sticky="ns")
        self.tree["yscrollcommand"] = sb.set
        self.tree.tag_configure("missing", foreground="#9a6a00")
        self.tree.tag_configure("current", background="#dcebff")
        self.tree.bind("<<TreeviewSelect>>", lambda e: self.row_selected())

        form = ttk.LabelFrame(tab, text="Selected row", padding=6)
        form.grid(row=2, column=0, sticky="ew", pady=(6, 0))
        form.columnconfigure(1, weight=1)
        form.columnconfigure(3, weight=1)
        self.edit_vars = {c: tk.StringVar() for c in cols}
        places = {"QP_name": (0, 0), "ES_name": (0, 2), "SS_ID": (1, 0), "SS_name": (1, 2),
                  "LB_platform": (2, 0), "Source": (3, 0)}
        for c, (r, col) in places.items():
            ttk.Label(form, text=titles[c]).grid(row=r, column=col, sticky="w", padx=(0 if col == 0 else 12, 4))
            e = ttk.Entry(form, textvariable=self.edit_vars[c])
            e.grid(row=r, column=col + 1, columnspan=3 if c in ("Source", "LB_platform") else 1,
                   sticky="ew", pady=1)
            e.bind("<Return>", lambda ev: self.apply_row())
        btn = ttk.Frame(form)
        btn.grid(row=4, column=0, columnspan=4, sticky="ew", pady=(6, 0))
        for i, (text, cmd) in enumerate((("Apply", self.apply_row), ("New row", self.new_row),
                                         ("Delete row", self.delete_row),
                                         ("Choose from ScreenScraper list...", self.choose_ss_system))):
            ttk.Button(btn, text=text, command=cmd).grid(row=0, column=i, padx=(0 if i == 0 else 4, 0))

        save = ttk.Frame(tab)
        save.grid(row=3, column=0, sticky="ew", pady=(6, 0))
        save.columnconfigure(0, weight=1)
        self.table_label = ttk.Label(save, text="", foreground=GREY)
        self.table_label.grid(row=0, column=0, sticky="w")
        ttk.Button(save, text="Undo changes", command=self.reload_table).grid(row=0, column=1, padx=(4, 0))
        ttk.Button(save, text="Save table", command=self.save_table).grid(row=0, column=2, padx=(4, 0))
        self.fill_table()
        return tab

    def build_login_tab(self):
        tab = ttk.Frame(self.notebook, padding=12)
        tab.columnconfigure(1, weight=1)
        ttk.Label(tab, wraplength=620, justify="left", text=(
            "Your ScreenScraper account (www.screenscraper.fr) and the developer login. "
            "Without DevID and DevPassword ScreenScraper refuses every request. "
            "The values are saved in infoscraper.ini in the tool folder and are written into "
            "fill_quickplay.py of each work folder. Do not pass infoscraper.ini on.")).grid(
            row=0, column=0, columnspan=3, sticky="w", pady=(0, 10))
        self.login_vars = {}
        self.secret_entries = []
        for row, (key, label, secret) in enumerate((("user", "User name", False),
                                                     ("password", "Password", True),
                                                     ("devid", "DevID", False),
                                                     ("devpassword", "DevPassword", True)), start=1):
            ttk.Label(tab, text=label).grid(row=row, column=0, sticky="w", padx=(0, 8), pady=2)
            var = tk.StringVar(value=self.settings.get(key, ""))
            e = ttk.Entry(tab, textvariable=var, show="*" if secret else "", width=40)
            e.grid(row=row, column=1, sticky="w", pady=2)
            if secret:
                self.secret_entries.append(e)
            self.login_vars[key] = var
        self.show_var = tk.BooleanVar(value=False)
        ttk.Checkbutton(tab, text="Show passwords", variable=self.show_var,
                        command=lambda: [e.configure(show="" if self.show_var.get() else "*")
                                         for e in self.secret_entries]).grid(
            row=5, column=1, sticky="w", pady=(4, 0))
        line = ttk.Frame(tab)
        line.grid(row=6, column=1, sticky="w", pady=(10, 0))
        ttk.Button(line, text="Save", command=self.save_login).grid(row=0, column=0)
        ttk.Button(line, text="Test login", command=self.test_login).grid(row=0, column=1, padx=(4, 0))
        self.login_label = ttk.Label(tab, text="", foreground=GREY, wraplength=620, justify="left")
        self.login_label.grid(row=7, column=0, columnspan=3, sticky="w", pady=(8, 0))
        return tab

    # --- log ---

    def log(self, text):
        self.log_text.configure(state="normal")
        self.log_text.insert("end", text + "\n")
        self.log_text.see("end")
        self.log_text.configure(state="disabled")

    # --- list and analysis ---

    def select_entry(self):
        if self.proc is not None:
            return
        entry = self.entry_var.get().strip().strip("\\/")
        if not entry:
            return
        system = self.qp_system
        if not system:                   # started without %SYSTEM%: the emulators of the list
            dat = sq.ci_child(os.path.join(self.ctx.datadir, entry.replace("\\", os.sep)), "ROMData.dat")
            systems = sq.list_systems(dat, sq.read_emulator_systems(self.ctx.qp))[1] if dat else []
            system = systems[0][0] if systems else ""
            how = "from the emulators of the list"
            if len(systems) > 1:
                how += "; also: " + ", ".join(s for s, _n in systems[1:])
        else:
            how = "from QuickPlay"
        self.info = sq.analyse_entry(self.ctx, entry, system)
        self.state = None
        info = self.info
        self.root.title("%s - %s" % (TITLE, entry))
        if info["error"]:
            for lab in self.fields.values():
                lab.configure(text="-", foreground="")
            self.fields["data"].configure(text=info["error"], foreground=RED)
            self.hist_combo["values"] = []
            self.hist_var.set("")
            self.log("%s: %s" % (entry, info["error"]))
            self.refresh_work()
            return
        self.fields["data"].configure(text=info["data"], foreground="")
        self.fields["games"].configure(text="%d   (emulator: %s)" % (info["count"], info["emulator"]),
                                       foreground="")
        self.fields["system"].configure(text="%s   (%s)" % (info["qp_system"], how), foreground="")
        self.fields["es"].configure(text=info["es"] or "-", foreground="")
        self.show_ssid()
        self.fields["set"].configure(text="%s   (%s)" % (info["set"] or "unknown", info["romdir"]),
                                     foreground="")
        if info["gamelist"]:
            self.fields["gamelist"].configure(text=info["gamelist"], foreground="")
        elif not self.ctx.es:
            self.fields["gamelist"].configure(
                text="not searched - ESDir is not set in tools\\paths.ini", foreground=GREY)
        else:
            self.fields["gamelist"].configure(text="not found", foreground=GREY)
        if not self.ctx.lb:
            self.fields["launchbox"].configure(
                text="not searched - LaunchBoxDir is not set in tools\\paths.ini", foreground=GREY)
        elif not info.get("lb_platform"):
            self.fields["launchbox"].configure(
                text="no LaunchBox platform for this system in the table (tab Systems)", foreground=GREY)
        elif info.get("launchbox"):
            self.fields["launchbox"].configure(text="%s   (platform '%s')" % (
                info["launchbox"], info["lb_platform"]), foreground="")
        elif info.get("lb_db"):
            self.fields["launchbox"].configure(text="no platform XML - database by the platform '%s'"
                                               % info["lb_platform"], foreground="")
        else:
            self.fields["launchbox"].configure(text="no platform XML and no database for '%s'"
                                               % info["lb_platform"], foreground=GREY)

        # history folder choice
        values, preset = [], ""
        if info["history_dir"]:
            values.append(info["history_dir"])
        for c in info["history_candidates"]:
            if c not in values:
                values.append(c)
        values.append(NEW_HISTORY + info["history_new"])
        kind = info["history_kind"]
        if kind in ("exact", "similar"):
            preset = info["history_dir"]
        elif kind == "none":
            preset = values[-1]
        self.state = sq.read_work_state(info["work"])
        if self.state and self.state.get("entry", "").lower() == entry.lower():
            # the folder of the prepared work folder stays selectable, but the current
            # suggestion is preselected (history_changed shows if they differ)
            saved = self.state.get("history_dir", "")
            if saved and saved not in values and NEW_HISTORY + saved not in values:
                values.insert(0, saved)
            if not preset and saved:
                preset = saved if saved in values else preset
            if self.state.get("history_mode") in ("merge", "new"):
                self.hmode_var.set(self.state["history_mode"])
        else:
            self.state = None
        self.hist_combo["values"] = values
        self.hist_var.set(preset)
        self.history_changed(kind)
        self.refresh_work()
        self.mark_current_row()

    def show_ssid(self):
        info = self.info
        if not info or info.get("error"):
            return
        if info["ss_id"]:
            name = info.get("ss_name") or "name not in the table"
            self.fields["ssid"].configure(text="%d  -  %s   (found by the %s)" % (
                info["ss_id"], name, info["ss_how"]), foreground="")
        else:
            self.fields["ssid"].configure(
                text="unknown - the search runs without system (less exact). Use 'Edit ID...'.",
                foreground=RED)

    def chosen_history(self):
        """(folder or None for a new one, chosen?)"""
        v = self.hist_var.get()
        if not v:
            return None, False
        if v.startswith(NEW_HISTORY):
            return None, True
        return v, True

    def choose_history(self):
        """Any folder below QP\\history as history folder, e.g. an old Good set folder
        like 'GoodGEN_300_GM_V1' that is not found by its name."""
        if not self.info or self.info.get("error"):
            return
        start, _ = self.chosen_history()
        folder = filedialog.askdirectory(parent=self.root, initialdir=start or self.ctx.hroot,
                                         title="Choose the history folder (with History.dat)")
        if not folder:
            return
        folder = os.path.normpath(folder)
        values = list(self.hist_combo["values"])
        if folder not in values:
            values.insert(0, folder)
            self.hist_combo["values"] = values
        self.hist_var.set(folder)
        self.history_changed(user=True)

    def history_changed(self, kind=None, user=False):
        """Hint above the dropdown:
        grey  : exact name, or a folder chosen by hand
        yellow: found by system and set of the folder name, or a new folder
        red   : several folders to choose from, or the work folder was prepared with
                another folder and has results"""
        info = self.info or {}
        hdir, chosen = self.chosen_history()
        if not chosen:
            text, colour = "Several possible folders - please choose one (or a new folder).", RED
        else:
            hfile = sq.history_file(hdir) if hdir else None
            count = ("History.dat with %d entries" % sq.count_history(hfile)) if hfile else (
                "no History.dat yet - it is created" if hdir else "")
            how = info.get("history_how", "")
            suggested = hdir and hdir == info.get("history_dir")
            if not hdir:
                text, colour = ("New folder - it is created when copying back; assign it to the "
                                "system in QuickPlay."), AMBER
            elif suggested and how == "system":
                text, colour = "Found by system and set of the folder name - please check.  " + count, AMBER
            else:
                text, colour = count, GREY
            prepared = self.prepared_history()
            if prepared and not self.same_folder(prepared, hdir or info.get("history_new", "")):
                if self.work_has_results():
                    text += "\nThe work folder was prepared with %s and has results that were not " \
                            "copied back." % os.path.basename(prepared)
                    colour = RED
                else:
                    text += "\nThe work folder (prepared with %s) is prepared again when you " \
                            "scrape." % os.path.basename(prepared)
        self.hist_note.configure(text=text.strip(), foreground=colour)
        has_file = bool(chosen and hdir and sq.history_file(hdir))
        for b in self.hmode_buttons:
            b.configure(state="normal" if has_file else "disabled")
        self.update_buttons()

    def build_local_checks(self, parent):
        """Line with a tick for each local source (also used by the tab "Multi scan")."""
        line = ttk.Frame(parent)
        ttk.Label(line, text="Local files:").grid(row=0, column=0, sticky="w", padx=(0, 8))
        for i, (key, _var, _file, name) in enumerate(sq.LOCAL_SOURCES, 1):
            check = ttk.Checkbutton(line, text=name, variable=self.local_vars[key], command=self.update_buttons)
            check.grid(row=0, column=i, sticky="w", padx=(0, 12))
            self.local_checks.append((key, check))
        return line

    def local_sources(self):
        """Keys of the ticked local sources."""
        return [key for key, var in self.local_vars.items() if var.get()]

    def has_local(self, info):
        """True if a ticked local source knows the system."""
        found = {"es": info.get("gamelist"), "lb": info.get("launchbox"),
                 "lbdb": info.get("lb_platform") and info.get("lb_db")}
        return any(found[key] for key in self.local_sources())

    @staticmethod
    def history_changes(r):
        """'3 entries changed, 0 new' for the result of sq.compare_results()."""
        text = "%d entries changed, %d new" % (r["hist_changed"], r["hist_new"])
        if r["hist_removed"]:
            text += ", %d of QuickPlay no longer in it" % r["hist_removed"]
        return text

    @staticmethod
    def same_folder(a, b):
        return os.path.normcase(os.path.normpath(a or "")) == os.path.normcase(os.path.normpath(b or ""))

    def prepared_history(self):
        return (self.state or {}).get("history_dir", "")

    def work_has_results(self):
        """True if the work folder has changes that were not copied back to QuickPlay."""
        if not (self.info and self.state):
            return False
        return sq.has_results(self.info["work"], self.state)

    def ensure_prepared(self):
        """Before scraping: prepares the work folder, always with the current files of QuickPlay,
        ES and LaunchBox. Asks first if it has results that were not copied back and the selected
        history folder or the History.dat mode (merge / new) is not the one it was prepared with.
        Returns False if nothing can be scraped (or the user keeps the old work folder)."""
        info = self.info
        hdir, chosen = self.chosen_history()
        if not (info and not info.get("error") and chosen):
            return False
        if not self.state:
            return self.prepare(ask=False)
        mode = self.hmode_var.get() if (hdir and sq.history_file(hdir)) else "merge"
        same = (self.same_folder(self.prepared_history(), hdir or info.get("history_new", ""))
                and self.state.get("history_mode", "merge") == mode)
        if not same and self.work_has_results():
            if not messagebox.askyesno(TITLE, "The work folder was prepared with\n%s (%s)\nand has results "
                                       "that were not copied back.\n\nDiscard them and prepare it again "
                                       "with the selected history folder / mode? (The old files are kept "
                                       "in _before_<time>, ss_cache.json stays.)"
                                       % (self.prepared_history(), self.state.get("history_mode", "merge")),
                                       parent=self.root):
                return False
        return self.prepare(ask=False)

    def rename_history(self):
        """Another name for a history folder that is going to be created (nothing on disk is
        renamed: an existing history folder is assigned to the system in QuickPlay)."""
        info = self.info
        hdir, chosen = self.chosen_history()
        if not (info and chosen) or hdir:
            return
        old = info.get("history_new", "")
        name = simpledialog.askstring(TITLE, "Name of the new history folder (below %s):" % self.ctx.hroot,
                                      initialvalue=os.path.basename(old), parent=self.root)
        if not name or not name.strip():
            return
        name = sq.safe_name(name.strip())
        new = os.path.join(self.ctx.hroot, name)
        if os.path.isdir(new) and sq.history_file(new):
            if not messagebox.askyesno(TITLE, "This folder exists already and has a History.dat:\n%s\n\n"
                                       "Use it?" % new, parent=self.root):
                return
            values = [v for v in self.hist_combo["values"] if v != NEW_HISTORY + old]
            if new not in values:
                values.insert(0, new)
            self.hist_combo["values"] = values
            self.hist_var.set(new)
        else:
            info["history_new"] = new
            values = [(NEW_HISTORY + new) if v == NEW_HISTORY + old else v for v in self.hist_combo["values"]]
            self.hist_combo["values"] = values
            self.hist_var.set(NEW_HISTORY + new)
        self.history_changed(user=True)


    # --- work folder ---

    def refresh_work(self):
        info = self.info
        if not info or info.get("error"):
            self.work_label.configure(text="")
            self.rom_result.configure(text="-", foreground="")
            self.hist_result.configure(text="-", foreground="")
            self.update_buttons()
            return
        work = info["work"]
        if not self.state:
            self.state = sq.read_work_state(work)
            if self.state and self.state.get("entry", "").lower() != info["entry"].lower():
                self.state = None
        if not self.state:
            text = "Work folder: %s (not prepared yet)" % work
            if os.path.isdir(work):
                text = "Work folder: %s (exists from an older version - it is prepared again when you scrape)" % work
            self.work_label.configure(text=text)
            self.rom_result.configure(text="-", foreground="")
            self.hist_result.configure(text="-", foreground="")
            self.update_buttons()
            return
        st = self.state
        self.work_label.configure(text="Work folder: %s\nprepared %s, source %s, history %s -> %s" % (
            work, self.pretty_stamp(st.get("created", "")), st.get("source_mode", "?"),
            st.get("history_mode", "?"), st.get("history_dir", "?")))
        r = sq.compare_results(work, st)
        if r["rom_same"] or r["rom_changed"] == 0:
            self.rom_result.configure(text="no changes (%d games, %d complete)" % (r["rom_total"], r["rom_filled"]),
                                      foreground=GREY)
        else:
            self.rom_result.configure(text="%d of %d lines changed  (%d games complete)" % (
                r["rom_changed"], r["rom_total"], r["rom_filled"]), foreground=GREEN)
        if not r["hist_exists"]:
            self.hist_result.configure(text="no History.dat in the work folder yet", foreground=GREY)
        elif not (r["hist_new"] or r["hist_changed"] or r["hist_removed"]):
            self.hist_result.configure(text="no changes (%d entries)" % r["hist_work"], foreground=GREY)
        else:
            text = "%s  (work folder %d, QuickPlay %d)" % (self.history_changes(r), r["hist_work"], r["hist_qp"])
            self.hist_result.configure(text=text, foreground=GREEN)
        self.update_buttons()

    @staticmethod
    def pretty_stamp(s):
        m = re.match(r"(\d{4})(\d\d)(\d\d)_(\d\d)(\d\d)", s or "")
        return "%s-%s-%s %s:%s" % m.groups() if m else s

    def update_buttons(self):
        running = self.proc is not None or self.waiting_qp or self.multi.running
        ok = bool(self.info and not self.info.get("error"))
        prepared = bool(ok and self.state)
        _, chosen = self.chosen_history() if ok else (None, False)
        self.scrape_button.configure(state="normal" if ok and chosen and not running else "disabled")
        hdir, _ = self.chosen_history() if ok else (None, False)
        self.rename_button.configure(state="normal" if ok and chosen and not hdir and not running
                                     else "disabled")
        self.stop_button.configure(state="normal" if self.proc is not None and not self.multi.running
                                   else "disabled")
        self.copy_button.configure(state="normal" if prepared and not running else "disabled")
        self.open_button.configure(state="normal" if ok and os.path.isdir(self.info["work"]) else "disabled")
        note = ""
        for key, check in self.local_checks:       # the database also completes ScreenScraper
            check.configure(state="disabled" if self.source_var.get() == "screenscraper" and key != "lbdb"
                            else "normal")
        if self.source_var.get() == "xml" and not self.local_sources():
            note = "No local file is ticked."
        elif ok and self.source_var.get() == "xml" and not self.has_local(self.info):
            note = ("None of the ticked local files found for this system - tick another one, edit "
                    "tools\\paths.ini or choose ScreenScraper.")
        self.source_note.configure(text=note)
        note = ""
        if self.only_new_var.get():
            hdir, _ = self.chosen_history() if ok else (None, False)
            if ok and self.hmode_var.get() == "new" and hdir and sq.history_file(hdir):
                note = "(not possible with a new History.dat - choose 'Merge')"
        self.only_new_note.configure(text=note)
        self.multi.update_buttons()

    def login(self):
        return {k: v.get().strip() for k, v in self.login_vars.items()}

    def prepare(self, ask=True):
        info = self.info
        hdir, chosen = self.chosen_history()
        if not info or info.get("error") or not chosen:
            return False
        if ask and (self.state or os.path.isdir(info["work"])):
            if not messagebox.askyesno(TITLE, "The work folder exists already:\n%s\n\nPrepare it again? "
                                       "Its files are backed up to _before_<time> first, the "
                                       "ScreenScraper cache (ss_cache.json) stays." % info["work"],
                                       parent=self.root):
                return False
        mode = self.hmode_var.get() if (hdir and sq.history_file(hdir)) else "merge"
        source = self.source_var.get()
        try:
            lines = sq.create_work_folder(self.ctx, info, hdir, mode, source, self.login())
        except OSError as e:
            messagebox.showerror(TITLE, "The work folder could not be created:\n%s" % e, parent=self.root)
            return False
        self.log("=== Prepared: %s" % info["work"])
        for z in lines:
            self.log("  " + z)
        self.state = None
        self.refresh_work()
        self.history_changed()
        return True

    def reprepare(self, why):
        """Prepares the work folder again (asks first if it has results not copied back)."""
        if self.work_has_results() and not messagebox.askyesno(
                TITLE, "%s\n\nThe work folder has results that were not copied back. Discard them and "
                "prepare it again? (The old files are kept in _before_<time>.)" % why, parent=self.root):
            return False
        return self.prepare(ask=False)

    def scrape(self, again=False):
        if not self.ensure_prepared():
            return
        info, st = self.info, self.state
        if not (info and st):
            return
        work = info["work"]
        source = self.source_var.get()
        login = self.login()
        script = os.path.join(work, sq.TEMPLATE)
        try:
            with open(script, "rb") as f:
                raw = f.read().decode("utf-8", errors="surrogateescape")
        except OSError as e:
            if not again and self.reprepare("%s is missing in the work folder." % sq.TEMPLATE):
                return self.scrape(again=True)
            messagebox.showerror(TITLE, str(e), parent=self.root)
            return
        hmode = "merge" if st.get("history_mode") == "merge" else "rebuild"
        only_new = self.only_new_var.get()
        if only_new and hmode != "merge":
            messagebox.showwarning(TITLE, "'Only games without an entry in the History.dat' needs "
                                   "the History.dat mode 'Merge'. Choose 'Merge' or switch the option "
                                   "off.", parent=self.root)
            return
        ss_year = False          # the LaunchBox database gives the years; option of the template stays off
        text, notes = sq.adjust_template(raw, source, info["ss_id"], hmode, login, only_new, ss_year,
                                         self.local_sources())
        too_old = [n for n in notes if ("ONLY_NEW" in n and only_new) or "USE_" in n]
        if too_old:
            if not again and self.reprepare("The fill_quickplay.py of this work folder is too old "
                                            "for the chosen options."):
                return self.scrape(again=True)
            return
        notes = [n for n in notes if "ONLY_NEW" not in n and "SS_FILL_MISSING_YEAR" not in n]
        if source != "xml" and not (template_value(text, "SS_DEVID") and template_value(text, "SS_DEVPASSWORD")):
            messagebox.showwarning(TITLE, "For ScreenScraper the developer login (DevID / DevPassword) "
                                   "is needed. Please enter it on the Login tab.", parent=self.root)
            self.notebook.select(self.login_tab)
            return
        if source == "xml" and not any(os.path.isfile(os.path.join(work, file)) for key, _var, file, _name
                                       in sq.LOCAL_SOURCES if key in self.local_sources()):
            messagebox.showwarning(TITLE, "None of the ticked local files found for this system - tick another "
                                   "one, edit tools\\paths.ini or choose ScreenScraper.", parent=self.root)
            return
        with open(script, "wb") as f:
            f.write(text.encode("utf-8", errors="surrogateescape"))
        for n in notes:
            self.log("WARNING template: " + n)
        local = ", ".join(name for key, _var, _file, name in sq.LOCAL_SOURCES if key in self.local_sources())
        self.log("=== Scraping: %s  (source: %s, SS ID %s, History.dat %s%s%s)" % (
            info["entry"], {"xml": local, "xml_then_screenscraper": local + ", then ScreenScraper"}.get(
                source, SOURCE_NAMES[source]), info["ss_id"] or "-", st.get("history_mode"),
            ", only games without History entry" if only_new else "", ""))
        try:
            self.start_script(script, work)
        except OSError as e:
            messagebox.showerror(TITLE, "Python could not be started:\n%s" % e, parent=self.root)

    def start_script(self, script, work):
        """Runs the fill_quickplay.py of a work folder; its output comes with poll_messages."""
        env = dict(os.environ, PYTHONUTF8="1", PYTHONIOENCODING="utf-8", PYTHONUNBUFFERED="1")
        self.proc = subprocess.Popen(
            [python_for_console(), "-u", script], cwd=work, env=env, stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8",
            errors="replace", creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        self.update_buttons()
        threading.Thread(target=self.read_output, args=(self.proc,), daemon=True).start()

    def has_developer_login(self):
        """ScreenScraper needs DevID / DevPassword (tab Login or template); else a message."""
        with open(self.ctx.template, "rb") as f:
            text = f.read().decode("utf-8", errors="replace")
        login = self.login()
        if all(login[key] or template_value(text, var) for key, var in (("devid", "SS_DEVID"),
                                                                        ("devpassword", "SS_DEVPASSWORD"))):
            return True
        messagebox.showwarning(TITLE, "For ScreenScraper the developer login (DevID / DevPassword) "
                               "is needed. Please enter it on the Login tab.", parent=self.root)
        self.notebook.select(self.login_tab)
        return False

    def read_output(self, proc):
        for z in proc.stdout:
            self.messages.put(("line", z.rstrip("\r\n")))
        proc.wait()
        self.messages.put(("done", proc.returncode))

    def stop_scrape(self):
        if self.proc is not None:
            (self.multi.log if self.multi.running else self.log)("Stopping ... (the answers so far stay in ss_cache.json)")
            try:
                self.proc.terminate()
            except OSError:
                pass

    def poll_messages(self):
        try:
            while True:
                kind, value = self.messages.get_nowait()
                if self.multi.running:
                    if kind == "line":
                        self.multi.output(value)
                    else:
                        self.proc = None
                        self.multi.list_done(value)
                elif kind == "line":
                    self.log(value)
                elif kind == "done":
                    self.proc = None
                    self.log("=== Finished (exit code %s)" % value if value else "=== Finished")
                    self.refresh_work()
        except queue.Empty:
            pass
        self.root.after(100, self.poll_messages)

    def copy_back(self):
        info, st = self.info, self.state
        if not (info and st):
            return
        hdir, chosen = self.chosen_history()
        if chosen and not self.same_folder(st.get("history_dir", ""), hdir or info.get("history_new", "")):
            if not messagebox.askyesno(TITLE, "The work folder was prepared with the history folder\n%s\n"
                                       "but another one is selected now.\n\nCopy back to the folder it was "
                                       "prepared with? (No: cancel - scrape again with the selected one.)"
                                       % st.get("history_dir", ""), parent=self.root):
                return
        r = sq.compare_results(info["work"], st)
        if (r["rom_same"] or r["rom_changed"] == 0) and not (
                r["hist_new"] or r["hist_changed"] or r["hist_removed"]):
            if not messagebox.askyesno(TITLE, "Nothing has changed yet (has the scraping run?).\n\n"
                                       "Copy back anyway?", parent=self.root):
                return
        else:
            hist = "History.dat: " + (self.history_changes(r) if r["hist_exists"] else "-")
            if not messagebox.askyesno(TITLE, "Copy back to QuickPlay?\n\nROMData.dat: %d lines changed\n%s\n\n"
                                       "If QuickPlay is running, it is closed first and started again "
                                       "afterwards. The files in QuickPlay are backed up to Backup_<time> "
                                       "in the work folder first." % (r["rom_changed"], hist),
                                       parent=self.root):
                return
        self.close_qp_and(self.do_copy_back)

    def close_qp_and(self, action):
        """QuickPlay writes its files when it closes: close it (like ThemeSwitcher), then call
        action(exe), which copies and starts QuickPlay again (exe = None: it was not running)."""
        running = sq.qp_processes(self.ctx.qp)
        if running:
            self.waiting_qp = True
            self.update_buttons()
            self.log("=== Closing QuickPlay ...")
            sq.close_windows_of([pid for pid, _exe in running])
            self.root.after(500, self.wait_for_qp, running[0][1], time.time() + 60, action)
        else:
            action(None)

    def wait_for_qp(self, restart_exe, until, action):
        if sq.qp_processes(self.ctx.qp):
            if time.time() < until:
                self.root.after(500, self.wait_for_qp, restart_exe, until, action)
                return
            self.waiting_qp = False
            self.update_buttons()
            self.log("QuickPlay did not close - nothing was copied.")
            messagebox.showwarning(TITLE, "QuickPlay did not close (maybe a question is open in it). "
                                   "Close it yourself and copy back again.", parent=self.root)
            return
        self.waiting_qp = False
        time.sleep(0.3)                  # let QuickPlay's files settle
        action(restart_exe)

    def restart_qp(self, restart_exe):
        if restart_exe:
            try:
                subprocess.Popen([restart_exe], cwd=os.path.dirname(restart_exe))
                self.log("QuickPlay was started again.")
            except OSError as e:
                self.log("QuickPlay could not be started: %s" % e)

    def do_copy_back(self, restart_exe):
        info, st = self.info, self.state
        try:
            lines = sq.copy_back(info["work"], st)
        except (RuntimeError, OSError) as e:
            lines = None
            messagebox.showerror(TITLE, str(e), parent=self.root)
        if lines is not None:
            self.log("=== Copied back: %s" % info["entry"])
            for z in lines:
                self.log("  " + z)
        self.restart_qp(restart_exe)
        self.refresh_work()
        self.update_buttons()
        if lines is not None:
            messagebox.showinfo(TITLE, "\n".join(lines), parent=self.root)

    def open_work(self):
        if not self.info or self.info.get("error"):
            return
        work = self.info["work"]
        if hasattr(os, "startfile"):
            os.startfile(work)
        else:
            subprocess.Popen(["xdg-open", work])

    # --- systems table (central system_mapping.csv) ---

    def fill_table(self, select=None):
        if not hasattr(self, "tree"):
            return
        f = self.filter_var.get().strip().lower()
        only = self.only_missing_var.get()
        self.tree.delete(*self.tree.get_children())
        cur = self.current_row_index()
        order = list(range(len(self.rows)))
        if self.sort_col:
            def key(i):
                v = (self.rows[i].get(self.sort_col) or "").strip()
                return (0, int(v), "") if self.sort_col == "SS_ID" and v.isdigit() else (1, 0, v.lower())
            order.sort(key=key, reverse=self.sort_rev)
        for i in order:
            r = self.rows[i]
            if f and not any(f in (r.get(c) or "").lower() for c in sq.SSID_COLUMNS):
                continue
            has_id = (r.get("SS_ID") or "").strip().isdigit()
            if only and has_id:
                continue
            tags = [] if has_id else ["missing"]
            if i == cur:
                tags.append("current")
            self.tree.insert("", "end", iid=str(i), values=[r.get(c) or "" for c in sq.SSID_COLUMNS],
                             tags=tags)
        if select is not None and self.tree.exists(str(select)):
            self.tree.selection_set(str(select))
            self.tree.see(str(select))
        n_id = sum(1 for r in self.rows if (r.get("SS_ID") or "").strip().isdigit())
        self.table_label.configure(text="%d systems, %d with ID%s" % (
            len(self.rows), n_id, "   -   not saved yet" if self.table_dirty else ""),
            foreground=RED if self.table_dirty else GREY)

    def sort_table(self, col):
        self.sort_rev = (not self.sort_rev) if self.sort_col == col else False
        self.sort_col = col
        self.fill_table(self.selected_index())

    def current_row_index(self):
        if not self.info or self.info.get("error"):
            return -1
        return ssid_row_for(self.rows, self.info.get("qp_system"), self.info.get("es"))

    def mark_current_row(self):
        self.fill_table(self.selected_index())

    def selected_index(self):
        sel = self.tree.selection()
        return int(sel[0]) if sel else None

    def row_selected(self):
        i = self.selected_index()
        if i is None:
            return
        for c in sq.SSID_COLUMNS:
            self.edit_vars[c].set(self.rows[i].get(c) or "")

    def form_row(self):
        row = {c: self.edit_vars[c].get().strip() for c in sq.SSID_COLUMNS}
        if not row["QP_name"] and not row["ES_name"]:
            messagebox.showwarning(TITLE, "Please enter the QP system (or at least the ES name).",
                                   parent=self.root)
            return None
        if row["SS_ID"] and not row["SS_ID"].isdigit():
            messagebox.showwarning(TITLE, "The SS ID must be a number (or empty).", parent=self.root)
            return None
        for r in (";", "\n"):
            for c in row:
                row[c] = row[c].replace(r, ",")
        return row

    def apply_row(self):
        i = self.selected_index()
        if i is None:
            self.new_row()
            return
        row = self.form_row()
        if row is None:
            return
        dup = [j for j, r in enumerate(self.rows) if j != i and row["QP_name"]
               and (r.get("QP_name") or "").strip().lower() == row["QP_name"].lower()]
        if dup and not messagebox.askyesno(TITLE, "'%s' is in the table already. Keep both rows?"
                                           % row["QP_name"], parent=self.root):
            return
        if row != {c: (self.rows[i].get(c) or "").strip() for c in sq.SSID_COLUMNS}:
            self.rows[i] = row
            self.table_dirty = True
        self.fill_table(i)

    def new_row(self, values=None):
        row = values or self.form_row()
        if row is None:
            return
        self.rows.append(row)
        self.table_dirty = True
        self.filter_var.set("")
        self.fill_table(len(self.rows) - 1)
        self.row_selected()

    def delete_row(self):
        i = self.selected_index()
        if i is None:
            return
        name = self.rows[i].get("QP_name") or self.rows[i].get("ES_name")
        if not messagebox.askyesno(TITLE, "Delete the row '%s'?" % name, parent=self.root):
            return
        del self.rows[i]
        self.table_dirty = True
        self.fill_table()
        for c in sq.SSID_COLUMNS:
            self.edit_vars[c].set("")

    def save_table(self):
        try:
            path = sq.write_ssid_rows(self.rows)
        except OSError as e:
            messagebox.showerror(TITLE, "system_mapping.csv could not be saved:\n%s\n\n"
                                 "Is it open in another program (e.g. Excel)?" % e, parent=self.root)
            return False
        self.table_dirty = False
        self.ctx.reload_ssids()
        self.log("Saved: %s" % path)
        if self.info and not self.info.get("error"):
            self.info["ss_id"], self.info["ss_how"], self.info["ss_name"] = sq.lookup_ssid(
                self.ctx.ssids, self.info.get("qp_system"), self.info.get("es"))
            self.show_ssid()
        self.fill_table(self.selected_index())
        self.multi.analyse_again()
        return True

    def reload_table(self):
        if self.table_dirty and not messagebox.askyesno(TITLE, "Discard the changes of the table?",
                                                        parent=self.root):
            return
        self.rows = sq.read_ssid_rows()
        self.table_dirty = False
        self.fill_table()

    def edit_current_id(self):
        self.notebook.select(self.ids_tab)
        info = self.info
        if not info or info.get("error"):
            return
        self.filter_var.set("")
        i = self.current_row_index()
        if i < 0:
            if not messagebox.askyesno(TITLE, "'%s' is not in the table yet. Add a row?"
                                       % (info.get("qp_system") or info.get("es") or "?"), parent=self.root):
                return
            self.new_row({"QP_name": info.get("qp_system") or "", "ES_name": info.get("es") or "",
                          "SS_ID": "", "SS_name": "", "LB_platform": "", "Source": ""})
            return
        self.fill_table(i)
        self.row_selected()

    def choose_ss_system(self):
        if self.selected_index() is None:
            messagebox.showinfo(TITLE, "Please select a row first.", parent=self.root)
            return
        systems = load_ss_systems()
        if not systems:
            if not messagebox.askyesno(TITLE, "Fetch the list of systems from ScreenScraper now?\n"
                                       "(one request with your login data, kept in %s)" % SS_SYSTEMS_CACHE,
                                       parent=self.root):
                return
            systems = self.fetch_systems()
            if not systems:
                return
        SystemPicker(self, systems)

    def fetch_systems(self):
        self.root.config(cursor="watch")
        self.root.update()
        try:
            systems = fetch_ss_systems(self.login())
        except Exception as e:      # network, login, SSL ...
            messagebox.showerror(TITLE, "The system list could not be fetched:\n%s" % e, parent=self.root)
            return []
        finally:
            self.root.config(cursor="")
        if systems:
            save_ss_systems(systems)
        return systems

    def take_ss_system(self, sid, name):
        self.edit_vars["SS_ID"].set(str(sid))
        self.edit_vars["SS_name"].set(name)
        self.edit_vars["Source"].set("ScreenScraper system list")
        self.apply_row()

    # --- login ---

    def save_login(self):
        values = self.login()
        try:
            path = sq.write_settings(values)
        except OSError as e:
            messagebox.showerror(TITLE, "infoscraper.ini could not be saved:\n%s" % e, parent=self.root)
            return False
        self.login_saved = values
        self.login_label.configure(text="Saved in %s. Used for the next 'Scrape'." % path, foreground=GREY)
        return True

    def test_login(self):
        self.login_label.configure(text="Asking ScreenScraper ...", foreground=GREY)
        self.root.config(cursor="watch")
        self.root.update()
        try:
            text, color = test_login(self.login()), GREEN
        except Exception as e:
            text, color = "Login failed: %s" % e, RED
        finally:
            self.root.config(cursor="")
        self.login_label.configure(text=text, foreground=color)

    # --- closing ---

    def on_close(self):
        if self.waiting_qp:
            if not messagebox.askyesno(TITLE, "Still waiting for QuickPlay to close. Cancel and close?",
                                       parent=self.root):
                return
        if self.proc is not None or self.multi.running:
            if not messagebox.askyesno(TITLE, "Scraping is still running. Stop it and close?",
                                       parent=self.root):
                return
            self.multi.stop()
            self.stop_scrape()
        elif self.multi.finished:
            if not messagebox.askyesno(TITLE, "The results of the multi scan (%d lists) were not copied back "
                                       "to QuickPlay yet. Close anyway?" % len(self.multi.finished),
                                       parent=self.root):
                return
        if self.table_dirty:
            a = messagebox.askyesnocancel(TITLE, "Save the changes of the ScreenScraper ID table?",
                                          parent=self.root)
            if a is None or (a and not self.save_table()):
                return
        values = {"source": self.source_var.get(), "history": self.hmode_var.get(),
                  "only_new": "1" if self.only_new_var.get() else "0", "local": ",".join(self.local_sources())}
        if self.login() != self.login_saved:
            a = messagebox.askyesnocancel(TITLE, "Save the changed login data?", parent=self.root)
            if a is None:
                return
            if a:
                values.update(self.login())
        try:
            sq.write_settings(values)
        except OSError:
            pass
        self.multi.save_selection()
        self.root.destroy()


class SystemPicker:
    """Small window: search the ScreenScraper system list and take an ID."""

    def __init__(self, app, systems):
        self.app = app
        self.systems = systems
        self.win = tk.Toplevel(app.root)
        self.win.title("ScreenScraper systems")
        self.win.transient(app.root)
        self.win.geometry("560x480")
        self.win.columnconfigure(0, weight=1)
        self.win.rowconfigure(1, weight=1)
        bar = ttk.Frame(self.win, padding=6)
        bar.grid(row=0, column=0, sticky="ew")
        bar.columnconfigure(1, weight=1)
        ttk.Label(bar, text="Search").grid(row=0, column=0, padx=(0, 4))
        self.var = tk.StringVar(value=app.edit_vars["SS_name"].get() or "")
        self.var.trace_add("write", lambda *a: self.fill())
        e = ttk.Entry(bar, textvariable=self.var)
        e.grid(row=0, column=1, sticky="ew")
        e.focus_set()
        ttk.Button(bar, text="Fetch again", command=self.refetch).grid(row=0, column=2, padx=(4, 0))
        self.tree = ttk.Treeview(self.win, columns=("id", "name", "other"), show="headings")
        for c, t, w in (("id", "ID", 50), ("name", "Name", 200), ("other", "Other names", 280)):
            self.tree.heading(c, text=t)
            self.tree.column(c, width=w, anchor="e" if c == "id" else "w", stretch=(c == "other"))
        self.tree.grid(row=1, column=0, sticky="nsew", padx=6)
        self.tree.bind("<Double-1>", lambda ev: self.take())
        line = ttk.Frame(self.win, padding=6)
        line.grid(row=2, column=0, sticky="e")
        ttk.Button(line, text="Take", command=self.take).grid(row=0, column=0)
        ttk.Button(line, text="Close", command=self.win.destroy).grid(row=0, column=1, padx=(4, 0))
        self.fill()

    def fill(self):
        f = self.var.get().strip().lower()
        words = [w for w in re.split(r"\s+", f) if w]
        self.tree.delete(*self.tree.get_children())
        for sid, name, other in self.systems:
            text = ("%s %s %s" % (sid, name, other)).lower()
            if all(w in text for w in words):
                self.tree.insert("", "end", values=(sid, name, other))

    def refetch(self):
        systems = self.app.fetch_systems()
        if systems:
            self.systems = systems
            self.fill()

    def take(self):
        sel = self.tree.selection()
        if not sel:
            return
        sid, name, _ = self.tree.item(sel[0], "values")
        self.app.take_ss_system(int(sid), name)
        self.win.destroy()


def main():
    if sys.platform == "win32":
        try:  # sharp text on high-DPI screens
            import ctypes
            ctypes.windll.shcore.SetProcessDpiAwareness(1)
        except Exception:
            pass
    root = tk.Tk()

    def report_error(exc_type, exc_value, exc_tb):
        text = "".join(traceback.format_exception(exc_type, exc_value, exc_tb))
        messagebox.showerror(TITLE, "Unexpected error:\n\n%s" % text[-1500:])
    root.report_callback_exception = report_error

    ctx = sq.Context()
    if ctx.problem:
        root.withdraw()
        messagebox.showerror(TITLE, ctx.problem)
        return 1
    entry = entry_from_arg(sys.argv[1] if len(sys.argv) > 1 else "", ctx.datadir)
    qp_system = (sys.argv[2] if len(sys.argv) > 2 else "").strip().strip('"').strip()
    ScrapingApp(root, ctx, entry, qp_system)
    root.update_idletasks()
    w = min(max(900, root.winfo_reqwidth()), root.winfo_screenwidth() - 40)
    h = min(max(820, root.winfo_reqheight()), root.winfo_screenheight() - 80)
    root.geometry("%dx%d" % (w, h))
    root.minsize(760, 600)
    root.mainloop()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
