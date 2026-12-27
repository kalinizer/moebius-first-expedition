import { HOUSING_CAP, starCap, xpToNext } from "@/game/balance";
import { GIFTS } from "@/game/content/gifts";
import { rngFromMaster } from "@/game/rng";
import type { GameSnapshot, Hero, Station, Terrace } from "@/game/types";
import { advanceHours } from "@/game/sim/clock";
import { rationCost } from "@/game/sim/economy";
import { pullBanner } from "@/game/sim/gacha";
import { treatOne } from "@/game/sim/injuries";
import { lobbyBeat } from "@/game/sim/lobby";
import { tryAdvanceClass } from "@/game/sim/classes";

function clamp(n: number, a: number, b: number): number {
  return Math.max(a, Math.min(b, n));
}

function copy(hero: Hero): Hero {
  return {
    ...hero,
    skills: { ...hero.skills },
    injuries: [...hero.injuries],
    traits: [...hero.traits],
    aptitudes: { ...hero.aptitudes },
    palette: [...hero.palette] as Hero["palette"],
    look: { ...hero.look },
  };
}

function push(state: GameSnapshot, tone: GameSnapshot["log"][number]["tone"], text: string): GameSnapshot["log"] {
  return [...state.log.slice(-39), { id: `L${state.day}-${state.hour}-${state.log.length}`, tone, text }];
}

function bumpLevel(hero: Hero): Hero {
  let next = hero;
  let guard = 0;
  while (next.xp >= xpToNext(next.level) && next.level < starCap(next.star) && guard < 12) {
    next = { ...next, xp: next.xp - xpToNext(next.level), level: next.level + 1 };
    guard += 1;
  }
  return next;
}

function bumpTopSkill(skills: Record<string, number>): Record<string, number> {
  let best = "sword";
  let amount = -1;
  for (const [key, value] of Object.entries(skills)) {
    if (value > amount) {
      amount = value;
      best = key;
    }
  }
  return { ...skills, [best]: (skills[best] ?? 0) + 1 };
}

export function assignStation(state: GameSnapshot, heroId: string, station: Station): GameSnapshot {
  const hero = state.heroes.find((entry) => entry.id === heroId && entry.alive);
  if (!hero) return { ...state, notice: "No living hero selected." };
  return {
    ...state,
    notice: null,
    heroes: state.heroes.map((entry) => (entry.id === heroId ? { ...copy(entry), station } : entry)),
    log: push(state, "info", `${hero.name} assigned to ${station}.`),
  };
}

export function setTerrace(state: GameSnapshot, heroId: string, terrace: Terrace): GameSnapshot {
  const hero = state.heroes.find((entry) => entry.id === heroId && entry.alive);
  if (!hero) return { ...state, notice: "No living hero selected." };
  return {
    ...state,
    notice: null,
    heroes: state.heroes.map((entry) => (entry.id === heroId ? { ...copy(entry), terrace } : entry)),
    log: push(state, "info", `${hero.name} moves to terrace ${terrace}.`),
  };
}

export function advanceShift(state: GameSnapshot): GameSnapshot {
  const clock = advanceHours(state.day, state.hour, 8);
  const living = state.heroes.filter((hero) => hero.alive);
  const cost = rationCost(living.length);
  let gold = state.gold;
  let hungry = false;
  if (gold < cost) hungry = true;
  else gold -= cost;

  let heroes = state.heroes.map((hero) => {
    if (!hero.alive) return hero;
    let next = copy(hero);
    if (hungry) {
      next.stress = clamp(next.stress + 10, 0, 100);
      next.loyalty = clamp(next.loyalty - 4, 0, 100);
    } else {
      next.stress = clamp(next.stress - 7, 0, 100);
      if (next.terrace === 3) next.loyalty = clamp(next.loyalty + 2, 0, 100);
      if (next.terrace === 1) next.stress = clamp(next.stress + 1, 0, 100);
    }
    const yard = state.facilities.find((entry) => entry.id === "yard")?.level ?? 1;
    if (next.station === "training") {
      next.xp += (22 + Math.floor(next.strength / 4)) * yard;
      next.skills = bumpTopSkill(next.skills);
    } else if (next.station === "smithy") {
      next.weaponDurability = clamp(next.weaponDurability + 20, 0, 100);
    } else if (next.station === "infirmary" && next.injuries.length) {
      next = treatOne(next);
    } else if (next.station === "mess") {
      next.stress = clamp(next.stress - 8, 0, 100);
      next.loyalty = clamp(next.loyalty + 2, 0, 100);
    } else if (next.station === "alchemy") {
      next.stress = clamp(next.stress - 12, 0, 100);
    } else if (next.station === "tactics") {
      next.composure = clamp(next.composure + 2, 0, 100);
    }
    return tryAdvanceClass(bumpLevel(next));
  });

  let next: GameSnapshot = {
    ...state,
    ...clock,
    gold,
    heroes,
    notice: null,
    log: push(
      state,
      hungry ? "bad" : "info",
      hungry ? "The mess runs dry." : `Shift advances. Rations ${cost} gold. ${clockLabelSafe(clock.day, clock.hour)}`,
    ),
  };

  const aliveCount = next.heroes.filter((hero) => hero.alive).length;
  if (aliveCount < 3 && next.gold < 800) {
    const levied = pullBanner(next, "normal", true);
    next = levied.state;
    next = {
      ...next,
      log: [
        ...next.log.slice(-38),
        {
          id: `L${next.day}-${next.hour}-${next.log.length}`,
          tone: "gold",
          text: "Emergency Desperate Levy. A ragged 1★ steps out of the plaza.",
        },
      ],
    };
  }
  if (next.heroes.filter((hero) => hero.alive).length > HOUSING_CAP) {
    next = { ...next, lobbyStress: clamp(next.lobbyStress + 12, 0, 100) };
  }
  return lobbyBeat(next);
}

