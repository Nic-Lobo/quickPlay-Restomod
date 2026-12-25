#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
oneclick_qp_es.py - tool "1 Click QP to ES": sets up QuickPlay from an ES-DE installation

Everything that is done by hand otherwise, with the same rules as in QuickPlay:
  Emulator Finder       RetroArch of the ES-DE folder with the entries of EFind\\*.ini
  Multi-Directory Scan  one list for each ROM folder, named after its system
  Media Folders         the folder names of the other frontend
  Media Panel Options   tabs of mediapanel_template.ini, filled like "Populate"
  Infoscraper QP        game info and History.dat from the gamelist.xml (local files only)

QuickPlay starts from scratch: data, dats and history are moved to backup\\OneClick_<time>,
the new dats files are the defaults inside QP.exe. If something fails, the old folders are put
back. ES-DE is only read.

Paths: ESDir in tools\\paths.ini. See README.txt.
"""

import collections
import datetime
import functools
import os
import queue
import re
import shutil
import struct
import subprocess
import sys
import threading
import time

SCRIPTDIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(SCRIPTDIR), "Infoscraper_QP"))
import infoscraper_qp as sq                                              # noqa: E402

TITLE = "1 Click QP to ES"
TEMPLATE = os.path.join(SCRIPTDIR, "mediapanel_template.ini")
WORKDIR = os.path.join(SCRIPTDIR, "work")
ENC = "cp1252"
SEP = "\xac"                                       # field separator of ROMData.dat
ROOT_LIST = "quickplay"                            # data\quickplay
ROMDATA_HEADER = "ROM DataFile Version : 1.1"
ARCHIVES = ["*.zip", "*.rar", "*.ace", "*.7z"]     # as SupportedFileExtsForFind in QuickPlay
IMAGE_EXTS = (".png", ".gif", ".jpg", ".jpeg", ".jpe", ".jif", ".jfif", ".bmp", ".dib", ".rle",
              ".tiff", ".wmf", ".zip")
RETROARCH = "retroarch.exe"
VIDEOS = "%VIDEOS%"                                # in the template: the video folder of the system
# files in dats made by the tool: name -> resource in QP.exe (src\Defaults Resource\defaults.rc);
# QuickPlay makes the others at its next start
DEFAULTS = {"systems.dat": "SYSTEMS_TXT", "SystemAliases.ini": "ALIASES_TXT",
            "SystemFileExts.ini": "SYSFILEEXT_TXT", "system_mapping.csv": "MAPPING_TXT",
            "Emulators.ini": "EMULATORS_TXT", "MediaPanelCfg.ini": "MEDIA_TXT",
            "MediaFolders.ini": "MEDIAFOLDERS_TXT"}


class ToolError(Exception):
    """A problem with a message for the user."""


# ------------------------------------------------------------------ files
def read_text(path):
    with open(path, "rb") as f:
        return f.read().decode(ENC, errors="replace")


def write_text(path, text):
    with open(path, "wb") as f:
        f.write(text.encode(ENC, errors="replace"))


def read_ini(path):
    """{section: {key: value}} in the order of the file (names as written)."""
    sections, current = collections.OrderedDict(), None
    for z in read_text(path).splitlines():
        z = z.strip()
        if not z or z.startswith(";"):
            continue
        if z.startswith("[") and z.endswith("]"):
            current = sections.setdefault(z[1:-1], collections.OrderedDict())
        elif "=" in z and current is not None:
            k, v = z.split("=", 1)
            current.setdefault(k.strip(), v.strip())
    return sections


def lower_keys(section):
    return {k.lower(): v for k, v in section.items()}


def compare_names(a, b):
    """Order of names as in QuickPlay (Windows, without upper/lower case)."""
    if os.name == "nt":
        import ctypes
        return ctypes.windll.kernel32.lstrcmpiW(ctypes.c_wchar_p(a), ctypes.c_wchar_p(b))
    a, b = a.lower(), b.lower()
    return (a > b) - (a < b)


by_name = functools.cmp_to_key(compare_names)


def exe_resources(exe):
    """{name: bytes} of the resources of type TEXT in a Windows program."""
    with open(exe, "rb") as f:
        b = f.read()
    pe = struct.unpack_from("<I", b, 0x3C)[0]
    if b[:2] != b"MZ" or b[pe:pe + 4] != b"PE\0\0":
        raise ToolError("Not a Windows program: " + exe)
    count, opt_size = struct.unpack_from("<H12xH", b, pe + 6)
    opt = pe + 24
    dirs = opt + (112 if struct.unpack_from("<H", b, opt)[0] == 0x20B else 96)
    rsrc_rva = struct.unpack_from("<I", b, dirs + 2 * 8)[0]
    parts = [struct.unpack_from("<4I", b, opt + opt_size + 40 * i + 8) for i in range(count)]

    def offset(rva):
        for vsize, start, size, raw in parts:
            if start <= rva < start + max(vsize, size):
                return rva - start + raw
        raise ToolError("The resources of %s cannot be read." % exe)

    base = offset(rsrc_rva)

    def entries(pos):
        named, ids = struct.unpack_from("<HH", b, base + pos + 12)
        for i in range(named + ids):
            name, target = struct.unpack_from("<II", b, base + pos + 16 + 8 * i)
            if name & 0x80000000:
                p = base + (name & 0x7FFFFFFF)
                n = struct.unpack_from("<H", b, p)[0]
                name = b[p + 2:p + 2 + 2 * n].decode("utf-16-le").upper()
            yield name, target & 0x7FFFFFFF

    found = {}
    for kind, names in entries(0):
        if kind != "TEXT":
            continue
        for name, languages in entries(names):
            _lang, leaf = next(entries(languages))
            rva, size = struct.unpack_from("<II", b, base + leaf)
            p = offset(rva)
            found[name] = b[p:p + size]
    return found


# ------------------------------------------------------------------ what is there
class Setup:
    """Finds everything (changes nothing in QuickPlay and ES-DE)."""

    def __init__(self, qp="", es="", retroarch=""):
        self.qp = qp or os.path.dirname(os.path.dirname(SCRIPTDIR))
        self.exe = os.path.join(self.qp, "QP.exe")
        if not os.path.isfile(self.exe):
            raise ToolError("QP.exe not found in %s\n\nThe tool has to be in "
                            "<QuickPlay>\\tools\\OneClick_QP_ES." % self.qp)
        self.es = es or sq.read_paths().get("esdir", "")
        if not self.es or not os.path.isdir(self.es):
            raise ToolError("ES-DE folder not found: %s\n\nPlease set ESDir= in tools\\paths.ini."
                            % (self.es or "(empty)"))
        self.roms, self.media = self.es_folders()
        if not os.path.isdir(self.roms):
            raise ToolError("ROM folder not found: " + self.roms)
        self.retroarch = retroarch or self.find_retroarch()
        self.fresh = os.path.join(WORKDIR, "fresh")          # fresh\dats: the new dats files
        self.make_defaults()
        self.read_defaults()
        self.lists, self.notes = [], []
        self.find_lists()

    def es_folders(self):
        """ROM and media folder: es_settings.xml, else the usual ones."""
        roms = os.path.join(self.es, "ROMs")
        media = os.path.join(self.es, "ES-DE", "downloaded_media")
        try:
            with open(os.path.join(self.es, "ES-DE", "settings", "es_settings.xml"), "r",
                      encoding="utf-8", errors="replace") as f:
                x = f.read()
        except OSError:
            return roms, media

        def setting(name, default):
            m = re.search(r'name="%s"\s+value="([^"]+)"' % name, x)
            if not m:
                return default
            return os.path.normpath(m.group(1).replace("%ESPATH%", self.es))
        return setting("ROMDirectory", roms), setting("MediaDirectory", media)

    def find_retroarch(self):
        """retroarch.exe in <ES-DE>\\Emulators or one of its folders, or ''."""
        base = os.path.join(self.es, "Emulators")
        for folder in [base] + [os.path.join(base, d) for d in sorted(list_dir(base))]:
            p = sq.ci_child(folder, RETROARCH)
            if p:
                return p
        return ""

    def make_defaults(self):
        res = exe_resources(self.exe)
        dats = os.path.join(self.fresh, "dats")
        shutil.rmtree(self.fresh, ignore_errors=True)
        os.makedirs(dats)
        for name, key in DEFAULTS.items():
            if key not in res:
                raise ToolError("%s is not in this QP.exe - a newer QuickPlay is needed." % name)
            with open(os.path.join(dats, name), "wb") as f:
                f.write(res[key])

    def read_defaults(self):
        dats = os.path.join(self.fresh, "dats")
        sq.QPDIR = self.fresh                                # the table of the new dats folder
        self.systems = sq.read_systems(self.fresh)
        self.mapping, _path = sq.read_mapping()
        self.aliases = sq.read_aliases(self.fresh)
        self.exts = read_ini(os.path.join(dats, "SystemFileExts.ini"))
        self.emulators = self.find_emulators()

    # --- Emulator Finder ---

    def find_emulators(self):
        """The RetroArch entries of EFind that "Select recommended" ticks: the recommended ones,
        and all of the systems that have no recommended one."""
        found = []
        efind = os.path.join(self.qp, "EFind")
        for file in sorted(list_dir(efind), key=str.lower):
            if not file.lower().endswith(".ini") or file.lower().startswith("mess_"):
                continue                                     # Mess_*.ini: one entry per MAME device
            for name, section in read_ini(os.path.join(efind, file)).items():
                e = lower_keys(section)
                if e.get("exe name", "").lower() != RETROARCH:
                    continue
                e["recommended"] = e.get("recommended", "0") == "1"
                # QuickPlay adds the type of the program to the names of arcade emulators
                e["name"] = name + " Win32" if e.get("system", "").lower() == "arcade" else name
                found.append(e)
        good = {e["system"].lower() for e in found if e["recommended"]}
        found = [e for e in found if e["recommended"] or e.get("system", "").lower() not in good]
        return sorted(found, key=lambda e: by_name(e["name"]))

    def pick_emulator(self, system):
        """As PickEmulator in QuickPlay: the recommended one, else the first."""
        found = [e for e in self.emulators if e.get("system", "").lower() == system.lower()]
        return next((e for e in found if e["recommended"]), found[0] if found else None)

    def missing_core(self, emulator):
        """File name of the core if it is not installed, else ''."""
        m = re.search(r"([\w-]+_libretro\.dll)", emulator.get("param", ""))
        if not m or not self.retroarch:
            return ""
        core = os.path.join(os.path.dirname(self.retroarch), "cores", m.group(1))
        return "" if os.path.isfile(core) else m.group(1)

    # --- Multi-Directory Scan ---

    def extensions(self, system):
        """File filter of a system (FileExtsForSystem), without a system: all known extensions."""
        if system in self.exts:
            section = self.exts[system]
            first = ARCHIVES if section.get("addCompression", "1") != "0" else []
            return first + [v for k, v in section.items() if k.lower() != "addcompression"]
        known = {}
        for section in self.exts.values():
            for k, v in section.items():
                if k.lower() != "addcompression" and v:
                    known.setdefault(v.lower(), v)
        return ARCHIVES + sorted(known.values(), key=by_name)

    def rom_files(self, folder, filters):
        exts = {f[1:].lower() for f in filters}
        return sorted((f.name for f in os.scandir(folder)
                       if f.is_file() and os.path.splitext(f.name)[1].lower() in exts
                       and os.path.splitext(f.name)[1]), key=by_name)

    def find_lists(self):
        used = set()
        for name in sorted((d.name for d in os.scandir(self.roms) if d.is_dir()), key=by_name):
            folder = os.path.join(self.roms, name)
            system = sq.detect_system(name, self.systems, self.mapping, self.aliases)
            filters = self.extensions(system)
            files = self.rom_files(folder, filters)
            below = [d.name for d in os.scandir(folder) if d.is_dir()
                     and self.rom_files(d.path, filters)]
            if below:
                self.notes.append("%s: %d subfolders with ROMs are not scanned" % (name, len(below)))
            if not files:
                continue
            if not system:
                self.notes.append("%s: %d files, but no QuickPlay system found - skipped" % (name, len(files)))
                continue
            # "Name folders after their system"; the second folder of a system gets a number
            base = title = re.sub(r'[\\/:*?"<>|]', "-", system)
            n = 2
            while title.lower() in used:
                title = "%s (%d)" % (base, n)
                n += 1
            used.add(title.lower())
            emulator = self.pick_emulator(system)
            core = self.missing_core(emulator) if emulator else ""
            self.lists.append({"folder": name, "path": folder, "system": system, "title": title,
                               "files": files, "filters": filters,
                               "emulator": emulator["name"] if emulator else "",
                               "problem": "no RetroArch emulator for this system" if not emulator
                               else ("core not installed: " + core if core else ""),
                               "gamelist": sq.find_gamelist(self.es, name)[0]})


def list_dir(folder):
    try:
        return os.listdir(folder)
    except OSError:
        return []


# ------------------------------------------------------------------ media panel
def split_tab(value):
    """A tab of MediaPanelCfg.ini (TJMediaTab.SaveToStream): caption, 5 switches (enabled, MAME
    parent, search type, tab type, search in ROM path), paths, the rest (options and font)."""
    b = bytes.fromhex(value)
    version, size = struct.unpack_from("<ii", b, 0)
    if version != 1:
        raise ToolError("Unknown version of a tab in MediaPanelCfg.ini: %d" % version)
    p = 8 + size
    caption = b[8:p].decode(ENC)
    switches = b[p:p + 5]
    size = struct.unpack_from("<i", b, p + 5)[0]
    paths = b[p + 9:p + 9 + size].decode(ENC)
    return caption, switches, paths.splitlines(), b[p + 9 + size:]


def join_tab(caption, switches, paths, rest):
    c = caption.encode(ENC, errors="replace")
    p = "".join(x + "\r\n" for x in paths).encode(ENC, errors="replace")
    return (struct.pack("<ii", 1, len(c)) + c + switches + struct.pack("<i", len(p)) + p + rest).hex().upper()


def has_images(folder):
    return any(f.is_file() and f.name.lower().endswith(IMAGE_EXTS) for f in os.scandir(folder))


def media_panel(setup, folders_ini, histories):
    """Text of the new MediaPanelCfg.ini: the template for every system, with the folders that
    exist (as "Populate"). histories: {system: [history folders]}."""
    template = read_ini(TEMPLATE)
    names = folders_ini["CurrentMediaFolders"]
    tab_folders = {}
    for kind, tab in folders_ini["PopulateMediaTabs"].items():
        if tab and names.get(kind):
            tab_folders.setdefault(tab.lower(), []).append(names[kind])
    panel = folders_ini["PopulateAllFolders"]
    tab_folders[panel["Tab"].lower()] = [names[k.strip()] for k in panel["Types"].split(";")
                                         if names.get(k.strip())]
    cfg = template["System-CFG"]
    info_tabs = {v.lower() for k, v in cfg.items() if k.startswith("InfoTab")}
    out = ["[MediaSettings]"] + ["%s=%s" % x for x in template["MediaSettings"].items()] + [""]
    for system in setup.systems:
        folders = [x["folder"] for x in setup.lists if x["system"] == system]
        if setup.mapping.get(system) and setup.mapping[system] not in folders:
            folders.append(setup.mapping[system])
        bases = [os.path.join(setup.media, f) for f in folders if os.path.isdir(os.path.join(setup.media, f))]

        def existing(sub):
            return [p for p in (os.path.join(b, sub) for b in bases) if sub and os.path.isdir(p)]
        image = os.path.join(setup.qp, "images", "SysImages", system.replace("/", "_") + ".png")
        out += ["[%s-CFG]" % system, "SysImage=" + (image if os.path.isfile(image) else "")]
        for k, v in cfg.items():
            if v == VIDEOS:
                v = "|".join(existing(names.get("Videos", "")))
                if not v:
                    continue
            out.append("%s=%s" % (k, v))
        out += ["", "[%s-TABS]" % system]
        for k, v in template["System-TABS"].items():
            caption, switches, _paths, rest = split_tab(v)
            if caption.lower() in info_tabs:
                paths = histories.get(system, [])
            else:
                paths = [p for sub in tab_folders.get(caption.lower(), []) for p in existing(sub)]
                if any(has_images(p) for p in paths):
                    switches = b"\x01" + switches[1:]
            line = join_tab(caption, switches, paths, rest)
            if split_tab(line) != (caption, switches, paths, rest):
                raise ToolError("MediaPanelCfg.ini: the paths of '%s' cannot be written." % system)
            out.append("%s=%s" % (k, line))
        out.append("")
    return "\r\n".join(out)


def use_frontend_names(path):
    """MediaFolders.ini: the folder names of the (first) other frontend as the current ones."""
    ini = read_ini(path)
    frontend = next(v for k, v in ini.items() if k.lower().startswith("frontend "))
    out, section = [], ""
    for z in read_text(path).split("\r\n"):
        if z.startswith("["):
            section = z.strip("[] ")
        key = z.split("=", 1)[0]
        if section == "CurrentMediaFolders" and "=" in z and not z.startswith(";") and key in frontend:
            z = "%s=%s" % (key, frontend[key])
        out.append(z)
    write_text(path, "\r\n".join(out))
    return read_ini(path)


# ------------------------------------------------------------------ writing
def write_emulators(setup, path):
    text = read_text(path).rstrip("\r\n") + "\r\n\r\n"
    count = len(read_ini(path)) - 1 + len(setup.emulators)   # without [QP Internal Data]
    text = re.sub(r"Total Records=\d+", "Total Records=%d" % count, text)
    folder = os.path.dirname(setup.retroarch)
    for e in setup.emulators:
        cfg = next((p for p in (os.path.join(folder, e.get("config name", "") + x) for x in (".cfg", ".ini"))
                    if os.path.isfile(p)), "")
        lines = ["[%s]" % e["name"], "Version=", "path=" + setup.retroarch, "cfg=" + cfg,
                 "system=" + e.get("system", ""), "HomePage=" + e.get("homepage", ""),
                 "PreLaunchCmd=", "PreLaunchWait=1", "AfterLaunchCmd=", "AfterLaunchWait=1",
                 "parameters=" + e.get("param", ""), "CmdLine=" + e.get("cmdline", "1"), "UseLaunchApp=0",
                 "ShellEx=" + e.get("shellex", "0"), "ShortExe=" + e.get("shortexe", "0"),
                 "DisScrSvr=" + e.get("disscrsvr", "0"), "DisWinKey=" + e.get("diswinkey", "0"),
                 "PwrScheme=Use General Power Scheme Setting", "Verify=" + e.get("verify", "0"),
                 "ExtractDest=3", "Priority=3", "ShowExeTab=0", "ExeImage=", "ShowAddInfo=0",
                 "Compression=" + e.get("compression", ""), "AddInfo=", "", ""]
        text += "\r\n".join(lines)
    write_text(path, text)


def write_list(folder, rom_dir, files, emulator, filters):
    """ROMData.dat and folders.ini (folder mirror) of a list, as the Multi-Directory Scan."""
    os.makedirs(folder, exist_ok=True)
    lines = [ROMDATA_HEADER]
    for name in files:
        fields = [os.path.splitext(name)[0], "", "", "", os.path.join(rom_dir, name), emulator,
                  "", "", "", "", "", "", "", "0", "0", "<IPS>", "</IPS>", "", "", ""]
        lines.append(SEP.join(fields))
    write_text(os.path.join(folder, "ROMData.dat"), "\r\n".join(lines) + "\r\n")
    mirror = "".join(f + "\r\n" for f in filters).encode(ENC, errors="replace").hex().upper()
    write_text(os.path.join(folder, "folders.ini"),
               "[Mirror]\r\nChkMirror=1\r\nTxtDir=%s\r\nCmbEmu=%s\r\nLstFilter=%s\r\n\r\n"
               % (rom_dir, emulator, mirror))


def python_for_console():
    p = os.path.join(os.path.dirname(sys.executable), "python.exe")
    return p if os.name == "nt" and os.path.isfile(p) else sys.executable


def scrape(ctx, item, log):
    """Infoscraper QP for one list, local files only. Returns the history folder or ''."""
    entry = ROOT_LIST + "\\" + item["title"]
    info = sq.analyse_entry(ctx, entry, item["system"])
    if info["error"]:
        raise ToolError("%s: %s" % (item["title"], info["error"]))
    info["gamelist"] = item["gamelist"]                      # of this folder, also for a second one
    if not (info["gamelist"] or info["launchbox"] or (info["lb_platform"] and info["lb_db"])):
        log("   no gamelist.xml - no game info")
        return ""
    info["work"] = work = os.path.join(WORKDIR, "scrape")
    shutil.rmtree(work, ignore_errors=True)
    sq.create_work_folder(ctx, info, info["history_dir"], "merge", "xml")
    # ES-DE writes <alternativeEmulator> before <gameList>: two root elements, no valid XML
    xml = os.path.join(work, "gamelist.xml")
    if os.path.isfile(xml):
        with open(xml, "rb") as f:
            text = f.read()
        os.chmod(xml, 0o666)                                 # the copy of a read-only file
        with open(xml, "wb") as f:
            f.write(re.sub(rb"\s*<alternativeEmulator>.*?</alternativeEmulator>", b"", text, flags=re.S))
    env = dict(os.environ, PYTHONUTF8="1", PYTHONIOENCODING="utf-8")
    r = subprocess.run([python_for_console(), os.path.join(work, sq.TEMPLATE)], cwd=work, env=env,
                       stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                       encoding="utf-8", errors="replace", creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    for z in r.stdout.splitlines():
        if z.startswith(("ROMData.dat", "History.dat")) or r.returncode:
            log("   " + z)
    if r.returncode:
        raise ToolError("%s: fill_quickplay.py failed (see the log)" % item["title"])
    sq.copy_back(work)
    return sq.read_work_state(work)["history_dir"]


def close_quickplay(qp, log):
    """Closes the QuickPlay of this folder (it writes its files when it closes)."""
    until = time.time() + 60
    if sq.qp_processes(qp):
        log("Closing QuickPlay ...")
        sq.close_windows_of([pid for pid, _exe in sq.qp_processes(qp)])
    while sq.qp_processes(qp):
        if time.time() > until:
            raise ToolError("QuickPlay did not close (maybe a question is open in it).\n"
                            "Close it yourself and try again. Nothing was changed.")
        time.sleep(0.5)
    if sq.qp_running():
        raise ToolError("Another QuickPlay is running. Please close it and try again. Nothing was changed.")


def create(setup, log):
    """Sets up QuickPlay. The old folders go to backup, and come back if something fails."""
    if not setup.retroarch:
        raise ToolError("retroarch.exe not found.")
    if not setup.lists:
        raise ToolError("No ROM folder with games found in " + setup.roms)
    close_quickplay(setup.qp, log)
    qp = setup.qp
    backup = os.path.join(qp, "backup", "OneClick_" + datetime.datetime.now().strftime("%Y%m%d_%H%M%S"))
    os.makedirs(backup)
    names = ("data", "dats", "history")
    absent = [n for n in names if not os.path.isdir(os.path.join(qp, n))]
    moved = []
    try:
        for name in names:
            if name not in absent:
                os.rename(os.path.join(qp, name), os.path.join(backup, name))
                moved.append(name)
        log("Old files: " + (", ".join(moved) + " moved to " + backup if moved else "none"))
        dats = os.path.join(qp, "dats")
        shutil.copytree(os.path.join(setup.fresh, "dats"), dats)
        os.makedirs(os.path.join(qp, "history"))
        write_emulators(setup, os.path.join(dats, "Emulators.ini"))
        log("Emulators: %d entries for %s" % (len(setup.emulators), setup.retroarch))
        folders_ini = use_frontend_names(os.path.join(dats, "MediaFolders.ini"))

        root = os.path.join(qp, "data", ROOT_LIST)
        filters = setup.extensions("")
        write_list(root, setup.roms, setup.rom_files(setup.roms, filters), "", filters)
        for x in setup.lists:
            write_list(os.path.join(root, x["title"]), x["path"], x["files"], x["emulator"], x["filters"])
        ctx = sq.Context(qp, setup.es)
        if ctx.problem:
            raise ToolError(ctx.problem)
        histories = {}
        for x in setup.lists:
            log("%s: %d games" % (x["title"], len(x["files"])))
            folder = scrape(ctx, x, log)
            if folder and folder not in histories.setdefault(x["system"], []):
                histories[x["system"]].append(folder)
        write_text(os.path.join(dats, "MediaPanelCfg.ini"), media_panel(setup, folders_ini, histories))
        log("Media panel: %d systems" % len(setup.systems))
    except BaseException:
        for name in moved + absent:                          # only what this run has made
            shutil.rmtree(os.path.join(qp, name), ignore_errors=True)
        for name in moved:
            os.rename(os.path.join(backup, name), os.path.join(qp, name))
        os.rmdir(backup)
        log("Failed - the old files were put back.")
        raise
    if not moved:
        os.rmdir(backup)
    shutil.rmtree(WORKDIR, ignore_errors=True)
    return backup if moved else ""


# ------------------------------------------------------------------ window
WARNING = """WARNING: This sets up QuickPlay from scratch.

