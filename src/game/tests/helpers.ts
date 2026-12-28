import type { Difficulty, GameSnapshot } from "@/game/types";
import type { Rng } from "@/game/rng";
import { startCombat, stepCombat } from "@/game/sim/combat";
import { createNewGame } from "@/game/sim/newGame";

export interface RunOptions {
  hz?: number;
  maxSeconds?: number;
  onTick?: (state: GameSnapshot) => void;
}

export interface RunOutcome {
  state: GameSnapshot;
  steps: number;
  ended: boolean;
}

/** Headless fixed-slice combat runner. Never mutates the input snapshot. */
export function runCombat(state: GameSnapshot, options: RunOptions = {}): RunOutcome {
  const hz = options.hz ?? 60;
  const maxSeconds = options.maxSeconds ?? 260;
  const dt = 1 / hz;
  const maxSteps = Math.ceil(maxSeconds * hz);
  let current = state;
  let steps = 0;
  while (current.combat && current.combat.status === "live" && steps < maxSteps) {
    current = stepCombat(current, dt);
    steps += 1;
    options.onTick?.(current);
  }
  const ended = Boolean(current.combat && current.combat.status !== "live");
  return { state: current, steps, ended };
}

/** Build a fresh starting-five deployment for a floor (unlocking it without touching the seed). */
export function combatStateFor(
  seed: string,
  floor: number,
  difficulty: Difficulty = "standard",
  mutate?: (state: GameSnapshot) => GameSnapshot,
): GameSnapshot {
  const base = createNewGame(difficulty, seed);
  const unlocked: GameSnapshot = {
    ...base,
    selectedFloor: floor,
    highestFloor: Math.max(base.highestFloor, floor - 1),
    screen: "citadel",
    overlay: null,
    debrief: null,
    combat: null,
  };
  const prepared = mutate ? mutate(unlocked) : unlocked;
  return startCombat(prepared);
}

/** Mirrors store.dismissDebrief for pure-sim loops. */
export function leaveDebrief(state: GameSnapshot): GameSnapshot {
  return { ...state, screen: "citadel", debrief: null, combat: null, overlay: null, dailyRun: false };
}

/** Deterministic stub RNG with fixed chance/pick behaviour. */
export function fixedRng(chanceResult: boolean, value = 0): Rng {
  const rng: Rng = {
    next: () => value,
    int: (max: number) => (max > 0 ? Math.min(max - 1, Math.floor(value * max)) : 0),
    pick: <T>(arr: readonly T[]): T => arr[0] as T,
    chance: () => chanceResult,
    range: (min: number) => min,
    fork: () => fixedRng(chanceResult, value),
  };
  return rng;
}

export function livingCount(state: GameSnapshot): number {
  return state.heroes.filter((hero) => hero.alive).length;
}
