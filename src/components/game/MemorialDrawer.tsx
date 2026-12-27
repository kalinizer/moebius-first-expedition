import { X } from "lucide-react";
import { useGame } from "@/game/store";

export function MemorialDrawer() {
  const overlay = useGame((state) => state.overlay);
  const relics = useGame((state) => state.relics);
  const enshrine = useGame((state) => state.enshrine);
  const closeOverlay = useGame((state) => state.closeOverlay);
  if (overlay !== "memorial") return null;

  return (
    <section className="absolute inset-0 z-30 flex items-end justify-center bg-bg/70 p-4 md:items-center">
      <div className="max-h-[86%] w-full max-w-xl overflow-y-auto border border-line bg-surface p-4">
        <div className="flex items-center justify-between">
          <h2 className="font-display text-3xl">Memorial Archive</h2>
          <button type="button" onClick={closeOverlay} className="min-h-12 min-w-12 border border-line" aria-label="Close memorial">
            <X className="mx-auto" size={18} />
          </button>
        </div>
        <p className="mt-2 text-sm text-muted">Each enshrined relic cuts lobby grief. The names stay gone.</p>
        {relics.length === 0 ? (
          <p className="mt-6 font-mono text-xs text-muted">The shelves are empty. That will not last.</p>
        ) : (
          <ul className="mt-4 grid gap-3">
            {relics.map((relic) => (
              <li key={relic.id} className="border border-line p-3">
                <p className="font-display text-2xl">{relic.weapon}</p>
                <p className="text-sm text-muted">{relic.epitaph}</p>
                <p className="font-mono text-xs text-violet">{relic.homeWorld}</p>
                {relic.enshrined ? (
                  <p className="mt-2 text-emerald">Enshrined</p>
                ) : (
                  <button type="button" onClick={() => enshrine(relic.id)} className="mt-2 min-h-12 border border-violet px-3 text-violet">
                    Enshrine
                  </button>
                )}
              </li>
            ))}
          </ul>
        )}
      </div>
    </section>
  );
}
