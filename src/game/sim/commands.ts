import { CE, COMBAT_TUNING } from "@/game/balance";
import type { ArrowResult, CombatUnit, GameSnapshot } from "@/game/types";

function clone<T>(value: T): T {
  return JSON.parse(JSON.stringify(value)) as T;
}

function dist(ax: number, ay: number, bx: number, by: number): number {
  return Math.hypot(ax - bx, ay - by);
}

function fail(state: GameSnapshot, reason: string): { state: GameSnapshot; result: ArrowResult } {
  return { state: { ...state, notice: reason }, result: { ok: false, reason } };
}

export function withSlow(state: GameSnapshot, on: boolean): GameSnapshot {
  const combat = state.combat;
  if (!combat || combat.status !== "live") return state;
  if (on === combat.slowMo) return state;
  if (!on) return { ...state, combat: { ...combat, slowMo: false } };
  if (combat.ce < CE.slowmoStart) return { ...state, notice: "Not enough Command Energy." };
  return {
    ...state,
    notice: null,
    combat: {
      ...combat,
      slowMo: true,
      ce: combat.ce - CE.slowmoStart,
      log: [...combat.log.slice(-79), "Tactical slow-mo. The heartbeat drops."],
    },
  };
}

export function withArrow(
  state: GameSnapshot,
  heroId: string,
  x: number,
  y: number,
): { state: GameSnapshot; result: ArrowResult } {
  const combat = state.combat;
  if (!combat || combat.status !== "live") return fail(state, "No live expedition.");
  if (combat.ce < CE.arrow) return fail(state, "Not enough Command Energy.");
  const units = clone(combat.units);
  const unit = units.find((entry) => entry.heroId === heroId && entry.hp > 0);
  if (!unit) return fail(state, "That hero cannot take the order.");

  const ally = units.find((entry) => entry.heroId && entry.heroId === unit.bondedWith && entry.hp > 0);
  let tag: string | undefined;
  if (unit.panicked || (unit.stress > COMBAT_TUNING.panicStress && unit.composure < COMBAT_TUNING.panicComposure)) {
    tag = "[Panicked]";
  }
  else if (unit.loyalty < 32 && unit.composure > 58) tag = "[Distrusts Master]";
  else if (ally && ally.hp / ally.maxHp < 0.3) {
    const now = dist(unit.x, unit.y, ally.x, ally.y);
    const later = dist(x, y, ally.x, ally.y);
    if (later > now + 2) tag = "[Protecting Ally]";
  }

  const nextUnits: CombatUnit[] = units.map((entry) => {
    if (entry.id !== unit.id) return entry;
    if (tag) return { ...entry, refusal: tag, order: null };
    return { ...entry, refusal: null, order: { x, y } };
  });
  const line = tag ? `${unit.name} refuses ${tag}` : `${unit.name} takes the arrow.`;
  return {
    state: {
      ...state,
      notice: null,
      combat: {
        ...combat,
        // Refused orders stay free: the squad decides on its own, CE is untouched.
        ce: tag ? combat.ce : combat.ce - CE.arrow,
        units: nextUnits,
        log: [...combat.log.slice(-23), line],
      },
    },
    result: { ok: true, tag },
  };
}

export function withRally(state: GameSnapshot, x: number, y: number): GameSnapshot {
  const combat = state.combat;
  if (!combat || combat.status !== "live") return state;
  if (combat.ce < CE.rally) return { ...state, notice: "Not enough Command Energy." };
  const units = combat.units.map((unit) => {
    if (unit.side !== "hero" || unit.hp <= 0) return unit;
    if (dist(unit.x, unit.y, x, y) > 16) return unit;
    return { ...unit, refusal: null, stress: Math.max(0, unit.stress - 20) };
  });
  return {
    ...state,
    notice: null,
    combat: {
      ...combat,
      ce: combat.ce - CE.rally,
      units,
      rally: { x, y, t: 6 },
      log: [...combat.log.slice(-79), "Rally flare. Panic breaks in the ring."],
    },
  };
}

export function withEvacuate(state: GameSnapshot): GameSnapshot {
  const combat = state.combat;
  if (!combat || combat.status !== "live") return state;
  if (combat.ce < CE.evacuate) return { ...state, notice: "Not enough Command Energy." };
  return {
    ...state,
    notice: null,
    combat: {
      ...combat,
      ce: combat.ce - CE.evacuate,
      portal: { x: 8, y: 50, t: 4 },
      log: [...combat.log.slice(-79), "Evacuate. Four seconds. Anyone left is lost."],
    },
  };
}

export function withFocus(state: GameSnapshot, x: number, y: number): GameSnapshot {
  const combat = state.combat;
  if (!combat || combat.status !== "live") return state;
  if (combat.ce < 30) return { ...state, notice: "Not enough Command Energy." };
  const units = combat.units.map((unit) => {
    if (unit.side !== "hero" || unit.hp <= 0 || unit.structure) return unit;
    if (unit.panicked || (unit.stress > COMBAT_TUNING.panicStress && unit.composure < COMBAT_TUNING.panicComposure)) {
      return { ...unit, refusal: "[Panicked]" };
    }
    return { ...unit, order: { x, y }, refusal: null };
  });
  return {
    ...state,
    notice: null,
    combat: {
      ...combat,
      ce: combat.ce - 30,
      units,
      log: [...combat.log.slice(-79), "Focus fire. The squad shares one arrow."],
    },
  };
}

export function withTonic(state: GameSnapshot): GameSnapshot {
  const combat = state.combat;
  if (!combat || combat.status !== "live") return state;
  if ((state.bag?.tonics ?? 0) <= 0) return { ...state, notice: "No field tonics." };
  const units = clone(combat.units);
  const hurt = units
    .filter((unit) => unit.side === "hero" && !unit.structure && unit.hp > 0)
    .sort((a, b) => a.hp / a.maxHp - b.hp / b.maxHp)[0];
  if (!hurt) return state;
  hurt.hp = Math.min(hurt.maxHp, hurt.hp + hurt.maxHp * 0.3);
  return {
    ...state,
    bag: { ...state.bag, tonics: state.bag.tonics - 1 },
    notice: null,
    combat: { ...combat, units, log: [...combat.log.slice(-79), `Tonic on ${hurt.name}.`] },
  };
}
