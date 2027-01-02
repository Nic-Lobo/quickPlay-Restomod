#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
infoscraper_multi.py - tab "Multi scan" of the Infoscraper QP window (infoscraper_gui.py)

Runs the same steps as the tab "Scraping" for several lists one after the other:
tick the lists in the tree, settle what is open (history folder, system), scrape, and copy
all results back to QuickPlay at the end (QuickPlay is closed only once).

Several lists can share a history folder. Then each list goes on with the History.dat of the
list before it, so nothing is lost when all of them are copied back. Therefore an existing
History.dat is always merged here (new games and missing information are added).

The ticked lists and the decisions are saved in multi_scan.json next to this script.
"""

import json
import os
import shutil
import tkinter as tk
from tkinter import filedialog, messagebox, simpledialog, ttk

import infoscraper_qp as sq

SELECTION_FILE = "multi_scan.json"
DEFAULT_LEVEL = 2                  # lists ticked when there is no multi_scan.json yet
TICKED, UNTICKED = "\u2611", "\u2610"
RED, AMBER, GREEN, GREY = "#b00000", "#b35c00", "#1a7f1a", "#555555"
SS_STOPPED = "further queries stopped"       # message of fill_quickplay.py (daily limit, login)


def work_names(entries):
    """{list: name of its work folder}: the last part of the list, with as many parent folders
    as needed to make it unique ('goodmerged' -> '1977 - Atari 2600 - goodmerged')."""
    names = {}
    n, rest = 1, list(entries)
    while rest:
        found = {}
        for e in rest:
            name = sq.safe_name(" - ".join(sq.split_parts(e)[-n:]))
            found.setdefault(name.lower(), []).append((e, name))
        rest = []
        for same in found.values():
            for e, name in same:
                if len(same) == 1 or n >= len(sq.split_parts(e)):
                    names[e] = name
                else:
                    rest.append(e)
        n += 1
    return names


class MultiTab:

    def __init__(self, app):
        self.app = app
        self.ctx = app.ctx
        self.items = {}            # list -> dict, in the order of the tree
        self.pending = []          # lists that still have to be analysed
        self.queue = []            # lists of the current run
        self.current = None
        self.finished = []         # scraped, not copied back yet
        self.histories = {}        # history folder -> work folder with its newest History.dat
        self.running = False
        self.stopping = False
        self.ss_stopped = False
        self.loaded = False
        self.frame = self.build()

    # --- building the tab ---

    def build(self):
        tab = ttk.Frame(self.app.notebook, padding=8)
        tab.columnconfigure(0, weight=1)
        tab.rowconfigure(1, weight=3)
        tab.rowconfigure(5, weight=1)

        bar = ttk.Frame(tab)
        bar.grid(row=0, column=0, sticky="ew")
        bar.columnconfigure(5, weight=1)
        ttk.Label(bar, text="Level").grid(row=0, column=0, padx=(0, 4))
        self.level_var = tk.StringVar(value=str(DEFAULT_LEVEL))
        self.level_combo = ttk.Combobox(bar, textvariable=self.level_var, state="readonly", width=5)
        self.level_combo.grid(row=0, column=1)
        self.level_button = ttk.Button(bar, text="Tick only this level", command=self.tick_level)
        self.level_button.grid(row=0, column=2, padx=(4, 0))
        self.none_button = ttk.Button(bar, text="Untick all", command=self.untick_all)
        self.none_button.grid(row=0, column=3, padx=(4, 0))
        self.recursive_var = tk.BooleanVar(value=True)
        ttk.Checkbutton(bar, text="Set ticks recursively (subfolders)", variable=self.recursive_var).grid(
            row=0, column=4, padx=(12, 0))
        self.count_label = ttk.Label(bar, text="", foreground=GREY)
        self.count_label.grid(row=0, column=5, sticky="e")

        tf = ttk.Frame(tab)
        tf.grid(row=1, column=0, sticky="nsew", pady=(6, 0))
        tf.columnconfigure(0, weight=1)
        tf.rowconfigure(0, weight=1)
        cols = ("tick", "games", "system", "history", "status")
        self.tree = ttk.Treeview(tf, columns=cols, selectmode="extended", height=12)
        for c, title, width, anchor in (("#0", "List", 250, "w"), ("tick", "Scan", 45, "center"),
                                        ("games", "Games", 60, "e"), ("system", "System", 150, "w"),
                                        ("history", "History folder", 180, "w"),
                                        ("status", "Status", 280, "w")):
            self.tree.heading(c, text=title, anchor=anchor)
            self.tree.column(c, width=width, minwidth=40, stretch=c in ("#0", "status"), anchor=anchor)
        self.tree.grid(row=0, column=0, sticky="nsew")
        sb = ttk.Scrollbar(tf, command=self.tree.yview)
        sb.grid(row=0, column=1, sticky="ns")
        self.tree["yscrollcommand"] = sb.set
        for tag, colour in (("open", RED), ("check", AMBER), ("done", GREEN), ("off", GREY)):
            self.tree.tag_configure(tag, foreground=colour)
        self.tree.bind("<Button-1>", self.clicked)
        self.tree.bind("<space>", self.space_pressed)
        self.tree.bind("<<TreeviewSelect>>", lambda e: self.show_selected())

        # decisions for the selected list
        sel = ttk.LabelFrame(tab, text="Selected list", padding=6)
        sel.grid(row=2, column=0, sticky="ew", pady=(6, 0))
        sel.columnconfigure(1, weight=1)
        self.note = ttk.Label(sel, text="", foreground=GREY, wraplength=760, justify="left")
        self.note.grid(row=0, column=0, columnspan=3, sticky="w")
        ttk.Label(sel, text="System").grid(row=1, column=0, sticky="w", padx=(0, 8))
        self.system_var = tk.StringVar()
        self.system_combo = ttk.Combobox(sel, textvariable=self.system_var, state="disabled")
        self.system_combo.grid(row=1, column=1, sticky="ew", pady=1)
        self.system_button = ttk.Button(sel, text="Use this system", command=self.use_system)
        self.system_button.grid(row=1, column=2, sticky="ew", padx=(4, 0))
        ttk.Label(sel, text="History folder").grid(row=2, column=0, sticky="w", padx=(0, 8))
        self.history_var = tk.StringVar()
        self.history_combo = ttk.Combobox(sel, textvariable=self.history_var, state="disabled")
        self.history_combo.grid(row=2, column=1, sticky="ew", pady=1)
        self.history_combo.bind("<<ComboboxSelected>>", lambda e: self.use_history(self.history_var.get()))
        self.choose_button = ttk.Button(sel, text="Choose folder...", command=self.choose_history)
        self.choose_button.grid(row=2, column=2, sticky="ew", padx=(4, 0))
        self.new_var = tk.BooleanVar(value=False)
        self.new_check = ttk.Checkbutton(sel, text="Create a new history folder", variable=self.new_var,
                                         command=self.new_changed)
        self.new_check.grid(row=3, column=1, sticky="w")
        self.rename_button = ttk.Button(sel, text="Rename folder...", command=self.rename_new)
        self.rename_button.grid(row=3, column=2, sticky="ew", padx=(4, 0))

        # settings: the same variables as on the tab "Scraping"
        setf = ttk.LabelFrame(tab, text="Settings", padding=6)
        setf.grid(row=3, column=0, sticky="ew", pady=(6, 0))
        for i, (key, text) in enumerate(self.app.sources):
            ttk.Radiobutton(setf, text=text, value=key, variable=self.app.source_var,
                            command=self.app.update_buttons).grid(row=0, column=i, sticky="w", padx=(0, 12))
        self.app.build_local_checks(setf).grid(row=1, column=0, columnspan=3, sticky="w", pady=(4, 0))
        ttk.Checkbutton(setf, text="Only games without an entry in the History.dat",
                        variable=self.app.only_new_var, command=self.app.update_buttons).grid(
            row=2, column=0, columnspan=3, sticky="w")

        steps = ttk.Frame(tab)
        steps.grid(row=4, column=0, sticky="ew", pady=(6, 0))
        steps.columnconfigure(3, weight=1)
        self.scrape_button = ttk.Button(steps, text="1. Scrape ticked lists", command=self.scrape)
        self.stop_button = ttk.Button(steps, text="Stop", command=self.stop)
        self.copy_button = ttk.Button(steps, text="2. Copy all back to QuickPlay", command=self.copy_back)
        for i, b in enumerate((self.scrape_button, self.stop_button, self.copy_button)):
            b.grid(row=0, column=i, padx=(0 if i == 0 else 4, 0))
        self.progress = ttk.Label(steps, text="", foreground=GREY)
        self.progress.grid(row=0, column=3, sticky="e")

        logf = ttk.Frame(tab)
        logf.grid(row=5, column=0, sticky="nsew", pady=(6, 0))
        logf.columnconfigure(0, weight=1)
        logf.rowconfigure(0, weight=1)
        self.log_text = tk.Text(logf, height=7, wrap="word", state="disabled",
                                font=self.app.log_text["font"])
        self.log_text.grid(row=0, column=0, sticky="nsew")
        sb = ttk.Scrollbar(logf, command=self.log_text.yview)
        sb.grid(row=0, column=1, sticky="ns")
        self.log_text["yscrollcommand"] = sb.set
        return tab

    def log(self, text):
        self.log_text.configure(state="normal")
        self.log_text.insert("end", text + "\n")
        self.log_text.see("end")
        self.log_text.configure(state="disabled")

    # --- the lists ---

    def load(self):
        """Reads the lists below QP\\data (when the tab is opened for the first time)."""
        if self.loaded:
            return
        self.loaded = True
        self.app.root.config(cursor="watch")
        self.app.root.update_idletasks()
        saved = self.read_selection()
        emus = sq.read_emulator_systems(self.ctx.qp)
        self.add_folder("", self.ctx.datadir, "", emus)
        names = work_names([e for e, it in self.items.items() if it["games"]])
        for entry, item in self.items.items():
            item["work"] = os.path.join(sq.SCRIPTDIR, names.get(entry, ""))
            if saved is None:
                item["ticked"] = bool(item["games"]) and item["level"] == DEFAULT_LEVEL
                continue
            old = saved.get(entry) or {}
            item["ticked"] = bool(item["games"] and old.get("ticked"))
            if old.get("system"):
                item["system"], item["system_chosen"] = old["system"], True
            if old.get("history") and os.path.isdir(old["history"]):
                item["history"], item["history_chosen"] = old["history"], True
            item["new"] = old.get("new") or ""
        levels = sorted({it["level"] for it in self.items.values() if it["games"]})
        self.level_combo["values"] = [str(n) for n in levels] + ["All"]
        for entry, item in self.items.items():
            if item["ticked"] or item["level"] == 1:
                parent = entry if item["level"] == 1 else self.tree.parent(entry)
                while parent:
                    self.tree.item(parent, open=True)
                    parent = self.tree.parent(parent)
        self.app.root.config(cursor="")
        self.analyse_missing()

    def add_folder(self, parent, folder, entry, emus):
        try:
            subs = sorted((d.name for d in os.scandir(folder) if d.is_dir()), key=str.lower)
        except OSError:
            return
        for name in subs:
            path = os.path.join(folder, name)
            sub = entry + "\\" + name if entry else name
            dat = sq.ci_child(path, "ROMData.dat")
            games, systems = sq.list_systems(dat, emus) if dat else (0, [])
            self.items[sub] = {"level": sub.count("\\") + 1, "games": games, "systems": systems,
                               "system": systems[0][0] if systems else "",
                               "system_chosen": False, "ticked": False, "info": None, "history": "",
                               "history_chosen": False, "new": "", "result": None}
            self.tree.insert(parent, "end", iid=sub, text=name)
            self.add_folder(sub, path, sub, emus)

    def read_selection(self):
        """{list: decisions} of multi_scan.json, or None if there is none."""
        try:
            with open(os.path.join(sq.SCRIPTDIR, SELECTION_FILE), "r", encoding="utf-8") as f:
                data = json.load(f)
            return data if isinstance(data, dict) else None
        except (OSError, ValueError):
            return None

    def save_selection(self):
        if not self.loaded:
            return
        data = {}
        for entry, it in self.items.items():
            row = {"ticked": it["ticked"]}
            if it["system_chosen"]:
                row["system"] = it["system"]
            if it["history_chosen"]:
                row["history"] = it["history"]
            if it["new"]:
                row["new"] = it["new"]
            if it["ticked"] or len(row) > 1:
                data[entry] = row
        try:
            with open(os.path.join(sq.SCRIPTDIR, SELECTION_FILE), "w", encoding="utf-8") as f:
                json.dump(data, f, ensure_ascii=False, indent=1)
        except OSError as e:
            self.log("%s could not be saved: %s" % (SELECTION_FILE, e))

    # --- ticks ---

    def below(self, entry):
        result = []
        for child in self.tree.get_children(entry):
            result += [child] + self.below(child)
        return result

    def toggle(self, entries):
        if self.busy():
            return
        value = None
        for entry in entries:
            lists = [entry] if self.items[entry]["games"] else []
            if self.recursive_var.get():
                lists += [e for e in self.below(entry) if self.items[e]["games"]]
            if not lists:
                continue
            if value is None:
                value = not (self.items[entry]["ticked"] if self.items[entry]["games"]
                             else all(self.items[e]["ticked"] for e in lists))
            for e in lists:
                self.items[e]["ticked"] = value
        self.analyse_missing()

    def clicked(self, event):
        entry = self.tree.identify_row(event.y)
        if entry and self.tree.identify_column(event.x) == "#1":
            self.toggle([entry])

    def space_pressed(self, event):
        self.toggle(self.tree.selection())
        return "break"

    def tick_level(self):
        level = self.level_var.get()
        for item in self.items.values():
            item["ticked"] = bool(item["games"]) and level in ("All", str(item["level"]))
        self.analyse_missing()

    def untick_all(self):
        for item in self.items.values():
            item["ticked"] = False
        self.analyse_missing()

    def ticked(self):
        return [e for e, it in self.items.items() if it["ticked"]]

    # --- analysis (one list after the other, the window stays usable) ---

    def analyse_missing(self):
        """Analyses the ticked lists that were not analysed yet."""
        start = not self.pending
        self.pending = [e for e in self.ticked() if self.items[e]["info"] is None and self.items[e]["system"]]
        self.show_all()
        if start and self.pending:
            self.app.root.after(1, self.analyse_next)

    def analyse_next(self):
        if self.pending:
            entry = self.pending.pop(0)
            self.analyse(entry)
            self.show_item(entry)
        if self.pending:
            self.progress.configure(text="Checking the lists: %d to go" % len(self.pending))
            self.app.root.after(1, self.analyse_next)
        else:
            self.progress.configure(text="")
            self.show_selected()
            self.app.update_buttons()

    def analyse(self, entry):
        item = self.items[entry]
        info = sq.analyse_entry(self.ctx, entry, item["system"])
        info["work"] = item["work"]
        item["info"] = info
        if item["new"] and sq.history_file(item["new"]):       # created in the meantime
            item["history"], item["history_chosen"], item["new"] = item["new"], True, ""
        if not item["history_chosen"]:
            item["history"] = "" if info["error"] else (info["history_dir"] or "")

    def analyse_again(self, entries=None):
        for entry in (entries if entries is not None else self.items):
            self.items[entry]["info"] = None
        self.analyse_missing()

    def status(self, entry):
        """(text, tag): tag 'open' = has to be settled before scraping, 'check' = please look."""
        item = self.items[entry]
        if item["result"]:
            return item["result"]
        if not item["ticked"]:
            return "", "off"
        if not item["system"]:
            return "no system - please choose it below", "open"
        if len(item["systems"]) > 1 and not item["system_chosen"]:
            return "several systems: %s - please confirm one" % ", ".join(
                "%s (%d)" % s for s in item["systems"]), "open"
        info = item["info"]
        if info is None:
            return "...", "off"
        if info["error"]:
            return info["error"], "open"
        if not item["history"] and not item["new"]:
            if info["history_kind"] == "ambiguous":
                return "several history folders - please choose", "open"
            return "no history folder - choose one or create a new one", "open"
        if self.app.source_var.get() == "xml" and not self.app.has_local(info):
            return "no local data - other source, or untick it", "open"
        if item["new"]:
            return "new history folder", "check"
        if info["history_kind"] == "similar" and not item["history_chosen"]:
            return "history folder to check - found by system and set", "check"
        return "ready", ""

    # --- showing ---

    def show_item(self, entry):
        item = self.items[entry]
        text, tag = self.status(entry)
        history = os.path.basename(item["history"])
        if item["new"]:
            history = "new: " + os.path.basename(item["new"])
        self.tree.item(entry, tags=(tag,) if tag else (), values=(
            (TICKED if item["ticked"] else UNTICKED) if item["games"] else "",
            item["games"] or "", item["system"], history if item["ticked"] else "",
            text.split(" - ")[0]))               # the rest is shown for the selected list

    def show_all(self):
        for entry in self.items:
            self.show_item(entry)
        self.show_selected()
        self.update_buttons()

    def selected(self):
        return [e for e in self.tree.selection() if self.items[e]["ticked"]]

    def show_selected(self):
        entries = self.selected()
        one = self.items[entries[0]] if len(entries) == 1 else None
        info = one["info"] if one else None
        ok = bool(info and not info["error"])
        free = not self.busy()
        self.system_var.set(one["system"] if one else "")
        names = [s for s, _n in one["systems"]] if one else []
        self.system_combo["values"] = names + [s for s in self.ctx.systems if s not in names]
        self.history_var.set(one["history"] if one else "")
        self.history_combo["values"] = info["history_candidates"] if ok else []
        self.new_var.set(bool(entries) and all(self.items[e]["new"] for e in entries))
        if not entries:
            text = "Select a ticked list (or several with Ctrl / Shift)."
        elif not one:
            text = "%d lists selected. A new history folder is created for those that have none." % len(entries)
        else:
            text = "%s:  %s" % (entries[0], self.status(entries[0])[0])
        self.note.configure(text=text)
        new = "Create a new history folder"
        if ok:
            new += ":  " + os.path.basename(one["new"] or info["history_new"])
        self.new_check.configure(text=new)

        def state(widget, on, normal="normal"):
            widget.configure(state=normal if on and free else "disabled")
        state(self.system_combo, one, "readonly")
        state(self.system_button, one)
        state(self.history_combo, ok, "readonly")
        state(self.choose_button, ok)
        state(self.new_check, entries)
        state(self.rename_button, ok and one["new"])

    def update_buttons(self):
        """Called by the window whenever something changes."""
        if not self.loaded:
            return
        ticked = self.ticked()
        n_open = sum(1 for e in ticked if self.status(e)[1] == "open")
        self.count_label.configure(
            text="%d lists ticked, %d games%s" % (len(ticked), sum(self.items[e]["games"] for e in ticked),
                                                  ", %d open" % n_open if n_open else ""),
            foreground=RED if n_open else GREY)
        free = "normal" if not self.busy() else "disabled"
        for b in (self.level_button, self.none_button):
            b.configure(state=free)
        self.scrape_button.configure(state=free if ticked and not self.pending else "disabled")
        self.copy_button.configure(state=free if self.finished else "disabled")
        self.stop_button.configure(state="normal" if self.running else "disabled")

    def busy(self):
        return self.running or self.app.proc is not None or self.app.waiting_qp

    # --- decisions ---

    def changed(self, entries):
        for e in entries:
            self.items[e]["result"] = None
            self.show_item(e)
        self.show_selected()
        self.update_buttons()

    def use_system(self):
        entries = self.selected()
        if len(entries) != 1 or not self.system_var.get():
            return
        item = self.items[entries[0]]
        if item["system"] != self.system_var.get():        # the other system has other folders
            item.update(history="", history_chosen=False, new="")
        item.update(system=self.system_var.get(), system_chosen=True, info=None, result=None)
        self.analyse_missing()

    def use_history(self, folder):
        entries = self.selected()
        if len(entries) == 1 and folder:
            self.items[entries[0]].update(history=folder, history_chosen=True, new="")
            self.changed(entries)

    def choose_history(self):
        folder = filedialog.askdirectory(parent=self.app.root, initialdir=self.history_var.get() or self.ctx.hroot,
                                         title="Choose the history folder (with History.dat)")
        if folder:
            self.use_history(os.path.normpath(folder))

    def new_changed(self):
        entries = self.selected()
        for e in entries:
            item = self.items[e]
            info = item["info"]
            if not info or info["error"]:
                continue
            if not self.new_var.get():
                item["new"] = ""
                if not item["history_chosen"]:
                    item["history"] = info["history_dir"] or ""
            elif len(entries) == 1 or not item["history"]:
                item.update(new=info["history_new"], history="", history_chosen=False)
        self.changed(entries)

    def rename_new(self):
        entries = self.selected()
        if len(entries) != 1 or not self.items[entries[0]]["new"]:
            return
        name = simpledialog.askstring(self.app.title, "Name of the new history folder (below %s):" % self.ctx.hroot,
                                      initialvalue=os.path.basename(self.items[entries[0]]["new"]),
                                      parent=self.app.root)
        if name and name.strip():
            folder = os.path.join(self.ctx.hroot, sq.safe_name(name.strip()))
            if sq.history_file(folder):
                self.use_history(folder)           # exists already: use it
            else:
                self.items[entries[0]]["new"] = folder
                self.changed(entries)

    # --- scraping ---

    def scrape(self):
        app = self.app
        entries = self.ticked()
        for e in entries:
            self.items[e]["result"] = None
        self.show_all()
        still_open = [e for e in entries if self.status(e)[1] == "open"]
        if still_open:
            self.tree.selection_set(still_open[0])
            self.tree.see(still_open[0])
            messagebox.showinfo(app.title, "%d ticked lists are still open (red).\n\nChoose the history folder or "
                                "the system below the tree, or untick the list. The first one is selected now."
                                % len(still_open), parent=app.root)
            return
        if app.source_var.get() != "xml" and not app.has_developer_login():
            return
        old = [e for e in entries if self.has_old_results(e)]
        if (old or self.finished) and not messagebox.askyesno(
                app.title, "%d work folders have results that were not copied back.\n\nDiscard them and "
                "scrape again? (The old files are kept in _before_<time>.)"
                % len(set(old) | set(self.finished)), parent=app.root):
            return
        self.save_selection()
        self.queue, self.finished, self.histories = entries, [], {}
        self.total = len(entries)
        self.failed = 0
        self.running, self.stopping, self.ss_stopped = True, False, False
        self.show_selected()
        app.update_buttons()
        self.next_list()

    def has_old_results(self, entry):
        state = sq.read_work_state(self.items[entry]["work"])
        return bool(state and state.get("entry", "").lower() == entry.lower()
                    and sq.has_results(self.items[entry]["work"], state))

    def next_list(self):
        if self.stopping or not self.queue:
            self.end_run()
            return
        self.current = entry = self.queue.pop(0)
        item, app = self.items[entry], self.app
        self.progress.configure(text="List %d of %d" % (self.total - len(self.queue), self.total))
        self.log("\n=== %s" % entry)
        item["result"] = ("scraping ...", "check")
        self.show_item(entry)
        self.tree.see(entry)
        app.root.update_idletasks()
        info, work = item["info"], item["work"]
        source = app.source_var.get()
        if item["new"]:
            info["history_new"] = item["new"]
        try:
            for z in sq.create_work_folder(self.ctx, info, item["history"] or None, "merge", source, app.login()):
                self.log("  " + z)
            history = os.path.join(work, "History.dat")
            before = self.histories.get(self.history_key(item))
            if before:                             # shared history folder: go on with it
                shutil.copy2(os.path.join(before, "History.dat"), history)
            item["history_before"] = sq.history_texts(history)
            script = os.path.join(work, sq.TEMPLATE)
            with open(script, "rb") as f:
                text = f.read().decode("utf-8", errors="surrogateescape")
            text, _notes = sq.adjust_template(text, source, info["ss_id"], "merge", app.login(),
                                              app.only_new_var.get(), False, app.local_sources())
            with open(script, "wb") as f:
                f.write(text.encode("utf-8", errors="surrogateescape"))
            app.start_script(script, work)
        except OSError as e:
            self.log("ERROR: %s" % e)
            self.list_done(1)

    @staticmethod
    def history_key(item):
        return os.path.normcase(os.path.normpath(item["history"] or item["new"]))

    def output(self, line):
        self.log(line)
        if SS_STOPPED in line:
            self.ss_stopped = True

    def list_done(self, code):
        entry, item = self.current, self.items[self.current]
        if code == 0:
            work = item["work"]
            r = sq.compare_results(work)
            new, changed, _ = sq.history_difference(item.pop("history_before"),
                                                    sq.history_texts(os.path.join(work, "History.dat")))
            text = "%d lines, history: %d changed, %d new" % (r["rom_changed"], changed, new)
            item["result"] = (text, "done")
            if self.ss_stopped:
                item["result"] = ("incomplete (ScreenScraper stopped): " + text, "check")
            self.finished.append(entry)
            if r["hist_exists"]:
                self.histories[self.history_key(item)] = work
        else:
            item["result"] = ("stopped" if self.stopping else "failed - see the log below", "open")
            self.failed += 1
        self.show_item(entry)
        if self.ss_stopped:                        # daily limit / login: the next lists would stop too
            self.stopping = True
        self.app.root.after(1, self.next_list)

    def stop(self):
        if self.running:
            self.stopping = True
            self.app.stop_scrape()

    def end_run(self):
        self.running, self.current = False, None
        text = "%d of %d lists scraped" % (len(self.finished), self.total)
        if self.failed:
            text += ", %d failed or stopped" % self.failed
        if self.queue:
            text += ", %d not started" % len(self.queue)
        if self.ss_stopped:
            text += " - ScreenScraper refused further queries (see the log)"
        self.queue = []
        self.progress.configure(text=text)
        self.log("\n=== %s. Nothing is in QuickPlay yet - copy the results back." % text)
        self.show_selected()
        self.app.refresh_work()
        self.app.update_buttons()

    # --- copying back ---

    def copy_back(self):
        if not messagebox.askyesno(self.app.title, "Copy the results of %d lists back to QuickPlay?\n\n"
                                   "If QuickPlay is running, it is closed first and started again afterwards. "
                                   "The files in QuickPlay are backed up to Backup_<time> in each work folder "
                                   "first." % len(self.finished), parent=self.app.root):
            return
        self.app.close_qp_and(self.do_copy_back)

    def do_copy_back(self, restart_exe):
        copied, new, errors = [], [], []
        for entry in self.finished:
            item = self.items[entry]
            try:
                self.log("\n=== Copy back: %s" % entry)
                for z in sq.copy_back(item["work"]):
                    self.log("  " + z)
            except (RuntimeError, OSError) as e:
                errors.append("%s: %s" % (entry, e))
                self.log("  ERROR: %s" % e)
                continue
            copied.append(entry)
            item["result"] = ("copied back", "done")
            if item["new"] and item["new"] not in new:
                new.append(item["new"])
        self.finished = [e for e in self.finished if e not in copied]
        self.app.restart_qp(restart_exe)
        self.analyse_again(copied)
        self.save_selection()
        self.app.refresh_work()
        self.app.update_buttons()
        text = "%d lists copied back." % len(copied)
        if new:
            text += ("\n\nNew history folders - assign them once to their system in QuickPlay:\n"
                     + "\n".join(os.path.basename(f) for f in new[:15]))
            if len(new) > 15:
                text += "\n... (%d more, see the log)" % (len(new) - 15)
        if errors:
            text += "\n\nNot copied (try again):\n" + "\n".join(errors[:5])
        self.log("\n" + text)
        (messagebox.showwarning if errors else messagebox.showinfo)(self.app.title, text, parent=self.app.root)
