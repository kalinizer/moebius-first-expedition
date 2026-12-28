import { FLOORS } from "@/game/content/floors";
import type { Difficulty } from "@/game/types";

const GOLD_MULT: Record<Difficulty, number> = {
  standard: 1,
  hardcore: 1.15,
  unmeasurable: 1.4,
};

const DEFEAT_MULT = 0.35;

/** Unscaled reward table used by both floorGold and the Tower preview. */
export function baseFloorGold(floor: number): number {
  const safe = Math.max(1, Math.floor(floor));
  const listed = FLOORS.find((entry) => entry.floor === safe)?.gold;
  if (listed !== undefined) return listed;
  const boss = safe % 10 === 0;
  const elite = safe % 5 === 0 && !boss;
  return Math.round((70 + safe * 18) * (boss ? 2.2 : elite ? 1.4 : 1));
}

export function floorGold(floor: number, difficulty: Difficulty, victory: boolean): number {
  const base = baseFloorGold(floor);
  const scaled = base * GOLD_MULT[difficulty] * (victory ? 1 : DEFEAT_MULT);
  return Math.round(scaled);
}

export function rationCost(living: number): number {
  return 22 * living;
}
