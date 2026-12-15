#!/usr/bin/env python3
"""
make_backgrounds.py - makes the seamless background tiles of the Theme Switcher
(carbon.png, deep_sea.png, scanlines.png,
starfield.png, circuit_board.png, arcade_carpet.png, brushed_metal.png,
blueprint.png, synthwave_grid.png, brick_wall.png, slate.png, topographic.png).  Only needed to change them; the PNGs are
part of the tool.

Everything is periodic over the tile size, so the tiles join without seams
when QuickPlay repeats them.  Needs numpy and Pillow.

The tiles were made for QuickPlay (NL Fork) and are free to use (CC0).
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

SIZE = 256
HERE = os.path.dirname(os.path.abspath(__file__))


def periodic_noise(size, falloff, seed, max_freq=None):
    """Seamless noise -1..1: random spectrum (amplitude ~ 1/f^falloff), so it
    repeats exactly every 'size' pixels."""
    rng = np.random.default_rng(seed)
    fy = np.fft.fftfreq(size)[:, None] * size
    fx = np.fft.rfftfreq(size)[None, :] * size
    f = np.sqrt(fx ** 2 + fy ** 2)
    f[0, 0] = 1
    amp = 1.0 / f ** falloff
    if max_freq:
        amp[f > max_freq] = 0
    amp[0, 0] = 0
    phase = rng.uniform(0, 2 * np.pi, amp.shape)
    spec = amp * np.exp(1j * phase)
    n = np.fft.irfft2(spec, s=(size, size))
    n -= n.min()
    n /= n.max()
    return n * 2 - 1


def to_image(rgb):
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB")


def colour(base, shade):
    """base '#rrggbb' brightened/darkened per pixel by shade (array, ~-1..1)"""
    b = np.array([int(base[i:i + 2], 16) for i in (1, 3, 5)], float)
    return b[None, None, :] * (1 + shade[:, :, None])


def carbon(a=11.0, cols=22, rows=26, tint=(1.0, 1.0, 1.0)):
    """dark metal mesh with rounded hexagonal holes (like a speaker grille):
    each hole has a raised rim, lit from above, so a bright arc sits on top of
    every hole.  cols * a and rows * (a * 0.866) are the tile size, so the
    holes repeat exactly (default 242 x 248)."""
    w = int(round(cols * a))
    h = int(round(rows * a * 0.8660254))
    pitch = h / rows
    ss = 3
    y, x = np.mgrid[0:h * ss, 0:w * ss].astype(float) / ss + 0.5 / ss
    best = np.full(x.shape, 1e9)
    bdx = np.zeros_like(x)
    bdy = np.zeros_like(x)
    r0 = np.floor(y / pitch).astype(int)
    for dr in (-1, 0, 1, 2):
        r = r0 + dr
        cy = r * pitch
        off = (r % 2) * a / 2
        for dc in (-1, 0, 1):
            c = np.floor((x - off) / a).astype(int) + dc
            cx = c * a + off + a / 2
            dx = (x - cx + w / 2) % w - w / 2
            dy = (y - cy + h / 2) % h - h / 2
            d2 = dx * dx + dy * dy
            closer = d2 < best
            best = np.where(closer, d2, best)
            bdx = np.where(closer, dx, bdx)
            bdy = np.where(closer, dy, bdy)
    hexd = np.maximum.reduce([np.abs(bdx),
                              np.abs(0.5 * bdx + 0.866 * bdy),
                              np.abs(0.5 * bdx - 0.866 * bdy)])
    d = (0.55 * hexd + 0.45 * np.sqrt(best)) / a          # rounded hexagon, 0..~0.5
    # height: a rounded rim around each hole, the hole itself deep
    rim = np.exp(-((d - 0.38) / 0.11) ** 2)
    hole = np.clip((0.30 - d) / 0.05, 0, 1)               # 1 inside the hole
    height = rim - 0.6 * hole
    gy, gx = np.gradient(height, 1.0 / ss)
    nx, ny, nz = -gx * 2.5, -gy * 2.5, np.ones_like(gx)
    norm = np.sqrt(nx ** 2 + ny ** 2 + nz ** 2)
    light = np.array([-0.55, -0.65, 0.5])                  # from the top left
    light /= np.linalg.norm(light)
    lam = np.clip((nx * light[0] + ny * light[1] + nz * light[2]) / norm, 0, 1)
    shadow = np.clip(-(nx * light[0] + ny * light[1]) / norm, 0, 1)
    lum = 16 + 14 * rim + 120 * lam ** 4 * rim - 10 * shadow * rim   # bright crescent top left
    lum = np.where(hole > 0, lum * (1 - hole) + hole * 11, lum)      # holes very dark, not black
    lum += 5 * np.random.default_rng(2).standard_normal(lum.shape) # grain
    lum = lum.reshape(h, ss, w, ss).mean(axis=(1, 3))
    rgb = lum[:, :, None] * np.array(tint)[None, None, :]
    return to_image(rgb)


def carbon_blue():
    return carbon(tint=(0.92, 0.97, 1.08))


def carbon_large():
    return carbon(a=14.0, cols=18, rows=20)


def deep_sea():
    """dark blue water with faint caustic lines"""
    base = periodic_noise(SIZE, 2.2, 11) * 0.10
    r1 = 1 - np.abs(periodic_noise(SIZE, 1.6, 12, max_freq=10))
    r2 = 1 - np.abs(periodic_noise(SIZE, 1.6, 13, max_freq=10))
    caustic = (r1 ** 10) * 0.35 + (r2 ** 12) * 0.25
    shade = base + caustic - 0.05
    return to_image(colour("#0e2236", shade))


def scanlines():
    """old CRT screen: dark lines every 4 pixels, faint aperture grille"""
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    rows = np.array([0.30, 0.30, -0.25, -0.45])[y % 4]      # 2 lit rows, 2 dark ones
    grille = 0.06 * np.cos(2 * np.pi * x * 85 / SIZE)        # 85 stripes per tile
    shade = rows + grille + 0.04 * periodic_noise(SIZE, 1.0, 31)
    return to_image(colour("#26382c", shade))


def wrapped_drawing(draw_items, base, scale=3):
    """Draws on a 3x3 tile area (each item in all nine places) at 'scale' times
    the size and takes the middle tile: shapes that cross an edge come in
    again on the other side, and edges are smooth."""
    big = SIZE * scale
    img = Image.new("RGB", (big * 3, big * 3), base)
    d = ImageDraw.Draw(img)
    for ox in (0, big, 2 * big):
        for oy in (0, big, 2 * big):
            draw_items(d, ox, oy, scale)
    tile = img.crop((big, big, 2 * big, 2 * big))
    return tile.resize((SIZE, SIZE), Image.LANCZOS)


def starfield():
    """dark space with stars of different brightness and a little nebula"""
    rng = np.random.default_rng(41)
    neb = periodic_noise(SIZE, 2.4, 42)
    neb2 = periodic_noise(SIZE, 2.4, 43)
    b = np.array([7, 6, 15], float)[None, None, :]
    violet = np.array([40, 18, 60], float)[None, None, :]
    teal = np.array([8, 30, 45], float)[None, None, :]
    rgb = b + violet * np.clip(neb, 0, 1)[:, :, None] ** 2 + \
        teal * np.clip(neb2, 0, 1)[:, :, None] ** 2
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(float)
    for _ in range(260):
        sx, sy = rng.uniform(0, SIZE, 2)
        size = rng.choice([0.5, 0.6, 0.7, 0.9, 1.3], p=[0.4, 0.25, 0.2, 0.1, 0.05])
        bright = rng.uniform(70, 220) * (1.3 if size > 1 else 1)
        tint = rng.choice([[1, 1, 1], [0.85, 0.9, 1], [1, 0.92, 0.8]])
        dx = (x - sx + SIZE / 2) % SIZE - SIZE / 2          # distance across the edges
        dy = (y - sy + SIZE / 2) % SIZE - SIZE / 2
        glow = np.exp(-(dx ** 2 + dy ** 2) / (2 * size ** 2))
        rgb += glow[:, :, None] * bright * np.array(tint)[None, None, :]
    return to_image(rgb)


def circuit_board():
    """dark green board with copper traces, pads and vias"""
    rng = np.random.default_rng(51)
    grid = 16
    n = SIZE // grid
    trace = (78, 66, 36)          # dim, the list text must stay readable
    pad = (104, 86, 46)
    hole = (14, 30, 20)
    segments, pads, vias = [], [], []
    for _ in range(34):                     # traces: walks on the grid, 45 degree turns
        x, y = rng.integers(0, n, 2)
        dirs = [(1, 0), (0, 1), (1, 1), (1, -1), (-1, 0), (0, -1)]
        dx, dy = dirs[rng.integers(0, len(dirs))]
        pts = [(x, y)]
        for _step in range(rng.integers(3, 9)):
            if rng.random() < 0.3:
                ndx, ndy = dirs[rng.integers(0, len(dirs))]
                if (ndx, ndy) != (-dx, -dy):
                    dx, dy = ndx, ndy
            x, y = x + dx, y + dy
            pts.append((x, y))
        segments.append(pts)
        pads.append(pts[0])
        (vias if rng.random() < 0.5 else pads).append(pts[-1])
    for _ in range(10):                     # rows of chip pins
        x, y = rng.integers(0, n, 2)
        for i in range(rng.integers(3, 7)):
            pads.append((x + i * 0.5, y))

    def draw(d, ox, oy, s):
        g = grid * s
        for pts in segments:
            xy = [(ox + px * g + g / 2, oy + py * g + g / 2) for px, py in pts]
            d.line(xy, fill=trace, width=2 * s, joint="curve")
        for px, py in pads:
            cx, cy, r = ox + px * g + g / 2, oy + py * g + g / 2, 3 * s
            d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=pad)
        for px, py in vias:
            cx, cy, r = ox + px * g + g / 2, oy + py * g + g / 2, 3.5 * s
            d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=pad)
            r = 1.6 * s
            d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=hole)

    img = np.asarray(wrapped_drawing(draw, (16, 38, 25)), float)
    shade = 1 + 0.06 * periodic_noise(SIZE, 1.5, 52)        # solder mask not quite even
    return to_image(img * shade[:, :, None])


def arcade_carpet():
    """dark carpet with small neon shapes, as in old arcades and cinemas"""
    rng = np.random.default_rng(61)
    neon = [(190, 40, 110), (30, 160, 165), (190, 160, 30), (120, 60, 190)]
    dim = 0.5                                      # darkened, the list must stay readable
    shapes = []
    for _ in range(70):
        shapes.append((rng.integers(0, 5), rng.uniform(0, SIZE, 2), rng.uniform(0, 2 * np.pi),
                       neon[rng.integers(0, len(neon))], rng.uniform(9, 15)))

    def draw(d, ox, oy, s):
        for kind, (x, y), a, col, r in shapes:
            col = tuple(int(c * dim) for c in col)
            cx, cy, r = ox + x * s, oy + y * s, r * s
            if kind == 0:                           # triangle outline
                pts = [(cx + r * np.cos(a + k * 2.094), cy + r * np.sin(a + k * 2.094))
                       for k in range(3)]
                d.polygon(pts, outline=col, width=2 * s)
            elif kind == 1:                         # ring
                d.ellipse((cx - r * 0.7, cy - r * 0.7, cx + r * 0.7, cy + r * 0.7),
                          outline=col, width=2 * s)
            elif kind == 2:                         # squiggle
                pts = [(cx + (t - 0.5) * 2.4 * r * np.cos(a) - np.sin(t * 9) * r * 0.3 * np.sin(a),
                        cy + (t - 0.5) * 2.4 * r * np.sin(a) + np.sin(t * 9) * r * 0.3 * np.cos(a))
                       for t in np.linspace(0, 1, 24)]
                d.line(pts, fill=col, width=2 * s, joint="curve")
            elif kind == 3:                         # lightning bolt
                pts = [(-0.3, -1), (0.2, -0.1), (-0.2, 0.05), (0.3, 1)]
                pts = [(cx + r * (px * np.cos(a) - py * np.sin(a)),
                        cy + r * (px * np.sin(a) + py * np.cos(a))) for px, py in pts]
                d.line(pts, fill=col, width=2 * s, joint="curve")
            else:                                   # small filled dot
                d.ellipse((cx - r * 0.25, cy - r * 0.25, cx + r * 0.25, cy + r * 0.25), fill=col)

    img = np.asarray(wrapped_drawing(draw, (20, 14, 34)), float)
    pile = 1 + 0.10 * periodic_noise(SIZE, 0.6, 62)         # carpet pile
    return to_image(img * pile[:, :, None])


def stretched_noise(size, seed, x_stretch, falloff=0.8):
    """seamless noise with long streaks along x (high frequencies only across)"""
    rng = np.random.default_rng(seed)
    fy = np.abs(np.fft.fftfreq(size)[:, None] * size)
    fx = np.fft.rfftfreq(size)[None, :] * size
    amp = np.exp(-(fx / x_stretch) ** 2) / (1 + fy) ** falloff
    amp[0, 0] = 0
    spec = amp * np.exp(1j * rng.uniform(0, 2 * np.pi, amp.shape))
    n = np.fft.irfft2(spec, s=(size, size))
    n -= n.min()
    n /= n.max()
    return n * 2 - 1


def brushed_metal():
    """dark brushed aluminium: fine horizontal grinding marks"""
    fine = stretched_noise(SIZE, 71, 1.5, 0.3)
    coarse = stretched_noise(SIZE, 72, 3.0, 1.2)
    shade = 0.10 * fine + 0.06 * coarse + 0.03 * periodic_noise(SIZE, 1.8, 73)
    return to_image(colour("#3a3f45", shade))


def blueprint():
    """dark blue grid paper: fine lines every 8 pixels, stronger every 32"""
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    fine = ((x % 8) == 0) | ((y % 8) == 0)
    major = ((x % 32) == 0) | ((y % 32) == 0)
    shade = 0.20 * fine + 0.35 * major + 0.04 * periodic_noise(SIZE, 2.0, 81)
    return to_image(colour("#0f2b4a", shade) + np.array([0, 6, 14])[None, None, :] * major[:, :, None])


def synthwave_grid():
    """dark purple with a glowing neon grid (magenta across, cyan down)"""
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(float)
    cell = 16
    dy = np.abs((y % cell) - cell / 2) - cell / 2      # 0 on a line
    dx = np.abs((x % cell) - cell / 2) - cell / 2
    glow_h = np.exp(-(dy ** 2) / 1.2) + 0.30 * np.exp(-(dy ** 2) / 8.0)
    glow_v = np.exp(-(dx ** 2) / 1.2) + 0.30 * np.exp(-(dx ** 2) / 8.0)
    base = np.array([18, 9, 34], float)[None, None, :]
    magenta = np.array([150, 30, 120], float)[None, None, :]
    cyan = np.array([20, 120, 140], float)[None, None, :]
    rgb = base + magenta * glow_h[:, :, None] * 0.42 + cyan * glow_v[:, :, None] * 0.42
    return to_image(rgb)


def brick_wall():
    """dark 8-bit brick wall: 32x16 bricks, every other row shifted"""
    rng = np.random.default_rng(91)
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    bw, bh = 32, 16
    row = y // bh
    shift = (row % 2) * (bw // 2)
    col = ((x + shift) % SIZE) // bw
    tone = rng.uniform(-0.12, 0.12, (SIZE // bh, SIZE // bw))[row, col]
    mortar = ((y % bh) < 2) | (((x + shift) % bw) < 2)
    # blocky 'pixel' texture: 2x2 pixel blocks of random brightness
    pix = rng.uniform(-0.06, 0.06, (SIZE // 2, SIZE // 2)).repeat(2, 0).repeat(2, 1)
    lit = ((y % bh) == 2) & ~mortar                       # light upper edge
    shade = tone + pix + 0.12 * lit
    shade = np.where(mortar, -0.55, shade)
    return to_image(colour("#4a2a22", shade))


def slate():
    """dark slate with fine stone structure and faint veins"""
    n1 = periodic_noise(SIZE, 0.7, 101)
    n2 = periodic_noise(SIZE, 2.0, 102)
    veins = 1 - np.abs(periodic_noise(SIZE, 1.8, 103, max_freq=12))
    shade = 0.13 * n1 + 0.10 * n2 + 0.16 * veins ** 14
    return to_image(colour("#454b52", shade))


def topographic():
    """contour lines of a map on dark green"""
    h = periodic_noise(SIZE, 2.0, 111, max_freq=5)
    levels = h * 7
    frac = np.abs(levels - np.round(levels))          # 0 on a contour
    width = 0.09
    line = np.clip(1 - frac / width, 0, 1)
    every5 = (np.round(levels) % 5 == 0)
    shade = 0.45 * line * np.where(every5, 1.6, 1.0) + 0.03 * periodic_noise(SIZE, 1.0, 112)
    return to_image(colour("#14281d", shade))


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else HERE
    for name, make in (("carbon", carbon_blue), ("deep_sea", deep_sea), ("scanlines", scanlines),
                       ("starfield", starfield), ("circuit_board", circuit_board),
                       ("arcade_carpet", arcade_carpet), ("brushed_metal", brushed_metal),
                       ("blueprint", blueprint), ("synthwave_grid", synthwave_grid),
                       ("brick_wall", brick_wall), ("slate", slate),
                       ("topographic", topographic)):
        path = os.path.join(out, name + ".png")
        make().save(path)
        print(path)


if __name__ == "__main__":
    main()
