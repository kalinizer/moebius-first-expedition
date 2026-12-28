#!/usr/bin/env python3
"""Moebius: First Expedition -- deterministic pixel-art asset generator (T5).

Writes four original, procedurally drawn PNG assets into ``godot/assets/sprites``:

  hero_atlas.png     672x240   14 columns x 5 rows of 48x48 palette-index mask cells
  palette_luts.png   16x12     12 stacked 16x1 RGBA palette strips
  terrain_tiles.png  256x32    8 tileable 32x32 terrain tiles
  ui_icons.png       256x32    8 UI icons of 32x32 on transparent background

Determinism
-----------
No clocks, no RNG module, no filesystem scans: geometry is explicit pixel math and
noise comes from a fixed integer hash.  Encoding is pure stdlib (struct + zlib) so
the script runs on any Python 3.8+ without third-party packages.  Pillow is used
only by ``--verify`` (when already importable) as an independent PNG decoder.

Usage
-----
  python3 godot/tools/assets/gen_sprites.py            # generate + verify
  python3 godot/tools/assets/gen_sprites.py --verify   # verify existing files only
  python3 godot/tools/assets/gen_sprites.py --out DIR  # write elsewhere
  python3 godot/tools/assets/gen_sprites.py --print-palettes
"""

from __future__ import annotations

import argparse
import hashlib
import math
import struct
import sys
import zlib
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
GODOT_DIR = SCRIPT_DIR.parents[1]  # godot/tools/assets/gen_sprites.py -> godot/
DEFAULT_OUT = GODOT_DIR / "assets" / "sprites"

# ---------------------------------------------------------------------------
# Dimensions / layout contract
# ---------------------------------------------------------------------------

HERO_CELL = 48
HERO_COLS = 14
HERO_ROWS = 5
HERO_W = HERO_CELL * HERO_COLS  # 672
HERO_H = HERO_CELL * HERO_ROWS  # 240

VIEWS = ("front_diag", "back_diag")
STATES = ("idle", "walk", "attack", "block", "hit", "death", "weapon_swing")
LAYERS = ("body_armor", "head_hair", "main_hand", "off_hand", "aura")

LUT_W = 16
LUT_ROWS = 12
LUT_H = LUT_ROWS

TILE = 32
TILE_COUNT = 8
TILE_NAMES = ("dirt", "moss", "stone", "dark_stone", "wood", "water", "magma", "ice")
TERRAIN_W = TILE * TILE_COUNT  # 256
TERRAIN_H = TILE  # 32

ICON = 32
ICON_COUNT = 8
ICON_NAMES = ("star", "anvil", "heart", "gem", "stone", "skull", "eye", "gate")
ICON_W = ICON * ICON_COUNT  # 256
ICON_H = ICON  # 32

# Palette index constants (identical to ModularSpriteAssembler.gd / README).
IDX_OUTLINE = 1
IDX_SKIN = 2
IDX_SKIN_SHADOW = 3
IDX_HAIR = 4
IDX_HAIR_SHADOW = 5
IDX_CLOTH = 6
IDX_CLOTH_2 = 7
IDX_METAL = 8
IDX_METAL_DARK = 9
IDX_LEATHER = 10
IDX_GOLD = 11
IDX_ACCENT = 12
IDX_EYE = 13
IDX_AURA = 14
IDX_HIGHLIGHT = 15

# Shared LUT columns 1 and 13 (outline / eye) are identical in every palette.
SHARED_OUTLINE = "#0e1218"
SHARED_EYE = "#11161f"

# 12 palettes. Each entry: (name, pigment-or-None, dict of index -> hex RGB).
# Index 0 is always fully transparent (unused by opaque atlas pixels).
PALETTES = [
    ("Ash Warden", "ash", {
        1: SHARED_OUTLINE, 2: "#e8b48c", 3: "#b57e58", 4: "#3b2a20", 5: "#241811",
        6: "#586a86", 7: "#35445c", 8: "#d7dee8", 9: "#7c8aa0", 10: "#7b5233",
        11: "#f5b942", 12: "#38bdf8", 13: SHARED_EYE, 14: "#fbbf24", 15: "#f8fafc"}),
    ("Frost Warden", "frost", {
        1: SHARED_OUTLINE, 2: "#f2d3c2", 3: "#c79a8c", 4: "#dbeafe", 5: "#93a8c8",
        6: "#7db8f0", 7: "#2f6aa8", 8: "#e6edf6", 9: "#8fa0b8", 10: "#56657e",
        11: "#fcd34d", 12: "#7dd3fc", 13: SHARED_EYE, 14: "#bae6fd", 15: "#ffffff"}),
    ("Ochre Delver", "ochre", {
        1: SHARED_OUTLINE, 2: "#d9a066", 3: "#a56f42", 4: "#4a2c17", 5: "#2d1a0d",
        6: "#d99a3d", 7: "#8a4b1c", 8: "#d6c3a5", 9: "#8a765d", 10: "#6b4423",
        11: "#ffd166", 12: "#f97316", 13: SHARED_EYE, 14: "#fde047", 15: "#fff7e0"}),
    ("Ink Scribe", "ink", {
        1: SHARED_OUTLINE, 2: "#c99a7a", 3: "#996e55", 4: "#1c1c22", 5: "#101015",
        6: "#8d6e63", 7: "#1f2937", 8: "#b8c0cc", 9: "#4b5563", 10: "#3b2f2a",
        11: "#d4b06a", 12: "#a78bfa", 13: SHARED_EYE, 14: "#c4b5fd", 15: "#ede9fe"}),
    ("Bone Chanter", "bone", {
        1: SHARED_OUTLINE, 2: "#d8b49a", 3: "#a8826b", 4: "#5b4a4a", 5: "#3a2e2e",
        6: "#ece5d8", 7: "#a89e8e", 8: "#f1ece2", 9: "#b0a695", 10: "#6e5a48",
        11: "#e8b84a", 12: "#f43f5e", 13: SHARED_EYE, 14: "#fb7185", 15: "#ffffff"}),
    ("Moss Ranger", "moss", {
        1: SHARED_OUTLINE, 2: "#d2a37c", 3: "#9e7352", 4: "#5a3a1c", 5: "#382310",
        6: "#5a8a2a", 7: "#2f4a14", 8: "#9aa88c", 9: "#5c6a52", 10: "#6b4a2c",
        11: "#d9b64a", 12: "#34d399", 13: SHARED_EYE, 14: "#6ee7b7", 15: "#f0fdf4"}),
    ("Ember Smith", None, {
        1: SHARED_OUTLINE, 2: "#c98f66", 3: "#96633f", 4: "#2a1a14", 5: "#180d0a",
        6: "#b23a2a", 7: "#5e1a14", 8: "#d6cfc4", 9: "#7a6f66", 10: "#5b3a22",
        11: "#fbbf24", 12: "#fb923c", 13: SHARED_EYE, 14: "#f97316", 15: "#fff4e6"}),
    ("Tide Oracle", None, {
        1: SHARED_OUTLINE, 2: "#e6b99a", 3: "#b38668", 4: "#1e3a5f", 5: "#12233c",
        6: "#2e8b9a", 7: "#164e63", 8: "#cfe8ea", 9: "#6b9aa3", 10: "#3f5b5e",
        11: "#f4d06f", 12: "#67e8f9", 13: SHARED_EYE, 14: "#22d3ee", 15: "#ecfeff"}),
    ("Gilded Noble", None, {
        1: SHARED_OUTLINE, 2: "#f0c7a8", 3: "#bf9070", 4: "#e2b04a", 5: "#a8792a",
        6: "#9b1c31", 7: "#4c0f1c", 8: "#f0d28a", 9: "#a37b3c", 10: "#5e3a22",
        11: "#ffd35c", 12: "#7dd3fc", 13: SHARED_EYE, 14: "#ffd35c", 15: "#fffbe8"}),
    ("Umbra Rogue", None, {
        1: SHARED_OUTLINE, 2: "#b98a6e", 3: "#8a5f47", 4: "#11131c", 5: "#08090f",
        6: "#3b3f6b", 7: "#1c1e38", 8: "#a5b4c8", 9: "#566079", 10: "#2e2a2a",
        11: "#c9a24a", 12: "#a78bfa", 13: SHARED_EYE, 14: "#8b5cf6", 15: "#ede9fe"}),
    ("Verdant Alchemist", None, {
        1: SHARED_OUTLINE, 2: "#e3b592", 3: "#b08664", 4: "#5c3b2e", 5: "#38221a",
        6: "#1f7a5c", 7: "#0f4034", 8: "#d9d2c0", 9: "#7e7a68", 10: "#6a4a2e",
        11: "#e9c46a", 12: "#fde047", 13: SHARED_EYE, 14: "#a3e635", 15: "#f7fee7"}),
    ("Dawn Pilgrim", None, {
        1: SHARED_OUTLINE, 2: "#c78e66", 3: "#956444", 4: "#6d4c33", 5: "#44301f",
        6: "#e8d8b0", 7: "#a6895a", 8: "#c9c2b6", 9: "#7d766c", 10: "#7a5a3a",
        11: "#f6c453", 12: "#fb7185", 13: SHARED_EYE, 14: "#fdba74", 15: "#fffaf0"}),
]


def rgb(hex_str: str) -> tuple[int, int, int]:
    h = hex_str.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


def rgba(hex_str: str, a: int = 255) -> tuple[int, int, int, int]:
    return rgb(hex_str) + (a,)


def palette_rgba(entry) -> list[tuple[int, int, int, int]]:
    """Return 16 RGBA texels for a palette entry (index 0 transparent)."""
    _, _, cmap = entry
    out = [(0, 0, 0, 0)]
    for i in range(1, 16):
        out.append(rgba(cmap[i]))
    return out


# ---------------------------------------------------------------------------
# sRGB pre-encoded mask bytes
# ---------------------------------------------------------------------------
# hero_atlas.png stores one palette index per opaque pixel in R=G=B.  Because
# billboard_palette.gdshader samples the atlas through ``source_color`` (sRGB ->
# linear), a raw byte of srgb_encode((index + 0.5) / 16) decodes to exactly
# (index + 0.5) / 16 in the fragment shader, landing on texel `index` of a 16px
# wide LUT (and on the ModularSpriteAssembler._mask_value scheme).

def _srgb_encode(u: float) -> float:
    return 12.92 * u if u <= 0.0031308 else 1.055 * (u ** (1.0 / 2.4)) - 0.055


MASK_BYTES = [int(round(255.0 * _srgb_encode((i + 0.5) / 16.0))) for i in range(16)]


# ---------------------------------------------------------------------------
# Minimal stdlib PNG encoder / decoder
# ---------------------------------------------------------------------------

def png_encode(width: int, height: int, rows: list[bytes]) -> bytes:
    """Encode RGBA8 rows (each row is width*4 bytes) as a non-interlaced PNG."""
    if len(rows) != height or any(len(r) != width * 4 for r in rows):
        raise ValueError("row buffer does not match %dx%d RGBA" % (width, height))
    raw = bytearray()
    for r in rows:
        raw.append(0)  # filter type 0 (None)
        raw.extend(r)

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(
            ">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr)
            + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b""))


def _paeth(a: int, b: int, c: int) -> int:
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    if pb <= pc:
        return b
    return c


