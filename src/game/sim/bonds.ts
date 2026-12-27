import type { Faction, Hero } from "@/game/types";

/** Civil-war poles. Exile shares a homeworld without a sworn feud. */
function factionsOppose(a: Faction, b: Faction): boolean {
  return (a === "Loyalist" && b === "Rebel") || (a === "Rebel" && b === "Loyalist");
}

function copyHero(hero: Hero): Hero {
  const [skin, hair, cloth, patina] = hero.palette;
  return {
    ...hero,
    injuries: [...hero.injuries],
    traits: [...hero.traits],
    aptitudes: { ...hero.aptitudes },
    skills: { ...hero.skills },
    palette: [skin, hair, cloth, patina],
    look: { ...hero.look },
  };
}

export function linkBonds(heroes: Hero[]): Hero[] {
  const next = heroes.map(copyHero);
  for (let i = 0; i < next.length; i++) {
    const a = next[i];
    for (let j = i + 1; j < next.length; j++) {
      const b = next[j];
      if (a.homeDimensionId !== b.homeDimensionId) continue;
      if (factionsOppose(a.faction, b.faction)) {
        if (a.swornEnemy === null) a.swornEnemy = b.id;
        if (b.swornEnemy === null) b.swornEnemy = a.id;
      } else if (a.faction === b.faction && a.bondedWith === null && b.bondedWith === null) {
        a.bondedWith = b.id;
        b.bondedWith = a.id;
      }
    }
  }
  return next;
}
