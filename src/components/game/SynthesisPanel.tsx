import { X } from "lucide-react";
import { useGame } from "@/game/store";

export function SynthesisPanel() {
  const overlay = useGame((state) => state.overlay);
  const allHeroes = useGame((state) => state.heroes);
  const heroes = allHeroes.filter((hero) => hero.alive);
  const hostId = useGame((state) => state.synthHostId);
  const fodder = useGame((state) => state.synthFodderIds);
  const setSynthHost = useGame((state) => state.setSynthHost);
  const toggleFodder = useGame((state) => state.toggleFodder);
  const commitSynthesis = useGame((state) => state.commitSynthesis);
  const closeOverlay = useGame((state) => state.closeOverlay);
  if (overlay !== "synthesis") return null;
  const loss = fodder.length * 14;

  return (
    <section className="absolute inset-0 z-30 flex items-center justify-center bg-bg/75 p-4">
      <div className="max-h-[90%] w-full max-w-2xl overflow-y-auto border border-line bg-surface p-4">
        <div className="flex items-center justify-between">
          <h2 className="font-display text-3xl text-crimson">Synthesis Chamber</h2>
          <button type="button" onClick={closeOverlay} className="min-h-12 min-w-12 border border-line" aria-label="Close synthesis">
            <X className="mx-auto" size={18} />
          </button>
        </div>
        <p className="mt-2 text-sm text-muted">
          Fodder is erased. Host keeps about 45% of their attributes, loses {loss || 14} sanity per soul, and the lobby panics.
        </p>
        <ul className="mt-4 grid gap-2">
          {heroes.map((hero) => {
            const host = hero.id === hostId;
            const marked = fodder.includes(hero.id);
            return (
              <li key={hero.id} className="flex flex-wrap items-center gap-2 border border-line px-3 py-2">
                <span className="flex-1">
                  {hero.name} <span className="text-gold">{"★".repeat(hero.star)}</span>
                </span>
                <button type="button" className={`min-h-12 px-3 ${host ? "bg-cyan text-bg" : "border border-line"}`} onClick={() => setSynthHost(hero.id)}>
                  Host
                </button>
                <button type="button" className={`min-h-12 px-3 ${marked ? "bg-crimson text-bg" : "border border-line"}`} onClick={() => toggleFodder(hero.id)}>
                  Fodder
                </button>
              </li>
            );
          })}
        </ul>
        <button type="button" onClick={commitSynthesis} className="mt-4 min-h-12 bg-crimson px-4 font-display text-xl text-bg">
          Commit sacrifice
        </button>
      </div>
    </section>
  );
}
