import type { Rng } from "@/game/rng";
import type { Archetype } from "@/game/types";

export interface ProfessionDef {
  name: string;
  starMin: number;
  starMax: number;
  archetype: Archetype;
  weapon: string;
  trait: string;
  skill: string;
  lineage: string;
}

export const PROFESSIONS: ProfessionDef[] = [
  {
    name: "Furrow Hand",
    starMin: 1,
    starMax: 1,
    archetype: "support",
    weapon: "Billhook",
    trait: "Harvest Patience",
    skill: "composure",
    lineage: "tenant furrow kin",
  },
  {
    name: "Mud Levy",
    starMin: 1,
    starMax: 2,
    archetype: "melee",
    weapon: "Pitchfork",
    trait: "Pack Shoulder",
    skill: "spear",
    lineage: "conscript ditch line",
  },
  {
    name: "Hedge Cutter",
    starMin: 1,
    starMax: 2,
    archetype: "melee",
    weapon: "Pruning Knife",
    trait: "Low Thrust",
    skill: "dagger",
    lineage: "orchard knife clan",
  },
  {
    name: "Fen Slinger",
    starMin: 1,
    starMax: 2,
    archetype: "ranged",
    weapon: "Sling Staff",
    trait: "Mud Eye",
    skill: "bow",
    lineage: "fen walker blood",
  },
  {
    name: "Palisade Private",
    starMin: 2,
    starMax: 2,
    archetype: "melee",
    weapon: "Tower Shield",
    trait: "Gate Brace",
    skill: "shield",
    lineage: "garrison levy house",
  },
  {
    name: "Kiln Hand",
    starMin: 2,
    starMax: 3,
    archetype: "support",
    weapon: "Smith Hammer",
    trait: "Heat Memory",
    skill: "composure",
    lineage: "kiln-hand smith line",
  },
  {
    name: "Road Fletcher",
    starMin: 2,
    starMax: 3,
    archetype: "ranged",
    weapon: "Ash Longbow",
    trait: "Wind Notch",
    skill: "bow",
    lineage: "border fletcher house",
  },
  {
    name: "Vein Striker",
    starMin: 2,
    starMax: 3,
    archetype: "melee",
    weapon: "Pick-Sword",
    trait: "Stone Lung",
    skill: "sword",
    lineage: "deep-vein smith kin",
  },
  {
    name: "Night Courier",
    starMin: 2,
    starMax: 3,
    archetype: "ranged",
    weapon: "Cloak Dagger",
    trait: "Soft Step",
    skill: "stealth",
    lineage: "market shadow lineage",
  },
  {
    name: "Banner Sergeant",
    starMin: 3,
    starMax: 4,
    archetype: "support",
    weapon: "Standard Spear",
    trait: "Steady Voice",
    skill: "spear",
    lineage: "officer banner house",
  },
  {
    name: "Pyre Chanter",
    starMin: 3,
    starMax: 4,
    archetype: "magic",
    weapon: "Ember Staff",
    trait: "Ash Tongue",
    skill: "fire",
    lineage: "pyre cloister",
  },
  {
    name: "Formula Adept",
    starMin: 3,
    starMax: 4,
    archetype: "magic",
    weapon: "Spell Slate",
    trait: "Ink Burn",
    skill: "mana",
    lineage: "scriptorium collegium",
  },
  {
    name: "Glass Oath Knight",
    starMin: 3,
    starMax: 4,
    archetype: "melee",
    weapon: "Glass-Edged Sword",
    trait: "Oath Fracture",
    skill: "sword",
    lineage: "oath-sworn glass line",
  },
  {
    name: "Breath Warden",
    starMin: 4,
    starMax: 6,
    archetype: "ranged",
    weapon: "Hollow Spear",
    trait: "Held Breath",
    skill: "breath",
    lineage: "high-spire duelists",
  },
  {
    name: "Chapel Shield Saint",
    starMin: 4,
    starMax: 5,
    archetype: "support",
    weapon: "Relic Kite",
    trait: "Unbroken Guard",
    skill: "shield",
    lineage: "chapel smith-saints",
  },
  {
    name: "Mere Archmage",
    starMin: 4,
    starMax: 7,
    archetype: "magic",
    weapon: "Tide Circlet",
    trait: "Still Formula",
    skill: "mana",
    lineage: "mere arch-collegium",
  },
];

export function professionForStar(rng: Rng, star: number): ProfessionDef {
  const pool = PROFESSIONS.filter((job) => job.starMin <= star && star <= job.starMax);
  return rng.pick(pool.length > 0 ? pool : PROFESSIONS);
}
