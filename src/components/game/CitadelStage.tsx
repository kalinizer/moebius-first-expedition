import { useCallback, useEffect, useRef, useState } from "react";
import {
  Anvil,
  BookMarked,
  ChevronLeft,
  ChevronRight,
  FastForward,
  FlaskConical,
  Gift,
  Hammer,
  HeartHandshake,
  Hexagon,
  Info,
  Landmark,
  Library,
  Sparkles,
  TrendingUp,
} from "lucide-react";
import { PADS } from "@/game/content/facilities";
import { useGame } from "@/game/store";
import type { FacilityId, FacilityState, Hero, LogTone } from "@/game/types";
import { cx } from "@/components/game/ui";

const W = 960;
const H = 540;

/** Mirrors the theme tokens in src/styles.css for canvas drawing. */
const C = {
  bg: "#0a0e14",
  bgDeep: "#06090e",
  surface: "#161c26",
  elevated: "#1d2633",
  line: "#2b3544",
  fg: "#e8eef6",
  muted: "#8b9bb0",
  cyan: "#38bdf8",
  gold: "#fbbf24",
  emerald: "#34d399",
  crimson: "#f43f5e",
  violet: "#a78bfa",
} as const;

const FONT_DISPLAY = '"Barlow Condensed", "Arial Narrow", sans-serif';
const FONT_MONO = '"IBM Plex Mono", ui-monospace, monospace';

const TERRACES: {
  id: 3 | 2 | 1;
  y: number;
  h: number;
  label: string;
  sub: string;
  top: string;
  bottom: string;
  edge: string;
}[] = [
  { id: 3, y: 36, h: 132, label: "HIGH KEEP", sub: "Terrace III", top: "#243149", bottom: "#17202f", edge: "#4b6a96" },
  { id: 2, y: 188, h: 142, label: "MIDDLE TERRACE", sub: "Terrace II", top: "#3b332a", bottom: "#26211b", edge: "#8a7055" },
  { id: 1, y: 350, h: 170, label: "LOWER COURTYARD", sub: "Terrace I", top: "#3a2c21", bottom: "#231a14", edge: "#8c6640" },
];

const HERO_BASE_Y: Record<1 | 2 | 3, number> = { 3: 152, 2: 312, 1: 426 };

function clamp(n: number, lo: number, hi: number): number {
  return Math.max(lo, Math.min(hi, n));
}

function rgba(hex: string, alpha: number): string {
  const value = hex.replace("#", "");
  const r = parseInt(value.slice(0, 2), 16);
  const g = parseInt(value.slice(2, 4), 16);
  const b = parseInt(value.slice(4, 6), 16);
  return `rgba(${r}, ${g}, ${b}, ${alpha})`;
}

function shade(hex: string, factor: number): string {
  const value = hex.replace("#", "");
  const r = Math.round(parseInt(value.slice(0, 2), 16) * factor);
  const g = Math.round(parseInt(value.slice(2, 4), 16) * factor);
  const b = Math.round(parseInt(value.slice(4, 6), 16) * factor);
  return `rgb(${r}, ${g}, ${b})`;
}

function roundRect(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, r: number): void {
  const radius = Math.max(0, Math.min(r, w / 2, h / 2));
  ctx.beginPath();
  ctx.moveTo(x + radius, y);
  ctx.arcTo(x + w, y, x + w, y + h, radius);
  ctx.arcTo(x + w, y + h, x, y + h, radius);
  ctx.arcTo(x, y + h, x, y, radius);
  ctx.arcTo(x, y, x + w, y, radius);
  ctx.closePath();
}

type PadGlyph = "plaza" | "yard" | "archive" | "mess" | "smithy" | "synthesis" | "quarters" | "promotion" | "gate";

type PadVisual = { glyph: PadGlyph; tint: string; title: string; tiny: string; sub: string };

const PAD_VISUALS: Record<string, PadVisual> = {
  plaza: { glyph: "plaza", tint: C.cyan, title: "Summoning Plaza", tiny: "Summon", sub: "Recruit" },
  yard: { glyph: "yard", tint: C.emerald, title: "Training Yard", tiny: "Yard", sub: "Train" },
  archive: { glyph: "archive", tint: C.violet, title: "Memorial Archive", tiny: "Archive", sub: "Relics" },
  mess: { glyph: "mess", tint: C.gold, title: "Mess Hall", tiny: "Mess", sub: "Gifts" },
  smithy: { glyph: "smithy", tint: C.gold, title: "Smithy", tiny: "Smithy", sub: "Forge" },
  synthesis: { glyph: "synthesis", tint: C.crimson, title: "Synthesis Chamber", tiny: "Synthesis", sub: "Sacrifice" },
  quarters: { glyph: "quarters", tint: C.cyan, title: "Vanguard Quarters", tiny: "Quarters", sub: "Beds" },
  promotion: { glyph: "promotion", tint: C.violet, title: "Promotion Chamber", tiny: "Promotion", sub: "Trial" },
  expedition: { glyph: "gate", tint: C.gold, title: "Expedition Gate", tiny: "Expedition Gate", sub: "Deploy from the Tower" },
};

/** Deterministic decorative scatter (stars, tufts, pebbles) so the scene never flickers. */
function seeded(seed: number): () => number {
  let state = seed >>> 0;
  return () => {
    state = (state * 1664525 + 1013904223) >>> 0;
    return state / 4294967296;
  };
}
const rnd = seeded(0x5eed1);
const STARS = [
  ...Array.from({ length: 26 }, () => ({ x: 24 + rnd() * 912, y: 4 + rnd() * 26, r: 0.6 + rnd() * 1.1 })),
  ...Array.from({ length: 12 }, () => ({ x: 4 + rnd() * 14, y: 40 + rnd() * 470, r: 0.5 + rnd() * 0.9 })),
  ...Array.from({ length: 12 }, () => ({ x: 942 + rnd() * 14, y: 40 + rnd() * 470, r: 0.5 + rnd() * 0.9 })),
];
const TUFTS = Array.from({ length: 46 }, () => ({ x: 34 + rnd() * 892, y: 356 + rnd() * 156, s: 0.7 + rnd() * 0.8 }));
const PEBBLES = Array.from({ length: 34 }, () => ({ x: 34 + rnd() * 892, y: 194 + rnd() * 128, r: 1 + rnd() * 1.8 }));

type Slot = { hero: Hero; x: number; y: number };

/** Hero anchors shared by drawing and hit-testing so the two never drift apart. */
function buildSlots(living: Hero[]): Slot[] {
  const counts: Record<1 | 2 | 3, number> = { 1: 0, 2: 0, 3: 0 };
  return living.map((hero) => {
    const terrace = hero.terrace === 2 ? 2 : hero.terrace === 3 ? 3 : 1;
    const index = counts[terrace]++;
    const col = index % 8;
    const row = Math.floor(index / 8);
    return {
      hero,
      x: 84 + col * 106 + row * 22,
      y: HERO_BASE_Y[terrace] + row * 6,
    };
  });
}

/** Draw order: the selected hero is painted last so the ring is never hidden. */
function orderedSlots(living: Hero[], selectedHeroId: string | null): Slot[] {
  const slots = buildSlots(living);
  return [...slots].sort((a, b) => Number(a.hero.id === selectedHeroId) - Number(b.hero.id === selectedHeroId));
}

