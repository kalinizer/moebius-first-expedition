# BRAND — Moebius: First Expedition

Brand identity reference for the Godot 4.8 project and everything derived from it. It
follows the visual grammar of the GDD (`attachments/Pasted text.txt`, Part XVII §1, “The
Moebius Client”): dark obsidian slate, hairline structure, and a semantic telemetry palette
where each accent colour means one thing.

- **Product name:** `Moebius: First Expedition` in prose; `MOEBIUS: FIRST EXPEDITION` as the wordmark.
- **Descriptor:** Master-POV colony autobattler.
- **Tagline:** “Every recruit is unique. Every loss is permanent.”
- **Assets:** `godot/assets/brand/` ([inventory + regeneration](../assets/brand/README.md)).
- **Generator:** `godot/tools/assets/gen_brand.py` (stdlib Python + repo-root Playwright Chromium).

---

## 1. The mark

The icon is one idea in three parts, read top to bottom:

1. **The Moebius band** — a cyan loop with one half-twist. The bright front face
   (`#38BDF8` gradient) overlaps a darker back face (`#1B86C4`), so the band reads as a
   twisted ribbon rather than a plain ring. It stands for the endless expedition and the
   Tower’s loop.
2. **The three-terrace tower** — an ice-white stepped silhouette inside the loop: wide
   Lower Courtyard base, Middle Terrace, narrow High Keep, tapering to a spire. The three
   steps are the citadel; the spire rises through the band.
3. **One star** — a single Starlight Gold four-point sparkle (`#FBBF24`) resting on the top
   of the band, where the spire meets it. One star, never a constellation: the one unique
   recruit you pull.

All of it sits on the rounded **Obsidian Slate plate** (`#0E1218`) with a `#2B3544` hairline
rim. The mark is drawn on a 64-unit grid and is checked at 16 px: the gold sparkle, cyan
loop and white tower remain distinguishable.

In larger artwork (splash, share card) the same band becomes a tilted elliptical orbit
behind the citadel, with a richer front elevation: cyan-lit terrace edges, a cyan
Summoning Plaza portal, emerald / gold / violet / cyan windows and staircases on the
terrace shoulders.

The vector master is `godot/assets/brand/icon.svg`: self-contained, no external references,
no scripts or CSS. Its glow filters are decorative (safe to ignore in simpler rasterizers),
and the star’s dark rim is a separate shape rather than a `paint-order` dependency.

---

## 2. Palette tokens

Eight tokens, identical to GDD Part XVII §1. Do not invent competing accent colours.

| Token | Hex | RGB | RGB 0–1 (for Godot `Color`) | Semantic use (GDD) |
| --- | --- | --- | --- | --- |
| **Obsidian Slate** `obsidian` | `#0E1218` | 14, 18, 24 | 0.0549, 0.0706, 0.0941 | Base canvas, plate, boot splash background, default clear colour. |
| **Elevated Panel** `panel` | `#161C26` | 22, 28, 38 | 0.0863, 0.1098, 0.1490 | Cards, chips, pills, raised surfaces. |
| **Hairline** `hairline` | `#2B3544` | 43, 53, 68 | 0.1686, 0.2078, 0.2667 | 1 px borders, dividers, structure lines. |
| **Moebius Cyan** `cyan` | `#38BDF8` | 56, 189, 248 | 0.2196, 0.7412, 0.9725 | Command Energy (CE), telemetry feeds, waypoints, Iselle’s holographic frame, the Moebius band, the wordmark colon, the “FIRST EXPEDITION” line. |
| **Starlight Gold** `gold` | `#FBBF24` | 251, 191, 36 | 0.9843, 0.7490, 0.1412 | Star ratings 1★–7★, Gems, mid-combat Skill Fusion and Exceed breakthroughs, awakened Engraving runes, the single star in the mark. |
| **Vanguard Emerald** `emerald` | `#34D399` | 52, 211, 153 | 0.2039, 0.8275, 0.6000 | Healthy vitals, high loyalty, successful Promotion Chamber unsealings, active extraction portals. |
| **Crimson Alert** `crimson` | `#F43F5E` | 244, 63, 94 | 0.9569, 0.2471, 0.3686 | Critical HP (< 15%), Stress ≥ 90 edge pulses, explicit refusal tags (`[Panicked]`), permadeath erasure logs, the word “permanent.” in the tagline. |
| **Void Violet** `violet` | `#A78BFA` | 167, 139, 250 | 0.6549, 0.5451, 0.9804 | Synthesis Memory Bleed, Sanity erosion, Self-Aware Anomaly appraisal reticles, Crack of Time & Space rift incursions. |

