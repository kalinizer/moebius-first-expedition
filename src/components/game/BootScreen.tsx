import { useState } from "react";
import { Check, ChevronRight, Clock3, Radio, Shield, Skull, Sparkles, Users } from "lucide-react";
import { DIFFICULTY_LABEL } from "@/game/balance";
import { clockLabel } from "@/game/sim/clock";
import { fromDisk } from "@/game/sim/save";
import { useGame } from "@/game/store";
import type { Difficulty } from "@/game/types";
import { cx } from "@/components/game/ui";

const CHOICES: { id: Difficulty; title: string; body: string; tone: string; ring: string; icon: typeof Radio }[] = [
  {
    id: "standard",
    title: "Standard",
    body: "1★ flood the plaza. A 4★ is rare, not a myth. Iselle still warns you.",
    tone: "text-emerald",
    ring: "border-emerald",
    icon: Radio,
  },
  {
    id: "hardcore",
    title: "Hardcore",
    body: "Enemies hit harder. Synthesis panic spreads. Stars thin out.",
    tone: "text-gold",
    ring: "border-gold",
    icon: Shield,
  },
  {
    id: "unmeasurable",
    title: "Unmeasurable",
    body: "Hell-seed. A 1★ anomaly is guaranteed. Cultivate civilians or die.",
    tone: "text-crimson",
    ring: "border-crimson",
    icon: Skull,
  },
];

const PILLARS: { icon: typeof Users; title: string; body: string }[] = [
  { icon: Users, title: "Unique recruits", body: "Every pull is a person with a world, a craft and a grudge. Zero clones." },
  { icon: Sparkles, title: "Three terraces", body: "Courtyard, terrace and keep. You command from the top; they bleed below." },
  { icon: Clock3, title: "Ironman clock", body: "One real hour is three in-world hours. Shifts, rations, injuries — all permanent." },
];

