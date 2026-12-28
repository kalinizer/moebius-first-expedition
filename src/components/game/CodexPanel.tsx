import { useState } from "react";
import { Landmark, Library, Map as MapIcon, ScrollText, Sparkles } from "lucide-react";
import { ENGRAVINGS } from "@/game/content/engravings";
import { ZONES } from "@/game/content/zones";
import { useGame } from "@/game/store";
import { OverlayShell, SectionLabel, cx } from "@/components/game/ui";

type Tab = "tower" | "engravings" | "atlas" | "deeds";

const TABS: { id: Tab; label: string; icon: typeof Landmark }[] = [
  { id: "tower", label: "Tower", icon: Landmark },
  { id: "engravings", label: "Engravings", icon: Sparkles },
  { id: "atlas", label: "Atlas", icon: MapIcon },
  { id: "deeds", label: "Deeds", icon: ScrollText },
];

function deedLabel(deed: string): string {
  const match = /^boss-(\d+)$/.exec(deed);
  return match ? `Floor ${match[1]} boss felled` : deed;
}

export function CodexPanel() {
  const overlay = useGame((state) => state.overlay);
  const deeds = useGame((state) => state.deeds);
  const dimensions = useGame((state) => state.dimensions);
  const heroes = useGame((state) => state.heroes);
  const closeOverlay = useGame((state) => state.closeOverlay);
  const [tab, setTab] = useState<Tab>("tower");
  if (overlay !== "codex") return null;

  const awake = new Set(heroes.filter((hero) => hero.alive && hero.engravingAwake).map((hero) => hero.engraving));
  const held = new Map<string, number>();
  for (const hero of heroes) {
    if (!hero.alive) continue;
    held.set(hero.engraving, (held.get(hero.engraving) ?? 0) + 1);
  }
  const charted = dimensions.slice(0, 24);

  return (
    <OverlayShell
      eyebrow="Archive"
      title="Codex"
      icon={<Library size={24} className="text-cyan" aria-hidden="true" />}
      onClose={closeOverlay}
      closeLabel="Close codex"
      size="max-w-2xl"
    >
      <div className="grid grid-cols-2 gap-2 sm:grid-cols-4" role="tablist" aria-label="Codex sections">
        {TABS.map((entry) => {
          const Icon = entry.icon;
          const active = tab === entry.id;
          return (
            <button
              key={entry.id}
              type="button"
              role="tab"
              aria-selected={active}
              onClick={() => setTab(entry.id)}
              className={cx("m-btn m-btn-sm", active ? "m-btn-cyan" : "bg-bg/40")}
            >
              <Icon size={15} aria-hidden="true" /> {entry.label}
            </button>
          );
        })}
      </div>

      {tab === "tower" ? (
        <div className="mt-4">
          <SectionLabel right={`${ZONES.length * 10} floors`}>Hundred floors</SectionLabel>
          <ul className="grid gap-2">
            {ZONES.map((zone) => (
              <li key={zone.id} className="m-card px-3 py-2.5">
                <p className="flex flex-wrap items-baseline justify-between gap-x-2">
                  <span className="font-display text-xl font-semibold uppercase leading-none tracking-wide text-fg">
                    <span className="mr-2 font-mono text-xs text-cyan">
                      {zone.from}–{zone.to}
                    </span>
                    {zone.name}
                  </span>
                  <span className="font-mono text-[11px] uppercase tracking-wider text-muted">Boss every 10th · elite every 5th</span>
                </p>
                <p className="mt-1.5 flex flex-wrap gap-x-3 gap-y-1 text-xs">
                  <span className="text-crimson">Boss: {zone.boss.name}</span>
                  <span className="text-gold">Elite: {zone.elite.name}</span>
                  <span className="text-muted">Trash: {zone.trash.map((unit) => unit.name).join(", ")}</span>
                </p>
              </li>
            ))}
          </ul>
        </div>
      ) : null}

      {tab === "engravings" ? (
        <div className="mt-4">
          <SectionLabel right={`${awake.size} awake`}>Eight engravings</SectionLabel>
          <ul className="grid gap-2">
            {ENGRAVINGS.map((engraving) => {
              const isAwake = awake.has(engraving.id);
              const count = held.get(engraving.id) ?? 0;
              return (
                <li
                  key={engraving.id}
                  className={cx("rounded-lg border p-3", isAwake ? "border-gold/40 bg-gold/5" : "border-line bg-bg/50")}
                >
                  <div className="flex flex-wrap items-center justify-between gap-2">
                    <p className="font-display text-xl font-semibold uppercase leading-none tracking-wide text-fg">
                      {engraving.name}
                    </p>
                    <div className="flex flex-wrap gap-1.5">
                      {count > 0 ? <span className="m-chip">{count} bearer{count === 1 ? "" : "s"}</span> : null}
                      <span className={cx("m-chip", isAwake ? "border-gold/50 text-gold" : "text-muted")}>
                        <Sparkles size={12} aria-hidden="true" /> {isAwake ? "Awake" : "Dormant"}
                      </span>
                    </div>
                  </div>
                  <p className="mt-2 text-sm leading-snug text-muted">{engraving.blurb}</p>
                </li>
              );
            })}
          </ul>
        </div>
      ) : null}

      {tab === "atlas" ? (
        <div className="mt-4">
          <SectionLabel right={`${charted.length} of ${dimensions.length} charted`}>Collapsing worlds</SectionLabel>
          {charted.length === 0 ? (
            <div className="m-note">The atlas has no signal.</div>
          ) : (
            <ul className="grid gap-2 sm:grid-cols-2">
              {charted.map((dim) => (
                <li key={dim.id} className="m-card px-3 py-2">
                  <p className="flex items-baseline justify-between gap-2">
                    <span className="truncate font-display text-lg font-semibold uppercase leading-none tracking-wide text-fg">
                      {dim.name}
                    </span>
                    <span className="shrink-0 font-mono text-xs text-cyan">{dim.id}</span>
                  </p>
                  <p className="mt-1.5 text-xs text-muted">
                    {dim.catastrophe} · {dim.magic}
                  </p>
                  <p className="mt-1 flex flex-wrap gap-x-2 font-mono text-[11px] text-muted">
                    <span className="text-violet">{dim.pigment}</span>
                    <span>{dim.factionBias}</span>
                    <span>collapse {dim.collapseTicks}t</span>
                  </p>
                </li>
              ))}
            </ul>
          )}
        </div>
      ) : null}

      {tab === "deeds" ? (
        <div className="mt-4">
          <SectionLabel right={`${deeds.length} recorded`}>Deeds</SectionLabel>
          {deeds.length === 0 ? (
            <div className="m-note">No boss has fallen.</div>
          ) : (
            <ul className="flex flex-wrap gap-2">
              {deeds.map((deed) => (
                <li key={deed} className="m-chip border-gold/40 text-gold">
                  <ScrollText size={12} aria-hidden="true" /> {deedLabel(deed)}
                </li>
              ))}
            </ul>
          )}
        </div>
      ) : null}
    </OverlayShell>
  );
}
