import { Coins, Gem, Gift, Heart, HeartHandshake } from "lucide-react";
import { GIFTS } from "@/game/content/gifts";
import { useGame } from "@/game/store";
import { Hint, Meter, OverlayShell, ResChip, stars, cx } from "@/components/game/ui";

export function GiftPanel() {
  const overlay = useGame((state) => state.overlay);
  const hero = useGame((state) => state.heroes.find((entry) => entry.id === state.selectedHeroId && entry.alive));
  const gold = useGame((state) => state.gold);
  const gems = useGame((state) => state.gems);
  const giftHero = useGame((state) => state.giftHero);
  const closeOverlay = useGame((state) => state.closeOverlay);
  if (overlay !== "gift") return null;

  return (
    <OverlayShell
      eyebrow="High keep"
      title="Gifting Pavilion"
      icon={<Gift size={24} className="text-gold" aria-hidden="true" />}
      onClose={closeOverlay}
      closeLabel="Close gifts"
      size="max-w-xl"
    >
      <div className="flex flex-wrap items-center gap-2">
        <ResChip icon={<Coins size={13} />} label="Gold" value={gold.toLocaleString()} tone="text-gold" />
        <ResChip icon={<Gem size={13} />} label="Gems" value={gems} tone="text-cyan" />
      </div>

      {hero ? (
        <div className="m-card mt-3 p-3">
          <div className="flex flex-wrap items-baseline justify-between gap-2">
            <p className="font-display text-xl font-semibold uppercase leading-none tracking-wide text-fg">
              <span className="mr-2 text-gold">{stars(hero.star)}</span>
              {hero.name}
            </p>
            <p className="font-mono text-xs text-muted">{hero.profession}</p>
          </div>
          <div className="mt-3 grid grid-cols-2 gap-3">
            <Meter label="Loyalty" value={hero.loyalty} tone="bg-emerald" />
            <Meter label="Stress" value={hero.stress} tone="bg-crimson" />
          </div>
        </div>
      ) : (
        <div className="m-note mt-3">
          <HeartHandshake size={22} className="mx-auto mb-2 text-muted" aria-hidden="true" />
          No hero selected. Close this panel and tap a hero on the citadel, then return.
        </div>
      )}

      <ul className="mt-4 grid gap-2">
        {GIFTS.map((gift) => {
          const have = gift.currency === "gold" ? gold : gems;
          const short = Math.max(0, gift.cost - have);
          const blocked = !hero || short > 0;
          const reason = !hero
            ? "Select a hero first"
            : short > 0
              ? `Need ${short.toLocaleString()} more ${gift.currency}`
              : null;
          return (
            <li key={gift.id} className={cx("m-card p-3", blocked && "opacity-80")}>
              <div className="flex flex-wrap items-start justify-between gap-3">
                <div className="min-w-0 flex-1 basis-52">
                  <p className="font-display text-xl font-semibold uppercase leading-none tracking-wide text-fg">
                    {gift.name}
                  </p>
                  <p className="mt-1.5 text-sm leading-snug text-muted">{gift.blurb}</p>
                  <div className="mt-2 flex flex-wrap gap-1.5">
                    <span className="m-chip border-emerald/40 text-emerald">
                      <Heart size={12} aria-hidden="true" /> Loyalty +{gift.loyalty}
                    </span>
                    <span className="m-chip border-cyan/40 text-cyan">Stress −{gift.stress}</span>
                  </div>
                </div>
                <div className="flex shrink-0 flex-col items-stretch gap-1.5 sm:items-end">
                  <button
                    type="button"
                    disabled={blocked}
                    onClick={() => hero && giftHero(hero.id, gift.id)}
                    className={cx(
                      "m-btn m-btn-sm w-full sm:w-auto",
                      gift.currency === "gold" ? "m-btn-gold" : "m-btn-cyan",
                    )}
                  >
                    {gift.currency === "gold" ? <Coins size={15} aria-hidden="true" /> : <Gem size={15} aria-hidden="true" />}
                    Give · {gift.cost.toLocaleString()} {gift.currency}
                  </button>
                  {reason ? (
                    <p className="text-right font-mono text-[11px] text-crimson">{reason}</p>
                  ) : (
                    <p className="text-right font-mono text-[11px] text-muted">Have {have.toLocaleString()}</p>
                  )}
                </div>
              </div>
            </li>
          );
        })}
      </ul>

      <Hint className="mt-3">Trust is purchased slowly. Stress relief lands immediately, so gift before a shift or a raid.</Hint>
    </OverlayShell>
  );
}
