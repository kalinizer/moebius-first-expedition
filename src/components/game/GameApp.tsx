import { useEffect } from "react";
import { ChevronRight, Sparkles, TriangleAlert } from "lucide-react";
import { ISELLE_STEPS } from "@/game/content/iselle";
import { useGame } from "@/game/store";
import { BootScreen } from "@/components/game/BootScreen";
import { CitadelStage } from "@/components/game/CitadelStage";
import { CombatStage } from "@/components/game/CombatStage";
import { DebriefPanel } from "@/components/game/DebriefPanel";
import { GiftPanel } from "@/components/game/GiftPanel";
import { HeroDossier } from "@/components/game/HeroDossier";
import { MemorialDrawer } from "@/components/game/MemorialDrawer";
import { PromotionOverlay } from "@/components/game/PromotionOverlay";
import { SmithyPanel } from "@/components/game/SmithyPanel";
import { SummonPlaza } from "@/components/game/SummonPlaza";
import { SynthesisPanel } from "@/components/game/SynthesisPanel";
import { TelemetryBar } from "@/components/game/TelemetryBar";
import { CodexPanel } from "@/components/game/CodexPanel";
import { CraftPanel } from "@/components/game/CraftPanel";
import { RelationsPanel } from "@/components/game/RelationsPanel";
import { TowerPanel } from "@/components/game/TowerPanel";
import { playCue, unlockAudio } from "@/components/game/audio";
import { cx } from "@/components/game/ui";

export function GameApp() {
  const ready = useGame((state) => state.ready);
  const screen = useGame((state) => state.screen);
  const overlay = useGame((state) => state.overlay);
  const notice = useGame((state) => state.notice);
  const step = useGame((state) => state.iselleStep);
  const hydrate = useGame((state) => state.hydrate);
  const advanceIselle = useGame((state) => state.advanceIselle);
  const clearNotice = useGame((state) => state.clearNotice);

  useEffect(() => {
    hydrate();
  }, [hydrate]);

  // Optional audio: unlock on the first gesture and tick softly on real button presses.
  useEffect(() => {
    const onPointer = () => unlockAudio();
    const onClick = (event: MouseEvent) => {
      const target = event.target instanceof Element ? event.target.closest("button") : null;
      if (target && !(target as HTMLButtonElement).disabled) playCue("click");
    };
    window.addEventListener("pointerdown", onPointer, { passive: true });
    document.addEventListener("click", onClick, true);
    return () => {
      window.removeEventListener("pointerdown", onPointer);
      document.removeEventListener("click", onClick, true);
    };
  }, []);

  // Escape closes the top overlay (or dismisses the debrief report).
  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if (event.key !== "Escape") return;
      const state = useGame.getState();
      if (state.overlay) {
        event.preventDefault();
        state.closeOverlay();
      } else if (state.screen === "debrief") {
        event.preventDefault();
        state.dismissDebrief();
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, []);

  // Notices fade on their own so they never sit on top of the HUD forever.
  useEffect(() => {
    if (!notice) return;
    const timer = window.setTimeout(() => useGame.getState().clearNotice(), 5200);
    return () => window.clearTimeout(timer);
  }, [notice]);

  if (!ready) {
    return (
      <main className="flex h-dvh items-center justify-center bg-bg font-mono text-sm text-cyan">
        <span className="m-anim-pulse">Linking Moebius…</span>
      </main>
    );
  }
  if (screen === "boot") return <BootScreen />;

  const card = screen === "citadel" ? ISELLE_STEPS[step] : undefined;
  const totalSteps = ISELLE_STEPS.length;

  return (
    <main className="relative flex h-dvh w-full flex-col overflow-hidden bg-bg font-sans text-fg">
      <TelemetryBar />
      <div className={cx("relative min-h-0 flex-1", screen === "debrief" && "pointer-events-none opacity-40")}>
        {screen === "combat" ? <CombatStage /> : <CitadelStage />}
      </div>
      <HeroDossier />
      <SummonPlaza />
      <SynthesisPanel />
      <PromotionOverlay />
      <MemorialDrawer />
      <SmithyPanel />
      <GiftPanel />
      <TowerPanel />
      <CraftPanel />
      <RelationsPanel />
      <CodexPanel />
      <DebriefPanel />
      {notice ? (
        <div className="pointer-events-none absolute inset-x-0 top-20 z-50 flex justify-center px-3 md:top-16" role="status" aria-live="polite">
          <button
            type="button"
            onClick={clearNotice}
            title="Dismiss notice"
            className="m-anim-rise pointer-events-auto inline-flex min-h-12 max-w-full items-center gap-2 rounded-lg border border-gold/70 bg-elevated px-4 py-2 text-left text-sm text-gold shadow-xl shadow-black/50"
          >
            <TriangleAlert size={16} className="shrink-0" aria-hidden="true" />
            <span className="min-w-0">{notice}</span>
          </button>
        </div>
      ) : null}
      {card && !overlay ? (
        <section
          aria-label="Guide fairy Iselle"
          className="m-panel m-anim-rise absolute left-3 right-3 top-20 z-30 border-cyan/40 bg-surface/95 p-3 md:right-auto md:top-[4.25rem] md:w-[23rem]"
        >
          <div className="flex items-center justify-between gap-2">
            <p className="flex items-center gap-1.5 font-mono text-[11px] font-medium uppercase tracking-[0.22em] text-cyan">
              <Sparkles size={13} aria-hidden="true" /> Guide fairy · Iselle
            </p>
            <span className="font-mono text-[11px] text-muted">
              {step + 1}/{totalSteps}
            </span>
          </div>
          <h2 className="mt-1.5 font-display text-2xl font-semibold uppercase leading-none tracking-wide text-fg">
            {card.title}
          </h2>
          <p className="mt-1.5 text-sm leading-snug text-muted">{card.body}</p>
          <div className="mt-3 flex items-center justify-between gap-3">
            <span className="flex gap-1" aria-hidden="true">
              {ISELLE_STEPS.map((_, index) => (
                <span
                  key={index}
                  className={cx("h-1.5 rounded-full", index === step ? "w-4 bg-cyan" : index < step ? "w-1.5 bg-cyan/50" : "w-1.5 bg-line")}
                />
              ))}
            </span>
            <button type="button" onClick={advanceIselle} className="m-btn m-btn-cyan m-btn-sm">
              {step + 1 >= totalSteps ? "Dismiss Iselle" : "Next"}
              <ChevronRight size={15} aria-hidden="true" />
            </button>
          </div>
        </section>
      ) : null}
    </main>
  );
}