### Derived artwork tints (brand art only — not new semantic tokens)

| Name | Hex | Where it appears |
| --- | --- | --- |
| Ice | `#EEF5FC` | Wordmark, headline text, tower highlight. |
| Mist | `#9FB2C8` | Secondary copy on dark surfaces (splash tagline); never for primary labels. |
| Copy Tint | `#DCE7F3` | Tagline body text on the share card (between Ice and Mist). |
| Cyan Bright | `#D2F1FF` | Specular highlight along the Moebius band. |
| Cyan Deep | `#1B86C4` | Back face of the Moebius band. Still “the band”, not a state colour. |
| Cyan Ink | `#22A7E6` | Dark end of the cyan gradient. |
| Muted Slate | `#6F8299` | Footer / fine print on obsidian. |
| Step Slate | `#2E3D54` | Staircase fill in the citadel illustration. |
| Edge Slate | `#3A4B63` | Window frames and outlines for dark swatches. |
| Gold Light / Gold Deep | `#FFE9A6` / `#F59E0B` | Ends of the gold gradient inside the star only. |

Rules of thumb: cyan carries energy and telemetry, gold carries value and the single star,
emerald carries “alive and well”, crimson carries danger and irreversible loss, violet
carries the uncanny. If a new element is none of those, it is obsidian, panel, hairline or
ice/mist — not a new colour.

### GDScript constants

```gdscript
const BRAND := {
    "obsidian": Color("#0e1218"),
    "panel": Color("#161c26"),
    "hairline": Color("#2b3544"),
    "cyan": Color("#38bdf8"),
    "gold": Color("#fbbf24"),
    "emerald": Color("#34d399"),
    "crimson": Color("#f43f5e"),
    "violet": Color("#a78bfa"),
    "ice": Color("#eef5fc"),
    "mist": Color("#9fb2c8"),
}
```

`project.godot` already sets `boot_splash/bg_color` and
`environment/defaults/default_clear_color` to `Color(0.054902, 0.0705882, 0.0941176, 1)` —
that is exactly `#0E1218`.

---

## 3. Typography

### 3.1 Lockups as rendered in the PNGs

| Role | Family | Weight | Size (canvas) | Tracking | Colour |
| --- | --- | --- | --- | --- | --- |
| Wordmark `MOEBIUS:` | Open Sans Condensed | 800 | 104 px (splash), 118 px (share card) | +0.055 em / +0.028 em | Ice; the colon is Moebius Cyan |
| Subtitle `FIRST EXPEDITION` | Open Sans Condensed | 700 | 34 px (splash), 43 px (share card) | +0.40 em / +0.225 em | Moebius Cyan |
| Tagline | Open Sans Condensed | 600–700 | 22 px (splash), 30 px (share card) | +0.012–0.035 em | Mist on splash; `#DCE7F3` on the share card with “unique.” cyan and “permanent.” crimson |
| Eyebrow `MASTER-POV COLONY AUTOBATTLER` | DejaVu Sans Mono | 700 | 15 px | +0.20 em | Moebius Cyan |
| Footer / fine print | DejaVu Sans Mono | 700 | 11.5 px | +0.26 em | Muted Slate |
| Palette names / hex codes | DejaVu Sans Mono | 700 | 10 px / 13.5 px | +0.08 em / +0.03 em | `#8FA2B8` / `#DCE7F3` |

