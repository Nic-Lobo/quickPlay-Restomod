#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
assign_sysimages.py - enters the pictures of this folder as system images in QuickPlay

Each picture whose name is a system of dats\\systems.dat becomes the SysImage of that system in
dats\\MediaPanelCfg.ini. Characters that are not allowed in file names are "_", as in
"Commodore Plus_4.png". Systems without a picture here keep their entry.

The script has to be in <QuickPlay>\\images\\<folder>, normally images\\SysImages.
Backup: dats\\MediaPanelCfg.ini.bak_<time>. Start it with assign_sysimages.bat.
"""
import datetime
import os
import re
import shutil
import sys

EXTENSIONS = (".png", ".jpg", ".jpeg", ".gif", ".bmp")   # several pictures of a system: the first type wins
ENC = "latin-1"                                          # ANSI files; latin-1 keeps every byte as it is


def file_name(system):
    return re.sub(r'[<>:"/\\|?*]', "_", system).strip(" .").lower()


def main():
    folder = os.path.dirname(os.path.abspath(__file__))
    dats = os.path.join(os.path.dirname(os.path.dirname(folder)), "dats")
    cfg = os.path.join(dats, "MediaPanelCfg.ini")
    for path in (os.path.join(dats, "systems.dat"), cfg):
        if not os.path.isfile(path):
            sys.exit("Not found: %s\nThe script has to be in <QuickPlay>\\images\\SysImages." % path)
    with open(os.path.join(dats, "systems.dat"), "r", encoding=ENC) as f:
        systems = {file_name(z.strip()): z.strip() for z in f if z.strip()}
    with open(cfg, "r", encoding=ENC, newline="") as f:
        lines = f.read().splitlines()

    pictures, unknown = {}, []                           # {"[system-cfg]": (system, path)}
    for ext in EXTENSIONS:
        for name in sorted(os.listdir(folder)):
            base, e = os.path.splitext(name)
            if e.lower() != ext:
                continue
            # file names are Unicode, the QuickPlay files ANSI
            system = systems.get(base.encode("cp1252", "replace").decode(ENC).lower())
            if system is None:
                unknown.append(name)
            else:
                path = os.path.join(folder, name).encode("cp1252", "replace").decode(ENC)
                pictures.setdefault("[%s-cfg]" % system.lower(), (system, path))

    out, done, section = [], set(), ""
    for z in lines:
        if z.startswith("["):
            section = z.strip().lower()
        if section in pictures:
            new = "SysImage=" + pictures[section][1]
            if z.lower().startswith("sysimage="):
                continue                                 # written directly below the section name
            out.append(z)
            if z.startswith("["):
                out.append(new)
                done.add(section)
            continue
        out.append(z)
    for key in pictures:
        if key not in done:
            out += ["", "[%s-CFG]" % pictures[key][0], "SysImage=" + pictures[key][1]]

    old = current(lines)
    changed = sum(old.get(k) != p for k, (_s, p) in pictures.items())
    print("Pictures with a system : %d" % len(pictures))
    print("Entries changed        : %d" % changed)
    for name in unknown:
        print("   no system with this name: " + name)
    if changed:
        backup = cfg + ".bak_" + datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
        shutil.copy2(cfg, backup)
        with open(cfg, "w", encoding=ENC, newline="") as f:
            f.write("\r\n".join(out) + "\r\n")
        print("Backup                 : " + backup)
        print("\nIf QuickPlay is running, restart it now. Do not press OK in the Media Panel")
        print("Options before - that would save the old entries again.")


def current(lines):
    """{"[system-cfg]": SysImage} as it is in the file."""
    result, section = {}, ""
    for z in lines:
        if z.startswith("["):
            section = z.strip().lower()
        elif z.lower().startswith("sysimage="):
            result[section] = z.split("=", 1)[1].strip()
    return result


if __name__ == "__main__":
    main()
