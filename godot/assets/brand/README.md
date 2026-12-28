# Brand assets — `godot/assets/brand/`

Original identity for **MOEBIUS: FIRST EXPEDITION**: a cyan Moebius band looping
around a three-terrace ice-white tower crowned by a single Starlight Gold star, on the
Obsidian Slate `#0E1218` plate. One vector master, four raster deliverables, no
third-party artwork or fonts bundled.

The full brand guide (palette, typography, usage rules, `project.godot` wiring) lives in
[`godot/docs/BRAND.md`](../../docs/BRAND.md).

## Inventory

| File | Dimensions | Format | Purpose |
| --- | --- | --- | --- |
| `icon.svg` | `64 × 64` viewBox (scalable) | SVG 1.1, XML, 4.2 KB | Hand-authored vector master of the mark: rounded `#0E1218` plate, Moebius band (front + back face), three-terrace tower, single star. Legible at 16 px. |
| `icon_192.png` | `192 × 192` | RGBA PNG, 8-bit, transparent rounded corners | Launcher / small app icon (`launcher_icons/main_192x192`). |
| `icon_512.png` | `512 × 512` | RGBA PNG, 8-bit, transparent rounded corners | Master raster icon: `application/config/icon`, store listing, any UI use ≥ 48 px. |
| `splash_1280x720.png` | `1280 × 720` | RGB PNG, 8-bit, opaque | Godot boot splash: mark + `MOEBIUS: FIRST EXPEDITION` wordmark + tagline. Matches the `1280 × 720` project viewport. |
| `share_card_1200x630.png` | `1200 × 630` | RGB PNG, 8-bit, opaque | Social share card: wordmark, tagline (“Every recruit is unique. Every loss is permanent.”), three-terrace citadel silhouette inside the Moebius loop, and the eight palette tokens with hex codes. |

Generated sidecars (`*.import`, `res://.godot/imported/*.ctex`) are Godot's, not hand-made —
they appear the first time `godot --headless --import` runs and should be committed with the
project like any other imported asset.

## Regenerate

From the repository root:

```bash
# Rewrite icon.svg + all four PNGs with Playwright Chromium, then verify everything
python3 godot/tools/assets/gen_brand.py

# Verify the files already on disk only (no browser launched)
python3 godot/tools/assets/gen_brand.py --check

# Optional: write to another directory (e.g. a scratch preview)
python3 godot/tools/assets/gen_brand.py --out-dir /tmp/opencode/brand-preview
```

`--keep-temp` leaves the generated HTML pages and the render driver under
`/tmp/opencode/moebius-brand-*` for debugging.

### Requirements

- Python 3 (standard library only — no pip packages).
- Node with the repository's existing `node_modules/playwright` and Playwright's Chromium
  (headless shell). Chromium 160 was used for the current files. No `npm install` needed.
- Fonts installed for the rasterizer: **Open Sans Condensed** (weights 700/800) for display
  text and **DejaVu Sans Mono** (weight 700) for telemetry labels. Fallbacks are declared in
  the pages (`Open Sans`, `DejaVu Sans Condensed`, `Noto Sans Mono`, `Liberation Mono`,
  generic `sans-serif` / `monospace`). The script measures every text box in the browser and
  exits non-zero if copy does not fit, so a missing font cannot silently clip the card.

### How it is rasterized

1. `gen_brand.py` writes `icon.svg` from the authored 64×64 vector markup
   (`build_icon_svg()`), then builds three HTML documents around inline SVG artwork:
   two transparent icon wrappers and the 1280×720 / 1200×630 compositions (SVG backdrop,
   citadel illustration and palette strip + positioned HTML text).
2. A temporary Node script drives Playwright Chromium once, one page at a time:
   viewport = exact output size, `deviceScaleFactor: 1`, `--force-color-profile=srgb`,
   `--font-render-hinting=none`, `colorScheme: dark`; icons are screenshotted with
   `omitBackground: true` so the rounded plate corners stay transparent.
3. In the same pass it records text bounding boxes (`data-fit` guards), font families
   reported by Chromium (`CSS.getPlatformFontsForNode`) and any layout issues.
4. Python then verifies with stdlib only: `icon.svg` parses as XML (`ElementTree`) with root
   `<svg>` and `viewBox="0 0 64 64"`; every PNG has the exact expected size; icon pixels are
   decoded to confirm alpha `0` in the corners and `255` on the plate and centre; splash and
   share card are fully opaque. Output is `[PASS]`/`[FAIL]` lines plus
   `BRAND CHECK: n/n passed`; exit code `0` only when all checks pass.

### Determinism

No network access, no timestamps, fixed starfield seeds (`1917` for the splash, `1200` for
the share card). Two consecutive runs produced byte-identical files. Do not edit the PNGs or
`icon.svg` by hand — change `gen_brand.py` and re-run so the vector master and rasters stay
in sync.

### Last verified output (2026-12-28, Chromium 160.0.8195.19, headless)

```text
[PASS] icon.svg                 XML parses, root svg, viewBox="0 0 64 64", 4251 bytes
[PASS] icon_192.png             192x192 RGBA depth=8 30780 bytes sha256=642204bb9acd9813
[PASS] icon_512.png             512x512 RGBA depth=8 139757 bytes sha256=7b73ca3d9d905bd0
[PASS] splash_1280x720.png      1280x720 RGB depth=8 119862 bytes sha256=ad1a6a0cd6d8f40f
[PASS] share_card_1200x630.png  1200x630 RGB depth=8 159279 bytes sha256=4ffd2d07b5d09ca9
[PASS] icon_192.png alpha       corner alpha=0, plate alpha=255, centre px=#9298A0 a=255
[PASS] icon_512.png alpha       corner alpha=0, plate alpha=255, centre px=#E8F0F9 a=255
[PASS] splash_1280x720.png opaque all sampled pixels alpha=255, corner px=#0E1218
[PASS] share_card_1200x630.png opaque all sampled pixels alpha=255, corner px=#0E1218
BRAND CHECK: 9/9 passed
```

SHA-256 values in this table change whenever `gen_brand.py` changes; regenerate and re-run
`--check` after any edit.

### Related files (not in this directory)

- `godot/tools/assets/gen_brand.py` — the generator and verifier described above.
- `godot/docs/BRAND.md` — palette tokens, typography, usage rules, wiring instructions.

### Out of scope / follow-ups

- No Android adaptive-icon set (`432 × 432` foreground/background); `icon_192.png` covers the
  legacy `main_192x192` slot.
- No 16 px PNG or `.ico`; browsers downscale `icon.svg` directly.
- The web prototype's own share image (`public/og.jpg`, `public/favicon.svg`) is owned by the
  web side and was not touched.
- Fonts are not bundled; the PNGs bake the glyphs, and the generator uses the system fonts
  listed above.