export function BootScreen() {
  const newGame = useGame((state) => state.newGame);
  const continueGame = useGame((state) => state.continueGame);
  const [difficulty, setDifficulty] = useState<Difficulty>("standard");
  const [seed, setSeed] = useState("");
  const saved = fromDisk();
  const savedLiving = saved ? saved.heroes.filter((hero) => hero.alive).length : 0;

  return (
    <main className="relative h-dvh w-full overflow-x-hidden overflow-y-auto bg-bg text-fg">
      <div className="m-grid pointer-events-none absolute inset-0 opacity-50" aria-hidden="true" />
      <div className="m-vignette pointer-events-none absolute inset-0" aria-hidden="true" />

      <div className="relative mx-auto flex min-h-full w-full max-w-6xl flex-col px-4 py-6 md:px-10 md:py-10">
        <header className="flex items-center justify-between gap-3">
          <p className="m-eyebrow">Moebius Client // Prototype 0.1</p>
          <span className="inline-flex items-center gap-1.5 font-mono text-xs text-emerald">
            <span className="m-anim-pulse inline-block h-1.5 w-1.5 rounded-full bg-emerald" aria-hidden="true" />
            Link stable
          </span>
        </header>

        <div className="mt-6 grid flex-1 content-start gap-8 lg:grid-cols-[1.1fr_0.9fr] lg:content-center lg:items-center lg:gap-12">
          <section>
            <h1 className="font-display text-6xl font-bold uppercase leading-[0.85] tracking-wide text-fg sm:text-7xl md:text-8xl">
              Moebius<span className="text-cyan">.</span>
            </h1>
            <p className="mt-3 font-mono text-sm uppercase tracking-[0.16em] text-cyan">
              Prototype 0.1 — The First Expedition
            </p>
            <p className="mt-4 max-w-xl text-base leading-relaxed text-muted md:text-lg">
              You are the Master, not the hero. Unique recruits. Three terraces. A goblin frontier that does not give
              people back.
            </p>

            <ul className="mt-6 grid gap-3">
              {PILLARS.map((pillar) => {
                const Icon = pillar.icon;
                return (
                  <li key={pillar.title} className="flex items-start gap-3">
                    <span className="mt-0.5 inline-flex h-8 w-8 shrink-0 items-center justify-center rounded-lg border border-line bg-surface text-cyan">
                      <Icon size={16} aria-hidden="true" />
                    </span>
                    <span className="min-w-0">
                      <span className="block font-display text-lg font-semibold uppercase leading-none tracking-wide text-fg">
                        {pillar.title}
                      </span>
                      <span className="mt-1 block text-sm text-muted">{pillar.body}</span>
                    </span>
                  </li>
                );
              })}
            </ul>
          </section>

          <section className="m-panel border-line bg-surface/95">
            <header className="m-panel-head">
              <div>
                <p className="m-eyebrow">Client boot</p>
                <h2 className="m-title mt-1">New expedition</h2>
              </div>
              <span className="m-chip hidden sm:inline-flex">v0.1</span>
            </header>

            <div className="m-panel-body">
              <p id="difficulty-label" className="font-mono text-xs uppercase tracking-[0.18em] text-muted">
                Difficulty
              </p>
              <div className="mt-2 grid gap-2" role="group" aria-labelledby="difficulty-label">
                {CHOICES.map((choice) => {
                  const active = difficulty === choice.id;
                  const Icon = choice.icon;
                  return (
                    <button
                      key={choice.id}
                      type="button"
                      aria-pressed={active}
                      onClick={() => setDifficulty(choice.id)}
                      className={cx(
                        "flex min-h-12 w-full items-start gap-3 rounded-lg border px-4 py-3 text-left transition-colors",
                        active ? cx("bg-elevated", choice.ring) : "border-line bg-bg/50 hover:border-muted/60",
                      )}
                    >
                      <span
                        className={cx(
                          "mt-0.5 inline-flex h-9 w-9 shrink-0 items-center justify-center rounded-md border bg-bg/60",
                          active ? cx(choice.ring, choice.tone) : "border-line text-muted",
                        )}
                      >
                        <Icon size={17} aria-hidden="true" />
                      </span>
                      <span className="min-w-0 flex-1">
                        <span className="flex items-center justify-between gap-2">
                          <span className={cx("font-display text-xl font-semibold uppercase leading-none tracking-wide", choice.tone)}>
                            {choice.title}
                          </span>
                          {active ? (
                            <span className="inline-flex items-center gap-1 font-mono text-[11px] uppercase tracking-wider text-cyan">
                              <Check size={13} aria-hidden="true" /> Armed
                            </span>
                          ) : null}
                        </span>
                        <span className="mt-1.5 block text-sm leading-snug text-muted">{choice.body}</span>
                      </span>
                    </button>
                  );
                })}
              </div>

              <label htmlFor="account-seed" className="mt-5 block font-mono text-xs uppercase tracking-[0.18em] text-muted">
                Account seed
                <input
                  id="account-seed"
                  value={seed}
                  onChange={(event) => setSeed(event.target.value)}
                  placeholder="Leave blank to roll a new ironman seed"
                  autoComplete="off"
                  spellCheck={false}
                  className="m-input mt-2"
                />
              </label>

              <div className="mt-5 grid gap-2">
                <button
                  type="button"
                  onClick={() => newGame(difficulty, seed)}
                  className="m-btn m-btn-primary w-full text-xl"
                >
                  <Radio size={18} aria-hidden="true" /> Open the client
                  <ChevronRight size={18} aria-hidden="true" />
                </button>
                {saved ? (
                  <button
                    type="button"
                    onClick={() => continueGame()}
                    className="m-btn w-full text-xl"
                  >
                    <Shield size={18} aria-hidden="true" /> Resume ironman
                  </button>
                ) : null}
              </div>

              {saved ? (
                <p className="mt-3 rounded-lg border border-line bg-bg/50 px-3 py-2 font-mono text-xs text-muted">
                  Saved run · <span className="text-cyan">{saved.accountLabel}</span> · {clockLabel(saved.day, saved.hour)} ·{" "}
                  {DIFFICULTY_LABEL[saved.difficulty]} · {savedLiving}/{saved.housingCap} alive
                </p>
              ) : (
                <p className="mt-3 rounded-lg border border-dashed border-line bg-bg/40 px-3 py-2 font-mono text-xs text-muted">
                  No ironman signal on this device yet.
                </p>
              )}
            </div>

            <footer className="flex shrink-0 items-center gap-2 border-t border-line bg-elevated/40 px-4 py-3 font-mono text-xs text-muted">
              <Skull size={14} className="shrink-0 text-crimson" aria-hidden="true" />
              <span>Permadeath is the save. Force-closing does not rewind a pull.</span>
            </footer>
          </section>
        </div>
      </div>
    </main>
  );
}
