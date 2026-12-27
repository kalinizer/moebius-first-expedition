import type { GameSnapshot, Hero, Relation } from "@/game/types";

function copy(hero: Hero): Hero {
  return { ...hero, skills: { ...hero.skills }, injuries: [...hero.injuries], traits: [...hero.traits], aptitudes: { ...hero.aptitudes } };
}

function clamp(n: number, a: number, b: number): number {
  return Math.max(a, Math.min(b, n));
}

export function comfort(state: GameSnapshot, heroId: string): GameSnapshot {
  const hero = state.heroes.find((entry) => entry.id === heroId && entry.alive);
  if (!hero) return { ...state, notice: "No one there to comfort." };
  if (state.gold < 30) return { ...state, notice: "A quiet meal costs 30 gold." };
  const relations = [...(state.relations ?? [])];
  let heroes = state.heroes.map(copy);
  const self = heroes.find((entry) => entry.id === heroId)!;
  self.stress = clamp(self.stress - 12, 0, 100);
  self.loyalty = clamp(self.loyalty + 4, 0, 100);
  let line = `${hero.name} eats without being ordered to.`;
  if (hero.bondedWith) {
    const partner = heroes.find((entry) => entry.id === hero.bondedWith && entry.alive);
    if (partner) {
      partner.stress = clamp(partner.stress + 4, 0, 100);
      const id = [hero.id, partner.id].sort().join(":");
      const existing = relations.find((rel) => rel.id === id);
      if (existing) existing.kind = "jealous";
      else relations.push({ id, a: hero.id, b: partner.id, score: 10, kind: "jealous" });
      line = `${partner.name} watches ${hero.name} get the better bowl.`;
    }
  }
  return {
    ...state,
    gold: state.gold - 30,
    heroes,
    relations,
    notice: null,
    log: [...state.log.slice(-39), { id: `L${state.day}-${state.hour}-${state.log.length}`, tone: "info", text: line }],
  };
}

export function sealPact(state: GameSnapshot, heroId: string): GameSnapshot {
  const hero = state.heroes.find((entry) => entry.id === heroId && entry.alive);
  if (!hero?.bondedWith) return { ...state, notice: "No compatriot to swear with." };
  if (state.gold < 120) return { ...state, notice: "A pact costs 120 gold." };
  const id = [hero.id, hero.bondedWith].sort().join(":");
  const relations = (state.relations ?? []).filter((rel) => rel.id !== id);
  const next: Relation = { id, a: hero.id, b: hero.bondedWith, score: 40, kind: "pact" };
  return {
    ...state,
    gold: state.gold - 120,
    relations: [...relations, next],
    heroes: state.heroes.map((entry) => {
      if (entry.id !== hero.id && entry.id !== hero.bondedWith) return entry;
      const cloned = copy(entry);
      cloned.loyalty = clamp(cloned.loyalty + 8, 0, 100);
      cloned.stress = clamp(cloned.stress - 6, 0, 100);
      return cloned;
    }),
    notice: null,
    log: [
      ...state.log.slice(-39),
      { id: `L${state.day}-${state.hour}-${state.log.length}`, tone: "violet", text: `${hero.name} seals a pact. Orders that split them will be refused.` },
    ],
  };
}