ALL lists, game info (history), emulators, media panel settings and options of

%s

will be deleted and made new from

%s

A copy of the old files goes to the folder backup.

Continue?"""


class Window:

    def __init__(self, root):
        self.root = root
        self.setup = None
        self.busy = False
        self.messages = queue.Queue()
        self.log_lines = []
        root.title(TITLE)
        root.geometry("900x600")
        frame = ttk.Frame(root, padding=8)
        frame.pack(fill="both", expand=True)
        frame.columnconfigure(0, weight=1)
        frame.rowconfigure(1, weight=3)
        frame.rowconfigure(3, weight=2)
        self.head = ttk.Label(frame, justify="left")
        self.head.grid(row=0, column=0, sticky="w")
        cols = ("folder", "games", "emulator", "info", "note")
        self.tree = ttk.Treeview(frame, columns=cols, height=10)
        for c, title, width in (("#0", "New list", 190), ("folder", "ROM folder", 90), ("games", "Games", 55),
                                ("emulator", "Emulator", 270), ("info", "Game info", 80), ("note", "Note", 190)):
            self.tree.heading(c, text=title, anchor="w")
            self.tree.column(c, width=width, anchor="w")
        self.tree.tag_configure("problem", foreground="#b35c00")
        self.tree.grid(row=1, column=0, sticky="nsew", pady=6)
        buttons = ttk.Frame(frame)
        buttons.grid(row=2, column=0, sticky="w")
        self.button = ttk.Button(buttons, text="Create ...", command=self.ask, state="disabled")
        self.button.grid(row=0, column=0)
        ttk.Button(buttons, text="Close", command=self.close).grid(row=0, column=1, padx=6)
        self.text = tk.Text(frame, height=9, wrap="word", state="disabled")
        self.text.grid(row=3, column=0, sticky="nsew", pady=(6, 0))
        root.protocol("WM_DELETE_WINDOW", self.close)
        root.after(100, self.prepare)

    def log(self, text):
        self.log_lines.append(text)
        self.text.configure(state="normal")
        self.text.insert("end", text + "\n")
        self.text.see("end")
        self.text.configure(state="disabled")

    def close(self):
        if self.busy:
            messagebox.showinfo(TITLE, "Please wait until QuickPlay is set up.", parent=self.root)
            return
        self.root.destroy()

    def prepare(self):
        """The preview, then the warning."""
        try:
            s = Setup()
            if not s.retroarch:
                s = Setup(retroarch=os.path.normpath(filedialog.askopenfilename(
                    parent=self.root, title="Where is retroarch.exe?", filetypes=[(RETROARCH, RETROARCH)]) or ""))
                if not os.path.isfile(s.retroarch):
                    raise ToolError("retroarch.exe not found.")
        except (ToolError, OSError) as e:
            self.log(str(e))
            messagebox.showerror(TITLE, str(e), parent=self.root)
            return
        self.setup = s
        self.head.configure(text="QuickPlay:  %s\nES-DE:  %s\nRetroArch:  %s" % (s.qp, s.es, s.retroarch))
        for x in s.lists:
            self.tree.insert("", "end", text=x["title"], tags=("problem",) if x["problem"] else (), values=(
                x["folder"], len(x["files"]), x["emulator"], "gamelist" if x["gamelist"] else "-", x["problem"]))
        self.log("%d lists, %d games" % (len(s.lists), sum(len(x["files"]) for x in s.lists)))
        for x in s.lists:
            if x["problem"]:
                self.log("Note: %s: %s" % (x["title"], x["problem"]))
        for z in s.notes:
            self.log("Note: " + z)
        if not s.lists:
            messagebox.showinfo(TITLE, "No games found in " + s.roms, parent=self.root)
            return
        self.button.configure(state="normal")
        self.root.update_idletasks()
        self.ask()

    def ask(self):
        if not messagebox.askyesno(TITLE, WARNING % (self.setup.qp, self.setup.es), icon="warning",
                                   default="no", parent=self.root):
            self.log("Cancelled - nothing was changed.")
            return
        self.busy = True
        self.button.configure(state="disabled")
        threading.Thread(target=self.work, daemon=True).start()
        self.poll()

    def work(self):
        try:
            backup = create(self.setup, lambda z: self.messages.put(("line", z)))
            self.messages.put(("done", backup))
        except Exception as e:                               # shown in the window
            self.messages.put(("failed", str(e) or repr(e)))

    def poll(self):
        while not self.messages.empty():
            kind, value = self.messages.get()
            if kind == "line":
                self.log(value)
                continue
            self.busy = False
            self.log("Done." if kind == "done" else "ERROR: " + value)
            with open(os.path.join(SCRIPTDIR, "oneclick.log"), "w", encoding="utf-8") as f:
                f.write(datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S\n") + "\n".join(self.log_lines) + "\n")
            if kind == "failed":
                messagebox.showerror(TITLE, value, parent=self.root)
                return
            messagebox.showinfo(TITLE, "QuickPlay is set up: %d lists.%s\n\nQuickPlay is started now." % (
                len(self.setup.lists), "\n\nOld files: " + value if value else ""), parent=self.root)
            subprocess.Popen([self.setup.exe], cwd=self.setup.qp)
            self.root.destroy()
            return
        self.root.after(200, self.poll)


if __name__ == "__main__":
    import tkinter as tk
    from tkinter import filedialog, messagebox, ttk
    main_window = tk.Tk()
    Window(main_window)
    main_window.mainloop()
