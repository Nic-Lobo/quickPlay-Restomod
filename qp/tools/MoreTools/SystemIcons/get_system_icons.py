#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
get_system_icons.py - folder icons for the QuickPlay list tree from the RetroArch icons

Takes the system icons of RetroArch (folder SOURCE below, e.g. the
XMB theme systematic, in colour) and saves them as <QuickPlay>\\icons\\<QP system>.ico
(16, 24, 32 and 48 pixels).  With COLOUR set, the icons get one colour instead
(for the white icons of e.g. ozone or monochrome).
Then each folder below <QuickPlay>\\data gets the icon of its system (folders.ini,
[Icon] ChkIcon=1, CmbIcon=<file>), as with Folder Options -> Icon.
If RetroArch has a "-content" picture of the system too, it becomes
<QP system> - content.ico: the first folder of a system gets the system icon, its
subfolders of the same system the content icon.  The system of a
folder: the emulator of the first game in its ROMData.dat (system= in
dats\\emulators.ini); without a list the system in the folder name.

Which RetroArch icon belongs to which system: as QuickPlay finds the system of a
folder name (dats\\SystemAliases.ini, all words of the system name).  Exceptions
in OTHER_ICONS below.

Folders that already have another icon are only changed if you answer Y.
Close QuickPlay first, restart it afterwards to see the icons.

Usage:
    python get_system_icons.py [--source <folder>] [--yes]

Requires:
    pip install Pillow