function drawPadGlyph(ctx: CanvasRenderingContext2D, glyph: PadGlyph, cx0: number, cy0: number, size: number, tint: string): void {
  const s = size / 2;
  ctx.save();
  ctx.strokeStyle = tint;
  ctx.fillStyle = tint;
  ctx.lineWidth = Math.max(1.4, size * 0.085);
  ctx.lineCap = "round";
  ctx.lineJoin = "round";
  ctx.beginPath();
  if (glyph === "plaza") {
    // four-point sparkle
    ctx.moveTo(cx0, cy0 - s);
    ctx.lineTo(cx0 + s * 0.3, cy0 - s * 0.3);
    ctx.lineTo(cx0 + s, cy0);
    ctx.lineTo(cx0 + s * 0.3, cy0 + s * 0.3);
    ctx.lineTo(cx0, cy0 + s);
    ctx.lineTo(cx0 - s * 0.3, cy0 + s * 0.3);
    ctx.lineTo(cx0 - s, cy0);
    ctx.lineTo(cx0 - s * 0.3, cy0 - s * 0.3);
    ctx.closePath();
    ctx.fill();
  } else if (glyph === "yard") {
    // upright sword
    ctx.moveTo(cx0, cy0 - s);
    ctx.lineTo(cx0, cy0 + s * 0.8);
    ctx.moveTo(cx0 - s * 0.55, cy0 - s * 0.25);
    ctx.lineTo(cx0 + s * 0.55, cy0 - s * 0.25);
    ctx.stroke();
  } else if (glyph === "archive") {
    // book
    ctx.strokeRect(cx0 - s * 0.7, cy0 - s * 0.8, s * 1.4, s * 1.6);
    ctx.beginPath();
    ctx.moveTo(cx0 - s * 0.3, cy0 - s * 0.8);
    ctx.lineTo(cx0 - s * 0.3, cy0 + s * 0.8);
    ctx.stroke();
  } else if (glyph === "mess") {
    // bowl
    ctx.arc(cx0, cy0 - s * 0.1, s * 0.8, 0, Math.PI);
    ctx.stroke();
    ctx.beginPath();
    ctx.moveTo(cx0 - s * 0.55, cy0 - s * 0.65);
    ctx.lineTo(cx0 + s * 0.55, cy0 - s * 0.65);
    ctx.stroke();
  } else if (glyph === "smithy") {
    // anvil
    ctx.moveTo(cx0 - s * 0.9, cy0 - s * 0.6);
    ctx.lineTo(cx0 + s * 0.9, cy0 - s * 0.6);
    ctx.lineTo(cx0 + s * 0.45, cy0 - s * 0.1);
    ctx.lineTo(cx0 + s * 0.35, cy0 + s * 0.2);
    ctx.lineTo(cx0 + s * 0.7, cy0 + s * 0.8);
    ctx.lineTo(cx0 - s * 0.7, cy0 + s * 0.8);
    ctx.lineTo(cx0 - s * 0.35, cy0 + s * 0.2);
    ctx.lineTo(cx0 - s * 0.45, cy0 - s * 0.1);
    ctx.closePath();
    ctx.fill();
  } else if (glyph === "synthesis") {
    // flask
    ctx.moveTo(cx0 - s * 0.3, cy0 - s * 0.9);
    ctx.lineTo(cx0 - s * 0.3, cy0 - s * 0.3);
    ctx.lineTo(cx0 - s * 0.85, cy0 + s * 0.8);
    ctx.lineTo(cx0 + s * 0.85, cy0 + s * 0.8);
    ctx.lineTo(cx0 + s * 0.3, cy0 - s * 0.3);
    ctx.lineTo(cx0 + s * 0.3, cy0 - s * 0.9);
    ctx.stroke();
  } else if (glyph === "quarters") {
    // bed
    ctx.strokeRect(cx0 - s * 0.9, cy0 - s * 0.1, s * 1.8, s * 0.75);
    ctx.beginPath();
    ctx.arc(cx0 - s * 0.45, cy0 - s * 0.35, s * 0.32, 0, Math.PI * 2);
    ctx.stroke();
  } else if (glyph === "promotion") {
    // rising chevrons
    ctx.moveTo(cx0 - s * 0.75, cy0 + s * 0.1);
    ctx.lineTo(cx0, cy0 - s * 0.6);
    ctx.lineTo(cx0 + s * 0.75, cy0 + s * 0.1);
    ctx.moveTo(cx0 - s * 0.75, cy0 + s * 0.75);
    ctx.lineTo(cx0, cy0 + s * 0.05);
    ctx.lineTo(cx0 + s * 0.75, cy0 + s * 0.75);
    ctx.stroke();
  } else {
    // gate arch
    ctx.moveTo(cx0 - s * 0.8, cy0 + s * 0.9);
    ctx.lineTo(cx0 - s * 0.8, cy0 - s * 0.1);
    ctx.arc(cx0, cy0 - s * 0.1, s * 0.8, Math.PI, 0);
    ctx.lineTo(cx0 + s * 0.8, cy0 + s * 0.9);
    ctx.moveTo(cx0 - s * 0.35, cy0 + s * 0.9);
    ctx.lineTo(cx0 - s * 0.35, cy0 + s * 0.05);
    ctx.moveTo(cx0 + s * 0.35, cy0 + s * 0.9);
    ctx.lineTo(cx0 + s * 0.35, cy0 + s * 0.05);
    ctx.stroke();
  }
  ctx.restore();
}

type PipMark = "stress" | "anomaly" | "anvil" | "train" | "rest" | "injury";

function heroPips(hero: Hero): { tint: string; mark: PipMark }[] {
  const pips: { tint: string; mark: PipMark }[] = [];
  if (hero.stress >= 70) pips.push({ tint: C.crimson, mark: "stress" });
  if (hero.isAnomaly) pips.push({ tint: C.violet, mark: "anomaly" });
  if (hero.station === "smithy") pips.push({ tint: C.gold, mark: "anvil" });
  else if (hero.station === "training") pips.push({ tint: C.emerald, mark: "train" });
  else if (hero.station === "mess" || hero.station === "infirmary") pips.push({ tint: C.emerald, mark: "rest" });
  if (hero.injuries.length > 0) pips.push({ tint: C.crimson, mark: "injury" });
  return pips;
}

function drawPip(ctx: CanvasRenderingContext2D, x: number, y: number, size: number, tint: string, mark: PipMark): void {
  const s = size / 2;
  ctx.save();
  roundRect(ctx, x - s, y - s, size, size, size * 0.28);
  ctx.fillStyle = "rgba(6, 9, 14, 0.85)";
  ctx.fill();
  ctx.strokeStyle = rgba(tint, 0.85);
  ctx.lineWidth = 1;
  ctx.stroke();
  const c = tint;
  if (mark === "stress") {
    ctx.fillStyle = c;
    ctx.font = `700 ${Math.round(size * 0.74)}px ${FONT_MONO}`;
    ctx.textAlign = "center";
    ctx.textBaseline = "middle";
    ctx.fillText("!", x, y + size * 0.06);
  } else if (mark === "anomaly") {
    ctx.strokeStyle = c;
    ctx.lineWidth = 1.4;
    ctx.beginPath();
    ctx.moveTo(x, y - s * 0.62);
    ctx.lineTo(x + s * 0.62, y);
    ctx.lineTo(x, y + s * 0.62);
    ctx.lineTo(x - s * 0.62, y);
    ctx.closePath();
    ctx.stroke();
    ctx.fillStyle = c;
    ctx.beginPath();
    ctx.arc(x, y, s * 0.18, 0, Math.PI * 2);
    ctx.fill();
  } else if (mark === "anvil") {
    ctx.fillStyle = c;
    ctx.fillRect(x - s * 0.62, y - s * 0.34, s * 1.24, s * 0.32);
    ctx.fillRect(x - s * 0.22, y, s * 0.44, s * 0.26);
    ctx.fillRect(x - s * 0.5, y + s * 0.26, s, s * 0.22);
  } else if (mark === "train") {
    ctx.strokeStyle = c;
    ctx.lineWidth = 1.6;
    ctx.lineCap = "round";
    ctx.beginPath();
    ctx.moveTo(x - s * 0.45, y + s * 0.05);
    ctx.lineTo(x, y - s * 0.4);
    ctx.lineTo(x + s * 0.45, y + s * 0.05);
    ctx.moveTo(x - s * 0.45, y + s * 0.5);
    ctx.lineTo(x, y + s * 0.05);
    ctx.lineTo(x + s * 0.45, y + s * 0.5);
    ctx.stroke();
  } else if (mark === "rest") {
    ctx.strokeStyle = c;
    ctx.lineWidth = 1.5;
    ctx.lineCap = "round";
    ctx.beginPath();
    ctx.arc(x, y - s * 0.15, s * 0.5, 0.1, Math.PI - 0.1);
    ctx.stroke();
    ctx.beginPath();
    ctx.moveTo(x - s * 0.3, y - s * 0.55);
    ctx.lineTo(x - s * 0.3, y - s * 0.3);
    ctx.moveTo(x + s * 0.05, y - s * 0.6);
    ctx.lineTo(x + s * 0.05, y - s * 0.3);
    ctx.stroke();
  } else {
    ctx.fillStyle = c;
    ctx.fillRect(x - s * 0.14, y - s * 0.55, s * 0.28, s * 1.1);
    ctx.fillRect(x - s * 0.55, y - s * 0.14, s * 1.1, s * 0.28);
  }
  ctx.restore();
}

