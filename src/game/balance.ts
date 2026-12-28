import type { Difficulty, FacilityId, StarRank } from "./types";

export const SAVE_KEY = "moebius-ironman-v1";

export const LEVEL_CAP: Record<number, number> = {
  1: 10,
  2: 25,
  3: 45,
  4: 70,
  5: 90,
  6: 99,
  7: 99,
};

export const HOUSING_CAP = 8;

export const SUMMON_COST = { normal: 1000, advanced: 500 } as const;

export const STARTING = {
  gold: 6500,
  gems: 520,
  stones: 2,
  day: 1,
  hour: 6,
  levy: 5,
} as const;

/** 1★ 2★ 3★ 4★ */
export const BANNER_RATES: Record<
  Difficulty,
  { normal: number[]; advanced: number[] }
> = {
  standard: {
    normal: [0.84, 0.149, 0.01, 0.001],
    advanced: [0.55, 0.32, 0.11, 0.02],
  },
  hardcore: {
    normal: [0.88, 0.114, 0.0058, 0.0002],
    advanced: [0.65, 0.28, 0.065, 0.005],
  },
  unmeasurable: {
    normal: [0.94, 0.0589, 0.001, 0.0001],
    advanced: [0.78, 0.195, 0.0245, 0.0005],
  },
};

export const CE = {
  max: 100,
  regen: 4,
  slowmoStart: 5,
  slowmoPerSec: 8,
  arrow: 25,
  rally: 40,
  evacuate: 80,
} as const;

export const SYNTH = {
  statFraction: 0.45,
  sanityPerFodder: 14,
  lobbyPanic: 11,
  loyaltyHit: 6,
} as const;

export const PROMO_STONE_COST: Record<number, number> = {
  1: 1,
  2: 2,
  3: 3,
  4: 4,
  5: 5,
  6: 6,
};

export const FACILITY_META: {
  id: FacilityId;
  name: string;
  terrace: 1 | 2 | 3;
  blurb: string;
}[] = [
  { id: "plaza", name: "Summoning Plaza", terrace: 1, blurb: "Normal and Advanced banners. Zero clones." },
  { id: "barracks", name: "Rookie Barracks", terrace: 1, blurb: "Eight beds. Overcrowding sparks brawls." },
  { id: "yard", name: "Training Yard", terrace: 1, blurb: "Weapon drills. Veterans double rookie gain." },
  { id: "archive", name: "Memorial Archive", terrace: 1, blurb: "Enshrine the fallen. Grief eases." },
  { id: "mess", name: "Mess Hall", terrace: 2, blurb: "Rations, loyalty, injury rest." },
  { id: "smithy", name: "Smithy", terrace: 2, blurb: "Heat-zone forge. Over-stat weapons." },
  { id: "alchemy", name: "Alchemy Bench", terrace: 2, blurb: "Tonics that cut stress and mend burns." },
  { id: "altar", name: "Composition Altar", terrace: 2, blurb: "Fuse scraps into Attribute Stones." },
  { id: "synthesis", name: "Synthesis Chamber", terrace: 2, blurb: "Sacrifice fodder. Sanity bleeds." },
  { id: "quarters", name: "Vanguard Quarters", terrace: 3, blurb: "High Keep beds. Loyalty climbs." },
  { id: "arena", name: "Sparring Arena", terrace: 3, blurb: "Settle sworn enemies." },
  { id: "tactics", name: "Tactical Post", terrace: 3, blurb: "Squad leaders read the field." },
  { id: "promotion", name: "Promotion Chamber", terrace: 3, blurb: "Blackout trial. Doors or a corpse." },
  { id: "gifting", name: "Gifting Pavilion", terrace: 3, blurb: "Gold gifts. Trust is purchased slowly." },
];

export function xpToNext(level: number): number {
  return 36 + level * 22;
}

export function starCap(star: number): number {
  return LEVEL_CAP[star] ?? 10;
}

