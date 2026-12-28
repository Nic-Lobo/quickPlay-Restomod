#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
get_system_icons.py - icons for the QuickPlay list tree from the RetroArch icons

Part of System Tab and Icons (system_tab_icons.py). Converts the system icons of RetroArch (e.g. the
XMB theme systematic, in colour) to <QuickPlay>\\icons\\<QP system>.ico (16, 24, 32 and
48 pixels).  With COLOUR set, the icons get one colour instead (for the white icons of e.g.
ozone or monochrome).  A "-content" picture becomes <QP system> - content.ico.
icons\\assign_icons.py gives the folders of the list tree these icons.

Which RetroArch icon belongs to which system: the rules of the system detection
(detect_system in Infoscraper_QP\\infoscraper_qp.py, the same as in the Multi-Directory
Scan).  Exceptions in OTHER_ICONS below.

Requires:
    pip install Pillow
"""
import io
import os
import re
import struct
import sys

sys.dont_write_bytecode = True     # keep the tool folder clean

try:
    from PIL import Image
except ImportError:
    sys.exit("Pillow is missing:  pip install Pillow")

import get_system_info as gt                                             # noqa: E402
sq = gt.sq                               # infoscraper_qp: the common system detection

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


def ci_child(folder, name):
    try:
        for n in os.listdir(folder):
            if n.lower() == name.lower():
                return os.path.join(folder, n)
    except (OSError, TypeError):
        pass
    return None


# ------------------------------------------------------------------ icon of a system
def choose_icons(source, qp, systems):
    """QP system -> RetroArch icon file."""
    names = gt.Names(qp)
    found = {}
    for f in os.listdir(source):
        base, ext = os.path.splitext(f)
        if ext.lower() != ".png" or base.lower().endswith("-content"):
            continue
        s = sq.detect_system(base, systems, names.es, names.aliases)
        if s:
            found.setdefault(s, []).append(base)
    result = {}
    for s in systems:
        if s in OTHER_ICONS:
            other = OTHER_ICONS[s]
            for name in ((other,) if isinstance(other, str) else other):
                if name and ci_child(source, name + ".png"):
                    result[s] = ci_child(source, name + ".png")
                    break
            continue
        cands = found.get(s)
        if not cands:
            continue
        # the system itself first, then the most words of the system name, then
        # without (...), then the shortest name
        words = set(sq.plain_words(s).split())
        best = min(cands, key=lambda c: (c.lower().startswith(SECOND_CHOICE),
                                         -len(words & set(sq.plain_words(c).split())), "(" in c, len(c), c))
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
    icons = choose_icons(source, qp, systems)
    target = os.path.join(qp, "icons")
    found = []
    for s in systems:
        if s in icons:
            found.append((s, icons[s], os.path.join(target, safe_name(s) + ".ico")))
            content = content_picture(icons[s])
            if content:
                found.append((s, content, os.path.join(target, safe_name(s) + " - content.ico")))
    return found, [s for s in systems if s not in icons]
