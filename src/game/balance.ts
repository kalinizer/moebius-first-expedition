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

export const DIFFICULTY_LABEL: Record<Difficulty, string> = {
  standard: "Standard",
  hardcore: "Hardcore",
  unmeasurable: "Unmeasurable",
};
