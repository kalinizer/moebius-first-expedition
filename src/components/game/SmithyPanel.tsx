import { useEffect, useState } from "react";
import { X } from "lucide-react";
import { useGame } from "@/game/store";

export function SmithyPanel() {
  const overlay = useGame((state) => state.overlay);
  const hero = useGame((state) => state.heroes.find((entry) => entry.id === state.selectedHeroId && entry.alive));
  const forgeCommit = useGame((state) => state.forgeCommit);
  const closeOverlay = useGame((state) => state.closeOverlay);
  const [marker, setMarker] = useState(0);
  const [strikes, setStrikes] = useState<number[]>([]);
  const [done, setDone] = useState(false);

  useEffect(() => {
    if (overlay !== "smithy") return;
    const started = performance.now();
    let raf = 0;
    const loop = (now: number) => {
      const t = (now - started) / 1000;
      setMarker((Math.sin(t * 3.1) + 1) / 2);
      if (t >= 5) setDone(true);
      else raf = requestAnimationFrame(loop);
    };
    raf = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(raf);
  }, [overlay]);

  useEffect(() => {
    if (overlay === "smithy") {
      setStrikes([]);
      setDone(false);
    }
  }, [overlay]);

  if (overlay !== "smithy") return null;

  const strike = () => {
    if (done || strikes.length >= 3) return;
    const accuracy = Math.max(0, 1 - Math.min(1, Math.abs(marker - 0.72) * 2));
    const next = [...strikes, accuracy];
    setStrikes(next);
    if (next.length >= 3) setDone(true);
  };

  const finish = () => {
    const quality = strikes.length ? strikes.reduce((a, b) => a + b, 0) / strikes.length : 0.2;
    forgeCommit(quality);
    closeOverlay();
  };

  return (
    <section className="absolute inset-0 z-30 flex items-end bg-bg/70 p-4">
      <div className="w-full border border-line bg-surface p-4">
        <div className="flex items-center justify-between">
          <h2 className="font-display text-3xl">Smithy</h2>
          <button type="button" onClick={closeOverlay} className="min-h-12 min-w-12 border border-line" aria-label="Close smithy">
            <X className="mx-auto" size={18} />
          </button>
        </div>
        <p className="mt-1 text-sm text-muted">
          {hero ? `${hero.name}'s ${hero.weapon}` : "Select a hero in the yard first."} · 200 gold · sweet spot at 72%
        </p>
        <div className="relative mt-4 h-8 border border-line bg-bg">
          <div className="absolute top-0 h-full w-1 bg-gold" style={{ left: "72%" }} />
          <div className="absolute top-0 h-full w-2 bg-cyan" style={{ left: `${marker * 100}%` }} />
        </div>
        <div className="mt-4 flex gap-2">
          <button type="button" onClick={strike} className="min-h-12 bg-gold px-4 font-display text-xl text-bg">
            Strike
          </button>
          <button type="button" onClick={finish} disabled={!done && strikes.length === 0} className="min-h-12 border border-line px-4 disabled:opacity-40">
            Quench
          </button>
        </div>
        <p className="mt-2 font-mono text-xs text-muted">{strikes.map((hit) => `${Math.round(hit * 100)}%`).join(" · ") || "Waiting for heat."}</p>
      </div>
    </section>
  );
}
