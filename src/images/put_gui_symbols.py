#!/usr/bin/env python3
"""Puts the 16x16 symbols of QuickPlay's tool bars and menus from
gui_symbols.png into the main form (ImageList1).  The grey ones for disabled
buttons are made by QuickPlay itself.

    Double click put_gui_symbols.bat, or:
    python put_gui_symbols.py [form file, default: ..\\fMain.dfm]

Close the form in Delphi first, else Delphi may write the old pictures back.

gui_symbols.png: 33 symbols side by side, in the order of their ImageIndex. It
can be edited with any pixel editor that keeps transparency. They are the
symbols of the original QuickPlay without their white fringe.
Needs Python 3 with Pillow, and only after the picture was changed."""
import os, re, struct, sys
from PIL import Image, ImageChops


def image_list(images):
    """the image list as Delphi stores it for ColorDepth = cd32Bit"""
    cols, rows = 4, 9                      # 36 places, 4 per row
    sheet = Image.new("RGBA", (cols * 16, rows * 16))
    for i, im in enumerate(images):
        sheet.paste(im, (i % cols * 16, i // cols * 16))
    # Windows expects the colours in the stored list already multiplied with their
    # transparency.  Without that, half transparent pixels got wrong colours.
    r, g, b, a = sheet.split()
    sheet = Image.merge("RGBA", [ImageChops.multiply(c, a) for c in (r, g, b)] + [a])
    w, h = sheet.size
    head = struct.pack("<7HIH4H", 0x4C49, 0x0101, len(images), 35, 4, 16, 16,
                       0xFFFFFFFF, 0x1021, *[0xFFFF] * 4)
    px = sheet.transpose(Image.FLIP_TOP_BOTTOM)
    color = px.tobytes("raw", "BGRA")
    bmp = (struct.pack("<2sIHHI", b"BM", 54, 0, 0, 54) +
           struct.pack("<IiiHHIIiiII", 40, w, h, 1, 32, 0, len(color), 0, 0, 0, 0) + color)
    mask = px.getchannel("A").point(lambda a: 0 if a >= 128 else 255).convert("1", dither=0).tobytes()
    mbmp = (struct.pack("<2sIHHI", b"BM", 62, 0, 0, 62) +
            struct.pack("<IiiHHIIiiII", 40, w, h, 1, 1, 0, len(mask), 0, 0, 0, 0) +
            bytes((0, 0, 0, 0, 255, 255, 255, 0)) + mask)
    return head + bmp + mbmp + bytes(22)


def write_dfm(path, name, data):
    raw = open(path, encoding="latin-1", newline="").read()
    nl = "\r\n" if "\r\n" in raw else "\n"
    hexa = data.hex().upper()
    lines = [hexa[i:i + 64] for i in range(0, len(hexa), 64)]
    block = nl.join("      " + x for x in lines) + "}"
    new, n = re.subn(
        r"(  object " + name + r": TImageList\r?\n)(?:    ColorDepth = cd32Bit\r?\n)?((?:    \w+ = \d+\r?\n)*    Bitmap = \{\r?\n)[^}]*\}",
        lambda m: m.group(1) + "    ColorDepth = cd32Bit" + nl + m.group(2) + block, raw)
    assert n == 1, name + " not found"
    open(path, "w", encoding="latin-1", newline="").write(new)


if __name__ == "__main__":
    here = os.path.dirname(os.path.abspath(__file__))
    form = sys.argv[1] if len(sys.argv) > 1 else os.path.normpath(os.path.join(here, "..", "fMain.dfm"))
    strip = Image.open(os.path.join(here, "gui_symbols.png")).convert("RGBA")
    if strip.size != (33 * 16, 16):
        sys.exit(f"gui_symbols.png must be {33 * 16} x 16 pixels, it is {strip.width} x {strip.height}.")
    symbols = [strip.crop((x, 0, x + 16, 16)) for x in range(0, strip.width, 16)]
    write_dfm(form, "ImageList1", image_list(symbols))
    print(f"{len(symbols)} symbols written to {form}")
