import { COMBAT_TUNING, INJURY_POOL } from "@/game/balance";
import type { Rng } from "@/game/rng";
import type { Hero } from "@/game/types";

function clamp(n: number, a: number, b: number): number {
  return Math.max(a, Math.min(b, n));
}

function copy(hero: Hero): Hero {
  return {
    ...hero,
    injuries: [...hero.injuries],
    traits: [...hero.traits],
    skills: { ...hero.skills },
    aptitudes: { ...hero.aptitudes },
    palette: [...hero.palette] as Hero["palette"],
    look: { ...hero.look },
  };
}

export function rollInjury(rng: Rng, hero: Hero, heavy: boolean): Hero {
  if (!heavy && !rng.chance(COMBAT_TUNING.injuryLightChance)) return hero;
  if (hero.injuries.length >= 3) {
    const next = copy(hero);
    next.stress = clamp(next.stress + (heavy ? 18 : 10), 0, 100);
    return next;
  }
  const wound = rng.pick(INJURY_POOL);
  const next = copy(hero);
  if (!next.injuries.includes(wound)) next.injuries.push(wound);
  next.stress = clamp(next.stress + (heavy ? 18 : 10), 0, 100);
  return next;
}

export function treatOne(hero: Hero): Hero {
  const next = copy(hero);
  next.injuries.pop();
  next.stress = clamp(next.stress - 14, 0, 100);
  next.loyalty = clamp(next.loyalty + 2, 0, 100);
  return next;
}
