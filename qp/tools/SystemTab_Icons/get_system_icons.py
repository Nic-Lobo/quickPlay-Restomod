#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
get_system_icons.py - icons for the QuickPlay list tree from the RetroArch icons

Part of System Tab and Icons (system_tab_icons.py). Converts the system icons of RetroArch (e.g. the
XMB theme systematic, in colour) to <QuickPlay>\\icons\\<QP system>.ico (16, 24, 32 and
48 pixels).  With COLOUR set, the icons get one colour instead (for the white icons of e.g.
ozone or monochrome).  A "-content" picture becomes <QP system> - content.ico.
icons\\assign_icons.py gives the folders of the list tree these icons.

Which RetroArch icon belongs to which system: as QuickPlay finds the system of a
folder name (dats\\SystemAliases.ini, all words of the system name).  Exceptions
in OTHER_ICONS below.

Requires:
    pip install Pillow
"""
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


def ci_child(folder, name):
    try:
        for n in os.listdir(folder):
            if n.lower() == name.lower():
                return os.path.join(folder, n)
    except (OSError, TypeError):
        pass
    return None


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


def safe_name(s):
    return re.sub(r'[<>:"/\\|?*]', "_", s).strip(" .") or "System"


# ------------------------------------------------------------------ get
def plan(source, qp, systems):
    """([(system, source file, target file), ...], [systems without an icon])"""
    detector = Detector(systems, ci_child(ci_child(qp, "dats"), "SystemAliases.ini"))
    icons = choose_icons(source, detector)
    target = os.path.join(qp, "icons")
    found = []
    for s in systems:
        if s in icons:
            found.append((s, icons[s], os.path.join(target, safe_name(s) + ".ico")))
            content = content_picture(icons[s])
            if content:
                found.append((s, content, os.path.join(target, safe_name(s) + " - content.ico")))
    return found, [s for s in systems if s not in icons]
