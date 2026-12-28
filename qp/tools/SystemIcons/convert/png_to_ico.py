#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
png_to_ico.py - converts all PNG files of a folder to icons for QuickPlay

Same method as get_system_icons.py (one folder up): square, scaled to 16, 24, 32
and 48 pixels, 32 bit with alpha channel and mask. Each <name>.png becomes
<name>.ico in the same folder; an existing .ico of the same name is replaced.

Usage:
    python png_to_ico.py [<folder>]      (without a folder: the folder of this script)
"""
import os
import sys

sys.dont_write_bytecode = True     # keep the tool folder clean
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import get_system_icons as g

# None: the colours of the pictures.  A colour: every icon in this colour,
# e.g. COLOUR = (0x7D, 0x87, 0x94) as back.png of QuickPlay
COLOUR = None


def main():
    folder = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    if not os.path.isdir(folder):
        sys.exit("Folder not found: " + folder)
    g.COLOUR = COLOUR
    pngs = sorted(n for n in os.listdir(folder) if n.lower().endswith(".png"))
    print("Folder : " + folder)
    print("PNG    : %d" % len(pngs))
    done = errors = 0
    for n in pngs:
        dest = os.path.join(folder, os.path.splitext(n)[0] + ".ico")
        try:
            g.make_icon(os.path.join(folder, n), dest)
            done += 1
        except Exception as e:                                  # one bad picture does not stop the rest
            errors += 1
            print("  ERROR %s: %s" % (n, e))
    print("%d icons made, %d errors." % (done, errors))
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
