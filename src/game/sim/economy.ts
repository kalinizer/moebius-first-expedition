import { FLOORS } from "@/game/content/floors";
import type { Difficulty } from "@/game/types";

const GOLD_MULT: Record<Difficulty, number> = {
  standard: 1,
  hardcore: 1.15,
  unmeasurable: 1.4,
};

const DEFEAT_MULT = 0.35;

export function floorGold(floor: number, difficulty: Difficulty, victory: boolean): number {
  const listed = FLOORS.find((entry) => entry.floor === floor)?.gold;
  const base = listed ?? Math.round(70 + floor * 18);
  const scaled = base * GOLD_MULT[difficulty] * (victory ? 1 : DEFEAT_MULT);
  return Math.round(scaled);
}

export function rationCost(living: number): number {
  return 22 * living;
}
