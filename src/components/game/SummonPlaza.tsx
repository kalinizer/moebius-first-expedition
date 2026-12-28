import { useEffect, useRef } from "react";
import { Coins, Gem, Sparkles, Users } from "lucide-react";
import { BANNER_RATES, SUMMON_COST } from "@/game/balance";
import { useGame } from "@/game/store";
import type { Banner, Hero } from "@/game/types";
import { playCue } from "@/components/game/audio";
import { Hint, OverlayShell, ResChip, SectionLabel, stars, cx } from "@/components/game/ui";

function formatRate(rate: number): string {
  const pct = rate * 100;
  return `${pct < 1 ? pct.toFixed(2) : pct.toFixed(1)}%`;
}

function Portrait({ hero }: { hero: Hero }) {
  const [skin, hair, cloth, accent] = hero.palette;
  return (
    <div
      className="relative h-28 w-24 shrink-0 overflow-hidden rounded-lg border border-line"
      style={{ background: `linear-gradient(160deg, ${cloth} 0%, #0e1218 85%)` }}
      aria-hidden="true"
    >
      <span className="absolute bottom-0 left-1/2 h-14 w-14 -translate-x-1/2 rounded-t-xl" style={{ background: cloth }} />
      <span
        className="absolute bottom-12 left-1/2 h-3 w-14 -translate-x-1/2 rounded-sm"
        style={{ background: accent, opacity: 0.9 }}
      />
      <span className="absolute left-1/2 top-5 h-10 w-9 -translate-x-1/2 rounded-md" style={{ background: skin }} />
      <span className="absolute left-1/2 top-3 h-5 w-11 -translate-x-1/2 rounded-t-md" style={{ background: hair }} />
      <span
        className="absolute left-1/2 top-9 h-1.5 w-2.5 -translate-x-[170%] rounded-full"
        style={{ background: accent }}
      />
    </div>
  );
}

