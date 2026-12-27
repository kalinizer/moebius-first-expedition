import { useEffect } from "react";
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

export function GameApp() {
  const ready = useGame((state) => state.ready);
  const screen = useGame((state) => state.screen);
  const notice = useGame((state) => state.notice);
  const step = useGame((state) => state.iselleStep);
  const hydrate = useGame((state) => state.hydrate);
  const advanceIselle = useGame((state) => state.advanceIselle);
  const clearNotice = useGame((state) => state.clearNotice);

  useEffect(() => {
    hydrate();
  }, [hydrate]);

  useEffect(() => {
    const unlock = () => {
      const Ctx = window.AudioContext || (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
      if (!Ctx) return;
      const audio = new Ctx();
      void audio.resume().then(() => {
        const osc = audio.createOscillator();
        const gain = audio.createGain();
        osc.frequency.value = 440;
        gain.gain.value = 0.02;
        osc.connect(gain);
        gain.connect(audio.destination);
        osc.start();
        osc.stop(audio.currentTime + 0.05);
      });
      window.removeEventListener("pointerdown", unlock);
    };
    window.addEventListener("pointerdown", unlock);
    return () => window.removeEventListener("pointerdown", unlock);
  }, []);

  if (!ready) {
    return (
      <main className="flex h-dvh items-center justify-center bg-bg font-mono text-sm text-cyan">
        Linking Moebius…
      </main>
    );
  }
  if (screen === "boot") return <BootScreen />;

  const card = ISELLE_STEPS[step];

  return (
    <main className="relative flex h-dvh w-full flex-col overflow-hidden bg-bg font-sans text-fg">
      <TelemetryBar />
      <div className={`relative min-h-0 flex-1 ${screen === "debrief" ? "pointer-events-none opacity-40" : ""}`}>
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
        <button
          type="button"
          onClick={clearNotice}
          className="absolute left-1/2 top-16 z-50 min-h-12 -translate-x-1/2 border border-gold bg-elevated px-4 text-gold"
        >
          {notice}
        </button>
      ) : null}
      {card ? (
        <section className="absolute bottom-20 left-3 z-30 w-[min(100%-1.5rem,22rem)] border border-cyan bg-surface p-3">
          <p className="font-mono text-xs text-cyan">ISELLE</p>
          <h2 className="font-display text-2xl">{card.title}</h2>
          <p className="mt-1 text-sm text-muted">{card.body}</p>
          <button type="button" onClick={advanceIselle} className="mt-3 min-h-12 border border-cyan px-3 text-cyan">
            {step + 1 >= ISELLE_STEPS.length ? "Dismiss Iselle" : "Next"}
          </button>
        </section>
      ) : null}
    </main>
  );
}
