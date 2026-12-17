"""Generates the Pixel City product icon: the iconset PNGs for AppIcon.icns (the
bundle's), assets/icon.png (the 1024 px master) and preview renders in .build/preview.

Original artwork: a night skyline on the Jorvik brand plate — vertical gradient
#0D5294 -> #00356B, corner radius 0.22, full bleed, the same plate every Jorvik app
icon sits on. The city is a deep-navy silhouette with cool-white windows, because the
siblings' glyphs are cool white and a warm accent over the blue turns to mud. The
"red" variant keeps the product's tail-light row warm instead, for the verdict.

The city is drawn as data (TOWERS, ANTENNAE, MOON, STREET), so the skyline can be
rearranged without touching the renderer. Small icons (<= 32 px) drop windows, moon,
antennae and street lights; the silhouette and the plate carry those sizes.

Needs Pillow and numpy. Usage:
    uv run --with pillow --with numpy python tools/gen_icon.py [red]
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
ASSETS = os.path.join(ROOT, "assets")
PREVIEW = os.path.join(ROOT, ".build", "preview")
# iconutil validates the ".iconset" extension on the directory, not just its contents.
ICONSET = os.path.join(ROOT, ".build", "PixelCity.iconset")

# Design space: a 512 x 512 canvas.
CANVAS = 512
CENTRE = CANVAS / 2
MASTER = 1024
# iconutil wants the full set, each size drawn on its own, not scaled down.
ICONSET_SIZES = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]
# Samples per output pixel along each axis; the supersampled image stays <= 2048 px wide.
MAX_SAMPLES = 16
MAX_SUPERSAMPLED = 2048

# The brand plate: full bleed, the Jorvik corner radius, a vertical gradient.
TILE_RADIUS = CANVAS * 0.22
BRAND_TOP = "#0D5294"
BRAND_BOTTOM = "#00356B"

# The city. Towers are (x0, x1, top); the street plane fills below STREET_TOP to the
# plate's bottom edge, so the skyline rises out of it and the rounded corners clip
# the outermost towers full-bleed.
TOWERS = [
    (64, 116, 300),
    (124, 172, 216),
    (180, 220, 330),
    (228, 296, 164),
    (304, 352, 248),
    (360, 400, 312),
    (408, 448, 264),
]
STREET_TOP = 468
# Antennae: (x, mast top) on the tower whose top is given by the nearest TOWERS entry.
ANTENNAE = [
    (262, 164, 128),
    (148, 216, 186),
]
ANTENNA_WIDTH = 5
ANTENNA_TIP = 6
MOON = (392, 122, 28)

# Windows: a rect of WINDOW x WINDOW on a step grid, inset from the tower's edges.
WINDOW = 8
STEP_X = 16
STEP_Y = 18
WIN_MARGIN = 12
WIN_TOP = 14
# Street lights: dashes of DASH_W on a step grid, DASH_H tall, in the street plane.
DASH_W = 10
DASH_H = 7
DASH_STEP = 22
DASH_TOP = 478

# Icons this small or smaller drop the fine detail.
SMALL_ICON = 32

TILE_STOPS = [(0, BRAND_TOP), (1, BRAND_BOTTOM)]
TOWER_COLOUR = "#04203A"
STREET_COLOUR = "#031A2E"
WINDOW_BRIGHT = "#EBF2FF"
WINDOW_DIM = "#7E9CC0"
MOON_COLOUR = "#EBF2FF"
LIGHT_RED = "#E4574C"


def rgb(hex_colour):
    return np.array([int(hex_colour[i:i + 2], 16) for i in (1, 3, 5)], dtype=np.float64) / 255


def lerp_stops(t, stops):
    """Colour at t (array, 0-1) along gradient stops [(offset, hex)]."""
    t = np.clip(t, 0, 1)
    out = np.zeros(t.shape + (3,))
    for (o0, c0), (o1, c1) in zip(stops, stops[1:]):
        k = np.clip((t - o0) / (o1 - o0), 0, 1)[..., None]
        inside = ((t >= o0) & (t <= o1))[..., None]
        out = np.where(inside, rgb(c0) * (1 - k) + rgb(c1) * k, out)
    return out


def rounded_box(x, y, half, radius):
    """Signed distance to a centred rounded square."""
    qx = np.abs(x - CENTRE) - (half - radius)
    qy = np.abs(y - CENTRE) - (half - radius)
    outside = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0))
    return outside + np.minimum(np.maximum(qx, qy), 0) - radius


def lit_grid(x0, x1, top, rows):
    """Which window cells are lit: a deterministic hash, not RNG, so every render
    of the same size lights the same windows."""
    cols = list(range(x0 + WIN_MARGIN, x1 - WIN_MARGIN - WINDOW + 1, STEP_X))
    grid = []
    for r in range(rows):
        row = []
        for c in range(len(cols)):
            h = (r * 7 + c * 13 + x0 * 29 + top) % 10
            row.append(2 if h < 5 else (1 if h < 8 else 0))
        grid.append(row)
    return cols, grid


def render(size, red=False):
    """The icon at size x size, RGBA."""
    ss = max(1, min(MAX_SAMPLES, MAX_SUPERSAMPLED // size))
    n = size * ss
    scale = CANVAS / n
    coords = (np.arange(n) + 0.5) * scale
    x, y = np.meshgrid(coords, coords)

    colour = np.zeros((n, n, 3))
    alpha = np.zeros((n, n))

    def paint(mask, fill):
        nonlocal colour, alpha
        m = mask[..., None]
        colour = np.where(m, fill, colour)
        alpha = np.where(mask, 1.0, alpha)

    small = size <= SMALL_ICON

    # Brand plate: full-bleed rounded square, vertical gradient. Edges on whole pixels.
    tile = rounded_box(x, y, CENTRE, TILE_RADIUS)
    paint(tile <= 0, lerp_stops(y / CANVAS, TILE_STOPS))

    if not small:
        # Moon, cool white, clear of the skyline.
        paint(np.hypot(x - MOON[0], y - MOON[1]) <= MOON[2], rgb(MOON_COLOUR))

    # The skyline: one mask over every tower, clipped by the plate.
    towers = np.zeros((n, n), dtype=bool)
    for (x0, x1, top) in TOWERS:
        towers |= (x >= x0) & (x <= x1) & (y >= top) & (y <= STREET_TOP)
    paint(towers & (tile <= 0), rgb(TOWER_COLOUR))

    # The street plane below the towers, to the plate's bottom edge.
    street = (y >= STREET_TOP) & (x >= 48) & (x <= 464)
    paint(street & (tile <= 0), rgb(STREET_COLOUR))

    if not small:
        # Windows: a modular rect test against a per-tower lit grid, so the cells
        # land on whole supersamples' worth of the design grid.
        for (x0, x1, top) in TOWERS:
            cols, grid = lit_grid(x0, x1, top, (STREET_TOP - top - WIN_TOP - WINDOW) // STEP_Y)
            if not cols:
                continue
            dx = (x - (x0 + WIN_MARGIN)) % STEP_X
            dy = (y - (top + WIN_TOP)) % STEP_Y
            in_x = (x >= x0 + WIN_MARGIN) & (x <= x1 - WIN_MARGIN - WINDOW)
            in_y = (y >= top + WIN_TOP) & (y <= STREET_TOP - WIN_TOP - WINDOW)
            ri = np.clip(((y - (top + WIN_TOP)) // STEP_Y).astype(int), 0, len(grid) - 1)
            ci = np.clip(((x - (x0 + WIN_MARGIN)) // STEP_X).astype(int), 0, len(cols) - 1)
            lit = np.array(grid, dtype=int)[ri, ci]
            cell = (dx < WINDOW) & (dy < WINDOW) & in_x & in_y & (lit > 0)
            bright = cell & (lit == 2)
            dim = cell & (lit == 1)
            paint(bright & (tile <= 0), rgb(WINDOW_BRIGHT))
            paint(dim & (tile <= 0), rgb(WINDOW_DIM))

        # Antennae: a mast and a light on top.
        light = rgb(LIGHT_RED) if red else rgb(MOON_COLOUR)
        for (ax, tower_top, mast_top) in ANTENNAE:
            mast = (np.abs(x - ax) <= ANTENNA_WIDTH / 2) & (y >= mast_top) & (y <= tower_top)
            paint(mast & (tile <= 0), rgb(MOON_COLOUR))
            paint((np.hypot(x - ax, y - mast_top) <= ANTENNA_TIP) & (tile <= 0), light)

        # Street lights: the traffic row. Cool in the main variant, red in the other.
        dash = ((x - 60) % DASH_STEP) < DASH_W
        lights = dash & (y >= DASH_TOP) & (y <= DASH_TOP + DASH_H) & (x >= 60) & (x <= 452)
        paint(lights & (tile <= 0), light)

    # Box-filter the supersamples (premultiplied).
    rgba = np.concatenate([colour * alpha[..., None], alpha[..., None]], axis=2)
    rgba = rgba.reshape(size, ss, size, ss, 4).mean(axis=(1, 3))
    a = rgba[..., 3:4]
    rgba[..., :3] = np.where(a > 0, rgba[..., :3] / np.maximum(a, 1e-9), 0)
    return Image.fromarray(np.round(rgba * 255).astype(np.uint8), "RGBA")


def main(red=False):
    os.makedirs(ASSETS, exist_ok=True)
    os.makedirs(ICONSET, exist_ok=True)
    os.makedirs(PREVIEW, exist_ok=True)

    render(MASTER, red).save(os.path.join(ASSETS, "icon.png"), optimize=True)
    for (name, size) in ICONSET_SIZES:
        render(size, red).save(os.path.join(ICONSET, name), optimize=True)

    tag = "-red" if red else ""
    render(256, red).save(os.path.join(PREVIEW, "icon%s-256.png" % tag), optimize=True)
    print("wrote assets/icon.png, .build/iconset/, .build/preview/icon%s-256.png" % tag)


if __name__ == "__main__":
    main(red=len(sys.argv) > 1 and sys.argv[1] == "red")
