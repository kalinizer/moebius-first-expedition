import { useEffect, useRef, useState } from "react";
import {
  Crosshair,
  Crown,
  DoorOpen,
  FlaskRound,
  Hourglass,
  Megaphone,
  MousePointer2,
  Play,
  ShieldAlert,
  Sparkles,
  Swords,
} from "lucide-react";
import { CE } from "@/game/balance";
import { useGame } from "@/game/store";
import type { CombatState, CombatUnit, Hero } from "@/game/types";
import { cx, firstName, formatClock, objectiveLabel } from "@/components/game/ui";

const C = {
  bg: "#06090e",
  line: "#2b3544",
  fg: "#e8eef6",
  muted: "#8b9bb0",
  cyan: "#38bdf8",
  gold: "#fbbf24",
  emerald: "#34d399",
  crimson: "#f43f5e",
  violet: "#a78bfa",
} as const;

const FONT_MONO = '"IBM Plex Mono", ui-monospace, monospace';

const OBJECTIVE_TONE: Record<string, string> = {
  annihilation: "border-crimson/50 bg-crimson/10 text-crimson",
  siege: "border-gold/50 bg-gold/10 text-gold",
  escort: "border-emerald/50 bg-emerald/10 text-emerald",
  infiltrate: "border-violet/50 bg-violet/10 text-violet",
  subjugation: "border-crimson/50 bg-crimson/10 text-crimson",
  boss: "border-crimson/50 bg-crimson/10 text-crimson",
};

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
  const r = clamp(Math.round(parseInt(value.slice(0, 2), 16) * factor), 0, 255);
  const g = clamp(Math.round(parseInt(value.slice(2, 4), 16) * factor), 0, 255);
  const b = clamp(Math.round(parseInt(value.slice(4, 6), 16) * factor), 0, 255);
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

type FieldRect = { x: number; y: number; w: number; h: number };
type DragState = { startPx: number; startPy: number; px: number; py: number; moved: boolean };

function computeField(width: number, height: number, topH: number, botH: number): FieldRect {
  const padX = Math.max(8, Math.min(18, width * 0.02));
  const top = topH + 4;
  const bottom = height - botH - 4;
  return { x: padX, y: top, w: Math.max(10, width - padX * 2), h: Math.max(10, bottom - top) };
}

/** Durability may live on the unit (new sim field) or on the hero record; read both defensively. */
function unitDurability(unit: CombatUnit, hero: Hero | undefined): number | null {
  const extended = unit as CombatUnit & { durability?: number; weaponDurability?: number };
  const value = extended.durability ?? extended.weaponDurability ?? hero?.weaponDurability;
  return typeof value === "number" && Number.isFinite(value) ? value : null;
}

function drawChip(
  ctx: CanvasRenderingContext2D,
  text: string,
  centerX: number,
  centerY: number,
  tint: string,
  size: number,
  bounds: FieldRect,
  fill = "rgba(6, 9, 14, 0.92)",
): void {
  ctx.save();
  ctx.font = `600 ${size}px ${FONT_MONO}`;
  const tw = ctx.measureText(text).width;
  const padX = 6;
  const w = tw + padX * 2;
  const h = size + 8;
  const x = clamp(centerX - w / 2, bounds.x + 2, bounds.x + bounds.w - w - 2);
  const y = clamp(centerY - h / 2, bounds.y + 2, bounds.y + bounds.h - h - 2);
  roundRect(ctx, x, y, w, h, 4);
  ctx.fillStyle = fill;
  ctx.fill();
  ctx.strokeStyle = tint;
  ctx.lineWidth = 1;
  ctx.stroke();
  ctx.fillStyle = tint;
  ctx.textAlign = "left";
  ctx.textBaseline = "middle";
  ctx.fillText(text, x + padX, y + h / 2 + 0.5);
  ctx.restore();
}

function drawHpBar(ctx: CanvasRenderingContext2D, cx0: number, top: number, width: number, ratio: number, tint: string): void {
  const height = 4.5;
  const x = cx0 - width / 2;
  ctx.fillStyle = "rgba(6, 9, 14, 0.9)";
  ctx.fillRect(x - 1, top - 1, width + 2, height + 2);
  ctx.fillStyle = "rgba(43, 53, 68, 0.9)";
  ctx.fillRect(x, top, width, height);
  ctx.fillStyle = tint;
  ctx.fillRect(x, top, width * clamp(ratio, 0, 1), height);
}

function drawArrowHead(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  angle: number,
  size: number,
  color: string,
): void {
  ctx.save();
  ctx.translate(x, y);
  ctx.rotate(angle);
  ctx.fillStyle = color;
  ctx.beginPath();
  ctx.moveTo(0, 0);
  ctx.lineTo(-size, -size * 0.55);
  ctx.lineTo(-size * 0.7, 0);
  ctx.lineTo(-size, size * 0.55);
  ctx.closePath();
  ctx.fill();
  ctx.restore();
}

function drawFallen(ctx: CanvasRenderingContext2D, x: number, y: number, facing: 1 | -1, su: number, tint: string): void {
  ctx.save();
  ctx.globalAlpha = 0.4;
  ctx.translate(x, y - 3);
  ctx.rotate(facing * -1.35);
  ctx.fillStyle = "#2b3544";
  roundRect(ctx, -7 * su, -4 * su, 14 * su, 8 * su, 2.5 * su);
  ctx.fill();
  ctx.fillStyle = tint;
  ctx.beginPath();
  ctx.arc(-8 * su, 0, 3.6 * su, 0, Math.PI * 2);
  ctx.fill();
  ctx.restore();
}

