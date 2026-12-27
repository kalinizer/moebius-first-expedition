import { useGame } from "@/game/store";

export function DebriefPanel() {
  const screen = useGame((state) => state.screen);
  const debrief = useGame((state) => state.debrief);
  const dismissDebrief = useGame((state) => state.dismissDebrief);
  if (screen !== "debrief" || !debrief) return null;

  return (
    <section className="absolute inset-0 z-40 flex items-center justify-center bg-bg/80 p-4">
      <div className="w-full max-w-xl border border-line bg-surface p-5">
        <p className="font-mono text-xs text-cyan">AFTER ACTION · FLOOR {debrief.floor}</p>
        <h2 className={`mt-1 font-display text-4xl ${debrief.victory ? "text-emerald" : "text-crimson"}`}>
          {debrief.victory ? "Extracted" : "Broken"} · {debrief.title}
        </h2>
        <ul className="mt-4 grid gap-2 text-sm">
          {debrief.highlights.map((line) => (
            <li key={line} className="border-l-2 border-cyan pl-3">{line}</li>
          ))}
          {debrief.deaths.map((death) => (
            <li key={death.name} className="text-crimson">{death.name} — {death.weapon} to the archive.</li>
          ))}
          {debrief.injuries.map((injury) => (
            <li key={`${injury.name}-${injury.injury}`} className="text-gold">{injury.name}: {injury.injury}</li>
          ))}
          {debrief.fusions.map((name) => (
            <li key={name} className="text-gold">Awakened {name}</li>
          ))}
        </ul>
        <p className="mt-4 font-mono text-xs text-muted">+{debrief.gold} gold · +{debrief.renown} renown</p>
        <button type="button" onClick={dismissDebrief} className="mt-4 min-h-12 bg-cyan px-4 font-display text-xl text-bg">
          Return to citadel
        </button>
      </div>
    </section>
  );
}
