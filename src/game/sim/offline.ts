import { advanceHours } from "@/game/sim/clock";
import { rationCost } from "@/game/sim/economy";
import { tryAdvanceClass } from "@/game/sim/classes";
import type { GameSnapshot, Hero } from "@/game/types";
import { xpToNext, starCap } from "@/game/balance";

const MAX_REAL_MS = 24 * 60 * 60 * 1000;

function copy(hero: Hero): Hero {
  return { ...hero, skills: { ...hero.skills }, injuries: [...hero.injuries], traits: [...hero.traits], aptitudes: { ...hero.aptitudes } };
}

function bump(hero: Hero): Hero {
  let next = hero;
  let guard = 0;
  while (next.xp >= xpToNext(next.level) && next.level < starCap(next.star) && guard < 8) {
    next = { ...next, xp: next.xp - xpToNext(next.level), level: next.level + 1 };
    guard += 1;
  }
  return tryAdvanceClass(next);
}

/** 1 real hour = 3 in-world hours. Cap 24 real hours. Stop before a starvation wipe. */
export function catchUp(state: GameSnapshot, now = Date.now()): GameSnapshot {
  const last = state.lastSeen || now;
  const real = Math.max(0, Math.min(MAX_REAL_MS, now - last));
  const inWorldHours = (real / 3600000) * 3;
  const shifts = Math.floor(inWorldHours / 8);
  if (shifts <= 0) return { ...state, lastSeen: now };
  let gold = state.gold;
  let clock = { day: state.day, hour: state.hour };
  let heroes = state.heroes.map(copy);
  let applied = 0;
  let hungry = false;
  const yard = state.facilities.find((entry) => entry.id === "yard")?.level ?? 1;
  for (let i = 0; i < shifts; i++) {
    const living = heroes.filter((hero) => hero.alive);
    const cost = rationCost(living.length);
    if (gold < cost) {
      hungry = true;
      break;
    }
    gold -= cost;
    clock = advanceHours(clock.day, clock.hour, 8);
    heroes = heroes.map((hero) => {
      if (!hero.alive) return hero;
      let next = copy(hero);
      next.stress = Math.max(0, next.stress - 4);
      if (next.station === "training") {
        next.xp += (18 + Math.floor(next.strength / 4)) * yard;
        const top = Object.entries(next.skills).sort((a, b) => b[1] - a[1])[0];
        if (top) next.skills = { ...next.skills, [top[0]]: top[1] + 1 };
      } else if (next.station === "mess") {
        next.stress = Math.max(0, next.stress - 6);
        next.loyalty = Math.min(100, next.loyalty + 1);
      } else if (next.station === "infirmary" && next.injuries.length) {
        next.injuries = next.injuries.slice(0, -1);
      }
      return bump(next);
    });
    applied += 1;
  }
  return {
    ...state,
    ...clock,
    gold,
    heroes,
    lastSeen: now,
    log: [
      ...state.log.slice(-38),
      {
        id: `L${clock.day}-${clock.hour}-off`,
        tone: hungry ? "bad" : "info",
        text: hungry
          ? `Offline catch-up stopped after ${applied} shifts. The mess is empty. No one was left to die.`
          : `While you were gone, ${applied} shifts passed. Training held. No emergencies were resolved for you.`,
      },
    ],
  };
}
