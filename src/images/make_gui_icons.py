"""Draws the 16x16 symbols of QuickPlay's tool bars and menus (ImageList1 in
src/fMain.dfm) as SVG and writes them into the form, 32 bit with transparency.
ImageListOff gets a grey version of each for disabled buttons and menu items.

    python make_gui_icons.py <src/fMain.dfm> [preview.png]

Needs Python 3 with cairosvg and Pillow. Only needed to change the symbols."""
import io, re, struct, sys
import cairosvg
from PIL import Image

# colours that can be seen on a light and on a dark background
FO, FF, FL = "#b5822a", "#efbf55", "#f9d98a"      # folder: outline, front, light
BO, BF, BL = "#2b6cb8", "#4f9ae6", "#9dcbf7"      # blue
PO, PF = "#6a5dc0", "#a79cf0"                     # violet
RE, RD = "#e5484d", "#b02a30"                     # red
GR, GD = "#3fae5a", "#2a8242"                     # green
GY, GO, GL = "#98a1ae", "#6d7683", "#d5dae1"      # grey
YE, YO = "#f7c531", "#c08a12"                     # yellow


def folder(front=FF, light=FL, line=FO):
    return (f'<path d="M1.5 12.5v-9h4.2l1.5 1.8h6.3v2.2" fill="{light}" stroke="{line}" stroke-linejoin="round"/>'
            f'<path d="M1.5 13.5l2.4-6h11l-2.4 6z" fill="{front}" stroke="{line}" stroke-linejoin="round"/>')


def closed(front=FF, line=FO):
    return (f'<path d="M1.5 13.5v-10h4.5l1.5 2h7v8z" fill="{front}" stroke="{line}" stroke-linejoin="round"/>')


def lens(x, y, r, hx, hy):
    return (f'<path d="M{x+r*.7} {y+r*.7}L{hx} {hy}" stroke="#d98a3d" stroke-width="2.4" stroke-linecap="round"/>'
            f'<circle cx="{x}" cy="{y}" r="{r}" fill="#cfe8fb" stroke="{BO}" stroke-width="1.3"/>'
            f'<path d="M{x-r*.45} {y-.2}a{r*.5} {r*.5} 0 0 1 {r*.45} -{r*.45}" stroke="#fff" fill="none"/>')


def question(x, y, s, col, w=1.9):
    """a question mark, about 5 x 9 times s"""
    return (f'<g transform="translate({x} {y}) scale({s})"><path d="M.6 2.6a2.2 2.2 0 1 1 3.3 1.9c-.9.5-1.2.9-1.2 1.9" '
            f'fill="none" stroke="{col}" stroke-width="{w}" stroke-linecap="round"/>'
            f'<circle cx="2.7" cy="8.9" r="1.15" fill="{col}"/></g>')


def with_question(body, colour):
    """body with a question mark on the right (same shape for both symbols)"""
    return body + question(9.6, 2.6, 1.2, colour, 1.9)


def cross(a, b, w=2.4):
    return f'<path d="M{a} {a}L{b} {b}M{b} {a}L{a} {b}" stroke="{RE}" stroke-width="{w}" stroke-linecap="round"/>'


CHIP = (f'<path d="M4.5 2v2M8 2v2M11.5 2v2M4.5 12v2M8 12v2M11.5 12v2" stroke="{YO}" stroke-width="1.6"/>'
        f'<rect x="1.5" y="3.5" width="13" height="9" rx="1" fill="#7d8794" stroke="{GO}"/>'
        f'<path d="M2.5 4.5h11" stroke="#b4bcc7"/><circle cx="4.3" cy="10" r="1" fill="{GL}"/>')
PLAY = f'<path d="M3.5 2.3v11.4c0 .6.5.9 1 .6l9-5.6c.5-.3.5-1 0-1.3l-9-5.7c-.5-.3-1 0-1 .6z" fill="{PF}" stroke="{PO}" stroke-width="1.2"/>'


