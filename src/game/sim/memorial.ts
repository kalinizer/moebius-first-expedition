import type { GameSnapshot, Hero, LogLine } from "@/game/types";

function clamp(n: number, a: number, b: number): number {
  return Math.max(a, Math.min(b, n));
}

function log(state: GameSnapshot, tone: LogLine["tone"], text: string): LogLine[] {
  return [
    ...state.log.slice(-39),
    { id: `L${state.day}-${state.hour}-${state.log.length}-${tone[0]}`, tone, text },
  ];
}

export function bury(state: GameSnapshot, hero: Hero, floor: number, killer: string): GameSnapshot {
  const heroes = state.heroes.map((entry) =>
    entry.id === hero.id ? { ...entry, alive: false, stress: 100 } : entry,
  );
  if (state.relics.some((relic) => relic.heroId === hero.id)) {
    return { ...state, heroes };
  }
  return {
    ...state,
    heroes,
    relics: [
      ...state.relics,
      {
        id: `R${hero.id}`,
        heroId: hero.id,
        heroName: hero.name,
        weapon: hero.weapon,
        maker: hero.weaponMaker,
        homeWorld: hero.homeWorld,
        floor,
        killer,
        enshrined: false,
        epitaph: `${hero.name} of ${hero.homeWorld} fell${floor > 0 ? ` on floor ${floor}` : ""} to ${killer}.`,
      },
    ],
    log: log(state, "bad", `${hero.name} is gone. ${killer}. The Moebius record does not rewind.`),
  };
}

export function enshrine(state: GameSnapshot, relicId: string): GameSnapshot {
  const relic = state.relics.find((entry) => entry.id === relicId);
  if (!relic) return { ...state, notice: "No such relic." };
  if (relic.enshrined) return { ...state, notice: "Already enshrined." };
  return {
    ...state,
    relics: state.relics.map((entry) => (entry.id === relicId ? { ...entry, enshrined: true } : entry)),
    lobbyStress: clamp(state.lobbyStress - 6, 0, 100),
    notice: null,
    log: log(state, "violet", `${relic.weapon} of ${relic.heroName} rests in the Memorial Archive.`),
  };
}
