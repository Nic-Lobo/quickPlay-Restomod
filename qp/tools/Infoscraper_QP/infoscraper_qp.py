#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
infoscraper_qp.py - prepares work folders for fill_quickplay.py

Reads the list systems_for_infoscraper.txt (if it is empty, systems_for_softlinks.txt
is used). For each entry (folder relative to <QP>\\data, e.g. "Console\\1990 - Philips CD-I")
a work folder is created next to this script with:

    fill_quickplay.py   copy of the template, adjusted (SS_SYSTEM_ID, SOURCE_MODE, HISTORY_MODE)
    gamelist.xml           from ES-DE (if there is one)
    ROMData.dat            copy from <QP>\\data\\<entry>
    History.dat            copy of the existing History.dat (only in "merge" mode)

Each work folder also gets a copy_back.bat. It copies the edited ROMData.dat to
<QP>\\data\\<entry> and the History.dat to the history folder
(<QP>\\history\\<set> <system>, e.g. "No-Intro Sega Genesis 32X"). Existing files are backed up first.

The default is a TEST RUN (changes nothing). With --run the folders and batch files are created.

Steps:
    1. enter the systems in systems_for_infoscraper.txt
    2. infoscraper_test.bat   -> check the log
    3. infoscraper_run.bat    -> the work folders are created
    4. start fill_quickplay.py in each work folder
    5. close QuickPlay, start copy_back.bat in the work folder

The window infoscraper_gui.py (QuickPlay tool "Infoscraper QP", infoscraper_tool.bat) uses the
functions of this script for one list: prepare, scrape, show the changes, copy back.

From QuickPlay (console, infoscraper_tool.bat with "%ROMDATA%"):
    --folder "<entry>"  only this one list instead of systems_for_infoscraper.txt
    --open              create the work folder (like --run) and then open it in Explorer;
                        continue by hand with fill_quickplay.py and copy_back.bat
"""
import argparse
import csv
import datetime
import json
import os
import re
import shutil
import sys

# =============================================================== SETTINGS
# Local paths are set in paths.ini in the tools root folder (the folder above this script):
#   [Paths]  ESDir=<ES-DE folder>   QPDir=<QuickPlay folder, only if it is not found automatically>
PATHS_FILE = "paths.ini"

LIST_SCRAPING = "systems_for_infoscraper.txt"
LIST_SOFTLINKS = "systems_for_softlinks.txt"     # fallback if the first list is empty
SYSTEM_TABLE = "system_mapping.csv"              # central table in the tools folder (all tools):
                                                 # QP system -> ES short name, ScreenScraper ID, LaunchBox platform
SSID_COLUMNS = ("QP_name", "ES_name", "SS_ID", "SS_name", "LB_platform", "Source")
MAPPING = "system_name_mapping.csv"              # older separate tables (only if the central one is missing)
SS_IDS = "ScreenScraper_IDs.csv"
TEMPLATE = "fill_quickplay.py"
SETTINGS_FILE = "infoscraper.ini"                   # login data + GUI settings (written by infoscraper_gui.py)
WORK_STATE = "_work.json"                        # what a work folder belongs to (for the GUI)
LAUNCHBOX_FILE = "launchbox.xml"                 # copy of the LaunchBox platform XML in the work folder
LAUNCHBOX_DB_FILE = "launchbox_db.json"          # year, players ... from the LaunchBox metadata database
LAUNCHBOX_DB = os.path.join("Metadata", "LaunchBox.Metadata.db")
# login values of infoscraper.ini -> variables in fill_quickplay.py
LOGIN_VARS = (("user", "SS_USER"), ("password", "SS_PASSWORD"),
              ("devid", "SS_DEVID"), ("devpassword", "SS_DEVPASSWORD"))

# short guide written at the end of _info.txt in each work folder
INFO_GUIDE = """
=====================================================================
HOW TO GO ON
=====================================================================
1. Start fill_quickplay.py (double-click or "python fill_quickplay.py").
   Source: the gamelist.xml of ES-DE, if it is in this folder, and/or
   ScreenScraper. SS_SYSTEM_ID, SOURCE_MODE and HISTORY_MODE at the top
   of the script are already set for this system (see above).
   For ScreenScraper the script needs your own login data
   (SS_USER / SS_PASSWORD, SS_DEVID / SS_DEVPASSWORD). Login data entered
   in the Infoscraper QP window (infoscraper.ini) are already filled in.
2. Check the result: ROMData.dat (company, year, genre, rating, players) and
   History.dat in this folder.
3. Close QuickPlay and start copy_back.bat. It copies ROMData.dat and
   History.dat to QuickPlay. Files in QuickPlay that differ are backed
   up to Backup_<time> in this folder first.
4. Start QuickPlay again.

Notes
- SSL certificate error: try another Python ("python" instead of "py -3"),
  older or very new versions have other certificate lists.
- ss_cache.json remembers the answers of ScreenScraper. A second run
  does not ask again for games that are already known.