function clockLabelSafe(day: number, hour: number): string {
  return `Day ${day} · ${String(hour).padStart(2, "0")}:00`;
}

export function giftHero(state: GameSnapshot, heroId: string, giftId: string): GameSnapshot {
  const hero = state.heroes.find((entry) => entry.id === heroId && entry.alive);
  const gift = GIFTS.find((entry) => entry.id === giftId);
  if (!hero || !gift) return { ...state, notice: "Choose a hero and a gift." };
  if (gift.currency === "gold" && state.gold < gift.cost) return { ...state, notice: "Not enough gold." };
  if (gift.currency === "gems" && state.gems < gift.cost) return { ...state, notice: "Not enough gems." };
  const nextHero = copy(hero);
  nextHero.loyalty = clamp(nextHero.loyalty + gift.loyalty, 0, 100);
  nextHero.stress = clamp(nextHero.stress - gift.stress, 0, 100);
  return {
    ...state,
    gold: state.gold - (gift.currency === "gold" ? gift.cost : 0),
    gems: state.gems - (gift.currency === "gems" ? gift.cost : 0),
    notice: null,
    heroes: state.heroes.map((entry) => (entry.id === heroId ? nextHero : entry)),
    log: push(state, "gold", `${hero.name} accepts ${gift.name}. Loyalty ${Math.round(nextHero.loyalty)}.`),
  };
}

export function forgeCommit(state: GameSnapshot, quality: number): GameSnapshot {
  const hero = state.heroes.find((entry) => entry.id === state.selectedHeroId && entry.alive);
  if (!hero) return { ...state, notice: "Select a hero before the strike." };
  if (state.gold < 200) return { ...state, notice: "The smithy wants 200 gold." };
  const q = clamp(quality, 0, 1);
  const next = copy(hero);
  next.strength += Math.round(4 + q * 10);
  if (q > 0.66 && !next.weapon.startsWith("Masterwork")) next.weapon = `Masterwork ${next.weapon}`;
  next.weaponMaker = next.name;
  next.weaponDurability = 100;
  return {
    ...state,
    gold: state.gold - 200,
    forgedBonus: q,
    notice: null,
    heroes: state.heroes.map((entry) => (entry.id === hero.id ? next : entry)),
    log: push(state, "gold", `${next.name} finishes ${next.weapon}. Strike quality ${Math.round(q * 100)}%.`),
  };
}

export function fuseStones(state: GameSnapshot): GameSnapshot {
  if (state.gold < 300) return { ...state, notice: "Composition wants 300 gold." };
  const rng = rngFromMaster(state.seed || "seed", "ALTAR", state.stones + state.day);
  const success = rng.next() < 0.8;
  return {
    ...state,
    gold: state.gold - 300,
    stones: state.stones + (success ? 1 : 0),
    notice: null,
    log: push(
      state,
      success ? "good" : "bad",
      success ? "The altar yields an Attribute Stone." : "The altar cracks. The stone is lost.",
    ),
  };
}

export function spar(state: GameSnapshot, heroId: string): GameSnapshot {
  const hero = state.heroes.find((entry) => entry.id === heroId && entry.alive);
  if (!hero) return { ...state, notice: "No living hero selected." };
  if (!hero.swornEnemy) return { ...state, notice: "No sworn enemy." };
  const foe = state.heroes.find((entry) => entry.id === hero.swornEnemy);
  const heroes = state.heroes.map((entry) => {
    if (entry.id !== hero.id && entry.id !== hero.swornEnemy) return entry;
    const next = copy(entry);
    next.swornEnemy = null;
    if (entry.alive) {
      next.stress = clamp(next.stress - 8, 0, 100);
      next.loyalty = clamp(next.loyalty + 3, 0, 100);
    }
    return next;
  });
  return {
    ...state,
    heroes,
    notice: null,
    log: push(
      state,
      "info",
      foe ? `${hero.name} and ${foe.name} settle it in the arena. The feud is closed.` : `${hero.name} lays the feud down.`,
    ),
  };
}
