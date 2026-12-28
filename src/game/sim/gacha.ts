import { BANNER_RATES, HOUSING_CAP, SUMMON_COST, asStar } from "@/game/balance";
import { rngFromMaster, rollWeighted } from "@/game/rng";
import type { Banner, GameSnapshot, LogLine, PullResult } from "@/game/types";
import { createHero } from "@/game/sim/heroes";

function withLog(state: GameSnapshot, tone: LogLine["tone"], text: string): LogLine[] {
  return [
    ...state.log.slice(-39),
    { id: `L${state.day}-${state.hour}-${state.log.length}`, tone, text },
  ];
}

export function pullBanner(
  state: GameSnapshot,
  banner: Banner,
  free: boolean,
): { state: GameSnapshot; result: PullResult } {
  const living = state.heroes.filter((hero) => hero.alive).length;
  const cap = state.housingCap ?? HOUSING_CAP;
  if (living >= cap) {
    const reason = `Housing is full. ${cap} beds. Make room or bury someone.`;
    return { state: { ...state, notice: reason }, result: { ok: false, reason } };
  }

  let gold = state.gold;
  let gems = state.gems;
  if (!free) {
    if (banner === "normal" && gold < SUMMON_COST.normal) {
      const reason = "Not enough gold for a Normal summon.";
      return { state: { ...state, notice: reason }, result: { ok: false, reason } };
    }
    if (banner === "advanced" && gems < SUMMON_COST.advanced) {
      const reason = "Not enough gems for an Advanced summon.";
      return { state: { ...state, notice: reason }, result: { ok: false, reason } };
    }
    if (banner === "normal") gold -= SUMMON_COST.normal;
    else gems -= SUMMON_COST.advanced;
  }

  const summonIndex = state.summonIndex + 1;
  const rng = rngFromMaster(state.seed || "seed", "BANNER", summonIndex);
  const weights = BANNER_RATES[state.difficulty][banner];
  const star = asStar(rollWeighted(rng, weights) + 1);
  const anomaly = state.difficulty === "unmeasurable" && summonIndex === 1;
  const hero = createHero(state.seed || "seed", summonIndex, star, state.dimensions, anomaly);
  const stars = "★".repeat(hero.star);
  const text = free
    ? `Levy: ${hero.name} arrives (${stars} ${hero.profession}).`
    : `${banner === "normal" ? "Normal" : "Advanced"} summon: ${hero.name} (${stars} ${hero.profession}) from ${hero.homeWorld}.`;

  const next: GameSnapshot = {
    ...state,
    gold,
    gems,
    summonIndex,
    heroes: [...state.heroes, hero],
    summonFlash: { heroId: hero.id, banner },
    selectedHeroId: hero.id,
    notice: null,
    log: withLog({ ...state, log: state.log }, anomaly ? "violet" : "gold", text),
  };

  return { state: next, result: { ok: true, hero } };
}
