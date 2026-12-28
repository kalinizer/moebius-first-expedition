import { useEffect, useState } from "react";
import { Anvil, Coins, Flame } from "lucide-react";
import { useGame } from "@/game/store";
import { Hint, Meter, OverlayShell, ResChip, cx } from "@/components/game/ui";

const FORGE_COST = 200;
const SWEET = 0.72;
const SWEET_BAND = 0.155; // ±0.0775 around the marker = 85%+ accuracy
const HEAT_WINDOW = 5;

function grade(accuracy: number): { label: string; tone: string } {
  if (accuracy >= 0.85) return { label: "Perfect", tone: "border-emerald/50 text-emerald" };
  if (accuracy >= 0.6) return { label: "Good", tone: "border-gold/50 text-gold" };
  return { label: "Cold", tone: "border-crimson/50 text-crimson" };
}

export function SmithyPanel() {
  const overlay = useGame((state) => state.overlay);
  const hero = useGame((state) => state.heroes.find((entry) => entry.id === state.selectedHeroId && entry.alive));
  const gold = useGame((state) => state.gold);
  const forgeCommit = useGame((state) => state.forgeCommit);
  const closeOverlay = useGame((state) => state.closeOverlay);
  const [marker, setMarker] = useState(0);
  const [elapsed, setElapsed] = useState(0);
  const [strikes, setStrikes] = useState<number[]>([]);
  const [done, setDone] = useState(false);

  useEffect(() => {
    if (overlay !== "smithy") return;
    setStrikes([]);
    setDone(false);
    setElapsed(0);
    setMarker(0);
    const started = performance.now();
    let raf = 0;
    const loop = (now: number) => {
      const t = Math.min(HEAT_WINDOW, (now - started) / 1000);
      setElapsed(t);
      setMarker((Math.sin(t * 3.1) + 1) / 2);
      if (t >= HEAT_WINDOW) {
        setDone(true);
        return;
      }
      raf = requestAnimationFrame(loop);
    };
    raf = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(raf);
  }, [overlay]);

  if (overlay !== "smithy") return null;

  const canForge = Boolean(hero) && gold >= FORGE_COST;
  const blockReason = !hero
    ? "Select a living hero on the citadel first."
    : gold < FORGE_COST
      ? `Need ${FORGE_COST - gold} more gold.`
      : null;
  const remaining = Math.max(0, HEAT_WINDOW - elapsed);
  const quality = strikes.length ? strikes.reduce((sum, hit) => sum + hit, 0) / strikes.length : 0.2;
  const strengthGain = Math.round(4 + quality * 10);

  const strike = () => {
    if (done || strikes.length >= 3 || !canForge) return;
    const accuracy = Math.max(0, 1 - Math.min(1, Math.abs(marker - SWEET) * 2));
    const next = [...strikes, accuracy];
    setStrikes(next);
    if (next.length >= 3) setDone(true);
  };

  const finish = () => {
    if (!canForge || (!done && strikes.length === 0)) return;
    forgeCommit(quality);
    closeOverlay();
  };

  return (
    <OverlayShell
      eyebrow="Middle terrace"
      title="Smithy"
      icon={<Anvil size={24} className="text-gold" aria-hidden="true" />}
      onClose={closeOverlay}
      closeLabel="Close smithy"
      size="max-w-lg"
      align="bottom"
    >
      <div className="flex flex-wrap items-center gap-2">
        <ResChip icon={<Coins size={13} />} label="Gold" value={gold.toLocaleString()} tone="text-gold" />
        <span className={cx("m-chip", gold >= FORGE_COST ? "border-gold/40 text-gold" : "border-crimson/50 text-crimson")}>
          Forge cost <span className="font-semibold">{FORGE_COST}g</span>
        </span>
        <span className="m-chip">
          <Flame size={13} aria-hidden="true" /> Heat{" "}
          <span className={cx("font-semibold", remaining <= 1.5 ? "text-crimson" : "text-gold")}>
            {remaining.toFixed(1)}s
          </span>
        </span>
      </div>

      <p className="mt-3 text-sm text-muted">
        {hero ? (
          <>
            <span className="font-semibold text-fg">{hero.name}</span> · {hero.weapon} · durability{" "}
            <span className={cx("font-mono", hero.weaponDurability <= 25 ? "text-crimson" : "text-fg")}>
              {Math.round(hero.weaponDurability)}
            </span>
          </>
        ) : (
          "No hero at the anvil."
        )}
      </p>

      <div className="mt-4">
        <div className="mb-2 flex items-baseline justify-between font-mono text-xs text-muted">
          <span>Heat zone</span>
          <span className="text-gold">Sweet spot {Math.round(SWEET * 100)}%</span>
        </div>
        <div className="relative h-12 overflow-hidden rounded-lg border border-line bg-bg">
          <div className="absolute inset-y-0 right-0 w-1/4 bg-elevated/40" aria-hidden="true" />
          <div
            className="absolute inset-y-0 border-x border-gold/60 bg-gold/20"
            style={{ left: `${(SWEET - SWEET_BAND / 2) * 100}%`, width: `${SWEET_BAND * 100}%` }}
            aria-hidden="true"
          />
          <div className="absolute inset-y-0 w-px bg-gold" style={{ left: `${SWEET * 100}%` }} aria-hidden="true" />
          <div
            className={cx(
              "absolute inset-y-1 w-1.5 -translate-x-1/2 rounded-full transition-colors",
              Math.abs(marker - SWEET) <= SWEET_BAND / 2 ? "m-glow-emerald bg-emerald" : "bg-cyan",
            )}
            style={{ left: `${marker * 100}%` }}
            aria-hidden="true"
          />
        </div>
        <div className="mt-1 flex justify-between font-mono text-[11px] text-muted">
          <span>0%</span>
          <span>100%</span>
        </div>
      </div>

      <div className="mt-4 grid grid-cols-2 gap-2">
        <button
          type="button"
          onClick={strike}
          disabled={!canForge || done || strikes.length >= 3}
          title={blockReason ?? (done ? "Heat window closed" : "Strike while the marker is in the gold zone")}
          className="m-btn m-btn-gold w-full text-xl"
        >
          <Anvil size={18} aria-hidden="true" /> Strike
        </button>
        <button
          type="button"
          onClick={finish}
          disabled={!canForge || (!done && strikes.length === 0)}
          title={blockReason ?? "Quench and commit the weapon"}
          className="m-btn m-btn-primary w-full text-xl"
        >
          Quench · {FORGE_COST}g
        </button>
      </div>

      <div className="mt-3 flex min-h-7 flex-wrap items-center gap-1.5">
        {strikes.length === 0 ? (
          <span className="font-mono text-xs text-muted">
            {done ? "The heat is gone. Quench to salvage a cold forge." : "Waiting for the first strike."}
          </span>
        ) : (
          strikes.map((hit, index) => {
            const g = grade(hit);
            return (
              <span key={index} className={cx("m-chip", g.tone)}>
                <span className="text-fg">#{index + 1}</span> {Math.round(hit * 100)}% · {g.label}
              </span>
            );
          })
        )}
      </div>

      <div className="mt-3 grid grid-cols-2 gap-3">
        <Meter
          label="Projected quality"
          value={quality * 100}
          tone={quality > 0.66 ? "bg-gold" : quality >= 0.4 ? "bg-cyan" : "bg-crimson"}
          display={`${Math.round(quality * 100)}%`}
        />
        <Meter
          label="Strength gain"
          value={strengthGain}
          max={16}
          tone="bg-emerald"
          display={`+${strengthGain} STR`}
          title="Forge result: strength gained from the quenched weapon"
        />
      </div>
      <p className="mt-2 font-mono text-[11px] text-muted">
        Quench at {Math.round(quality * 100)}%: {quality > 0.66 ? "Masterwork" : "Standard"} weapon · durability restored to 100 ·{" "}
        {Math.min(3, strikes.length)}/3 strikes · {done ? "window closed" : `${remaining.toFixed(1)}s left`}
      </p>

      {blockReason ? (
        <Hint className="mt-3" tone="text-crimson">{blockReason}</Hint>
      ) : (
        <Hint className="mt-3">Three strikes or five seconds of heat. Average accuracy sets quality; above 66% forges a Masterwork.</Hint>
      )}
    </OverlayShell>
  );
}
