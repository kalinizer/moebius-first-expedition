import { useEffect, useRef } from "react";
import { Activity, HeartPulse, Hexagon, Skull, Sparkles, TrendingUp } from "lucide-react";
import { PROMO_STONE_COST, starCap } from "@/game/balance";
import { useGame } from "@/game/store";
import { Hint, Meter, OverlayShell, ResChip, SectionLabel, cx, stars } from "@/components/game/ui";

type Sample = { t: number; heart: number };

const TRIAL_SECONDS = 8.5;
const ECG_WINDOW = 6.5;
const HEART_MIN = 52;
const HEART_MAX = 178;

function drawEcg(canvas: HTMLCanvasElement, samples: Sample[], resolved: boolean, success: boolean) {
  const rect = canvas.getBoundingClientRect();
  if (rect.width < 2 || rect.height < 2) return;
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  const cw = Math.max(1, Math.floor(rect.width * dpr));
  const ch = Math.max(1, Math.floor(rect.height * dpr));
  if (canvas.width !== cw) canvas.width = cw;
  if (canvas.height !== ch) canvas.height = ch;
  const ctx = canvas.getContext("2d");
  if (!ctx) return;
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  const w = rect.width;
  const h = rect.height;

  ctx.fillStyle = "#04070c";
  ctx.fillRect(0, 0, w, h);

  // Monitor graticule
  ctx.strokeStyle = "rgba(56, 189, 248, 0.10)";
  ctx.lineWidth = 1;
  ctx.beginPath();
  for (let x = 16; x < w; x += 16) {
    ctx.moveTo(Math.round(x) + 0.5, 0);
    ctx.lineTo(Math.round(x) + 0.5, h);
  }
  for (let y = 16; y < h; y += 16) {
    ctx.moveTo(0, Math.round(y) + 0.5);
    ctx.lineTo(w, Math.round(y) + 0.5);
  }
  ctx.stroke();

  const mapX = (t: number, startT: number) => ((t - startT) / ECG_WINDOW) * w;
  const mapY = (heart: number) => h - 8 - ((heart - HEART_MIN) / (HEART_MAX - HEART_MIN)) * (h - 16);

  // Threshold guides at 60 and 160 bpm
  ctx.strokeStyle = "rgba(139, 155, 176, 0.18)";
  ctx.setLineDash([4, 6]);
  ctx.beginPath();
  for (const bpm of [60, 160]) {
    const y = mapY(bpm);
    ctx.moveTo(0, y);
    ctx.lineTo(w, y);
  }
  ctx.stroke();
  ctx.setLineDash([]);

  if (samples.length < 2) return;
  const now = samples[samples.length - 1]!.t;
  const startT = Math.max(0, now - ECG_WINDOW);
  const visible = samples.filter((sample) => sample.t >= startT - 0.1);
  if (visible.length < 2) return;

  const tone = resolved && success ? "#34d399" : "#f43f5e";
  const fill = resolved && success ? "rgba(52, 211, 153, 0.12)" : "rgba(244, 63, 94, 0.12)";

  // Area under the trace
  ctx.beginPath();
  ctx.moveTo(mapX(visible[0]!.t, startT), h);
  for (const sample of visible) ctx.lineTo(mapX(sample.t, startT), mapY(sample.heart));
  ctx.lineTo(mapX(visible[visible.length - 1]!.t, startT), h);
  ctx.closePath();
  ctx.fillStyle = fill;
  ctx.fill();

  // Waveform
  ctx.beginPath();
  visible.forEach((sample, index) => {
    const x = mapX(sample.t, startT);
    const y = mapY(sample.heart);
    if (index === 0) ctx.moveTo(x, y);
    else ctx.lineTo(x, y);
  });
  ctx.strokeStyle = tone;
  ctx.lineWidth = 2;
  ctx.lineJoin = "round";
  ctx.lineCap = "round";
  ctx.shadowColor = tone;
  ctx.shadowBlur = 10;
  ctx.stroke();
  ctx.shadowBlur = 0;

  // Leading marker
  const last = visible[visible.length - 1]!;
  const lx = mapX(last.t, startT);
  const ly = mapY(last.heart);
  ctx.fillStyle = tone;
  ctx.beginPath();
  ctx.arc(lx, ly, 3.5, 0, Math.PI * 2);
  ctx.fill();
  ctx.strokeStyle = tone;
  ctx.globalAlpha = 0.45;
  ctx.lineWidth = 1;
  ctx.beginPath();
  ctx.moveTo(lx, 0);
  ctx.lineTo(lx, h);
  ctx.stroke();
  ctx.globalAlpha = 1;
}

