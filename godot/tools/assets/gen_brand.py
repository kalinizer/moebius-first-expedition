#!/usr/bin/env python3
"""Deterministic brand asset generator for "Moebius: First Expedition".

Outputs (default directory: godot/assets/brand/):
  icon.svg                 hand-authored 64x64 vector mark (obsidian plate, Moebius band,
                           three-terrace tower, single Starlight Gold star)
  icon_192.png             192x192 RGBA launcher icon (transparent rounded corners)
  icon_512.png             512x512 RGBA store / master icon (transparent rounded corners)
  splash_1280x720.png      1280x720 Godot boot splash (mark + wordmark + tagline)
  share_card_1200x630.png  1200x630 social share card (wordmark, tagline, three-terrace
                           silhouette, palette tokens)

Rasterization
  The vector mark and the two composed layouts (HTML + inline SVG) are screenshotted with
  Playwright Chromium at exact viewports (deviceScaleFactor 1). Playwright is already
  installed in the repository root (node_modules/playwright); no extra npm or pip packages
  are needed. Python only uses the standard library.

Guards
  The script fails (exit 1) if the SVG does not parse, any PNG is missing or has the wrong
  dimensions, measured text escapes its layout box, or icon corners are not transparent.

Usage
  python3 godot/tools/assets/gen_brand.py             # write icon.svg + all PNGs, then verify
  python3 godot/tools/assets/gen_brand.py --check     # verify existing outputs only

Determinism notes
  - No timestamps, randomness without a fixed seed, or network access.
  - System fonts used when rasterizing: "Open Sans Condensed" (display, weights 700/800) and
    "DejaVu Sans Mono" (telemetry labels), with documented fallbacks. Text boxes are
    measured in the browser, so a fallback font that overflows fails the run loudly.
  - Chromium is launched with --force-color-profile=srgb for stable colours.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import random
import shutil
import struct
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
import zlib
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]
DEFAULT_OUT_DIR = REPO_ROOT / "godot" / "assets" / "brand"

# ---------------------------------------------------------------------------
# Palette (GDD Part XVII §1) + derived neutrals used only in brand artwork
# ---------------------------------------------------------------------------
TOKENS = [
    ("obsidian", "OBSIDIAN SLATE", "#0E1218", "Base canvas, boot splash background, icon plate"),
    ("panel", "ELEVATED PANEL", "#161C26", "Cards, pills, chips, raised surfaces"),
    ("hairline", "HAIRLINE", "#2B3544", "1px borders, dividers, structure lines"),
    ("cyan", "MOEBIUS CYAN", "#38BDF8", "Command Energy, telemetry, Iselle, waypoints"),
    ("gold", "STARLIGHT GOLD", "#FBBF24", "Star ratings, Gems, fusion, awakened runes"),
    ("emerald", "VANGUARD EMERALD", "#34D399", "Healthy vitals, loyalty, success, portals"),
    ("crimson", "CRIMSON ALERT", "#F43F5E", "Critical HP, high stress, refusals, permadeath"),
    ("violet", "VOID VIOLET", "#A78BFA", "Synthesis, sanity loss, anomalies, rifts"),
]

OBSIDIAN = "#0E1218"
PANEL = "#161C26"
HAIRLINE = "#2B3544"
CYAN = "#38BDF8"
GOLD = "#FBBF24"
EMERALD = "#34D399"
CRIMSON = "#F43F5E"
VIOLET = "#A78BFA"
# Derived brand-only tints (documented in godot/docs/BRAND.md)
ICE = "#EEF5FC"        # wordmark / tower highlight
MIST = "#9FB2C8"       # secondary copy
CYAN_BRIGHT = "#D2F1FF"  # band highlight
CYAN_DEEP = "#1B86C4"  # back face of the Moebius band
CYAN_INK = "#22A7E6"   # cyan gradient end

EXPECTED_PNG = {
    "icon_192.png": (192, 192),
    "icon_512.png": (512, 512),
    "splash_1280x720.png": (1280, 720),
    "share_card_1200x630.png": (1200, 630),
}
ICON_VIEWBOX = "0 0 64 64"
ICON_SIZE = (64, 64)


# ---------------------------------------------------------------------------
# Small numeric / SVG helpers
# ---------------------------------------------------------------------------
def num(v: float) -> str:
    s = f"{v:.2f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def ellipse_pt(cx: float, cy: float, rx: float, ry: float, rot_deg: float, a_deg: float):
    a = math.radians(a_deg)
    r = math.radians(rot_deg)
    x, y = rx * math.cos(a), ry * math.sin(a)
    return (cx + x * math.cos(r) - y * math.sin(r), cy + x * math.sin(r) + y * math.cos(r))


def ellipse_arc(cx: float, cy: float, rx: float, ry: float, rot_deg: float, a0: float, a1: float) -> str:
    """Arc from angle a0 to a1 (degrees, a1 > a0, clockwise on screen because y is down)."""
    x0, y0 = ellipse_pt(cx, cy, rx, ry, rot_deg, a0)
    x1, y1 = ellipse_pt(cx, cy, rx, ry, rot_deg, a1)
    large = 1 if (a1 - a0) > 180.0 else 0
    return f"M {num(x0)} {num(y0)} A {num(rx)} {num(ry)} {num(rot_deg)} {large} 1 {num(x1)} {num(y1)}"


def star_path(cx: float, cy: float, r: float, sharp: float = 0.02) -> str:
    """Four-point sparkle ("single star" motif). `sharp` controls waist radius (~0.37 r)."""
    k = r * sharp
    return (
        f"M {num(cx)} {num(cy - r)} "
        f"Q {num(cx + k)} {num(cy - r + k)} {num(cx + r)} {num(cy)} "
        f"Q {num(cx + k)} {num(cy + r - k)} {num(cx)} {num(cy + r)} "
        f"Q {num(cx - k)} {num(cy + r - k)} {num(cx - r)} {num(cy)} "
        f"Q {num(cx - k)} {num(cy - r + k)} {num(cx)} {num(cy - r)} Z"
    )


def staircase(x_inner: float, x_outer: float, y_base: float, height: float, steps: int, flip: bool):
    """Stacked step rects + top-edge highlights forming a diagonal stair silhouette.

    flip=False: rises towards x_inner from x_outer (stairs on the right shoulder).
    flip=True : mirrored (stairs on the left shoulder).
    """
    out = []
    width = abs(x_outer - x_inner)
    tread = width / steps
    rise = height / steps
    lo, hi = min(x_inner, x_outer), max(x_inner, x_outer)
    for k in range(1, steps + 1):
        y = y_base - k * rise
        if flip:
            x, w = lo, k * tread
            hl = (lo, lo + k * tread)
        else:
            x, w = hi - k * tread, k * tread
            hl = (hi - k * tread, hi)
        out.append(
            f'<rect x="{num(x)}" y="{num(y)}" width="{num(w)}" height="{num(rise + 0.2)}" fill="#2E3D54"/>'
            f'<line x1="{num(hl[0])}" y1="{num(y)}" x2="{num(hl[1])}" y2="{num(y)}" stroke="#4E6484" stroke-width="1.6"/>'
        )
    return "\n      ".join(out)


# ---------------------------------------------------------------------------
# Icon (64 x 64 viewBox, authored here and written verbatim to icon.svg)
# ---------------------------------------------------------------------------
def build_icon_svg() -> str:
    cx, cy, r_mid, t = 32.0, 37.2, 17.6, 6.0
    a_back0, a_back1 = 55.0, 125.0
    back = ellipse_arc(cx, cy, r_mid, r_mid, 0.0, a_back0, a_back1)
    front = ellipse_arc(cx, cy, r_mid, r_mid, 0.0, a_back1, a_back0 + 360.0)
    hi = ellipse_arc(cx, cy, r_mid + 1.55, r_mid + 1.55, 0.0, 206.0, 334.0)
    star = star_path(32.0, 13.6, 8.2)
    star_rim = star_path(32.0, 13.6, 9.3)
    tower = (
        "M 21.5 47.6 L 21.5 41.4 L 24.8 41.4 L 24.8 35.8 L 28 35.8 L 28 30.2 L 30.3 30.2 "
        "L 32 16.6 L 33.7 30.2 L 36 30.2 L 36 35.8 L 39.2 35.8 L 39.2 41.4 L 42.5 41.4 L 42.5 47.6 Z"
    )
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64" role="img" aria-labelledby="mb-title mb-desc">',
        '  <title id="mb-title">Moebius: First Expedition</title>',
        '  <desc id="mb-desc">A cyan Moebius band loops around a three-terrace ice-white tower crowned by a single gold star, on an obsidian slate plate.</desc>',
        '  <defs>',
        '    <!-- Moebius band, front face -->',
        '    <linearGradient id="mb-cyan" x1="14" y1="17" x2="50" y2="56" gradientUnits="userSpaceOnUse">',
        '      <stop offset="0" stop-color="#7FD9FD"/>',
        '      <stop offset="0.45" stop-color="#38BDF8"/>',
        '      <stop offset="1" stop-color="#22A7E6"/>',
        '    </linearGradient>',
        '    <!-- Three-terrace tower silhouette -->',
        '    <linearGradient id="mb-tower" x1="32" y1="16.6" x2="32" y2="47.6" gradientUnits="userSpaceOnUse">',
        '      <stop offset="0" stop-color="#FFFFFF"/>',
        '      <stop offset="0.55" stop-color="#E6EFF9"/>',
        '      <stop offset="1" stop-color="#BCD0E6"/>',
        '    </linearGradient>',
        '    <!-- Single star -->',
        '    <linearGradient id="mb-gold" x1="27" y1="7" x2="38" y2="21" gradientUnits="userSpaceOnUse">',
        '      <stop offset="0" stop-color="#FFE9A6"/>',
        '      <stop offset="0.5" stop-color="#FBBF24"/>',
        '      <stop offset="1" stop-color="#F59E0B"/>',
        '    </linearGradient>',
        '    <radialGradient id="mb-halo" cx="32" cy="34" r="27" gradientUnits="userSpaceOnUse">',
        '      <stop offset="0" stop-color="#38BDF8" stop-opacity="0.22"/>',
        '      <stop offset="0.6" stop-color="#38BDF8" stop-opacity="0.07"/>',
        '      <stop offset="1" stop-color="#38BDF8" stop-opacity="0"/>',
        '    </radialGradient>',
        '    <radialGradient id="mb-starglow" cx="32" cy="13.6" r="13" gradientUnits="userSpaceOnUse">',
        '      <stop offset="0" stop-color="#FBBF24" stop-opacity="0.42"/>',
        '      <stop offset="1" stop-color="#FBBF24" stop-opacity="0"/>',
        '    </radialGradient>',
        '    <filter id="mb-blur" x="-30%" y="-30%" width="160%" height="160%">',
        '      <feGaussianBlur stdDeviation="1.6"/>',
        '    </filter>',
        '  </defs>',
        '',
        '  <!-- Obsidian slate plate + 1px hairline rim -->',
        '  <rect width="64" height="64" rx="14" fill="#0E1218"/>',
        '  <rect x="1.25" y="1.25" width="61.5" height="61.5" rx="12.9" fill="none" stroke="#2B3544" stroke-width="1.5"/>',
        '  <circle cx="32" cy="34" r="27" fill="url(#mb-halo)"/>',
        '',
        '  <!-- Moebius band: one loop, half-twisted. Dark arc = back face (bottom), bright arc overlaps it. -->',
        f'  <path d="{front}" fill="none" stroke="#38BDF8" stroke-width="{num(t + 3.4)}" stroke-linecap="butt" opacity="0.38" filter="url(#mb-blur)"/>',
        f'  <path d="{back}" fill="none" stroke="#1B86C4" stroke-width="{num(t)}" stroke-linecap="butt"/>',
        f'  <path d="{front}" fill="none" stroke="url(#mb-cyan)" stroke-width="{num(t)}" stroke-linecap="butt"/>',
        f'  <path d="{hi}" fill="none" stroke="#D2F1FF" stroke-width="0.95" stroke-linecap="butt" opacity="0.9"/>',
        '',
        '  <!-- Three-terrace tower: Lower Courtyard, Middle Terrace, High Keep + spire -->',
        f'  <path d="{tower}" fill="url(#mb-tower)" stroke="url(#mb-tower)" stroke-width="0.5" stroke-linejoin="round"/>',
        '  <rect x="25" y="43.5" width="1.8" height="2.6" rx="0.55" fill="#34D399"/>',
        '  <rect x="30.7" y="43.2" width="2.6" height="4.4" rx="0.9" fill="#0E1218"/>',
        '  <rect x="37.2" y="43.5" width="1.8" height="2.6" rx="0.55" fill="#A78BFA"/>',
        '  <rect x="27.3" y="37.6" width="1.5" height="2.1" rx="0.4" fill="#0E1218" opacity="0.7"/>',
        '  <rect x="31.25" y="37.6" width="1.5" height="2.1" rx="0.4" fill="#38BDF8"/>',
        '  <rect x="35.2" y="37.6" width="1.5" height="2.1" rx="0.4" fill="#0E1218" opacity="0.7"/>',
        '  <rect x="31.25" y="32.2" width="1.5" height="2.2" rx="0.5" fill="#0E1218" opacity="0.8"/>',
        '',
        '  <!-- Single Starlight Gold star crowning the spire -->',
        '  <circle cx="32" cy="13.6" r="13" fill="url(#mb-starglow)"/>',
        f'  <path d="{star_rim}" fill="#0E1218"/>',
        f'  <path d="{star}" fill="url(#mb-gold)"/>',
        '</svg>',
        '',
    ]
    return "\n".join(lines)


def icon_html(icon_svg: str) -> str:
    return (
        "<!doctype html>\n<html lang=\"en\"><head><meta charset=\"utf-8\"><title>icon</title>\n"
        "<style>html,body{margin:0;padding:0;width:100%;height:100%;background:transparent;overflow:hidden}"
        "svg{display:block;width:100vw;height:100vh}</style></head>\n"
        f"<body>{icon_svg}</body></html>\n"
    )


# ---------------------------------------------------------------------------
# Shared artwork: three-terrace citadel wrapped by the Moebius band
# Local coordinates: origin = base centre, y negative upwards.
# ---------------------------------------------------------------------------
def art_group(tx: float, ty: float, scale: float, pid: str = "art") -> str:
    rcx, rcy, rx, ry, rot = 0.0, -238.0, 200.0, 156.0, -16.0
    front = ellipse_arc(rcx, rcy, rx, ry, rot, 348.0, 300.0 + 360.0)
    back = ellipse_arc(rcx, rcy, rx, ry, rot, 300.0, 348.0)
    hi = ellipse_arc(rcx, rcy, rx + 10.5, ry + 10.5, rot, 190.0, 292.0)
    star = star_path(0.0, -420.0, 30.0)
    g = []
    A = g.append
    A(f'<g transform="translate({num(tx)} {num(ty)}) scale({num(scale)})">')

    # ---- Moebius band behind the citadel -----------------------------------
    A(f'  <ellipse cx="0" cy="-238" rx="252" ry="128" fill="#38BDF8" opacity="0.14" filter="url(#{pid}-blur-xl)"/>')
    A(f'  <path d="{front}" fill="none" stroke="#38BDF8" stroke-width="52" stroke-linecap="butt" opacity="0.30" filter="url(#{pid}-blur-lg)"/>')
    A(f'  <path d="{back}" fill="none" stroke="#1B86C4" stroke-width="30" stroke-linecap="butt"/>')
    A(f'  <path d="{front}" fill="none" stroke="url(#{pid}-cyan)" stroke-width="30" stroke-linecap="butt"/>')
    A(f'  <path d="{hi}" fill="none" stroke="#D2F1FF" stroke-width="3.4" stroke-linecap="butt" opacity="0.88"/>')

    # ---- Ground glow + plinth ---------------------------------------------
    A(f'  <ellipse cx="0" cy="10" rx="268" ry="13" fill="#38BDF8" opacity="0.30" filter="url(#{pid}-blur-md)"/>')
    A('  <rect x="-218" y="0" width="436" height="11" rx="3" fill="#0B1016" stroke="#2B3544" stroke-width="1.4"/>')

    # ---- Terrace 1: Lower Courtyard ---------------------------------------
    A(f'  <rect x="-206" y="-92" width="412" height="92" fill="url(#{pid}-t1)"/>')
    A('  <rect x="-206" y="-92" width="412" height="7" fill="#31415A"/>')
    A('  <line x1="-206" y1="-92" x2="206" y2="-92" stroke="#38BDF8" stroke-width="2.6"/>')
    seams1 = "".join(
        f'<line x1="{num(x)}" y1="-85" x2="{num(x)}" y2="-4" stroke="#2B3544" stroke-width="1.2" opacity="0.55"/>'
        for x in (-120.0, -40.0, 40.0, 120.0)
    )
    A(f'  {seams1}')
    # windows (emerald = healthy vitals) flanking the Summoning Plaza portal
    for sx in (-1, 1):
        A(f'  <rect x="{num(sx * 142 - 8)}" y="-62" width="16" height="22" rx="2.5" fill="#34D399" filter="url(#{pid}-blur-sm)"/>')
        A(f'  <rect x="{num(sx * 142 - 8)}" y="-62" width="16" height="22" rx="2.5" fill="#34D399"/>')
        A(f'  <rect x="{num(sx * 142 - 2.5)}" y="-57" width="5" height="12" rx="1" fill="#0B2A22" opacity="0.55"/>')
    # Summoning Plaza portal (cyan arch)
    A(f'  <ellipse cx="0" cy="-6" rx="48" ry="12" fill="#38BDF8" opacity="0.38" filter="url(#{pid}-blur-md)"/>')
    A('  <path d="M -30 0 L -30 -36 A 30 30 0 0 1 30 -36 L 30 0 Z" fill="#0B131C" stroke="#38BDF8" stroke-width="2.8"/>')
    A(f'  <path d="M -19 0 L -19 -36 A 19 19 0 0 1 19 -36 L 19 0 Z" fill="url(#{pid}-portal)"/>')
    A('  <ellipse cx="0" cy="-5" rx="13" ry="3.2" fill="#D2F1FF" opacity="0.75"/>')
    # stairs on the T1 shoulders (rise from ground to the Middle Terrace level)
    A(f'  <g id="{pid}-stairs-t1">')
    A(f'      {staircase(159, 204, 0, 92, 6, False)}')
    A(f'      {staircase(-159, -204, 0, 92, 6, True)}')
    A('  </g>')

    # ---- Terrace 2: Middle Terrace ----------------------------------------
    A(f'  <rect x="-152" y="-164" width="304" height="72" fill="url(#{pid}-t2)"/>')
    A('  <rect x="-152" y="-164" width="304" height="6" fill="#3A4B65"/>')
    A('  <line x1="-152" y1="-164" x2="152" y2="-164" stroke="#38BDF8" stroke-width="2.4" opacity="0.85"/>')
    # window band: dark, emerald, gold forge (centre), violet synthesis, dark
    t2_windows = [(-76, 15, 22, "#0E1218", True), (-38, 15, 22, "#34D399", False), (0, 20, 27, "#FBBF24", False),
                  (38, 15, 22, "#A78BFA", False), (76, 15, 22, "#0E1218", True)]
    for wx, ww, wh, col, dark in t2_windows:
        y = -112 - wh
        rx_ = ww / 2
        if dark:
            A(f'  <rect x="{num(wx - ww / 2)}" y="{num(y)}" width="{num(ww)}" height="{num(wh)}" rx="{num(rx_)}" fill="#0E1218" stroke="#33435A" stroke-width="1.2"/>')
        else:
            A(f'  <rect x="{num(wx - ww / 2)}" y="{num(y)}" width="{num(ww)}" height="{num(wh)}" rx="{num(rx_)}" fill="{col}" filter="url(#{pid}-blur-sm)"/>')
            A(f'  <rect x="{num(wx - ww / 2)}" y="{num(y)}" width="{num(ww)}" height="{num(wh)}" rx="{num(rx_)}" fill="{col}"/>')
            A(f'  <rect x="{num(wx - 1.6)}" y="{num(y + 5)}" width="3.2" height="{num(wh - 8)}" rx="1" fill="#0B0F15" opacity="0.4"/>')
    A(f'  <g id="{pid}-stairs-t2">')
    A(f'      {staircase(106, 150, -92, 72, 5, False)}')
    A(f'      {staircase(-106, -150, -92, 72, 5, True)}')
    A('  </g>')

    # ---- Terrace 3: High Keep ---------------------------------------------
    A(f'  <rect x="-100" y="-232" width="200" height="68" fill="url(#{pid}-t3)"/>')
    A('  <rect x="-100" y="-232" width="200" height="6" fill="#445773"/>')
    A('  <line x1="-100" y1="-232" x2="100" y2="-232" stroke="#38BDF8" stroke-width="2.4" opacity="0.9"/>')
    t3_windows = [(-66, 15, 24, "#0E1218", True), (-33, 15, 24, "#34D399", False), (0, 20, 30, "#38BDF8", False),
                  (33, 15, 24, "#0E1218", True), (66, 15, 24, "#A78BFA", False)]
    for wx, ww, wh, col, dark in t3_windows:
        y = -182 - wh
        rx_ = ww / 2
        if dark:
            A(f'  <rect x="{num(wx - ww / 2)}" y="{num(y)}" width="{num(ww)}" height="{num(wh)}" rx="{num(rx_)}" fill="#0E1218" stroke="#33435A" stroke-width="1.2"/>')
        else:
            A(f'  <rect x="{num(wx - ww / 2)}" y="{num(y)}" width="{num(ww)}" height="{num(wh)}" rx="{num(rx_)}" fill="{col}" filter="url(#{pid}-blur-sm)"/>')
            A(f'  <rect x="{num(wx - ww / 2)}" y="{num(y)}" width="{num(ww)}" height="{num(wh)}" rx="{num(rx_)}" fill="{col}"/>')
            A(f'  <rect x="{num(wx - 1.5)}" y="{num(y + 5)}" width="3" height="{num(wh - 8)}" rx="1" fill="#0B0F15" opacity="0.4"/>')

    # ---- Tower shaft, collar, roof, needle, star --------------------------
    A(f'  <rect x="-32" y="-322" width="64" height="92" fill="url(#{pid}-shaft)"/>')
    A('  <line x1="-32" y1="-322" x2="-32" y2="-232" stroke="#38BDF8" stroke-width="2" opacity="0.8"/>')
    A('  <line x1="32" y1="-322" x2="32" y2="-232" stroke="#38BDF8" stroke-width="2" opacity="0.8"/>')
    A('  <line x1="-32" y1="-300" x2="32" y2="-300" stroke="#2B3544" stroke-width="1.4" opacity="0.8"/>')
    A('  <line x1="-32" y1="-276" x2="32" y2="-276" stroke="#2B3544" stroke-width="1.4" opacity="0.8"/>')
    A('  <line x1="-32" y1="-255" x2="32" y2="-255" stroke="#2B3544" stroke-width="1.4" opacity="0.8"/>')
    t_cols = [(-20.5, False), (9.5, True)]  # (x, lit)
    w_rows = [(-300, 14), (-276, 14), (-255, 12)]
    lit = {(0, 0): "#34D399", (1, 1): "#A78BFA", (1, 2): "#34D399"}
    for ci, (wx, _) in enumerate(t_cols):
        for ri, (wy, wh) in enumerate(w_rows):
            col = lit.get((ci, ri))
            if col:
                A(f'  <rect x="{num(wx)}" y="{num(wy)}" width="11" height="{num(wh)}" rx="2.5" fill="{col}" filter="url(#{pid}-blur-sm)"/>')
                A(f'  <rect x="{num(wx)}" y="{num(wy)}" width="11" height="{num(wh)}" rx="2.5" fill="{col}"/>')
            else:
                A(f'  <rect x="{num(wx)}" y="{num(wy)}" width="11" height="{num(wh)}" rx="2.5" fill="#0E1218" stroke="#33435A" stroke-width="1.2"/>')
    A('  <rect x="-41" y="-329" width="82" height="10" rx="2" fill="#33445E"/>')
    A(f'  <path d="M -46 -329 L 0 -379 L 46 -329 Z" fill="url(#{pid}-roof)"/>')
    A('  <line x1="-46" y1="-329" x2="0" y2="-379" stroke="#38BDF8" stroke-width="2.4" opacity="0.88"/>')
    A('  <line x1="46" y1="-329" x2="0" y2="-379" stroke="#38BDF8" stroke-width="2.4" opacity="0.88"/>')
    A('  <line x1="0" y1="-379" x2="0" y2="-408" stroke="#D5E4F5" stroke-width="3.2" stroke-linecap="round"/>')
    A(f'  <circle cx="0" cy="-420" r="96" fill="url(#{pid}-starglow)"/>')
    A(f'  <path d="{star_path(0.0, -420.0, 34.5)}" fill="#0E1218"/>')
    A(f'  <path d="{star}" fill="url(#{pid}-gold)"/>')
    A(f'  <path d="{star_path(0.0, -420.0, 13.0)}" fill="#FFF6D6" opacity="0.85"/>')
    A('</g>')
    return "\n".join(g)


def art_defs(pid: str = "art") -> str:
    return f"""    <linearGradient id="{pid}-cyan" x1="20" y1="-430" x2="210" y2="-260" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#6FD3FB"/><stop offset="0.42" stop-color="#38BDF8"/><stop offset="1" stop-color="#1E9AD8"/>
    </linearGradient>
    <linearGradient id="{pid}-t1" x1="0" y1="-92" x2="0" y2="0" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#1C2634"/><stop offset="1" stop-color="#111823"/>
    </linearGradient>
    <linearGradient id="{pid}-t2" x1="0" y1="-164" x2="0" y2="-92" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#202B3B"/><stop offset="1" stop-color="#151D29"/>
    </linearGradient>
    <linearGradient id="{pid}-t3" x1="0" y1="-232" x2="0" y2="-164" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#253247"/><stop offset="1" stop-color="#19222F"/>
    </linearGradient>
    <linearGradient id="{pid}-shaft" x1="0" y1="-322" x2="0" y2="-230" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#2C3B53"/><stop offset="1" stop-color="#1B2536"/>
    </linearGradient>
    <linearGradient id="{pid}-roof" x1="0" y1="-379" x2="0" y2="-329" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#354863"/><stop offset="1" stop-color="#1F2B3E"/>
    </linearGradient>
    <linearGradient id="{pid}-portal" x1="0" y1="-55" x2="0" y2="0" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#0C3148"/><stop offset="0.55" stop-color="#1E86B8"/><stop offset="1" stop-color="#7FD9FD"/>
    </linearGradient>
    <linearGradient id="{pid}-gold" x1="-18" y1="-448" x2="20" y2="-392" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#FFE9A6"/><stop offset="0.5" stop-color="#FBBF24"/><stop offset="1" stop-color="#F59E0B"/>
    </linearGradient>
    <radialGradient id="{pid}-starglow" cx="0" cy="-420" r="96" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#FBBF24" stop-opacity="0.40"/><stop offset="0.5" stop-color="#FBBF24" stop-opacity="0.12"/><stop offset="1" stop-color="#FBBF24" stop-opacity="0"/>
    </radialGradient>
    <filter id="{pid}-blur-sm" x="-80%" y="-80%" width="260%" height="260%"><feGaussianBlur stdDeviation="4"/></filter>
    <filter id="{pid}-blur-md" x="-60%" y="-160%" width="220%" height="420%"><feGaussianBlur stdDeviation="11"/></filter>
    <filter id="{pid}-blur-lg" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="17"/></filter>
    <filter id="{pid}-blur-xl" x="-30%" y="-40%" width="160%" height="180%"><feGaussianBlur stdDeviation="34"/></filter>"""


def starfield(w: int, h: int, count: int, seed: int, sparkles, pid: str = "art") -> str:
    rng = random.Random(seed)
    out = []
    for _ in range(count):
        x = rng.uniform(24, w - 24)
        y = rng.uniform(24, h - 24)
        r = rng.uniform(0.7, 1.9)
        o = rng.uniform(0.14, 0.5)
        c = rng.choice([CYAN_BRIGHT, CYAN_BRIGHT, CYAN_BRIGHT, GOLD, VIOLET])
        out.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.2f}" fill="{c}" opacity="{o:.2f}"/>')
    for x, y, r, c, o in sparkles:
        out.append(f'<path d="{star_path(x, y, r)}" fill="{c}" opacity="{o}"/>')
    return "\n    ".join(out)


def backdrop(w: int, h: int, glow: list, grid_cell: int, grid_cx: float, grid_cy: float, grid_rx: float, grid_ry: float,
             stars: list, sparkles: list, pid: str = "art") -> str:
    """Background layers: gradient, cyan/gold glows, masked blueprint grid, seeded stars, vignette."""
    glow_svg = "\n".join(
        f'<radialGradient id="{pid}-glow{i}" cx="{gx}" cy="{gy}" r="{gr}" gradientUnits="userSpaceOnUse">'
        f'<stop offset="0" stop-color="{gc}" stop-opacity="{go}"/><stop offset="0.55" stop-color="{gc}" stop-opacity="{go * 0.3:.3f}"/>'
        f'<stop offset="1" stop-color="{gc}" stop-opacity="0"/></radialGradient>'
        for i, (gx, gy, gr, gc, go) in enumerate(glow)
    )
    glow_rects = "".join(f'<rect width="{w}" height="{h}" fill="url(#{pid}-glow{i})"/>' for i in range(len(glow)))
    return f"""    <linearGradient id="{pid}-bg" x1="0" y1="0" x2="0" y2="{h}" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#111721"/><stop offset="0.45" stop-color="#0E1218"/><stop offset="1" stop-color="#090C11"/>
    </linearGradient>
    {glow_svg}
    <pattern id="{pid}-grid" width="{grid_cell}" height="{grid_cell}" patternUnits="userSpaceOnUse">
      <path d="M {grid_cell} 0 L 0 0 L 0 {grid_cell}" fill="none" stroke="#2B3544" stroke-width="1"/>
    </pattern>
    <radialGradient id="{pid}-gridfade" cx="{num(grid_cx)}" cy="{num(grid_cy)}" r="{num(max(grid_rx, grid_ry))}" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.55"/><stop offset="0.62" stop-color="#FFFFFF" stop-opacity="0.16"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/>
    </radialGradient>
    <mask id="{pid}-gridmask" maskUnits="userSpaceOnUse" x="0" y="0" width="{w}" height="{h}">
      <rect width="{w}" height="{h}" fill="url(#{pid}-gridfade)"/>
    </mask>
    <radialGradient id="{pid}-vignette" cx="50%" cy="46%" r="72%">
      <stop offset="0" stop-color="#05070A" stop-opacity="0"/><stop offset="0.72" stop-color="#05070A" stop-opacity="0"/><stop offset="1" stop-color="#05070A" stop-opacity="0.55"/>
    </radialGradient>
    <linearGradient id="{pid}-fade-h" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0" stop-color="#2B3544" stop-opacity="0"/><stop offset="0.2" stop-color="#2B3544" stop-opacity="0.9"/><stop offset="0.8" stop-color="#2B3544" stop-opacity="0.9"/><stop offset="1" stop-color="#2B3544" stop-opacity="0"/>
    </linearGradient>
    <rect width="{w}" height="{h}" fill="url(#{pid}-bg)"/>
    {glow_rects}
    <rect width="{w}" height="{h}" fill="url(#{pid}-grid)" mask="url(#{pid}-gridmask)" opacity="0.9"/>
    <g>
    {starfield(w, h, stars[0], stars[1], sparkles)}
    </g>
    <rect width="{w}" height="{h}" fill="url(#{pid}-vignette)"/>"""


# ---------------------------------------------------------------------------
# Splash 1280 x 720
# ---------------------------------------------------------------------------
SPLASH_W, SPLASH_H = 1280, 720
CSS_COMMON = """
:root{
  --slate:#0E1218; --panel:#161C26; --line:#2B3544; --cyan:#38BDF8; --gold:#FBBF24;
  --emerald:#34D399; --crimson:#F43F5E; --violet:#A78BFA; --ice:#EEF5FC; --mist:#9FB2C8;
  --font-display:'Open Sans Condensed','Open Sans','DejaVu Sans Condensed',sans-serif;
  --font-mono:'DejaVu Sans Mono','Noto Sans Mono','Liberation Mono',ui-monospace,monospace;
}
*{box-sizing:border-box;}
html,body{margin:0;padding:0;background:#0E1218;overflow:hidden;}
body{-webkit-font-smoothing:antialiased;}
.stage{position:relative;overflow:hidden;background:#0E1218;}
.stage > svg.backdrop{position:absolute;left:0;top:0;display:block;}
"""

SPLASH_CSS = """
.stage{width:1280px;height:720px;}
.line{display:inline-block;}
.wordmark{position:absolute;left:0;top:452px;width:100%;text-align:center;font-family:var(--font-display);font-weight:800;font-size:104px;line-height:1;letter-spacing:.055em;padding-left:.055em;color:var(--ice);white-space:nowrap;}
.wordmark .colon{color:var(--cyan);}
.subtitle{position:absolute;left:0;top:566px;width:100%;text-align:center;font-family:var(--font-display);font-weight:700;font-size:34px;line-height:1.1;letter-spacing:.4em;padding-left:.4em;color:var(--cyan);white-space:nowrap;}
.tagline{position:absolute;left:0;top:622px;width:100%;text-align:center;font-family:var(--font-display);font-weight:600;font-size:22px;line-height:1.3;letter-spacing:.035em;color:var(--mist);white-space:nowrap;}
.footer{position:absolute;left:0;top:676px;width:100%;text-align:center;font-family:var(--font-mono);font-weight:700;font-size:11.5px;line-height:1.2;letter-spacing:.26em;padding-left:.26em;color:#6F8299;white-space:nowrap;}
"""


def build_splash_svg() -> str:
    w, h = SPLASH_W, SPLASH_H
    bg = backdrop(
        w, h,
        glow=[(640, 252, 560, CYAN, 0.20), (640, 98, 190, GOLD, 0.13)],
        grid_cell=64, grid_cx=640, grid_cy=330, grid_rx=760, grid_ry=560,
        stars=(84, 1917),
        sparkles=[(212, 132, 7.5, GOLD, 0.85), (1076, 168, 6.0, CYAN_BRIGHT, 0.8), (158, 546, 5.5, CYAN_BRIGHT, 0.7),
                  (1128, 588, 5.0, GOLD, 0.7), (336, 70, 3.6, CYAN_BRIGHT, 0.65), (968, 62, 3.8, VIOLET, 0.6),
                  (1196, 332, 3.4, CYAN_BRIGHT, 0.55), (92, 372, 3.4, CYAN_BRIGHT, 0.5), (1042, 300, 2.8, GOLD, 0.6)],
    )
    art = art_group(640, 424, 0.80, "art")
    rule = (
        f'<line x1="404" y1="663" x2="1400" y2="663" stroke="none"/>'
        f'<rect x="380" y="662" width="200" height="1.5" fill="url(#art-fade-h)"/>'
        f'<rect x="700" y="662" width="200" height="1.5" fill="url(#art-fade-h)"/>'
        f'<path d="{star_path(640, 662.7, 5.6)}" fill="{GOLD}"/>'
    )
    return f"""<svg class="backdrop" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}" role="img" aria-label="Moebius: First Expedition boot splash">
  <defs>
{art_defs("art")}
{bg}
  </defs>
{art}
  {rule}
</svg>"""


def build_splash_html(icon_svg: str = "") -> str:
    return (
        "<!doctype html>\n<html lang=\"en\"><head><meta charset=\"utf-8\">\n"
        "<title>Moebius: First Expedition — boot splash 1280x720</title>\n"
        f"<style>{CSS_COMMON}{SPLASH_CSS}</style></head>\n<body>\n<div class=\"stage\">\n"
        f"{build_splash_svg()}\n"
        "<div class=\"wordmark\"><span class=\"line\" data-name=\"wordmark\" data-fit=\"140,440,1140,562\" data-font=\"display\">MOEBIUS<span class=\"colon\">:</span></span></div>\n"
        "<div class=\"subtitle\"><span class=\"line\" data-name=\"subtitle\" data-fit=\"140,560,1140,608\" data-font=\"subtitle\">FIRST EXPEDITION</span></div>\n"
        "<div class=\"tagline\"><span class=\"line\" data-name=\"tagline\" data-fit=\"140,614,1140,658\" data-font=\"display\">Every recruit is unique. Every loss is permanent.</span></div>\n"
        "<div class=\"footer\"><span class=\"line\" data-name=\"footer\" data-fit=\"140,668,1140,704\" data-font=\"mono\">PROTOTYPE 0.1&nbsp;&nbsp;·&nbsp;&nbsp;GODOT 4.8&nbsp;&nbsp;·&nbsp;&nbsp;THREE-TERRACE CITADEL</span></div>\n"
        "</div>\n</body></html>\n"
    )


# ---------------------------------------------------------------------------
# Share card 1200 x 630
# ---------------------------------------------------------------------------
SHARE_W, SHARE_H = 1200, 630

SHARE_CSS = """
.stage{width:1200px;height:630px;}
.eyebrow{position:absolute;left:96px;top:74px;font-family:var(--font-mono);font-weight:700;font-size:15px;line-height:22px;letter-spacing:.2em;color:var(--cyan);white-space:nowrap;}
.wordmark{position:absolute;left:64px;top:106px;font-family:var(--font-display);font-weight:800;font-size:118px;line-height:1;letter-spacing:.028em;color:var(--ice);white-space:nowrap;}
.wordmark .colon{color:var(--cyan);}
.subtitle{position:absolute;left:68px;top:240px;font-family:var(--font-display);font-weight:700;font-size:43px;line-height:1.05;letter-spacing:.225em;color:var(--cyan);white-space:nowrap;}
.tagline{position:absolute;left:68px;top:330px;font-family:var(--font-display);font-weight:700;font-size:30px;line-height:1.42;letter-spacing:.012em;color:#DCE7F3;white-space:nowrap;}
.tagline .c-cyan{color:var(--cyan);}
.tagline .c-crimson{color:var(--crimson);}
.chips{position:absolute;left:68px;top:440px;display:flex;gap:11px;}
.chip{display:flex;align-items:center;gap:9px;height:34px;padding:0 15px 0 13px;border-radius:17px;background:var(--panel);border:1.5px solid var(--line);font-family:var(--font-mono);font-weight:700;font-size:12.5px;line-height:1;letter-spacing:.1em;color:#C6D4E4;white-space:nowrap;}
.chip .dot{width:7px;height:7px;border-radius:50%;flex:none;background:var(--cyan);}
.chip .dot.crimson{background:var(--crimson);}
.chip .dot.gold{background:var(--gold);}
"""


def build_share_svg() -> str:
    w, h = SHARE_W, SHARE_H
    bg = backdrop(
        w, h,
        glow=[(934, 292, 470, CYAN, 0.22), (930, 108, 180, GOLD, 0.12)],
        grid_cell=56, grid_cx=720, grid_cy=290, grid_rx=760, grid_ry=470,
        stars=(58, 1200),
        sparkles=[(700, 70, 4.2, CYAN_BRIGHT, 0.7), (1150, 64, 5.2, GOLD, 0.8), (726, 452, 3.4, VIOLET, 0.65),
                  (1142, 452, 3.8, CYAN_BRIGHT, 0.6), (856, 62, 3.2, CYAN_BRIGHT, 0.6), (1086, 84, 2.8, GOLD, 0.6)],
    )
    art = art_group(934, 468, 0.86, "art")
    # left column accents
    accent = (
        f'<path d="{star_path(77, 85, 8.2)}" fill="{GOLD}"/>'
        f'<rect x="68" y="302" width="54" height="3" rx="1.5" fill="{CYAN}"/>'
        f'<line x1="136" y1="303.5" x2="660" y2="303.5" stroke="{HAIRLINE}" stroke-width="1.5"/>'
        f'<rect x="668" y="301.5" width="4" height="4" rx="1" fill="{GOLD}" transform="rotate(45 670 303.5)"/>'
    )
    # card frame with cyan corner brackets
    frame = (
        f'<rect x="20" y="20" width="1160" height="590" rx="24" fill="none" stroke="{HAIRLINE}" stroke-width="1.5"/>'
        f'<path d="M 20 62 L 20 44 Q 20 20 44 20 L 62 20" fill="none" stroke="{CYAN}" stroke-width="2.6" stroke-linecap="round"/>'
        f'<path d="M 1180 568 L 1180 586 Q 1180 610 1156 610 L 1138 610" fill="none" stroke="{CYAN}" stroke-width="2.6" stroke-linecap="round"/>'
    )
    # palette tokens strip
    tok = []
    tok.append(f'<line x1="68" y1="504" x2="1132" y2="504" stroke="{HAIRLINE}" stroke-width="1.2" opacity="0.9"/>')
    col_w = 133.0
    for i, (_key, name, hexv, _use) in enumerate(TOKENS):
        x = 68.0 + i * col_w
        edge = "#3A4B63" if hexv.lower() in (OBSIDIAN.lower(), PANEL.lower(), HAIRLINE.lower()) else "none"
        tok.append(f'<rect x="{num(x)}" y="522" width="121" height="16" rx="5" fill="{hexv}" stroke="{edge}" stroke-width="1.2"/>')
        tok.append(
            f'<text x="{num(x)}" y="559" font-family="\'DejaVu Sans Mono\',\'Noto Sans Mono\',\'Liberation Mono\',monospace" '
            f'font-weight="700" font-size="10" letter-spacing="0.8" fill="#8FA2B8">{name}</text>'
        )
        tok.append(
            f'<text x="{num(x)}" y="580" font-family="\'DejaVu Sans Mono\',\'Noto Sans Mono\',\'Liberation Mono\',monospace" '
            f'font-weight="700" font-size="13.5" letter-spacing="0.4" fill="#DCE7F3">{hexv}</text>'
        )
    tokens = "\n  ".join(tok)
    return f"""<svg class="backdrop" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}" role="img" aria-label="Moebius: First Expedition share card">
  <defs>
{art_defs("art")}
{bg}
  </defs>
  {frame}
{art}
  {accent}
  {tokens}
</svg>"""


def build_share_html() -> str:
    return (
        "<!doctype html>\n<html lang=\"en\"><head><meta charset=\"utf-8\">\n"
        "<title>Moebius: First Expedition — share card 1200x630</title>\n"
        f"<style>{CSS_COMMON}{SHARE_CSS}</style></head>\n<body>\n<div class=\"stage\">\n"
        f"{build_share_svg()}\n"
        "<div class=\"eyebrow\" data-name=\"eyebrow\" data-fit=\"90,66,700,104\" data-font=\"mono\">MASTER-POV COLONY AUTOBATTLER</div>\n"
        "<div class=\"wordmark\" data-name=\"wordmark\" data-fit=\"56,96,706,234\" data-font=\"display\">MOEBIUS<span class=\"colon\">:</span></div>\n"
        "<div class=\"subtitle\" data-name=\"subtitle\" data-fit=\"60,232,706,296\" data-font=\"subtitle\">FIRST EXPEDITION</div>\n"
        "<div class=\"tagline\" data-name=\"tagline\" data-fit=\"60,322,706,428\">Every recruit is <span class=\"c-cyan\">unique.</span><br>Every loss is <span class=\"c-crimson\">permanent.</span></div>\n"
        "<div class=\"chips\" data-name=\"chips\" data-fit=\"60,430,706,486\">"
        "<div class=\"chip\"><span class=\"dot\"></span>ZERO CLONES</div>"
        "<div class=\"chip\"><span class=\"dot crimson\"></span>PERMADEATH</div>"
        "<div class=\"chip\"><span class=\"dot gold\"></span>1:3 DILATION</div>"
        "</div>\n"
        "</div>\n</body></html>\n"
    )


# ---------------------------------------------------------------------------
# Playwright render driver (written to a temp dir, resolved against repo root)
# ---------------------------------------------------------------------------
RENDER_JS = r"""
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const manifest = JSON.parse(readFileSync(process.argv[2], 'utf8'));
const require = createRequire(path.join(manifest.repoRoot, 'package.json'));
let chromium;
try {
  ({ chromium } = require('playwright'));
} catch (err) {
  console.error('PLAYWRIGHT_MISSING: ' + err.message);
  process.exit(2);
}

const browser = await chromium.launch({
  args: ['--force-color-profile=srgb', '--font-render-hinting=none', '--disable-lcd-text'],
});
const report = { browser: browser.version(), jobs: [], ok: true };

for (const job of manifest.jobs) {
  const ctx = await browser.newContext({
    viewport: { width: job.width, height: job.height },
    deviceScaleFactor: 1,
    colorScheme: 'dark',
  });
  const page = await ctx.newPage();
  const consoleErrors = [];
  page.on('pageerror', (e) => consoleErrors.push(String(e)));
  await page.goto(pathToFileURL(job.html).href, { waitUntil: 'load' });
  await page.evaluate(() => document.fonts.ready);

  const diag = await page.evaluate(() => {
    const issues = [];
    const boxes = [];
    for (const el of document.querySelectorAll('[data-fit]')) {
      const r = el.getBoundingClientRect();
      const [x0, y0, x1, y1] = el.getAttribute('data-fit').split(',').map(Number);
      const b = {
        name: el.getAttribute('data-name') || el.textContent.trim().slice(0, 20),
        x: +r.left.toFixed(1), y: +r.top.toFixed(1), r: +r.right.toFixed(1), b: +r.bottom.toFixed(1),
      };
      boxes.push(b);
      if (r.left < x0 - 0.75 || r.top < y0 - 0.75 || r.right > x1 + 0.75 || r.bottom > y1 + 0.75) {
        issues.push(`fit:${b.name} rect(${b.x},${b.y},${b.r},${b.b}) outside [${x0},${y0},${x1},${y1}]`);
      }
    }
    const de = document.documentElement;
    if (de.scrollWidth > window.innerWidth + 1 || de.scrollHeight > window.innerHeight + 1) {
      issues.push(`overflow: scroll ${de.scrollWidth}x${de.scrollHeight} vs viewport ${window.innerWidth}x${window.innerHeight}`);
    }
    return { issues, boxes };
  });

  // Best-effort: ask Chromium which platform fonts actually rendered the key text nodes.
  const platformFonts = [];
  try {
    const cdp = await ctx.newCDPSession(page);
    await cdp.send('DOM.enable');
    await cdp.send('CSS.enable');
    const doc = await cdp.send('DOM.getDocument', { depth: 0 });
    for (const sel of ['[data-font="display"]', '[data-font="subtitle"]', '[data-font="mono"]']) {
      const { nodeId } = await cdp.send('DOM.querySelector', { nodeId: doc.root.nodeId, selector: sel });
      if (!nodeId) continue;
      const res = await cdp.send('CSS.getPlatformFontsForNode', { nodeId });
      for (const f of res.fonts || []) platformFonts.push(`${sel.match(/"(.+)"/)[1]}: ${f.familyName} (${f.glyphCount} glyphs)`);
    }
  } catch (err) {
    platformFonts.push('cdp-unavailable: ' + err.message);
  }

  if (consoleErrors.length) diag.issues.push('pageerror: ' + consoleErrors.join('; '));
  await page.screenshot({
    path: job.out,
    type: 'png',
    clip: { x: 0, y: 0, width: job.width, height: job.height },
    omitBackground: !!job.omitBackground,
    animations: 'disabled',
    caret: 'hide',
    scale: 'css',
  });
  if (diag.issues.length) report.ok = false;
  report.jobs.push({ name: job.name, out: job.out, width: job.width, height: job.height, omitBackground: !!job.omitBackground,
    issues: diag.issues, boxes: diag.boxes, platformFonts: [...new Set(platformFonts)] });
  await ctx.close();
}
await browser.close();
console.log(JSON.stringify(report));
"""


# ---------------------------------------------------------------------------
# Verification helpers (stdlib only)
# ---------------------------------------------------------------------------
def png_info(path: Path) -> dict:
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG file")
    if data[12:16] != b"IHDR":
        raise ValueError("PNG does not start with IHDR")
    w, h, depth, ctype = struct.unpack(">IIBB", data[16:26])
    return {
        "width": w, "height": h, "bit_depth": depth, "color_type": ctype,
        "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(),
    }


def decode_png(path: Path):
    """Minimal PNG decoder (8-bit RGB/RGBA, non-interlaced) -> (w, h, channels, rows)."""
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG file")
    pos, idat, w, h, depth, ctype = 8, bytearray(), None, None, None, None
    while pos < len(data):
        ln = int.from_bytes(data[pos:pos + 4], "big")
        typ = data[pos + 4:pos + 8]
        chunk = data[pos + 8:pos + 8 + ln]
        pos += 12 + ln
        if typ == b"IHDR":
            w, h, depth, ctype, _comp, _filt, interlace = struct.unpack(">IIBBBBB", chunk)
            if depth != 8 or ctype not in (2, 6) or interlace != 0:
                raise ValueError(f"unsupported PNG format (depth={depth}, color_type={ctype}, interlace={interlace})")
        elif typ == b"IDAT":
            idat += chunk
        elif typ == b"IEND":
            break
    bpp = 4 if ctype == 6 else 3
    stride = w * bpp
    raw = zlib.decompress(bytes(idat))
    rows, prev, p = [], bytearray(stride), 0
    for _y in range(h):
        ft = raw[p]
        p += 1
        line = bytearray(raw[p:p + stride])
        p += stride
        if ft == 1:
            for i in range(bpp, stride):
                line[i] = (line[i] + line[i - bpp]) & 255
        elif ft == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 255
        elif ft == 3:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                line[i] = (line[i] + ((a + prev[i]) >> 1)) & 255
        elif ft == 4:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                b = prev[i]
                c = prev[i - bpp] if i >= bpp else 0
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 255
        elif ft != 0:
            raise ValueError(f"unknown PNG filter {ft}")
        rows.append(line)
        prev = line
    return w, h, bpp, rows


def pixel(w, h, bpp, rows, x, y):
    r = rows[y]
    if bpp == 4:
        return (r[x * 4], r[x * 4 + 1], r[x * 4 + 2], r[x * 4 + 3])
    return (r[x * 3], r[x * 3 + 1], r[x * 3 + 2], 255)


def hexrgb(rgb) -> str:
    return "#{:02X}{:02X}{:02X}".format(*rgb[:3])


def verify(out_dir: Path, verbose: bool = True) -> bool:
    ok = True
    passed = 0
    total = 0

    def line(status: str, name: str, msg: str):
        if verbose:
            print(f"[{status}] {name:<24} {msg}")

    # --- icon.svg -----------------------------------------------------------
    total += 1
    svg_path = out_dir / "icon.svg"
    try:
        text = svg_path.read_text(encoding="utf-8")
        root = ET.fromstring(text)
        tag_ok = root.tag == "{http://www.w3.org/2000/svg}svg"
        vb = root.attrib.get("viewBox", "")
        if not tag_ok or vb.split() != ICON_VIEWBOX.split():
            raise ValueError(f"root={root.tag} viewBox='{vb}'")
        if not list(root.iter("{http://www.w3.org/2000/svg}path")):
            raise ValueError("no <path> elements")
        passed += 1
        line("PASS", "icon.svg", f"XML parses, root svg, viewBox=\"{vb}\", {len(text)} bytes")
    except Exception as exc:  # noqa: BLE001
        ok = False
        line("FAIL", "icon.svg", str(exc))

    # --- PNGs ---------------------------------------------------------------
    for name, (ew, eh) in EXPECTED_PNG.items():
        total += 1
        path = out_dir / name
        try:
            info = png_info(path)
            if (info["width"], info["height"]) != (ew, eh):
                raise ValueError(f"got {info['width']}x{info['height']}, expected {ew}x{eh}")
            ctype = {2: "RGB", 6: "RGBA"}.get(info["color_type"], str(info["color_type"]))
            passed += 1
            line("PASS", name, f"{info['width']}x{info['height']} {ctype} depth={info['bit_depth']} {info['bytes']} bytes sha256={info['sha256'][:16]}")
        except Exception as exc:  # noqa: BLE001
            ok = False
            line("FAIL", name, str(exc))

    # --- pixel-level guarantees --------------------------------------------
    for name in ("icon_192.png", "icon_512.png"):
        total += 1
        path = out_dir / name
        try:
            w, h, bpp, rows = decode_png(path)
            if bpp != 4:
                raise ValueError("icon must be RGBA")
            c_alpha = pixel(w, h, bpp, rows, 0, 0)[3]
            mid = pixel(w, h, bpp, rows, w // 2, h // 2)
            plate = pixel(w, h, bpp, rows, int(w * 0.08), h // 2)
            opaque = all(rows[y][x * 4 + 3] == 255 for y in range(h // 2 - 10, h // 2 + 10) for x in range(w // 2 - 10, w // 2 + 10))
            if c_alpha != 0:
                raise ValueError(f"corner alpha={c_alpha}, expected 0 (transparent rounded corner)")
            if mid[3] != 255 or plate[3] != 255:
                raise ValueError(f"plate alpha not opaque (centre={mid}, plate={plate})")
            if not opaque:
                raise ValueError("centre block is not fully opaque")
            passed += 1
            line("PASS", name + " alpha", f"corner alpha=0, plate alpha=255, centre px={hexrgb(mid)} a={mid[3]}")
        except Exception as exc:  # noqa: BLE001
            ok = False
            line("FAIL", name + " alpha", str(exc))

    for name in ("splash_1280x720.png", "share_card_1200x630.png"):
        total += 1
        path = out_dir / name
        try:
            w, h, bpp, rows = decode_png(path)
            # every pixel opaque?
            if bpp == 4:
                alphas = {rows[y][x * 4 + 3] for y in range(0, h, 3) for x in range(0, w, 3)}
            else:
                alphas = {255}
            if alphas != {255}:
                raise ValueError(f"non-opaque pixels present: alpha set {sorted(alphas)[:6]}")
            corner = pixel(w, h, bpp, rows, 6, 6)
            passed += 1
            line("PASS", name + " opaque", f"all sampled pixels alpha=255, corner px={hexrgb(corner)}")
        except Exception as exc:  # noqa: BLE001
            ok = False
            line("FAIL", name + " opaque", str(exc))

    if verbose:
        print(f"BRAND CHECK: {passed}/{total} passed" + ("" if ok else " — FAILED"))
    return ok


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
def render_all(out_dir: Path, keep_temp: bool) -> bool:
    out_dir.mkdir(parents=True, exist_ok=True)
    node = shutil.which("node")
    if not node:
        print("ERROR: node not found on PATH (needed to drive Playwright Chromium).", file=sys.stderr)
        return False

    icon_svg = build_icon_svg()
    (out_dir / "icon.svg").write_text(icon_svg, encoding="utf-8")

    tmp_root = Path("/tmp/opencode") if Path("/tmp/opencode").is_dir() else None
    tmp = Path(tempfile.mkdtemp(prefix="moebius-brand-", dir=str(tmp_root) if tmp_root else None))
    try:
        pages = {
            "icon_192": (icon_html(icon_svg), 192, 192, True),
            "icon_512": (icon_html(icon_svg), 512, 512, True),
            "splash_1280x720": (build_splash_html(), SPLASH_W, SPLASH_H, False),
            "share_card_1200x630": (build_share_html(), SHARE_W, SHARE_H, False),
        }
        jobs = []
        for name, (html, w, h, transparent) in pages.items():
            html_path = tmp / f"{name}.html"
            html_path.write_text(html, encoding="utf-8")
            jobs.append({
                "name": name, "html": str(html_path), "out": str(out_dir / f"{name}.png"),
                "width": w, "height": h, "omitBackground": transparent,
            })
        script_path = tmp / "render.mjs"
        script_path.write_text(RENDER_JS, encoding="utf-8")
        manifest_path = tmp / "manifest.json"
        manifest_path.write_text(json.dumps({"repoRoot": str(REPO_ROOT), "jobs": jobs}, indent=1), encoding="utf-8")

        proc = subprocess.run([node, str(script_path), str(manifest_path)], cwd=str(REPO_ROOT),
                              capture_output=True, text=True, timeout=240)
        if proc.returncode != 0:
            print("ERROR: Chromium render failed (exit %d)." % proc.returncode, file=sys.stderr)
            print((proc.stderr or "").strip()[-2000:], file=sys.stderr)
            if proc.stdout:
                print(proc.stdout.strip()[-2000:], file=sys.stderr)
            return False
        try:
            report = json.loads(proc.stdout.strip().splitlines()[-1])
        except Exception as exc:  # noqa: BLE001
            print("ERROR: could not parse render report: %s" % exc, file=sys.stderr)
            print(proc.stdout[-2000:], file=sys.stderr)
            return False

        print(f"Chromium {report.get('browser', '?')} (Playwright, deviceScaleFactor=1, sRGB):")
        ok = bool(report.get("ok"))
        for job in report["jobs"]:
            fonts = ", ".join(job.get("platformFonts") or []) or "n/a"
            print(f"  rendered {job['name']}.png  {job['width']}x{job['height']}  fonts: {fonts}")
            for b in job.get("boxes", []):
                print(f"    text '{b['name']}': x={b['x']}..{b['r']} y={b['y']}..{b['b']}")
            for issue in job.get("issues", []):
                print(f"    LAYOUT ISSUE: {issue}")
        if not ok:
            print("ERROR: layout checks failed; see issues above.", file=sys.stderr)
            return False
        return True
    finally:
        if keep_temp:
            print(f"temp files kept in {tmp}")
        else:
            shutil.rmtree(tmp, ignore_errors=True)


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="Generate and verify Moebius: First Expedition brand assets.")
    ap.add_argument("--out-dir", default=str(DEFAULT_OUT_DIR), help="output directory (default: godot/assets/brand)")
    ap.add_argument("--check", action="store_true", help="verify existing outputs only; do not render")
    ap.add_argument("--keep-temp", action="store_true", help="keep generated HTML/render script in the temp dir")
    args = ap.parse_args(argv)
    out_dir = Path(args.out_dir).resolve()

    if not args.check:
        if not render_all(out_dir, args.keep_temp):
            return 1
    elif not out_dir.exists():
        print(f"ERROR: output directory does not exist: {out_dir}", file=sys.stderr)
        return 1

    ok = verify(out_dir)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