The PNGs bake these glyphs with the build machine’s system fonts, so they are safe to ship
without font files. Regenerating on another machine needs those two families installed;
otherwise Chromium falls back to the stack declared in `gen_brand.py` and the script fails
loudly if any line overflows its measured box.

### 3.2 Suggestions for in-engine UI

The GDD asks for “geometric condensed sans-serif” headers paired with monospaced tabular
numerals for timers, heart rates and CE counters. Good, openly licensed choices:

- **Display / headers / buttons:** *Barlow Condensed* (SemiBold / Bold) or *Open Sans
  Condensed* (Bold / ExtraBold, SIL OFL) — the latter is what the baked assets use.
- **Telemetry, timers, heart rate, CE, tables:** *JetBrains Mono* or *DejaVu Sans Mono*
  (Bold for labels, Regular for values), with tabular numerals so digits do not jitter.
- **Body copy (dossier bios, codex):** Open Sans / Noto Sans at 14 sp or larger; keep
  condensed faces for labels and headlines only.

Working scale at the 1280×720 base viewport: display 44–64 px, screen title 32–40 px,
section header 20–24 px, button 16–18 px, telemetry label 11–13 px, body 14–16 px. Touch
targets stay ≥ 48 dp regardless of type size.

### 3.3 Wordmark and copy rules

- The wordmark is always `MOEBIUS:` followed by `FIRST EXPEDITION` (colon mandatory, both
  lines uppercase, tracked wide). Do not set it as “Moebius: First Expedition” in the
  lockup, and do not spell it “Mobius” or “Möbius” in product copy.
- Keep the colon Moebius Cyan and `FIRST EXPEDITION` in Moebius Cyan; `MOEBIUS` is Ice.
- Tagline wording is fixed: **“Every recruit is unique. Every loss is permanent.”** It may
  run as one line (splash) or two balanced lines (share card). Only colour “unique.” cyan
  and “permanent.” crimson on dark brand surfaces; body copy prints it uncoloured.
- Voice: short, telemetry-flavoured, declarative. Uppercase for labels and system lines,
  sentence case for body. State permadeath and zero clones plainly; no exclamation marks,
  no hype adjectives. Use product nouns from the GDD: Master, recruit, citadel, terraces
  (Lower Courtyard, Middle Terrace, High Keep), Tower, Goblin Frontier, Summoning Plaza,
  Synthesis Chamber, Promotion Chamber, Memorial Archive, Command Energy, Iselle.

---

## 4. Asset inventory

| File | Size | Use |
| --- | --- | --- |
| `icon.svg` | 64 × 64 viewBox | Vector master (docs, re-rasterizing, optional `config/icon`). |
| `icon_192.png` | 192 × 192 RGBA | Launcher icon; small placements. |
| `icon_512.png` | 512 × 512 RGBA | Master raster: `application/config/icon`, store listing. |
| `splash_1280x720.png` | 1280 × 720 RGB | Boot splash image. |
| `share_card_1200x630.png` | 1200 × 630 RGB | Share card (Open Graph-sized). |

Icons have transparent rounded corners; splash and share card are fully opaque with
`#0E1218` at the edges. Details and SHA-256 hashes of the current files are in
`godot/assets/brand/README.md`. Never edit a PNG by hand: edit `gen_brand.py`, re-run, and
let the `.import` files refresh on the next Godot import.

### Layout specs

- **Splash 1280×720:** background gradient + masked 64 px blueprint grid + seeded starfield;
  mark centred at (640, 424) with scale 0.80 (star glow starts at y ≈ 62, plinth ends at
  y ≈ 433); wordmark ink y 468–544, subtitle y 573–596, tagline y 629–649, footer hairline
  with gold sparkle at y ≈ 663, footer ink y 677–685. All text ink is centred on x = 640.
