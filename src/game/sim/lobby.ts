import { rngFromMaster } from "@/game/rng";
import type { GameSnapshot, Hero } from "@/game/types";

function clamp(n: number, a: number, b: number): number {
  return Math.max(a, Math.min(b, n));
}

function copy(hero: Hero): Hero {
  return { ...hero, skills: { ...hero.skills }, injuries: [...hero.injuries], traits: [...hero.traits], aptitudes: { ...hero.aptitudes } };
}

export function lobbyBeat(state: GameSnapshot): GameSnapshot {
  const living = state.heroes.filter((hero) => hero.alive);
  if (living.length === 0) return state;
  const rng = rngFromMaster(state.seed || "seed", "LOBBY", state.day * 24 + state.hour);
  const roll = rng.int(3);
  const heroes = state.heroes.map(copy);

  if (roll === 0) {
    const low = living.reduce((a, b) => (a.star <= b.star ? a : b));
    const high = living.reduce((a, b) => (a.star >= b.star ? a : b));
    if (low.id !== high.id) {
      const next = heroes.map((hero) => {
        if (hero.id === low.id) return { ...hero, stress: clamp(hero.stress + 6, 0, 100) };
        if (hero.id === high.id) return { ...hero, loyalty: clamp(hero.loyalty + 1, 0, 100) };
        return hero;
      });
      return {
        ...state,
        heroes: next,
        log: [
          ...state.log.slice(-39),
          {
            id: `L${state.day}-${state.hour}-${state.log.length}`,
            tone: "info",
            text: `${high.name} shoulders ${low.name} off the training dummy. The yard pretends not to watch.`,
          },
        ],
      };
    }
  }

  if (roll === 1) {
    const anomaly = living.find((hero) => hero.isAnomaly);
    const prodigy = living.find((hero) => hero.star === 1 && hero.growthCeiling >= 5 && !hero.isAnomaly);
    if (anomaly && prodigy) {
      return {
        ...state,
        heroes,
        log: [
          ...state.log.slice(-39),
          {
            id: `L${state.day}-${state.hour}-${state.log.length}`,
            tone: "violet",
            text: `${anomaly.name}'s Appraisal Eye lingers on ${prodigy.name}. Hidden ceiling ${prodigy.growthCeiling}★.`,
          },
        ],
      };
    }
  }

  const shared = living.find((hero, index) =>
    living.some((other, otherIndex) => otherIndex > index && other.homeDimensionId === hero.homeDimensionId),
  );
  if (shared) {
    const twin = living.find((hero) => hero.id !== shared.id && hero.homeDimensionId === shared.homeDimensionId);
    return {
      ...state,
      heroes,
      log: [
        ...state.log.slice(-39),
        {
          id: `L${state.day}-${state.hour}-${state.log.length}`,
          tone: "info",
          text: twin
            ? `${shared.name} and ${twin.name} share a ration from ${shared.homeWorld}.`
            : `${shared.name} watches the sky for ${shared.homeWorld}.`,
        },
      ],
    };
  }

  const watcher = rng.pick(living);
  return {
    ...state,
    heroes,
    log: [
      ...state.log.slice(-39),
      {
        id: `L${state.day}-${state.hour}-${state.log.length}`,
        tone: "info",
        text: `${watcher.name} finishes the shift without a word. Stress ${Math.round(watcher.stress)}.`,
      },
    ],
  };
}
