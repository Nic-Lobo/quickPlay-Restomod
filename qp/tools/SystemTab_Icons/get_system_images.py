#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
get_system_images.py - system images for the QuickPlay media panel from an ES-DE theme

Part of System Tab and Icons (system_tab_icons.py) and of 1 Click QP to ES. Converts the system pictures
of an ES-DE theme (<ESDir>\\themes\\linear-es-de\\system\\systemart\\<es name>.webp) to PNG
(transparent, or on the colour BACKGROUND below), <QuickPlay>\\images\\SysImages\\<QP system>.png,
and enters pictures as SysImage of their system in the lines of MediaPanelCfg.ini.

The QP system -> ES short name assignment comes from the central table
<QuickPlay>\\dats\\system_mapping.csv.

Requires:
    pip install Pillow
"""
import csv
import os
import re
import sys

try:
    from PIL import Image
except ImportError:
    sys.exit("Pillow is missing. Install it with:  pip install Pillow")

THEME = "linear-es-de"
BACKGROUND = False                       # False: transparent background; a colour behind the
                                         # transparent parts, e.g. (0xC8, 0xC8, 0xC8) for grey
TARGET_SUBDIR = os.path.join("images", "SysImages")
SYSTEM_TABLE = "system_mapping.csv"   # central table in <QuickPlay>\\dats
EXTENSIONS = (".webp", ".png", ".jpg", ".jpeg")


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


def safe_name(s):
    return re.sub(r'[<>:"/\\|?*]', "_", s).strip(" .") or "System"


def read_mapping(qp):
    p = ci_child(ci_child(qp, "dats") or os.path.join(qp, "dats"), SYSTEM_TABLE)
    if not p:
        return {}, None
    es = {}
    with open(p, "r", encoding="utf-8-sig", newline="") as f:
        for z in csv.DictReader(f, delimiter=";"):
            n = (z.get("QP_name") or "").strip()
            e = (z.get("ES_name") or "").strip()
            if n and e:
                es[n.lower()] = e
    return es, p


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
        if not BACKGROUND:
            im.save(dest, "PNG")
            return
        out = Image.new("RGBA", im.size, tuple(BACKGROUND) + (255,))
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


# ------------------------------------------------------------------ get
def plan(source, qp, systems):
    """([(system, source file, target file), ...], [systems without a picture])"""
    mapping, _ = read_mapping(qp)
    target = os.path.join(qp, TARGET_SUBDIR)
    found, missing = [], []
    for s in systems:
        es = mapping.get(s.lower())
        src = find_art(source, es) if es else None
        if src:
            found.append((s, src, os.path.join(target, safe_name(s) + ".png")))
        else:
            missing.append(s)
    return found, missing