def gear(cx, cy, ro, ri, hole, n=8):
    import math
    pts = []
    for k in range(n):
        for da, r in ((-.28, ri), (-.17, ro), (.17, ro), (.28, ri)):
            a = 2 * math.pi * (k + da) / n
            pts.append(f"{cx + r*math.sin(a):.2f} {cy - r*math.cos(a):.2f}")
    return (f'<path fill-rule="evenodd" d="M{"L".join(pts)}z M{cx-hole} {cy}a{hole} {hole} 0 1 0 {2*hole} 0a{hole} {hole} 0 1 0 -{2*hole} 0z" '
            f'fill="{PF}" stroke="{PO}" stroke-width=".9" stroke-linejoin="round"/>')


ICONS = [
    # 0 explore the ROM folder
    folder(),
    # 1 blue folder
    folder(BF, BL, BO),
    # 2 window / program
    f'<rect x="1.5" y="2.5" width="13" height="11" rx="1" fill="#f4f6f9" stroke="{GO}"/><path d="M2 3h12v3H2z" fill="{BF}"/>'
    f'<path d="M9 4.5h1M11.2 4.5h1" stroke="#fff" stroke-width="1.2"/><path d="M4 8.5h8M4 10.5h5" stroke="{GY}"/>',
    # 3 delete
    cross(3.3, 12.7, 2.6),
    # 4 new folder
    folder() + f'<path d="M12 .8v6M9 3.8h6" stroke="{GD}" stroke-width="3.4"/><path d="M12 1.2v5.2M9.4 3.8h5.2" stroke="#58cf76" stroke-width="1.8"/>',
    # 5 scan for ROMs
    closed() + lens(9, 8, 3.6, 14.3, 14),
    # 6 run
    PLAY,
    # 7 random game from this folder
    with_question(f'<path d="M.7 2.3v11.4c0 .6.5.9 1 .6l8.5-5.6c.5-.3.5-1 0-1.3l-8.5-5.7c-.5-.3-1 0-1 .6z" fill="{PF}" stroke="{PO}" stroke-width="1.2"/>', "#f2a531"),
    # 8 random game from any folder
    with_question(f'<path d="M.5 13.5v-10h4l1.5 2h4.5v8z" fill="{FF}" stroke="{FO}" stroke-linejoin="round"/>', "#ff5358"),
    # 9 options
    gear(8, 8, 7.1, 5.4, 2.3),
    # 10 emulators: joystick
    f'<path d="M8 4v6" stroke="{GY}" stroke-width="1.8"/><circle cx="8" cy="3.4" r="2.5" fill="{RE}" stroke="{RD}" stroke-width=".8"/>'
    f'<path d="M3.5 9.5h9l2 4h-13z" fill="#7d8794" stroke="{GO}" stroke-linejoin="round"/><circle cx="11.2" cy="11.5" r="1" fill="{YE}"/>',
    # 11 exit
    f'<rect x="1.2" y="1.2" width="13.6" height="13.6" rx="2.5" fill="{RE}" stroke="{RD}" stroke-width=".8"/>'
    f'<path d="M5.4 5a4.2 4.2 0 1 0 5.2 0M8 3.3v4.6" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round"/>',
    # 12 find emulators: torch
    f'<path d="M8 8l6 6" stroke="{GO}" stroke-width="3.2" stroke-linecap="round"/><path d="M6.2 9.8l3.6-3.6" stroke="{GY}" stroke-width="2.2" stroke-linecap="round"/>'
    f'<path d="M2.4 6.6L1 5.8M4 4L2.4 2.4M6.6 2.4L5.8 1" stroke="{YE}" stroke-width="1.5" stroke-linecap="round"/><path d="M4.8 8.4l3.6-3.6-1.8-.6-2.4 2.4z" fill="{YE}" stroke="{YO}" stroke-width=".7"/>',
    # 13 favourites
    f'<path d="M8 1.3l2 4.4 4.8.5-3.6 3.2 1 4.8L8 11.8l-4.2 2.4 1-4.8L1.2 6.2 6 5.7z" fill="{YE}" stroke="{YO}" stroke-linejoin="round"/>',
    # 14 find
    lens(6.3, 6.3, 4.6, 13.6, 13.6),
    # 15 folder options
    closed() + f'<g transform="translate(5 3.5) scale(.72)">{gear(8, 8, 7.4, 5.4, 2.2)}</g>',
    # 16 web page
    f'<circle cx="8" cy="8" r="6.6" fill="{BF}" stroke="{BO}"/><path d="M4 3.4c2-.9 4-.6 4.4.5S7 5.6 6.4 7 4.4 8.6 3.4 7.8 1.8 6.6 2 6 3 4 4 3.4zM9 8.2c1.4-.8 3.6-.3 3.9.9s-1.6 4-2.6 4-1-1.6-1.4-2.4-.8-2 .1-2.5zM10.6 2.8l2 2-1.2.8-1.4-1z" fill="#58c274"/>',
    # 17 help
    f'<circle cx="8" cy="8" r="6.7" fill="{BF}" stroke="{BO}"/>' + question(5.4, 2.9, 1, "#fff", 1.7),
    # 18 edit a text file
    f'<path d="M2.5 2.5h9v11h-9z" fill="#f4f6f9" stroke="{GO}" stroke-linejoin="round"/><path d="M4.5 1v2.4M7 1v2.4M9.5 1v2.4" stroke="{GO}" stroke-width="1.1"/>'
    f'<path d="M4.5 6h5M4.5 8h4M4.5 10h2.5" stroke="{BF}"/><path d="M8.2 13.8l.5-2.2 4.3-4.3 1.7 1.7-4.3 4.3z" fill="{YE}" stroke="{YO}" stroke-width=".9" stroke-linejoin="round"/>',
    # 19 scan the folder again
    folder() + f'<path d="M14.2 1.4c-3 0-4.6 1.4-4.6 4" fill="none" stroke="{GD}" stroke-width="2.2"/><path d="M6.8 4.8h5.6L9.6 8.4z" fill="{GR}" stroke="{GD}" stroke-width=".6"/>',
    # 20 ROM
    CHIP,
    # 21 ROM that is missing
    f'<g opacity=".6">{CHIP}</g>' + cross(3, 13, 2),
    # 22 add
    f'<path d="M6 2.2h4V6h3.8v4H10v3.8H6V10H2.2V6H6z" fill="{GR}" stroke="{GD}" stroke-linejoin="round"/>',
    # 23 remove
    f'<path d="M2.2 6h11.6v4H2.2z" fill="{RE}" stroke="{RD}" stroke-linejoin="round"/>',
    # 24 assign
    f'<path d="M1.5 4.5h7a1.2 1.2 0 0 1 0 2.4H7.6h1.9a1.2 1.2 0 0 1 0 2.4H7.6h1.2a1.2 1.2 0 0 1 0 2.3H7.2h.8a1 1 0 0 1 0 2H4.5c-1.6 0-3-1-3-2.6z" fill="{GL}" stroke="{GO}" stroke-linejoin="round"/>'
    f'<circle cx="12.6" cy="4" r="2.2" fill="{GR}"/><circle cx="13" cy="10.5" r="2" fill="{BF}"/>',
    # 25 up
    f'<path d="M8 1.8l5.6 5.7h-3.1v6.2h-5V7.500H2.400z" fill="{BF}" stroke="{BO}" stroke-linejoin="round"/>',
    # 26 down
    f'<path d="M8 14.200l5.6-5.700h-3.100V2.300h-5v6.200H2.400z" fill="{BF}" stroke="{BO}" stroke-linejoin="round"/>',
    # 27 rename: text box with cursor
    f'<rect x="1" y="4.5" width="12.5" height="7" rx="1" fill="#f4f6f9" stroke="{GO}"/><path d="M3 6.500h5v3H3z" fill="{BF}"/>'
    f'<path d="M9.2 2.500h3.600M9.2 13.500h3.600M11 2.500v11" stroke="{PO}" stroke-width="1.5"/>',
    # 28 zip
    closed() + f'<path d="M10 5.500v5" stroke="#fff6dc" stroke-width="2.6"/><path d="M9 6.500h1M10 7.500h1M9 8.500h1M10 9.500h1" stroke="{GO}"/><rect x="8.9" y="10" width="2.2" height="2.6" rx=".5" fill="{GL}" stroke="{GO}" stroke-width=".7"/>',
    # 29 refresh
    f'<path d="M13.2 7a5.3 5.3 0 0 0-9.7-2M2.8 9a5.3 5.3 0 0 0 9.7 2" fill="none" stroke="{BF}" stroke-width="2.2"/>'
    f'<path d="M2 1.600v5h5zM14 14.400v-5H9z" fill="{BF}"/>',
    # 30 several folders
    f'<path d="M3.5 4v9.500H9M3.5 8.500H9" fill="none" stroke="{GY}" stroke-width="1.3"/>'
    f'<path d="M1 1h2.200l.8 1h3v3H1zM8.5 6h2.200l.8 1h3v3.200h-6zM8.5 11h2.200l.8 1h3v3h-6z" fill="{FF}" stroke="{FO}" stroke-width=".8" stroke-linejoin="round"/>',
    # 31 media panel options
    f'<rect x="1" y="2.5" width="14" height="11" rx="1" fill="{BL}" stroke="{BO}"/><circle cx="11.3" cy="5.7" r="1.5" fill="{YE}"/>'
    f'<path d="M1.8 12.800l3.7-5 2.6 3 1.6-1.5 4.3 3.500z" fill="{GR}"/>',
    # 32 appearance options: palette
    f'<path d="M8 1.500c-4 0-6.8 2.8-6.8 6.300S4 14.5 7.6 14.500c1.5 0 1.7-1 1.2-1.9-.6-1.1 0-2.2 1.4-2.200h2c1.6 0 2.6-1 2.6-2.700C14.8 4 12 1.5 8 1.500z" fill="#e6d2b0" stroke="#a5804a"/>'
    f'<circle cx="4.3" cy="7.6" r="1.350" fill="{RE}"/><circle cx="6.3" cy="4.5" r="1.350" fill="{YE}"/><circle cx="9.9" cy="4.4" r="1.350" fill="{GR}"/><circle cx="12.2" cy="7.2" r="1.350" fill="{BF}"/>',
]