function drawHeroUnit(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  unit: CombatUnit,
  hero: Hero | undefined,
  su: number,
  active: boolean,
  now: number,
): void {
  const [skin, hair, cloth, accent] = hero?.palette ?? ["#e2c4a4", "#3a2a1e", "#2f6f8f", C.cyan];
  const hpRatio = clamp(unit.hp / unit.maxHp, 0, 1);

  ctx.fillStyle = "rgba(0, 0, 0, 0.45)";
  ctx.beginPath();
  ctx.ellipse(x, y + 1, 10 * su, 3.2 * su, 0, 0, Math.PI * 2);
  ctx.fill();

  if (active) {
    ctx.strokeStyle = rgba(C.cyan, 0.35);
    ctx.lineWidth = 5 * su;
    ctx.beginPath();
    ctx.ellipse(x, y + 1, 13 * su, 4.6 * su, 0, 0, Math.PI * 2);
    ctx.stroke();
    ctx.strokeStyle = C.cyan;
    ctx.lineWidth = 1.8;
    ctx.beginPath();
    ctx.ellipse(x, y + 1, 13 * su, 4.6 * su, 0, 0, Math.PI * 2);
    ctx.stroke();
  }

  ctx.save();
  if (unit.flash > 0) {
    ctx.globalAlpha = 0.75;
    ctx.translate(Math.sin(now * 0.07 + x) * 1.8, 0);
  }

  // Legs
  ctx.fillStyle = shade(cloth, 0.55);
  ctx.fillRect(x - 4.4 * su, y - 9 * su, 3.2 * su, 9 * su);
  ctx.fillRect(x + 1.2 * su, y - 9 * su, 3.2 * su, 9 * su);
  // Torso
  roundRect(ctx, x - 6 * su, y - 24 * su, 12 * su, 15.6 * su, 2.2 * su);
  ctx.fillStyle = cloth;
  ctx.fill();
  ctx.strokeStyle = "rgba(6, 9, 14, 0.55)";
  ctx.lineWidth = 1;
  ctx.stroke();
  // Trim + belt
  ctx.fillStyle = accent;
  ctx.fillRect(x - 6 * su, y - 15.6 * su, 12 * su, 2.2 * su);
  if (hero?.look.body !== undefined) {
    ctx.fillStyle = accent;
    ctx.fillRect(x - 6 * su, y - 24 * su, 3 * su, 3.4 * su);
    ctx.fillRect(x + 3 * su, y - 24 * su, 3 * su, 3.4 * su);
  }
  // Arms
  ctx.fillStyle = shade(cloth, 0.72);
  ctx.fillRect(x - 8 * su, y - 22.6 * su, 2.5 * su, 10.6 * su);
  ctx.fillRect(x + 5.5 * su, y - 22.6 * su, 2.5 * su, 10.6 * su);
  ctx.fillStyle = skin;
  ctx.fillRect(x - 8 * su, y - 12.6 * su, 2.5 * su, 2.4 * su);
  ctx.fillRect(x + 5.5 * su, y - 12.6 * su, 2.5 * su, 2.4 * su);
  // Head
  roundRect(ctx, x - 4 * su, y - 32 * su, 8 * su, 8 * su, 1.8 * su);
  ctx.fillStyle = skin;
  ctx.fill();
  ctx.strokeStyle = "rgba(6, 9, 14, 0.5)";
  ctx.lineWidth = 1;
  ctx.stroke();
  // Hair
  ctx.fillStyle = hair;
  roundRect(ctx, x - 4.5 * su, y - 34.4 * su, 9 * su, 3.4 * su, 1.4 * su);
  ctx.fill();
  if (hero?.look.hair !== undefined && hero.look.hair % 2 === 1) {
    ctx.fillRect(x - 5 * su, y - 33 * su, 1.8 * su, 7.4 * su);
    ctx.fillRect(x + 3.2 * su, y - 33 * su, 1.8 * su, 7.4 * su);
  }
  // Eyes
  ctx.fillStyle = "#0b0f15";
  ctx.fillRect(x - 2.2 * su, y - 29.2 * su, 1.3 * su, 1.3 * su);
  ctx.fillRect(x + 0.9 * su, y - 29.2 * su, 1.3 * su, 1.3 * su);

  // Weapon by archetype
  const swinging = unit.anim === "attack" || unit.anim === "weapon_swing";
  const swing = swinging ? Math.sin(now * 0.028 + x * 0.1) * 0.55 : 0;
  ctx.lineCap = "round";
  if (unit.archetype === "ranged") {
    ctx.strokeStyle = accent;
    ctx.lineWidth = 1.9 * su;
    ctx.beginPath();
    ctx.arc(x + 8 * su, y - 19 * su, 8 * su, -1.1, 1.1);
    ctx.stroke();
    ctx.strokeStyle = rgba(C.fg, 0.65);
    ctx.lineWidth = 0.9 * su;
    ctx.beginPath();
    ctx.moveTo(x + 8 * su + Math.cos(-1.1) * 8 * su, y - 19 * su + Math.sin(-1.1) * 8 * su);
    ctx.lineTo(x + 8 * su + Math.cos(1.1) * 8 * su, y - 19 * su + Math.sin(1.1) * 8 * su);
    ctx.stroke();
  } else if (unit.archetype === "magic") {
    ctx.strokeStyle = "#8b6b4a";
    ctx.lineWidth = 1.8 * su;
    ctx.beginPath();
    ctx.moveTo(x + 9 * su, y - 3 * su);
    ctx.lineTo(x + 9 * su, y - 34 * su);
    ctx.stroke();
    ctx.fillStyle = accent;
    ctx.shadowColor = accent;
    ctx.shadowBlur = 9 * su;
    ctx.beginPath();
    ctx.arc(x + 9 * su, y - 35 * su, 3 * su, 0, Math.PI * 2);
    ctx.fill();
    ctx.shadowBlur = 0;
  } else if (unit.archetype === "support") {
    ctx.strokeStyle = "#8b6b4a";
    ctx.lineWidth = 1.7 * su;
    ctx.beginPath();
    ctx.moveTo(x + 9 * su, y - 3 * su);
    ctx.lineTo(x + 9 * su, y - 37 * su);
    ctx.stroke();
    ctx.fillStyle = accent;
    ctx.beginPath();
    ctx.moveTo(x + 9 * su, y - 37 * su);
    ctx.lineTo(x + 17 * su, y - 34.5 * su);
    ctx.lineTo(x + 9 * su, y - 31.5 * su);
    ctx.closePath();
    ctx.fill();
  } else {
    ctx.save();
    ctx.translate(x + 9.5 * su, y - 15 * su);
    ctx.rotate(-0.32 + swing);
    ctx.fillStyle = "#cfd8e3";
    ctx.fillRect(-1.1 * su, -22 * su, 2.2 * su, 22 * su);
    ctx.fillStyle = accent;
    ctx.fillRect(-3.2 * su, 0, 6.4 * su, 2.2 * su);
    ctx.fillRect(-1 * su, 2 * su, 2 * su, 4 * su);
    ctx.restore();
  }
  ctx.restore();

  // HP bar, name, refusal
  const barTop = y - 43 * su;
  drawHpBar(ctx, x, barTop, 30 * su, hpRatio, hpRatio < 0.3 ? C.crimson : hpRatio < 0.6 ? C.gold : C.emerald);
  if (active) {
    ctx.fillStyle = C.cyan;
    ctx.beginPath();
    ctx.moveTo(x, barTop - 9);
    ctx.lineTo(x - 4.5, barTop - 15);
    ctx.lineTo(x + 4.5, barTop - 15);
    ctx.closePath();
    ctx.fill();
  }
  ctx.save();
  ctx.font = `600 ${Math.max(9, 9.5 * su)}px ${FONT_MONO}`;
  ctx.textAlign = "center";
  ctx.textBaseline = "alphabetic";
  ctx.lineWidth = 2.6;
  ctx.strokeStyle = "rgba(5, 8, 13, 0.92)";
  const tag = firstName(unit.name);
  ctx.strokeText(tag, x, y + 12 * su);
  ctx.fillStyle = active ? C.cyan : C.fg;
  ctx.fillText(tag, x, y + 12 * su);
  ctx.restore();
  if (unit.refusal) {
    drawChip(ctx, unit.refusal, x, barTop - 26, C.crimson, 10, { x: 0, y: 0, w: 99999, h: 99999 });
  }
}