- **Share card 1200×630:** 1.5 px `#2B3544` frame inset 20 px with rounded corner radius 24
  and two cyan corner brackets; left column x = 68–544 (eyebrow, wordmark, subtitle, rule,
  tagline, three chips); art centred at x = 934, base at y = 468, scale 0.86, bright extent
  x 751–1116, y 81–469; palette strip: divider y 504, eight columns of 133 px starting at
  x = 68, swatch 121 × 16 at y 522, name baseline 559, hex baseline 580.

---

## 5. Usage rules

**Clear space.** Keep at least 25 % of the icon’s height clear on every side (≈ 16 px around
a 64 px plate). The plate’s rounded corners are part of the mark — do not crop to a circle,
square them off, or place other elements inside the plate.

**Minimum sizes.** `icon.svg` / icon PNGs: 16 px absolute minimum (favicon, window title
bar); 32 px for launcher badges; 48 px and up preferred. Below 24 px use the icon alone — no
wordmark beside it. Splash art is composed for 1280×720; share card for 1200×630. Do not
re-crop the share card to other aspect ratios; recompose in `gen_brand.py` instead.

**Backgrounds.** Obsidian Slate `#0E1218` is the canonical ground; the card/splash
gradients stay within a few values of it. Elevated Panel `#161C26` is acceptable behind the
icon. Never place the mark or wordmark on white, light grey, photography, or a saturated
field; never flatten the icon onto a different plate colour.

**Do**

- Use `icon.svg` or the PNGs unmodified, scaled uniformly.
- Keep the three semantic anchors of the mark: cyan band, ice-white three-tier tower, one
  Starlight Gold star. Use the logo at ≥ 96 px wide when the wordmark is included.
- Use the palette tokens for their meanings so players can read the HUD at a glance.
- Keep typography flush and calm: left-aligned text columns on the share card, centred
  symmetry on the splash, generous dark space (the GDD asks for ≥ 75 % of the mobile
  viewport to remain unobstructed by chrome).
- Keep the descriptor and tagline in English exactly as written until localisation work
  creates translated lockups.

**Don’t**

- Don’t recolour the band, tower or star, add extra stars/sparkles, add gems, faces,
  mascots, wings, or gradients from outside the table above.
- Don’t rotate the star, replace the loop with a plain ring or an “∞” symbol, or redraw
  the tower with fewer/more than three terraces.
- Don’t stretch or squash the mark, add drop shadows, bevels, outlines or outer glows
  beyond those already drawn in `icon.svg`.
- Don’t use crimson for ordinary decoration, violet for success states, gold for generic
  highlights, or emerald for warnings — those inversions break the HUD language.
- Don’t set the tagline in all caps, add exclamation marks, or reword “unique”/“permanent”.
- Don’t put small text over the illustration, and don’t let any text enter the 25 % clear
  space around the mark.

---

## 6. Wiring into `project.godot` (for the integrator)

The brand pass **did not edit `godot/project.godot`**. The relevant lines currently read:

```ini
[application]

config/name="Moebius: First Expedition"
config/description="Master-POV colony autobattler. Pull unique recruits, survive the Goblin Frontier, and live with permadeath."
config/version="0.1.0"
run/main_scene="res://render/citadel/ThreeTerraceCitadel.tscn"
config/features=PackedStringArray("4.8", "Mobile")
boot_splash/bg_color=Color(0.054902, 0.0705882, 0.0941176, 1)
boot_splash/show_image=false
```

### Recommended patch

Add `config/icon` and enable the splash image inside the existing `[application]` section
(leave everything else alone):

```ini
config/icon="res://assets/brand/icon_512.png"
boot_splash/bg_color=Color(0.054902, 0.0705882, 0.0941176, 1)
boot_splash/show_image=true
boot_splash/image="res://assets/brand/splash_1280x720.png"
boot_splash/fullsize=false
boot_splash/use_filter=true
```

Why these values:

- **`config/icon` → `icon_512.png`.** Godot uses this for the editor, window icon and
  project list. The 512 px RGBA raster stays crisp when the window manager asks for large
  icons; its transparent rounded corners composite cleanly on any taskbar. `res://assets/brand/icon.svg`
  is a valid alternative — Godot rasterizes it via SVG import, but `svg/scale` in
  `icon.svg.import` defaults to `1.0`, so the result is only 64 × 64 unless you raise that
  scale in the import dock / `.import` file.
- **`boot_splash/image` + `show_image=true`.** The 1280 × 720 splash matches
  `display/window/size/viewport_width/height`. `boot_splash/bg_color` is already `#0E1218`,
  so any area not covered by the image blends into the art’s background.
- **`boot_splash/fullsize=false`.** Draws the image at its native 1280 × 720 size, centred,
  without distorting the ring on non-16:9 screens. Caveat: the boot splash is drawn in
  physical window pixels, so on high-DPI panels whose framebuffer is much larger than
  1280 × 720 a non-fullsize image will occupy only the central portion of the panel (the
  obsidian `bg_color` fills the rest). If that matters, either leave `fullsize=true`
  (accepting horizontal/vertical stretch on non-16:9 devices), provide a larger splash, or
  keep the current minimal option: `show_image=false` with the obsidian `bg_color` only.
- **`boot_splash/use_filter=true`.** Smooths the scaling of the gradient glows and type in
  the splash; the in-game Nearest texture filter setting does not apply to the boot splash.

### Android export preset (owned by the export pass)

`godot/export_presets.cfg` can point the legacy launcher slot at the 192 px icon:

```ini
launcher_icons/main_192x192="res://assets/brand/icon_192.png"
```

Adaptive icons (`launcher_icons/adaptive_foreground_432x432`,
`launcher_icons/adaptive_background_432x432`) require 432 × 432 layers and are **not**
produced yet; the obsidian plate is already baked into `icon_192.png` / `icon_512.png`, so
use `main_192x192` or generate an adaptive set separately (see “Open items”).

### After editing `project.godot`

```bash
# From the repository root — refresh imports/caches, then validate as usual
/tmp/opencode/bin/godot --headless --path godot --import
/tmp/opencode/bin/godot --headless --path godot --script res://tests/HeadlessSuite.gd
```

The first import writes `*.import` sidecars and `res://.godot/imported/*.ctex` for the five
brand files; commit them with the assets. Do not run `--export-*` unless export templates
are installed.

---

## 7. Regeneration and checks

```bash
python3 godot/tools/assets/gen_brand.py           # write icon.svg + 4 PNGs, then verify
python3 godot/tools/assets/gen_brand.py --check   # verify existing files only
```

The script exits non-zero unless: `icon.svg` parses as XML with root `<svg>` and
`viewBox="0 0 64 64"`; each PNG has the exact expected dimensions
(192×192, 512×512, 1280×720, 1200×630); icons are RGBA with transparent corners and an
opaque plate; the splash and share card are fully opaque; every measured text box stays
inside its allotted area; and no page overflows its viewport. Current status:
`BRAND CHECK: 9/9 passed` (see `godot/assets/brand/README.md` for the raw lines and hashes).
Regeneration is deterministic — two consecutive runs produce byte-identical files.

---

## 8. Open items

- **Human visual review on device** — the assets were verified by pixel probes, layout
  bounds and coarse colour maps during authoring, not by a designer’s eye on a calibrated
  display; a quick look at `icon_512.png`, `splash_1280x720.png` and
  `share_card_1200x630.png` before store submission is recommended.
- **Adaptive Android icon set** (432 × 432 foreground/background) — not shipped.
- **In-engine fonts** — Barlow Condensed / JetBrains Mono (or equivalents) still need to be
  added to the project if the runtime UI is to match the baked assets’ typography; no font
  files are bundled by this pass.
- **Web-side share image** — `public/og.jpg` and `public/favicon.svg` belong to the web
  prototype and were not modified; the Godot share card here is the reference for any later
  re-render.