def render(body, size=16):
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16" width="{size}" height="{size}" fill="none">{body}</svg>'
    return Image.open(io.BytesIO(cairosvg.svg2png(svg.encode(), output_width=size, output_height=size))).convert("RGBA")


def image_list(images):
    """the image list as Delphi stores it for ColorDepth = cd32Bit"""
    cols, rows = 4, 9                      # 36 places, 4 per row
    sheet = Image.new("RGBA", (cols * 16, rows * 16))
    for i, im in enumerate(images):
        sheet.paste(im, (i % cols * 16, i // cols * 16))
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


def greyed(im):
    """for disabled buttons: a medium grey that can be seen on light and dark"""
    grey = im.convert("L").point(lambda v: 95 + v * 80 // 255)
    return Image.merge("RGBA", (grey, grey, grey, im.getchannel("A").point(lambda a: a * 60 // 100)))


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
    images = [render(b) for b in ICONS]
    off = [greyed(im) for im in images]
    if len(sys.argv) > 2:
        zoom, cell = 5, 92
        prev = Image.new("RGB", (11 * cell, 12 * cell))
        for part, (bg, icons) in enumerate((((51, 51, 51), images), ((51, 51, 51), off),
                                            ((240, 240, 240), images), ((240, 240, 240), off))):
            prev.paste(bg, (0, part * 3 * cell, prev.width, (part + 1) * 3 * cell))
            for i, im in enumerate(icons):
                big = im.resize((16 * zoom, 16 * zoom), Image.NEAREST)
                prev.paste(big, (i % 11 * cell + 6, (part * 3 + i // 11) * cell + 6), big)
        prev.save(sys.argv[2])
    if sys.argv[1] != "-":
        write_dfm(sys.argv[1], "ImageList1", image_list(images))
        write_dfm(sys.argv[1], "ImageListOff", image_list(off))
