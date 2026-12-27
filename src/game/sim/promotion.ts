import { PROMO_STONE_COST, asStar, starCap } from "@/game/balance";
import { rngFromMaster } from "@/game/rng";
import type { GameSnapshot, PromoStart } from "@/game/types";
import { bury } from "@/game/sim/memorial";

function clamp(n: number, a: number, b: number): number {
  return Math.max(a, Math.min(b, n));
}

const LINES = [
  "Muffled steel against the blast door.",
  "Heart rate climbing. Subject will not yield.",
  "Mana density spikes, then gutters.",
  "A name from the homeworld is spoken once.",
  "Impact. Then breathing. Then impact.",
  "The trial asks the question the Master cannot hear.",
];

export function beginPromotion(state: GameSnapshot, heroId: string): { state: GameSnapshot; result: PromoStart } {
  const hero = state.heroes.find((entry) => entry.id === heroId && entry.alive);
  if (!hero) return { state, result: { ok: false, reason: "That hero is already gone." } };
  if (hero.star >= 6) return { state, result: { ok: false, reason: "No further star is open in this prototype." } };
  if (hero.level < starCap(hero.star)) {
    return {
      state,
      result: { ok: false, reason: `Need level ${starCap(hero.star)} before the chamber will seal.` },
    };
  }
  const cost = PROMO_STONE_COST[hero.star] ?? 1;
  if (state.stones < cost) {
    return { state, result: { ok: false, reason: `Need ${cost} Attribute Stone${cost === 1 ? "" : "s"}.` } };
  }
  return {
    state: {
      ...state,
      stones: state.stones - cost,
      overlay: "promotion",
      notice: null,
      promo: {
        heroId,
        elapsed: 0,
        heart: 72,
        mana: 20,
        logs: ["Blast doors sealed. Camera signal blocked."],
        resolved: false,
        success: false,
      },
    },
    result: { ok: true },
  };
}

export function tickPromotion(state: GameSnapshot, realDt: number): GameSnapshot {
  const promo = state.promo;
  if (!promo || promo.resolved) return state;
  const elapsed = promo.elapsed + realDt;
  const rng = rngFromMaster(state.seed || "seed", "PROMO", Math.floor(elapsed * 4));
  const heart = clamp(96 + Math.sin(elapsed * 5) * 36 + rng.range(-8, 8), 60, 168);
  const mana = clamp(40 + Math.sin(elapsed * 2.2) * 28 + rng.range(-6, 10), 8, 96);
  const prevBucket = Math.floor(promo.elapsed / 1.3);
  const bucket = Math.floor(elapsed / 1.3);
  const logs = [...promo.logs];
  if (bucket > prevBucket) {
    const hero = state.heroes.find((entry) => entry.id === promo.heroId);
    logs.push(
      bucket % 2 === 0
        ? LINES[bucket % LINES.length]!
        : `Telemetry — ${hero?.homeWorld ?? "unknown world"}. ${LINES[(bucket + 3) % LINES.length]}`,
    );
  }

  if (elapsed < 8.5) {
    return { ...state, promo: { ...promo, elapsed, heart, mana, logs } };
  }

  const hero = state.heroes.find((entry) => entry.id === promo.heroId && entry.alive);
  if (!hero) {
    return {
      ...state,
      promo: { ...promo, elapsed, heart, mana, logs: [...logs, "No life signs."], resolved: true, success: false },
    };
  }
  const score = hero.composure * 0.4 + hero.sanity * 0.25 + hero.loyalty * 0.15 + hero.star * 4;
  const success = score > 62;
  if (!success) {
    const buried = bury(state, hero, 0, "Promotion Trial");
    return {
      ...buried,
      promo: {
        ...promo,
        elapsed,
        heart: 0,
        mana,
        logs: [...logs, "Doors open on an empty room."],
        resolved: true,
        success: false,
      },
    };
  }
  const risen = {
    ...hero,
    star: asStar(hero.star + 1),
    originMemory: clamp(hero.originMemory + 0.4, 0, 1),
    stress: clamp(hero.stress + 16, 0, 100),
    engravingAwake: true,
    skills: { ...hero.skills },
    injuries: [...hero.injuries],
    traits: [...hero.traits],
    aptitudes: { ...hero.aptitudes },
    palette: [...hero.palette] as typeof hero.palette,
    look: { ...hero.look },
  };
  return {
    ...state,
    heroes: state.heroes.map((entry) => (entry.id === hero.id ? risen : entry)),
    promo: {
      ...promo,
      elapsed,
      heart,
      mana,
      logs: [...logs, `${hero.name} steps out. ${risen.star}★. Origin memory tears open.`],
      resolved: true,
      success: true,
    },
    log: [
      ...state.log.slice(-39),
      {
        id: `L${state.day}-${state.hour}-${state.log.length}`,
        tone: "good",
        text: `${hero.name} survives the Promotion Chamber at ${risen.star}★.`,
      },
    ],
  };
}