function drawEnemyUnit(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  unit: CombatUnit,
  su: number,
  now: number,
  bounds: FieldRect,
): void {
  const boss = Boolean(unit.boss);
  const s = su * (boss ? 1.62 : unit.star >= 3 ? 1.14 : 1);
  const hpRatio = clamp(unit.hp / unit.maxHp, 0, 1);
  const skin = boss ? "#a85a2a" : unit.archetype === "ranged" ? "#7c9a52" : "#6f9e4e";
  const cloth = boss ? "#7f1d25" : unit.archetype === "ranged" ? "#4a3a66" : "#6b4a2b";
  const accent = boss ? C.gold : "#e8eef6";

  // Boss aura
  if (boss) {
    const aura = ctx.createRadialGradient(x, y - 6, 2, x, y - 6, 46 * s);
    aura.addColorStop(0, rgba(C.crimson, 0.3));
    aura.addColorStop(1, rgba(C.crimson, 0));
    ctx.fillStyle = aura;
    ctx.beginPath();
    ctx.ellipse(x, y - 4, 44 * s, 16 * s, 0, 0, Math.PI * 2);
    ctx.fill();
  }

  ctx.fillStyle = "rgba(0, 0, 0, 0.45)";
  ctx.beginPath();
  ctx.ellipse(x, y + 1, 10 * s, 3.2 * s, 0, 0, Math.PI * 2);
  ctx.fill();

  ctx.save();
  if (unit.flash > 0) {
    ctx.globalAlpha = 0.75;
    ctx.translate(Math.sin(now * 0.08 + y) * 1.8, 0);
  }

  // Legs (bowed)
  ctx.fillStyle = shade(cloth, 0.6);
  ctx.fillRect(x - 5 * s, y - 8 * s, 3.4 * s, 8 * s);
  ctx.fillRect(x + 1.6 * s, y - 8 * s, 3.4 * s, 8 * s);
  // Hunched torso (leans toward heroes, facing -1)
  roundRect(ctx, x - 6.6 * s, y - 21 * s, 11.6 * s, 13.6 * s, 2.6 * s);
  ctx.fillStyle = cloth;
  ctx.fill();
  ctx.strokeStyle = "rgba(6, 9, 14, 0.55)";
  ctx.lineWidth = 1;
  ctx.stroke();
  // Leather straps
  ctx.strokeStyle = rgba(accent, boss ? 0.8 : 0.35);
  ctx.lineWidth = 1.5 * s;
  ctx.beginPath();
  ctx.moveTo(x - 5 * s, y - 19 * s);
  ctx.lineTo(x + 3.4 * s, y - 10 * s);
  ctx.stroke();
  // Head (set forward)
  roundRect(ctx, x - 8.4 * s, y - 29.6 * s, 8.6 * s, 8.6 * s, 2.4 * s);
  ctx.fillStyle = skin;
  ctx.fill();
  ctx.strokeStyle = "rgba(6, 9, 14, 0.5)";
  ctx.lineWidth = 1;
  ctx.stroke();
  // Pointed ears
  ctx.fillStyle = skin;
  for (const dir of [-1, 1] as const) {
    ctx.beginPath();
    ctx.moveTo(x - 4.2 * s + dir * 4.2 * s, y - 27 * s);
    ctx.lineTo(x - 4.2 * s + dir * 8.4 * s, y - 31 * s);
    ctx.lineTo(x - 4.2 * s + dir * 4.2 * s, y - 23.4 * s);
    ctx.closePath();
    ctx.fill();
  }
  // Eyes
  ctx.fillStyle = boss ? C.gold : "#f43f5e";
  ctx.fillRect(x - 6.6 * s, y - 26 * s, 1.8 * s, 1.5 * s);
  ctx.fillRect(x - 3.4 * s, y - 26 * s, 1.8 * s, 1.5 * s);
  // Tusks / teeth
  ctx.fillStyle = "#f1e7d0";
  ctx.fillRect(x - 6.6 * s, y - 22.8 * s, 1 * s, 1.6 * s);
  ctx.fillRect(x - 4.2 * s, y - 22.8 * s, 1 * s, 1.6 * s);
  // Crown for bosses
  if (boss) {
    ctx.fillStyle = C.gold;
    ctx.beginPath();
    ctx.moveTo(x - 8.6 * s, y - 29.6 * s);
    ctx.lineTo(x - 8.6 * s, y - 35 * s);
    ctx.lineTo(x - 6.6 * s, y - 32.4 * s);
    ctx.lineTo(x - 4.8 * s, y - 36 * s);
    ctx.lineTo(x - 3 * s, y - 32.4 * s);
    ctx.lineTo(x - 1 * s, y - 35 * s);
    ctx.lineTo(x - 1 * s, y - 29.6 * s);
    ctx.closePath();
    ctx.fill();
  }

  // Crude weapon
  const swinging = unit.anim === "attack" || unit.anim === "weapon_swing";
  const swing = swinging ? Math.sin(now * 0.03 + x) * 0.6 : 0;
  ctx.save();
  ctx.translate(x - 8.4 * s, y - 15 * s);
  ctx.rotate(0.35 - swing);
  ctx.fillStyle = "#8b6b4a";
  ctx.fillRect(-1 * s, 0, 2 * s, 12 * s);
  ctx.fillStyle = boss ? "#e8eef6" : "#b9c2cf";
  ctx.beginPath();
  ctx.moveTo(-1.4 * s, 0);
  ctx.lineTo(1.4 * s, 0);
  ctx.lineTo(2.6 * s, -11 * s);
  ctx.lineTo(-3.2 * s, -8 * s);
  ctx.closePath();
  ctx.fill();
  ctx.restore();
  ctx.restore();

  // HP bar + name
  const barTop = boss ? y - 60 * s : y - 39 * s;
  const barW = boss ? 52 * s : 28 * s;
  drawHpBar(ctx, x, barTop, barW, hpRatio, boss ? C.crimson : C.gold);
  ctx.save();
  ctx.font = `600 ${boss ? 11 : 8.5}px ${FONT_MONO}`;
  ctx.textAlign = "center";
  ctx.lineWidth = 2.6;
  ctx.strokeStyle = "rgba(5, 8, 13, 0.92)";
  const label = boss ? unit.name : unit.star >= 2 ? unit.name : "";
  if (label) {
    ctx.strokeText(label, x, y + 12 * s);
    ctx.fillStyle = boss ? C.crimson : C.muted;
    ctx.fillText(label, x, y + 12 * s);
  }
  ctx.restore();
  if (boss) {
    drawChip(ctx, "BOSS", x, barTop - 16, C.gold, 9.5, bounds);
  }
}

