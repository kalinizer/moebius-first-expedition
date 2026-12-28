import { useEffect, useRef } from "react";
import { ArrowRight, Coins, DoorOpen, Flame, HeartPulse, Skull, Sparkles, Swords, TrendingUp } from "lucide-react";
import { useGame } from "@/game/store";
import { playCue } from "@/components/game/audio";
import { SectionLabel, cx } from "@/components/game/ui";

type Tones = { dot: string; text: string };

function highlightTone(line: string): Tones {
  const lower = line.toLowerCase();
  if (lower.includes("fusion") || lower.includes("awaken")) return { dot: "border-violet bg-violet", text: "text-violet" };
  if (lower.includes("refuse")) return { dot: "border-gold bg-gold", text: "text-gold" };
  if (lower.includes("fail") || lower.includes("dead") || lower.includes("fall") || lower.includes("broken")) {
    return { dot: "border-crimson bg-crimson", text: "text-crimson" };
  }
  if (lower.includes("clear") || lower.includes("victory") || lower.includes("evacuat")) {
    return { dot: "border-emerald bg-emerald", text: "text-emerald" };
  }
  return { dot: "border-cyan bg-cyan", text: "text-fg" };
}

export function DebriefPanel() {
  const screen = useGame((state) => state.screen);
  const debrief = useGame((state) => state.debrief);
  const dismissDebrief = useGame((state) => state.dismissDebrief);
  const cued = useRef<unknown>(null);

  useEffect(() => {
    if (screen === "debrief" && debrief && cued.current !== debrief) {
      cued.current = debrief;
      playCue(debrief.victory ? "victory" : "defeat");
    }
  }, [screen, debrief]);

  if (screen !== "debrief" || !debrief) return null;

  const victory = debrief.victory;
  const extracted = victory && (debrief.extracted ?? /evacuat/i.test(debrief.highlights[0] ?? ""));
  const headline = victory ? (extracted ? "Extracted" : "Floor Cleared") : "Expedition Broken";
  const headlineTone = victory ? (extracted ? "text-gold" : "text-emerald") : "text-crimson";
  const HeadIcon = victory ? (extracted ? DoorOpen : Swords) : Skull;
  const timeline = debrief.highlights.filter((line, index, list) => list.indexOf(line) === index);

  const tiles: { label: string; value: string; icon: typeof Coins; tone: string; border: string }[] = [
    { label: "Gold", value: `+${debrief.gold}`, icon: Coins, tone: "text-gold", border: "border-gold/40" },
    { label: "Renown", value: `+${debrief.renown}`, icon: Flame, tone: "text-emerald", border: "border-emerald/40" },
    { label: "Fallen", value: `${debrief.deaths.length}`, icon: Skull, tone: "text-crimson", border: "border-crimson/40" },
    { label: "Injuries", value: `${debrief.injuries.length}`, icon: HeartPulse, tone: "text-gold", border: "border-gold/40" },
  ];
  if (typeof debrief.xpGained === "number" && debrief.xpGained > 0) {
    tiles.splice(2, 0, {
      label: "XP each",
      value: `+${debrief.xpGained}`,
      icon: TrendingUp,
      tone: "text-cyan",
      border: "border-cyan/40",
    });
  }
  const fiveTiles = tiles.length > 4;

  return (
    <section
      role="dialog"
      aria-modal="true"
      aria-label="After action report"
      className="m-anim-fade absolute inset-0 z-40 flex items-center justify-center p-3 md:p-6"
    >
      <div className="m-panel m-anim-rise max-w-2xl">
        <header className="m-panel-head">
          <div className="min-w-0">
            <p className="m-eyebrow">After action · Floor {debrief.floor}</p>
            <h2
              className={cx(
                "mt-1 flex items-center gap-2 font-display text-3xl font-semibold uppercase leading-none tracking-wide sm:text-4xl",
                headlineTone,
              )}
            >
              <HeadIcon size={26} aria-hidden="true" />
              <span className="truncate">{headline}</span>
            </h2>
            <p className="mt-1 truncate font-mono text-xs text-muted">{debrief.title}</p>
          </div>
        </header>

        <div className="m-panel-body">
          <div className={cx("grid grid-cols-2 gap-2", fiveTiles ? "sm:grid-cols-5" : "sm:grid-cols-4")}>
            {tiles.map((tile, index) => {
              const Icon = tile.icon;
              return (
                <div
                  key={tile.label}
                  className={cx(
                    "rounded-lg border bg-bg/50 px-3 py-2.5",
                    tile.border,
                    fiveTiles && index === 4 && "col-span-2 sm:col-span-1",
                  )}
                >
                  <p className="flex items-center gap-1.5 font-mono text-xs uppercase tracking-wider text-muted">
                    <Icon size={13} className={tile.tone} aria-hidden="true" /> {tile.label}
                  </p>
                  <p className={cx("mt-1 font-display text-2xl font-semibold leading-none tabular-nums", tile.tone)}>
                    {tile.value}
                  </p>
                </div>
              );
            })}
          </div>

          <div className="mt-5">
            <SectionLabel>Timeline</SectionLabel>
            {timeline.length === 0 ? (
              <p className="m-note">The floor left no record.</p>
            ) : (
              <ol className="ml-1.5 border-l border-line pl-4">
                {timeline.map((line) => {
                  const tone = highlightTone(line);
                  return (
                    <li key={line} className="relative pb-3 pl-1 last:pb-0">
                      <span
                        className={cx("absolute -left-[21px] top-1.5 h-2.5 w-2.5 rounded-full border-2 border-bg", tone.dot)}
                        aria-hidden="true"
                      />
                      <p className={cx("text-sm leading-snug", tone.text)}>{line}</p>
                    </li>
                  );
                })}
              </ol>
            )}
          </div>

          {debrief.deaths.length > 0 ? (
            <div className="mt-5">
              <SectionLabel right={`${debrief.deaths.length} lost`}>Fallen</SectionLabel>
              <ul className="grid gap-2">
                {debrief.deaths.map((death) => (
                  <li
                    key={death.name}
                    className="flex items-center gap-2 rounded-lg border border-crimson/40 bg-crimson/10 px-3 py-2 text-sm text-crimson"
                  >
                    <Skull size={15} className="shrink-0" aria-hidden="true" />
                    <span className="min-w-0">
                      <span className="font-semibold">{death.name}</span>
                      <span className="text-crimson/80"> — {death.weapon} to the archive.</span>
                    </span>
                  </li>
                ))}
              </ul>
            </div>
          ) : null}

          {debrief.injuries.length > 0 ? (
            <div className="mt-5">
              <SectionLabel>Injuries</SectionLabel>
              <ul className="flex flex-wrap gap-2">
                {debrief.injuries.map((injury) => (
                  <li key={`${injury.name}-${injury.injury}`} className="m-chip border-gold/40 text-gold">
                    <HeartPulse size={13} aria-hidden="true" />
                    <span className="text-fg">{injury.name}</span>
                    <span className="text-gold">{injury.injury}</span>
                  </li>
                ))}
              </ul>
            </div>
          ) : null}

          {debrief.fusions.length > 0 ? (
            <div className="mt-5">
              <SectionLabel>Fusions awakened</SectionLabel>
              <ul className="flex flex-wrap gap-2">
                {debrief.fusions.map((name) => (
                  <li key={name} className="m-chip border-violet/40 text-violet">
                    <Sparkles size={13} aria-hidden="true" />
                    <span className="font-semibold">{name}</span>
                  </li>
                ))}
              </ul>
            </div>
          ) : null}
        </div>

        <footer className="flex shrink-0 flex-col gap-2 border-t border-line bg-elevated/40 px-4 py-3 sm:flex-row sm:items-center sm:justify-between">
          <p className="font-mono text-xs text-muted">
            {extracted
              ? "Evacuated with survivors. XP, scrap and partial gold are already logged."
              : victory
                ? "Rewards are already in the citadel ledger."
                : "Scrap and survivors were dragged back to the citadel."}
          </p>
          <button type="button" onClick={dismissDebrief} className="m-btn m-btn-primary w-full sm:w-auto">
            Return to citadel <ArrowRight size={18} aria-hidden="true" />
          </button>
        </footer>
      </div>
    </section>
  );
}
