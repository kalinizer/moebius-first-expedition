import { FACILITY_META, HOUSING_CAP, STARTING } from "@/game/balance";
import { mixHash } from "@/game/rng";
import type { Difficulty, GameSnapshot, Hero } from "@/game/types";
import { buildAtlas } from "@/game/sim/atlas";
import { linkBonds } from "@/game/sim/bonds";
import { pullBanner } from "@/game/sim/gacha";

function freshSeed(raw?: string): string {
  const trimmed = raw?.trim();
  if (trimmed) return trimmed.slice(0, 32);
  if (typeof crypto !== "undefined" && typeof crypto.getRandomValues === "function") {
    const buf = new Uint8Array(4);
    crypto.getRandomValues(buf);
    return `S${Array.from(buf, (byte) => byte.toString(16).padStart(2, "0")).join("")}`;
  }
  return `S${Date.now().toString(16)}`;
}

function forceAnomaly(hero: Hero): Hero {
  return {
    ...hero,
    isAnomaly: true,
    profession: "Fallen Ranker",
    epithet: "Self-Aware Anomaly",
    archetype: "melee",
    traits: ["Appraisal Eye"],
    growthCeiling: 6,
    loyalty: 62,
    composure: 78,
    lineage: "collapsed lobby",
  };
}

export function createNewGame(difficulty: Difficulty, seedRaw?: string): GameSnapshot {
  const seed = freshSeed(seedRaw);
  const dimensions = buildAtlas(seed);
  const home = dimensions[0];
  let state: GameSnapshot = {
    version: 1,
    seed,
    seedNum: mixHash([seed]).toString(),
    difficulty,
    accountLabel: `Seed ${seed.slice(0, 8)}`,
    dimensionNo: home?.id ?? 0,
    worldName: home?.name ?? "Townia",
    fairyName: "Iselle",
    day: STARTING.day,
    hour: STARTING.hour,
    gold: STARTING.gold,
    gems: STARTING.gems,
    housingCap: HOUSING_CAP,
    lobbyStress: 5,
    renown: 0,
    stones: STARTING.stones,
    summonIndex: 0,
    heroes: [],
    relics: [],
    facilities: FACILITY_META.map((facility) => ({ id: facility.id, level: 1 })),
    dimensions,
    log: [
      {
        id: "L1-6-0",
        tone: "info",
        text: `Iselle: Master, ${home?.name ?? "the citadel"} answers. This seed does not rewind.`,
      },
    ],
    screen: "citadel",
    overlay: null,
    selectedHeroId: null,
    synthHostId: null,
    synthFodderIds: [],
    promo: null,
    summonFlash: null,
    combat: null,
    debrief: null,
    iselleStep: 0,
    forgedBonus: 0,
    notice: null,
    highestFloor: 0,
    selectedFloor: 1,
    party: [],
    bag: { scrap: 4, timber: 2, reagent: 2, essence: 0, pages: 0, tonics: 0 },
    relations: [],
    lastSeen: Date.now(),
    deeds: [],
    library: [],
    dailyRun: false,
  };

  for (let i = 0; i < STARTING.levy; i++) {
    state = pullBanner(state, "normal", true).state;
  }
  if (difficulty === "unmeasurable" && !state.heroes.some((hero) => hero.isAnomaly) && state.heroes[0]) {
    state = {
      ...state,
      heroes: state.heroes.map((hero, index) => (index === 0 ? forceAnomaly(hero) : hero)),
    };
  }
  const heroes = linkBonds(state.heroes);
  return {
    ...state,
    heroes,
    summonFlash: null,
    selectedHeroId: heroes[0]?.id ?? null,
    overlay: null,
  };
}