function drawBattlefield(
  canvas: HTMLCanvasElement,
  width: number,
  height: number,
  combat: CombatState,
  topH: number,
  botH: number,
  activeId: string | null,
  drag: DragState | null,
  heroLookup: Map<string, Hero>,
  now: number,
): FieldRect {
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  canvas.width = Math.max(1, Math.floor(width * dpr));
  canvas.height = Math.max(1, Math.floor(height * dpr));
  const ctx = canvas.getContext("2d");
  const field = computeField(width, height, topH, botH);
  if (!ctx) return field;
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

  // Stage backdrop
  ctx.fillStyle = "#070a10";
  ctx.fillRect(0, 0, width, height);

  // Battlefield ground
  const tint = /^#[0-9a-fA-F]{6}$/.test(combat.tint ?? "") ? (combat.tint as string) : "#1c1612";
  const ground = ctx.createLinearGradient(0, field.y, 0, field.y + field.h);
  ground.addColorStop(0, shade(tint, 2.0));
  ground.addColorStop(0.45, shade(tint, 1.25));
  ground.addColorStop(1, shade(tint, 0.82));
  ctx.fillStyle = ground;
  ctx.fillRect(field.x, field.y, field.w, field.h);

  // Mud ridges + puddles
  ctx.save();
  ctx.beginPath();
  ctx.rect(field.x, field.y, field.w, field.h);
  ctx.clip();
  for (let i = 0; i < 9; i++) {
    const y = field.y + field.h * (0.08 + i * 0.105);
    ctx.strokeStyle = i % 2 === 0 ? "rgba(0, 0, 0, 0.2)" : "rgba(232, 238, 246, 0.07)";
    ctx.lineWidth = i % 2 === 0 ? 2 : 1.4;
    ctx.beginPath();
    for (let x = field.x; x <= field.x + field.w; x += 18) {
      const yy = y + Math.sin((x - field.x) * 0.03 + i * 1.7) * 5;
      if (x === field.x) ctx.moveTo(x, yy);
      else ctx.lineTo(x, yy);
    }
    ctx.stroke();
  }
  for (let i = 0; i < 6; i++) {
    const px = field.x + field.w * (0.14 + i * 0.14);
    const py = field.y + field.h * (0.28 + ((i * 37) % 50) / 100);
    ctx.fillStyle = "rgba(56, 189, 248, 0.08)";
    ctx.beginPath();
    ctx.ellipse(px, py, field.w * 0.05, field.h * 0.018, 0, 0, Math.PI * 2);
    ctx.fill();
  }

  // Palisade along the goblin edge
  const stakeX = field.x + field.w - Math.max(18, Math.min(30, field.w * 0.028));
  const stakeW = Math.max(12, field.w * 0.02);
  for (let y = field.y + 6; y < field.y + field.h - 6; y += 21) {
    ctx.fillStyle = "#3d2c1d";
    ctx.fillRect(stakeX, y, stakeW, 20);
    ctx.strokeStyle = "rgba(0, 0, 0, 0.45)";
    ctx.lineWidth = 1;
    ctx.strokeRect(stakeX + 0.5, y + 0.5, stakeW - 1, 19);
    ctx.fillStyle = "#4c3724";
    ctx.beginPath();
    ctx.moveTo(stakeX, y + 1);
    ctx.lineTo(stakeX + stakeW / 2, y - 6);
    ctx.lineTo(stakeX + stakeW, y + 1);
    ctx.closePath();
    ctx.fill();
    ctx.fillStyle = "rgba(232, 238, 246, 0.08)";
    ctx.fillRect(stakeX + 2, y + 2, 2, 16);
  }
  ctx.fillStyle = "rgba(61, 44, 29, 0.9)";
  ctx.fillRect(stakeX - 2, field.y + field.h * 0.3, stakeW + 4, 5);
  ctx.fillRect(stakeX - 2, field.y + field.h * 0.72, stakeW + 4, 5);

  // Citadel threshold on the left edge
  ctx.fillStyle = "rgba(232, 238, 246, 0.08)";
  ctx.fillRect(field.x, field.y, 7, field.h);
  for (let y = field.y; y < field.y + field.h; y += 26) {
    ctx.fillStyle = "rgba(232, 238, 246, 0.16)";
    ctx.fillRect(field.x + 7, y, 4, 13);
  }

  ctx.restore();

  // Thin frame
  ctx.strokeStyle = rgba(C.line, 0.9);
  ctx.lineWidth = 1;
  ctx.strokeRect(field.x + 0.5, field.y + 0.5, field.w - 1, field.h - 1);

  // World ↔ pixel mapping helpers
  const fx = (wx: number) => field.x + (wx / 100) * field.w;
  const fy = (wy: number) => field.y + (wy / 100) * field.h;
  const su = clamp(field.h / 380, 0.85, 1.14);

  // Rally ring
  if (combat.rally) {
    const rx = field.w * 0.16;
    const ry = field.h * 0.16;
    const cx0 = fx(combat.rally.x);
    const cy0 = fy(combat.rally.y);
    const pulse = 0.86 + 0.1 * Math.sin(now * 0.006);
    ctx.save();
    ctx.fillStyle = rgba(C.gold, 0.07);
    ctx.beginPath();
    ctx.ellipse(cx0, cy0, rx, ry, 0, 0, Math.PI * 2);
    ctx.fill();
    ctx.strokeStyle = rgba(C.gold, 0.35);
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.ellipse(cx0, cy0, rx, ry, 0, 0, Math.PI * 2);
    ctx.stroke();
    ctx.strokeStyle = rgba(C.gold, 0.95);
    ctx.lineWidth = 2.2;
    ctx.setLineDash([9, 7]);
    ctx.lineDashOffset = -now * 0.02;
    ctx.beginPath();
    ctx.ellipse(cx0, cy0, rx * pulse, ry * pulse, 0, 0, Math.PI * 2);
    ctx.stroke();
    ctx.setLineDash([]);
    ctx.restore();
    drawChip(ctx, `RALLY ${combat.rally.t.toFixed(1)}s`, cx0, cy0 - ry - 2, C.gold, 10, field);
  }

  // Evacuation portal
  if (combat.portal) {
    const cx0 = fx(combat.portal.x);
    const cy0 = fy(combat.portal.y);
    const pw = Math.max(13, field.w * 0.026);
    const ph = Math.max(24, field.h * 0.1);
    const glow = ctx.createRadialGradient(cx0, cy0, 2, cx0, cy0, ph * 1.8);
    glow.addColorStop(0, rgba(C.emerald, 0.45));
    glow.addColorStop(1, rgba(C.emerald, 0));
    ctx.fillStyle = glow;
    ctx.beginPath();
    ctx.ellipse(cx0, cy0, ph * 1.4, ph * 1.7, 0, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = rgba(C.emerald, 0.28);
    ctx.beginPath();
    ctx.ellipse(cx0, cy0, pw, ph, 0, 0, Math.PI * 2);
    ctx.fill();
    ctx.strokeStyle = C.emerald;
    ctx.lineWidth = 2.2;
    ctx.stroke();
    ctx.fillStyle = rgba(C.emerald, 0.5);
    ctx.beginPath();
    ctx.ellipse(cx0 + Math.sin(now * 0.01) * 2, cy0, pw * 0.45, ph * 0.72, 0, 0, Math.PI * 2);
    ctx.fill();
    drawChip(ctx, `EXIT ${combat.portal.t.toFixed(1)}s`, cx0, cy0 + ph + 13, C.emerald, 10, field);
  }

  // Order arrows
  for (const unit of combat.units) {
    if (unit.side !== "hero" || unit.hp <= 0 || !unit.order) continue;
    const sx0 = fx(unit.x);
    const sy0 = fy(unit.y) - 12 * su;
    const ox = fx(unit.order.x);
    const oy = fy(unit.order.y);
    const activeOrder = unit.heroId === activeId;
    ctx.strokeStyle = rgba(C.cyan, activeOrder ? 0.75 : 0.4);
    ctx.lineWidth = activeOrder ? 2 : 1.4;
    ctx.setLineDash([6, 5]);
    ctx.beginPath();
    ctx.moveTo(sx0, sy0);
    ctx.lineTo(ox, oy);
    ctx.stroke();
    ctx.setLineDash([]);
    drawArrowHead(ctx, ox, oy, Math.atan2(oy - sy0, ox - sx0), 9, rgba(C.cyan, activeOrder ? 0.95 : 0.6));
    ctx.strokeStyle = rgba(C.cyan, activeOrder ? 0.85 : 0.45);
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.arc(ox, oy, 8, 0, Math.PI * 2);
    ctx.stroke();
  }

  // Units, painter-sorted by y so lower sprites overlap higher ones
  const ordered = [...combat.units].sort((a, b) => a.y - b.y || (a.side === "enemy" ? -1 : 1));
  for (const unit of ordered) {
    const x = fx(unit.x);
    const y = fy(unit.y);
    if (unit.hp <= 0) {
      drawFallen(ctx, x, y, unit.facing, unit.side === "enemy" ? su * (unit.boss ? 1.5 : 1) : su, unit.side === "hero" ? C.cyan : "#a16207");
      continue;
    }
    if (unit.side === "hero") {
      drawHeroUnit(ctx, x, y, unit, unit.heroId ? heroLookup.get(unit.heroId) : undefined, su, unit.heroId === activeId, now);
    } else {
      drawEnemyUnit(ctx, x, y, unit, su, now, field);
    }
  }

  // Ghost arrow while dragging
  if (drag) {
    const activeUnit = combat.units.find((unit) => unit.heroId === activeId && unit.hp > 0);
    const fromX = activeUnit ? fx(activeUnit.x) : field.x + field.w * 0.2;
    const fromY = activeUnit ? fy(activeUnit.y) - 18 * su : field.y + field.h * 0.5;
    const toX = clamp(drag.px, field.x, field.x + field.w);
    const toY = clamp(drag.py, field.y, field.y + field.h);
    const angle = Math.atan2(toY - fromY, toX - fromX);
    ctx.save();
    ctx.strokeStyle = rgba(C.cyan, 0.28);
    ctx.lineWidth = 9;
    ctx.lineCap = "round";
    ctx.beginPath();
    ctx.moveTo(fromX, fromY);
    ctx.lineTo(toX, toY);
    ctx.stroke();
    ctx.strokeStyle = C.cyan;
    ctx.lineWidth = 2.4;
    ctx.beginPath();
    ctx.moveTo(fromX, fromY);
    ctx.lineTo(toX, toY);
    ctx.stroke();
    drawArrowHead(ctx, toX, toY, angle, 13, C.cyan);
    ctx.strokeStyle = rgba(C.cyan, 0.9);
    ctx.lineWidth = 1.6;
    ctx.beginPath();
    ctx.arc(toX, toY, drag.moved ? 11 : 16, 0, Math.PI * 2);
    ctx.stroke();
    ctx.beginPath();
    ctx.moveTo(toX - 20, toY);
    ctx.lineTo(toX - 8, toY);
    ctx.moveTo(toX + 8, toY);
    ctx.lineTo(toX + 20, toY);
    ctx.moveTo(toX, toY - 20);
    ctx.lineTo(toX, toY - 8);
    ctx.moveTo(toX, toY + 8);
    ctx.lineTo(toX, toY + 20);
    ctx.stroke();
    ctx.restore();
    drawChip(
      ctx,
      drag.moved ? (activeId ? "RELEASE → SLOW-MO ARROW" : "NO LIVING TARGET") : "TAP → RALLY · DRAG → ARROW",
      clamp(toX, field.x + 100, field.x + field.w - 100),
      toY - 34,
      drag.moved ? C.cyan : C.gold,
      10,
      field,
    );
  }

  // Slow-motion cyan wash
  if (combat.slowMo) {
    ctx.fillStyle = rgba(C.cyan, 0.07);
    ctx.fillRect(0, 0, width, height);
  }

  return field;
}

export function CombatStage() {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const topRef = useRef<HTMLDivElement | null>(null);
  const deckRef = useRef<HTMLDivElement | null>(null);
  const dragRef = useRef<DragState | null>(null);
  const activeRef = useRef<string | null>(null);
  const heroMapRef = useRef<Map<string, Hero>>(new Map());
  const combat = useGame((state) => state.combat);
  const heroes = useGame((state) => state.heroes);
  const tonics = useGame((state) => state.bag?.tonics ?? 0);
  const combatTick = useGame((state) => state.combatTick);
  const setSlowMo = useGame((state) => state.setSlowMo);
  const issueArrow = useGame((state) => state.issueArrow);
  const rally = useGame((state) => state.rally);
  const evacuate = useGame((state) => state.evacuate);
  const focusFire = useGame((state) => state.focusFire);
  const useTonic = useGame((state) => state.useTonic);
  const [focus, setFocus] = useState<string | null>(null);

  // Keep a live lookup of hero records for palette/look/durability without putting them in selectors.
  const heroLookup = new Map<string, Hero>();
  for (const hero of heroes) heroLookup.set(hero.id, hero);
  heroMapRef.current = heroLookup;

  const squad = combat ? combat.units.filter((unit) => unit.side === "hero") : [];
  const livingHeroIds = squad.filter((unit) => unit.hp > 0).map((unit) => unit.heroId).filter(Boolean);
  const active: string | null =
    (focus && livingHeroIds.includes(focus) ? focus : null) ?? livingHeroIds[0] ?? null;
  activeRef.current = active;

  useEffect(() => {
    let raf = 0;
    let last = performance.now();
    const loop = (now: number) => {
      const dt = Math.min(0.05, (now - last) / 1000);
      last = now;
      const store = useGame.getState();
      const before = store.combat;
      if (before && before.status === "live") store.combatTick(dt);
      const current = useGame.getState().combat;
      const canvas = canvasRef.current;
      if (current && canvas) {
        const parent = canvas.parentElement;
        if (parent) {
          const rect = parent.getBoundingClientRect();
          if (rect.width > 1 && rect.height > 1) {
            drawBattlefield(
              canvas,
              rect.width,
              rect.height,
              current,
              topRef.current?.offsetHeight ?? 0,
              deckRef.current?.offsetHeight ?? 0,
              activeRef.current,
              dragRef.current,
              heroMapRef.current,
              now,
            );
          }
        }
      }
      if (current && current.status !== "live") return;
      raf = requestAnimationFrame(loop);
    };
    raf = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(raf);
  }, [combatTick]);

  if (!combat) return null;

  const ce = clamp(combat.ce, 0, CE.max);
  const live = combat.status === "live";
  const enemies = combat.units.filter((unit) => unit.side === "enemy");
  const enemiesAlive = enemies.filter((unit) => unit.hp > 0).length;
  const bossUnit = combat.bossName
    ? enemies.find((unit) => unit.boss && unit.hp > 0 && unit.name === combat.bossName) ?? null
    : null;
  const bossPct = bossUnit ? clamp((bossUnit.hp / bossUnit.maxHp) * 100, 0, 100) : 0;
  const refusals = squad.filter((unit) => unit.hp > 0 && unit.refusal);
  const activeUnit = squad.find((unit) => unit.heroId === active) ?? null;
  const latestLog = combat.log[combat.log.length - 1] ?? "";
  const timerTone = combat.timeLeft <= 15 ? "text-crimson" : combat.timeLeft <= 40 ? "text-gold" : "text-fg";
  const objectiveTone = OBJECTIVE_TONE[combat.objective] ?? "border-line bg-bg/60 text-fg";

  const toWorld = (clientX: number, clientY: number) => {
    const canvas = canvasRef.current;
    if (!canvas) return null;
    const rect = canvas.getBoundingClientRect();
    if (rect.width < 2 || rect.height < 2) return null;
    const field = computeField(rect.width, rect.height, topRef.current?.offsetHeight ?? 0, deckRef.current?.offsetHeight ?? 0);
    const px = clientX - rect.left;
    const py = clientY - rect.top;
    return {
      x: clamp(((px - field.x) / field.w) * 100, 0, 100),
      y: clamp(((py - field.y) / field.h) * 100, 0, 100),
      px,
      py,
      field,
    };
  };

  const actions: {
    id: string;
    label: string;
    cost: string;
    icon: typeof Megaphone;
    tone: string;
    disabled: boolean;
    reason: string | null;
    title: string;
    run: () => void;
  }[] = [
    {
      id: "rally",
      label: "Rally",
      cost: `${CE.rally} CE`,
      icon: Megaphone,
      tone: "m-btn-gold",
      disabled: !live || combat.ce < CE.rally,
      reason: combat.ce < CE.rally ? `Need ${CE.rally} CE for a rally` : null,
      title: "Drop a rally ring on the squad: −20 stress, breaks panic",
      run: () => rally(30, 50),
    },
    {
      id: "focus",
      label: "Focus",
      cost: "30 CE",
      icon: Crosshair,
      tone: "m-btn-cyan",
      disabled: !live || combat.ce < 30,
      reason: combat.ce < 30 ? "Need 30 CE for focus fire" : null,
      title: "Share one arrow: the whole squad pushes toward the enemy line",
      run: () => focusFire(70, 50),
    },
    {
      id: "tonic",
      label: "Tonic",
      cost: tonics > 0 ? `×${tonics} left` : "none left",
      icon: FlaskRound,
      tone: "m-btn-violet",
      disabled: !live || tonics <= 0,
      reason: tonics <= 0 ? "No field tonics — craft them at the Alchemy Bench" : null,
      title: "Heal the weakest living hero for 30% of their max HP",
      run: useTonic,
    },
    {
      id: "evacuate",
      label: "Evacuate",
      cost: `${CE.evacuate} CE`,
      icon: DoorOpen,
      tone: "m-btn-emerald",
      disabled: !live || combat.ce < CE.evacuate,
      reason: combat.ce < CE.evacuate ? `Need ${CE.evacuate} CE to evacuate` : null,
      title: "Open the portal for 4 seconds. Anyone not through is lost",
      run: evacuate,
    },
  ];

  return (
    <div className="relative h-full min-h-0 overflow-hidden bg-bg">
      <canvas
        ref={canvasRef}
        className="absolute inset-0 h-full w-full touch-none select-none"
        aria-label="Battlefield — drag for a slow-mo arrow, tap to rally"
        onPointerDown={(event) => {
          if (event.pointerType === "mouse" && event.button !== 0) return;
          const state = useGame.getState();
          if (!state.combat || state.combat.status !== "live") return;
          const p = toWorld(event.clientX, event.clientY);
          if (!p) return;
          try {
            event.currentTarget.setPointerCapture(event.pointerId);
          } catch {
            /* pointer capture is best-effort */
          }
          setSlowMo(true);
          dragRef.current = { startPx: p.px, startPy: p.py, px: p.px, py: p.py, moved: false };
        }}
        onPointerMove={(event) => {
          const drag = dragRef.current;
          if (!drag) return;
          const p = toWorld(event.clientX, event.clientY);
          if (!p) return;
          drag.px = p.px;
          drag.py = p.py;
          if (Math.hypot(p.px - drag.startPx, p.py - drag.startPy) > 18) drag.moved = true;
        }}
        onPointerUp={(event) => {
          const drag = dragRef.current;
          dragRef.current = null;
          try {
            if (event.currentTarget.hasPointerCapture(event.pointerId)) event.currentTarget.releasePointerCapture(event.pointerId);
          } catch {
            /* ignore */
          }
          setSlowMo(false);
          const state = useGame.getState();
          if (!state.combat || state.combat.status !== "live" || !drag) return;
          const p = toWorld(event.clientX, event.clientY);
          if (!p) return;
          const moved = drag.moved || Math.hypot(p.px - drag.startPx, p.py - drag.startPy) > 18;
          const target = activeRef.current;
          if (moved && target) issueArrow(target, p.x, p.y);
          else rally(p.x, p.y);
        }}
        onPointerCancel={() => {
          dragRef.current = null;
          setSlowMo(false);
        }}
      />

      {/* Slow-mo cyan frame + scanlines */}
      {combat.slowMo ? (
        <div className="m-anim-fade pointer-events-none absolute inset-0 z-10" aria-hidden="true">
          <div className="m-slowmo-frame absolute inset-0" />
          <div className="m-scanlines absolute inset-0 opacity-45" />
          <div className="absolute left-1/2 top-1/2 -translate-x-1/2 -translate-y-1/2 rounded-md border border-cyan/70 bg-bg/80 px-3 py-1.5 font-mono text-xs font-semibold uppercase tracking-[0.25em] text-cyan">
            Slow-mo 0.25×
          </div>
        </div>
      ) : null}

      {/* Top HUD */}
      <div ref={topRef} className="absolute inset-x-0 top-0 z-20 border-b border-line/80 bg-bg/90 backdrop-blur-sm">
        <div className="flex flex-wrap items-center gap-x-3 gap-y-1.5 px-2.5 py-2 md:px-4">
          <div className="flex min-w-0 flex-1 items-center gap-2">
            <span className="shrink-0 rounded-md border border-cyan/50 bg-cyan/10 px-2 py-1 font-mono text-[11px] font-semibold uppercase leading-none tracking-wider text-cyan">
              F{combat.floor}
            </span>
            <div className="min-w-0">
              <p className="truncate font-display text-xl font-semibold uppercase leading-none tracking-wide text-fg md:text-2xl">
                {combat.title}
              </p>
              <p className="mt-1 flex flex-wrap items-center gap-x-2 gap-y-1 font-mono text-[11px] leading-none">
                <span className={cx("inline-flex items-center gap-1 rounded-md border px-1.5 py-0.5 font-semibold uppercase tracking-wider", objectiveTone)}>
                  <Swords size={11} aria-hidden="true" /> {objectiveLabel(combat.objective)}
                </span>
                {combat.zone ? <span className="text-muted">{combat.zone}</span> : null}
                {combat.daily ? <span className="text-violet">Daily dungeon</span> : null}
              </p>
            </div>
          </div>
          <div className="flex shrink-0 items-center gap-2">
            <div className="text-right">
              <p className="font-mono text-[10px] uppercase tracking-[0.2em] text-muted">Time left</p>
              <p
                className={cx(
                  "font-display text-4xl font-bold leading-none tabular-nums md:text-5xl",
                  timerTone,
                  combat.timeLeft <= 15 && live && "m-anim-pulse",
                )}
              >
                {formatClock(combat.timeLeft)}
              </p>
            </div>
            <span
              className={cx(
                "inline-flex items-center gap-1.5 rounded-md border px-2 py-1.5 font-mono text-[11px] font-semibold uppercase leading-none",
                combat.slowMo ? "border-cyan bg-cyan/15 text-cyan" : "border-line bg-bg/60 text-muted",
              )}
            >
              {combat.slowMo ? <Hourglass size={13} aria-hidden="true" /> : <Play size={13} aria-hidden="true" />}
              {combat.slowMo ? "Slow-mo" : "Realtime"}
            </span>
          </div>
        </div>

        {/* Boss HP bar */}
        {bossUnit ? (
          <div className="border-t border-crimson/30 bg-crimson/5 px-2.5 py-1.5 md:px-4">
            <div className="flex items-center justify-between gap-2 font-mono text-[11px] leading-none">
              <span className="flex min-w-0 items-center gap-1.5 font-semibold uppercase tracking-wider text-crimson">
                <Crown size={13} className="shrink-0" aria-hidden="true" />
                <span className="truncate">Boss · {bossUnit.name}</span>
              </span>
              <span className="shrink-0 tabular-nums text-fg">
                {Math.ceil(Math.max(0, bossUnit.hp))}
                <span className="text-muted"> / {Math.ceil(bossUnit.maxHp)}</span>
              </span>
            </div>
            <div className="mt-1.5 h-3 overflow-hidden rounded-full border border-crimson/50 bg-bg">
              <div className="m-boss-bar h-full rounded-full transition-[width] duration-200" style={{ width: `${bossPct}%` }} />
            </div>
          </div>
        ) : null}

        {/* CE gauge + battle facts */}
        <div className="flex flex-wrap items-center gap-x-3 gap-y-1.5 border-t border-line/60 px-2.5 py-1.5 md:px-4">
          <div className="flex min-w-0 flex-1 basis-52 items-center gap-2">
            <span className="shrink-0 font-mono text-[11px] font-semibold uppercase tracking-wider text-cyan">CE</span>
            <div className="relative h-3 min-w-20 flex-1 overflow-hidden rounded-full border border-line bg-bg">
              <div
                className={cx("h-full rounded-full transition-[width] duration-150", combat.slowMo ? "bg-cyan/70" : "bg-cyan")}
                style={{ width: `${(ce / CE.max) * 100}%` }}
              />
              <span className="absolute inset-y-0 w-px bg-bg/80" style={{ left: "25%" }} aria-hidden="true" />
              <span className="absolute inset-y-0 w-px bg-bg/80" style={{ left: "40%" }} aria-hidden="true" />
              <span className="absolute inset-y-0 w-px bg-bg/80" style={{ left: "80%" }} aria-hidden="true" />
            </div>
            <span className="shrink-0 font-mono text-xs font-semibold tabular-nums leading-none text-fg">
              {Math.round(ce)}
              <span className="text-muted">/{CE.max}</span>
            </span>
            <span className="hidden shrink-0 font-mono text-[11px] leading-none text-muted sm:inline">
              {combat.slowMo ? `−${CE.slowmoPerSec}/s` : `+${Math.round(combat.ceRegen ?? CE.regen)}/s`}
            </span>
          </div>
          <span className="m-chip shrink-0 py-0.5">
            Enemies <span className="font-semibold text-fg">{enemiesAlive}/{enemies.length}</span>
          </span>
          {combat.fusions.length > 0 ? (
            <span className="m-chip hidden shrink-0 border-violet/50 py-0.5 text-violet sm:inline-flex">
              <Sparkles size={11} aria-hidden="true" /> {combat.fusions.length} fusion{combat.fusions.length === 1 ? "" : "s"}
            </span>
          ) : null}
        </div>
      </div>

      {/* Bottom command deck */}
      <div ref={deckRef} className="absolute inset-x-0 bottom-0 z-20 border-t border-line/80 bg-bg/90 backdrop-blur-sm">
        {/* Gesture hint */}
        <div className="flex items-center justify-between gap-2 border-b border-line/50 px-2.5 py-1 font-mono text-[11px] leading-none text-muted">
          <span className="flex min-w-0 items-center gap-1.5 truncate">
            <MousePointer2 size={12} className="shrink-0 text-cyan" aria-hidden="true" />
            <span className="truncate">
              Hold + drag: <span className="text-cyan">slow-mo arrow</span> · Tap: <span className="text-gold">rally</span>
            </span>
          </span>
          <span className="hidden shrink-0 text-cyan sm:inline">Target: {activeUnit ? firstName(activeUnit.name) : "—"}</span>
        </div>

        {/* Refusal status row + log tail */}
        <div className="flex flex-wrap items-center gap-x-2 gap-y-1 border-b border-line/50 px-2.5 py-1 font-mono text-[11px] leading-none">
          {refusals.length > 0 ? (
            <>
              <span className="inline-flex shrink-0 items-center gap-1 font-semibold uppercase tracking-wider text-crimson">
                <ShieldAlert size={12} aria-hidden="true" /> Refusals
              </span>
              {refusals.map((unit) => (
                <span
                  key={unit.id}
                  className="inline-flex items-center gap-1 rounded-md border border-crimson/60 bg-crimson/10 px-1.5 py-0.5 text-crimson"
                >
                  <span className="text-fg">{firstName(unit.name)}</span> {unit.refusal}
                </span>
              ))}
            </>
          ) : (
            <span className="inline-flex shrink-0 items-center gap-1 text-muted">
              <ShieldAlert size={12} className="text-emerald" aria-hidden="true" /> No refusals · every order obeyed
            </span>
          )}
          <span className="min-w-0 flex-1 truncate text-right text-muted" title={latestLog}>
            {latestLog}
          </span>
        </div>

        {/* Squad strip */}
        <div className="m-scroll-x flex gap-1.5 overflow-x-auto px-2.5 py-1.5 md:flex-wrap md:overflow-x-visible">
          {squad.map((unit) => {
            const hero = unit.heroId ? heroLookup.get(unit.heroId) : undefined;
            const durability = unitDurability(unit, hero);
            const hpRatio = clamp(unit.hp / unit.maxHp, 0, 1);
            const isActive = unit.heroId === active && unit.hp > 0;
            const fallen = unit.hp <= 0;
            return (
              <button
                key={unit.id}
                type="button"
                disabled={!unit.heroId || fallen}
                aria-pressed={isActive}
                title={fallen ? `${unit.name} has fallen` : `Focus ${unit.name}`}
                onClick={() => unit.heroId && unit.hp > 0 && setFocus(unit.heroId)}
                className={cx(
                  "flex min-h-12 w-[8.5rem] shrink-0 flex-col gap-1 rounded-lg border px-2 py-1.5 text-left font-mono text-[11px] leading-none transition-colors md:w-[9.75rem]",
                  isActive
                    ? "m-ring-cyan border-cyan bg-cyan/10"
                    : "border-line bg-surface/85 hover:border-cyan/50",
                  fallen && "opacity-45",
                )}
              >
                <span className="flex items-center justify-between gap-1">
                  <span className={cx("truncate font-sans text-sm font-semibold leading-none", isActive ? "text-cyan" : "text-fg")}>
                    {firstName(unit.name)}
                  </span>
                  <span className="shrink-0 text-gold">{"★".repeat(clamp(unit.star, 1, 5))}</span>
                </span>
                <span className="block h-1.5 w-full overflow-hidden rounded-full bg-bg">
                  <span
                    className={cx(
                      "block h-full rounded-full",
                      hpRatio < 0.3 ? "bg-crimson" : hpRatio < 0.6 ? "bg-gold" : "bg-emerald",
                    )}
                    style={{ width: `${hpRatio * 100}%` }}
                  />
                </span>
                <span className="flex items-center justify-between gap-1">
                  <span className={cx("font-semibold tabular-nums", fallen ? "text-crimson" : "text-fg")}>
                    {fallen ? "FALLEN" : `${Math.max(0, Math.round(unit.hp))}/${Math.round(unit.maxHp)} HP`}
                  </span>
                  <span className={cx("tabular-nums", unit.stress >= 70 ? "font-semibold text-crimson" : "text-muted")}>
                    ST {Math.round(unit.stress)}
                  </span>
                </span>
                <span className="flex items-center justify-between gap-1 text-muted">
                  <span
                    className={cx(
                      unit.improvised || (durability !== null && durability <= 0)
                        ? "font-semibold text-crimson"
                        : durability !== null && durability <= 25
                          ? "text-gold"
                          : "",
                    )}
                  >
                    {unit.improvised
                      ? "IMPROVISED"
                      : durability === null
                        ? "DUR —"
                        : durability <= 0
                          ? "IMPROVISED"
                          : `DUR ${Math.round(durability)}`}
                  </span>
                  <span className={cx("truncate", unit.refusal && "font-semibold text-crimson")}>
                    {unit.refusal ?? unit.weapon}
                  </span>
                </span>
              </button>
            );
          })}
        </div>

        {/* Actions */}
        <div className="grid grid-cols-2 gap-1.5 border-t border-line/50 p-2 sm:grid-cols-4">
          {actions.map((action) => {
            const Icon = action.icon;
            return (
              <button
                key={action.id}
                type="button"
                disabled={action.disabled}
                title={action.reason ?? action.title}
                onClick={action.run}
                className={cx("m-btn flex-col gap-0.5 px-2 py-1.5 sm:flex-row sm:gap-2 sm:px-3", action.tone)}
              >
                <span className="flex items-center gap-1.5">
                  <Icon size={16} aria-hidden="true" />
                  <span className="text-base leading-none sm:text-lg">{action.label}</span>
                </span>
                <span className="font-mono text-[10px] font-medium normal-case leading-none tracking-normal opacity-80">
                  {action.cost}
                </span>
              </button>
            );
          })}
        </div>
        {!live ? (
          <div className="border-t border-line/60 bg-elevated/60 px-2.5 py-1.5 text-center font-mono text-[11px] uppercase tracking-wider text-muted">
            Battle resolved · reviewing after-action report
          </div>
        ) : null}
      </div>
    </div>
  );
}