"""
import argparse
import io
import os
import re
import struct
import sys
import unicodedata

sys.dont_write_bytecode = True     # keep the tool folder clean

try:
    from PIL import Image
except ImportError:
    sys.exit("Pillow is missing:  pip install Pillow")

# the RetroArch icon set, e.g. r"D:\RetroArch\assets\xmb\systematic\png" (or --source)
SOURCE = r""
# None: the colours of the icons.  A colour: every icon in this colour, e.g. for
# assets\ozone\png\icons: COLOUR = (0x7D, 0x87, 0x94) as back.png of QuickPlay
COLOUR = None
SIZES = (16, 24, 32, 48)
# QP system -> RetroArch icon name (without .png), several: the first one that exists;
# "" = no icon for this system
OTHER_ICONS = {
    "Arcade": ("MAME", "MAME 2003-Plus"),
    "Adobe Flash": "",
    "Nintendo Family Computer": "",
    "Images": "",
    "Music": "",
    "Video": "",
}
# RetroArch sets that are not the system itself; used only if there is nothing else
SECOND_CHOICE = ("source code", "non redump", "non-redump", "unofficial")
ENC = "latin-1"                          # QuickPlay config files are ANSI

SCRIPTDIR = os.path.dirname(os.path.abspath(__file__))


def ci_child(folder, name):
    try:
        for n in os.listdir(folder):
            if n.lower() == name.lower():
                return os.path.join(folder, n)
    except (OSError, TypeError):
        pass
    return None


def find_qp():
    p = SCRIPTDIR
    for _ in range(4):
        if ci_child(ci_child(p, "dats"), "systems.dat"):
            return p
        p = os.path.dirname(p)
    return ""


def norm(s):
    """As NormaliseSystemName in QuickPlay: lower case, no accents, words separated by one space."""
    s = unicodedata.normalize("NFKD", s).encode("ascii", "ignore").decode().lower()
    return " ".join(re.sub(r"[^a-z0-9]+", " ", s).split())


def read_lines(path):
    with open(path, "rb") as f:
        return f.read().decode(ENC, errors="replace").splitlines()


# ------------------------------------------------------------------ system of a name
class Detector:
    """The system for a name, as TQPSystemDetector in QuickPlay (without the short names)."""

    def __init__(self, systems, alias_file):
        self.systems = systems
        self.words = [(s, norm(s).split()) for s in systems]
        self.aliases = {}
        if alias_file:
            for z in read_lines(alias_file):
                z = z.strip()
                if "=" in z and not z.startswith((";", "[")):
                    a, b = z.split("=", 1)
                    if norm(a) and b.strip():
                        self.aliases[norm(a)] = b.strip()

    def detect(self, name):
        n = norm(name)
        if not n:
            return ""
        if n in self.aliases:
            return self.aliases[n]
        fw = n.split()
        joined = {a + b for a, b in zip(fw, fw[1:])}           # "VC 4000" for "VC4000"
        best, best_key = "", (0, 0)
        for s, sw in self.words:
            i, ok = 0, bool(sw)
            while i < len(sw):
                if sw[i] in fw or sw[i] in joined:
                    i += 1
                elif i + 1 < len(sw) and sw[i] + sw[i + 1] in fw:
                    i += 2
                else:
                    ok = False
                    break
            if ok and (len(sw), len(s)) > best_key:
                best, best_key = s, (len(sw), len(s))
        if best:
            return best
        one = [w for w in fw if len(w) >= 3 and w in self.aliases]
        if one:
            return self.aliases[max(one, key=len)]
        start = [k for k in self.aliases if n.startswith(k + " ")]
        return self.aliases[max(start, key=len)] if start else ""


def choose_icons(source, detector):
    """QP system -> RetroArch icon file."""
    found = {}
    for f in os.listdir(source):
        base, ext = os.path.splitext(f)
        if ext.lower() != ".png" or base.lower().endswith("-content"):
            continue
        s = detector.detect(base)
        if s:
            found.setdefault(s, []).append(base)
    result = {}
    for s in detector.systems:
        if s in OTHER_ICONS:
            names = OTHER_ICONS[s]
            for name in ((names,) if isinstance(names, str) else names):
                if name and ci_child(source, name + ".png"):
                    result[s] = ci_child(source, name + ".png")
                    break
            continue
        cands = found.get(s)
        if not cands:
            continue
        # the system itself first, then the most words of the system name, then
        # without (...), then the shortest name
        words = set(norm(s).split())
        best = min(cands, key=lambda c: (c.lower().startswith(SECOND_CHOICE),
                                         -len(words & set(norm(c).split())), "(" in c, len(c), c))
        result[s] = os.path.join(source, best + ".png")
    return result


def content_picture(src):
    """The "-content" picture next to a system picture, or None."""
    base, ext = os.path.splitext(os.path.basename(src))
    return ci_child(os.path.dirname(src), base + "-content" + ext)


# ------------------------------------------------------------------ icon file
def make_icon(src, dest):
    with Image.open(src) as im:
        im = im.convert("RGBA")
    side = max(im.size)
    square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    square.paste(im, ((side - im.width) // 2, (side - im.height) // 2))
    frames = []
    for size in SIZES:
        if COLOUR:
            img = Image.new("RGBA", (size, size), tuple(COLOUR) + (0,))
            img.putalpha(square.getchannel("A").resize((size, size), Image.LANCZOS))
        else:
            # premultiplied while scaling, so that the edges do not get dark
            img = square.convert("RGBa").resize((size, size), Image.LANCZOS).convert("RGBA")
        frames.append(img)
    write_ico(frames, dest)


def write_ico(frames, dest):
    """ICO with 32 bit bitmaps (alpha channel and mask), readable by every Windows version."""
    data = []
    for img in frames:
        w, h = img.size
        px = img.tobytes("raw", "BGRA")
        rows = [px[y * w * 4:(y + 1) * w * 4] for y in range(h)]
        xor = b"".join(reversed(rows))                     # bottom-up
        mask_row = ((w + 31) // 32) * 4
        mask = bytearray()
        for y in reversed(range(h)):
            row = bytearray(mask_row)
            for x in range(w):
                if rows[y][x * 4 + 3] < 128:                # transparent
                    row[x // 8] |= 0x80 >> (x % 8)
            mask += row
        head = struct.pack("<IiiHHIIiiII", 40, w, h * 2, 1, 32, 0, len(xor) + len(mask), 0, 0, 0, 0)
        data.append(head + xor + bytes(mask))
    out = io.BytesIO()
    out.write(struct.pack("<HHH", 0, 1, len(frames)))
    offset = 6 + 16 * len(frames)
    for img, d in zip(frames, data):
        w, h = img.size
        out.write(struct.pack("<BBBBHHII", w % 256, h % 256, 0, 0, 1, 32, len(d), offset))
        offset += len(d)
    for d in data:
        out.write(d)
    with open(dest, "wb") as f:
        f.write(out.getvalue())


# ------------------------------------------------------------------ folders.ini
def read_emulators(path):
    """emulator -> system of dats\\emulators.ini."""
    r, sec = {}, ""
    if path:
        for z in read_lines(path):
            t = z.strip()
            if t.startswith("[") and t.endswith("]"):
                sec = t[1:-1].lower()
            elif sec and t.lower().startswith("system="):
                r[sec] = t[7:].strip()
    return r


def list_system(folder, emulators):
    """System of the list in this folder: emulator of the first game of its ROMData.dat."""
    dat = ci_child(folder, "ROMData.dat")
    if not dat:
        return ""
    try:
        for z in read_lines(dat):
            f = z.split("\xac")                               # QuickPlay field separator
            if len(f) >= 6 and f[4].strip():
                return emulators.get(f[5].strip().lower(), "")
    except OSError:
        pass
    return ""


def folder_system(name, systems_norm):
    """The longest system name contained in the folder name (whole words)."""
    n = " %s " % norm(name)
    best = ""
    for s, sn in systems_norm:
        if sn and (" %s " % sn) in n and len(sn) > len(norm(best)):
            best = s
    return best


def read_icon(ini):
    """(ChkIcon, CmbIcon) of a folders.ini."""
    chk, cmb, sec = False, "", ""
    if os.path.isfile(ini):
        for z in read_lines(ini):
            t = z.strip()
            if t.startswith("["):
                sec = t.lower()
                continue
            if sec == "[icon]" and "=" in t:
                k, v = t.split("=", 1)
                if k.strip().lower() == "chkicon":
                    chk = v.strip() == "1"
                elif k.strip().lower() == "cmbicon":
                    cmb = v.strip()
    return chk, cmb


def write_icon(ini, icon):
    """Sets [Icon] ChkIcon=1, CmbIcon=<icon>; everything else of the file stays."""
    lines = read_lines(ini) if os.path.isfile(ini) else []
    out, sec, done = [], "", set()
    for z in lines:
        t = z.strip()
        if t.startswith("["):
            if sec == "[icon]":
                out += missing_keys(done, icon)
            sec = t.lower()
        elif sec == "[icon]" and "=" in t:
            k = t.split("=", 1)[0].strip().lower()
            if k == "chkicon":
                z, _ = "ChkIcon=1", done.add(k)
            elif k == "cmbicon":
                z, _ = "CmbIcon=" + icon, done.add(k)
        out.append(z)
    if sec == "[icon]":
        out += missing_keys(done, icon)
    elif not any(z.strip().lower() == "[icon]" for z in lines):
        if out and out[-1].strip():
            out.append("")
        out += ["[Icon]", "ChkIcon=1", "CmbIcon=" + icon]
    with open(ini, "wb") as f:
        f.write(("\r\n".join(out) + "\r\n").encode(ENC, errors="replace"))


def missing_keys(done, icon):
    r = []
    if "chkicon" not in done:
        r.append("ChkIcon=1")
    if "cmbicon" not in done:
        r.append("CmbIcon=" + icon)
    return r


def safe_name(s):
    return re.sub(r'[<>:"/\\|?*]', "_", s).strip(" .") or "System"


def ask(text):
    if not sys.stdin or not sys.stdin.isatty():
        print(text + "N (no input possible)")
        return False
    while True:
        a = input(text).strip().lower()
        if a in ("y", "n"):
            return a == "y"
        print("  Please enter Y or N.")


# ------------------------------------------------------------------ main
def main():
    ap = argparse.ArgumentParser(description="Folder icons for QuickPlay from the RetroArch icons")
    ap.add_argument("--source", default=SOURCE, help="folder with the RetroArch icons (PNG)")
    ap.add_argument("--yes", action="store_true", help="no questions")
    args = ap.parse_args()

    qp = find_qp()
    if not qp:
        sys.exit("QuickPlay folder not found (the script must be in <QuickPlay>\\tools\\...)")
    if not args.source:
        sys.exit("No icon folder: set SOURCE at the top of get_system_icons.py or use --source")
    if not os.path.isdir(args.source):
        sys.exit("Icons not found: " + args.source)
    dats = ci_child(qp, "dats")
    systems = [z.strip() for z in read_lines(ci_child(dats, "systems.dat")) if z.strip()]
    detector = Detector(systems, ci_child(dats, "SystemAliases.ini"))
    icons = choose_icons(args.source, detector)

    print("QuickPlay   : " + qp)
    print("Source      : " + args.source)
    print("Systems     : %d, with an icon: %d" % (len(systems), len(icons)))
    print()

    # folders below data
    data = ci_child(qp, "data") or os.path.join(qp, "data")
    systems_norm = [(s, norm(s)) for s in icons]
    emulators = read_emulators(ci_child(dats, "emulators.ini"))
    contents = {s: c for s, c in ((s, content_picture(src)) for s, src in icons.items()) if c}
    plan, other, folder_of = [], [], {}
    for root, dirs, _ in os.walk(data):
        for d in dirs:
            path = os.path.join(root, d)
            s = list_system(path, emulators)
            if s not in icons:
                s = folder_system(d, systems_norm) or detector.detect(d)
            if s not in icons:
                continue
            folder_of[path] = s
            # a subfolder of a folder with the same system: the content icon
            if folder_of.get(root) == s and s in contents:
                icon = safe_name(s) + " - content.ico"
            else:
                icon = safe_name(s) + ".ico"
            chk, cmb = read_icon(os.path.join(path, "folders.ini"))
            if chk and cmb.lower() == icon.lower():
                continue                                     # already set
            keep = chk and bool(cmb) and os.path.isfile(os.path.join(qp, "icons", cmb))
            plan.append((path, s, icon, keep))
            if keep:
                other.append(path)
    for path, s, icon, keep in plan:
        print("  %-45s %s%s" % (os.path.relpath(path, data), icon, "  (has another icon)" if keep else ""))
    print()
    print("Icons to create : %d (+ %d content)   folders to change: %d" % (len(icons), len(contents), len(plan)))

    replace_other = False
    if other and not args.yes:
        replace_other = ask("%d folders already have another icon. Replace it? (Y/N) " % len(other))
    elif other:
        replace_other = True
    if not args.yes and not ask("Create the icons and enter them in the folders? (Y/N) "):
        print("Cancelled - nothing changed.")
        return 0

    target = os.path.join(qp, "icons")
    os.makedirs(target, exist_ok=True)
    errors = 0
    for s, src in sorted(icons.items()):
        try:
            make_icon(src, os.path.join(target, safe_name(s) + ".ico"))
            if s in contents:
                make_icon(contents[s], os.path.join(target, safe_name(s) + " - content.ico"))
        except Exception as e:                                  # one bad picture does not stop the rest
            errors += 1
            print("  ERROR %s: %s" % (s, e))
    changed = 0
    for path, s, icon, keep in plan:
        if keep and not replace_other:
            continue
        try:
            write_icon(os.path.join(path, "folders.ini"), icon)
            changed += 1
        except OSError as e:
            errors += 1
            print("  ERROR %s: %s" % (path, e))
    print()
    print("%d icons in %s, %d folders changed, %d errors." % (len(icons) - errors, target, changed, errors))
    print("Restart QuickPlay to see the icons.")
    return 1 if errors else 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except KeyboardInterrupt:
        print("\nCancelled.")
        raise SystemExit(130)
