import { SAVE_KEY } from "@/game/balance";
import type { GameSnapshot } from "@/game/types";

export function toDisk(state: GameSnapshot): void {
  if (typeof window === "undefined") return;
  try {
    window.localStorage.setItem(SAVE_KEY, JSON.stringify(state));
  } catch {
    /* ironman write failed; keep the session */
  }
}

export function fromDisk(): GameSnapshot | null {
  if (typeof window === "undefined") return null;
  try {
    const raw = window.localStorage.getItem(SAVE_KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw) as GameSnapshot;
    if (!parsed || parsed.version !== 1 || !parsed.seed) return null;
    return parsed;
  } catch {
    return null;
  }
}
