import {
  Anvil,
  BedDouble,
  BrainCircuit,
  Dumbbell,
  FlaskRound,
  HeartPulse,
  Moon,
  Shield,
  Sparkles,
  Stethoscope,
  Swords,
  TrendingUp,
  Utensils,
  X,
} from "lucide-react";
import { ENGRAVINGS } from "@/game/content/engravings";
import { FUSIONS, SKILLS } from "@/game/content/skills";
import { PROMO_STONE_COST, starCap, xpToNext } from "@/game/balance";
import { useGame } from "@/game/store";
import type { Hero, Station, Terrace } from "@/game/types";
import { Meter, STATION_NAMES, TERRACE_NAMES, cx, stars } from "@/components/game/ui";

const STATION_ORDER: { id: Station; icon: typeof Dumbbell }[] = [
  { id: "training", icon: Dumbbell },
  { id: "smithy", icon: Anvil },
  { id: "mess", icon: Utensils },
  { id: "infirmary", icon: Stethoscope },
  { id: "alchemy", icon: FlaskRound },
  { id: "tactics", icon: BrainCircuit },
  { id: "idle", icon: Moon },
];

const TERRACES: Terrace[] = [1, 2, 3];
const TREAT_COST = 40;

const SKILL_NAMES: Record<string, string> = Object.fromEntries([
  ...SKILLS.map((skill) => [skill.id, skill.name] as const),
  ...FUSIONS.map((fusion) => [fusion.id, fusion.name] as const),
]);

const FUSION_BLURBS: Record<string, string> = Object.fromEntries(
  FUSIONS.map((fusion) => [fusion.id, fusion.blurb] as const),
);

const BASE_SKILL_IDS = new Set(SKILLS.map((skill) => skill.id));

function skillLabel(id: string): string {
  return (
    SKILL_NAMES[id] ??
    id
      .replace(/_/g, " ")
      .replace(/\b\w/g, (letter) => letter.toUpperCase())
  );
}

function skillRank(id: string, value: number): string {
  if (!BASE_SKILL_IDS.has(id)) return "Fused";
  return value >= 8 ? `${value} · max` : `${value}/8`;
}

function Portrait({ hero }: { hero: Hero }) {
  const [skin, hair, cloth, accent] = hero.palette;
  const longHair = hero.look.hair % 2 === 1;
  const mark = hero.look.mark;
  return (
    <div
      className="relative h-24 w-20 shrink-0 overflow-hidden rounded-lg border border-line"
      style={{ background: `linear-gradient(165deg, ${cloth} 0%, rgb(14 18 24) 90%)` }}
      aria-hidden="true"
    >
      <span className="absolute bottom-0 left-1/2 h-12 w-16 -translate-x-1/2 rounded-t-2xl" style={{ background: cloth }} />
      <span className="absolute bottom-9 left-1/2 h-2.5 w-16 -translate-x-1/2" style={{ background: accent }} />
      <span className="absolute left-1/2 top-5 h-9 w-8 -translate-x-1/2 rounded-md" style={{ background: skin }} />
      <span
        className={cx("absolute left-1/2 top-3 -translate-x-1/2 rounded-t-lg", longHair ? "h-12 w-11" : "h-5 w-10")}
        style={{ background: hair }}
      />
      {longHair ? (
        <span className="absolute left-1/2 top-11 h-5 w-10 -translate-x-1/2 rounded-b-md" style={{ background: hair }} />
      ) : null}
      {mark === 1 ? <span className="absolute left-1/2 top-8 h-1 w-6 -translate-x-1/2" style={{ background: accent }} /> : null}
      {mark === 2 ? <span className="absolute left-1/2 top-4 h-1.5 w-9 -translate-x-1/2" style={{ background: accent }} /> : null}
      {mark === 3 ? <span className="absolute left-[58%] top-[30%] h-2 w-2 rounded-full" style={{ background: accent }} /> : null}
      {mark === 4 ? <span className="absolute left-[30%] top-[30%] h-2 w-2 rounded-full" style={{ background: accent }} /> : null}
    </div>
  );
}

