#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
assign_icons.py - gives the folders of the QuickPlay list tree the icons of this folder

Each icon whose name is a system of dats\\systems.dat (e.g. "Atari 800.ico";
characters that are not allowed in file names are "_", as in "Commodore Plus_4.ico")
becomes the icon of the folders below <QuickPlay>\\data with this system:
folders.ini, [Icon] ChkIcon=1, CmbIcon=<file>, as with Folder Options -> Icon.

The system of a folder: the emulator of the first game in its ROMData.dat (system= in
dats\\emulators.ini); a folder without a list: the system name in the folder name.
If there is a "<system> - content.ico" too, the first folder of a system gets the
system icon, its subfolders of the same system the content icon.
Folders that already have another existing icon are listed; they are only changed if
you answer Y.

The script has to be in <QuickPlay>\\icons. Close QuickPlay first, restart it afterwards.
Start it with assign_icons.bat.
"""
import os
import re
import sys

ENC = "latin-1"                                          # ANSI files; latin-1 keeps every byte as it is


def file_name(system):
    return re.sub(r'[<>:"/\\|?*]', "_", system).strip(" .").lower()


def norm(s):
    return " ".join(re.sub(r"[^a-z0-9]+", " ", s.lower()).split())


def read_lines(path):
    with open(path, "rb") as f:
        return f.read().decode(ENC, errors="replace").splitlines()


def ci_child(folder, name):
    try:
        for n in os.listdir(folder):
            if n.lower() == name.lower():
                return os.path.join(folder, n)
    except OSError:
        pass
    return None


def read_emulators(path):
    """emulator -> system of dats\\emulators.ini."""
    r, sec = {}, ""
    for z in read_lines(path) if path else []:
        t = z.strip()
        if t.startswith("[") and t.endswith("]"):
            sec = t[1:-1].lower()
        elif sec and t.lower().startswith("system="):
            r[sec] = t[7:].strip()
    return r


def list_system(folder, emulators):
    """System of the list in this folder: emulator of the first game of its ROMData.dat."""
    dat = ci_child(folder, "ROMData.dat")
    if dat:
        for z in read_lines(dat):
            f = z.split("\xac")                               # QuickPlay field separator
            if len(f) >= 6 and f[4].strip():
                return emulators.get(f[5].strip().lower(), "")
    return ""


def name_system(name, systems):
    """The longest system name contained in the folder name (whole words)."""
    n, best = " %s " % norm(name), ""
    for s in systems:
        if norm(s) and (" %s " % norm(s)) in n and len(s) > len(best):
            best = s
    return best


def read_icon(ini):
    """(ChkIcon, CmbIcon) of a folders.ini."""
    chk, cmb, sec = False, "", ""
    for z in read_lines(ini) if os.path.isfile(ini) else []:
        t = z.strip()
        if t.startswith("["):
            sec = t.lower()
        elif sec == "[icon]" and "=" in t:
            k, v = t.split("=", 1)
            if k.strip().lower() == "chkicon":
                chk = v.strip() == "1"
            elif k.strip().lower() == "cmbicon":
                cmb = v.strip()
    return chk, cmb


def write_icon(ini, icon):
    """Sets [Icon] ChkIcon=1, CmbIcon=<icon>; everything else of the file stays."""
    lines = read_lines(ini) if os.path.isfile(ini) else []
    out, sec, keys, found = [], "", set(), False

    def rest():
        return (["ChkIcon=1"] if "chkicon" not in keys else []) + \
               (["CmbIcon=" + icon] if "cmbicon" not in keys else [])

    for z in lines:
        t = z.strip()
        if t.startswith("["):
            if sec == "[icon]":
                out += rest()
            sec = t.lower()
            found = found or sec == "[icon]"
        elif sec == "[icon]" and "=" in t:
            k = t.split("=", 1)[0].strip().lower()
            if k == "chkicon":
                z = "ChkIcon=1"
                keys.add(k)
            elif k == "cmbicon":
                z = "CmbIcon=" + icon
                keys.add(k)
        out.append(z)
    if sec == "[icon]":
        out += rest()
    elif not found:
        if out and out[-1].strip():
            out.append("")
        out += ["[Icon]", "ChkIcon=1", "CmbIcon=" + icon]
    with open(ini, "wb") as f:
        f.write(("\r\n".join(out) + "\r\n").encode(ENC, errors="replace"))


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


def main():
    folder = os.path.dirname(os.path.abspath(__file__))
    qp = os.path.dirname(folder)
    dats, data = os.path.join(qp, "dats"), os.path.join(qp, "data")
    for path in (os.path.join(dats, "systems.dat"), data):
        if not os.path.exists(path):
            sys.exit("Not found: %s\nThe script has to be in <QuickPlay>\\icons." % path)
    systems = [z.strip() for z in read_lines(os.path.join(dats, "systems.dat")) if z.strip()]
    emulators = read_emulators(ci_child(dats, "emulators.ini"))

    # icons with a system: {system: file name}
    files = {n.lower(): n for n in os.listdir(folder) if n.lower().endswith(".ico")}
    icons, contents = {}, {}
    for s in systems:
        n = files.get(file_name(s) + ".ico")
        if n:
            icons[s] = n
            c = files.get(file_name(s) + " - content.ico")
            if c:
                contents[s] = c

    changed, other, same, folder_of = 0, [], 0, {}
    for root, dirs, _ in os.walk(data):
        for d in dirs:
            path = os.path.join(root, d)
            s = list_system(path, emulators)
            if s not in icons:
                s = name_system(d, icons)
            if not s:
                continue
            folder_of[path] = s
            # a subfolder of a folder with the same system: the content icon
            icon = contents[s] if folder_of.get(root) == s and s in contents else icons[s]
            ini = os.path.join(path, "folders.ini")
            chk, cmb = read_icon(ini)
            if chk and cmb.lower() == icon.lower():
                same += 1
                continue
            if chk and cmb and ci_child(folder, cmb):
                other.append((path, icon, cmb))
                continue
            write_icon(ini, icon)
            changed += 1

    print("Icons with a system   : %d (content icons: %d)" % (len(icons), len(contents)))
    print("Folders changed       : %d" % changed)
    print("Folders already right : %d" % same)
    if other:
        print()
        print("Folders with another icon: %d" % len(other))
        for path, new, old in other:
            print("   %-50s %s -> %s" % (os.path.relpath(path, data), old, new))
        if ask("Replace these icons? (Y/N) "):
            for path, new, old in other:
                write_icon(os.path.join(path, "folders.ini"), new)
            print("Folders changed       : %d" % len(other))
        else:
            print("These folders keep their icon.")
    print("Restart QuickPlay to see the icons.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
