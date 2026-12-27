import type { Hero } from "@/game/types";

/** Formal class when the body has the skills. Civilians keep their old profession in the bio. */
export function tryAdvanceClass(hero: Hero): Hero {
  if (!hero.alive || hero.className) return hero;
  const skill = (id: string) => hero.skills[id] ?? 0;
  let className = "";
  if (skill("shield") >= 8 && hero.stamina >= 16) className = "Knight";
  else if ((skill("mana") >= 8 || skill("fire") >= 8) && hero.intelligence >= 16) className = "Mage";
  else if (skill("bow") >= 8 && hero.dexterity >= 16) className = "Archer";
  else if ((skill("dagger") >= 6 || skill("stealth") >= 6) && hero.dexterity >= 18) className = "Assassin";
  else if (skill("composure") >= 8 && hero.intelligence >= 14 && hero.archetype === "support") className = "Priest";
  else if (skill("sword") >= 8 && hero.strength >= 16) className = "Warrior";
  if (!className) return hero;
  return { ...hero, className, epithet: hero.isAnomaly ? hero.epithet : className };
}
