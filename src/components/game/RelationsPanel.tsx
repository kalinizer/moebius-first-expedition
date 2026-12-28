import { X } from "lucide-react";
import { useGame } from "@/game/store";

export function RelationsPanel() {
  const overlay = useGame((state) => state.overlay);
  const allHeroes = useGame((state) => state.heroes);
  const heroes = allHeroes.filter((hero) => hero.alive);
  const relations = useGame((state) => state.relations);
  const comfort = useGame((state) => state.comfort);
  const sealPact = useGame((state) => state.sealPact);
  const closeOverlay = useGame((state) => state.closeOverlay);
  if (overlay !== "relations") return null;

  return (
    <section className="absolute inset-0 z-30 overflow-y-auto bg-bg/80 p-3">
      <div className="mx-auto w-full max-w-2xl border border-line bg-surface p-4">
        <div className="flex items-center justify-between">
          <h2 className="font-display text-3xl">Courtyard</h2>
          <button type="button" onClick={closeOverlay} className="min-h-12 min-w-12 border border-line" aria-label="Close courtyard">
            <X className="mx-auto" size={18} />
          </button>
        </div>
        <p className="mt-2 text-sm text-muted">Comfort costs 30 gold. A better bowl can make a bonded partner jealous. Pacts cost 120.</p>
        <ul className="mt-4 grid gap-2">
          {heroes.map((hero) => {
            const partner = heroes.find((entry) => entry.id === hero.bondedWith);
            const feud = heroes.find((entry) => entry.id === hero.swornEnemy);
            return (
              <li key={hero.id} className="border border-line px-3 py-2">
                <p className="font-display text-xl">{hero.name} <span className="text-gold">{hero.className}</span></p>
                <p className="text-xs text-muted">
                  Loyalty {Math.round(hero.loyalty)} · stress {Math.round(hero.stress)}
                  {partner ? ` · bond ${partner.name}` : ""}
                  {feud ? ` · feud ${feud.name}` : ""}
                </p>
                <div className="mt-2 flex gap-2">
                  <button type="button" className="min-h-12 border border-line px-3" onClick={() => comfort(hero.id)}>Comfort</button>
                  <button type="button" className="min-h-12 border border-violet px-3 text-violet" onClick={() => sealPact(hero.id)}>Pact</button>
                </div>
              </li>
            );
          })}
        </ul>
        {relations.length > 0 ? (
          <ul className="mt-4 font-mono text-xs text-muted">
            {relations.map((rel) => (
              <li key={rel.id}>{rel.kind} · {rel.a} / {rel.b}</li>
            ))}
          </ul>
        ) : null}
      </div>
    </section>
  );
}