- Undo: copy the files from Backup_<time> back to QuickPlay.
- _before_<time>: state of this folder before it was created again.
"""

# ==============================================================================

LATIN1 = "latin-1"
SEPARATOR = "\xac"          # QP field separator in ROMData.dat
SCRIPTDIR = os.path.dirname(os.path.abspath(__file__))
STAMP = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")

LOG = []
QPDIR = ""


def log(text="", *, show=True):
    LOG.append(text)
    if show:
        try:
            print(text)
        except UnicodeEncodeError:
            print(text.encode("ascii", "replace").decode("ascii"))


def save_log(mode):
    path = os.path.join(SCRIPTDIR, "infoscraper_%s_%s.log" % (STAMP, mode))
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(LOG) + "\n")
    return path


def stop(text, mode):
    log("\nCANCELLED: " + text)
    print("Log: " + save_log(mode))
    sys.exit(1)


# ------------------------------------------------------------------ helpers
def ci_child(folder, name):
    """Find a file/folder regardless of letter case."""
    try:
        for n in os.listdir(folder):
            if n.lower() == name.lower():
                return os.path.join(folder, n)
    except OSError:
        pass
    return None


def find_set(romdir):
    """Set name from the ROM path, as in create_softlinks.ps1 (plus Redump)."""
    if re.search(r"(?i)good", romdir) or re.search(r"(?i)(?<!non-)(?<!non_)(?<!non )merged", romdir):
        return "Good"
    if re.search(r"(?i)no[- ]?intro", romdir):
        return "No-Intro"
    if re.search(r"(?i)tosec", romdir):
        return "TOSEC"
    if re.search(r"(?i)redump", romdir):
        return "Redump"
    return ""


def split_parts(entry):
    return [t for t in re.split(r"[\\/]", entry) if t]


def safe_name(s):
    return re.sub(r'[<>:"/\\|?*]', "_", s).strip(" .") or "System"


def norm(s):
    return re.sub(r"[^a-z0-9]", "", s.lower())


def without_year(name):
    """'1990 - Philips CD-I' -> 'Philips CD-I', '1979-x AAE' -> 'AAE'."""
    return re.sub(r"^\s*\d{4}(?:\s*-\s*(?:\d{2,4}|x(?![A-Za-z])))?\s*(?:-\s*)?", "", name).strip()


def bat_text(s):
    """Make text safe for echo lines in a .bat."""
    s = s.replace("%", "%%")
    return re.sub(r"([\^&|<>()])", r"^\1", s)


def bat_path(p):
    return p.replace("%", "%%")


def ask(text, allowed, default, enter_ok=False):
    """Console question. Without a keyboard (e.g. Task Scheduler) the default is used."""
    if not sys.stdin or not sys.stdin.isatty():
        if default is None:
            return None                          # the caller decides (e.g. skip the system)
        log("  (no input possible - using '%s')" % default)
        return default
    while True:
        a = input(text).strip().lower()
        if not a:
            if default is not None:
                return default
            if enter_ok:
                return ""
            print("  Please enter: " + ", ".join(allowed))
            continue
        if a in allowed:
            return a
        print("  Please enter: " + ", ".join(allowed))


# ------------------------------------------------------------------ basics
def read_paths():
    """[Paths] from paths.ini in the tools root folder (or in the script folder) -> {key lower case: value}."""
    values = {}
    for folder in (os.path.dirname(SCRIPTDIR), SCRIPTDIR):
        p = ci_child(folder, PATHS_FILE)
        if not p:
            continue
        with open(p, "r", encoding="utf-8-sig", errors="replace") as f:
            for z in f:
                z = z.strip()
                if not z or z.startswith(";") or z.startswith("#") or z.startswith("["):
                    continue
                if "=" in z:
                    k, v = z.split("=", 1)
                    values[k.strip().lower()] = v.strip().rstrip("\\/")
        break
    return values


def find_qp(arg):
    if arg:
        return arg
    p = SCRIPTDIR
    for _ in range(6):
        dats = ci_child(p, "dats")
        if dats and ci_child(dats, "emulators.ini"):
            return p
        new = os.path.dirname(p)
        if new == p:
            break
        p = new
    return read_paths().get("qpdir", "")


def read_systems(qp):
    """System names of <QP>\\dats\\systems.dat (ANSI, one per line)."""
    p = os.path.join(ci_child(qp, "dats") or os.path.join(qp, "dats"), "systems.dat")
    try:
        with open(p, "r", encoding=LATIN1, errors="replace") as f:
            return [z.strip() for z in f if z.strip()]
    except OSError:
        return []


def read_emulators(ini):
    system_of = {}
    sec = None
    with open(ini, "r", encoding=LATIN1, errors="replace") as f:
        for z in f:
            z = z.rstrip("\r\n")
            m = re.match(r"^\s*\[(.+)\]\s*$", z)
            if m:
                sec = m.group(1)
                continue
            m = re.match(r"^\s*system\s*=\s*(.*?)\s*$", z, re.I)
            if sec and m:
                system_of[sec] = m.group(1)
    return system_of


def search_file(name):
    places = [SCRIPTDIR, os.path.join(os.path.dirname(SCRIPTDIR), "Softlinks_QP_ES"),
              os.path.join(QPDIR, "Softlinks_QP_ES")]
    for folder in places:
        p = ci_child(folder, name)
        if p:
            return p
    return None


def system_table():
    """Path of the central system_mapping.csv in the tools folder (or None)."""
    for folder in (os.path.dirname(SCRIPTDIR), SCRIPTDIR):
        p = ci_child(folder, SYSTEM_TABLE)
        if p:
            return p
    return None


def read_mapping():
    path = system_table() or search_file(MAPPING)
    es = {}
    if not path:
        return es, None
    with open(path, "r", encoding="utf-8-sig", newline="") as f:
        for z in csv.DictReader(f, delimiter=";"):
            e = (z.get("ES_name") or "").strip()
            if not e:
                continue
            new = (z.get("QP_name") or z.get("QP_neu") or "").strip()   # QP_neu: older column name
            old = (z.get("QP_alt") or "").strip()
            if new:
                es[new] = e
            if old:
                es.setdefault(old, e)
    return es, path


def read_ssids():
    """Central table -> {'qp': {QP name: id}, 'qpnorm': {norm(QP name): id}, 'es': {ES name: id},
    'name': {id: SS name}, 'all': [QP names], 'lb': {QP name: LaunchBox platform}, 'lbes': {ES name: platform}}."""
    path = ssid_table_path()
    ids = {"qp": {}, "qpnorm": {}, "es": {}, "name": {}, "all": [], "lb": {}, "lbes": {}}
    if not path or not os.path.isfile(path):
        return ids, None
    for z in read_ssid_rows(path):
        i = (z.get("SS_ID") or "").strip()
        q = (z.get("QP_name") or "").strip()
        lb = (z.get("LB_platform") or "").strip()
        if q:
            ids["all"].append(q)
            if lb:
                ids["lb"].setdefault(q, lb)
        if lb and (z.get("ES_name") or "").strip():
            ids["lbes"].setdefault((z.get("ES_name") or "").strip(), lb)
        if not i.isdigit():
            continue
        e = (z.get("ES_name") or "").strip()
        n = (z.get("SS_name") or z.get("Name") or "").strip()
        if n:
            ids["name"].setdefault(int(i), n)      # ScreenScraper name of the system
        if q:
            ids["qp"].setdefault(q, int(i))
            ids["qpnorm"].setdefault(norm(q), int(i))
        if e:
            ids["es"].setdefault(e, int(i))
    return ids, path


def ssid_table_path():
    """Table the IDs are read from / written to: the central one, else the old ScreenScraper_IDs.csv."""
    return system_table() or ci_child(SCRIPTDIR, SS_IDS) or os.path.join(os.path.dirname(SCRIPTDIR), SYSTEM_TABLE)


def read_ssid_rows(path=None):
    """All rows of the central table as dicts (for the editor of the GUI).
    'Name' of the old ScreenScraper_IDs.csv is returned as 'SS_name'."""
    path = path or ssid_table_path()
    if not path or not os.path.isfile(path):
        return []
    with open(path, "r", encoding="utf-8-sig", newline="") as f:
        lines = f.read().lstrip("\ufeff").splitlines()
    # the header line must be the first one; after sorting in Excel it can end up in the
    # middle of the file - then it is moved back to the top
    for i, z in enumerate(lines):
        first = z.lstrip("\ufeff").split(";", 1)[0].strip()
        if first in ("QP_name", "ES_name"):
            if i:
                lines.insert(0, lines.pop(i).lstrip("\ufeff"))
            break
    rows = [dict(z) for z in csv.DictReader(lines, delimiter=";")]
    for z in rows:
        if "SS_name" not in z and "Name" in z:
            z["SS_name"] = z.pop("Name")
    return rows


def write_ssid_rows(rows, path=None):
    """Writes the central table (UTF-8 with BOM, ';', CRLF like the delivered file)."""
    path = path or system_table() or os.path.join(os.path.dirname(SCRIPTDIR), SYSTEM_TABLE)
    with open(path, "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f, delimiter=";", lineterminator="\r\n")
        w.writerow(SSID_COLUMNS)
        for z in rows:
            w.writerow([(z.get(k) or "").strip() for k in SSID_COLUMNS])
    return path


def similar_system(qp_system, names):
    """A name of the table that is the QP name with the manufacturer in front,
    e.g. 'Action Max' -> 'Worlds of Wonder Action Max'. Only if the QP name itself is not in
    the table and exactly one name fits; letter case, spaces and punctuation do not matter."""
    n = norm(qp_system or "")
    if len(n) < 5 or any(norm(x) == n for x in names):
        return None
    hits = {x for x in names if x and norm(x).endswith(n)}
    return hits.pop() if len(hits) == 1 else None


def lookup_ssid(ssids, qp_system, es):
    """SS ID for a system: QP system name first (exact, then ignoring case/punctuation),
    then the ES short name. Returns (id, how, ScreenScraper name) - id 0 if unknown."""
    found, how = 0, ""
    if qp_system:
        if qp_system in ssids["qp"]:
            found, how = ssids["qp"][qp_system], "QP name"
        elif norm(qp_system) and norm(qp_system) in ssids["qpnorm"]:
            found, how = ssids["qpnorm"][norm(qp_system)], "QP name"
    if not found and es and es in ssids["es"]:
        found, how = ssids["es"][es], "ES name"
    if not found and qp_system:
        other = similar_system(qp_system, ssids.get("all") or list(ssids["qp"]))
        if other and other in ssids["qp"]:
            found, how = ssids["qp"][other], "similar QP name '%s'" % other
    return found, how, ssids.get("name", {}).get(found, "") if found else ""


def lookup_lb_platform(ssids, qp_system, es, col="lb"):
    """LaunchBox platform of a system from the central table (same order as lookup_ssid)."""
    lb = ssids.get(col, {})
    if qp_system:
        if qp_system in lb:
            return lb[qp_system]
        n = norm(qp_system)
        for q, p in lb.items():
            if norm(q) == n:
                return p
    if es and es in ssids.get(col + "es", {}):
        return ssids[col + "es"][es]
    if qp_system:
        other = similar_system(qp_system, ssids.get("all") or [])
        if other and other in lb:
            return lb[other]
    return ""


# ------------------------------------------------------------------ settings (infoscraper.ini)
def read_settings():
    """infoscraper.ini in the script folder: login data for ScreenScraper and the GUI settings.
    Returns {'user','password','devid','devpassword','source'} (missing values are '')."""
    import configparser
    cp = configparser.ConfigParser(interpolation=None)
    p = ci_child(SCRIPTDIR, SETTINGS_FILE) or ci_child(SCRIPTDIR, "scraping.ini")   # older name
    if p:
        try:
            cp.read(p, encoding="utf-8-sig")
        except configparser.Error:
            pass
    s = {}
    for key in ("user", "password", "devid", "devpassword"):
        s[key] = cp.get("ScreenScraper", key, fallback="").strip()
    s["source"] = cp.get("GUI", "source", fallback="").strip()
    s["history"] = cp.get("GUI", "history", fallback="").strip()
    s["only_new"] = cp.get("GUI", "only_new", fallback="").strip()
    s["ss_year"] = cp.get("GUI", "ss_year", fallback="").strip()
    return s


def write_settings(values):
    """Updates infoscraper.ini with the given keys (others stay as they are)."""
    import configparser
    cp = configparser.ConfigParser(interpolation=None)
    p = ci_child(SCRIPTDIR, SETTINGS_FILE) or os.path.join(SCRIPTDIR, SETTINGS_FILE)
    if os.path.isfile(p):
        try:
            cp.read(p, encoding="utf-8-sig")
        except configparser.Error:
            cp = configparser.ConfigParser(interpolation=None)
    for sec in ("ScreenScraper", "GUI"):
        if not cp.has_section(sec):
            cp.add_section(sec)
    for key, value in values.items():
        sec = "GUI" if key in ("source", "history", "only_new", "ss_year") else "ScreenScraper"
        cp.set(sec, key, value or "")
    with open(p, "w", encoding="utf-8") as f:
        f.write("; Settings of the Infoscraper QP tool (written by infoscraper_gui.py).\n"
                "; Contains your ScreenScraper login data - do not pass this file on.\n\n")
        cp.write(f)
    return p


def read_list(arg):
    """Returns (entries, source). Empty scraping list -> softlinks list."""
    def entries(path):
        if not path or not os.path.isfile(path):
            return []
        with open(path, "r", encoding="utf-8-sig", errors="replace") as f:
            return [z.strip().strip("\\/") for z in f
                    if z.strip() and not z.strip().startswith("#")]
    if arg:
        return entries(arg), arg
    p1 = ci_child(SCRIPTDIR, LIST_SCRAPING)
    e = entries(p1)
    if e:
        return e, p1
    p2 = search_file(LIST_SOFTLINKS)
    return entries(p2), p2


def read_romdata(dat):
    r = {"game": "", "emulator": "", "romdir": "", "count": 0, "problem": ""}
    first = None
    with open(dat, "r", encoding=LATIN1, errors="replace") as f:
        for z in f:
            fl = z.rstrip("\r\n").split(SEPARATOR)
            if len(fl) >= 6 and fl[4].strip():
                r["count"] += 1
                if first is None:
                    first = fl
    if not first:
        r["problem"] = "no game line in the ROMData.dat"
        return r
    r["game"], r["emulator"] = first[0], first[5]
    r["romdir"] = re.sub(r"[\\/][^\\/]*$", "", first[4].strip())
    return r


# ------------------------------------------------------------------ ES-DE gamelist
def find_gamelist(esdir, es):
    roms = os.path.join(esdir, "ROMs")
    settings = os.path.join(esdir, "ES-DE", "settings", "es_settings.xml")
    if os.path.isfile(settings):
        try:
            x = open(settings, "r", encoding="utf-8", errors="replace").read()
            m = re.search(r'name="ROMDirectory"\s+value="([^"]+)"', x)
            if m:
                roms = m.group(1).replace("/", os.sep) if os.sep == "\\" else m.group(1)
        except OSError:
            pass
    cand = [os.path.join(esdir, "ES-DE", "gamelists", es, "gamelist.xml"),
            os.path.join(roms, es, "gamelist.xml")]
    present = [k for k in cand if os.path.isfile(k)]
    if not present:
        return None, cand
    present.sort(key=lambda p: os.path.getmtime(p), reverse=True)   # the newest wins
    return present[0], cand


# ------------------------------------------------------------------ LaunchBox platform XML
def launchbox_platforms(lbdir):
    """Folder with the platform XMLs: <LaunchBox>\\Data\\Platforms, or the given folder itself."""
    if not lbdir or not os.path.isdir(lbdir):
        return None
    data = ci_child(lbdir, "Data")
    plat = ci_child(data, "Platforms") if data else None
    if plat and os.path.isdir(plat):
        return plat
    return lbdir


def path_stem(p):
    return os.path.splitext(re.split(r"[\\/]", p.strip())[-1])[0].lower()


def romdata_stems(dat):
    """ROM file names without extension (lower case) of all games of a ROMData.dat."""
    stems = set()
    with open(dat, "r", encoding=LATIN1, errors="replace") as f:
        for z in f:
            fl = z.rstrip("\r\n").split(SEPARATOR)
            if len(fl) >= 6 and fl[4].strip():
                stems.add(path_stem(fl[4]))
    return stems


def find_launchbox(lbdir, stems, paths=None, platform=""):
    """The platform XML of LaunchBox that belongs to the list. Compared by the ROM file name
    without extension (so 'x.bat' matches 'x.zip'); an identical full ROM path counts as sure.
    An XML is only taken if it is plausible: at least one identical full path, or at least half
    of the games match (of the list or of the XML, whichever is smaller) - a few equal game names
    in another platform (e.g. C64 and Mega Drive) are not enough. If several are plausible, the
    one with the platform of the central table (LB_platform) wins, then the one with most games.
    Returns (path or None, games of the list found, games in the XML)."""
    import html
    folder = launchbox_platforms(lbdir)
    best, best_key = (None, 0, 0), None
    if not folder or not stems:
        return best
    paths = paths or set()
    for name in sorted(os.listdir(folder)):
        low = name.lower()
        if not low.endswith(".xml") or low.endswith(".backup.xml"):
            continue
        p = os.path.join(folder, name)
        try:
            with open(p, "r", encoding="utf-8-sig", errors="replace") as f:
                text = f.read()
        except OSError:
            continue
        found, same_path, xml_stems = set(), 0, set()
        for m in re.finditer(r"<Game>.*?<ApplicationPath>(.*?)</ApplicationPath>", text, re.S):
            ap = html.unescape(m.group(1)).strip()
            s = path_stem(ap)
            xml_stems.add(s)
            if s in stems:
                found.add(s)
                if norm_path(ap) in paths:
                    same_path += 1
        if not found:
            continue
        smaller = max(1, min(len(stems), len(xml_stems)))
        if not same_path and len(found) * 2 < smaller:
            continue                                   # only a few equal names: another platform
        m = re.search(r"<Platform>(.*?)</Platform>", text)
        xml_platform = html.unescape(m.group(1)).strip() if m else ""
        key = (bool(platform) and xml_platform.lower() == platform.lower(), same_path > 0, len(found))
        if best_key is None or key > best_key:
            best, best_key = (p, len(found), len(xml_stems)), key
    return best


def norm_path(p):
    return re.sub(r"[\\/]+", "\\\\", p.strip()).lower()


def romdata_paths(dat):
    """Full ROM paths (normalised, lower case) of all games of a ROMData.dat."""
    paths = set()
    with open(dat, "r", encoding=LATIN1, errors="replace") as f:
        for z in f:
            fl = z.rstrip("\r\n").split(SEPARATOR)
            if len(fl) >= 6 and fl[4].strip():
                paths.add(norm_path(fl[4]))
    return paths


def launchbox_db_path(lbdir):
    """LaunchBox.Metadata.db of the installation (LaunchBoxDir may also be Data\\Platforms)."""
    p = os.path.abspath(lbdir or "")
    for _ in range(3):
        cand = os.path.join(p, LAUNCHBOX_DB)
        if os.path.isfile(cand):
            return cand
        p = os.path.dirname(p)
    return None


def compare_name(s, keep_brackets=False):
    """Name for comparing like LaunchBox: upper case, without punctuation and leading 'THE';
    (...) and [...] are removed unless keep_brackets."""
    s = s or ""
    if not keep_brackets:
        s = re.sub(r"\s*[\(\[][^)\]]*[\)\]]", "", s)
    s = s.upper().replace("&", " AND ")
    s = re.sub(r"[^A-Z0-9 ]", " ", s)
    s = re.sub(r"\s+", " ", s).strip()
    s = re.sub(r"^THE ", "", s)
    return re.sub(r" THE$", "", s)


def romdata_titles(dat):
    """{ROM file name without extension (lower case): title} of a ROMData.dat."""
    titles = {}
    with open(dat, "r", encoding=LATIN1, errors="replace") as f:
        for z in f:
            fl = z.rstrip("\r\n").split(SEPARATOR)
            if len(fl) >= 6 and fl[4].strip():
                titles.setdefault(path_stem(fl[4]), fl[0].strip())
    return titles


def launchbox_db_export(lbdir, lbxml, dat, out_path, platform=""):
    """Reads the games of the platform of lbxml (or the given platform, e.g. from the central
    table, if there is no LaunchBox XML) from the LaunchBox metadata database and writes
    {ROM name: {name, year, players, developer, publisher, genre, rating}} for the games of the
    list (matched by title of the LaunchBox XML / the ROMData.dat / the ROM name).
    Returns a line for the log (or raises an exception)."""
    import html
    import sqlite3
    from pathlib import Path
    db = launchbox_db_path(lbdir)
    if not db:
        return "LaunchBox database not found (%s)" % LAUNCHBOX_DB
    text = ""
    if lbxml:
        with open(lbxml, "r", encoding="utf-8-sig", errors="replace") as f:
            text = f.read()
        m = re.search(r"<Platform>(.*?)</Platform>", text)
        if m:
            platform = html.unescape(m.group(1)).strip()
    if not platform:
        return "LaunchBox database: platform unknown (no LaunchBox XML, no LB_platform in %s)" % SYSTEM_TABLE
    xml_titles, xml_ids = {}, {}
    for g in re.finditer(r"<Game>(.*?)</Game>", text, re.S):
        a = re.search(r"<ApplicationPath>(.*?)</ApplicationPath>", g.group(1))
        ti = re.search(r"<Title>(.*?)</Title>", g.group(1))
        di = re.search(r"<DatabaseID>\s*(\d+)\s*</DatabaseID>", g.group(1))
        if a:
            stem = path_stem(html.unescape(a.group(1)))
            if ti:
                xml_titles.setdefault(stem, html.unescape(ti.group(1)))
            if di:                         # set when LaunchBox itself matched the game
                xml_ids.setdefault(stem, int(di.group(1)))
    rd_titles = romdata_titles(dat)

    con = sqlite3.connect(Path(db).as_uri() + "?mode=ro&immutable=1", uri=True)
    try:
        name = platform
        if not con.execute("SELECT 1 FROM Platforms WHERE Name = ?", (name,)).fetchone():
            row = con.execute("SELECT Name FROM PlatformAlternateNames WHERE Alternate = ? COLLATE NOCASE",
                              (platform,)).fetchone()
            if not row:
                return "LaunchBox database: platform '%s' not found" % platform
            name = row[0]
        recs, keys = {}, {}
        fields = ("SELECT DatabaseID, Name, CompareName, ReleaseDate, ReleaseYear, MaxPlayers, Developer, "
                  "Publisher, Genres, CommunityRating FROM Games ")
        rows = list(con.execute(fields + "WHERE Platform = ?", (name,)))
        known = {r[0] for r in rows}
        for i in set(xml_ids.values()) - known:          # DatabaseID of another platform
            rows += list(con.execute(fields + "WHERE DatabaseID = ?", (i,)))
        for (gid, nm, cn, rdate, ryear, players, dev, pub, genres, rating) in rows:
            year = str(ryear or "") or (rdate or "")[:4]
            recs[gid] = {"name": nm or "", "year": year if year.isdigit() else "",
                         "players": str(players or ""), "developer": dev or "", "publisher": pub or "",
                         "genre": " / ".join(x.strip() for x in (genres or "").split(";") if x.strip()),
                         "rating": round(rating, 2) if rating else ""}
            if gid not in known:
                continue                                  # only reachable by its ID
            for k in {cn or "", compare_name(nm), compare_name(nm, True)}:
                if k:
                    keys.setdefault(k, []).append(gid)
        for (gid, alt, altcmp) in con.execute(
                "SELECT a.DatabaseID, a.AlternateName, a.AltNameCompareValue FROM GameAlternateTitles a "
                "JOIN Games g ON g.DatabaseID = a.DatabaseID WHERE g.Platform = ?", (name,)):
            for k in {altcmp or "", compare_name(alt), compare_name(alt, True)}:
                if k:
                    keys.setdefault(k, []).append(gid)
    finally:
        con.close()

    def best(ids):
        # the entry with a year first, then the one with the most filled fields
        return max((recs[i] for i in set(ids)),
                   key=lambda r: (bool(r["year"]), sum(1 for v in r.values() if v)))

    out, n_year, n_id = {}, 0, 0
    for stem in rd_titles:
        if xml_ids.get(stem) in recs:                     # DatabaseID: exact, no title needed
            rec = recs[xml_ids[stem]]
            out[stem] = rec
            n_year += bool(rec["year"])
            n_id += 1
            continue
        tries = []
        for keep in (True, False):           # "Fire (Silver)" before "Fire"
            for title in (xml_titles.get(stem), rd_titles.get(stem), stem):
                tries.append(compare_name(title or "", keep))
        for k in tries:
            if k and k in keys:
                rec = best(keys[k])
                out[stem] = rec
                n_year += bool(rec["year"])
                break
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=0)
    return ("LaunchBox database: platform '%s', %d of %d games of the list found (%d by DatabaseID, "
            "%d by title), %d with year" % (name, len(out), len(rd_titles), n_id, len(out) - n_id, n_year))


# ------------------------------------------------------------------ history folder
def history_file(folder):
    return ci_child(folder, "History.dat")


def words_of(s):
    """Lower-case words of a name (letters/digits) for comparing: 'No-Intro' -> 'no intro'."""
    return " ".join(re.findall(r"[a-z0-9]+", (s or "").lower()))


def name_words(name):
    """Words of a folder name without (...) [...] and without version numbers like 3.0 / v1.2
    (whole numbers such as 7800 or 2 stay: they are part of system names)."""
    name = re.sub(r"[\(\[][^)\]]*[\)\]]", " ", name or "")
    return [w for w in re.split(r"[\s_]+", name)
            if w and not re.fullmatch(r"\d+[.,]\d[\d.,]*", w) and not re.fullmatch(r"(?i)v\d[\d.]*", w)
            and not re.fullmatch(r"[\-.,]+", w)]


def starts_with_words(name, prefix):
    """True if the words of name begin with the words of prefix ('goodgen' fits 'GoodGEN_300_GM_V1',
    'goodgb' does not fit 'GoodGBA_314')."""
    n, p = words_of(name), words_of(prefix)
    return bool(p) and (n == p or n.startswith(p + " "))


def path_set(romdir, systems, history_names=()):
    """Set folder of a ROM path: going up from the ROM folder, the first folder whose name contains
    a word of systems.dat ('CD', 'Game', 'Games' do not count); if there is none, the first folder
    whose first word is the beginning of a history folder. Returns (folder name, system name of
    systems.dat that is contained in it - the longest - or '')."""
    sys_words = set()
    for s in systems or []:
        sys_words.update(words_of(s).split())
    sys_words -= {"cd", "game", "games"}
    parts = [x for x in re.split(r"[\\/]", romdir or "") if x and not x.endswith(":")]
    chosen = ""
    for part in reversed(parts):
        if any(w in sys_words for w in words_of(part).split()):
            chosen = part
            break
    if not chosen:
        for part in reversed(parts):
            w = name_words(part)
            if w and any(starts_with_words(h, w[0]) for h in history_names):
                chosen = part
                break
    system = ""
    if chosen:
        padded = " %s " % words_of(" ".join(name_words(chosen)))
        for s in systems or []:
            if " %s " % words_of(s) in padded and len(s) > len(system):
                system = s
    return chosen, system


def ends_with_system(name, system, systems):
    """True if the folder name ends with the system and not with another, longer system
    ('No-Intro Sega Genesis 32X' does not end with 'Sega Genesis')."""
    n, s = norm(name), norm(system)                 # 'GameBoy' = 'Game Boy'
    if not s or not n.endswith(s):
        return False
    for o in systems or []:
        o = norm(o)
        if len(o) > len(s) and o.endswith(s) and n.endswith(o):
            return False
    return True


def find_history_by_path(found, romdir, systems, qp_system=""):
    """History folder by the set folder of the ROM path (see path_set):
    with a system name in it: the history folder starts with its first word and ends with the
    system (the QP system of the list); without: it starts with the first word, one more word is
    added while several fit; if still several fit, those that end with the QP system.
    Returns (folders, True if a system name was in the set folder)."""
    names = [os.path.basename(f) for f in found]
    chosen, system = path_set(romdir, systems, names)
    words = name_words(chosen)
    if not words:
        return [], False
    cands = [f for f in found if starts_with_words(os.path.basename(f), words[0])]
    if system:
        return [f for f in cands if ends_with_system(os.path.basename(f), qp_system or system, systems)], True
    k = 1
    while len(cands) > 1 and k < len(words):
        k += 1
        more = [f for f in cands if starts_with_words(os.path.basename(f), " ".join(words[:k]))]
        if not more:
            break
        cands = more
    if len(cands) > 1:
        # still several (e.g. all "TOSEC ..." folders): only those that end with the QP system
        cands = [f for f in cands if qp_system and ends_with_system(os.path.basename(f), qp_system, systems)]
    return cands, False


def new_history_name(romdir, systems, set_name, qp_system):
    """Name of a new history folder: the words of the set folder up to the system name
    ('No-Intro Sega Genesis (20260221)' -> 'No-Intro Sega Genesis'), else '<set> <system>'."""
    chosen, system = path_set(romdir, systems)
    if chosen and system and (not qp_system or norm(system) == norm(qp_system)):
        words = name_words(chosen)
        target = words_of(system).split()
        for i in range(len(words)):
            got = words_of(" ".join(words[:i + 1])).split()
            if got[-len(target):] == target:
                return " ".join(words[:i + 1])
    return ("%s %s" % (set_name, qp_system)).strip()


def find_history(qp, entry, qp_system, set_name="", systems=None, romdir=""):
    """Returns (folder|None, kind, candidates, how).
    kind: 'exact' | 'similar' | 'ambiguous' | 'none'
    how : 'exact' | 'path_system' (ROM path, start + system) | 'path_start' (ROM path, start of
          the name) | 'ends_with' (only the end fits the system) | ''"""
    hroot = ci_child(qp, "history")
    if not hroot or not os.path.isdir(hroot):
        return None, "none", [], ""
    parts = split_parts(entry)
    last = parts[-1]
    names = [("%s %s" % (set_name, qp_system)).strip() if (set_name and qp_system) else "",
             entry.replace("\\", os.sep).replace("/", os.sep), last, qp_system, without_year(last)]
    for n in names:
        if not n:
            continue
        p = os.path.join(hroot, n)
        if os.path.isdir(p) and history_file(p):
            return p, "exact", [], "exact"
    # all folders with a History.dat (depth <= 3)
    found = []
    for root, dirs, files in os.walk(hroot):
        depth = os.path.relpath(root, hroot).count(os.sep) + (0 if root == hroot else 1)
        if depth > 3:
            dirs[:] = []
            continue
        if root != hroot and any(d.lower() == "history.dat" for d in files):
            found.append(root)
    # by the ROM path (set folder, see find_history_by_path)
    by_path, with_system = find_history_by_path(found, romdir, systems, qp_system) if romdir else ([], False)
    how = "path_system" if with_system else "path_start"
    if len(by_path) == 1:
        return by_path[0], "similar", by_path, how
    if by_path:
        return None, "ambiguous", sorted(by_path)[:8], how
    # similar names: the folder name must END with the system name (or the name of the list),
    # e.g. "Redump Philips CDI" for "Philips CD-i"; "No-Intro Sega Genesis 32X" is not a folder
    # for "Sega Genesis". A folder that ends with the name of another, longer system of
    # systems.dat belongs to that system. A folder of another set (Good / No-Intro / TOSEC /
    # Redump) is not taken when the set of the list is known.
    keys = []
    for k in (qp_system, without_year(last), without_year(parts[-2]) if len(parts) > 2 else ""):
        k = norm(k or "")
        if len(k) >= 4 and k not in keys:
            keys.append(k)
    other_systems = [norm(s) for s in (systems or []) if norm(s) and norm(s) != norm(qp_system or "")]
    sets = {norm(x): x for x in ("Good", "No-Intro", "TOSEC", "Redump")}
    rated = []
    for folder in found:
        nf = norm(os.path.basename(folder))
        hits = [k for k in keys if nf == k or nf.endswith(k)]
        if not hits:
            continue
        k = max(hits, key=len)
        if any(len(o) > len(k) and nf.endswith(o) and o.endswith(k) for o in other_systems):
            continue                                   # e.g. ...SegaGenesis32X: another system
        prefix = nf[:-len(k)] if nf != k else ""
        folder_set = next((v for n, v in sets.items() if prefix.startswith(n)), "")
        if set_name and folder_set and folder_set != set_name:
            continue                                   # another set: other game names
        s = 70
        if set_name and folder_set == set_name:
            s = 90                                     # same set
        elif not prefix:
            s = 80                                     # only the system name
        s -= min(20, len(prefix) // 4)
        rated.append((s, folder))
    rated.sort(key=lambda t: (-t[0], t[1]))
    if not rated:
        return None, "none", [], ""
    top = [o for s, o in rated if s == rated[0][0]]
    if len(top) == 1:
        return top[0], "similar", [o for s, o in rated[:5]], "ends_with"
    return None, "ambiguous", [o for s, o in rated[:8]], "ends_with"


def count_history(file):
    try:
        with open(file, "r", encoding=LATIN1, errors="replace") as f:
            return sum(1 for z in f if z.startswith("$info="))
    except OSError:
        return 0


# ------------------------------------------------------------------ adjust the template
def py_str(s):
    """Python string literal for a value written into the template."""
    return '"%s"' % s.replace("\\", "\\\\").replace('"', '\\"')


def adjust_template(text, source_mode, ss_id, history_mode, login=None, only_new=None, ss_year=None):
    """Sets SOURCE_MODE, SS_SYSTEM_ID and HISTORY_MODE in the copy of fill_quickplay.py.
    login: {'user','password','devid','devpassword'} from infoscraper.ini - only values that
    are filled in replace the ones of the template. only_new: True/False sets ONLY_NEW
    (None = as in the template)."""
    notes = []

    def set_line(pattern, line, text):
        new, n = re.subn(pattern, lambda m: line, text, count=1, flags=re.M)
        if n == 0:
            notes.append("line not found: " + line.split("=")[0].strip())
        return new

    text = set_line(r"^SOURCE_MODE\s*=[^\r\n]*", 'SOURCE_MODE = "%s"' % source_mode, text)
    text = set_line(r"^SS_SYSTEM_ID\s*=[^\r\n]*", "SS_SYSTEM_ID = %d" % ss_id, text)
    text = set_line(r"^HISTORY_MODE\s*=[^\r\n]*", 'HISTORY_MODE = "%s"' % history_mode, text)
    for key, var in LOGIN_VARS:
        value = (login or {}).get(key, "")
        if value:
            text = set_line(r"^%s\s*=[^\r\n]*" % var, "%s = %s" % (var, py_str(value)), text)
    if only_new is not None:
        text = set_line(r"^ONLY_NEW\s*=[^\r\n]*", "ONLY_NEW = %s" % bool(only_new), text)
    if ss_year is not None:
        text = set_line(r"^SS_FILL_MISSING_YEAR\s*=[^\r\n]*", "SS_FILL_MISSING_YEAR = %s" % bool(ss_year), text)
    return text, notes


def back_up_existing(path, backup_dir):
    if os.path.exists(path):
        os.makedirs(backup_dir, exist_ok=True)
        shutil.copy2(path, os.path.join(backup_dir, os.path.basename(path)))


# ------------------------------------------------------------------ context and one entry
class Context:
    """Everything that is read once: QuickPlay folders, emulators.ini, mapping, SS IDs."""

    def __init__(self, qp="", es=""):
        global QPDIR
        QPDIR = find_qp(qp)
        self.qp = QPDIR
        paths = read_paths()
        self.es = es or paths.get("esdir", "")
        self.lb = paths.get("launchboxdir", "")
        self.problem = ""
        if not self.qp:
            self.problem = ("QuickPlay folder not found (the script is not below <QuickPlay>\\tools; "
                            "otherwise set QPDir= in paths.ini)")
            return
        self.datadir = ci_child(self.qp, "data") or os.path.join(self.qp, "data")
        self.emu_ini = os.path.join(ci_child(self.qp, "dats") or os.path.join(self.qp, "dats"),
                                    "emulators.ini")
        self.hroot = ci_child(self.qp, "history") or os.path.join(self.qp, "history")
        self.systems = read_systems(self.qp)
        self.template = os.path.join(SCRIPTDIR, TEMPLATE)
        for p in (self.datadir, self.emu_ini):
            if not os.path.exists(p):
                self.problem = "missing: " + p
                return
        if not os.path.isfile(self.template):
            self.problem = ("template missing: %s (please put fill_quickplay.py into the script folder)"
                            % self.template)
            return
        self.emusys = read_emulators(self.emu_ini)
        self.mapping, self.mpath = read_mapping()
        if not self.mapping:
            self.problem = ("%s not found (in the tools folder %s)"
                            % (SYSTEM_TABLE, os.path.dirname(SCRIPTDIR)))
            return
        self.reload_ssids()

    def reload_ssids(self):
        self.ssids, self.ssp = read_ssids()


def work_folder_name(entry, entries=None):
    """Name of the work folder: last part of the entry (two parts if the last one is not unique)."""
    parts = split_parts(entry)
    if entries and len(parts) > 1:
        lasts = [split_parts(e)[-1] for e in entries]
        if lasts.count(parts[-1]) > 1:
            return safe_name(" - ".join(parts[-2:]))
    return safe_name(parts[-1])


def analyse_entry(ctx, entry, wname=None):
    """Finds everything for one list entry (no questions, changes nothing).
    Returns a dict; 'error' is set if the entry cannot be scraped."""
    entry = entry.strip().strip("\\/")
    info = {"entry": entry, "error": "", "notes": []}
    folder = os.path.join(ctx.datadir, entry.replace("\\", os.sep))
    if not os.path.isdir(folder):
        cand = []
        target = split_parts(entry)[-1].lower()
        for w, dirs, _ in os.walk(ctx.datadir):
            cand += [os.path.join(w, d) for d in dirs if d.lower() == target]
        if len(cand) != 1:
            info["error"] = "folder not found or not unique (%d matches)" % len(cand)
            return info
        folder = cand[0]
    info["data"] = folder
    dat = ci_child(folder, "ROMData.dat")
    if not dat:
        info["error"] = "no ROMData.dat in " + folder
        return info
    info["rom_target"] = dat
    r = read_romdata(dat)
    if r["problem"]:
        info["error"] = r["problem"]
        return info
    info.update(game=r["game"], emulator=r["emulator"], romdir=r["romdir"], count=r["count"])
    qp_system = ctx.emusys.get(r["emulator"], "")
    es = ctx.mapping.get(qp_system, "")
    if not es and qp_system:                       # mapping ignoring case/punctuation
        n = norm(qp_system)
        es = next((e for q, e in ctx.mapping.items() if norm(q) == n), "")
    info["qp_system"], info["es"] = qp_system, es
    if not qp_system:
        info["notes"].append("emulator '%s' not in emulators.ini - system unknown" % r["emulator"])
    info["set"] = find_set(r["romdir"])
    info["ss_id"], info["ss_how"], info["ss_name"] = lookup_ssid(ctx.ssids, qp_system, es)
    gl, cand = (None, [])
    if es and ctx.es:
        gl, cand = find_gamelist(ctx.es, es)
    info["gamelist"], info["gamelist_searched"] = gl, cand
    info["lb_platform"] = lookup_lb_platform(ctx.ssids, qp_system, es)     # from the central table
    info["launchbox"], info["launchbox_found"], info["launchbox_total"] = (
        find_launchbox(ctx.lb, romdata_stems(dat), romdata_paths(dat), info["lb_platform"])
        if ctx.lb else (None, 0, 0))
    info["lb_db"] = bool(ctx.lb and launchbox_db_path(ctx.lb))
    hdir, kind, candidates, how = find_history(ctx.qp, entry, qp_system, info["set"], ctx.systems,
                                          info["romdir"])
    info["history_dir"], info["history_kind"], info["history_candidates"] = hdir, kind, candidates
    info["history_how"] = how
    if qp_system:
        new_name = new_history_name(info["romdir"], ctx.systems, info["set"], qp_system)
    else:
        new_name = split_parts(entry)[-1]
    info["history_new"] = os.path.join(ctx.hroot, safe_name(new_name))
    info["work"] = os.path.join(SCRIPTDIR, wname or work_folder_name(entry))
    return info


def create_work_folder(ctx, info, hdir, history_mode, source_mode, login=None):
    """Creates the work folder of one analysed entry.
    hdir: history folder (None = info['history_new']); history_mode 'merge' or 'new';
    source_mode as in fill_quickplay.py. Returns a list of log lines."""
    out = []
    stamp = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
    new_folder = not hdir
    if new_folder:
        hdir = info["history_new"]
    hexisting = None if new_folder else history_file(hdir)
    if not hexisting:
        history_mode = "merge"           # nothing to merge with: the file is simply created
    gl = info.get("gamelist")
    work = info["work"]
    os.makedirs(work, exist_ok=True)
    backup = os.path.join(work, "_before_" + stamp)
    # ROMData.dat
    target = os.path.join(work, "ROMData.dat")
    back_up_existing(target, backup)
    shutil.copy2(info["rom_target"], target)
    # gamelist.xml
    gz = os.path.join(work, "gamelist.xml")
    if os.path.exists(gz):
        back_up_existing(gz, backup)
        os.remove(gz)
    if gl:
        shutil.copy2(gl, gz)
    # LaunchBox platform XML
    lz = os.path.join(work, LAUNCHBOX_FILE)
    lb = info.get("launchbox")
    if os.path.exists(lz):
        back_up_existing(lz, backup)
        os.remove(lz)
    if lb:
        shutil.copy2(lb, lz)
    dz = os.path.join(work, LAUNCHBOX_DB_FILE)
    if os.path.exists(dz):
        back_up_existing(dz, backup)
        os.remove(dz)
    if info.get("lb_db") and (lb or info.get("lb_platform")):
        try:
            out.append(launchbox_db_export(ctx.lb, lb, info["rom_target"], dz, info.get("lb_platform", "")))
        except Exception as e:          # database locked/changed by a new LaunchBox version ...
            out.append("LaunchBox database not read: %s" % e)
    # History.dat (and its .bak / the cache of fill_quickplay from an earlier run)
    hz = os.path.join(work, "History.dat")
    for old in (hz, hz + ".bak", target + ".bak"):
        if os.path.exists(old):
            back_up_existing(old, backup)
            os.remove(old)
    if hexisting and history_mode == "merge":
        shutil.copy2(hexisting, hz)
    # template
    with open(ctx.template, "rb") as f:
        raw = f.read().decode("utf-8", errors="surrogateescape")
    new_text, notes = adjust_template(raw, source_mode, info["ss_id"],
                                      "merge" if history_mode == "merge" else "rebuild", login)
    for h in notes:
        out.append("WARNING template: " + h)
    vz = os.path.join(work, TEMPLATE)
    back_up_existing(vz, backup)
    with open(vz, "wb") as f:
        f.write(new_text.encode("utf-8", errors="surrogateescape"))
    # info for people and for the GUI
    with open(os.path.join(work, "_info.txt"), "w", encoding="utf-8") as f:
        f.write("Entry          : %s\nQP data        : %s\nSystem         : %s\nES name        : %s\n"
                "SS system ID   : %s\ngamelist.xml   : %s\nLaunchBox      : %s\nHistory target : %s\n"
                "History mode   : %s\nCreated        : %s\n" % (
                    info["entry"], info["data"], info["qp_system"], info["es"], info["ss_id"] or "-",
                    gl or "-", lb or "-", hdir, history_mode, stamp))
        f.write(INFO_GUIDE)
        if new_folder:
            f.write("\nATTENTION: the history folder is new. After copying back, assign it once to\n"
                    "the system in QuickPlay: %s\n" % hdir)
    state = {"entry": info["entry"], "data": info["data"], "rom_target": info["rom_target"],
             "history_dir": hdir, "history_new": new_folder, "history_mode": history_mode,
             "source_mode": source_mode, "ss_id": info["ss_id"], "qp_system": info["qp_system"],
             "gamelist": gl or "", "launchbox": lb or "", "created": stamp}
    with open(os.path.join(work, WORK_STATE), "w", encoding="utf-8") as f:
        json.dump(state, f, ensure_ascii=False, indent=1)
    write_batch(os.path.join(work, "copy_back.bat"),
                {"name": info["entry"], "work": work, "data": info["data"],
                 "rom_target": info["rom_target"], "hdir": hdir, "hnew": new_folder})
    out.append("created      : ROMData.dat%s%s%s, %s, copy_back.bat" % (
        ", gamelist.xml" if gl else "", ", " + LAUNCHBOX_FILE if lb else "",
        ", History.dat" if (hexisting and history_mode == "merge") else "", TEMPLATE))
    return out


def read_work_state(work):
    """The _work.json of a work folder (or None)."""
    try:
        with open(os.path.join(work, WORK_STATE), "r", encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


# ------------------------------------------------------------------ results and copying back
def romdata_lines(path):
    """{ROM path (lower case): line} of a ROMData.dat (only game lines)."""
    lines = {}
    try:
        with open(path, "rb") as f:
            for z in f.read().split(b"\r\n"):
                cols = z.split(b"\xac")
                if len(cols) > 5 and cols[4].strip():
                    lines[cols[4].strip().lower()] = z
    except OSError:
        pass
    return lines


def history_entries(path):
    """List of the $info= entries of a History.dat, each as a set of its names (lower case)."""
    entries = []
    try:
        with open(path, "rb") as f:
            text = f.read().decode("cp1252", errors="replace")
    except OSError:
        return entries
    for z in text.splitlines():
        if z.startswith("$info="):
            names = {n.strip().lower() for n in z[6:].split(",") if n.strip()}
            if names:
                entries.append(names)
    return entries


def compare_results(work, state=None):
    """What would copy_back change? Compares the work folder with QuickPlay.
    Returns {'rom_total','rom_changed','rom_filled','hist_work','hist_qp','hist_new','hist_removed',
             'rom_same','hist_same'}."""
    state = state or read_work_state(work) or {}
    res = {}
    wr = romdata_lines(os.path.join(work, "ROMData.dat"))
    qr = romdata_lines(state.get("rom_target", ""))
    res["rom_total"] = len(wr)
    res["rom_changed"] = sum(1 for k, z in wr.items() if qr.get(k) != z)
    res["rom_same"] = _same_file(os.path.join(work, "ROMData.dat"), state.get("rom_target", ""))

    def filled(z):
        cols = z.split(b"\xac")
        return len(cols) > 17 and all(cols[c].strip() for c in (6, 7, 8, 9, 17))
    res["rom_filled"] = sum(1 for z in wr.values() if filled(z))
    hw = os.path.join(work, "History.dat")
    hq = os.path.join(state.get("history_dir", ""), "History.dat")
    ew, eq = history_entries(hw), history_entries(hq)
    nw = set().union(*ew) if ew else set()
    nq = set().union(*eq) if eq else set()
    res["hist_exists"] = os.path.isfile(hw)
    res["hist_work"], res["hist_qp"] = len(ew), len(eq)
    res["hist_new"] = sum(1 for e in ew if not (e & nq))          # entries for games QP does not know
    res["hist_removed"] = sum(1 for e in eq if not (e & nw)) if res["hist_exists"] else 0
    res["hist_same"] = _same_file(hw, hq)
    return res


def _same_file(a, b):
    try:
        with open(a, "rb") as fa, open(b, "rb") as fb:
            return fa.read() == fb.read()
    except OSError:
        return False


def process_names_windows():
    """Names (lower case) of all running programs, read directly from Windows (no tasklist,
    which gives no output when started from pythonw). None if that is not possible."""
    try:
        import ctypes
        from ctypes import wintypes
        psapi, kernel = ctypes.WinDLL("psapi"), ctypes.WinDLL("kernel32")
        ids = (wintypes.DWORD * 4096)()
        got = wintypes.DWORD()
        if not psapi.EnumProcesses(ids, ctypes.sizeof(ids), ctypes.byref(got)):
            return None
        names = set()
        buf = ctypes.create_unicode_buffer(1024)
        for pid in ids[:got.value // ctypes.sizeof(wintypes.DWORD)]:
            h = kernel.OpenProcess(0x1000, False, pid)       # PROCESS_QUERY_LIMITED_INFORMATION
            if not h:
                continue
            try:
                size = wintypes.DWORD(len(buf))
                if kernel.QueryFullProcessImageNameW(h, 0, buf, ctypes.byref(size)):
                    names.add(os.path.basename(buf.value).lower())
            finally:
                kernel.CloseHandle(h)
        return names
    except (OSError, AttributeError, ValueError):
        return None


def qp_running():
    """True if QP.exe is running (Windows only)."""
    if os.name != "nt":
        return False
    names = process_names_windows()
    if names is not None:
        return "qp.exe" in names
    try:
        import subprocess
        out = subprocess.run(["tasklist", "/FI", "IMAGENAME eq QP.exe", "/NH"],
                             stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                             creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0)).stdout or b""
    except OSError:
        out = b""
    return b"qp.exe" in out.lower()


def copy_back(work, state=None):
    """Same as copy_back.bat: copies ROMData.dat and History.dat of the work folder to QuickPlay.
    Files in QuickPlay that differ are backed up to Backup_<time> in the work folder first,
    identical files are skipped. Returns a list of log lines. Raises RuntimeError if QP runs."""
    state = state or read_work_state(work)
    if not state:
        raise RuntimeError("%s missing in the work folder - please prepare it again" % WORK_STATE)
    if qp_running():
        raise RuntimeError("QuickPlay is still running. Please close it first, otherwise it "
                           "overwrites the files when it closes.")
    out = []
    backup = os.path.join(work, "Backup_" + datetime.datetime.now().strftime("%Y%m%d_%H%M%S"))
    hdir = state["history_dir"]
    for name, target in (("ROMData.dat", state["rom_target"]),
                         ("History.dat", os.path.join(hdir, "History.dat"))):
        src = os.path.join(work, name)
        if not os.path.isfile(src):
            out.append("skipped - source missing: " + src)
            continue
        if os.path.isfile(target):
            if _same_file(src, target):
                out.append("unchanged, not copied: " + target)
                continue
            os.makedirs(backup, exist_ok=True)
            shutil.copy2(target, os.path.join(backup, name))
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copy2(src, target)
        out.append("copied: " + target)
    if os.path.isdir(backup):
        out.append("Backups: " + backup)
    if state.get("history_new"):
        out.append("NOTE: the history folder is new - assign it once to the system in QuickPlay: " + hdir)
    return out


# ------------------------------------------------------------------ main (console)
def main():
    ap = argparse.ArgumentParser(description="Prepare work folders for fill_quickplay")
    ap.add_argument("--run", action="store_true", help="really create the folders and batch files (else test run)")
    ap.add_argument("--history", choices=["ask", "merge", "new"], default="ask",
                    help="what to do with an existing History.dat (default: ask)")
    ap.add_argument("--qp", help="QuickPlay folder")
    ap.add_argument("--es", help="EmulationStation folder")
    ap.add_argument("--list", help="another list instead of systems_for_infoscraper.txt")
    ap.add_argument("--folder", help="only this one entry (relative to <QP>\\data) instead of the list")
    ap.add_argument("--open", action="store_true",
                    help="create and then open the work folder in Explorer (for the start from QuickPlay)")
    args = ap.parse_args()
    if args.open:
        args.run = True
    mode = "RUN" if args.run else "TEST"
    ctx = Context(args.qp, args.es)
    if ctx.problem:
        stop(ctx.problem, mode)

    log("=== Infoscraper QP - %s - %s ===" % (mode, datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")))
    log("QP          : " + ctx.qp)
    log("ES          : " + (ctx.es or "(not set - paths.ini ESDir=, gamelist.xml is not searched)"))
    if ctx.lb:
        log("LaunchBox   : " + (launchbox_platforms(ctx.lb) or ctx.lb + "  (folder not found)"))
    log("Systems     : " + ctx.mpath)
    log("SS IDs      : %s (%d systems)" % (ctx.ssp or "MISSING - SS_SYSTEM_ID stays 0",
                                           len(ctx.ssids["qp"]) or len(ctx.ssids["es"])))
    settings = read_settings()
    login = {k: settings[k] for k in ("user", "password", "devid", "devpassword")}
    if any(login.values()):
        log("Login data  : from %s" % SETTINGS_FILE)

    if args.folder:
        entries, lsource = [args.folder.strip().strip("\\/")], "parameter --folder"
    else:
        entries, lsource = read_list(args.list)
    if not entries:
        stop("No entries. Please enter systems in %s (the softlinks list is empty or missing as well)."
             % LIST_SCRAPING, mode)
    log("List        : %s  (%d entries)" % (lsource, len(entries)))
    if not args.run:
        log("Test run - nothing is created.")

    state = {"all": None}
    batch = []
    ok = 0
    for entry in entries:
        log("\n### " + entry, show=True)
        info = analyse_entry(ctx, entry, work_folder_name(entry, entries))
        if info["error"]:
            log(("  ERROR: " if "not found" in info["error"] else "  SKIPPED: ") + info["error"])
            continue
        log("  Data         : %s  (%d games)" % (info["data"], info["count"]))
        log("  Game/emul.   : %s / %s" % (info["game"], info["emulator"]))
        for n in info["notes"]:
            log("  NOTE         : " + n)
        log("  System       : %s  ->  ES: %s" % (info["qp_system"] or "?", info["es"] or "(no ES name)"))
        log("  Set          : %s  (from the ROM path %s)" % (info["set"] or "unknown", info["romdir"]))
        if info["ss_id"]:
            log("  SS system ID : %d %s (by the %s)" % (info["ss_id"], ("- " + info["ss_name"] + " ")
                                                         if info["ss_name"] else "", info["ss_how"]))
        else:
            log("  SS system ID : unknown - SS_SYSTEM_ID stays 0 (search without system, less exact)")
        gl, cand = info["gamelist"], info["gamelist_searched"]
        lb = info["launchbox"]
        if gl:
            log("  gamelist.xml : " + gl)
        else:
            log("  gamelist.xml : not found%s" %
                (" (searched: " + "; ".join(cand) + ")" if cand else ""))
        if lb:
            log("  LaunchBox    : %s  (%d of %d games of the list)" % (lb, info["launchbox_found"], info["count"]))
        elif ctx.lb:
            log("  LaunchBox    : no platform XML with games of this list%s" % (
                ("; database by the platform '%s'" % info["lb_platform"])
                if info["lb_platform"] and info["lb_db"] else ""))
        source_mode = "xml_then_screenscraper" if (gl or lb) else "screenscraper"
        if source_mode == "screenscraper":
            log("               -> ScreenScraper only")

        # history folder
        hdir, kind, candidates = info["history_dir"], info["history_kind"], info["history_candidates"]
        if kind == "exact":
            log("  History      : %s  (name matches)" % hdir)
        elif kind in ("similar", "ambiguous"):
            if kind == "similar":
                log("  History      : %s  (similar name - please confirm)" % hdir)
            else:
                log("  History      : several similar folders:")
                for i, k in enumerate(candidates, 1):
                    log("      %d) %s" % (i, k))
            if args.run:
                if kind == "similar":
                    a = ask("  Use this history folder? [Y]es / [N]o, create a new one: ", ("y", "n"), None)
                    if a is None:
                        log("  SKIPPED: history folder unclear and no input possible - "
                            "please start infoscraper_run.bat in a window and answer the question.")
                        continue
                    if a != "y":
                        hdir = None
                else:
                    a = ask("  Choose a number or press Enter for a new folder: ",
                            tuple(str(i) for i in range(1, len(candidates) + 1)), None, enter_ok=True)
                    if a is None:
                        log("  SKIPPED: history folder ambiguous and no input possible - "
                            "please start infoscraper_run.bat in a window and choose.")
                        continue
                    hdir = candidates[int(a) - 1] if a else None
                log("  -> " + (hdir if hdir else "new history folder"))
            else:
                if kind == "ambiguous":
                    hdir = None
        if kind == "none":
            log("  History      : no matching folder found")
        if not hdir:
            log("  History new  : %s  (created by the batch file)" % info["history_new"])

        hexisting = history_file(hdir) if hdir else None
        history_mode = "merge"
        if hexisting:
            n = count_history(hexisting)
            log("  History.dat  : exists, %d entries" % n)
            if args.history in ("merge", "new"):
                history_mode = args.history
            elif state["all"]:
                history_mode = state["all"]
            elif args.run:
                a = ask("  Existing History.dat: [M]erge (only add new entries), [N]ew, "
                        "[AM] always merge, [AN] always new: ", ("m", "n", "am", "an"), "m")
                if a in ("am", "an"):
                    state["all"] = "merge" if a == "am" else "new"
                    history_mode = state["all"]
                else:
                    history_mode = "merge" if a == "m" else "new"
            else:
                log("               (the run asks: merge or new)")
            log("  History mode : %s" % ("merge - existing entries stay, only new ones are added"
                                         if history_mode == "merge"
                                         else "new - History.dat is created completely new (the old one is backed up)"))

        log("  Work folder  : " + info["work"])
        if args.run:
            for z in create_work_folder(ctx, info, hdir, history_mode, source_mode, login):
                log("  " + z)
            log("Batch        : " + os.path.join(info["work"], "copy_back.bat"))
        batch.append(info)
        ok += 1

    log("\n%d of %d entries prepared." % (ok, len(entries)))
    if args.run and batch:
        log("Next steps: start fill_quickplay.py in each work folder, close QuickPlay,")
        log("            then run copy_back.bat there.")
    elif not args.run:
        log("Test run finished. To create the folders: infoscraper_run.bat")
    if args.open:
        for e in batch:
            log("Opening work folder: " + e["work"])
            if hasattr(os, "startfile"):
                os.startfile(e["work"])
    print("Log: " + save_log(mode))


def write_batch(path, e):
    """Copy-back batch in the work folder (sources relative to %~dp0, targets absolute)."""
    rz = e["rom_target"]
    hz = os.path.join(e["hdir"], "History.dat")
    z = ["@echo off",
         "chcp 65001 >nul",
         "rem Created by infoscraper_qp.py on " + datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
         "rem " + e["name"],
         "rem Copies the edited ROMData.dat and History.dat of this folder back to QuickPlay.",
         "rem Existing files that differ are backed up to Backup_<time> in this folder first.",
         "",
         "tasklist /FI \"IMAGENAME eq QP.exe\" 2>NUL | find /I \"QP.exe\" >NUL",
         "if not errorlevel 1 goto :qp_running",
         "set TS=",
         "for /f %%i in ('powershell -NoProfile -Command \"Get-Date -Format yyyyMMdd_HHmmss\" 2^>nul') do set TS=%%i",
         "if \"%TS%\"==\"\" set TS=%RANDOM%",
         "set \"BK=%~dp0Backup_%TS%\"",
         "",
         "echo.",
         "echo === %s" % bat_text(e["name"]),
         'call :copyfile "%%~dp0ROMData.dat" "%s" "%%BK%%"' % bat_path(rz),
         'if not exist "%s" mkdir "%s"' % (bat_path(e["hdir"]), bat_path(e["hdir"])),
         'call :copyfile "%%~dp0History.dat" "%s" "%%BK%%"' % bat_path(hz),
         "",
         "echo.",
         "echo Done. Backups (if needed): %BK%",
         "pause",
         "exit /b 0",
         "",
         ":qp_running",
         "echo QuickPlay is still running. Please close it first, otherwise it overwrites the files when it closes.",
         "pause",
         "exit /b 1",
         "",
         ":copyfile",
         "rem %~1 = source (work folder), %~2 = target (QuickPlay), %~3 = backup folder",
         'if not exist "%~1" goto :c_no_source',
         'if not exist "%~2" goto :c_copy',
         'fc /b "%~1" "%~2" >nul 2>&1',
         "if not errorlevel 1 goto :c_same",
         'mkdir "%~3" 2>nul',
         'copy /Y "%~2" "%~3\\" >nul',
         ":c_copy",
         'copy /Y "%~1" "%~2" >nul',
         "if errorlevel 1 goto :c_error",
         "echo   copied: %~2",
         "exit /b 0",
         ":c_same",
         "echo   unchanged, not copied (has fill_quickplay run yet?): %~2",
         "exit /b 0",
         ":c_error",
         "echo   ERROR copying to: %~2",
         "exit /b 1",
         ":c_no_source",
         "echo   skipped - source missing: %~1",
         "exit /b 0",
         ""]
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write("\r\n".join(z))


if __name__ == "__main__":
    QPDIR = ""
    try:
        main()
    except KeyboardInterrupt:
        print("\nCancelled.")
        sys.exit(130)
