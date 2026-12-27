import { CATASTROPHES, FACTIONS, MAGICS, PIGMENTS } from "@/game/content/dimensions";
import { PHONEME_KEYS, composeWorld } from "@/game/content/phonemes";
import { rngFromMaster } from "@/game/rng";
import type { Dimension } from "@/game/types";

export function buildAtlas(masterSeed: string): Dimension[] {
  const usedIds = new Set<number>();
  const usedNames = new Set<string>();
  const dimensions: Dimension[] = [];

  for (let i = 0; i < 48; i++) {
    const rng = rngFromMaster(masterSeed, "ATLAS", i);
    let id = 1000 + rng.int(9000);
    while (usedIds.has(id)) id = 1000 + ((id + 17) % 9000);
    usedIds.add(id);

    const phonemeKey = PHONEME_KEYS[i % PHONEME_KEYS.length] ?? "ash";
    let name = composeWorld(rng, phonemeKey);
    if (usedNames.has(name)) name = `${name} ${id}`;
    usedNames.add(name);

    dimensions.push({
      id,
      name,
      magic: MAGICS[i % MAGICS.length] ?? "Mana Circuits",
      catastrophe: CATASTROPHES[i % CATASTROPHES.length] ?? "Abyssal Rift",
      collapseTicks: 40 + rng.int(81),
      phonemeKey,
      pigment: PIGMENTS[i % PIGMENTS.length] ?? "ash",
      factionBias: FACTIONS[i % FACTIONS.length] ?? "Exile",
    });
  }

  return dimensions;
}