/** Upright pixel billboard built from the hero's palette, look and archetype. */
function drawHeroSprite(
  ctx: CanvasRenderingContext2D,
  slot: Slot,
  su: number,
  selected: boolean,
  hovered: boolean,
  textScale: number,
): void {
  const { hero } = slot;
  const px = slot.x;
  const py = slot.y;
  const [skin, hair, cloth, accent] = hero.palette;
  const clothDark = shade(cloth, 0.55);
  const hairLong = hero.look.hair % 5 === 1;
  const hairStyle = hero.look.hair % 5;
  const mark = hero.look.mark % 5;
  const bodyStyle = hero.look.body % 3;

  ctx.save();

  // Ground shadow
  ctx.fillStyle = "rgba(0, 0, 0, 0.42)";
  ctx.beginPath();
  ctx.ellipse(px, py + 1, 12 * su, 3.6 * su, 0, 0, Math.PI * 2);
  ctx.fill();

  // Anomaly reticle brackets around the billboard
  if (hero.isAnomaly) {
    const bx = px - 15 * su;
    const by = py - 46 * su;
    const bw = 30 * su;
    const bh = 52 * su;
    const arm = 6 * su;
    ctx.strokeStyle = C.violet;
    ctx.lineWidth = 1.6;
    ctx.beginPath();
    for (const [cx0, cy0, dx, dy] of [
      [bx, by, 1, 1],
      [bx + bw, by, -1, 1],
      [bx, by + bh, 1, -1],
      [bx + bw, by + bh, -1, -1],
    ] as const) {
      ctx.moveTo(cx0 + dx * arm, cy0);
      ctx.lineTo(cx0, cy0);
      ctx.lineTo(cx0, cy0 + dy * arm);
    }
    ctx.stroke();
  }

  // Selection / hover rings under the feet
  if (selected) {
    ctx.strokeStyle = rgba(C.cyan, 0.35);
    ctx.lineWidth = 5 * su;
    ctx.beginPath();
    ctx.ellipse(px, py + 1, 15 * su, 5.4 * su, 0, 0, Math.PI * 2);
    ctx.stroke();
    ctx.strokeStyle = C.cyan;
    ctx.lineWidth = 1.8;
    ctx.beginPath();
    ctx.ellipse(px, py + 1, 15 * su, 5.4 * su, 0, 0, Math.PI * 2);
    ctx.stroke();
  } else if (hovered) {
    ctx.strokeStyle = rgba(C.fg, 0.55);
    ctx.lineWidth = 1.4;
    ctx.beginPath();
    ctx.ellipse(px, py + 1, 14 * su, 5 * su, 0, 0, Math.PI * 2);
    ctx.stroke();
  }

  // Legs and boots
  ctx.fillStyle = clothDark;
  ctx.fillRect(px - 5 * su, py - 10 * su, 3.6 * su, 10 * su);
  ctx.fillRect(px + 1.4 * su, py - 10 * su, 3.6 * su, 10 * su);
  ctx.fillStyle = shade(accent, 0.7);
  ctx.fillRect(px - 5.6 * su, py - 2.4 * su, 4.6 * su, 2.4 * su);
  ctx.fillRect(px + 1 * su, py - 2.4 * su, 4.6 * su, 2.4 * su);

  // Torso
  roundRect(ctx, px - 7 * su, py - 29 * su, 14 * su, 19.5 * su, 2.6 * su);
  ctx.fillStyle = cloth;
  ctx.fill();
  ctx.strokeStyle = "rgba(6, 9, 14, 0.55)";
  ctx.lineWidth = 1;
  ctx.stroke();

  // Body style trim
  if (bodyStyle === 0) {
    ctx.fillStyle = accent;
    ctx.fillRect(px - 9 * su, py - 29 * su, 4 * su, 5 * su);
    ctx.fillRect(px + 5 * su, py - 29 * su, 4 * su, 5 * su);
  } else if (bodyStyle === 1) {
    ctx.strokeStyle = accent;
    ctx.lineWidth = 1.8 * su;
    ctx.beginPath();
    ctx.moveTo(px - 6 * su, py - 27.5 * su);
    ctx.lineTo(px + 6 * su, py - 15 * su);
    ctx.stroke();
  } else {
    ctx.fillStyle = accent;
    ctx.beginPath();
    ctx.arc(px, py - 22 * su, 2.2 * su, 0, Math.PI * 2);
    ctx.fill();
  }

  // Belt
  ctx.fillStyle = shade(accent, 0.85);
  ctx.fillRect(px - 7 * su, py - 12.4 * su, 14 * su, 2.4 * su);

  // Arms
  ctx.fillStyle = clothDark;
  ctx.fillRect(px - 9.6 * su, py - 27.5 * su, 3 * su, 12.5 * su);
  ctx.fillRect(px + 6.6 * su, py - 27.5 * su, 3 * su, 12.5 * su);
  ctx.fillStyle = skin;
  ctx.fillRect(px - 9.6 * su, py - 16.4 * su, 3 * su, 2.8 * su);
  ctx.fillRect(px + 6.6 * su, py - 16.4 * su, 3 * su, 2.8 * su);

  // Head
  roundRect(ctx, px - 4.8 * su, py - 38 * su, 9.6 * su, 9.6 * su, 2.2 * su);
  ctx.fillStyle = skin;
  ctx.fill();
  ctx.strokeStyle = "rgba(6, 9, 14, 0.5)";
  ctx.lineWidth = 1;
  ctx.stroke();

  // Hair variants
  if (hairLong) {
    ctx.fillStyle = hair;
    ctx.fillRect(px - 6 * su, py - 38.6 * su, 2 * su, 8.6 * su);
    ctx.fillRect(px + 4 * su, py - 38.6 * su, 2 * su, 8.6 * su);
  }
  ctx.fillStyle = hair;
  if (hairStyle === 2) {
    ctx.fillRect(px - 1.5 * su, py - 42.5 * su, 3 * su, 6.5 * su);
  } else if (hairStyle === 3) {
    ctx.fillRect(px - 5.2 * su, py - 40.6 * su, 10.4 * su, 3.4 * su);
    ctx.beginPath();
    ctx.arc(px, py - 41.6 * su, 2.3 * su, 0, Math.PI * 2);
    ctx.fill();
  } else if (hairStyle === 4) {
    roundRect(ctx, px - 6.2 * su, py - 41.4 * su, 12.4 * su, 8.4 * su, 3.4 * su);
    ctx.fill();
    roundRect(ctx, px - 4.4 * su, py - 37 * su, 8.8 * su, 8 * su, 2.2 * su);
    ctx.fillStyle = skin;
    ctx.fill();
  } else {
    roundRect(ctx, px - 5.3 * su, py - 40.4 * su, 10.6 * su, 3.8 * su, 1.6 * su);
    ctx.fill();
  }

  // Eyes
  ctx.fillStyle = "#0b0f15";
  ctx.fillRect(px - 2.7 * su, py - 34.6 * su, 1.5 * su, 1.5 * su);
  ctx.fillRect(px + 1.2 * su, py - 34.6 * su, 1.5 * su, 1.5 * su);

  // Face / body marks
  if (mark === 1) {
    ctx.fillStyle = accent;
    ctx.fillRect(px - 4.4 * su, py - 34.9 * su, 8.8 * su, 1.5 * su);
  } else if (mark === 2) {
    ctx.fillStyle = accent;
    ctx.fillRect(px - 5.2 * su, py - 38 * su, 10.4 * su, 1.7 * su);
  } else if (mark === 3) {
    ctx.fillStyle = accent;
    ctx.fillRect(px + 1 * su, py - 34.8 * su, 2 * su, 2 * su);
    ctx.fillStyle = skin;
    ctx.fillRect(px - 2.9 * su, py - 34.6 * su, 1.5 * su, 1.5 * su);
  } else if (mark === 4) {
    ctx.fillStyle = accent;
    ctx.fillRect(px - 1.2 * su, py - 23 * su, 2.4 * su, 5 * su);
    ctx.fillRect(px - 2.5 * su, py - 21.4 * su, 5 * su, 2.2 * su);
  }

  // Weapons by archetype
  ctx.lineCap = "round";
  if (hero.archetype === "melee") {
    ctx.fillStyle = "#cfd8e3";
    ctx.fillRect(px + 9 * su, py - 41 * su, 2.2 * su, 24 * su);
    ctx.fillStyle = accent;
    ctx.fillRect(px + 7.4 * su, py - 19.4 * su, 5.4 * su, 2.4 * su);
    ctx.fillRect(px + 9.2 * su, py - 17 * su, 1.8 * su, 4.2 * su);
  } else if (hero.archetype === "ranged") {
    ctx.strokeStyle = accent;
    ctx.lineWidth = 2 * su;
    ctx.beginPath();
    ctx.arc(px + 8.5 * su, py - 24 * su, 9 * su, -1.15, 1.15);
    ctx.stroke();
    ctx.strokeStyle = rgba(C.fg, 0.7);
    ctx.lineWidth = 1 * su;
    ctx.beginPath();
    ctx.moveTo(px + 8.5 * su + Math.cos(-1.15) * 9 * su, py - 24 * su + Math.sin(-1.15) * 9 * su);
    ctx.lineTo(px + 8.5 * su + Math.cos(1.15) * 9 * su, py - 24 * su + Math.sin(1.15) * 9 * su);
    ctx.stroke();
  } else if (hero.archetype === "magic") {
    ctx.strokeStyle = "#8b6b4a";
    ctx.lineWidth = 2 * su;
    ctx.beginPath();
    ctx.moveTo(px + 10 * su, py - 4 * su);
    ctx.lineTo(px + 10 * su, py - 41 * su);
    ctx.stroke();
    ctx.fillStyle = accent;
    ctx.shadowColor = accent;
    ctx.shadowBlur = 8 * su;
    ctx.beginPath();
    ctx.arc(px + 10 * su, py - 42.5 * su, 3.2 * su, 0, Math.PI * 2);
    ctx.fill();
    ctx.shadowBlur = 0;
  } else {
    ctx.strokeStyle = "#8b6b4a";
    ctx.lineWidth = 1.8 * su;
    ctx.beginPath();
    ctx.moveTo(px + 10 * su, py - 4 * su);
    ctx.lineTo(px + 10 * su, py - 43 * su);
    ctx.stroke();
    ctx.fillStyle = accent;
    ctx.beginPath();
    ctx.moveTo(px + 10 * su, py - 43 * su);
    ctx.lineTo(px + 19 * su, py - 40 * su);
    ctx.lineTo(px + 10 * su, py - 36.5 * su);
    ctx.closePath();
    ctx.fill();
  }

  // Selection brackets around the whole billboard
  if (selected) {
    const bx = px - 16 * su;
    const by = py - 45 * su;
    const bw = 32 * su;
    const bh = 52 * su;
    const arm = 7 * su;
    ctx.strokeStyle = C.cyan;
    ctx.lineWidth = 2;
    ctx.beginPath();
    for (const [cx0, cy0, dx, dy] of [
      [bx, by, 1, 1],
      [bx + bw, by, -1, 1],
      [bx, by + bh, 1, -1],
      [bx + bw, by + bh, -1, -1],
    ] as const) {
      ctx.moveTo(cx0 + dx * arm, cy0 + dy * 0);
      ctx.lineTo(cx0, cy0);
      ctx.lineTo(cx0, cy0 + dy * arm);
    }
    ctx.stroke();
  }

  // Status pips above the head
  const pips = heroPips(hero);
  if (pips.length > 0) {
    const pipSize = 12.5 * su;
    const gap = 2.5 * su;
    const total = pips.length * pipSize + (pips.length - 1) * gap;
    const startX = px - total / 2 + pipSize / 2;
    const pipY = py - 49.5 * su;
    pips.forEach((pip, index) => {
      drawPip(ctx, startX + index * (pipSize + gap), pipY, pipSize, pip.tint, pip.mark);
    });
  }

  // Name and stars
  ctx.textAlign = "center";
  ctx.textBaseline = "alphabetic";
  const nameSize = Math.max(10, Math.min(12.5, 11.5 * textScale));
  const label = hero.name.split(" ")[0] ?? hero.name;
  ctx.font = `600 ${nameSize}px ${FONT_MONO}`;
  ctx.lineWidth = 3;
  ctx.strokeStyle = "rgba(5, 8, 13, 0.92)";
  ctx.strokeText(label, px, py + 13.5 * su);
  ctx.fillStyle = selected ? C.cyan : C.fg;
  ctx.fillText(label, px, py + 13.5 * su);
  const starText = "★".repeat(Math.max(1, Math.min(6, hero.star))) + (hero.star > 6 ? "+" : "");
  ctx.font = `600 ${Math.max(8, nameSize - 2.5)}px ${FONT_MONO}`;
  ctx.lineWidth = 2.5;
  ctx.strokeText(starText, px, py + 24 * su);
  ctx.fillStyle = C.gold;
  ctx.fillText(starText, px, py + 24 * su);

  ctx.restore();
}

