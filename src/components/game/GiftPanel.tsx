import { X } from "lucide-react";
import { GIFTS } from "@/game/content/gifts";
import { useGame } from "@/game/store";

export function GiftPanel() {
  const overlay = useGame((state) => state.overlay);
  const hero = useGame((state) => state.heroes.find((entry) => entry.id === state.selectedHeroId && entry.alive));
  const giftHero = useGame((state) => state.giftHero);
  const closeOverlay = useGame((state) => state.closeOverlay);
  if (overlay !== "gift") return null;

  return (
    <section className="absolute inset-0 z-30 flex items-center justify-center bg-bg/70 p-4">
      <div className="w-full max-w-lg border border-line bg-surface p-4">
        <div className="flex items-center justify-between">
          <h2 className="font-display text-3xl">Gifting Pavilion</h2>
          <button type="button" onClick={closeOverlay} className="min-h-12 min-w-12 border border-line" aria-label="Close gifts">
            <X className="mx-auto" size={18} />
          </button>
        </div>
        <p className="mt-2 text-sm text-muted">{hero ? `For ${hero.name}.` : "Select a hero first."}</p>
        <ul className="mt-4 grid gap-2">
          {GIFTS.map((gift) => (
            <li key={gift.id}>
              <button
                type="button"
                disabled={!hero}
                onClick={() => hero && giftHero(hero.id, gift.id)}
                className="min-h-12 w-full border border-line px-3 text-left disabled:opacity-40"
              >
                <span className="font-display text-xl">{gift.name}</span>
                <span className="ml-2 font-mono text-xs text-gold">
                  {gift.cost} {gift.currency}
                </span>
                <span className="mt-1 block text-xs text-muted">{gift.blurb}</span>
              </button>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}
