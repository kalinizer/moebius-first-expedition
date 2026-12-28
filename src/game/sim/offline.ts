import { advanceHours } from "@/game/sim/clock";
import { rationCost } from "@/game/sim/economy";
import { tryAdvanceClass } from "@/game/sim/classes";
import { levelUpHero } from "@/game/sim/heroes";
import type { Archetype, GameSnapshot, Hero, LogLine, Station } from "@/game/types";

const MAX_REAL_MS = 24 * 60 * 60 * 1000;
const MAX_SHIFTS = 9;
const DEFAULT_PALETTE: Hero["palette"] = ["#c4a484", "#4a3b32", "#6b7280", "#d6d3d1"];
const STATIONS: readonly Station[] = ["idle", "training", "smithy", "mess", "alchemy", "tactics", "infirmary"];
const ARCHETYPES: readonly Archetype[] = ["melee", "ranged", "magic", "support"];

function clamp(n: number, a: number, b: number): number {
  return Math.max(a, Math.min(b, n));
}

function num(value: unknown, fallback: number): number {
  return typeof value === "number" && Number.isFinite(value) ? value : fallback;
}

function text(value: unknown, fallback: string): string {
  return typeof value === "string" ? value : fallback;
}

function copy(hero: Hero): Hero {
  const source = (typeof hero === "object" && hero !== null ? hero : {}) as Partial<Hero>;
  const rawPalette = Array.isArray(source.palette) ? source.palette : [];
  const palette = [0, 1, 2, 3].map((index) => {
    const entry = rawPalette[index];
    return typeof entry === "string" ? entry : DEFAULT_PALETTE[index]!;
  }) as Hero["palette"];
  const rawLook = source.look && typeof source.look === "object" ? source.look : { body: 0, hair: 0, mark: 0 };
  const rawSkills = source.skills && typeof source.skills === "object" ? source.skills : {};
  const skills: Record<string, number> = {};
  for (const [key, value] of Object.entries(rawSkills)) {
    if (typeof value === "number" && Number.isFinite(value) && value >= 0) skills[key] = value;
  }
  const aptitudes = source.aptitudes && typeof source.aptitudes === "object"
    ? {
        smith: num(source.aptitudes.smith, 10),
        wood: num(source.aptitudes.wood, 10),
        alchemy: num(source.aptitudes.alchemy, 10),
        cook: num(source.aptitudes.cook, 10),
        tactics: num(source.aptitudes.tactics, 10),
      }
    : { smith: 10, wood: 10, alchemy: 10, cook: 10, tactics: 10 };
  const station = typeof source.station === "string" && STATIONS.includes(source.station as Station)
    ? (source.station as Station)
    : "idle";
  const archetype = typeof source.archetype === "string" && ARCHETYPES.includes(source.archetype as Archetype)
    ? (source.archetype as Archetype)
    : "melee";
  return {
    ...(source as Hero),
    id: text(source.id, ""),
    name: text(source.name, "Recruit"),
    alive: source.alive !== false,
    star: clamp(Math.round(num(source.star, 1)), 1, 7) as Hero["star"],
    level: clamp(Math.floor(num(source.level, 1)), 1, 99),
    xp: Math.max(0, num(source.xp, 0)),
    strength: Math.max(0, num(source.strength, 10)),
    stress: clamp(num(source.stress, 0), 0, 100),
    loyalty: clamp(num(source.loyalty, 50), 0, 100),
    composure: clamp(num(source.composure, 50), 0, 100),
    sanity: clamp(num(source.sanity, 100), 0, 100),
    originMemory: clamp(num(source.originMemory, 0), 0, 1),
    station,
    archetype,
    skills,
    injuries: Array.isArray(source.injuries) ? source.injuries.filter((entry): entry is string => typeof entry === "string") : [],
    traits: Array.isArray(source.traits) ? source.traits.filter((entry): entry is string => typeof entry === "string") : [],
    aptitudes,
    palette,
    look: {
      body: clamp(Math.trunc(num(rawLook.body, 0)), 0, 4),
      hair: clamp(Math.trunc(num(rawLook.hair, 0)), 0, 4),
      mark: clamp(Math.trunc(num(rawLook.mark, 0)), 0, 4),
    },
  };
}

function bump(hero: Hero): Hero {
  return tryAdvanceClass(levelUpHero(hero));
}

/** 1 real hour = 3 in-world hours. Cap 24 real hours (9 shifts). Stop before a starvation wipe. */
export function catchUp(state: GameSnapshot, now = Date.now()): GameSnapshot {
  const source = (typeof state === "object" && state !== null ? state : {}) as Partial<GameSnapshot>;
  const last =
    typeof source.lastSeen === "number" && Number.isFinite(source.lastSeen) && source.lastSeen > 0
      ? source.lastSeen
      : now;
  const real = Math.max(0, Math.min(MAX_REAL_MS, now - last));
  const inWorldHours = (real / 3600000) * 3;
  const shifts = Math.min(MAX_SHIFTS, Math.floor(inWorldHours / 8));
  const rawHeroes = Array.isArray(source.heroes) ? source.heroes : [];
  let heroes = rawHeroes
    .filter((hero): hero is Hero => typeof hero === "object" && hero !== null)
    .map(copy);
  const facilities = Array.isArray(source.facilities) ? source.facilities : [];
  const prevLog: LogLine[] = Array.isArray(source.log)
    ? source.log.filter((line): line is LogLine => typeof line === "object" && line !== null)
    : [];
  const startGold = Math.max(0, num(source.gold, 0));
  const startDay = Math.max(1, Math.floor(num(source.day, 1)));
  const startHour = ((Math.floor(num(source.hour, 0)) % 24) + 24) % 24;

  if (shifts <= 0) {
    return {
      ...(source as GameSnapshot),
      day: startDay,
      hour: startHour,
      gold: startGold,
      heroes,
      facilities: facilities as GameSnapshot["facilities"],
      log: prevLog,
      lastSeen: now,
    };
  }

  let gold = startGold;
  let clock = { day: startDay, hour: startHour };
  let applied = 0;
  let hungry = false;
  let yard = 1;
  for (const entry of facilities) {
    if (typeof entry === "object" && entry !== null && (entry as { id?: unknown }).id === "yard") {
      yard = clamp(Math.trunc(num((entry as { level?: unknown }).level, 1)), 1, 5);
      break;
    }
  }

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

  const line: LogLine = {
    id: `L${clock.day}-${clock.hour}-${prevLog.length}-off`,
    tone: hungry ? "bad" : "info",
    text: hungry
      ? `Offline catch-up stopped after ${applied} shifts. The mess is empty. No one was left to die.`
      : `While you were gone, ${applied} shifts passed. Training held. No emergencies were resolved for you.`,
  };

  return {
    ...(source as GameSnapshot),
    day: clock.day,
    hour: clock.hour,
    gold,
    heroes,
    lastSeen: now,
    log: [...prevLog.slice(-38), line],
  };
}
