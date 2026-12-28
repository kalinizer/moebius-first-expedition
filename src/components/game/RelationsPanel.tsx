import { Coins, HeartHandshake, Link2, Utensils } from "lucide-react";
import { useGame } from "@/game/store";
import type { Relation } from "@/game/types";
import { Hint, Meter, OverlayShell, ResChip, SectionLabel, cx } from "@/components/game/ui";

const KIND_TONE: Record<Relation["kind"], string> = {
  pact: "border-emerald/40 text-emerald",
  rift: "border-crimson/40 text-crimson",
  jealous: "border-gold/40 text-gold",
  kin: "border-cyan/40 text-cyan",
};

const COMFORT_COST = 30;
const PACT_COST = 120;

export function RelationsPanel() {
  const overlay = useGame((state) => state.overlay);
  const allHeroes = useGame((state) => state.heroes);
  const living = allHeroes.filter((hero) => hero.alive);
  const relations = useGame((state) => state.relations);
  const gold = useGame((state) => state.gold);
  const comfort = useGame((state) => state.comfort);
  const sealPact = useGame((state) => state.sealPact);
  const closeOverlay = useGame((state) => state.closeOverlay);
  if (overlay !== "relations") return null;

  const nameOf = (id: string) => allHeroes.find((hero) => hero.id === id)?.name ?? id;

  return (
    <OverlayShell
      eyebrow="Lower courtyard"
      title="Bonds & Comfort"
      icon={<HeartHandshake size={24} className="text-emerald" aria-hidden="true" />}
      onClose={closeOverlay}
      closeLabel="Close courtyard"
      size="max-w-2xl"
    >
      <div className="flex flex-wrap items-center gap-2">
        <ResChip icon={<Coins size={13} />} label="Gold" value={gold.toLocaleString()} tone="text-gold" />
        <span className="m-chip">
          <Utensils size={13} aria-hidden="true" /> Comfort <span className="font-semibold text-emerald">{COMFORT_COST}g</span>
        </span>
        <span className="m-chip">
          <Link2 size={13} aria-hidden="true" /> Pact <span className="font-semibold text-violet">{PACT_COST}g</span>
        </span>
      </div>
      <Hint className="mt-3">A better bowl eases stress but can make a bonded partner jealous (+4 stress). A pact settles a bond and shields both from split orders.</Hint>

      {living.length === 0 ? (
        <div className="m-note mt-4">No one lives in the courtyard to comfort.</div>
      ) : (
        <ul className="mt-4 grid gap-2">
          {living.map((hero) => {
            const partner = living.find((entry) => entry.id === hero.bondedWith);
            const feud = allHeroes.find((entry) => entry.id === hero.swornEnemy);
            const canComfort = gold >= COMFORT_COST;
            const canPact = Boolean(hero.bondedWith) && gold >= PACT_COST;
            const pactReason = !hero.bondedWith
              ? "No compatriot to swear with"
              : gold < PACT_COST
                ? `Need ${PACT_COST - gold} more gold`
                : null;
            return (
              <li key={hero.id} className="m-card p-3">
                <div className="flex flex-wrap items-start justify-between gap-x-3 gap-y-2">
                  <div className="min-w-0 flex-1 basis-52">
                    <p className="font-display text-xl font-semibold uppercase leading-none tracking-wide text-fg">
                      {hero.name}
                      {hero.className ? <span className="ml-2 text-base text-gold">{hero.className}</span> : null}
                    </p>
                    <div className="mt-2 flex flex-wrap gap-1.5">
                      {partner ? (
                        <span className="m-chip border-emerald/40 text-emerald">
                          <HeartHandshake size={12} aria-hidden="true" /> Bond · <span className="text-fg">{partner.name}</span>
                        </span>
                      ) : (
                        <span className="m-chip">No bond</span>
                      )}
                      {feud ? (
                        <span className="m-chip border-crimson/40 text-crimson">
                          Feud · <span className="text-fg">{feud.name}</span>
                        </span>
                      ) : null}
                    </div>
                  </div>
                  <div className="flex shrink-0 flex-col items-stretch gap-1.5 sm:items-end">
                    <div className="flex gap-2">
                      <button
                        type="button"
                        disabled={!canComfort}
                        title={canComfort ? "A quiet meal (−12 stress, +4 loyalty)" : `Need ${COMFORT_COST - gold} more gold`}
                        onClick={() => comfort(hero.id)}
                        className="m-btn m-btn-emerald m-btn-sm"
                      >
                        <Utensils size={15} aria-hidden="true" /> Comfort · {COMFORT_COST}g
                      </button>
                      <button
                        type="button"
                        disabled={!canPact}
                        title={pactReason ?? "Seal a pact"}
                        onClick={() => sealPact(hero.id)}
                        className="m-btn m-btn-violet m-btn-sm"
                      >
                        <Link2 size={15} aria-hidden="true" /> Pact · {PACT_COST}g
                      </button>
                    </div>
                    {pactReason ? <p className="text-right font-mono text-[11px] text-muted">{pactReason}</p> : null}
                  </div>
                </div>
                <div className="mt-3 grid grid-cols-2 gap-3">
                  <Meter label="Loyalty" value={hero.loyalty} tone="bg-emerald" />
                  <Meter label="Stress" value={hero.stress} tone="bg-crimson" />
                </div>
              </li>
            );
          })}
        </ul>
      )}

      {relations.length > 0 ? (
        <div className="mt-5">
          <SectionLabel right={`${relations.length} recorded`}>Sworn ties</SectionLabel>
          <ul className="flex flex-wrap gap-2">
            {relations.map((rel) => (
              <li key={rel.id} className={cx("m-chip", KIND_TONE[rel.kind])}>
                <span className="font-semibold uppercase tracking-wider">{rel.kind}</span>
                <span className="text-fg">
                  {nameOf(rel.a)} / {nameOf(rel.b)}
                </span>
              </li>
            ))}
          </ul>
        </div>
      ) : null}
    </OverlayShell>
  );
}
