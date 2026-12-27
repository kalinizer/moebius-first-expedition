import { SAVE_KEY } from "@/game/balance";
import type { Bag, GameSnapshot, Hero } from "@/game/types";

const EMPTY_BAG: Bag = { scrap: 0, timber: 0, reagent: 0, essence: 0, pages: 0, tonics: 0 };

export function normalize(state: GameSnapshot): GameSnapshot {
  const bag = { ...EMPTY_BAG, ...(state.bag ?? {}) };
  const heroes = (state.heroes ?? []).map((hero) => ({ ...hero, className: hero.className ?? "" }) as Hero);
  return {
    ...state,
    heroes,
    highestFloor: state.highestFloor ?? 0,
    selectedFloor: state.selectedFloor || 1,
    party: state.party ?? [],
    bag,
    relations: state.relations ?? [],
    lastSeen: state.lastSeen || Date.now(),
    deeds: state.deeds ?? [],
    library: state.library ?? [],
    dailyRun: state.dailyRun ?? false,
    housingCap: state.housingCap || 8,
  };
}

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
    return normalize(parsed);
  } catch {
    return null;
  }
}
