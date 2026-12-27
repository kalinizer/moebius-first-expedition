import { X } from "lucide-react";
import { ZONES } from "@/game/content/zones";
import { useGame } from "@/game/store";

export function CodexPanel() {
  const overlay = useGame((state) => state.overlay);
  const deeds = useGame((state) => state.deeds);
  const dimensions = useGame((state) => state.dimensions);
  const closeOverlay = useGame((state) => state.closeOverlay);
  if (overlay !== "codex") return null;

  return (
    <section className="absolute inset-0 z-30 overflow-y-auto bg-bg/80 p-3">
      <div className="mx-auto w-full max-w-2xl border border-line bg-surface p-4">
        <div className="flex items-center justify-between">
          <h2 className="font-display text-3xl">Codex</h2>
          <button type="button" onClick={closeOverlay} className="min-h-12 min-w-12 border border-line" aria-label="Close codex">
            <X className="mx-auto" size={18} />
          </button>
        </div>
        <h3 className="mt-4 font-display text-2xl">Hundred floors</h3>
        <ul className="mt-2 grid gap-2">
          {ZONES.map((zone) => (
            <li key={zone.id} className="border border-line px-3 py-2">
              <p className="font-display text-xl">{zone.from}–{zone.to} {zone.name}</p>
              <p className="text-xs text-muted">Boss: {zone.boss.name}. Elite: {zone.elite.name}.</p>
            </li>
          ))}
        </ul>
        <h3 className="mt-4 font-display text-2xl">Deeds</h3>
        <p className="mt-1 font-mono text-xs text-muted">{deeds.length ? deeds.join(" · ") : "No boss has fallen."}</p>
        <h3 className="mt-4 font-display text-2xl">Atlas</h3>
        <ul className="mt-2 max-h-48 overflow-y-auto font-mono text-xs text-muted">
          {dimensions.slice(0, 24).map((dim) => (
            <li key={dim.id}>{dim.id} {dim.name} · {dim.catastrophe}</li>
          ))}
        </ul>
      </div>
    </section>
  );
}