export function HeroDossier() {
  const overlay = useGame((state) => state.overlay);
  const hero = useGame((state) => state.heroes.find((entry) => entry.id === state.selectedHeroId && entry.alive));
  const gold = useGame((state) => state.gold);
  const stones = useGame((state) => state.stones);
  const closeOverlay = useGame((state) => state.closeOverlay);
  const assignStation = useGame((state) => state.assignStation);
  const setTerrace = useGame((state) => state.setTerrace);
  const treat = useGame((state) => state.treat);
  const spar = useGame((state) => state.spar);
  const startPromotion = useGame((state) => state.startPromotion);
  const openOverlay = useGame((state) => state.openOverlay);
  if (overlay !== "dossier" || !hero) return null;

  const cap = starCap(hero.star);
  const atCap = hero.level >= cap;
  const engraving = ENGRAVINGS.find((entry) => entry.id === hero.engraving);
  const stoneCost = PROMO_STONE_COST[hero.star] ?? 1;
  const promoReason =
    hero.star >= 6
      ? "No further star is open in this prototype."
      : !atCap
        ? `Needs Lv ${cap} (now ${hero.level}).`
        : stones < stoneCost
          ? `Needs ${stoneCost} Attribute Stone${stoneCost === 1 ? "" : "s"} (have ${stones}).`
          : null;
  const treatReason = hero.injuries.length === 0 ? "Nothing to treat." : gold < TREAT_COST ? `Need ${TREAT_COST - gold} more gold.` : null;
  const sparReason = hero.swornEnemy ? null : "No sworn enemy.";

  const skillEntries = Object.entries(hero.skills)
    .filter(([, value]) => value > 0)
    .sort(([a, av], [b, bv]) => {
      const af = BASE_SKILL_IDS.has(a) ? 0 : 1;
      const bf = BASE_SKILL_IDS.has(b) ? 0 : 1;
      if (af !== bf) return af - bf;
      return bv - av || a.localeCompare(b);
    });

  return (
    <>
      <div
        className="m-anim-fade absolute inset-0 z-20 hidden bg-bg/50 backdrop-blur-[2px] md:block"
        onPointerDown={closeOverlay}
        aria-hidden="true"
      />
      <aside
        role="dialog"
        aria-modal="true"
        aria-label={`${hero.name} dossier`}
        className="m-anim-fade absolute inset-y-0 right-0 z-30 flex w-full flex-col border-l border-line bg-surface shadow-2xl shadow-black/60 md:w-[min(30rem,44%)]"
      >
        <header className="flex shrink-0 items-start gap-3 border-b border-line bg-elevated/40 p-4">
          <Portrait hero={hero} />
          <div className="min-w-0 flex-1">
            <p className="truncate font-mono text-xs text-cyan">{hero.homeWorld}</p>
            <h2 className="truncate font-display text-3xl font-semibold uppercase leading-none tracking-wide text-fg">
              {hero.name}
            </h2>
            <p className="mt-1 truncate text-sm text-muted">{hero.epithet}</p>
            <p className="mt-1 flex flex-wrap items-center gap-x-2 gap-y-1 text-sm">
              <span className="text-gold">{stars(hero.star)}</span>
              <span className="text-fg">{hero.profession}</span>
            </p>
            <div className="mt-2 flex flex-wrap gap-1.5">
              <span className="m-chip border-cyan/40 text-cyan">
                Lv {hero.level}/{cap}
              </span>
              <span className="m-chip">{hero.faction}</span>
              <span className="m-chip">ceiling {hero.growthCeiling}★</span>
              {hero.isAnomaly ? <span className="m-chip border-violet/50 text-violet">Anomaly</span> : null}
            </div>
          </div>
          <button type="button" onClick={closeOverlay} className="m-iconbtn" aria-label="Close dossier">
            <X size={20} />
          </button>
        </header>

        <div className="m-panel-body space-y-5">
          <p className="text-sm leading-snug text-muted">{hero.bio}</p>

          <section>
            <div className="mb-2 flex items-baseline justify-between">
              <h3 className="font-mono text-xs font-medium uppercase tracking-[0.18em] text-muted">Condition</h3>
              <span className="font-mono text-xs text-muted">
                {STATION_NAMES[hero.station] ?? hero.station} · {TERRACE_NAMES[hero.terrace]}
              </span>
            </div>
            <div className="grid grid-cols-2 gap-x-4 gap-y-3">
              <Meter label="Loyalty" value={hero.loyalty} tone="bg-emerald" />
              <Meter label="Stress" value={hero.stress} tone={hero.stress >= 70 ? "bg-crimson" : "bg-gold"} />
              <Meter label="Composure" value={hero.composure} tone="bg-cyan" />
              <Meter label="Sanity" value={hero.sanity} tone={hero.sanity < 40 ? "bg-crimson" : "bg-violet"} />
              <Meter
                label="Origin memory"
                value={hero.originMemory}
                max={1}
                tone="bg-gold"
                display={`${Math.round(hero.originMemory * 100)}%`}
              />
              <Meter
                label="Weapon durability"
                value={hero.weaponDurability}
                tone={hero.weaponDurability > 50 ? "bg-emerald" : hero.weaponDurability > 20 ? "bg-gold" : "bg-crimson"}
                title="At zero durability the hero fights improvised (attack × 0.6) and gains extra stress."
              />
            </div>
            <p className="mt-2 font-mono text-[11px] text-muted">
              {hero.weapon}
              {hero.weaponMaker && hero.weaponMaker !== "Unknown" ? ` · forged by ${hero.weaponMaker}` : " · maker unknown"}
              {hero.weaponDurability <= 0 ? <span className="text-crimson"> · IMPROVISED</span> : null}
            </p>
          </section>

          <section>
            <div className="mb-2 flex items-baseline justify-between">
              <h3 className="font-mono text-xs font-medium uppercase tracking-[0.18em] text-muted">Attributes</h3>
              <span className="font-mono text-xs text-muted">
                {hero.xp}/{xpToNext(hero.level)} xp{atCap ? " · rank cap" : ""}
              </span>
            </div>
            <div className="grid grid-cols-4 gap-2">
              {(
                [
                  ["STR", hero.strength, "text-crimson"],
                  ["DEX", hero.dexterity, "text-emerald"],
                  ["INT", hero.intelligence, "text-cyan"],
                  ["STA", hero.stamina, "text-gold"],
                ] as const
              ).map(([label, value, tone]) => (
                <div key={label} className="m-card px-2 py-2 text-center">
                  <p className="font-mono text-[11px] uppercase tracking-wider text-muted">{label}</p>
                  <p className={cx("font-display text-2xl font-semibold leading-none tabular-nums", tone)}>
                    {Math.round(value)}
                  </p>
                </div>
              ))}
            </div>
            <div className="mt-2">
              <Meter
                label="Experience"
                value={atCap ? 1 : hero.xp}
                max={atCap ? 1 : xpToNext(hero.level)}
                tone="bg-cyan"
                display={atCap ? "Rank cap reached" : `${hero.xp}/${xpToNext(hero.level)}`}
              />
            </div>
          </section>

          <section>
            <div className="mb-2 flex items-baseline justify-between">
              <h3 className="font-mono text-xs font-medium uppercase tracking-[0.18em] text-muted">Injuries</h3>
              <span className="font-mono text-xs text-muted">{hero.injuries.length}/3</span>
            </div>
            {hero.injuries.length === 0 ? (
              <p className="flex items-center gap-2 text-sm text-emerald">
                <Shield size={15} aria-hidden="true" /> Uninjured
              </p>
            ) : (
              <ul className="flex flex-wrap gap-1.5">
                {hero.injuries.map((injury) => (
                  <li key={injury} className="m-chip border-crimson/50 text-crimson">
                    <HeartPulse size={12} aria-hidden="true" /> {injury}
                  </li>
                ))}
              </ul>
            )}
            <div className="mt-2 flex flex-wrap items-center gap-2">
              <button
                type="button"
                onClick={() => treat(hero.id)}
                disabled={Boolean(treatReason)}
                title={treatReason ?? "Treat one injury"}
                className="m-btn m-btn-emerald m-btn-sm"
              >
                <HeartPulse size={15} aria-hidden="true" /> Treat · {TREAT_COST}g
              </button>
              <span className={cx("font-mono text-[11px]", treatReason ? "text-muted" : "text-emerald")}>
                {treatReason ?? "Removes the newest injury"}
              </span>
            </div>
          </section>

          <section>
            <h3 className="mb-2 font-mono text-xs font-medium uppercase tracking-[0.18em] text-muted">Engraving</h3>
            <div
              className={cx(
                "rounded-lg border p-3",
                hero.engravingAwake ? "border-gold/50 bg-gold/5" : "border-line bg-bg/50",
              )}
            >
              <div className="flex flex-wrap items-center justify-between gap-2">
                <p className="flex items-center gap-2 font-display text-xl font-semibold uppercase leading-none tracking-wide text-fg">
                  <Sparkles size={16} className={hero.engravingAwake ? "text-gold" : "text-muted"} aria-hidden="true" />
                  {engraving?.name ?? skillLabel(hero.engraving)}
                </p>
                <span className={cx("m-chip", hero.engravingAwake ? "border-gold/50 text-gold" : "text-muted")}>
                  {hero.engravingAwake ? "Awake" : "Dormant"}
                </span>
              </div>
              <p className="mt-2 text-sm leading-snug text-muted">
                {engraving?.blurb ?? "No record of this engraving survives in the archive."}
              </p>
              <p className="mt-2 font-mono text-[11px] text-muted">
                {hero.engravingAwake ? "Wakes through promotion." : "Wakes when this hero is promoted."}
                {hero.traits.length > 0 ? ` Traits: ${hero.traits.join(" · ")}` : ""}
              </p>
            </div>
          </section>

          <section>
            <h3 className="mb-2 font-mono text-xs font-medium uppercase tracking-[0.18em] text-muted">Skills</h3>
            {skillEntries.length === 0 ? (
              <p className="text-sm text-muted">No proficiencies yet.</p>
            ) : (
              <ul className="flex flex-wrap gap-1.5">
                {skillEntries.map(([id, value]) => {
                  const fused = !BASE_SKILL_IDS.has(id);
                  return (
                    <li
                      key={id}
                      title={FUSION_BLURBS[id] ?? (fused ? "Fused skill" : `${skillLabel(id)} proficiency`)}
                      className={cx(
                        "inline-flex items-center gap-1.5 rounded-md border px-2 py-1 font-mono text-xs leading-none",
                        fused ? "border-violet/50 bg-violet/10 text-violet" : "border-line bg-bg/60 text-fg",
                      )}
                    >
                      {fused ? <Sparkles size={12} aria-hidden="true" /> : null}
                      <span>{skillLabel(id)}</span>
                      <span className={cx("font-semibold", fused ? "text-violet" : "text-muted")}>{skillRank(id, value)}</span>
                    </li>
                  );
                })}
              </ul>
            )}
            <p className="mt-2 font-mono text-[11px] text-muted">Base skills fuse at 8/8 in combat.</p>
          </section>

          <section>
            <div className="mb-2 flex items-baseline justify-between">
              <h3 className="font-mono text-xs font-medium uppercase tracking-[0.18em] text-muted">Station</h3>
              <span className="font-mono text-xs text-cyan">{STATION_NAMES[hero.station] ?? hero.station}</span>
            </div>
            <div className="grid grid-cols-2 gap-2 sm:grid-cols-3">
              {STATION_ORDER.map((entry) => {
                const Icon = entry.icon;
                const active = hero.station === entry.id;
                return (
                  <button
                    key={entry.id}
                    type="button"
                    aria-pressed={active}
                    onClick={() => assignStation(hero.id, entry.id)}
                    className={cx("m-btn m-btn-sm justify-start", active && "m-btn-cyan")}
                  >
                    <Icon size={15} aria-hidden="true" />
                    <span className="truncate">{STATION_NAMES[entry.id] ?? entry.id}</span>
                  </button>
                );
              })}
            </div>
          </section>

          <section>
            <div className="mb-2 flex items-baseline justify-between">
              <h3 className="font-mono text-xs font-medium uppercase tracking-[0.18em] text-muted">Terrace</h3>
              <span className="font-mono text-xs text-cyan">{TERRACE_NAMES[hero.terrace]}</span>
            </div>
            <div className="grid grid-cols-3 gap-2">
              {TERRACES.map((terrace) => {
                const active = hero.terrace === terrace;
                return (
                  <button
                    key={terrace}
                    type="button"
                    aria-pressed={active}
                    onClick={() => setTerrace(hero.id, terrace)}
                    className={cx("m-btn m-btn-sm flex-col gap-0.5 py-1.5", active && "m-btn-cyan")}
                  >
                    <span className="flex items-center gap-1.5">
                      <BedDouble size={14} aria-hidden="true" /> T{terrace}
                    </span>
                    <span className="font-sans text-[11px] font-normal normal-case tracking-normal text-muted">
                      {TERRACE_NAMES[terrace]}
                    </span>
                  </button>
                );
              })}
            </div>
          </section>

          <section className="rounded-lg border border-line bg-bg/40 p-3">
            <h3 className="mb-2 font-mono text-xs font-medium uppercase tracking-[0.18em] text-muted">Quick actions</h3>
            <div className="flex flex-wrap gap-2">
              <button
                type="button"
                disabled={Boolean(sparReason)}
                title={sparReason ?? "Settle a sworn feud (−8 stress, +3 loyalty for both)"}
                onClick={() => spar(hero.id)}
                className="m-btn m-btn-sm"
              >
                <Swords size={15} aria-hidden="true" /> Spar
              </button>
              <button
                type="button"
                onClick={() => openOverlay("promotion")}
                className="m-btn m-btn-violet m-btn-sm"
              >
                <TrendingUp size={15} aria-hidden="true" /> Promotion chamber
              </button>
              <button
                type="button"
                disabled={Boolean(promoReason)}
                title={promoReason ?? "Seal the blast doors and begin the trial"}
                onClick={() => {
                  openOverlay("promotion");
                  startPromotion(hero.id);
                }}
                className="m-btn m-btn-cyan m-btn-sm"
              >
                Begin trial · {stoneCost} stone{stoneCost === 1 ? "" : "s"}
              </button>
            </div>
            <p className="mt-2 font-mono text-[11px] text-crimson">{promoReason ?? "Eligible: the chamber will seal for 8.5s of blackout."}</p>
          </section>
        </div>
      </aside>
    </>
  );
}
