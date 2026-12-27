import { X } from "lucide-react";
import { HOUSING_CAP, SUMMON_COST } from "@/game/balance";
import { useGame } from "@/game/store";
import type { Banner } from "@/game/types";

export function SummonPlaza() {
  const overlay = useGame((state) => state.overlay);
  const heroes = useGame((state) => state.heroes);
  const flash = useGame((state) => state.summonFlash);
  const summon = useGame((state) => state.summon);
  const closeOverlay = useGame((state) => state.closeOverlay);
  const dismissSummon = useGame((state) => state.dismissSummon);
  if (overlay !== "summon") return null;
  const pulled = heroes.find((hero) => hero.id === flash?.heroId);
  const living = heroes.filter((hero) => hero.alive).length;

  const card = (banner: Banner, title: string, cost: string) => (
    <button
      type="button"
      onClick={() => summon(banner)}
      className="min-h-12 flex-1 border border-line bg-bg p-4 text-left"
    >
      <span className="font-display text-2xl text-cyan">{title}</span>
      <span className="mt-1 block font-mono text-xs text-gold">{cost}</span>
      <span className="mt-2 block text-sm text-muted">Zero clones. The plaza only pulls someone once.</span>
    </button>
  );

  return (
    <section className="absolute inset-0 z-30 flex items-end justify-center bg-bg/70 p-4 md:items-center">
      <div className="w-full max-w-3xl border border-line bg-surface p-4">
        <div className="flex items-center justify-between">
          <h2 className="font-display text-3xl">Summoning Plaza</h2>
          <button type="button" onClick={closeOverlay} className="min-h-12 min-w-12 border border-line" aria-label="Close summon">
            <X className="mx-auto" size={18} />
          </button>
        </div>
        <p className="mt-1 font-mono text-xs text-muted">Housing {living}/{HOUSING_CAP}</p>
        <div className="mt-4 flex flex-col gap-3 md:flex-row">
          {card("normal", "Normal", `${SUMMON_COST.normal} gold`)}
          {card("advanced", "Advanced", `${SUMMON_COST.advanced} gems`)}
        </div>
        {pulled ? (
          <div className="mt-4 border border-gold bg-bg p-4">
            <p className="font-mono text-xs text-gold">{flash?.banner} pull</p>
            <p className="font-display text-3xl">{pulled.name}</p>
            <p className="text-gold">{"★".repeat(pulled.star)} {pulled.profession}</p>
            <p className="mt-2 text-sm text-muted">{pulled.bio}</p>
            <button type="button" onClick={dismissSummon} className="mt-3 min-h-12 border border-line px-4">
              Dismiss card
            </button>
          </div>
        ) : null}
      </div>
    </section>
  );
}
