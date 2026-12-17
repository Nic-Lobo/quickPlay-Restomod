#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
get_system_images.py - system images for the QuickPlay media panel from an ES-DE theme

Takes the system pictures of an ES-DE theme (default: linear-es-de,
<ESDir>\\themes\\<theme>\\system\\systemart\\<es name>.webp), converts them to PNG on a
grey background (C8C8C8) and saves them as <QuickPlay>\\images\\SysImages\\<QP system>.png.
Then it enters each picture as SysImage of its system in <QuickPlay>\\dats\\MediaPanelCfg.ini.

The QP system -> ES short name assignment comes from the central table
system_mapping.csv in the tools folder. Only systems in dats\\systems.dat are used.

Systems that already have another existing system image are only changed if you
answer Y to the question. Before writing, MediaPanelCfg.ini is backed up to
MediaPanelCfg.ini.bak_<time>.

Paths: ESDir from paths.ini in the tools root folder; the QuickPlay folder is found
automatically (QPDir in paths.ini only if that fails).

Usage:
    python get_system_images.py [--theme linear-es-de] [--yes]

Requires:
    pip install Pillow
"""
import argparse
import csv
import datetime
import os
import re
import shutil
import sys

try:
    from PIL import Image
except ImportError:
    sys.exit("Pillow is missing. Install it with:  pip install Pillow")

THEME = "linear-es-de"
BACKGROUND = (0xC8, 0xC8, 0xC8)          # grey background behind transparent parts
TARGET_SUBDIR = os.path.join("images", "SysImages")
SYSTEM_TABLE = "system_mapping.csv"   # central table in the tools folder
MAPPING = "system_name_mapping.csv"   # older separate table (only if the central one is missing)
EXTENSIONS = (".webp", ".png", ".jpg", ".jpeg")
ENC = "latin-1"                          # QuickPlay config files are ANSI; latin-1 keeps every byte as it is

SCRIPTDIR = os.path.dirname(os.path.abspath(__file__))
STAMP = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")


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


def read_paths():
    """[Paths] from paths.ini in the tools root folder (or in the script folder)."""
    values = {}
    for folder in (os.path.dirname(SCRIPTDIR), SCRIPTDIR):
        p = ci_child(folder, "paths.ini")
        if not p:
            continue
        with open(p, "r", encoding="utf-8-sig", errors="replace") as f:
            for z in f:
                z = z.strip()
                if not z or z.startswith(";") or z.startswith("#") or z.startswith("["):
                    continue
                if "=" in z:
                    k, v = z.split("=", 1)
                    v = v.strip().rstrip("\\/")
                    if re.match(r"\.\.?([\\/]|$)", v):      # .\ and ..\ start at the QuickPlay folder
                        v = os.path.normpath(os.path.join(os.path.dirname(folder), v))
                    values[k.strip().lower()] = v
        break
    return values


def find_qp(paths):
    p = SCRIPTDIR
    for _ in range(6):
        dats = ci_child(p, "dats")
        if dats and ci_child(dats, "systems.dat"):
            return p
        new = os.path.dirname(p)
        if new == p:
            break
        p = new
    return paths.get("qpdir", "")


def ask(text):
    """Y/N question. Without a keyboard the answer is No."""
    if not sys.stdin or not sys.stdin.isatty():
        print(text + "N (no input possible)")
        return False
    while True:
        a = input(text).strip().lower()
        if a in ("y", "n"):
            return a == "y"
        print("  Please enter Y or N.")


def safe_name(s):
    return re.sub(r'[<>:"/\\|?*]', "_", s).strip(" .") or "System"


def relative_paths(dats):
    """True if QuickPlay saves its paths relative (settings.ini [Paths] Relative=1)"""
    p = ci_child(dats, "settings.ini")
    if not p:
        return False
    with open(p, "r", encoding=ENC) as f:
        return bool(re.search(r"^\[Paths\][^\[]*^Relative=1", f.read(), re.M | re.I))


def read_mapping():
    places = [(os.path.dirname(SCRIPTDIR), SYSTEM_TABLE), (SCRIPTDIR, MAPPING),
              (os.path.join(os.path.dirname(SCRIPTDIR), "Softlinks_QP_ES"), MAPPING)]
    for folder, name in places:
        p = ci_child(folder, name)
        if p:
            es = {}
            with open(p, "r", encoding="utf-8-sig", newline="") as f:
                for z in csv.DictReader(f, delimiter=";"):
                    n = (z.get("QP_name") or z.get("QP_neu") or "").strip()
                    e = (z.get("ES_name") or "").strip()
                    if n and e:
                        es[n.lower()] = e
            return es, p
    return {}, None


def find_systemart(esdir, theme):
    for base in (os.path.join(esdir, "themes"), os.path.join(esdir, "ES-DE", "themes")):
        t = ci_child(base, theme)
        if not t:
            continue
        d = os.path.join(t, "system", "systemart")
        if os.path.isdir(d):
            return d
    return None


def find_art(folder, es):
    for ext in EXTENSIONS:
        p = ci_child(folder, es + ext)
        if p:
            return p
    return None


def convert(src, dest):
    with Image.open(src) as im:
        im = im.convert("RGBA")
        out = Image.new("RGBA", im.size, BACKGROUND + (255,))
        out.alpha_composite(im)
        out.convert("RGB").save(dest, "PNG")


# ------------------------------------------------------------------ MediaPanelCfg.ini
def set_sysimages(lines, entries):
    """Set SysImage in [<system>-CFG] for each (system, path); missing sections are appended.
    lines: list of lines without line ends. Returns the new list."""
    wanted = {s.lower() + "-cfg": (s, p) for s, p in entries}
    out = []
    current = None
    done = set()

    def close_section():
        if current in wanted and current not in done:
            # section without a SysImage line: add it after the last non-empty line
            pos = len(out)
            while pos > 0 and out[pos - 1].strip() == "":
                pos -= 1
            out.insert(pos, "SysImage=" + wanted[current][1])
            done.add(current)

    for line in lines:
        m = re.match(r"^\s*\[(.+)\]\s*$", line)
        if m:
            close_section()
            current = m.group(1).strip().lower()
            out.append(line)
            continue
        if current in wanted and re.match(r"^\s*SysImage\s*=", line, re.I):
            if current not in done:
                out.append("SysImage=" + wanted[current][1])
                done.add(current)
            continue                          # drop duplicate SysImage lines
        out.append(line)
    close_section()

    for key, (s, p) in wanted.items():
        if key not in done:
            if out and out[-1].strip() != "":
                out.append("")
            out += ["[%s-CFG]" % s, "SysImage=" + p]
    return out


def read_sysimages(lines):
    """{system lower case: SysImage value} from the -CFG sections."""
    result = {}
    current = None
    for line in lines:
        m = re.match(r"^\s*\[(.+)-CFG\]\s*$", line, re.I)
        if m:
            current = m.group(1).strip().lower()
            continue
        if line.lstrip().startswith("["):
            current = None
            continue
        m = re.match(r"^\s*SysImage\s*=(.*)$", line, re.I)
        if current and m:
            result[current] = m.group(1).strip()
    return result


# ------------------------------------------------------------------ main
def main():
    ap = argparse.ArgumentParser(description="System images for QuickPlay from an ES-DE theme")
    ap.add_argument("--theme", default=THEME, help="ES-DE theme folder name (default: %s)" % THEME)
    ap.add_argument("--yes", action="store_true", help="do not ask, write the entries (keep other existing images)")
    args = ap.parse_args()

    print("=== Get System Images - %s ===" % datetime.datetime.now().strftime("%Y-%m-%d %H:%M"))
    paths = read_paths()
    qp = find_qp(paths)
    esdir = paths.get("esdir", "")
    if not qp:
        sys.exit("QuickPlay folder not found - set QPDir= in tools\\paths.ini")
    if not esdir:
        sys.exit("ES-DE folder not set - set ESDir= in tools\\paths.ini")
    art = find_systemart(esdir, args.theme)
    if not art:
        sys.exit("Theme pictures not found: %s\\themes\\%s\\system\\systemart" % (esdir, args.theme))
    mapping, mpath = read_mapping()
    if not mapping:
        sys.exit("%s not found in the tools folder" % SYSTEM_TABLE)

    dats = ci_child(qp, "dats")
    sysdat = ci_child(dats, "systems.dat")
    if not sysdat:
        sys.exit("systems.dat not found in " + dats)
    cfg = ci_child(dats, "MediaPanelCfg.ini") or os.path.join(dats, "MediaPanelCfg.ini")
    with open(sysdat, "r", encoding=ENC, errors="replace") as f:
        systems = [z.strip() for z in f if z.strip()]
    target = os.path.join(qp, TARGET_SUBDIR)

    print("QuickPlay   : " + qp)
    print("Theme       : " + art)
    print("Mapping     : " + mpath)
    print("Target      : " + target)
    print()

    lines = []
    if os.path.isfile(cfg):
        with open(cfg, "rb") as f:
            lines = f.read().decode(ENC, errors="replace").splitlines()
    existing = read_sysimages(lines)

    plan, no_es, no_art, other = [], [], [], []
    for s in systems:
        es = mapping.get(s.lower())
        if not es:
            no_es.append(s)
            continue
        src = find_art(art, es)
        if not src:
            no_art.append("%s (%s)" % (s, es))
            continue
        dest = os.path.join(target, safe_name(s) + ".png")
        old = existing.get(s.lower(), "")
        if re.match(r"\.\.?\\", old):            # relative to the QuickPlay folder
            old = os.path.normpath(os.path.join(qp, old))
        keep_old = bool(old) and os.path.normcase(old) != os.path.normcase(dest) and os.path.isfile(old)
        if keep_old:
            other.append(s)
        plan.append((s, src, dest, keep_old))

    print("Systems in systems.dat     : %d" % len(systems))
    print("Pictures found             : %d" % len(plan))
    if no_art:
        print("No picture in the theme    : %d" % len(no_art))
        for x in no_art:
            print("   - " + x)
    print("Without ES name (not used) : %d" % len(no_es))
    print()
    if not plan:
        print("Nothing to do.")
        return 0

    replace_other = False
    if other:
        print("%d systems already have another system image, e.g. %s" % (len(other), ", ".join(other[:3])))
        if not args.yes:
            replace_other = ask("Replace these images too? (Y/N) ")
    if not args.yes and not ask("Create %d pictures and enter them in MediaPanelCfg.ini? (Y/N) " % len(plan)):
        print("Cancelled - nothing changed.")
        return 0

    os.makedirs(target, exist_ok=True)
    entries, errors = [], 0
    relative = relative_paths(dats)
    for s, src, dest, keep_old in plan:
        try:
            convert(src, dest)
        except Exception as e:                              # noqa: BLE001 - report and go on
            print("   ERROR %s: %s" % (s, e))
            errors += 1
            continue
        if keep_old and not replace_other:
            continue
        if relative:
            dest = ".\\" + os.path.relpath(dest, qp)
        entries.append((s, dest))

    if entries:
        if os.path.isfile(cfg):
            shutil.copy2(cfg, cfg + ".bak_" + STAMP)
        new = set_sysimages(lines, entries)
        with open(cfg, "wb") as f:
            f.write(("\r\n".join(new) + "\r\n").encode(ENC, errors="replace"))

    print()
    print("Pictures created : %d (errors: %d)" % (len(plan) - errors, errors))
    print("SysImage entered : %d" % len(entries))
    if entries and os.path.isfile(cfg + ".bak_" + STAMP):
        print("Backup           : " + cfg + ".bak_" + STAMP)
    print()
    print("Restart QuickPlay to see the new system images.")
    print("Until then do not press OK in the Media Panel options - that would")
    print("save the old entries over the new ones.")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except KeyboardInterrupt:
        print("\nCancelled.")
        raise SystemExit(130)
