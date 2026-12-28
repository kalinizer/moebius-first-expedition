import { ENGRAVINGS } from "@/game/content/engravings";
import { composeName } from "@/game/content/phonemes";
import { professionForStar } from "@/game/content/professions";
import { LEVEL_GROWTH, asStar, starCap, xpToNext } from "@/game/balance";
import { rngFromMaster } from "@/game/rng";
import type { Archetype, Dimension, Hero, StarRank } from "@/game/types";

const PALETTES: Record<string, [string, string, string, string]> = {
  ash: ["#c4a484", "#4a3b32", "#6b7280", "#d6d3d1"],
  frost: ["#e7d3c4", "#dbeafe", "#38bdf8", "#94a3b8"],
  ochre: ["#d4a574", "#7c4a1e", "#b45309", "#fbbf24"],
  ink: ["#8d6e63", "#111827", "#1f2937", "#a78bfa"],
  bone: ["#f3e5d0", "#e7e5e4", "#d6d3d1", "#f43f5e"],
  moss: ["#c4b39a", "#3f6212", "#4d7c0f", "#34d399"],
};

function clamp(n: number, a: number, b: number): number {
  return Math.max(a, Math.min(b, n));
}

/** Spend XP and grant deterministic archetype-weighted stat growth per level. */
export function levelUpHero(hero: Hero): Hero {
  let next = hero;
  let guard = 0;
  while (next.xp >= xpToNext(next.level) && next.level < starCap(next.star) && guard < 20) {
    const growth = LEVEL_GROWTH[next.archetype];
    next = {
      ...next,
      xp: next.xp - xpToNext(next.level),
      level: next.level + 1,
      strength: next.strength + growth.strength,
      dexterity: next.dexterity + growth.dexterity,
      intelligence: next.intelligence + growth.intelligence,
      stamina: next.stamina + growth.stamina,
    };
    guard += 1;
  }
  return next;
}

export function createHero(
  masterSeed: string,
  summonIndex: number,
  star: StarRank,
  dimensions: Dimension[],
  anomaly = false,
): Hero {
  const rng = rngFromMaster(masterSeed, "HERO", summonIndex);
  const dimension =
    dimensions[rng.int(Math.max(dimensions.length, 1))] ??
    ({
      id: 1935,
      name: "Townia",
      magic: "Spatial Rifts",
      catastrophe: "Celestial Harvest",
      collapseTicks: 80,
      phonemeKey: "ash",
      pigment: "ash",
      factionBias: "Exile",
    } satisfies Dimension);

  const profession = professionForStar(rng, star);
  const engraving = rng.pick(ENGRAVINGS);
  const pigment = PALETTES[dimension.pigment] ?? PALETTES.ash!;
  const factionRoll = rng.next();
  const faction =
    factionRoll < 0.72
      ? dimension.factionBias
      : rng.pick(["Loyalist", "Rebel", "Exile"] as const);

  const archetype: Archetype = anomaly ? "melee" : profession.archetype;
  let strength = 6 + star * 3 + rng.int(7);
  let dexterity = 6 + star * 3 + rng.int(7);
  let intelligence = 6 + star * 3 + rng.int(7);
  let stamina = 6 + star * 3 + rng.int(7);
  if (archetype === "melee") strength += 4;
  if (archetype === "ranged") dexterity += 4;
  if (archetype === "magic") intelligence += 4;
  if (archetype === "support") stamina += 3;

  const aptitudes = {
    smith: 8 + rng.int(33),
    wood: 8 + rng.int(33),
    alchemy: 8 + rng.int(33),
    cook: 8 + rng.int(33),
    tactics: 8 + rng.int(33),
  };
  if (/smith|kiln/i.test(profession.lineage)) aptitudes.smith = Math.min(100, aptitudes.smith + 30);

  const skills: Record<string, number> = anomaly
    ? { sword: 8, shield: 4, pain: 4, composure: 6 }
    : {
        [profession.skill]: star * 3 + 2,
        pain: 1 + star,
        composure: 1 + star,
      };

  const growth = anomaly ? 6 : asStar(star + rng.int(3));

  return {
    id: `H${summonIndex}`,
    name: composeName(rng, dimension.phonemeKey),
    epithet: anomaly ? "Self-Aware Anomaly" : profession.name,
    homeDimensionId: dimension.id,
    homeWorld: dimension.name,
    faction,
    profession: anomaly ? "Fallen Ranker" : profession.name,
    archetype,
    star,
    growthCeiling: asStar(Math.min(6, growth)),
    level: 1,
    xp: 0,
    isAnomaly: anomaly,
    strength,
    dexterity,
    intelligence,
    stamina,
    loyalty: anomaly ? 62 : 40 + rng.int(21),
    stress: rng.int(9),
    composure: anomaly ? 78 : clamp(35 + star * 8 + rng.int(8), 0, 100),
    sanity: 100,
    originMemory: star >= 3 ? 0.45 : 0,
    injuries: [],
    traits: anomaly ? ["Appraisal Eye"] : [profession.trait],
    engraving: engraving.name,
    engravingAwake: star >= 4,
    lineage: anomaly ? "collapsed lobby" : profession.lineage,
    aptitudes,
    skills,
    weapon: anomaly ? "Notched Longsword" : profession.weapon,
    weaponDurability: 100,
    weaponMaker: "Unknown",
    terrace: 1,
    station: "idle",
    bondedWith: null,
    swornEnemy: null,
    className: "",
    palette: pigment,
    look: { body: rng.int(5), hair: rng.int(5), mark: rng.int(5) },
    bio: anomaly
      ? `A ranker who woke inside a 1-star body, torn from a lobby that no longer exists. Home echo: ${dimension.name}.`
      : `${profession.name} of ${dimension.name}, pulled mid-life during the ${dimension.catastrophe}.`,
    alive: true,
  };
}
