import { useEffect, useRef } from "react";
import { X } from "lucide-react";
import { starCap } from "@/game/balance";
import { useGame } from "@/game/store";

export function PromotionOverlay() {
  const overlay = useGame((state) => state.overlay);
  const allHeroes = useGame((state) => state.heroes);
  const heroes = allHeroes.filter((hero) => hero.alive);
  const promo = useGame((state) => state.promo);
  const stones = useGame((state) => state.stones);
  const startPromotion = useGame((state) => state.startPromotion);
  const tickPromotion = useGame((state) => state.tickPromotion);
  const closeOverlay = useGame((state) => state.closeOverlay);
  const frame = useRef<number>(0);

  useEffect(() => {
    if (overlay !== "promotion" || !promo || promo.resolved) return;
    let last = performance.now();
    const loop = (now: number) => {
      const dt = Math.min(0.05, (now - last) / 1000);
      last = now;
      tickPromotion(dt);
      frame.current = requestAnimationFrame(loop);
    };
    frame.current = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(frame.current);
  }, [overlay, promo?.heroId, promo?.resolved, tickPromotion]);

  if (overlay !== "promotion") return null;
  const subject = heroes.find((hero) => hero.id === promo?.heroId) ?? heroes.find((hero) => hero.id === promo?.heroId);

  return (
    <section className="absolute inset-0 z-30 flex items-center justify-center bg-bg p-4">
      <div className="w-full max-w-xl border border-line bg-surface p-4">
        <div className="flex items-center justify-between">
          <h2 className="font-display text-3xl">Promotion Chamber</h2>
          <button type="button" onClick={closeOverlay} className="min-h-12 min-w-12 border border-line" aria-label="Close promotion">
            <X className="mx-auto" size={18} />
          </button>
        </div>
        {!promo ? (
          <ul className="mt-4 grid max-h-80 gap-2 overflow-y-auto">
            {heroes.map((hero) => (
              <li key={hero.id}>
                <button type="button" onClick={() => startPromotion(hero.id)} className="min-h-12 w-full border border-line px-3 text-left">
                  <span className="font-display text-xl">{hero.name}</span>
                  <span className="ml-2 font-mono text-xs text-muted">
                    Lv {hero.level}/{starCap(hero.star)} · stones {stones}
                  </span>
                </button>
              </li>
            ))}
          </ul>
        ) : (
          <div className="mt-4">
            <p className="font-mono text-xs tracking-[0.2em] text-crimson">CAMERA SIGNAL BLOCKED</p>
            <p className="mt-2 text-sm text-muted">{subject?.name ?? "Subject"} · {promo.elapsed.toFixed(1)}s</p>
            <div className="mt-4 h-16 overflow-hidden border border-line bg-bg">
              <div className="ecg-bar h-full bg-crimson" style={{ width: `${Math.min(100, (promo.heart / 168) * 100)}%` }} />
            </div>
            <p className="mt-2 font-mono text-xs text-cyan">HEART {Math.round(promo.heart)} · MANA {Math.round(promo.mana)}</p>
            <ul className="mt-3 max-h-40 overflow-y-auto font-mono text-xs text-muted">
              {promo.logs.map((line, index) => (
                <li key={`${index}-${line}`}>{line}</li>
              ))}
            </ul>
            {promo.resolved ? (
              <p className={`mt-4 font-display text-2xl ${promo.success ? "text-emerald" : "text-crimson"}`}>
                {promo.success ? "Doors open. A higher star walks out." : "The room is empty."}
              </p>
            ) : null}
          </div>
        )}
      </div>
    </section>
  );
}