export function PromotionOverlay() {
  const overlay = useGame((state) => state.overlay);
  const allHeroes = useGame((state) => state.heroes);
  const promo = useGame((state) => state.promo);
  const stones = useGame((state) => state.stones);
  const startPromotion = useGame((state) => state.startPromotion);
  const tickPromotion = useGame((state) => state.tickPromotion);
  const closeOverlay = useGame((state) => state.closeOverlay);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const samplesRef = useRef<Sample[]>([]);
  const logsRef = useRef<HTMLDivElement | null>(null);
  const promoId = promo?.heroId ?? null;
  const promoResolved = Boolean(promo?.resolved);
  const active = overlay === "promotion" && Boolean(promo) && !promoResolved;
  const logCount = promo?.logs.length ?? 0;

  // Reset waveform samples whenever a new subject enters the chamber.
  useEffect(() => {
    samplesRef.current = [];
  }, [promoId]);

  // Drive the trial and the ECG polyline from the same rAF loop.
  useEffect(() => {
    if (!active) return;
    let raf = 0;
    let last = performance.now();
    const loop = (now: number) => {
      const dt = Math.min(0.05, (now - last) / 1000);
      last = now;
      tickPromotion(dt);
      const current = useGame.getState().promo;
      const canvas = canvasRef.current;
      if (current && canvas) {
        const samples = samplesRef.current;
        const tail = samples[samples.length - 1];
        if (tail && current.elapsed < tail.t) samples.length = 0;
        if (!tail || current.elapsed - (samples[samples.length - 1]?.t ?? -1) > 0.012) {
          samples.push({ t: current.elapsed, heart: current.heart });
          if (samples.length > 600) samples.splice(0, samples.length - 600);
        }
        drawEcg(canvas, samples, current.resolved, current.success);
        if (current.resolved) return;
      }
      raf = requestAnimationFrame(loop);
    };
    raf = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(raf);
  }, [active, tickPromotion]);

  // Keep the frozen waveform painted once the trial resolves.
  useEffect(() => {
    if (overlay !== "promotion" || !promo || !promo.resolved) return;
    const canvas = canvasRef.current;
    if (canvas) drawEcg(canvas, samplesRef.current, true, promo.success);
  }, [overlay, promo, promo?.resolved, promo?.success]);

  // Follow the telemetry tail.
  useEffect(() => {
    const el = logsRef.current;
    if (el) el.scrollTop = el.scrollHeight;
  }, [logCount]);

  if (overlay !== "promotion") return null;

  const living = allHeroes.filter((hero) => hero.alive);

  if (!promo) {
    return (
      <OverlayShell
        eyebrow="High keep"
        title="Promotion Chamber"
        icon={<TrendingUp size={24} className="text-violet" aria-hidden="true" />}
        onClose={closeOverlay}
        closeLabel="Close promotion"
        size="max-w-2xl"
      >
        <div className="flex flex-wrap items-center gap-2">
          <ResChip icon={<Hexagon size={13} />} label="Attribute Stones" value={stones} tone="text-violet" />
          <span className="m-chip">
            <span className="text-muted">Living heroes</span>
            <span className="font-semibold text-fg">{living.length}</span>
          </span>
        </div>
        <Hint className="mt-3">
            The chamber seals the blast doors for {TRIAL_SECONDS} seconds. The camera dies; you read a heartbeat and mana. A
            hero needs to be at rank level cap and pay the stone cost. Failure means death.
          </Hint>

        <div className="mt-4">
          <SectionLabel right={`${living.length} in the citadel`}>Who enters the dark</SectionLabel>
          {living.length === 0 ? (
            <div className="m-note">No one is left to stand trial.</div>
          ) : (
            <ul className="grid gap-2">
              {living.map((hero) => {
                const cap = starCap(hero.star);
                const cost = PROMO_STONE_COST[hero.star] ?? 1;
                const reasons: string[] = [];
                if (hero.star >= 6) reasons.push("Max star rank (6★)");
                if (hero.level < cap) reasons.push(`Needs Lv ${cap} — now ${hero.level}`);
                if (stones < cost) reasons.push(`Needs ${cost} stone${cost === 1 ? "" : "s"} — have ${stones}`);
                const eligible = reasons.length === 0;
                return (
                  <li
                    key={hero.id}
                    className={cx(
                      "rounded-lg border p-3",
                      eligible ? "border-cyan/50 bg-cyan/5" : "border-line bg-bg/50",
                    )}
                  >
                    <div className="flex flex-wrap items-start justify-between gap-3">
                      <div className="min-w-0 flex-1 basis-48">
                        <p className="flex flex-wrap items-baseline gap-x-2 gap-y-1">
                          <span className="font-display text-xl font-semibold uppercase leading-none tracking-wide text-fg">
                            {hero.name}
                          </span>
                          <span className="text-gold">{stars(hero.star)}</span>
                          <span className="font-mono text-xs text-muted">{hero.profession}</span>
                        </p>
                        <div className="mt-2 flex flex-wrap gap-1.5">
                          <span className={cx("m-chip", hero.level >= cap ? "border-emerald/40 text-emerald" : "")}>
                            Lv {hero.level}/{cap}
                          </span>
                          <span className={cx("m-chip", stones >= cost ? "border-violet/40 text-violet" : "border-crimson/50 text-crimson")}>
                            <Hexagon size={11} aria-hidden="true" /> {cost} stone{cost === 1 ? "" : "s"}
                          </span>
                          <span className="m-chip">
                            <Activity size={11} aria-hidden="true" /> composure {Math.round(hero.composure)} · sanity{" "}
                            {Math.round(hero.sanity)}
                          </span>
                        </div>
                        {!eligible ? (
                          <p className="mt-2 font-mono text-[11px] text-crimson">{reasons.join(" · ")}</p>
                        ) : (
                          <p className="mt-2 font-mono text-[11px] text-emerald">
                            Eligible · {cost} stone{cost === 1 ? "" : "s"} will be consumed when the doors seal.
                          </p>
                        )}
                      </div>
                      <button
                        type="button"
                        disabled={!eligible}
                        title={eligible ? "Seal the blast doors" : reasons.join(" · ")}
                        onClick={() => startPromotion(hero.id)}
                        className="m-btn m-btn-sm m-btn-cyan shrink-0"
                      >
                        <TrendingUp size={15} aria-hidden="true" /> Begin trial
                      </button>
                    </div>
                  </li>
                );
              })}
            </ul>
          )}
        </div>
      </OverlayShell>
    );
  }

  const subject = allHeroes.find((hero) => hero.id === promo.heroId) ?? null;
  const subjectName = subject?.name ?? "Subject";
  const elapsed = Math.min(promo.elapsed, TRIAL_SECONDS);
  const heartTone = promo.heart > 140 ? "text-crimson" : promo.heart < 75 ? "text-gold" : "text-fg";

  return (
    <OverlayShell
      eyebrow="High keep"
      title="Blackout Trial"
      icon={<TrendingUp size={24} className="text-violet" aria-hidden="true" />}
      onClose={closeOverlay}
      closeLabel="Close promotion"
      size="max-w-2xl"
    >
      {/* CRT monitor */}
      <div className="m-anim-flicker overflow-hidden rounded-xl border border-crimson/40 bg-black m-glow-crimson-soft">
        <div className="flex flex-wrap items-center justify-between gap-2 border-b border-line/80 bg-bg/80 px-3 py-2 font-mono text-xs">
          <span className="inline-flex items-center gap-2 font-semibold uppercase tracking-[0.18em] text-crimson">
            <span className="m-anim-blink inline-block h-2 w-2 rounded-full bg-crimson" aria-hidden="true" />
            [Camera signal blocked]
          </span>
          <span className="text-muted">
            <span className="text-fg">{subjectName}</span> · T+{elapsed.toFixed(1)}s / {TRIAL_SECONDS.toFixed(1)}s
          </span>
        </div>

        <div className="relative h-36 w-full sm:h-44">
          <canvas ref={canvasRef} className="absolute inset-0 h-full w-full" aria-label="Heartbeat waveform" />
          <div className="m-scanlines pointer-events-none absolute inset-0 opacity-70" aria-hidden="true" />
          <div className="pointer-events-none absolute inset-x-0 top-0 h-16 overflow-hidden" aria-hidden="true">
            <div className="m-scanbeam h-full w-full" />
          </div>
          <div className="pointer-events-none absolute left-2 top-2 font-mono text-[11px] uppercase tracking-widest text-crimson/80">
            ECG · lead II
          </div>
          <div className="pointer-events-none absolute bottom-2 right-2 font-mono text-[11px] uppercase tracking-widest text-muted/80">
            {promo.resolved ? "Signal terminated" : "Live feed"}
          </div>
        </div>

        <div className="grid grid-cols-3 gap-2 border-t border-line/80 bg-bg/80 p-3">
          <div className="min-w-0">
            <p className="flex items-center gap-1.5 font-mono text-[11px] uppercase tracking-wider text-muted">
              <HeartPulse size={13} className="text-crimson" aria-hidden="true" /> Heart
            </p>
            <p className={cx("mt-1 font-display text-3xl font-semibold leading-none tabular-nums sm:text-4xl", heartTone)}>
              {Math.round(promo.heart)}
              <span className="ml-1 font-mono text-[11px] font-normal text-muted">bpm</span>
            </p>
          </div>
          <div className="min-w-0">
            <p className="flex items-center gap-1.5 font-mono text-[11px] uppercase tracking-wider text-muted">
              <Sparkles size={13} className="text-cyan" aria-hidden="true" /> Mana
            </p>
            <p className="mt-1 font-display text-3xl font-semibold leading-none tabular-nums text-cyan sm:text-4xl">
              {Math.round(promo.mana)}
              <span className="ml-1 font-mono text-[11px] font-normal text-muted">%</span>
            </p>
            <div className="m-bar mt-2">
              <span className="m-bar-fill bg-cyan" style={{ width: `${Math.max(0, Math.min(100, promo.mana))}%` }} />
            </div>
          </div>
          <div className="min-w-0">
            <p className="flex items-center gap-1.5 font-mono text-[11px] uppercase tracking-wider text-muted">
              <Activity size={13} className="text-violet" aria-hidden="true" /> Elapsed
            </p>
            <p className="mt-1 font-display text-3xl font-semibold leading-none tabular-nums text-fg sm:text-4xl">
              {elapsed.toFixed(1)}
              <span className="ml-1 font-mono text-[11px] font-normal text-muted">s</span>
            </p>
            <div className="m-bar mt-2">
              <span
                className="m-bar-fill bg-violet"
                style={{ width: `${Math.max(0, Math.min(100, (elapsed / TRIAL_SECONDS) * 100))}%` }}
              />
            </div>
          </div>
        </div>
      </div>

      {promo.resolved && subject ? (
        <div
          className={cx(
            "m-anim-rise mt-4 rounded-xl border p-4",
            promo.success ? "border-emerald/60 bg-emerald/10" : "border-crimson/60 bg-crimson/10",
          )}
        >
          <p
            className={cx(
              "flex items-center gap-2 font-display text-2xl font-semibold uppercase leading-none tracking-wide sm:text-3xl",
              promo.success ? "text-emerald" : "text-crimson",
            )}
          >
            {promo.success ? <Sparkles size={24} aria-hidden="true" /> : <Skull size={24} aria-hidden="true" />}
            {promo.success ? "Promotion granted" : "The room is empty"}
          </p>
          <p className="mt-2 text-sm leading-relaxed text-fg">
            {promo.success
              ? `The blast doors grind open. ${subject.name} walks out a ${stars(subject.star)} ${subject.profession}; the engraving is awake and the homeworld burns a little brighter in them.`
              : `The blast doors grind open. ${subject.name} is dead. The archive takes the weapon; the chamber keeps the rest.`}
          </p>
          <div className="mt-3 flex flex-wrap items-center gap-2">
            <span className={cx("m-chip", promo.success ? "border-emerald/50 text-emerald" : "border-crimson/50 text-crimson")}>
              {promo.success ? `${stars(subject.star)} · Lv cap ${starCap(subject.star)}` : "Relic added to the archive"}
            </span>
            <span className="m-chip">
              Heart {Math.round(promo.heart)} bpm · mana {Math.round(promo.mana)}%
            </span>
          </div>
          <div className="mt-3">
            <button type="button" onClick={closeOverlay} className="m-btn m-btn-primary w-full sm:w-auto">
              Close monitor
            </button>
          </div>
        </div>
      ) : (
        <div className="mt-4">
          <div className="mb-2 flex items-baseline justify-between">
            <h3 className="font-mono text-xs font-medium uppercase tracking-[0.18em] text-muted">Telemetry</h3>
            <span className="font-mono text-xs text-muted">{promo.logs.length} lines intercepted</span>
          </div>
          <div
            ref={logsRef}
            className="max-h-36 overflow-y-auto overscroll-contain rounded-lg border border-line bg-bg/60 p-2.5 font-mono text-xs leading-relaxed"
            aria-live="polite"
          >
            {promo.logs.map((line, index) => {
              const latest = index === promo.logs.length - 1;
              return (
                <p key={`${index}-${line}`} className={cx("flex gap-2", latest ? "text-fg" : "text-muted")}>
                  <span className="shrink-0 text-muted/70">T+{(index * 1.3).toFixed(1)}s</span>
                  <span className="min-w-0">{line}</span>
                </p>
              );
            })}
          </div>
          <div className="mt-3">
            <Meter
              label="Trial clock"
              value={elapsed}
              max={TRIAL_SECONDS}
              tone={promo.heart > 140 ? "bg-crimson" : "bg-violet"}
              display={`${elapsed.toFixed(1)} / ${TRIAL_SECONDS.toFixed(1)}s`}
            />
          </div>
          <Hint className="mt-3">Do not close the monitor until the doors open. The trial resolves on its own at {TRIAL_SECONDS.toFixed(1)}s.</Hint>
        </div>
      )}
    </OverlayShell>
  );
}
