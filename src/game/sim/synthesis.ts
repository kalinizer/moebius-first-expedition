import type { GameSnapshot, Hero, SynthResult } from "@/game/types";
import { bury } from "@/game/sim/memorial";

function clamp(n: number, a: number, b: number): number {
  return Math.max(a, Math.min(b, n));
}

function copyHero(hero: Hero): Hero {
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

/** The crucible holds three souls. Extra selected fodder stays in the courtyard. */
export const MAX_SYNTH_FODDER = 3;

export function commitSynthesis(state: GameSnapshot): { state: GameSnapshot; result: SynthResult } {
  const host = state.heroes.find((hero) => hero.id === state.synthHostId && hero.alive);
  const fodder = state.synthFodderIds
    .map((id) => state.heroes.find((hero) => hero.id === id && hero.alive))
    .filter((hero): hero is Hero => Boolean(hero && host && hero.id !== host.id))
    .slice(0, MAX_SYNTH_FODDER);

  if (!host) return { state, result: { ok: false, reason: "Choose a living host." } };
  if (fodder.length === 0) return { state, result: { ok: false, reason: "Sacrifice at least one other hero." } };

  const nextHost = copyHero(host);
  let skillKey = "";
  for (const unit of fodder) {
    nextHost.strength += unit.strength * 0.45;
    nextHost.dexterity += unit.dexterity * 0.45;
    nextHost.intelligence += unit.intelligence * 0.45;
    nextHost.stamina += unit.stamina * 0.45;
    nextHost.xp += 20 * unit.level;
    nextHost.sanity = clamp(nextHost.sanity - 14, 0, 100);
    nextHost.stress = clamp(nextHost.stress + 10, 0, 100);
    nextHost.originMemory = clamp(nextHost.originMemory + 0.05, 0, 1);
    const known = Object.entries(unit.skills).filter(([, value]) => value > 0);
    if (!skillKey && known.length) skillKey = known[0]![0];
  }
  if (skillKey && (nextHost.skills[skillKey] ?? 0) <= 0) nextHost.skills[skillKey] = 1;

  let next: GameSnapshot = {
    ...state,
    heroes: state.heroes.map((hero) => (hero.id === host.id ? nextHost : hero)),
    synthFodderIds: [],
    lobbyStress: clamp(state.lobbyStress + 11 * fodder.length, 0, 100),
  };
  next = {
    ...next,
    heroes: next.heroes.map((hero) =>
      hero.alive && hero.id !== host.id ? { ...hero, loyalty: clamp(hero.loyalty - 3, 0, 100) } : hero,
    ),
  };
  for (const unit of fodder) {
    const current = next.heroes.find((hero) => hero.id === unit.id) ?? unit;
    next = bury(next, current, 0, "Synthesis");
  }

  const summary = `${nextHost.name} absorbs ${fodder.length} soul${fodder.length === 1 ? "" : "s"}. Sanity ${Math.round(nextHost.sanity)}. The courtyard goes quiet.`;
  next = {
    ...next,
    notice: null,
    log: [
      ...next.log.slice(-39),
      { id: `L${next.day}-${next.hour}-${next.log.length}`, tone: "bad", text: summary },
    ],
  };
  return { state: next, result: { ok: true, summary } };
}
