import { useState } from "react";
import { Radio, Shield, Skull } from "lucide-react";
import { fromDisk } from "@/game/sim/save";
import { useGame } from "@/game/store";
import type { Difficulty } from "@/game/types";

const CHOICES: { id: Difficulty; title: string; body: string; tone: string }[] = [
  {
    id: "standard",
    title: "Standard",
    body: "1★ flood the plaza. A 4★ is rare, not a myth. Iselle still warns you.",
    tone: "text-emerald",
  },
  {
    id: "hardcore",
    title: "Hardcore",
    body: "Enemies hit harder. Synthesis panic spreads. Stars thin out.",
    tone: "text-gold",
  },
  {
    id: "unmeasurable",
    title: "Unmeasurable",
    body: "Hell-seed. A 1★ anomaly is guaranteed. Cultivate civilians or die.",
    tone: "text-crimson",
  },
];

export function BootScreen() {
  const newGame = useGame((state) => state.newGame);
  const continueGame = useGame((state) => state.continueGame);
  const [difficulty, setDifficulty] = useState<Difficulty>("standard");
  const [seed, setSeed] = useState("");
  const saved = fromDisk();

  return (
    <main className="flex h-dvh w-full flex-col overflow-auto bg-bg px-4 py-6 text-fg md:px-10">
      <p className="font-mono text-xs tracking-[0.28em] text-cyan">MOEBIUS CLIENT</p>
      <h1 className="mt-2 font-display text-5xl font-semibold leading-none tracking-wide md:text-7xl">
        FIRST EXPEDITION
      </h1>
      <p className="mt-3 max-w-xl text-muted">
        You are the Master, not the hero. Unique recruits. Three terraces. A goblin frontier that does not give people back.
      </p>

      <div className="mt-8 grid gap-3 md:grid-cols-3">
        {CHOICES.map((choice) => {
          const active = difficulty === choice.id;
          return (
            <button
              key={choice.id}
              type="button"
              onClick={() => setDifficulty(choice.id)}
              className={`min-h-12 rounded-xl border px-4 py-4 text-left ${active ? "border-cyan bg-elevated" : "border-line bg-surface"}`}
            >
              <span className={`font-display text-2xl ${choice.tone}`}>{choice.title}</span>
              <span className="mt-2 block text-sm text-muted">{choice.body}</span>
            </button>
          );
        })}
      </div>

      <label className="mt-6 block max-w-md font-mono text-xs text-muted">
        ACCOUNT SEED
        <input
          value={seed}
          onChange={(event) => setSeed(event.target.value)}
          placeholder="Leave blank to roll a new ironman seed"
          className="mt-2 min-h-12 w-full rounded-lg border border-line bg-surface px-3 font-mono text-sm text-fg outline-none"
        />
      </label>

      <div className="mt-6 flex flex-wrap gap-3">
        <button
          type="button"
          onClick={() => newGame(difficulty, seed)}
          className="inline-flex min-h-12 items-center gap-2 rounded-lg bg-cyan px-5 font-display text-xl text-bg"
        >
          <Radio size={18} /> Open the client
        </button>
        {saved ? (
          <button
            type="button"
            onClick={() => continueGame()}
            className="inline-flex min-h-12 items-center gap-2 rounded-lg border border-line bg-surface px-5 font-display text-xl text-fg"
          >
            <Shield size={18} /> Resume ironman
          </button>
        ) : null}
      </div>

      <p className="mt-8 flex items-center gap-2 font-mono text-xs text-muted">
        <Skull size={14} /> Permadeath is the save. Force-closing does not rewind a pull.
      </p>
    </main>
  );
}
