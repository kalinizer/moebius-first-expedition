import type { Faction } from "@/game/types";

/** Six apocalypses that consume a dying dimension. */
export const CATASTROPHES: string[] = [
  "Abyssal Rift",
  "Dragon Civil War",
  "Eternal Blizzard",
  "Clockwork Plague",
  "Mana Drought",
  "Celestial Harvest",
];

/** Six dominant magic paradigms, cycled with the atlas. */
export const MAGICS: string[] = [
  "Mana Circuits",
  "Aura Breathing",
  "Spirit Pacts",
  "Runic Alchemy",
  "Bloodline Arts",
  "Spatial Rifts",
];

/** Six short pigment words. Hero palettes key off these, not random hex. */
export const PIGMENTS: string[] = ["ash", "frost", "ochre", "ink", "bone", "moss"];

export const FACTIONS: Faction[] = ["Loyalist", "Rebel", "Exile"];