export function SummonPlaza() {
  const overlay = useGame((state) => state.overlay);
  const heroes = useGame((state) => state.heroes);
  const flash = useGame((state) => state.summonFlash);
  const summon = useGame((state) => state.summon);
  const closeOverlay = useGame((state) => state.closeOverlay);
  const dismissSummon = useGame((state) => state.dismissSummon);
  const difficulty = useGame((state) => state.difficulty);
  const gold = useGame((state) => state.gold);
  const gems = useGame((state) => state.gems);
  const housingCap = useGame((state) => state.housingCap);
  const summonIndex = useGame((state) => state.summonIndex);
  const flashHeroId = flash?.heroId ?? null;
  const lastCue = useRef<string | null>(null);

  useEffect(() => {
    if (overlay === "summon" && flashHeroId && lastCue.current !== flashHeroId) {
      lastCue.current = flashHeroId;
      playCue("summon");
    }
  }, [overlay, flashHeroId]);

  if (overlay !== "summon") return null;

  const pulled = heroes.find((hero) => hero.id === flash?.heroId);
  const living = heroes.filter((hero) => hero.alive).length;
  const housingFull = living >= housingCap;

  const banners: {
    id: Banner;
    title: string;
    currency: "gold" | "gems";
    cost: number;
    have: number;
    icon: typeof Coins;
    tone: string;
    border: string;
    blurb: string;
  }[] = [
    {
      id: "normal",
      title: "Normal banner",
      currency: "gold",
      cost: SUMMON_COST.normal,
      have: gold,
      icon: Coins,
      tone: "text-gold",
      border: "border-gold/40",
      blurb: "A living recruit, never a duplicate. Mostly 1★ civilians with a trade.",
    },
    {
      id: "advanced",
      title: "Advanced banner",
      currency: "gems",
      cost: SUMMON_COST.advanced,
      have: gems,
      icon: Gem,
      tone: "text-cyan",
      border: "border-cyan/40",
      blurb: "Higher star weights. 3★ and 4★ are real possibilities.",
    },
  ];

  return (
    <OverlayShell
      eyebrow="Lower courtyard"
      title="Summoning Plaza"
      icon={<Sparkles size={24} className="text-cyan" aria-hidden="true" />}
      onClose={closeOverlay}
      closeLabel="Close summon"
      size="max-w-2xl"
    >
      <div className="flex flex-wrap items-center gap-2">
        <ResChip icon={<Coins size={13} />} label="Gold" value={gold.toLocaleString()} tone="text-gold" />
        <ResChip icon={<Gem size={13} />} label="Gems" value={gems} tone="text-cyan" />
        <span className={cx("m-chip", housingFull && "border-crimson/50 text-crimson")}>
          <Users size={13} aria-hidden="true" />
          <span className="text-muted">Housing</span>
          <span className={cx("font-semibold", housingFull ? "text-crimson" : "text-fg")}>
            {living}/{housingCap}
          </span>
        </span>
      </div>

      <div className="mt-4 grid gap-3 sm:grid-cols-2">
        {banners.map((banner) => {
          const Icon = banner.icon;
          const short = Math.max(0, banner.cost - banner.have);
          const rates = BANNER_RATES[difficulty][banner.id];
          const blocked = housingFull || short > 0;
          const reason = housingFull
            ? `Housing full (${living}/${housingCap}). Expand the Barracks or clear beds.`
            : short > 0
              ? `Need ${short.toLocaleString()} more ${banner.currency}.`
              : null;
          return (
            <div key={banner.id} className={cx("flex flex-col rounded-xl border bg-bg/50 p-3", banner.border)}>
              <p className="flex items-center gap-2 font-display text-2xl font-semibold uppercase leading-none tracking-wide text-fg">
                <Icon size={20} className={banner.tone} aria-hidden="true" />
                {banner.title}
              </p>
              <p className="mt-2 text-sm leading-snug text-muted">{banner.blurb}</p>
              <div className="mt-3 flex flex-wrap gap-1.5">
                {rates.map((rate, index) => (
                  <span key={index} className="m-chip">
                    <span className="text-gold">{"★".repeat(index + 1)}</span>
                    <span className="font-semibold text-fg">{formatRate(rate)}</span>
                  </span>
                ))}
              </div>
              <div className="mt-3 flex items-center justify-between gap-2 font-mono text-xs">
                <span className="text-muted">Cost</span>
                <span className={cx("font-semibold", short > 0 ? "text-crimson" : banner.tone)}>
                  {banner.cost.toLocaleString()} {banner.currency}
                </span>
              </div>
              <button
                type="button"
                disabled={blocked}
                title={reason ?? `Pull from the ${banner.title.toLowerCase()}`}
                onClick={() => summon(banner.id)}
                className={cx("m-btn mt-3 w-full", banner.id === "normal" ? "m-btn-gold" : "m-btn-cyan")}
              >
                <Icon size={17} aria-hidden="true" /> Pull · {banner.cost.toLocaleString()} {banner.currency}
              </button>
              {reason ? (
                <p className="mt-2 text-center font-mono text-[11px] leading-snug text-crimson">{reason}</p>
              ) : (
                <p className="mt-2 text-center font-mono text-[11px] text-muted">
                  You hold {banner.have.toLocaleString()} {banner.currency}
                </p>
              )}
            </div>
          );
        })}
      </div>

      {difficulty === "unmeasurable" && summonIndex < 2 ? (
        <Hint className="mt-3" tone="text-crimson">Hell-seed rule: the first pull on this account is guaranteed to be a 1★ anomaly.</Hint>
      ) : null}
      {housingFull ? (
        <Hint className="mt-3" tone="text-crimson">Housing is full. Overcrowding sparks brawls — upgrade the Rookie Barracks in the Tower, or make room.</Hint>
      ) : null}

      {pulled ? (
        <div className="m-anim-rise mt-5">
          <SectionLabel right={`${flash?.banner ?? "normal"} pull`}>New arrival</SectionLabel>
          <div className="rounded-xl border border-gold/60 bg-bg/70 p-4">
            <div className="flex items-start gap-4">
              <Portrait hero={pulled} />
              <div className="min-w-0 flex-1">
                <p className="font-display text-3xl font-semibold uppercase leading-none tracking-wide text-fg">
                  {pulled.name}
                </p>
                <p className="mt-1.5 flex flex-wrap items-center gap-x-2 gap-y-1 text-sm">
                  <span className="text-gold">{stars(pulled.star)}</span>
                  <span className="text-fg">{pulled.profession}</span>
                  <span className="font-mono text-xs text-muted">{pulled.faction}</span>
                  {pulled.isAnomaly ? (
                    <span className="m-chip border-violet/50 text-violet">Anomaly</span>
                  ) : null}
                </p>
                <p className="mt-1 font-mono text-xs text-cyan">{pulled.homeWorld}</p>
                <p className="mt-2 text-sm leading-snug text-muted">{pulled.bio}</p>
              </div>
            </div>
            <div className="mt-3 flex flex-wrap items-center gap-2">
              <button type="button" onClick={dismissSummon} className="m-btn m-btn-primary m-btn-sm">
                Dismiss card
              </button>
              <span className="font-mono text-[11px] text-muted">Added to the roster · {living}/{housingCap} beds</span>
            </div>
          </div>
        </div>
      ) : null}
    </OverlayShell>
  );
}
