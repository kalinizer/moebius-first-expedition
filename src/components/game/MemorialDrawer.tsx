import { BookMarked, Sparkles } from "lucide-react";
import { useGame } from "@/game/store";
import { Hint, OverlayShell, SectionLabel, cx } from "@/components/game/ui";

export function MemorialDrawer() {
  const overlay = useGame((state) => state.overlay);
  const relics = useGame((state) => state.relics);
  const lobbyStress = useGame((state) => state.lobbyStress);
  const enshrine = useGame((state) => state.enshrine);
  const closeOverlay = useGame((state) => state.closeOverlay);
  if (overlay !== "memorial") return null;

  const enshrinedCount = relics.filter((relic) => relic.enshrined).length;

  return (
    <OverlayShell
      eyebrow="Lower courtyard"
      title="Memorial Archive"
      icon={<BookMarked size={24} className="text-violet" aria-hidden="true" />}
      onClose={closeOverlay}
      closeLabel="Close memorial"
      size="max-w-2xl"
    >
      <div className="flex flex-wrap items-center gap-2">
        <span className="m-chip">
          <span className="text-muted">Relics</span>
          <span className="font-semibold text-fg">{relics.length}</span>
        </span>
        <span className="m-chip border-emerald/40">
          <span className="text-muted">Enshrined</span>
          <span className="font-semibold text-emerald">{enshrinedCount}</span>
        </span>
        <span className="m-chip">
          <span className="text-muted">Lobby stress</span>
          <span className={cx("font-semibold", lobbyStress >= 60 ? "text-crimson" : "text-gold")}>
            {Math.round(lobbyStress)}
          </span>
        </span>
      </div>
      <Hint className="mt-3">Each enshrined relic eases lobby grief. The names stay gone.</Hint>

      {relics.length === 0 ? (
        <div className="m-note mt-4">
          <BookMarked size={22} className="mx-auto mb-2 text-muted" aria-hidden="true" />
          The shelves are empty. That will not last.
        </div>
      ) : (
        <>
          <div className="mt-4">
            <SectionLabel right={`${relics.length} on the shelves`}>The fallen</SectionLabel>
          </div>
          <ul className="grid gap-3">
            {relics.map((relic) => (
              <li
                key={relic.id}
                className={cx(
                  "rounded-lg border p-3",
                  relic.enshrined ? "border-emerald/40 bg-emerald/5" : "border-line bg-bg/50",
                )}
              >
                <div className="flex flex-wrap items-start justify-between gap-2">
                  <div className="min-w-0">
                    <p className="font-display text-2xl font-semibold uppercase leading-none tracking-wide text-fg">
                      {relic.weapon}
                    </p>
                    <p className="mt-1 font-mono text-xs text-muted">
                      {relic.heroName} · made by {relic.maker}
                    </p>
                  </div>
                  {relic.enshrined ? (
                    <span className="m-chip border-emerald/50 text-emerald">
                      <Sparkles size={13} aria-hidden="true" /> Enshrined
                    </span>
                  ) : (
                    <button type="button" onClick={() => enshrine(relic.id)} className="m-btn m-btn-violet m-btn-sm">
                      <Sparkles size={15} aria-hidden="true" /> Enshrine
                    </button>
                  )}
                </div>
                <p className="mt-2 text-sm leading-snug text-muted">{relic.epitaph}</p>
                <p className="mt-2 flex flex-wrap gap-x-3 gap-y-1 font-mono text-xs text-violet">
                  <span>{relic.homeWorld}</span>
                  <span className="text-muted">
                    Fell on floor {relic.floor} · {relic.killer}
                  </span>
                </p>
              </li>
            ))}
          </ul>
        </>
      )}
    </OverlayShell>
  );
}
