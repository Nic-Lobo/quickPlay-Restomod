#!/usr/bin/env python3
"""
make_backgrounds.py - makes the seamless background tiles of the Theme Switcher
(carbon.png, deep_sea.png, wood.png, scanlines.png).  Only needed to change them; the PNGs are
part of the tool.

Everything is periodic over the tile size, so the tiles join without seams
when QuickPlay repeats them.  Needs numpy and Pillow.

The tiles were made for QuickPlay (NL Fork) and are free to use (CC0).
"""
import os
import sys

import numpy as np
from PIL import Image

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


def carbon():
    """twill weave: 2x2 diagonal pattern of small fibre bundles"""
    cell = 8
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    cx, cy = x // cell, y // cell
    u, v = (x % cell) / cell, (y % cell) / cell
    horizontal = ((cx + cy) // 2) % 2 == 0          # twill: shifts by one each row
    # a bundle is bright in the middle and dark at its edges, fibres along it
    across = np.where(horizontal, v, u)
    along = np.where(horizontal, u, v)
    bundle = np.sin(np.pi * across) ** 1.5
    fibres = 0.12 * np.sin(2 * np.pi * 3 * across + 0.6)
    sheen = 0.25 * np.sin(np.pi * along)
    shade = (bundle * (0.55 + sheen) + fibres) * 0.55 - 0.35
    shade += 0.04 * periodic_noise(SIZE, 1.0, 1)
    return to_image(colour("#262626", shade))


def deep_sea():
    """dark blue water with faint caustic lines"""
    base = periodic_noise(SIZE, 2.2, 11) * 0.10
    r1 = 1 - np.abs(periodic_noise(SIZE, 1.6, 12, max_freq=10))
    r2 = 1 - np.abs(periodic_noise(SIZE, 1.6, 13, max_freq=10))
    caustic = (r1 ** 10) * 0.35 + (r2 ** 12) * 0.25
    shade = base + caustic - 0.05
    return to_image(colour("#0e2236", shade))


def wood():
    """dark planks with grain; joints repeat within the tile"""
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(float)
    warp = periodic_noise(SIZE, 2.0, 21, max_freq=6)
    fine = periodic_noise(SIZE, 1.2, 22)
    grain = np.sin(2 * np.pi * (12 * y / SIZE + 0.35 * warp))       # 12 rings per tile
    grain = np.sign(grain) * np.abs(grain) ** 0.6
    shade = grain * 0.10 + fine * 0.05
    plank_h = SIZE // 4
    row = (y // plank_h).astype(int)
    # each plank a little lighter or darker, joints at different places
    rng = np.random.default_rng(23)
    tone = rng.uniform(-0.08, 0.08, 4)
    shade += tone[row]
    joint_x = rng.integers(0, SIZE, 4)
    dx = np.abs((x - joint_x[row] + SIZE / 2) % SIZE - SIZE / 2)
    shade -= 0.35 * (dx < 1.5)
    shade -= 0.30 * ((y % plank_h) < 1.5)
    return to_image(colour("#3a2617", shade))


def scanlines():
    """old CRT screen: dark lines every 4 pixels, faint aperture grille"""
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    rows = np.array([0.10, 0.06, -0.10, -0.30])[y % 4]      # 2 lit rows, 2 darker
    grille = np.array([0.03, 0.0, -0.03])[x % 3] if SIZE % 3 == 0 else \
        0.03 * np.cos(2 * np.pi * x * 85 / SIZE)              # 85 stripes per tile
    shade = rows + grille + 0.03 * periodic_noise(SIZE, 1.0, 31)
    return to_image(colour("#16211a", shade))


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else HERE
    for name, make in (("carbon", carbon), ("deep_sea", deep_sea), ("wood", wood),
                       ("scanlines", scanlines)):
        path = os.path.join(out, name + ".png")
        make().save(path)
        print(path)


if __name__ == "__main__":
    main()