def png_decode(data: bytes) -> tuple[int, int, list[list[tuple[int, int, int, int]]]]:
    """Strict stdlib decoder for 8-bit RGBA non-interlaced PNGs (verification)."""
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("bad PNG signature")
    pos = 8
    width = height = 0
    idat = bytearray()
    seen_ihdr = False
    seen_iend = False
    while pos + 8 <= len(data):
        (length,) = struct.unpack(">I", data[pos:pos + 4])
        tag = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + length]
        (crc,) = struct.unpack(">I", data[pos + 8 + length:pos + 12 + length])
        if zlib.crc32(tag + body) & 0xFFFFFFFF != crc:
            raise ValueError("CRC mismatch in chunk %r" % tag)
        pos += 12 + length
        if tag == b"IHDR":
            width, height, depth, ctype, comp, filt, interlace = struct.unpack(">IIBBBBB", body)
            if (depth, ctype, comp, filt, interlace) != (8, 6, 0, 0, 0):
                raise ValueError("expected 8-bit RGBA non-interlaced PNG")
            seen_ihdr = True
        elif tag == b"IDAT":
            idat.extend(body)
        elif tag == b"IEND":
            seen_iend = True
            break
    if not (seen_ihdr and seen_iend):
        raise ValueError("missing IHDR/IEND")
    raw = zlib.decompress(bytes(idat))
    stride = width * 4
    if len(raw) != (stride + 1) * height:
        raise ValueError("decompressed size mismatch")
    bpp = 4
    prev = bytearray(stride)
    rows = []
    off = 0
    for _ in range(height):
        ftype = raw[off]
        line = bytearray(raw[off + 1:off + 1 + stride])
        off += stride + 1
        for i in range(stride):
            a = line[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            if ftype == 0:
                pass
            elif ftype == 1:
                line[i] = (line[i] + a) & 0xFF
            elif ftype == 2:
                line[i] = (line[i] + b) & 0xFF
            elif ftype == 3:
                line[i] = (line[i] + ((a + b) >> 1)) & 0xFF
            elif ftype == 4:
                line[i] = (line[i] + _paeth(a, b, c)) & 0xFF
            else:
                raise ValueError("bad filter type %d" % ftype)
        prev = line
        rows.append([tuple(line[x * 4:x * 4 + 4]) for x in range(width)])
    return width, height, rows


# ---------------------------------------------------------------------------
# Pixel cell + drawing primitives (hero atlas)
# ---------------------------------------------------------------------------

def bresenham(x0: int, y0: int, x1: int, y1: int) -> list[tuple[int, int]]:
    pts = []
    dx = abs(x1 - x0)
    dy = -abs(y1 - y0)
    sx = 1 if x0 < x1 else -1
    sy = 1 if y0 < y1 else -1
    err = dx + dy
    x, y = x0, y0
    while True:
        pts.append((x, y))
        if x == x1 and y == y1:
            break
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x += sx
        if e2 <= dx:
            err += dx
            y += sy
    return pts


def point_in_poly(px: float, py: float, pts: list[tuple[float, float]]) -> bool:
    inside = False
    n = len(pts)
    j = n - 1
    for i in range(n):
        xi, yi = pts[i]
        xj, yj = pts[j]
        if (yi > py) != (yj > py):
            x_cross = xi + (py - yi) * (xj - xi) / (yj - yi)
            if px < x_cross:
                inside = not inside
        j = i
    return inside


class Cell:
    """48x48 grid of palette indices (-1 = transparent)."""

    __slots__ = ("px",)

    def __init__(self) -> None:
        self.px = [[-1] * HERO_CELL for _ in range(HERO_CELL)]

    def put(self, x, y, v: int) -> None:
        x = int(round(x))
        y = int(round(y))
        if 0 <= x < HERO_CELL and 0 <= y < HERO_CELL:
            self.px[y][x] = v

    def rect(self, x0: int, y0: int, x1: int, y1: int, v: int) -> None:
        if x1 < x0:
            x0, x1 = x1, x0
        if y1 < y0:
            y0, y1 = y1, y0
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, v)

    def limb(self, p0, p1, w: int, v: int) -> None:
        """Thick Bresenham segment using a w x w square brush."""
        x0, y0 = int(round(p0[0])), int(round(p0[1]))
        x1, y1 = int(round(p1[0])), int(round(p1[1]))
        lo = -(w // 2)
        hi = lo + w - 1
        for (x, y) in bresenham(x0, y0, x1, y1):
            for oy in range(lo, hi + 1):
                for ox in range(lo, hi + 1):
                    self.put(x + ox, y + oy, v)

    def line(self, x0, y0, x1, y1, v: int, thick: int = 1) -> None:
        self.limb((x0, y0), (x1, y1), thick, v)

    def disc(self, cx, cy, r: float, v: int) -> None:
        for y in range(int(math.floor(cy - r)) - 1, int(math.ceil(cy + r)) + 2):
            for x in range(int(math.floor(cx - r)) - 1, int(math.ceil(cx + r)) + 2):
                if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                    self.put(x, y, v)

    def ellipse(self, cx, cy, rx: float, ry: float, v: int) -> None:
        for y in range(int(math.floor(cy - ry)) - 1, int(math.ceil(cy + ry)) + 2):
            for x in range(int(math.floor(cx - rx)) - 1, int(math.ceil(cx + rx)) + 2):
                if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                    self.put(x, y, v)

    def poly(self, pts, v: int) -> None:
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        for y in range(max(0, int(math.floor(min(ys)))), min(HERO_CELL - 1, int(math.ceil(max(ys)))) + 1):
            for x in range(max(0, int(math.floor(min(xs)))), min(HERO_CELL - 1, int(math.ceil(max(xs)))) + 1):
                if point_in_poly(x + 0.5, y + 0.5, pts):
                    self.px[y][x] = v

    def outline(self, v: int = IDX_OUTLINE) -> None:
        """Add a 1px silhouette outline around filled pixels (4-neighbourhood)."""
        add = []
        for y in range(HERO_CELL):
            for x in range(HERO_CELL):
                if self.px[y][x] != -1:
                    continue
                for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + ox, y + oy
                    if 0 <= nx < HERO_CELL and 0 <= ny < HERO_CELL and self.px[ny][nx] != -1:
                        add.append((x, y))
                        break
        for x, y in add:
            self.px[y][x] = v

    def opaque_count(self) -> int:
        return sum(1 for row in self.px for v in row if v != -1)


# ---------------------------------------------------------------------------
# Hero atlas -- shared pose tables
# ---------------------------------------------------------------------------
# Coordinates: 48x48 cell, ground line y=43, figure faces screen-right.
# Front-diagonal = facing the camera / lower-right; back-diagonal = facing away
# (upper-right).  Both angles keep the main hand on screen-right and the off
# hand on screen-left.  Mirror horizontally for leftward movement.

FRONT_POSE = {
    "idle":         dict(dx=0, dy=0, hdx=0, hdy=0, cape=0, legs="stand", tail=0, mood="idle"),
    "walk":         dict(dx=1, dy=0, hdx=2, hdy=1, cape=2, legs="stride", tail=-2, mood="walk"),
    "attack":       dict(dx=3, dy=1, hdx=4, hdy=2, cape=3, legs="lunge", tail=-3, mood="attack"),
    "block":        dict(dx=-1, dy=1, hdx=-1, hdy=2, cape=0, legs="brace", tail=1, mood="block"),
    "hit":          dict(dx=-3, dy=1, hdx=-5, hdy=3, cape=1, legs="recoil", tail=2, mood="hit"),
    "death":        dict(dx=0, dy=0, hdx=0, hdy=0, cape=0, legs="stand", tail=0, mood="death"),
    "weapon_swing": dict(dx=1, dy=0, hdx=1, hdy=0, cape=3, legs="brace", tail=-2, mood="swing"),
}
BACK_POSE = {
    "idle":         dict(dx=0, dy=0, hdx=0, hdy=0, cape=0, legs="stand", tail=0, mood="idle"),
    "walk":         dict(dx=1, dy=0, hdx=2, hdy=1, cape=2, legs="stride", tail=-2, mood="walk"),
    "attack":       dict(dx=3, dy=1, hdx=3, hdy=1, cape=3, legs="lunge", tail=-3, mood="attack"),
    "block":        dict(dx=-1, dy=1, hdx=-1, hdy=2, cape=0, legs="brace", tail=1, mood="block"),
    "hit":          dict(dx=-3, dy=1, hdx=-4, hdy=2, cape=1, legs="recoil", tail=2, mood="hit"),
    "death":        dict(dx=0, dy=0, hdx=0, hdy=0, cape=0, legs="stand", tail=0, mood="death"),
    "weapon_swing": dict(dx=1, dy=0, hdx=1, hdy=0, cape=3, legs="brace", tail=-2, mood="swing"),
}

# (hip, knee, ankle, boot_x, boot_w) pairs: back leg first, front leg second.
LEG_MODES = {
    "stand":  [((18, 29), (18, 34), (18, 38), 15, 6), ((25, 29), (26, 34), (26, 38), 24, 6)],
    "stride": [((19, 29), (16, 34), (14, 37), 10, 5), ((25, 29), (28, 34), (29, 38), 27, 6)],
    "lunge":  [((19, 30), (15, 35), (11, 38), 6, 6),  ((25, 30), (31, 34), (31, 38), 29, 6)],
    "brace":  [((18, 30), (15, 35), (14, 38), 11, 6), ((25, 30), (29, 35), (29, 38), 26, 6)],
    "recoil": [((18, 30), (13, 35), (11, 38), 7, 6),  ((24, 30), (25, 35), (25, 38), 22, 6)],
}

# Main-hand poses: shoulder, elbow, hand, sword tip (absolute cells, screen-right arm).
MAIN_POSES = {
    "idle":         dict(shoulder=(29, 19), elbow=(31, 22), hand=(32, 26), tip=(38, 8)),
    "walk":         dict(shoulder=(29, 19), elbow=(30, 23), hand=(31, 27), tip=(45, 33)),
    "attack":       dict(shoulder=(31, 20), elbow=(33, 22), hand=(33, 24), tip=(46, 22)),
    "block":        dict(shoulder=(28, 20), elbow=(32, 23), hand=(34, 27), tip=(35, 9)),
    "hit":          dict(shoulder=(27, 20), elbow=(31, 19), hand=(33, 19), tip=(43, 32)),
    "weapon_swing": dict(shoulder=(30, 18), elbow=(31, 13), hand=(32, 10), tip=(46, 7)),
}

# Off-hand poses: shoulder is relative to the torso (pose dx/dy are added);
# elbow/hand/shield are absolute.  shield = (left, top, shear).
OFFHAND_POSES = {
    "idle":         dict(shoulder=(15, 19), elbow=(13, 24), hand=(12, 27), shield=(7, 21), shear=0.0),
    "walk":         dict(shoulder=(15, 19), elbow=(12, 24), hand=(11, 26), shield=(5, 23), shear=-2.0),
    "attack":       dict(shoulder=(16, 20), elbow=(20, 23), hand=(23, 25), shield=(18, 21), shear=1.0),
    "block":        dict(shoulder=(15, 20), elbow=(17, 24), hand=(19, 24), shield=(14, 15), shear=0.0),
    "hit":          dict(shoulder=(16, 20), elbow=(10, 25), hand=(9, 30), shield=(3, 26), shear=-4.0),
    "weapon_swing": dict(shoulder=(15, 19), elbow=(13, 23), hand=(12, 25), shield=(6, 25), shear=-1.0),
}


# ---------------------------------------------------------------------------
# Hero atlas -- Body / Armor layer (row 0)
# ---------------------------------------------------------------------------

def draw_boot(cell: Cell, x: int, y: int, w: int = 6, h: int = 5, toe: int = 1) -> None:
    cell.rect(x, y, x + w - 1, y + h - 1, IDX_LEATHER)
    cell.rect(x, y, x + w - 1, y, IDX_CLOTH_2)                 # folded cuff
    cell.put(x + 1, y + 1, IDX_HIGHLIGHT)                      # buckle glint
    cell.rect(x, y + h - 1, x + w - 1, y + h - 1, IDX_OUTLINE)  # sole
    if toe > 0:
        cell.rect(x + w, y + 2, x + w + 2, y + h - 1, IDX_METAL)
        cell.rect(x + w, y + h - 1, x + w + 2, y + h - 1, IDX_OUTLINE)
        cell.put(x + w, y + 2, IDX_HIGHLIGHT)
        cell.put(x + w + 1, y + 3, IDX_METAL_DARK)
    elif toe < 0:
        cell.rect(x - 3, y + 2, x - 1, y + h - 1, IDX_METAL)
        cell.rect(x - 3, y + h - 1, x - 1, y + h - 1, IDX_OUTLINE)
        cell.put(x - 2, y + 2, IDX_HIGHLIGHT)


def draw_leg(cell: Cell, hip, knee, ankle, boot_x: int, boot_w: int = 6, toe: int = 1) -> None:
    cell.limb(hip, knee, 4, IDX_CLOTH_2)
    cell.limb(knee, ankle, 4, IDX_CLOTH_2)
    # cloth highlight along the upper/front edge of the thigh
    cell.limb((hip[0] + 1, hip[1] - 1), (knee[0] + 1, knee[1] - 1), 1, IDX_CLOTH)
    kx, ky = knee
    cell.disc(kx, ky, 1.7, IDX_METAL_DARK)
    cell.put(kx - 1, ky - 1, IDX_METAL)
    cell.put(kx, ky - 1, IDX_HIGHLIGHT)
    draw_boot(cell, boot_x, 39, boot_w, 5, toe)


def draw_legs(cell: Cell, mode: str) -> None:
    for hip, knee, ankle, boot_x, boot_w in LEG_MODES[mode]:
        draw_leg(cell, hip, knee, ankle, boot_x, boot_w)


def draw_cape_front(cell: Cell, dx: int, dy: int, flare: int) -> None:
    fb = flare // 2
    pts = [(15 + dx, 16 + dy), (12 + dx, 21 + dy), (9 - flare + fb, 31 + dy),
           (7 - flare + fb, 37 + dy), (15 + fb, 37 + dy), (18 + dx, 29 + dy), (18 + dx, 20 + dy)]
    cell.poly(pts, IDX_CLOTH_2)
    cell.line(13 + dx, 20 + dy, 10 - fb, 35 + dy, IDX_CLOTH, 1)
    cell.line(16 + dx, 25 + dy, 13 - fb, 35 + dy, IDX_CLOTH, 1)
    for x in (9 - flare + fb, 12 - fb, 14):
        cell.put(x, 36 + dy, IDX_GOLD)


def draw_torso_front(cell: Cell, dx: int, dy: int) -> None:
    def R(x0, y0, x1, y1, v):
        cell.rect(x0 + dx, y0 + dy, x1 + dx, y1 + dy, v)

    def P(x, y, v):
        cell.put(x + dx, y + dy, v)

    # tunic underneath the cuirass
    R(15, 17, 29, 30, IDX_CLOTH)
    R(15, 17, 17, 30, IDX_CLOTH_2)
    R(15, 28, 29, 30, IDX_CLOTH_2)
    R(19, 16, 25, 16, IDX_GOLD)                      # collar
    # cuirass plates
    R(20, 18, 28, 27, IDX_METAL)
    R(19, 19, 29, 26, IDX_METAL)
    R(28, 19, 29, 26, IDX_METAL_DARK)
    R(20, 27, 28, 27, IDX_METAL_DARK)
    R(21, 19, 22, 22, IDX_HIGHLIGHT)
    P(21, 23, IDX_METAL)
    P(22, 23, IDX_METAL)
    for x in range(20, 28):                          # horizontal plate seam
        P(x, 23, IDX_METAL_DARK)
    for y in (24, 25, 26):                           # vertical seam
        P(25, y, IDX_METAL_DARK)
    # chest gem
    R(23, 19, 24, 21, IDX_ACCENT)
    P(23, 19, IDX_HIGHLIGHT)
    P(24, 21, IDX_METAL_DARK)
    # belt + buckle
    R(16, 28, 29, 29, IDX_LEATHER)
    R(23, 28, 25, 29, IDX_GOLD)
    P(24, 28, IDX_HIGHLIGHT)
    # tassets and tabard
    R(16, 30, 20, 33, IDX_METAL_DARK)
    R(16, 30, 20, 30, IDX_METAL)
    P(17, 30, IDX_HIGHLIGHT)
    P(17, 32, IDX_GOLD)
    R(24, 30, 29, 33, IDX_METAL)
    R(24, 33, 29, 33, IDX_METAL_DARK)
    R(28, 31, 29, 33, IDX_METAL_DARK)
    P(25, 31, IDX_HIGHLIGHT)
    P(26, 32, IDX_GOLD)
    R(21, 30, 23, 34, IDX_CLOTH_2)
    P(22, 31, IDX_CLOTH)
    P(22, 35, IDX_GOLD)
    P(21, 34, IDX_GOLD)
    P(23, 34, IDX_GOLD)
    # back (screen-left) pauldron
    R(13, 15, 17, 15, IDX_METAL)
    R(12, 16, 18, 17, IDX_METAL)
    R(12, 18, 18, 18, IDX_METAL_DARK)
    R(13, 19, 17, 19, IDX_METAL_DARK)
    P(14, 16, IDX_HIGHLIGHT)
    P(15, 16, IDX_HIGHLIGHT)
    P(16, 17, IDX_GOLD)
    # front (screen-right) pauldron
    R(28, 15, 32, 15, IDX_METAL)
    R(27, 16, 33, 17, IDX_METAL)
    R(28, 18, 33, 18, IDX_METAL_DARK)
    R(28, 19, 32, 19, IDX_METAL_DARK)
    R(27, 18, 27, 18, IDX_METAL_DARK)
    P(29, 16, IDX_HIGHLIGHT)
    P(30, 16, IDX_HIGHLIGHT)
    P(29, 17, IDX_HIGHLIGHT)
    R(30, 18, 32, 18, IDX_GOLD)


def body_front(cell: Cell, state: str, pose: dict) -> None:
    if state == "death":
        body_death_front(cell)
        cell.outline()
        return
    draw_cape_front(cell, pose["dx"], pose["dy"], pose["cape"])
    draw_legs(cell, pose["legs"])
    draw_torso_front(cell, pose["dx"], pose["dy"])
    cell.outline()


def body_death_front(cell: Cell) -> None:
    # cape spread on the flagstones
    cell.poly([(7, 43), (12, 36), (22, 34), (33, 36), (40, 41), (38, 45), (11, 45)], IDX_CLOTH_2)
    cell.line(9, 42, 17, 37, IDX_CLOTH, 1)
    cell.line(13, 43, 22, 38, IDX_CLOTH, 1)
    cell.line(24, 41, 31, 39, IDX_CLOTH, 1)
    # legs stretched to the left
    cell.limb((17, 37), (11, 37), 4, IDX_CLOTH_2)
    cell.limb((17, 41), (11, 42), 4, IDX_CLOTH_2)
    cell.limb((16, 36), (12, 36), 1, IDX_CLOTH)
    cell.limb((16, 40), (12, 41), 1, IDX_CLOTH)
    # fallen boots (toes pointing left)
    cell.rect(4, 34, 10, 39, IDX_LEATHER)
    cell.rect(4, 34, 10, 34, IDX_CLOTH_2)
    cell.rect(2, 35, 4, 39, IDX_METAL)
    cell.put(3, 36, IDX_HIGHLIGHT)
    cell.rect(4, 39, 10, 39, IDX_OUTLINE)
    cell.rect(5, 40, 11, 44, IDX_LEATHER)
    cell.rect(5, 40, 11, 40, IDX_CLOTH_2)
    cell.rect(3, 41, 5, 44, IDX_METAL)
    cell.put(4, 42, IDX_HIGHLIGHT)
    cell.rect(5, 44, 11, 44, IDX_OUTLINE)
    # hips + belt
    cell.rect(14, 36, 18, 43, IDX_LEATHER)
    cell.rect(15, 38, 17, 40, IDX_GOLD)
    cell.put(15, 38, IDX_HIGHLIGHT)
    # cuirass on its back
    cell.rect(18, 35, 29, 43, IDX_METAL)
    cell.rect(18, 35, 19, 43, IDX_CLOTH)
    cell.rect(28, 36, 29, 43, IDX_METAL_DARK)
    cell.rect(19, 43, 29, 43, IDX_METAL_DARK)
    cell.rect(20, 35, 24, 35, IDX_HIGHLIGHT)
    cell.rect(22, 37, 22, 40, IDX_METAL_DARK)
    cell.rect(26, 37, 26, 41, IDX_METAL_DARK)
    cell.rect(23, 37, 24, 38, IDX_ACCENT)
    cell.put(23, 37, IDX_HIGHLIGHT)
    # pauldron + tabard flaring to the right
    cell.rect(29, 35, 32, 39, IDX_METAL)
    cell.rect(32, 37, 32, 39, IDX_METAL_DARK)
    cell.rect(30, 39, 32, 39, IDX_METAL_DARK)
    cell.put(30, 36, IDX_HIGHLIGHT)
    cell.rect(29, 41, 32, 43, IDX_CLOTH_2)
    cell.put(31, 42, IDX_GOLD)
    cell.put(30, 43, IDX_GOLD)


def draw_cape_back(cell: Cell, dx: int, dy: int, flare: int) -> None:
    fb = flare
    # collar
    cell.rect(16 + dx, 14 + dy, 30 + dx, 15 + dy, IDX_CLOTH_2)
    cell.rect(17 + dx, 14 + dy, 29 + dx, 14 + dy, IDX_GOLD)
    cell.put(18 + dx, 14 + dy, IDX_HIGHLIGHT)
    # main cloak panel
    base_left = None
    base_right = None
    for i, y in enumerate(range(16, 36)):
        t = i / 19.0
        left = int(round(14 + dx - t * (3 + fb)))
        right = int(round(31 + dx + t * (1.5 + 0.35 * fb)))
        base_left, base_right = left, right
        for x in range(left, right + 1):
            cell.put(x, y + dy, IDX_CLOTH_2)
        fx1 = int(round(18 + dx - t * (1 + 0.4 * fb)))
        for k in (0, 1):
            cell.put(fx1 + k, y + dy, IDX_CLOTH)
        fx2 = int(round(26 + dx - t * (0.5 + 0.3 * fb)))
        cell.put(fx2, y + dy, IDX_CLOTH)
    # swallow-tail hem with a centre notch
    lb, rb = base_left, base_right
    for k in range(4):
        y = 36 + k + dy
        # left tail drifts inward as it descends
        x0 = lb + k
        x1 = lb + 5 - k
        for x in range(x0, x1 + 1):
            cell.put(x, y, IDX_CLOTH_2)
        if k < 3:
            cell.put(lb + 2 + k, y, IDX_CLOTH)
        # right tail
        rx0 = rb - 5 + k
        rx1 = rb - k
        for x in range(rx0, rx1 + 1):
            cell.put(x, y, IDX_CLOTH_2)
        if k < 3:
            cell.put(rb - 2 - k, y, IDX_CLOTH)
    # gold sigil: compass diamond (Moebius star motif)
    sx, sy = 22 + dx, 25 + dy
    for ox in range(-5, 6):
        for oy in range(-5, 6):
            d = abs(ox) + abs(oy)
            if d == 5 and (ox == 0 or oy == 0):
                col = IDX_GOLD
            elif d == 4:
                col = IDX_GOLD
            elif d == 3 and (ox == 0 or oy == 0):
                col = IDX_ACCENT
            elif d == 2:
                col = IDX_ACCENT
            elif d == 0:
                col = IDX_HIGHLIGHT
            else:
                continue
            cell.put(sx + ox, sy + oy, col)
    # hem dashes
    for x in range(lb + 1, rb, 4):
        cell.put(x, 35 + dy, IDX_GOLD)


def body_back(cell: Cell, state: str, pose: dict) -> None:
    if state == "death":
        body_death_back(cell)
        cell.outline()
        return
    dx, dy, flare = pose["dx"], pose["dy"], pose["cape"]
    draw_legs(cell, pose["legs"])
    draw_cape_back(cell, dx, dy, flare)
    # pauldrons seen from behind
    cell.rect(10 + dx, 15 + dy, 15 + dx, 15 + dy, IDX_METAL)
    cell.rect(9 + dx, 16 + dy, 15 + dx, 17 + dy, IDX_METAL)
    cell.rect(9 + dx, 18 + dy, 14 + dx, 18 + dy, IDX_METAL_DARK)
    cell.rect(10 + dx, 19 + dy, 14 + dx, 19 + dy, IDX_METAL_DARK)
    cell.put(12 + dx, 16 + dy, IDX_HIGHLIGHT)
    cell.put(13 + dx, 16 + dy, IDX_HIGHLIGHT)
    cell.put(11 + dx, 17 + dy, IDX_GOLD)
    cell.rect(29 + dx, 15 + dy, 34 + dx, 15 + dy, IDX_METAL)
    cell.rect(29 + dx, 16 + dy, 35 + dx, 17 + dy, IDX_METAL)
    cell.rect(30 + dx, 18 + dy, 35 + dx, 18 + dy, IDX_METAL_DARK)
    cell.rect(30 + dx, 19 + dy, 34 + dx, 19 + dy, IDX_METAL_DARK)
    cell.put(31 + dx, 16 + dy, IDX_HIGHLIGHT)
    cell.put(32 + dx, 16 + dy, IDX_HIGHLIGHT)
    cell.put(33 + dx, 17 + dy, IDX_GOLD)
    cell.outline()


def body_death_back(cell: Cell) -> None:
    # boots and legs (same fall direction as the front view)
    cell.rect(5, 35, 11, 40, IDX_LEATHER)
    cell.rect(5, 35, 11, 35, IDX_CLOTH_2)
    cell.rect(3, 36, 5, 40, IDX_METAL)
    cell.put(4, 37, IDX_HIGHLIGHT)
    cell.rect(6, 41, 12, 44, IDX_LEATHER)
    cell.rect(6, 41, 12, 41, IDX_CLOTH_2)
    cell.rect(4, 42, 6, 44, IDX_METAL)
    cell.put(5, 43, IDX_HIGHLIGHT)
    cell.limb((16, 37), (11, 37), 4, IDX_CLOTH_2)
    cell.limb((16, 41), (12, 42), 4, IDX_CLOTH_2)
    # cloak draped over the fallen body
    cell.poly([(10, 44), (13, 36), (22, 33), (32, 34), (40, 40), (39, 45), (14, 45)], IDX_CLOTH_2)
    cell.line(15, 43, 22, 36, IDX_CLOTH, 1)
    cell.line(21, 44, 29, 38, IDX_CLOTH, 1)
    cell.line(29, 44, 35, 41, IDX_CLOTH, 1)
    # shoulder guard peeking out on the right
    cell.rect(33, 36, 37, 39, IDX_METAL)
    cell.rect(36, 38, 37, 39, IDX_METAL_DARK)
    cell.put(34, 37, IDX_HIGHLIGHT)
    cell.put(35, 37, IDX_HIGHLIGHT)
    # small sigil
    sx, sy = 26, 40
    for ox, oy, col in ((0, -2, IDX_GOLD), (-2, 0, IDX_GOLD), (2, 0, IDX_GOLD), (0, 2, IDX_GOLD),
                        (-1, 0, IDX_ACCENT), (1, 0, IDX_ACCENT), (0, -1, IDX_ACCENT), (0, 1, IDX_ACCENT),
                        (0, 0, IDX_HIGHLIGHT)):
        cell.put(sx + ox, sy + oy, col)
    for x in range(14, 38, 5):
        cell.put(x, 44, IDX_GOLD)


# ---------------------------------------------------------------------------
# Hero atlas -- Head / Hair layer (row 1)
# ---------------------------------------------------------------------------

def draw_ponytail_front(cell: Cell, dx: int, dy: int, tail: int) -> None:
    rows = [(6, 17, 17), (7, 16, 17), (8, 15, 17), (9, 15, 17), (10, 14, 17),
            (11, 14 + tail, 16 + tail), (12, 13 + tail, 16 + tail), (13, 14 + tail, 15 + tail)]
    for y, x0, x1 in rows:
        cell.rect(x0 + dx, y + dy, x1 + dx, y + dy, IDX_HAIR)
    for x, y in ((17, 8), (17, 9), (16 + tail, 12), (15 + tail, 13)):
        cell.put(x + dx, y + dy, IDX_HAIR_SHADOW)
    cell.put(16 + dx, 7 + dy, IDX_GOLD)      # hair tie
    cell.put(17 + dx, 7 + dy, IDX_GOLD)


def head_front(cell: Cell, state: str, pose: dict) -> None:
    if state == "death":
        head_death_front(cell)
        cell.outline()
        return
    dx, dy, tail, mood = pose["hdx"], pose["hdy"], pose["tail"], pose["mood"]

    def P(x, y, v):
        cell.put(x + dx, y + dy, v)

    def R(x0, y0, x1, y1, v):
        cell.rect(x0 + dx, y0 + dy, x1 + dx, y1 + dy, v)

    draw_ponytail_front(cell, dx, dy, tail)
    # neck
    R(21, 12, 25, 15, IDX_SKIN_SHADOW)
    R(22, 12, 24, 12, IDX_SKIN)
    # ear
    R(18, 9, 19, 11, IDX_SKIN)
    P(18, 10, IDX_SKIN_SHADOW)
    # face base (3/4 view turned to screen-right)
    R(19, 6, 29, 12, IDX_SKIN)
    R(20, 13, 28, 13, IDX_SKIN)
    R(22, 14, 26, 14, IDX_SKIN_SHADOW)
    R(19, 7, 20, 12, IDX_SKIN_SHADOW)
    P(20, 7, IDX_SKIN)
    P(20, 8, IDX_SKIN)
    P(29, 11, IDX_SKIN_SHADOW)
    P(29, 12, IDX_SKIN_SHADOW)
    P(21, 13, IDX_SKIN_SHADOW)
    P(27, 13, IDX_SKIN_SHADOW)
    P(28, 12, IDX_SKIN_SHADOW)
    # hair: swept crown + circlet + sideburn
    R(21, 2, 27, 2, IDX_HAIR)
    R(19, 3, 29, 3, IDX_HAIR)
    R(18, 4, 30, 4, IDX_HAIR)
    for x in (21, 22, 23):
        P(x, 3, IDX_HIGHLIGHT)
    P(19, 3, IDX_HIGHLIGHT)
    P(29, 3, IDX_HAIR_SHADOW)
    P(29, 4, IDX_HAIR_SHADOW)
    P(30, 4, IDX_HAIR_SHADOW)
    P(31, 4, IDX_HAIR)                       # swept tip
    R(17, 5, 19, 5, IDX_HAIR)
    R(29, 5, 30, 5, IDX_HAIR)
    # circlet
    for x in range(20, 29):
        P(x, 5, IDX_GOLD)
    P(22, 5, IDX_HIGHLIGHT)
    P(24, 5, IDX_ACCENT)
    P(28, 5, IDX_GOLD)
    R(17, 6, 18, 10, IDX_HAIR)
    P(17, 7, IDX_HAIR_SHADOW)
    P(17, 8, IDX_HAIR_SHADOW)
    P(17, 9, IDX_HAIR_SHADOW)
    P(17, 10, IDX_HAIR_SHADOW)
    P(30, 6, IDX_HAIR)
    P(30, 7, IDX_HAIR_SHADOW)
    P(18, 6, IDX_HAIR_SHADOW)
    # brows
    if mood in ("attack", "swing"):
        for x in (21, 22, 23, 24, 25, 26, 27, 28):
            P(x, 8, IDX_HAIR_SHADOW)
        P(24, 9, IDX_HAIR_SHADOW)
        P(25, 9, IDX_HAIR_SHADOW)
    elif mood == "hit":
        for x, y in ((21, 7), (22, 8), (23, 8), (26, 8), (27, 8), (28, 7)):
            P(x, y, IDX_HAIR_SHADOW)
    elif mood == "block":
        for x in range(21, 29):
            P(x, 8, IDX_HAIR_SHADOW)
    else:
        for x in (21, 22, 23, 26, 27, 28):
            P(x, 8, IDX_HAIR_SHADOW)
    # eyes
    if mood == "hit":
        for x, y in ((21, 9), (22, 10), (23, 9), (26, 9), (27, 10), (28, 9)):
            P(x, y, IDX_EYE)
    elif mood in ("attack", "swing", "block"):
        for (x, y) in ((22, 10), (23, 10), (26, 10), (27, 10)):
            P(x, y, IDX_EYE)
        P(22, 10, IDX_HIGHLIGHT)
        P(26, 10, IDX_HIGHLIGHT)
    else:
        for x in (22, 23, 26, 27):
            P(x, 9, IDX_EYE)
            P(x, 10, IDX_EYE)
        P(22, 9, IDX_HIGHLIGHT)
        P(26, 9, IDX_HIGHLIGHT)
    # nose
    P(25, 11, IDX_SKIN_SHADOW)
    P(25, 12, IDX_SKIN_SHADOW)
    P(26, 11, IDX_SKIN)
    # mouth
    if mood == "attack":
        R(23, 12, 25, 13, IDX_EYE)
        P(24, 12, IDX_HIGHLIGHT)
        P(24, 13, IDX_ACCENT)
        P(22, 12, IDX_SKIN_SHADOW)
    elif mood == "hit":
        R(23, 12, 25, 13, IDX_EYE)
        P(24, 13, IDX_SKIN_SHADOW)
        P(22, 12, IDX_SKIN_SHADOW)
        P(26, 12, IDX_SKIN_SHADOW)
    elif mood == "block":
        for i, x in enumerate(range(22, 27)):
            P(x, 13, IDX_EYE if i % 2 == 0 else IDX_HIGHLIGHT)
    elif mood == "swing":
        R(23, 13, 25, 13, IDX_EYE)
        P(22, 13, IDX_SKIN_SHADOW)
        P(26, 12, IDX_SKIN_SHADOW)
    else:
        P(23, 13, IDX_EYE)
        P(24, 13, IDX_EYE)
        P(25, 13, IDX_SKIN_SHADOW)
    if mood == "hit":
        P(20, 8, IDX_SKIN_SHADOW)
        P(20, 12, IDX_SKIN_SHADOW)
    cell.outline()


def head_death_front(cell: Cell) -> None:
    # ponytail splayed right/top on the flagstones
    cell.rect(43, 34, 46, 35, IDX_HAIR)
    cell.rect(44, 35, 46, 36, IDX_HAIR)
    cell.put(45, 34, IDX_HAIR_SHADOW)
    cell.rect(42, 43, 46, 44, IDX_HAIR)
    cell.put(46, 43, IDX_HAIR_SHADOW)
    cell.put(45, 44, IDX_HAIR_SHADOW)
    # hair mass: top/back of the head points right
    cell.ellipse(41, 39, 5.2, 5.2, IDX_HAIR)
    for (x, y) in ((36, 44), (37, 44), (38, 44), (39, 44), (40, 44), (43, 43), (44, 42), (44, 41),
                   (45, 40), (44, 38), (43, 36), (42, 35), (40, 34)):
        cell.put(x, y, IDX_HAIR_SHADOW)
    for (x, y) in ((39, 35), (40, 35), (41, 36), (42, 37), (42, 40)):
        cell.put(x, y, IDX_HIGHLIGHT)
    # face (lying on its back; crown to the right, chin to the left)
    cell.rect(31, 36, 39, 42, IDX_SKIN)
    for (x, y) in ((31, 36), (31, 42), (30, 37), (30, 41)):
        cell.put(x, y, IDX_SKIN_SHADOW)
    for x in (32, 33, 34, 35):
        cell.put(x, 42, IDX_SKIN_SHADOW)          # jaw shadow along the ground edge
    cell.put(31, 41, IDX_SKIN)
    cell.put(32, 41, IDX_SKIN)
    # fringe + circlet at the hairline
    cell.rect(38, 36, 39, 38, IDX_HAIR)
    cell.put(39, 39, IDX_HAIR_SHADOW)
    cell.put(38, 36, IDX_GOLD)
    cell.put(38, 37, IDX_ACCENT)
    cell.put(38, 38, IDX_GOLD)
    # nose bridge between the closed eyes
    cell.put(35, 39, IDX_SKIN_SHADOW)
    cell.put(35, 40, IDX_SKIN_SHADOW)
    # closed eyes: two 2x2 blocks stacked vertically (rotated face)
    for (x, y) in ((36, 37), (37, 37), (36, 38), (37, 38), (36, 40), (37, 40), (36, 41), (37, 41)):
        cell.put(x, y, IDX_EYE)
    cell.put(36, 37, IDX_HIGHLIGHT)
    cell.put(36, 40, IDX_HIGHLIGHT)
    # open mouth near the chin
    cell.rect(32, 39, 33, 40, IDX_EYE)
    cell.put(32, 39, IDX_HIGHLIGHT)
    cell.put(33, 40, IDX_ACCENT)
    # ear near the ground edge
    cell.put(35, 43, IDX_SKIN)
    cell.put(34, 43, IDX_SKIN_SHADOW)


def head_back(cell: Cell, state: str, pose: dict) -> None:
    if state == "death":
        head_death_back(cell)
        cell.outline()
        return
    dx, dy, tail = pose["hdx"], pose["hdy"], pose["tail"]
    bounce = {"attack": -1, "swing": -1, "hit": 1}.get(pose["mood"], 0)

    def P(x, y, v):
        cell.put(x + dx, y + dy, v)

    def R(x0, y0, x1, y1, v):
        cell.rect(x0 + dx, y0 + dy, x1 + dx, y1 + dy, v)

    # neck (mostly hidden by hair and collar)
    R(21, 12, 25, 14, IDX_SKIN_SHADOW)
    # ears peeking out
    R(16, 9, 17, 11, IDX_SKIN)
    R(30, 9, 31, 11, IDX_SKIN)
    P(16, 10, IDX_SKIN_SHADOW)
    P(31, 10, IDX_SKIN_SHADOW)
    # hair mass covering the whole back of the head
    R(21, 2, 27, 2, IDX_HAIR)
    R(19, 3, 29, 3, IDX_HAIR)
    R(18, 4, 30, 4, IDX_HAIR)
    R(17, 5, 30, 11, IDX_HAIR)
    R(18, 12, 29, 12, IDX_HAIR)
    R(19, 13, 28, 13, IDX_HAIR_SHADOW)
    R(21, 14, 26, 14, IDX_HAIR_SHADOW)
    # highlight streaks
    for (x, y) in ((21, 3), (22, 3), (23, 3), (20, 4), (21, 4), (22, 5), (23, 5), (21, 6), (22, 7), (26, 9)):
        P(x, y, IDX_HIGHLIGHT)
    # shadows on the left edge and lower crown
    for y in range(5, 12):
        P(17, y, IDX_HAIR_SHADOW)
    for x in (18, 19, 27, 28, 29):
        P(x, 11, IDX_HAIR_SHADOW)
    P(30, 10, IDX_HAIR_SHADOW)
    P(30, 11, IDX_HAIR_SHADOW)
    P(24, 11, IDX_HAIR_SHADOW)
    # circlet band across the back of the hair
    for x in range(18, 30):
        P(x, 8, IDX_GOLD)
    P(20, 8, IDX_HIGHLIGHT)
    P(21, 8, IDX_HIGHLIGHT)
    P(24, 8, IDX_ACCENT)
    P(29, 8, IDX_GOLD)
    # ponytail hanging down the back (sways with movement, bounces per state)
    ty = bounce
    segs = [
        (9, 20, 25, 0), (10, 20, 25, 0), (11, 20, 24, 0), (12, 20, 24, 0),
        (13, 20, 23, 1), (14, 20, 23, 1), (15, 20 + tail // 2, 23 + tail // 2, 1),
        (16, 21 + tail // 2, 23 + tail // 2, 1), (17, 21 + tail, 23 + tail, 1),
        (18, 22 + tail, 23 + tail, 1), (19, 22 + tail, 22 + tail, 0),
    ]
    for (y, x0, x1, side) in segs:
        for x in range(x0, x1 + 1):
            col = IDX_HAIR
            if x == x1:
                col = IDX_HAIR_SHADOW
            if x == x0 and side == 0:
                col = IDX_HAIR
            P(x, y + ty, col)
    for (x, y) in ((21, 12), (22, 13), (21, 14)):
        P(x, y + ty, IDX_HIGHLIGHT)
    # gold hair tie
    for x in range(20, 26):
        P(x, 10 + ty, IDX_GOLD)
    P(21, 10 + ty, IDX_HIGHLIGHT)
    P(24, 10 + ty, IDX_ACCENT)
    cell.outline()


def head_death_back(cell: Cell) -> None:
    # ponytail splayed up/right
    cell.rect(42, 34, 45, 35, IDX_HAIR)
    cell.rect(43, 35, 46, 36, IDX_HAIR)
    cell.put(46, 36, IDX_HAIR_SHADOW)
    cell.put(45, 34, IDX_HAIR_SHADOW)
    # face-down head: only hair is visible
    cell.ellipse(38, 39, 6.0, 5.0, IDX_HAIR)
    cell.rect(32, 38, 43, 42, IDX_HAIR)
    cell.rect(33, 43, 41, 43, IDX_HAIR_SHADOW)
    cell.rect(43, 39, 44, 42, IDX_HAIR_SHADOW)
    cell.rect(31, 40, 32, 42, IDX_HAIR_SHADOW)
    for (x, y) in ((36, 36), (37, 36), (38, 36), (37, 37), (41, 37)):
        cell.put(x, y, IDX_HIGHLIGHT)
    # circlet band wrapped over the back of the head
    for (x, y) in ((37, 38), (38, 38), (39, 39), (40, 39), (41, 40), (42, 40)):
        cell.put(x, y, IDX_GOLD)
    cell.put(39, 39, IDX_ACCENT)
    # hair tie near the ponytail root
    cell.put(42, 36, IDX_GOLD)
    cell.put(43, 36, IDX_GOLD)
    cell.put(44, 36, IDX_GOLD)


# ---------------------------------------------------------------------------
# Hero atlas -- Main-Hand layer (row 2)
# ---------------------------------------------------------------------------

def draw_sword(cell: Cell, hand, tip, blade_half: float = 1.25) -> None:
    """Sword from `hand` toward `tip`: gold guard, leather grip, 3px blade."""
    hx, hy = float(hand[0]), float(hand[1])
    tx, ty = float(tip[0]), float(tip[1])
    dx, dy = tx - hx, ty - hy
    length = math.hypot(dx, dy)
    ux, uy = dx / length, dy / length
    px, py = -uy, ux
    hl_side = 1.0 if (px * -0.6 + py * -0.8) > 0 else -1.0
    guard_t = 3.0
    # blade
    steps = int(length * 4)
    for i in range(steps + 1):
        t = guard_t + (length - guard_t) * i / max(1, steps)
        bx, by = hx + ux * t, hy + uy * t
        taper = 1.0
        if t > length - 2.4:
            taper = max(0.0, (length - t) / 2.4)
        half = blade_half * (0.35 + 0.65 * taper)
        for side in (-1, 0, 1):
            if abs(side) > half + 0.05:
                continue
            cx = bx + px * side * 1.05
            cy = by + py * side * 1.05
            if side == 0:
                col = IDX_METAL
            elif side * hl_side > 0:
                col = IDX_HIGHLIGHT
            else:
                col = IDX_METAL_DARK
            if side != 0 and taper < 0.6:
                col = IDX_METAL
            cell.put(round(cx), round(cy), col)
    # tip sparkle pixel
    cell.put(round(tx), round(ty), IDX_HIGHLIGHT)
    # guard (gold crossbar, two pixels thick)
    gx, gy = hx + ux * guard_t, hy + uy * guard_t
    for s in (-3, -2, -1, 0, 1, 2, 3):
        for k in (0.0, 1.0):
            cx = gx + px * (s * 0.95) + ux * k
            cy = gy + py * (s * 0.95) + uy * k
            col = IDX_GOLD
            if s == -1 and k == 0.0:
                col = IDX_HIGHLIGHT
            if abs(s) == 3:
                col = IDX_GOLD
            cell.put(round(cx), round(cy), col)
    # grip
    for i in range(0, 19):
        t = -2.2 + 5.0 * i / 18.0
        bx, by = hx + ux * t, hy + uy * t
        for side in (-0.5, 0.5):
            cell.put(round(bx + px * side), round(by + py * side), IDX_LEATHER)
    # pommel
    pmx, pmy = hx - ux * 3.2, hy - uy * 3.2
    cell.disc(round(pmx), round(pmy), 1.5, IDX_GOLD)
    cell.put(round(pmx - 0.5), round(pmy - 0.5), IDX_HIGHLIGHT)


def draw_weapon_arm(cell: Cell, pose: dict, back: bool) -> None:
    shoulder, elbow, hand = pose["shoulder"], pose["elbow"], pose["hand"]
    cell.limb(shoulder, elbow, 3, IDX_CLOTH)
    cell.limb(elbow, hand, 3, IDX_METAL)
    mx, my = (elbow[0] + hand[0]) // 2, (elbow[1] + hand[1]) // 2
    cell.put(mx - 1, my - 1, IDX_HIGHLIGHT)
    cell.put(mx, my - 1, IDX_HIGHLIGHT)
    cell.put(mx + 1, my + 1, IDX_METAL_DARK)
    if back:
        # near-shoulder guard seen from behind
        sx, sy = shoulder
        cell.disc(sx, sy, 2.6, IDX_METAL)
        cell.disc(sx + 1, sy + 1, 1.5, IDX_METAL_DARK)
        cell.put(sx - 1, sy - 1, IDX_HIGHLIGHT)
        cell.put(sx, sy - 2, IDX_GOLD)


def draw_hand(cell: Cell, hand) -> None:
    hx, hy = hand
    cell.rect(hx - 1, hy - 1, hx + 1, hy + 1, IDX_SKIN)
    cell.put(hx - 1, hy + 1, IDX_SKIN_SHADOW)
    cell.put(hx + 1, hy + 1, IDX_SKIN_SHADOW)
    cell.put(hx, hy - 1, IDX_HIGHLIGHT)


def main_death(cell: Cell, back: bool) -> None:
    # arm resting on the flagstones
    cell.limb((31, 38), (29, 40), 3, IDX_CLOTH)
    cell.limb((29, 40), (27, 40), 3, IDX_METAL)
    if back:
        cell.disc(31, 37, 2.6, IDX_METAL)
        cell.disc(32, 38, 1.5, IDX_METAL_DARK)
        cell.put(30, 36, IDX_HIGHLIGHT)
        cell.put(31, 35, IDX_GOLD)
    # sword lying flat, tip pointing right
    cell.rect(34, 39, 45, 39, IDX_HIGHLIGHT)
    cell.rect(34, 40, 46, 40, IDX_METAL)
    cell.rect(34, 41, 43, 41, IDX_METAL_DARK)
    cell.put(45, 41, IDX_METAL)
    # guard
    cell.rect(32, 37, 33, 43, IDX_GOLD)
    cell.put(32, 37, IDX_HIGHLIGHT)
    cell.put(33, 43, IDX_GOLD)
    # grip + pommel
    cell.rect(27, 39, 31, 41, IDX_LEATHER)
    cell.disc(25, 40, 1.6, IDX_GOLD)
    cell.put(25, 39, IDX_HIGHLIGHT)
    # hand resting on the grip
    cell.rect(27, 39, 29, 41, IDX_SKIN)
    cell.put(27, 41, IDX_SKIN_SHADOW)
    cell.put(29, 41, IDX_SKIN_SHADOW)
    cell.put(28, 39, IDX_HIGHLIGHT)


def main_hand(cell: Cell, state: str, pose: dict, back: bool) -> None:
    if state == "death":
        main_death(cell, back)
        cell.outline()
        return
    mp = MAIN_POSES[state]
    draw_weapon_arm(cell, mp, back)
    draw_sword(cell, mp["hand"], mp["tip"])
    draw_hand(cell, mp["hand"])
    cell.outline()


# ---------------------------------------------------------------------------
# Hero atlas -- Off-Hand layer (row 3)
# ---------------------------------------------------------------------------

SHIELD_HALF = (5, 5, 5, 5, 5, 5, 5, 5, 5, 4, 4, 3, 2, 1, 0)


def draw_shield(cell: Cell, left: int, top: int, shear: float = 0.0, back: bool = False) -> None:
    cx0 = left + 5
    n = len(SHIELD_HALF)

    def cx_at(i: int) -> int:
        return cx0 + int(round(shear * (i - 7) / 7.0))

    for i, half in enumerate(SHIELD_HALF):
        cx = cx_at(i)
        for dx in range(-half, half + 1):
            x = cx + dx
            edge = (abs(dx) == half) or i == 0 or i == n - 1
            inner = (abs(dx) == half - 1) or i == 1 or i == n - 2
            if edge:
                v = IDX_METAL
                if i == 0 and dx < 0:
                    v = IDX_HIGHLIGHT
                if dx > 0 or i == n - 1 or i == 1 and dx == half:
                    v = IDX_METAL_DARK
                if dx == -half and i not in (0, n - 1):
                    v = IDX_METAL
            elif inner:
                v = IDX_METAL_DARK
                if dx < 0 and i <= 2:
                    v = IDX_HIGHLIGHT
                elif dx < 0 and i <= 6:
                    v = IDX_METAL
                elif i >= n - 3:
                    v = IDX_METAL_DARK
            else:
                if back:
                    v = IDX_LEATHER if (dx + 5) % 4 != 0 else IDX_CLOTH_2
                    if i % 6 == 0 and abs(dx) < half - 1 and (dx + i) % 3 == 0:
                        v = IDX_CLOTH_2
                else:
                    v = IDX_CLOTH_2
                    if dx == -2 and 2 <= i <= 9:
                        v = IDX_CLOTH
                    if dx == 2 and 3 <= i <= 5:
                        v = IDX_CLOTH
                    if dx == 1 and 10 <= i <= 11:
                        v = IDX_CLOTH
            cell.put(x, top + i, v)
    cx = cx_at(0)
    if not back:
        # gold boss diamond
        for (dx, i, col) in ((-1, 5, IDX_GOLD), (0, 5, IDX_GOLD), (1, 5, IDX_GOLD), (0, 4, IDX_GOLD),
                             (-1, 6, IDX_GOLD), (0, 6, IDX_GOLD), (1, 6, IDX_GOLD), (0, 7, IDX_GOLD)):
            cell.put(cx_at(i) + dx, top + i, col)
        cell.put(cx_at(5) - 1, top + 5, IDX_HIGHLIGHT)
        # accent chevron pointing down
        for (dx, i) in ((-2, 8), (2, 8), (-1, 9), (1, 9), (0, 10)):
            cell.put(cx_at(i) + dx, top + i, IDX_ACCENT)
        # gold studs
        for (dx, i) in ((-3, 2), (3, 2), (-3, 10), (3, 10)):
            cell.put(cx_at(i) + dx, top + i, IDX_GOLD)
    else:
        # leather arm straps + buckles
        for i in (4, 5, 9, 10):
            cxi = cx_at(i)
            half = min(3, SHIELD_HALF[i] - 2)
            for dx in range(-half, half + 1):
                col = IDX_CLOTH_2 if i in (4, 9) else IDX_CLOTH
                cell.put(cxi + dx, top + i, col)
        for i in (5, 10):
            cxi = cx_at(i)
            cell.put(cxi, top + i, IDX_GOLD)
            cell.put(cxi - 1, top + i, IDX_HIGHLIGHT)
        # nails
        for (dx, i) in ((-2, 2), (2, 12)):
            cell.put(cx_at(i) + dx, top + i, IDX_GOLD)


def draw_shield_fallen(cell: Cell, cx: int = 10, top: int = 38, back: bool = False) -> None:
    rows = (3, 5, 6, 6, 6, 5, 3, 1)
    n = len(rows)
    for i, half in enumerate(rows):
        for dx in range(-half, half + 1):
            edge = abs(dx) == half or i == 0 or i == n - 1
            inner = abs(dx) == half - 1 or i == 1 or i == n - 2
            if edge:
                v = IDX_METAL if dx <= 0 else IDX_METAL_DARK
                if i == 0 and dx < 0:
                    v = IDX_HIGHLIGHT
            elif inner:
                v = IDX_METAL_DARK if dx > 0 else IDX_METAL
            else:
                if back:
                    v = IDX_LEATHER if (dx + 6) % 4 != 0 else IDX_CLOTH_2
                else:
                    v = IDX_CLOTH_2
                    if dx == -2 and 2 <= i <= 4:
                        v = IDX_CLOTH
            cell.put(cx + dx, top + i, v)
    if back:
        # leather arm strap across the wooden back
        for dx in range(-4, 5):
            cell.put(cx + dx, top + 3, IDX_CLOTH)
            if dx in (-3, 0, 3):
                cell.put(cx + dx, top + 3, IDX_GOLD)
    else:
        # boss + chevron
        cell.rect(cx - 1, top + 3, cx + 1, top + 4, IDX_GOLD)
        cell.put(cx - 1, top + 3, IDX_HIGHLIGHT)
        cell.put(cx - 3, top + 2, IDX_ACCENT)
        cell.put(cx + 3, top + 2, IDX_ACCENT)
        cell.put(cx, top + 5, IDX_ACCENT)


def offhand_death(cell: Cell, back: bool) -> None:
    if back:
        # arm flung left; the shield landed on its face showing its wooden back
        cell.limb((15, 38), (12, 40), 3, IDX_CLOTH)
        cell.limb((12, 40), (9, 41), 3, IDX_METAL_DARK)
        draw_shield_fallen(cell, cx=10, top=38, back=True)
    else:
        cell.limb((15, 39), (12, 41), 3, IDX_CLOTH)
        cell.limb((12, 41), (9, 42), 3, IDX_METAL_DARK)
        draw_shield_fallen(cell, cx=9, top=38)


def off_hand(cell: Cell, state: str, pose: dict, back: bool) -> None:
    if state == "death":
        offhand_death(cell, back)
        cell.outline()
        return
    op = OFFHAND_POSES[state]
    dx, dy = pose["dx"], pose["dy"]
    shoulder = (op["shoulder"][0] + dx, op["shoulder"][1] + dy)
    elbow, hand = op["elbow"], op["hand"]
    cell.limb(shoulder, elbow, 3, IDX_CLOTH)
    cell.limb(elbow, hand, 3, IDX_METAL_DARK)
    ex, ey = (elbow[0] + hand[0]) // 2, (elbow[1] + hand[1]) // 2
    cell.put(ex - 1, ey - 1, IDX_METAL)
    cell.put(ex, ey - 1, IDX_HIGHLIGHT)
    left, top = op["shield"]
    draw_shield(cell, left, top, op["shear"], back=back)
    cell.outline()


# ---------------------------------------------------------------------------
# Hero atlas -- Aura layer (row 4)
# ---------------------------------------------------------------------------

def arc(cell: Cell, cx: float, cy: float, r: float, deg0: float, deg1: float, color: int,
        dash: tuple[int, int] | None = None, phase: int = 0, sy: float = 1.0) -> None:
    steps = int(abs(deg1 - deg0)) + 1
    prev = None
    for k in range(steps):
        if dash and ((k + phase) % (dash[0] + dash[1])) >= dash[0]:
            prev = None
            continue
        a = math.radians(deg0 + (deg1 - deg0) * k / max(1, steps - 1))
        x = int(round(cx + math.cos(a) * r))
        y = int(round(cy + math.sin(a) * r * sy))
        if (x, y) != prev:
            cell.put(x, y, color)
        prev = (x, y)


def ground_ring(cell: Cell, sparse: bool = False, phase: int = 0) -> None:
    segs = [(4, 54, IDX_ACCENT), (62, 118, IDX_AURA), (126, 178, IDX_ACCENT),
            (186, 238, IDX_AURA), (246, 298, IDX_ACCENT), (306, 354, IDX_AURA)]
    for i, (a0, a1, col) in enumerate(segs):
        if sparse and i % 2 == 1:
            continue
        arc(cell, 23, 43, 16.2, a0, a1, col, dash=(5, 3) if sparse else (8, 1),
            phase=phase + i * 3, sy=0.21)
    for deg in (18, 72, 128, 198, 262, 318):
        if sparse and deg in (72, 198):
            continue
        a = math.radians(deg)
        x = int(round(23 + math.cos(a) * 16.8))
        y = max(40, min(46, int(round(43 + math.sin(a) * 16.8 * 0.21))))
        cell.put(x, y, IDX_HIGHLIGHT)


def mote(cell: Cell, x: int, y: int, size: int = 1, core: int = IDX_HIGHLIGHT,
         arm: int = IDX_ACCENT, tip: int = IDX_AURA) -> None:
    cell.put(x, y, core)
    cell.put(x - 1, y, arm)
    cell.put(x + 1, y, arm)
    cell.put(x, y - 1, arm)
    cell.put(x, y + 1, arm)
    if size >= 2:
        cell.put(x - 2, y, tip)
        cell.put(x + 2, y, tip)
        cell.put(x, y - 2, tip)
        cell.put(x, y + 2, tip)


def rune_plus(cell: Cell, x: int, y: int) -> None:
    cell.put(x, y, IDX_HIGHLIGHT)
    for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        cell.put(x + ox, y + oy, IDX_ACCENT)
    for ox, oy in ((2, 0), (-2, 0), (0, 2), (0, -2)):
        cell.put(x + ox, y + oy, IDX_AURA)


def aura(cell: Cell, state: str, back: bool) -> None:
    ph = 1 if back else 0
    if state == "idle":
        ground_ring(cell, phase=ph)
        motes = [(8, 10), (42, 24), (5, 31), (39, 37)] if not back else [(10, 13), (43, 26), (4, 29), (36, 38)]
        for i, (x, y) in enumerate(motes):
            mote(cell, x, y, size=2 if i % 2 == 0 else 1)
        dots = [(5, 18), (45, 9), (2, 23), (33, 2)] if not back else [(4, 17), (44, 7), (2, 26), (12, 45)]
        for (x, y) in dots:
            cell.put(x, y, IDX_AURA)
    elif state == "walk":
        ground_ring(cell, phase=ph)
        if not back:
            lines = [(13, (2, 5), IDX_ACCENT), (14, (8, 10), IDX_ACCENT),
                     (21, (0, 3), IDX_AURA), (22, (6, 9), IDX_AURA),
                     (29, (1, 5), IDX_ACCENT), (30, (8, 10), IDX_ACCENT),
                     (37, (1, 4), IDX_HIGHLIGHT), (38, (7, 8), IDX_HIGHLIGHT),
                     (8, (5, 7), IDX_AURA)]
        else:
            lines = [(15, (3, 6), IDX_ACCENT), (16, (9, 10), IDX_ACCENT),
                     (23, (1, 4), IDX_AURA), (24, (7, 9), IDX_AURA),
                     (31, (2, 6), IDX_ACCENT), (32, (9, 10), IDX_ACCENT),
                     (39, (1, 4), IDX_HIGHLIGHT), (40, (7, 8), IDX_HIGHLIGHT),
                     (10, (6, 8), IDX_AURA)]
        for y, (x0, x1), col in lines:
            for x in range(x0, x1 + 1):
                cell.put(x, y, col)
        cell.put(11 + ph, 45, IDX_AURA)
        cell.put(12 + ph, 45, IDX_ACCENT)
        cell.put(13 + ph, 45, IDX_AURA)
        mote(cell, 4 + ph, 43, 1)
    elif state == "attack":
        ground_ring(cell, phase=ph)
        if not back:
            rays = [((42, 15), (45, 11), IDX_HIGHLIGHT), ((43, 18), (47, 16), IDX_ACCENT),
                    ((45, 27), (47, 30), IDX_ACCENT), ((41, 28), (43, 32), IDX_HIGHLIGHT),
                    ((40, 13), (42, 10), IDX_AURA), ((38, 31), (39, 34), IDX_AURA)]
            wind = [(24, (2, 5), IDX_ACCENT), (30, (3, 6), IDX_AURA), (18, (4, 6), IDX_HIGHLIGHT)]
        else:
            rays = [((43, 14), (46, 11), IDX_ACCENT), ((44, 19), (47, 18), IDX_HIGHLIGHT),
                    ((44, 26), (47, 27), IDX_HIGHLIGHT), ((42, 29), (44, 33), IDX_ACCENT),
                    ((41, 11), (43, 8), IDX_AURA), ((39, 32), (40, 35), IDX_ACCENT)]
            wind = [(25, (2, 4), IDX_AURA), (31, (3, 6), IDX_ACCENT), (19, (1, 3), IDX_HIGHLIGHT)]
        for (x0, y0), (x1, y1), col in rays:
            cell.line(x0, y0, x1, y1, col, 1)
        for y, (x0, x1), col in wind:
            for x in range(x0, x1 + 1):
                cell.put(x, y, col)
        cell.put(44, 23 + ph, IDX_HIGHLIGHT)
        cell.put(44, 26, IDX_HIGHLIGHT)
        mote(cell, 45, 13 + ph, 1, IDX_HIGHLIGHT, IDX_AURA, IDX_ACCENT)
    elif state == "block":
        ground_ring(cell, phase=ph)
        if not back:
            arc(cell, 18, 24, 14.0, 150, 304, IDX_ACCENT, dash=(7, 3), phase=0)
            arc(cell, 18, 24, 15.6, 170, 286, IDX_AURA, dash=(2, 4), phase=1)
            arc(cell, 18, 24, 11.5, 190, 292, IDX_AURA, dash=(3, 4), phase=0)
            runes = [(5, 9), (36, 5)]
            sparks = [(11, 4, IDX_AURA), (31, 9, IDX_HIGHLIGHT), (3, 19, IDX_HIGHLIGHT)]
        else:
            arc(cell, 18, 24, 14.0, 150, 304, IDX_ACCENT, dash=(7, 3), phase=3)
            arc(cell, 18, 24, 15.6, 172, 284, IDX_AURA, dash=(2, 4), phase=2)
            arc(cell, 18, 24, 11.5, 192, 290, IDX_HIGHLIGHT, dash=(2, 5), phase=1)
            runes = [(6, 11), (37, 6)]
            sparks = [(12, 5, IDX_HIGHLIGHT), (32, 11, IDX_AURA), (3, 21, IDX_ACCENT)]
        for (x, y) in runes:
            rune_plus(cell, x, y)
        for (x, y, col) in sparks:
            cell.put(x, y, col)
    elif state == "hit":
        ground_ring(cell, sparse=True, phase=ph)
        cx, cy = (38, 14) if not back else (39, 16)
        import_rays = [(-150, 3, 7, IDX_HIGHLIGHT), (-110, 3, 6, IDX_ACCENT), (-70, 3, 7, IDX_HIGHLIGHT),
                       (-30, 3, 6, IDX_ACCENT), (10, 3, 6, IDX_HIGHLIGHT), (50, 3, 6, IDX_ACCENT),
                       (90, 3, 5, IDX_AURA), (130, 3, 6, IDX_ACCENT), (170, 3, 5, IDX_AURA)]
        for deg, r0, r1, col in import_rays:
            a = math.radians(deg + (8 if back else 0))
            x0, y0 = cx + math.cos(a) * r0, cy + math.sin(a) * r0
            x1, y1 = cx + math.cos(a) * r1, cy + math.sin(a) * r1
            cell.line(x0, y0, x1, y1, col, 1)
        mote(cell, cx, cy, 2 if not back else 1)
        for (x, y) in ((cx - 6, cy - 6), (cx + 5, cy + 6), (cx - 7, cy + 4)):
            cell.put(x, y, IDX_AURA if not back else IDX_ACCENT)
    elif state == "death":
        ground_ring(cell, sparse=True, phase=ph + 2)
        # rising soul wisp curling up from the chest
        pts = []
        for k in range(0, 46):
            t = k / 45.0
            x = 27.0 + (2.0 if back else 0.0) + math.sin(t * 2.4 * math.pi + (0.9 if back else 0.0)) * (3.4 - 2.0 * t) + t * 2.0
            y = 37.0 - t * 26.0
            pts.append((int(round(x)), int(round(y)), t))
        seen = set()
        for x, y, t in pts:
            col = IDX_ACCENT if t < 0.35 else (IDX_AURA if t < 0.75 else IDX_HIGHLIGHT)
            if (x, y) not in seen:
                cell.put(x, y, col)
                if t < 0.58 and ((x + 1, y) not in seen):
                    cell.put(x + 1, y, IDX_AURA if t >= 0.2 else IDX_ACCENT)
                seen.add((x, y))
        last = pts[-1]
        mote(cell, last[0], last[1], 2)
        ground_motes = [(8, 35), (41, 34), (15, 31)] if not back else [(9, 34), (42, 36), (16, 31)]
        for i, (x, y) in enumerate(ground_motes):
            cell.put(x, y, IDX_AURA if i % 2 else IDX_ACCENT)
            if i == 0:
                cell.put(x + 1, y, IDX_HIGHLIGHT)
    elif state == "weapon_swing":
        ground_ring(cell, phase=ph)
        if not back:
            cx, cy = 24, 24
            arc(cell, cx, cy, 21.5, -78, -30, IDX_ACCENT, dash=(4, 2), phase=0)
            arc(cell, cx, cy, 19.2, -66, -22, IDX_HIGHLIGHT, dash=(3, 2), phase=1)
            arc(cell, cx, cy, 17.0, -54, -28, IDX_AURA, dash=(2, 2), phase=0)
            winds = [(8, 21, 4, 26, IDX_AURA), (9, 27, 5, 31, IDX_ACCENT), (11, 33, 8, 36, IDX_AURA),
                     (34, 33, 36, 37, IDX_ACCENT)]
        else:
            cx, cy = 24, 24
            arc(cell, cx, cy, 21.5, -76, -32, IDX_ACCENT, dash=(4, 2), phase=2)
            arc(cell, cx, cy, 19.2, -68, -24, IDX_HIGHLIGHT, dash=(3, 2), phase=2)
            arc(cell, cx, cy, 17.0, -56, -30, IDX_AURA, dash=(2, 2), phase=1)
            winds = [(8, 23, 4, 28, IDX_ACCENT), (8, 30, 5, 34, IDX_AURA), (12, 36, 9, 39, IDX_HIGHLIGHT),
                     (36, 33, 39, 37, IDX_AURA)]
        for x0, y0, x1, y1, col in winds:
            cell.line(x0, y0, x1, y1, col, 1)
        cell.put(36, 13 + ph, IDX_HIGHLIGHT)
        cell.put(36, 12 + ph, IDX_AURA)
        mote(cell, 41, 34, 1, IDX_HIGHLIGHT, IDX_AURA, IDX_ACCENT)


# ---------------------------------------------------------------------------
# Hero atlas assembly
# ---------------------------------------------------------------------------

def build_hero_cells() -> list[list[list[Cell]]]:
    """Return cells[layer_row][column] of 48x48 Cells."""
    cells = [[None] * HERO_COLS for _ in range(HERO_ROWS)]
    for v_idx, (view, pose_table) in enumerate((("front", FRONT_POSE), ("back", BACK_POSE))):
        for s_idx, state in enumerate(STATES):
            col = v_idx * len(STATES) + s_idx
            pose = pose_table[state]
            c_body, c_head, c_main, c_off, c_aura = (Cell() for _ in range(5))
            if view == "front":
                body_front(c_body, state, pose)
                head_front(c_head, state, pose)
            else:
                body_back(c_body, state, pose)
                head_back(c_head, state, pose)
            main_hand(c_main, state, pose, back=(view == "back"))
            off_hand(c_off, state, pose, back=(view == "back"))
            aura(c_aura, state, back=(view == "back"))
            for row, cell in enumerate((c_body, c_head, c_main, c_off, c_aura)):
                cells[row][col] = cell
    return cells


def hero_atlas_rows(cells) -> list[bytes]:
    out = []
    for y in range(HERO_H):
        row = bytearray()
        for col in range(HERO_COLS):
            cell = cells[y // HERO_CELL][col]
            prow = cell.px[y % HERO_CELL]
            for x in range(HERO_CELL):
                v = prow[x]
                if v < 0 or v == 0:
                    row.extend((0, 0, 0, 0))
                else:
                    b = MASK_BYTES[v]
                    row.extend((b, b, b, 255))
        out.append(bytes(row))
    return out


# ---------------------------------------------------------------------------
# Palette LUT strip sheet
# ---------------------------------------------------------------------------

def palette_luts_rows() -> list[bytes]:
    rows = []
    for entry in PALETTES:
        row = bytearray()
        for texel in palette_rgba(entry):
            row.extend(texel)
        rows.append(bytes(row))
    return rows


# ---------------------------------------------------------------------------
# Terrain tiles (256x32 strip, 8 tileable 32x32 tiles)
# ---------------------------------------------------------------------------

BAYER4 = (
    (0, 8, 2, 10),
    (12, 4, 14, 6),
    (3, 11, 1, 9),
    (15, 7, 13, 5),
)


def hx(hex_list: list[str]) -> list[tuple[int, int, int, int]]:
    return [rgba(h) for h in hex_list]


def ihash(x: int, y: int, seed: int = 0) -> int:
    """Deterministic integer hash (no reliance on Python's salted hash())."""
    n = (x * 0x1F123BB5 + y * 0x5F356495 + seed * 0x9E3779B1) & 0xFFFFFFFF
    n ^= n >> 15
    n = (n * 0x2C1B3C6D) & 0xFFFFFFFF
    n ^= n >> 12
    n = (n * 0x297A2D39) & 0xFFFFFFFF
    n ^= n >> 15
    return n & 0xFFFFFFFF


def h01(x: int, y: int, seed: int = 0) -> float:
    return ihash(x, y, seed) / 4294967296.0


def bayer(x: int, y: int) -> float:
    return (BAYER4[y & 3][x & 3] + 0.5) / 16.0


def vnoise(x: int, y: int, period: int, seed: int) -> float:
    """Smooth value noise on a 32px torus; `period` lattice cells per 32px."""
    cell = TILE / float(period)
    fx = (x % TILE) / cell
    fy = (y % TILE) / cell
    x0 = int(math.floor(fx)) % period
    y0 = int(math.floor(fy)) % period
    x1 = (x0 + 1) % period
    y1 = (y0 + 1) % period
    tx = fx - math.floor(fx)
    ty = fy - math.floor(fy)
    tx = tx * tx * (3.0 - 2.0 * tx)
    ty = ty * ty * (3.0 - 2.0 * ty)
    a = h01(x0, y0, seed)
    b = h01(x1, y0, seed)
    c = h01(x0, y1, seed)
    d = h01(x1, y1, seed)
    return (a + (b - a) * tx) * (1.0 - ty) + (c + (d - c) * tx) * ty


def grad_dither(colors, t: float, x: int, y: int):
    """Map a 0..1 field onto a dark->light colour ramp with 4x4 Bayer dithering."""
    n = len(colors)
    v = max(0.0, min(1.0, t)) * (n - 1)
    lo = int(math.floor(v))
    if lo >= n - 1:
        return colors[-1]
    return colors[lo + 1] if (v - lo) > bayer(x, y) else colors[lo]


def make_dirt_tile():
    pal = hx(["#35221a", "#47301f", "#5c3f27", "#725135", "#886444", "#9f7a57"])
    pix = [[None] * TILE for _ in range(TILE)]
    for y in range(TILE):
        for x in range(TILE):
            v = 0.48 * vnoise(x, y, 8, 1101) + 0.32 * vnoise(x, y, 16, 1102) + 0.20 * vnoise(x, y, 4, 1103)
            pix[y][x] = grad_dither(pal, (v - 0.24) / 0.52, x, y)
    # packed pebbles (wrapped so the tile stays seamless)
    for k in range(9):
        cx = int(h01(k, 11, 1110) * TILE)
        cy = int(h01(k, 12, 1110) * TILE)
        rw = 1 + (1 if h01(k, 13, 1110) > 0.55 else 0)
        rh = 1
        for dy in range(-rh - 1, rh + 2):
            for dx in range(-rw - 1, rw + 2):
                if (dx / (rw + 0.6)) ** 2 + (dy / (rh + 0.6)) ** 2 <= 1.0:
                    if dy == rh + 1:
                        col = pal[0]
                    elif dy == -rh and dx <= 0:
                        col = pal[5]
                    elif dy <= 0 and dx <= 0:
                        col = pal[4]
                    elif dy <= 0:
                        col = pal[3]
                    else:
                        col = pal[2]
                    pix[(cy + dy) % TILE][(cx + dx) % TILE] = col
    # dry hairline cracks
    for (x0, y0, x1, y1) in ((4, 6, 9, 9), (20, 24, 25, 27), (27, 5, 29, 10), (12, 26, 15, 30), (22, 8, 25, 11)):
        for i, (x, y) in enumerate(bresenham(x0, y0, x1, y1)):
            if i % 3 != 2:
                pix[y % TILE][x % TILE] = pal[0]
    return pix


def make_moss_tile():
    pal = hx(["#102418", "#173624", "#214c2f", "#2f6639", "#438246", "#62a056", "#8fc074"])
    pix = [[None] * TILE for _ in range(TILE)]
    for y in range(TILE):
        for x in range(TILE):
            v = 0.44 * vnoise(x, y, 8, 1201) + 0.34 * vnoise(x, y, 16, 1202) + 0.22 * vnoise(x, y, 4, 1203)
            pix[y][x] = grad_dither(pal, (v - 0.22) / 0.56, x, y)
    # clover tufts
    for k in range(16):
        cx = int(h01(k, 21, 1210) * TILE)
        cy = int(h01(k, 22, 1210) * TILE)
        pix[cy][cx] = pal[6]
        pix[(cy + 1) % TILE][(cx - 1) % TILE] = pal[5]
        pix[(cy + 1) % TILE][(cx + 1) % TILE] = pal[5]
        if k % 3 == 0:
            pix[(cy - 1) % TILE][cx] = pal[6]
            pix[cy][(cx + 2) % TILE] = pal[4]
        if k % 4 == 0:
            pix[(cy + 2) % TILE][(cx - 2) % TILE] = pal[2]
    # pale spores / tiny blossoms
    spore = rgba("#d9f7b0")
    for k in range(5):
        cx = int(h01(k, 31, 1220) * TILE)
        cy = int(h01(k, 32, 1220) * TILE)
        pix[cy][cx] = spore
        pix[cy][(cx + 1) % TILE] = pal[5]
        pix[(cy + 1) % TILE][cx] = pal[4]
    # shaded crevices
    for (x0, y0, x1, y1) in ((5, 24, 10, 28), (24, 5, 28, 9), (17, 17, 21, 20), (2, 12, 5, 15)):
        for i, (x, y) in enumerate(bresenham(x0, y0, x1, y1)):
            if i % 2 == 0:
                pix[y % TILE][x % TILE] = pal[0]
    return pix


def make_stone_tile():
    pal = hx(["#262b34", "#363d48", "#4a525f", "#5f6876", "#747e8c", "#8c96a4", "#aab4c1"])
    ramp = pal[1:]
    pix = [[None] * TILE for _ in range(TILE)]
    for y in range(TILE):
        row = y // 8
        ly = y % 8
        off = 8 if row % 2 else 0
        for x in range(TILE):
            bx = (x + off) % TILE
            col_i = bx // 16
            lx = bx % 16
            if ly == 7 or lx == 15:
                pix[y][x] = pal[0]
                continue
            tone = (h01(col_i, row, 1301) - 0.5) * 0.30
            n = 0.62 * vnoise(x, y, 8, 1302 + row * 7 + col_i * 3) + 0.38 * vnoise(x, y, 16, 1303)
            v = 0.46 + tone + (n - 0.5) * 0.70
            if ly == 0:
                v += 0.22
            if lx == 0:
                v += 0.10
            if ly == 6 or lx == 14:
                v -= 0.24
            pix[y][x] = grad_dither(ramp, v, x, y)
    # hairline fractures + chipped edges
    for (x0, y0, x1, y1) in ((3, 4, 7, 6), (20, 12, 24, 11), (11, 20, 13, 24), (26, 27, 29, 29)):
        for i, (x, y) in enumerate(bresenham(x0, y0, x1, y1)):
            if i % 2 == 0:
                pix[y % TILE][x % TILE] = pal[0]
            elif i % 3 == 0:
                pix[y % TILE][x % TILE] = pal[6]
    for k in range(7):
        cx = 2 + int(h01(k, 41, 1310) * 27)
        cy = 2 + int(h01(k, 42, 1310) * 27)
        pix[cy][cx] = pal[0]
        pix[(cy - 1) % TILE][cx] = pal[6]
    return pix


def make_dark_stone_tile():
    pal = hx(["#05070b", "#0a0e15", "#0f1621", "#141d2a", "#1a2635", "#213143", "#2a3c52", "#3a4f68"])
    ramp = pal[2:]
    pix = [[None] * TILE for _ in range(TILE)]
    for y in range(TILE):
        row = y // 16
        ly = y % 16
        off = 8 if row else 0
        for x in range(TILE):
            bx = (x + off) % TILE
            col_i = bx // 16
            lx = bx % 16
            if lx == 0 or ly == 0:
                pix[y][x] = pal[0]
                continue
            tone = (h01(col_i, row, 1401) - 0.5) * 0.22
            n = 0.60 * vnoise(x, y, 8, 1402) + 0.40 * vnoise(x, y, 16, 1403)
            v = 0.44 + tone + (n - 0.5) * 0.62
            if lx == 1 or ly == 1:
                v += 0.24
            if lx == 15 or ly == 15:
                v -= 0.20
            if lx == 2 and ly <= 3:
                v += 0.10
            pix[y][x] = grad_dither(ramp, v, x, y)
    # engraved bevel frame on the upper-left slab
    for i in range(5, 12):
        for (x, y) in ((5, i), (11, i), (i, 5), (i, 11)):
            if pix[y][x] not in (pal[0],):
                pix[y][x] = pal[5] if (x + y) % 2 == 0 else pal[3]
    # obsidian chips on slab edges
    for (x, y) in ((2, 13), (14, 2), (18, 14), (30, 18), (9, 30)):
        pix[y][x] = pal[0]
        pix[(y - 1) % TILE][x] = pal[6]
    # glowing rune veins (cyan + violet) with dark-tinted halos
    cyan_halo, cyan, cyan_hi = rgba("#173a4d"), rgba("#38bdf8"), rgba("#bae6fd")
    viol_halo, viol, viol_hi = rgba("#2c2452"), rgba("#a78bfa"), rgba("#ddd6fe")
    veins = [
        ([(3, 4), (5, 6), (6, 9), (9, 12), (12, 13), (14, 15)], cyan, cyan_hi, cyan_halo),
        ([(6, 9), (9, 9), (10, 11)], cyan, cyan_hi, cyan_halo),
        ([(20, 20), (23, 22), (25, 25), (28, 26), (30, 29)], viol, viol_hi, viol_halo),
        ([(25, 25), (24, 28), (26, 30)], viol, viol_hi, viol_halo),
        ([(19, 4), (21, 7), (25, 8), (26, 11)], cyan, cyan_hi, cyan_halo),
    ]
    for pts, main, hi, halo in veins:
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            for (x, y) in bresenham(x0, y0, x1, y1):
                for ox, oy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1)):
                    nx, ny = x + ox, y + oy
                    if 0 <= nx < TILE and 0 <= ny < TILE and pix[ny][nx] in pal[0:2] + [pal[2], pal[3]]:
                        pix[ny][nx] = halo
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            for i, (x, y) in enumerate(bresenham(x0, y0, x1, y1)):
                if 0 <= x < TILE and 0 <= y < TILE:
                    pix[y][x] = hi if i == 0 else main
    # tiny carved rune diamond on the lower-left slab
    for (x, y, col) in ((6, 24, pal[6]), (7, 23, pal[5]), (8, 24, pal[5]), (7, 25, pal[5]), (7, 24, cyan)):
        pix[y][x] = col
    return pix


def make_wood_tile():
    pal = hx(["#2a190c", "#3b2412", "#4f3118", "#64401f", "#7a5127", "#916330", "#ad7c45", "#cfa062"])
    pix = [[None] * TILE for _ in range(TILE)]
    joints = (6, 22, 13, 28)
    for y in range(TILE):
        plank = y // 8
        ly = y % 8
        jx = joints[plank]
        for x in range(TILE):
            # long horizontal grain streaks, broken every few pixels and
            # resolved into soft bands by the 4x4 Bayer dither
            n_long = vnoise(x, 5 + plank * 6, 4, 1501 + plank)
            n_mid = vnoise(x, ly * 3 + plank * 9, 8, 1520 + plank)
            band = math.sin(math.tau * (ly * 0.5 + 0.5) + plank * 1.1)
            v = 0.50 + 0.26 * band + 0.34 * (n_mid - 0.5) + 0.10 * (n_long - 0.5)
            if ly == 0:
                v += 0.24
            if ly == 1:
                v += 0.06
            if ly == 6:
                v -= 0.12
            if ly == 7 or x == jx:
                pix[y][x] = pal[0]
                continue
            if x == (jx + 1) % TILE:
                v += 0.16
            pix[y][x] = grad_dither(pal[1:], v, x, y)
    # iron nails near the plank ends
    for plank, jx in enumerate(joints):
        for dx in (-3, 3):
            nx = (jx + dx) % TILE
            for (ox, oy, col) in ((0, 0, pal[7]), (1, 0, pal[6]), (0, 1, pal[5]), (1, 1, pal[1])):
                pix[(plank * 8 + 2 + oy) % TILE][(nx + ox) % TILE] = col
    # knot in the third plank
    for dy in range(-2, 3):
        for dx in range(-3, 4):
            r = math.sqrt((dx / 2.7) ** 2 + (dy / 1.6) ** 2)
            if r <= 1.0:
                col = pal[1] if r > 0.72 else pal[0]
                if r <= 0.34:
                    col = pal[2]
                if dy == -2 and r <= 0.8:
                    col = pal[4]
                pix[(20 + dy) % TILE][(20 + dx) % TILE] = col
    return pix


def make_water_tile():
    pal = hx(["#0a2547", "#0f3766", "#15518c", "#1e6fb5", "#3690d4", "#6fc0ee", "#b5e6fb", "#e8f8ff"])
    ramp = pal[:6]
    pix = [[None] * TILE for _ in range(TILE)]
    for y in range(TILE):
        for x in range(TILE):
            n1 = vnoise(x, y, 8, 1601)
            n2 = vnoise(x, y, 16, 1602)
            wave = 0.5 + 0.5 * math.sin(
                math.tau * (2 * y + 5.5 * n1 + 0.8 * math.sin(math.tau * x / 16.0)) / 32.0)
            v = 0.34 * n1 + 0.42 * wave + 0.24 * n2
            col = grad_dither(ramp, (v - 0.26) / 0.46, x, y)
            if wave > 0.80 and n2 > 0.34:
                ridge = (wave - 0.80) / 0.20
                if ridge > 0.66:
                    col = pal[7] if (x + y) % 2 == 0 else pal[6]
                elif ridge > 0.30:
                    col = pal[6] if (x * 3 + y) % 5 != 0 else pal[5]
                elif (x + y) % 2 == 0:
                    col = pal[5]
            pix[y][x] = col
    # glints riding the crests
    for (x, y) in ((7, 5), (23, 13), (14, 21), (3, 28), (28, 29)):
        pix[y][x] = pal[7]
        pix[(y - 1) % TILE][x] = pal[6]
        pix[y][(x + 1) % TILE] = pal[5]
    return pix


def make_magma_tile():
    crust = hx(["#100605", "#1a0907", "#260c08", "#34110b", "#45160d", "#5a1d0f"])
    hot = hx(["#7c2d12", "#b91c1c", "#ea580c", "#f97316", "#fbbf24", "#fde047", "#fef9c3"])
    pts = []
    for j in range(3):
        for i in range(3):
            px_ = (i + 0.5) * TILE / 3.0 + (h01(i, j, 1701) - 0.5) * 6.5
            py_ = (j + 0.5) * TILE / 3.0 + (h01(i, j, 1702) - 0.5) * 6.5
            pts.append((px_ % TILE, py_ % TILE))
    pix = [[None] * TILE for _ in range(TILE)]
    for y in range(TILE):
        for x in range(TILE):
            d1 = d2 = 1e9
            for (fx, fy) in pts:
                dx = abs(x - fx)
                dx = min(dx, TILE - dx)
                dy = abs(y - fy)
                dy = min(dy, TILE - dy)
                d = math.hypot(dx, dy)
                if d < d1:
                    d2, d1 = d1, d
                elif d < d2:
                    d2 = d
            gap = d2 - d1
            heat = 0.58 + 0.70 * vnoise(x, y, 4, 1710)
            g = gap / heat
            if g < 0.34:
                col = hot[6]
            elif g < 0.66:
                col = hot[5]
            elif g < 1.00:
                col = hot[4]
            elif g < 1.36:
                col = hot[3]
            elif g < 1.74:
                col = hot[2]
            elif g < 2.14:
                col = hot[1]
            elif g < 2.60:
                col = hot[0]
            else:
                n = 0.6 * vnoise(x, y, 8, 1720) + 0.4 * vnoise(x, y, 16, 1721)
                col = grad_dither(crust, (n - 0.25) / 0.5, x, y)
            pix[y][x] = col
    return pix


def make_ice_tile():
    pal = hx(["#163a57", "#1f527a", "#2c739f", "#4a9ac4", "#7cc3e2", "#b3e2f4", "#e6f8fe", "#ffffff"])
    ramp = pal[:6]
    pix = [[None] * TILE for _ in range(TILE)]
    for y in range(TILE):
        for x in range(TILE):
            n1 = vnoise(x, y, 8, 1801)
            n2 = vnoise(x, y, 16, 1802)
            facet = 0.5 + 0.5 * math.sin(
                math.tau * ((x * 0.7 + y * 1.6) / 16.0) + 2.6 * n1)
            v = 0.40 * n1 + 0.28 * n2 + 0.42 * facet
            pix[y][x] = grad_dither(ramp, (v - 0.24) / 0.56, x, y)
    # fracture lines: dark shadow below, bright frost ridge, white core sparks
    cracks = [
        [(1, 9), (6, 7), (10, 10), (15, 6), (20, 8), (25, 4), (31, 7)],
        [(2, 22), (7, 19), (12, 23), (18, 21), (23, 25), (28, 22), (31, 25)],
        [(10, 10), (13, 15), (18, 21)],
        [(20, 8), (22, 13), (23, 25)],
        [(25, 4), (27, 8), (24, 12)],
    ]
    for pts in cracks:
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            seg = bresenham(x0, y0, x1, y1)
            for (x, y) in seg:
                if 0 <= x + 1 < TILE and 0 <= y + 1 < TILE:
                    pix[y + 1][x + 1] = pal[0]
            for i, (x, y) in enumerate(seg):
                if 0 <= x < TILE and 0 <= y < TILE:
                    pix[y][x] = pal[7] if i % 4 == 1 else pal[6]
    # faceted highlights (diamond glints)
    for (cx, cy, s) in ((8, 14, 2), (27, 17, 2), (16, 28, 1), (30, 2, 1), (3, 4, 1)):
        pix[cy][cx] = pal[7]
        for k in range(1, s + 1):
            arm = pal[6] if k == 1 else pal[5]
            for (ox, oy) in ((k, 0), (-k, 0), (0, k), (0, -k)):
                nx, ny = (cx + ox) % TILE, (cy + oy) % TILE
                if pix[ny][nx] not in (pal[7],):
                    pix[ny][nx] = arm
    return pix


TERRAIN_BUILDERS = (make_dirt_tile, make_moss_tile, make_stone_tile, make_dark_stone_tile,
                    make_wood_tile, make_water_tile, make_magma_tile, make_ice_tile)


def terrain_rows() -> list[bytes]:
    tiles = [builder() for builder in TERRAIN_BUILDERS]
    out = []
    for y in range(TERRAIN_H):
        row = bytearray()
        for t in tiles:
            for x in range(TILE):
                row.extend(t[y][x])
        out.append(bytes(row))
    return out


# ---------------------------------------------------------------------------
# UI icons (256x32 strip, 8 icons of 32x32)
# ---------------------------------------------------------------------------
# Each icon is authored as a 16x16 character map and enlarged 2x (nearest) to
# 32x32 so the pixels stay bold, crisp and readable at small UI sizes.

ICON_CHARS = {
    "K": "#0e1218",  # outline
    "W": "#ffffff",
    "H": "#fff3c4", "Y": "#fde047", "G": "#fbbf24", "O": "#b45309",  # gold ramp
    "M": "#fecdd3", "R": "#fb7185", "r": "#f43f5e", "b": "#9f1239",  # crimson ramp
    "C": "#bae6fd", "c": "#38bdf8", "u": "#0369a1",                  # cyan ramp
    "V": "#c4b5fd", "v": "#a78bfa", "p": "#6d28d9",                  # violet ramp
    "B": "#f8fafc", "n": "#cbd5e1", "N": "#64748b",                  # bone ramp
    "w": "#f1f5f9", "s": "#cbd5e1", "S": "#94a3b8", "d": "#64748b", "D": "#334155",  # steel ramp
}

ICONS = [
    ("star", [
        "................",
        ".......KK.......",
        "......KYYK......",
        "......KHGK......",
        ".....KHHGGK.....",
        ".KKKKKHHGGKKKKK.",
        "KYYYYHHYYGGGGGGK",
        ".KYYYHHYYGGGGGK.",
        "..KYYHHYYGGGGK..",
        "...KHHYYYGGGK...",
        "...KHYYYYGGGK...",
        "..KHHYYYYGGGGK..",
        "..KHHYG..KGGGK..",
        ".KYYGGK..KGGGK..",
        "..KGGK....KGGK..",
        "...KK......KK...",
    ]),
    ("anvil", [
        "................",
        "................",
        "..KKKKKKKKKKKK..",
        ".KwwwwwwwwwwwsK.",
        "KwwssssssssssssK",
        "KssssssssssssddK",
        ".KKKKKKKKKKKKKK.",
        "......KdsK......",
        "......KdsK......",
        ".....KddssK.....",
        "....KdddssdK....",
        "..KKdddddsddKK..",
        ".KddddddddddddK.",
        ".KssssssssssssK.",
        ".KKKKKKKKKKKKKK.",
        "................",
    ]),
    ("heart", [
        "................",
        "..KKKK...KKKK...",
        ".KRRRRK.KRRRRK..",
        "KWWWRRRKRRRRrbbK",
        "KWWRRRRRRRRRrbbK",
        "KRRRRRRRRRRRRrbK",
        "KRRRRRRRRRRRRrbK",
        "KRRRRRRRRRRRrbbK",
        ".KRRRRRRRRRRrbK.",
        "..KRRRRRRRRrbK..",
        "...KRRRRRRrbK...",
        "....KRRRRrbK....",
        ".....KRRrbK.....",
        "......KrbK......",
        ".......KK.......",
        "................",
    ]),
    ("gem", [
        "................",
        ".....KKKKKK.....",
        "...KKCCccccKK...",
        "..KCCWWccuuuuK..",
        ".KCWWWCccuuuuuK.",
        "KCCCCccccuuuuuuK",
        "KKKKKKKKKKKKKKKK",
        ".KCCCCCccuuuuuK.",
        "..KCCCCccuuuuK..",
        "...KCCCccuuuK...",
        "....KCCccuuK....",
        ".....KCcuuK.....",
        "......KcuK......",
        ".......KK.......",
        "................",
        "................",
    ]),
    ("stone", [
        "................",
        "................",
        "................",
        "....KKKKKKKK....",
        "..KKwwwwssssKK..",
        ".KwwwwwwssssddK.",
        ".KwwwwwsssssddK.",
        "KswwwssssssddddK",
        "KswsssssssdddddK",
        "KssssssddddddDDK",
        ".KsssddddddDDDK.",
        "..KdddddddDDDK..",
        "...KKddddDDKK...",
        ".....KKKKKK.....",
        "................",
        "................",
    ]),
    ("skull", [
        "................",
        "....KKKKKKKK....",
        "..KKBBBBBBBBKK..",
        ".KBBBBBBBBBBBBK.",
        "KBBBBBBBBBBBBBBK",
        "KBBBBBBBBBBBBBBK",
        "KBBDDDBBBBDDDBBK",
        "KBBDWDBBBBDWDBBK",
        "KBBDDDBBBBDDDBBK",
        ".KBBBBBDDBBBBBK.",
        ".KBBBBBDDBBBBBK.",
        "..KKBBBBBBBBKK..",
        "..KBDDBDDBDDBK..",
        "..KBDDBDDBDDBK..",
        "..KKKKKKKKKKKK..",
        "................",
    ]),
    ("eye", [
        "................",
        "................",
        "......KKKK......",
        "....KKppVVKK....",
        "...KppVVVVVVK...",
        "..KpVVVVVVVVVK..",
        ".KpVVWWVVVVVVVK.",
        "KpVVWWVVKKVVVVVK",
        "KpVVWWVVKKVVVVVK",
        ".KpVVWWVVVVVVVK.",
        "..KpVVVVVVVVVK..",
        "...KppVVVVVVK...",
        "....KKppVVKK....",
        "......KKKK......",
        "................",
        "................",
    ]),
    ("gate", [
        "................",
        ".....KKKKKK.....",
        "...KKsssssssKK..",
        "..KssddddddsssK.",
        ".KsdKKKKKKKKdsK.",
        ".KsdKCCCCCCKdsK.",
        "KsdKCCCCCCCCKdsK",
        "KsKCCCCCCCCCCKsK",
        "KsKCccccccccCKsK",
        "KsKCccWWWWccCKsK",
        "KsKCcccWWcccCKsK",
        "KsKCccccccccCKsK",
        "KsKCcuuuuuucCKsK",
        "KsKCccccccccCKsK",
        "KKKKKKKKKKKKKKKK",
        "................",
    ]),
]


def icon_cell(name: str, rows: list[str]) -> list[list[tuple[int, int, int, int]]]:
    if len(rows) != 16 or any(len(r) != 16 for r in rows):
        bad = [(i, len(r)) for i, r in enumerate(rows) if len(r) != 16]
        raise ValueError("icon %s must be 16x16; bad rows (index, length): %s" % (name, bad))
    cmap = {ch: rgba(h) for ch, h in ICON_CHARS.items()}
    trans = (0, 0, 0, 0)
    grid = [[trans] * ICON for _ in range(ICON)]
    for r, line in enumerate(rows):
        for c, ch in enumerate(line):
            if ch == ".":
                continue
            if ch not in cmap:
                raise ValueError("icon %s uses unknown char %r" % (name, ch))
            for oy in range(2):
                for ox in range(2):
                    grid[r * 2 + oy][c * 2 + ox] = cmap[ch]
    return grid


def icon_rows() -> list[bytes]:
    if len(ICONS) != ICON_COUNT:
        raise ValueError("expected %d icons" % ICON_COUNT)
    cells = [icon_cell(name, rows) for name, rows in ICONS]
    out = []
    for y in range(ICON_H):
        row = bytearray()
        for grid in cells:
            for x in range(ICON):
                row.extend(grid[y][x])
        out.append(bytes(row))
    return out


# ---------------------------------------------------------------------------
# Verification (stdlib PNG decode + optional Pillow cross-check + layout rules)
# ---------------------------------------------------------------------------

def verify_assets(out_dir: Path) -> bool:
    ok = True

    def check(cond: bool, msg: str) -> None:
        nonlocal ok
        print(("  [PASS] " if cond else "  [FAIL] ") + msg)
        if not cond:
            ok = False

    try:
        from PIL import Image  # type: ignore
        pillow_version = getattr(Image, "__version__", "unknown")
        pillow = True
    except Exception:
        pillow_version = ""
        pillow = False

    def load(name: str, exp_w: int, exp_h: int):
        path = out_dir / name
        if not path.is_file():
            check(False, "%s: file exists" % name)
            return None
        data = path.read_bytes()
        try:
            w, h, rows = png_decode(data)
        except Exception as exc:  # noqa: BLE001
            check(False, "%s: stdlib PNG decode failed: %s" % (name, exc))
            return None
        check((w, h) == (exp_w, exp_h),
              "%s: decodes to %dx%d (expected %dx%d), %d bytes, sha256 %s"
              % (name, w, h, exp_w, exp_h, len(data), hashlib.sha256(data).hexdigest()))
        if pillow:
            with Image.open(path) as im:
                im.load()
                same = im.size == (w, h) and im.mode == "RGBA"
                if same:
                    flat_std = b"".join(bytes(px) for row in rows for px in row)
                    same = im.convert("RGBA").tobytes() == flat_std
            check(same, "%s: Pillow %s independently decodes identical RGBA pixels" % (name, pillow_version))
        else:
            print("  [INFO] Pillow not importable; stdlib decoder used alone")
        return rows

    # --- hero_atlas.png ---------------------------------------------------
    rows = load("hero_atlas.png", HERO_W, HERO_H)
    if rows is not None:
        valid_bytes = set(MASK_BYTES[1:])
        bad_alpha = bad_shape = 0
        for row in rows:
            for (r, g, b, a) in row:
                if a == 0:
                    if (r, g, b) != (0, 0, 0):
                        bad_alpha += 1
                elif a == 255:
                    if not (r == g == b) or r not in valid_bytes:
                        bad_shape += 1
                else:
                    bad_alpha += 1
        check(bad_alpha == 0, "hero_atlas: alpha is binary 0/255 with transparent pixels (0,0,0,0) [%d bad]" % bad_alpha)
        check(bad_shape == 0,
              "hero_atlas: every opaque pixel is a grayscale sRGB-pre-encoded palette index [%d bad]" % bad_shape)
        byte_to_idx = {MASK_BYTES[i]: i for i in range(16)}
        idx_grid = [[-1 if px[3] == 0 else byte_to_idx.get(px[0], -2) for px in row] for row in rows]
        counts = {}
        sigs = {}
        for r_ in range(HERO_ROWS):
            for c_ in range(HERO_COLS):
                sig = []
                cnt = 0
                for yy in range(HERO_CELL):
                    sub = idx_grid[r_ * HERO_CELL + yy][c_ * HERO_CELL:(c_ + 1) * HERO_CELL]
                    sig.extend(sub)
                    cnt += sum(1 for v in sub if v >= 0)
                counts[(r_, c_)] = cnt
                sigs[(r_, c_)] = tuple(sig)
        min_cnt = min(counts.values())
        check(min_cnt >= 24, "hero_atlas: all 70 cells populated (min opaque pixels in a cell = %d)" % min_cnt)
        for r_ in range(HERO_ROWS):
            uniq = len({sigs[(r_, c_)] for c_ in range(HERO_COLS)})
            check(uniq == HERO_COLS,
                  "hero_atlas: row %d (%s) has %d/14 distinct cells" % (r_, LAYERS[r_], uniq))
        col_sig = [tuple(sigs[(r_, c_)] for r_ in range(HERO_ROWS)) for c_ in range(HERO_COLS)]
        check(len(set(col_sig)) == HERO_COLS,
              "hero_atlas: all 14 (view,state) columns differ once the 5 layers are stacked")
        used_idx = sorted({v for s in sigs.values() for v in s if v >= 0})
        check(used_idx == list(range(1, 16)),
              "hero_atlas: opaque pixels reference all 15 palette indices 1..15 (index 0 unused): %s" % used_idx)

    # --- palette_luts.png -------------------------------------------------
    rows = load("palette_luts.png", LUT_W, LUT_H)
    if rows is not None:
        check(len(PALETTES) == 12, "palette_luts: 12 palettes defined")
        mismatch = []
        for i, entry in enumerate(PALETTES):
            exp = palette_rgba(entry)
            if tuple(rows[i]) != tuple(exp):
                mismatch.append(entry[0])
        check(not mismatch, "palette_luts: rows 0..11 match the PALETTES table texel-for-texel %s" % mismatch)
        alpha_ok = all(row[0][3] == 0 for row in rows) and all(
            row[j][3] == 255 for row in rows for j in range(1, 16))
        check(alpha_ok, "palette_luts: index 0 is transparent, indexes 1..15 are opaque")
        check(len({tuple(row) for row in rows}) == LUT_ROWS, "palette_luts: all 12 rows are distinct")
        distinct = [len(set(row[1:])) for row in rows]
        check(min(distinct) >= 10, "palette_luts: each row has >= 10 distinct colours: %s" % distinct)

    # --- terrain_tiles.png ------------------------------------------------
    rows = load("terrain_tiles.png", TERRAIN_W, TERRAIN_H)
    if rows is not None:
        check(all(px[3] == 255 for row in rows for px in row), "terrain_tiles: fully opaque RGBA")
        sigs = []
        dcounts = []
        for i in range(TILE_COUNT):
            sub = tuple(tuple(row[i * TILE:(i + 1) * TILE]) for row in rows)
            sigs.append(sub)
            dcounts.append(len({px for row in sub for px in row}))
        check(all(c >= 6 for c in dcounts),
              "terrain_tiles: each tile has >= 6 colours from dithered shading/accents: %s" % dcounts)
        check(len(set(sigs)) == TILE_COUNT,
              "terrain_tiles: 8 distinct 32x32 tiles in order %s" % ",".join(TILE_NAMES))

    # --- ui_icons.png -----------------------------------------------------
    rows = load("ui_icons.png", ICON_W, ICON_H)
    if rows is not None:
        alphas = {px[3] for row in rows for px in row}
        check(alphas == {0, 255}, "ui_icons: binary alpha (transparent background + opaque icon pixels)")
        sigs = []
        counts = []
        corner_ok = True
        for i, name in enumerate(ICON_NAMES):
            sub = tuple(tuple(row[i * ICON:(i + 1) * ICON]) for row in rows)
            sigs.append(sub)
            counts.append(sum(1 for row in sub for px in row if px[3] == 255))
            for (cx, cy) in ((0, 0), (ICON - 1, 0), (0, ICON - 1), (ICON - 1, ICON - 1)):
                if sub[cy][cx][3] != 0:
                    corner_ok = False
        check(corner_ok, "ui_icons: each icon sits on a transparent background (all four cell corners empty)")
        check(len(set(sigs)) == ICON_COUNT and all(80 <= c <= 900 for c in counts),
              "ui_icons: 8 distinct icons, opaque pixel counts %s" % counts)

    print("VERIFY " + ("PASSED" if ok else "FAILED"))
    return ok


# ---------------------------------------------------------------------------
# Generation entry point / CLI
# ---------------------------------------------------------------------------

REQUIRED_FILES = ("hero_atlas.png", "palette_luts.png", "terrain_tiles.png", "ui_icons.png")


def generate(out_dir: Path) -> dict[str, bytes]:
    out_dir.mkdir(parents=True, exist_ok=True)
    cells = build_hero_cells()
    files = {
        "hero_atlas.png": png_encode(HERO_W, HERO_H, hero_atlas_rows(cells)),
        "palette_luts.png": png_encode(LUT_W, LUT_H, palette_luts_rows()),
        "terrain_tiles.png": png_encode(TERRAIN_W, TERRAIN_H, terrain_rows()),
        "ui_icons.png": png_encode(ICON_W, ICON_H, icon_rows()),
    }
    for name in REQUIRED_FILES:
        tmp = out_dir / (name + ".tmp")
        tmp.write_bytes(files[name])
        tmp.replace(out_dir / name)
    return files


def print_palettes() -> None:
    print("mask byte table (index -> raw R=G=B byte):")
    print("  " + " ".join("%2d:%3d" % (i, MASK_BYTES[i]) for i in range(16)))
    print()
    for row, entry in enumerate(PALETTES):
        name, pigment, _ = entry
        texels = palette_rgba(entry)
        print("row %2d  %-20s pigment=%s" % (row, name, pigment or "-"))
        print("  idx  1.. 7: " + " ".join("#%02x%02x%02x" % t[:3] for t in texels[1:8]))
        print("  idx  8..15: " + " ".join("#%02x%02x%02x" % t[:3] for t in texels[8:16]))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate Moebius pixel-art assets (deterministic).")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT,
                        help="output directory (default: godot/assets/sprites)")
    parser.add_argument("--verify", action="store_true",
                        help="verify existing PNGs in --out without regenerating them")
    parser.add_argument("--print-palettes", action="store_true",
                        help="print the palette matrix and mask byte table, then exit")
    args = parser.parse_args(argv)

    if args.print_palettes:
        print_palettes()
        return 0

    out_dir: Path = args.out.resolve()
    if not args.verify:
        files = generate(out_dir)
        print("generated %d files in %s" % (len(files), out_dir))
        for name in REQUIRED_FILES:
            print("  wrote %-18s %7d bytes  sha256 %s"
                  % (name, len(files[name]), hashlib.sha256(files[name]).hexdigest()))
        print()
    else:
        print("verifying existing files in %s" % out_dir)
    print("verification:")
    return 0 if verify_assets(out_dir) else 1


if __name__ == "__main__":
    sys.exit(main())