type Scene = {
  heroes: Hero[];
  selectedHeroId: string | null;
  hover: string | null;
  worldName: string;
  dimensionNo: number;
  facilities: FacilityState[];
};

function paintScene(canvas: HTMLCanvasElement, w: number, h: number, scene: Scene): void {
  if (w < 2 || h < 2) return;
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  canvas.width = Math.max(1, Math.floor(w * dpr));
  canvas.height = Math.max(1, Math.floor(h * dpr));
  canvas.style.width = `${w}px`;
  canvas.style.height = `${h}px`;
  const ctx = canvas.getContext("2d");
  if (!ctx) return;
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

  const sx = w / W;
  const sy = h / H;
  const X = (value: number) => value * sx;
  const Y = (value: number) => value * sy;
  const texScale = Math.sqrt(sx * sy);
  const heroUnit = clamp(Math.min(sx * 1.05, sy * 0.9), 0.72, 0.98);
  const padTitlePx = clamp(10.5, 15.5, 12.5 * Math.min(sx * 1.15, sy));
  const padSubPx = clamp(9.5, 11.5, 9.5 * Math.min(sx * 1.15, sy));

  // Night sky backdrop
  const sky = ctx.createLinearGradient(0, 0, 0, h);
  sky.addColorStop(0, "#0c1524");
  sky.addColorStop(0.35, C.bg);
  sky.addColorStop(1, C.bgDeep);
  ctx.fillStyle = sky;
  ctx.fillRect(0, 0, w, h);
  for (const star of STARS) {
    ctx.fillStyle = rgba(C.fg, 0.18 + star.r * 0.18);
    ctx.beginPath();
    ctx.arc(X(star.x), Y(star.y), star.r * Math.max(0.7, sx), 0, Math.PI * 2);
    ctx.fill();
  }

  // Moebius arc behind the keep
  ctx.strokeStyle = rgba(C.cyan, 0.14);
  ctx.lineWidth = Math.max(1.2, 2 * sx);
  ctx.beginPath();
  ctx.ellipse(X(700), Y(30), X(230), Y(120), -0.18, 0.15, Math.PI - 0.15);
  ctx.stroke();
  ctx.strokeStyle = rgba(C.violet, 0.12);
  ctx.beginPath();
  ctx.ellipse(X(720), Y(22), X(170), Y(84), -0.18, 0.2, Math.PI - 0.2);
  ctx.stroke();

  // Header strip text
  ctx.textBaseline = "middle";
  ctx.textAlign = "left";
  ctx.fillStyle = C.fg;
  ctx.font = `600 ${clamp(11, 13, 13 * texScale)}px ${FONT_DISPLAY}`;
  ctx.fillText("MOEBIUS CITADEL", X(26), Y(20));
  ctx.fillStyle = rgba(C.cyan, 0.75);
  ctx.font = `500 ${clamp(9.5, 11, 11 * texScale)}px ${FONT_MONO}`;
  ctx.textAlign = "right";
  const selected = scene.heroes.find((hero) => hero.id === scene.selectedHeroId && hero.alive);
  const rightLabel = selected
    ? `${selected.name} · Lv ${selected.level} · ${selected.station === "idle" ? "idle" : selected.station}`
    : `${scene.worldName || "Uncharted"} · Dim ${String(scene.dimensionNo).padStart(4, "0")}`;
  ctx.fillText(rightLabel, X(W - 26), Y(20));
  if (sx >= 0.8) {
    const leftMeta = `${scene.worldName || "Uncharted"} · Dim ${String(scene.dimensionNo).padStart(4, "0")}`;
    ctx.textAlign = "left";
    ctx.fillStyle = rgba(C.muted, 0.8);
    ctx.font = `500 ${clamp(8.5, 10, 10 * texScale)}px ${FONT_MONO}`;
    ctx.fillText(leftMeta, X(158), Y(20));
  }

  // Terraces with cliff lips
  for (const terrace of TERRACES) {
    const x0 = X(20);
    const y0 = Y(terrace.y);
    const tw = X(W - 40);
    const th = Y(terrace.h);
    const radius = Math.min(12 * texScale, Y(14));

    // Cliff face under the terrace
    const cliffH = terrace.id === 1 ? 0 : Y(terrace.id === 3 ? 15 : 14);
    if (cliffH > 0) {
      const cliff = ctx.createLinearGradient(0, y0 + th, 0, y0 + th + cliffH);
      cliff.addColorStop(0, "#0d1220");
      cliff.addColorStop(1, "rgba(6, 9, 14, 0)");
      roundRect(ctx, x0 + X(8), y0 + th - Y(6), tw - X(16), cliffH + Y(6), radius * 0.6);
      ctx.fillStyle = cliff;
      ctx.fill();
    }

    // Terrace slab
    const slab = ctx.createLinearGradient(0, y0, 0, y0 + th);
    slab.addColorStop(0, terrace.top);
    slab.addColorStop(1, terrace.bottom);
    roundRect(ctx, x0, y0, tw, th, radius);
    ctx.fillStyle = slab;
    ctx.fill();
    ctx.save();
    roundRect(ctx, x0, y0, tw, th, radius);
    ctx.clip();

    // Surface texture per terrace
    if (terrace.id === 3) {
      // high keep flagstones
      ctx.strokeStyle = rgba(terrace.edge, 0.16);
      ctx.lineWidth = 1;
      const step = Math.max(18, 26 * texScale);
      for (let yy = y0 + Y(terrace.h / 2); yy < y0 + th; yy += step) {
        ctx.beginPath();
        ctx.moveTo(x0, yy + 0.5);
        ctx.lineTo(x0 + tw, yy + 0.5);
        ctx.stroke();
      }
      for (let xx = x0 + step; xx < x0 + tw; xx += step * 1.6) {
        ctx.beginPath();
        ctx.moveTo(xx + 0.5, y0 + Y(terrace.h / 2));
        ctx.lineTo(xx + 0.5, y0 + th);
        ctx.stroke();
      }
      // crenellation notches along the top
      ctx.fillStyle = rgba(C.elevated, 0.7);
      const notch = Math.max(10, 18 * sx);
      for (let xx = x0 + notch; xx < x0 + tw - notch; xx += notch * 2) {
        ctx.fillRect(xx, y0, notch, Math.max(2, Y(6)));
      }
    } else if (terrace.id === 2) {
      // cobbles
      for (const pebble of PEBBLES) {
        ctx.fillStyle = rgba(terrace.edge, 0.22);
        ctx.beginPath();
        ctx.ellipse(X(pebble.x), Y(pebble.y), pebble.r * sx * 1.3, pebble.r * sy * 0.7, 0, 0, Math.PI * 2);
        ctx.fill();
      }
      ctx.strokeStyle = rgba(terrace.edge, 0.16);
      ctx.lineWidth = 1;
      const step = Math.max(16, 24 * texScale);
      for (let yy = y0 + Y(terrace.h * 0.35); yy < y0 + th; yy += step) {
        ctx.setLineDash([Math.max(6, 14 * sx), Math.max(5, 9 * sx)]);
        ctx.beginPath();
        ctx.moveTo(x0, yy + 0.5);
        ctx.lineTo(x0 + tw, yy + 0.5);
        ctx.stroke();
      }
      ctx.setLineDash([]);
    } else {
      // courtyard earth + tufts
      for (const tuft of TUFTS) {
        const gx = X(tuft.x);
        const gy = Y(tuft.y);
        const s = tuft.s * Math.max(0.8, sx * 1.1);
        ctx.strokeStyle = rgba("#5f8a4a", 0.42);
        ctx.lineWidth = Math.max(1, 1.2 * sx);
        ctx.beginPath();
        ctx.moveTo(gx - 3 * s, gy - 4 * s);
        ctx.lineTo(gx, gy);
        ctx.moveTo(gx, gy - 5.5 * s);
        ctx.lineTo(gx, gy);
        ctx.moveTo(gx + 3 * s, gy - 4 * s);
        ctx.lineTo(gx, gy);
        ctx.stroke();
      }
    }

    // Top light edge + bottom shadow inside the slab
    ctx.fillStyle = rgba(terrace.edge, 0.4);
    ctx.fillRect(x0, y0, tw, Math.max(1.5, Y(3)));
    const lip = ctx.createLinearGradient(0, y0 + th - Y(22), 0, y0 + th);
    lip.addColorStop(0, "rgba(0, 0, 0, 0)");
    lip.addColorStop(1, "rgba(0, 0, 0, 0.42)");
    ctx.fillStyle = lip;
    ctx.fillRect(x0, y0 + th - Y(22), tw, Y(22));
    ctx.restore();

    // Outer rim
    roundRect(ctx, x0, y0, tw, th, radius);
    ctx.strokeStyle = rgba(terrace.edge, 0.5);
    ctx.lineWidth = 1.4;
    ctx.stroke();

    // Terrace label plate
    const labelPx = clamp(10, 12.5, 12 * texScale);
    ctx.font = `700 ${labelPx}px ${FONT_DISPLAY}`;
    const labelW = ctx.measureText(terrace.label).width;
    const platePadX = 8 * texScale;
    const plateH = labelPx * 1.9;
    let plateX: number;
    let plateY: number;
    if (terrace.id === 3) {
      plateX = X(32);
      plateY = Y(46);
    } else if (terrace.id === 2) {
      plateX = X(34);
      plateY = Y(194);
    } else {
      plateX = X(W - 32) - (labelW + platePadX * 2);
      plateY = Y(355);
    }
    roundRect(ctx, plateX, plateY, labelW + platePadX * 2, plateH, 4);
    ctx.fillStyle = "rgba(6, 9, 14, 0.6)";
    ctx.fill();
    ctx.strokeStyle = rgba(terrace.edge, 0.55);
    ctx.lineWidth = 1;
    ctx.stroke();
    ctx.fillStyle = C.fg;
    ctx.textAlign = "left";
    ctx.textBaseline = "middle";
    ctx.fillText(terrace.label, plateX + platePadX, plateY + plateH / 2 + 0.5);
  }

  // Stairs between terraces
  const drawStairs = (yTop: number, yBottom: number, topWidth: number, steps: number) => {
    const total = yBottom - yTop;
    for (let i = 0; i < steps; i++) {
      const t0 = i / steps;
      const t1 = (i + 1) / steps;
      const y = Y(yTop + total * t0);
      const hh = Y(yTop + total * t1) - y;
      const width = topWidth * (1 - t0 * 0.22);
      const x = X(480 - width / 2);
      ctx.fillStyle = shade("#6f7f96", 0.42 + t0 * 0.3);
      ctx.fillRect(x, y, X(width), hh + 0.6);
      ctx.fillStyle = rgba(C.fg, 0.16);
      ctx.fillRect(x, y, X(width), Math.max(1, hh * 0.28));
      ctx.fillStyle = "rgba(0, 0, 0, 0.35)";
      ctx.fillRect(x, y + hh - Math.max(1, hh * 0.22), X(width), Math.max(1, hh * 0.22));
    }
    // Side rails
    const rail = (dir: -1 | 1) => {
      ctx.strokeStyle = rgba(C.fg, 0.35);
      ctx.lineWidth = 1.6;
      ctx.beginPath();
      ctx.moveTo(X(480 + dir * (topWidth / 2 + 2)), Y(yTop - 2));
      ctx.lineTo(X(480 + dir * (topWidth * 0.39 + 2)), Y(yBottom + 2));
      ctx.stroke();
    };
    rail(-1);
    rail(1);
    // Pivot mark
    ctx.fillStyle = rgba(C.cyan, 0.5);
    ctx.beginPath();
    ctx.arc(X(480), Y((yTop + yBottom) / 2), Math.max(1.5, 2.2 * texScale), 0, Math.PI * 2);
    ctx.fill();
  };
  drawStairs(168, 188, 108, 4);
  drawStairs(330, 350, 120, 4);

  // Facility pads
  const levelOf = (id: string): number | null => {
    const facility = scene.facilities.find((entry) => entry.id === id);
    return facility ? facility.level : null;
  };
  for (const pad of PADS) {
    const visual = PAD_VISUALS[pad.id];
    if (!visual) continue;
    const px = X(pad.x);
    const py = Y(pad.y);
    const pw = X(pad.w);
    const ph = Y(pad.h);
    const hovered = scene.hover === `pad:${pad.id}`;
    const radius = Math.min(10 * texScale, ph * 0.28);
    const isGate = pad.id === "expedition";

    const fill = ctx.createLinearGradient(0, py, 0, py + ph);
    fill.addColorStop(0, rgba(visual.tint, hovered ? 0.34 : 0.2));
    fill.addColorStop(1, rgba(visual.tint, hovered ? 0.16 : 0.06));
    roundRect(ctx, px, py, pw, ph, radius);
    ctx.fillStyle = fill;
    ctx.fill();

    if (hovered) {
      ctx.save();
      ctx.shadowColor = rgba(visual.tint, 0.65);
      ctx.shadowBlur = 14;
      ctx.strokeStyle = rgba(visual.tint, 0.95);
      ctx.lineWidth = 2;
      roundRect(ctx, px, py, pw, ph, radius);
      ctx.stroke();
      ctx.restore();
    } else {
      ctx.strokeStyle = rgba(visual.tint, 0.6);
      ctx.lineWidth = 1.4;
      roundRect(ctx, px, py, pw, ph, radius);
      ctx.stroke();
    }

    // Tinted accent stripe on the left edge
    ctx.save();
    roundRect(ctx, px, py, pw, ph, radius);
    ctx.clip();
    ctx.fillStyle = rgba(visual.tint, 0.85);
    ctx.fillRect(px, py, Math.max(3, 4 * sx), ph);
    ctx.fillStyle = rgba(C.bgDeep, 0.25);
    ctx.fillRect(px, py + ph - Math.max(2, ph * 0.08), pw, ph);
    ctx.restore();

    // Glyph (dropped on very narrow pads so labels keep room)
    const showGlyph = pw >= 96;
    const iconBox = Math.min(ph * 0.46, 28 * texScale);
    const textLeft = showGlyph ? px + Math.max(8, 10 * sx) + iconBox + 8 : px + Math.max(9, 11 * sx);
    if (showGlyph) {
      const gx = px + Math.max(8, 10 * sx);
      const gy = py + (ph - iconBox) / 2;
      roundRect(ctx, gx, gy, iconBox, iconBox, 6);
      ctx.fillStyle = rgba(C.bgDeep, 0.5);
      ctx.fill();
      ctx.strokeStyle = rgba(visual.tint, 0.5);
      ctx.lineWidth = 1;
      ctx.stroke();
      drawPadGlyph(ctx, visual.glyph, gx + iconBox / 2, gy + iconBox / 2, iconBox * 0.62, visual.tint);
    }

    // Label
    const title = pw >= 150 ? visual.title : visual.tiny;
    const available = px + pw - textLeft - 6;
    const titlePx = isGate ? clamp(11, padTitlePx + 1, padTitlePx * 1.12) : padTitlePx;
    ctx.textAlign = "left";
    ctx.textBaseline = "middle";
    ctx.font = `700 ${titlePx}px ${FONT_DISPLAY}`;
    let titleText = title.toUpperCase();
    if (ctx.measureText(titleText).width > available) {
      titleText = visual.tiny.toUpperCase();
    }
    if (ctx.measureText(titleText).width > available) {
      while (titleText.length > 3 && ctx.measureText(titleText).width > available) titleText = titleText.slice(0, -2);
    }
    const twoLines = ph >= padSubPx * 1.6 + titlePx * 1.1;
    const titleY = twoLines ? py + ph * 0.42 : py + ph / 2;
    ctx.fillStyle = hovered ? "#ffffff" : C.fg;
    ctx.fillText(titleText, textLeft, titleY);
    if (twoLines && available > 34) {
      const level = levelOf(pad.id);
      const subText = isGate
        ? visual.sub.toUpperCase()
        : `${(levelOf(pad.id) && level && level > 1 ? `LV ${level} · ` : "") + visual.sub}`.toUpperCase();
      ctx.font = `500 ${padSubPx}px ${FONT_MONO}`;
      let subOut = subText;
      if (ctx.measureText(subOut).width > available) {
        subOut = subOut.split(" · ").pop() ?? subOut;
      }
      if (ctx.measureText(subOut).width > available) subOut = "";
      if (subOut) {
        ctx.fillStyle = hovered ? rgba(visual.tint, 1) : rgba(visual.tint, 0.85);
        ctx.fillText(subOut, textLeft, titleY + titlePx * 0.86);
      }
    }

    // Facility level badge on the top-right corner for upgraded halls
    const level = levelOf(pad.id);
    if (level && level > 1 && !isGate && pw > 110) {
      const badge = `L${level}`;
      ctx.font = `600 ${Math.max(8.5, padSubPx - 1.5)}px ${FONT_MONO}`;
      const bw = ctx.measureText(badge).width + 10;
      const bh = padSubPx + 6;
      roundRect(ctx, px + pw - bw - 6, py + 5, bw, bh, 4);
      ctx.fillStyle = rgba(visual.tint, 0.22);
      ctx.fill();
      ctx.strokeStyle = rgba(visual.tint, 0.6);
      ctx.lineWidth = 1;
      ctx.stroke();
      ctx.fillStyle = visual.tint;
      ctx.textAlign = "center";
      ctx.fillText(badge, px + pw - 6 - bw / 2, py + 5 + bh / 2 + 0.5);
    }

    // Gate: arrow chevrons on the right
    if (isGate && pw > 260) {
      ctx.strokeStyle = rgba(visual.tint, hovered ? 1 : 0.8);
      ctx.lineWidth = 2;
      ctx.lineCap = "round";
      ctx.lineJoin = "round";
      for (let i = 0; i < 3; i++) {
        const ax = px + pw - 28 - i * 13;
        const ay = py + ph / 2;
        const alpha = 1 - i * 0.25;
        ctx.strokeStyle = rgba(visual.tint, alpha * (hovered ? 1 : 0.75));
        ctx.beginPath();
        ctx.moveTo(ax - 7, ay - 8);
        ctx.lineTo(ax, ay);
        ctx.lineTo(ax - 7, ay + 8);
        ctx.stroke();
      }
    }
  }

  // Heroes
  const living = scene.heroes.filter((hero) => hero.alive);
  const slots = orderedSlots(living, scene.selectedHeroId);
  for (const slot of slots) {
    const px = X(slot.x);
    const py = Y(slot.y);
    drawHeroSprite(
      ctx,
      { hero: slot.hero, x: px, y: py },
      heroUnit,
      slot.hero.id === scene.selectedHeroId,
      scene.hover === `hero:${slot.hero.id}`,
      Math.sqrt(sx),
    );
  }

  // Vignette to tie the scene together
  const vignette = ctx.createRadialGradient(w / 2, h * 0.48, Math.min(w, h) * 0.32, w / 2, h * 0.5, Math.max(w, h) * 0.72);
  vignette.addColorStop(0, "rgba(0, 0, 0, 0)");
  vignette.addColorStop(1, "rgba(4, 6, 10, 0.55)");
  ctx.fillStyle = vignette;
  ctx.fillRect(0, 0, w, h);
}