export function asStar(n: number): StarRank {
  const c = Math.max(1, Math.min(7, Math.round(n)));
  return c as StarRank;
}

export const INJURY_POOL = [
  "Fractured Rib",
  "Maimed Sword-Arm",
  "Mana Burn",
  "Concussion",
  "Deep Laceration",
  "Sprained Knee",
] as const;

export const FLOOR_TIME = [0, 150, 160, 180] as const;

/** Fixed combat step. Every simulation tick advances by exactly this much. */
export const COMBAT_STEP = 1 / 60;

/** Combat pacing and psychological tuning. Pure constants; the sim is deterministic. */
export const COMBAT_TUNING = {
  maxCatchUp: 0.25,
  maxTicksPerCall: 60,
  moveFactor: 1.5,
  meleeCooldown: 0.7,
  rangedCooldown: 0.85,
  heavyBlowFrac: 0.04,
  heavyBlowStress: 8,
  hitStress: 1,
  lowHpFrac: 0.35,
  lowHpStressPerSec: 5,
  lowHpSpikeStress: 6,
  allyDeathStress: 6,
  allyDeathSanity: 2,
  allyDeathComposure: 5,
  bondedDeathStress: 16,
  bondedDeathSanity: 10,
  bondedDeathComposure: 10,
  terrorStress: 90,
  terrorComposurePerSec: 2.5,
  hitMemorySec: 1.2,
  threatRange: 26,
  outOfFireStressPerSec: 3,
  calmComposurePerSec: 0.8,
  rallyStressPerSec: 30,
  rallySanityPerSec: 0.6,
  rallyComposurePerSec: 1.5,
  calmStressPerSec: 1.2,
  calmSanityPerSec: 0.25,
  improvisedAtkMult: 0.6,
  improvisedStressPerSec: 1.5,
  panicStress: 78,
  panicComposure: 40,
  panicReleaseStress: 58,
  extractionGoldFactor: 0.5,
  extractXpFactor: 0.6,
  xpClearBase: 12,
  xpPerFloor: 10,
  xpBossBonus: 20,
  injuryModerateHp: 0.7,
  injuryHeavyHp: 0.35,
  injuryLightChance: 0.3,
  heroHpBase: 130,
  heroHpStamina: 5.5,
  heroHpStar: 16,
  heroHpInjury: 14,
  heroDefStamina: 0.6,
  heroDefStar: 1.5,
  heroSpeedBase: 7,
  heroSpeedDex: 0.12,
  meleeAtk: 1.35,
  rangedAtk: 1.3,
  magicAtk: 1.45,
  supportAtk: 0.65,
  defenseFactor: 0.4,
  strikeVariance: 0.15,
  dodgeChance: 0.16,
  swordShieldMitigation: 0.88,
  galeBonus: 1.15,
  formulaBonus: 1.15,
  intermediateSwordBonus: 1.12,
  dragonSlayerBonus: 1.25,
  pierceDefFactor: 0.4,
} as const;

export const OBJECTIVE_LABELS: Record<string, string> = {
  annihilation: "Annihilation",
  siege: "Siege Defense",
  escort: "Escort",
  infiltrate: "Infiltration",
  subjugation: "Boss Subjugation",
};

/** Archetype-weighted, deterministic stat growth granted per level. */
export const LEVEL_GROWTH: Record<"melee" | "ranged" | "magic" | "support", { strength: number; dexterity: number; intelligence: number; stamina: number }> = {
  melee: { strength: 3, dexterity: 1, intelligence: 0, stamina: 2 },
  ranged: { strength: 1, dexterity: 3, intelligence: 0, stamina: 1 },
  magic: { strength: 0, dexterity: 1, intelligence: 3, stamina: 1 },
  support: { strength: 1, dexterity: 1, intelligence: 2, stamina: 2 },
};

export const DIFFICULTY_LABEL: Record<Difficulty, string> = {
  standard: "Standard",
  hardcore: "Hardcore",
  unmeasurable: "Unmeasurable",
};