const TONE_TEXT: Record<LogTone, string> = {
  info: "text-cyan",
  gold: "text-gold",
  good: "text-emerald",
  bad: "text-crimson",
  violet: "text-violet",
};

export function CitadelStage() {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const scrollerRef = useRef<HTMLDivElement | null>(null);
  const hintTimer = useRef<number | null>(null);
  const heroes = useGame((state) => state.heroes);
  const selectedHeroId = useGame((state) => state.selectedHeroId);
  const log = useGame((state) => state.log);
  const worldName = useGame((state) => state.worldName);
  const dimensionNo = useGame((state) => state.dimensionNo);
  const facilities = useGame((state) => state.facilities);
  const selectHero = useGame((state) => state.selectHero);
  const openOverlay = useGame((state) => state.openOverlay);
  const startExpedition = useGame((state) => state.startExpedition);
  const advanceShift = useGame((state) => state.advanceShift);
  const assignStation = useGame((state) => state.assignStation);
  const setTerrace = useGame((state) => state.setTerrace);
  const fuseStones = useGame((state) => state.fuseStones);
  const [hover, setHover] = useState<string | null>(null);
  const [hint, setHint] = useState<string | null>(null);
  const [edges, setEdges] = useState({ left: false, right: false });

  const showHint = useCallback((text: string) => {
    setHint(text);
    if (hintTimer.current !== null) window.clearTimeout(hintTimer.current);
    hintTimer.current = window.setTimeout(() => setHint(null), 3600);
  }, []);

  useEffect(() => {
    return () => {
      if (hintTimer.current !== null) window.clearTimeout(hintTimer.current);
    };
  }, []);

  // Redraw the scene whenever state that feeds it changes or the stage resizes.
  useEffect(() => {
    const canvas = canvasRef.current;
    const parent = canvas?.parentElement;
    if (!canvas || !parent) return;
    const paint = () => {
      const rect = parent.getBoundingClientRect();
      paintScene(canvas, rect.width, rect.height, {
        heroes,
        selectedHeroId,
        hover,
        worldName,
        dimensionNo,
        facilities,
      });
    };
    paint();
    const observer = new ResizeObserver(paint);
    observer.observe(parent);
    let cancelled = false;
    if (typeof document !== "undefined" && document.fonts?.ready) {
      void document.fonts.ready.then(() => {
        if (!cancelled) paint();
      });
    }
    return () => {
      cancelled = true;
      observer.disconnect();
    };
  }, [heroes, selectedHeroId, hover, worldName, dimensionNo, facilities]);

  const updateEdges = useCallback(() => {
    const el = scrollerRef.current;
    if (!el) return;
    const left = el.scrollLeft > 4;
    const right = el.scrollLeft + el.clientWidth < el.scrollWidth - 4;
    setEdges((prev) => (prev.left === left && prev.right === right ? prev : { left, right }));
  }, []);

  useEffect(() => {
    updateEdges();
    const el = scrollerRef.current;
    if (!el) return;
    const observer = new ResizeObserver(updateEdges);
    observer.observe(el);
    return () => observer.disconnect();
  }, [updateEdges]);

  const toLogical = (clientX: number, clientY: number) => {
    const wrap = canvasRef.current?.parentElement;
    if (!wrap) return null;
    const rect = wrap.getBoundingClientRect();
    if (rect.width <= 0 || rect.height <= 0) return null;
    return { x: ((clientX - rect.left) / rect.width) * W, y: ((clientY - rect.top) / rect.height) * H };
  };

  const targetAt = (clientX: number, clientY: number): string | null => {
    const point = toLogical(clientX, clientY);
    if (!point) return null;
    const living = heroes.filter((hero) => hero.alive);
    const slots = orderedSlots(living, selectedHeroId);
    for (let i = slots.length - 1; i >= 0; i--) {
      const slot = slots[i]!;
      if (Math.abs(point.x - slot.x) <= 27 && point.y >= slot.y - 56 && point.y <= slot.y + 28) {
        return `hero:${slot.hero.id}`;
      }
    }
    for (const pad of PADS) {
      if (point.x >= pad.x && point.y >= pad.y && point.x <= pad.x + pad.w && point.y <= pad.y + pad.h) {
        return `pad:${pad.id}`;
      }
    }
    return null;
  };

  const activatePad = (id: string) => {
    const hasSelected = heroes.some((hero) => hero.id === selectedHeroId && hero.alive);
    if (id === "expedition") startExpedition();
    else if (id === "plaza") openOverlay("summon");
    else if (id === "smithy") openOverlay("smithy");
    else if (id === "synthesis") openOverlay("synthesis");
    else if (id === "promotion") openOverlay("promotion");
    else if (id === "archive") openOverlay("memorial");
    else if (id === "mess") openOverlay("gift");
    else if (id === "yard") {
      if (selectedHeroId && hasSelected) {
        assignStation(selectedHeroId, "training");
        showHint("Stationed at the Training Yard.");
      } else {
        showHint("Select a hero first, then tap the Training Yard to station them.");
      }
    } else if (id === "quarters") {
      if (selectedHeroId && hasSelected) {
        setTerrace(selectedHeroId, 3);
        showHint("Moved to the High Keep quarters.");
      } else {
        showHint("Select a hero first, then tap the Quarters to move them to the High Keep.");
      }
    }
  };

  const onPointerDown = (event: React.PointerEvent<HTMLDivElement>) => {
    if (event.pointerType === "mouse" && event.button !== 0) return;
    const target = targetAt(event.clientX, event.clientY);
    if (!target) return;
    if (target.startsWith("hero:")) {
      selectHero(target.slice(5));
      return;
    }
    activatePad(target.slice(4));
  };

  const onPointerMove = (event: React.PointerEvent<HTMLDivElement>) => {
    if (event.pointerType === "touch") return;
    const next = targetAt(event.clientX, event.clientY);
    setHover((prev) => (prev === next ? prev : next));
  };

  const latestLog = log[log.length - 1];
  const living = heroes.filter((hero) => hero.alive);
  const selected = living.find((hero) => hero.id === selectedHeroId);

  const primary: { label: string; sub: string; icon: typeof Landmark; run: () => void; className: string }[] = [
    { label: "Tower", sub: "Deploy", icon: Landmark, run: () => openOverlay("tower"), className: "m-btn-primary" },
    { label: "Summon", sub: "Recruit", icon: Sparkles, run: () => openOverlay("summon"), className: "m-btn-cyan" },
    { label: "Shift", sub: "+8 hours", icon: FastForward, run: advanceShift, className: "m-btn-gold" },
  ];

  const secondary: { label: string; icon: typeof Hammer; run: () => void; title: string }[] = [
    { label: "Craft", icon: Hammer, run: () => openOverlay("craft"), title: "Workshops: recipes and skill books" },
    { label: "Bonds", icon: HeartHandshake, run: () => openOverlay("relations"), title: "Courtyard bonds and comfort" },
    { label: "Codex", icon: Library, run: () => openOverlay("codex"), title: "Codex: zones, engravings, atlas and deeds" },
    { label: "Memorial", icon: BookMarked, run: () => openOverlay("memorial"), title: "Memorial Archive" },
    { label: "Synthesis", icon: FlaskConical, run: () => openOverlay("synthesis"), title: "Synthesis Chamber" },
    { label: "Promotion", icon: TrendingUp, run: () => openOverlay("promotion"), title: "Promotion Chamber" },
    { label: "Smithy", icon: Anvil, run: () => openOverlay("smithy"), title: "Smithy: forge the selected hero's weapon" },
    { label: "Gift", icon: Gift, run: () => openOverlay("gift"), title: "Gifting Pavilion" },
    { label: "Altar", icon: Hexagon, run: fuseStones, title: "Composition Altar: fuse 300 gold into a stone (80%)" },
  ];

  return (
    <div className="flex h-full min-h-0 flex-col">
      <div
        className={cx(
          "relative min-h-0 flex-1 touch-none select-none overflow-hidden",
          hover ? "cursor-pointer" : "cursor-default",
        )}
        onPointerDown={onPointerDown}
        onPointerMove={onPointerMove}
        onPointerLeave={() => setHover(null)}
      >
        <canvas
          ref={canvasRef}
          className="absolute inset-0 h-full w-full touch-none"
          aria-label="Moebius citadel — three terraces with heroes and facilities"
        />
      </div>

      <div className="shrink-0 border-t border-line bg-surface/95">
        {/* Latest log line / contextual hint */}
        <div className="flex h-7 items-center gap-2 border-b border-line/70 bg-bg/70 px-3 font-mono text-[11px]" aria-live="polite">
          {hint ? (
            <>
              <Info size={13} className="shrink-0 text-gold" aria-hidden="true" />
              <span className="min-w-0 truncate text-gold">{hint}</span>
            </>
          ) : (
            <>
              <span className={cx("shrink-0 font-semibold uppercase tracking-wider", TONE_TEXT[latestLog?.tone ?? "info"])}>
                {latestLog ? "Log" : "Citadel"}
              </span>
              <span className="min-w-0 truncate text-muted">
                {latestLog?.text ?? "The citadel is listening."}
              </span>
            </>
          )}
        </div>

        {/* Action dock */}
        <div className="flex flex-col gap-2 p-2 md:flex-row md:items-center">
          <div className="grid shrink-0 grid-cols-3 gap-1.5 md:flex md:gap-2">
            {primary.map((item) => {
              const Icon = item.icon;
              return (
                <button
                  key={item.label}
                  type="button"
                  onClick={item.run}
                  title={item.label === "Shift" ? "Advance an eight-hour work shift" : item.label === "Tower" ? "Choose a floor and deploy" : "Summoning Plaza"}
                  className={cx("m-btn flex-col gap-0.5 px-2 py-1.5 md:flex-row md:gap-2 md:px-4", item.className)}
                >
                  <span className="flex items-center gap-1.5">
                    <Icon size={16} aria-hidden="true" />
                    <span className="text-lg leading-none md:text-xl">{item.label}</span>
                  </span>
                  <span className="font-sans text-[10px] font-semibold normal-case leading-none tracking-normal text-current opacity-70 md:text-[11px]">
                    {item.sub}
                  </span>
                </button>
              );
            })}
          </div>

          <span className="hidden h-8 w-px shrink-0 bg-line md:block" aria-hidden="true" />

          <div className="relative min-w-0 flex-1">
            <div
              ref={scrollerRef}
              onScroll={updateEdges}
              className="m-scroll-x flex items-center gap-1.5 overflow-x-auto scroll-smooth"
              role="group"
              aria-label="Citadel facilities"
            >
              {secondary.map((item) => {
                const Icon = item.icon;
                return (
                  <button
                    key={item.label}
                    type="button"
                    onClick={item.run}
                    title={item.title}
                    className="m-btn m-btn-sm shrink-0 gap-1.5 px-3 text-base"
                  >
                    <Icon size={15} aria-hidden="true" /> {item.label}
                  </button>
                );
              })}
            </div>
            {edges.right ? (
              <div
                className="m-fade-r-deck pointer-events-none absolute inset-y-0 right-0 flex w-12 items-center justify-end pr-1"
                aria-hidden="true"
              >
                <ChevronRight size={18} className="m-anim-pulse text-cyan" />
              </div>
            ) : null}
            {edges.left ? (
              <div
                className="m-fade-l-deck pointer-events-none absolute inset-y-0 left-0 flex w-9 items-center justify-start pl-0.5"
                aria-hidden="true"
              >
                <ChevronLeft size={16} className="text-muted" />
              </div>
            ) : null}
          </div>
        </div>

        {/* Selected hero summary (desktop) */}
        {selected ? (
          <div className="hidden items-center justify-between gap-3 border-t border-line/60 px-3 py-1 font-mono text-[11px] text-muted md:flex">
            <span className="min-w-0 truncate">
              Selected <span className="text-cyan">{selected.name}</span> · {"★".repeat(Math.max(1, Math.min(6, selected.star)))} · Lv{" "}
              {selected.level} · {selected.weapon} · dur {Math.round(selected.weaponDurability)}
            </span>
            <span className="shrink-0 truncate">
              {living.length} living · {log.length} log entries · tap a hero to open their dossier
            </span>
          </div>
        ) : null}
      </div>
    </div>
  );
}

export type { FacilityId };
