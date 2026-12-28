import { useEffect, useState } from "react";
import { FlaskConical, HeartCrack, ShieldAlert, Skull, Sparkles, Users } from "lucide-react";
import { SYNTH, starCap } from "@/game/balance";
import { useGame } from "@/game/store";
import type { Hero } from "@/game/types";
import { Hint, Meter, OverlayShell, SectionLabel, cx, stars } from "@/components/game/ui";

const ATTRS: { key: "strength" | "dexterity" | "intelligence" | "stamina"; label: string }[] = [
  { key: "strength", label: "STR" },
  { key: "dexterity", label: "DEX" },
  { key: "intelligence", label: "INT" },
  { key: "stamina", label: "STA" },
];

export function SynthesisPanel() {
  const overlay = useGame((state) => state.overlay);
  const allHeroes = useGame((state) => state.heroes);
  const hostId = useGame((state) => state.synthHostId);
  const fodder = useGame((state) => state.synthFodderIds);
  const lobbyStress = useGame((state) => state.lobbyStress);
  const setSynthHost = useGame((state) => state.setSynthHost);
  const toggleFodder = useGame((state) => state.toggleFodder);
  const commitSynthesis = useGame((state) => state.commitSynthesis);
  const closeOverlay = useGame((state) => state.closeOverlay);
  const [armed, setArmed] = useState(false);
  const [committed, setCommitted] = useState<string | null>(null);
  const fodderKey = fodder.join(",");

  useEffect(() => {
    if (overlay !== "synthesis") {
      setArmed(false);
      setCommitted(null);
    }
  }, [overlay]);

  useEffect(() => {
    setArmed(false);
  }, [hostId, fodderKey]);

  if (overlay !== "synthesis") return null;

  const living = allHeroes.filter((hero) => hero.alive);
  const host = living.find((hero) => hero.id === hostId) ?? null;
  const fodderHeroes = fodder
    .map((id) => living.find((hero) => hero.id === id))
    .filter((hero): hero is Hero => Boolean(hero && hero.id !== hostId));
  const count = fodderHeroes.length;

  const gains = ATTRS.map((attr) => ({
    ...attr,
    gain: fodderHeroes.reduce((sum, hero) => sum + hero[attr.key], 0) * SYNTH.statFraction,
  }));
  const xpGain = fodderHeroes.reduce((sum, hero) => sum + 20 * hero.level, 0);
  const sanityLoss = count * SYNTH.sanityPerFodder;
  const panic = count * SYNTH.lobbyPanic;
  const hostSanityAfter = host ? Math.max(0, host.sanity - sanityLoss) : 0;

  let blockReason: string | null = null;
  if (!host) blockReason = "Choose a living host.";
  else if (count === 0) blockReason = "Mark at least one other hero as fodder.";

  const confirm = () => {
    commitSynthesis();
    const after = useGame.getState();
    if (after.notice) {
      setCommitted(null);
    } else {
      const last = after.log[after.log.length - 1];
      setCommitted(last && last.text.includes("absorbs") ? last.text : "Synthesis complete.");
    }
    setArmed(false);
  };

  return (
    <OverlayShell
      eyebrow="Middle terrace"
      title="Synthesis Chamber"
      icon={<FlaskConical size={24} className="text-crimson" aria-hidden="true" />}
      onClose={closeOverlay}
      closeLabel="Close synthesis"
      size="max-w-3xl"
    >
      {committed ? (
        <div className="m-anim-rise mb-4 flex items-start gap-2 rounded-lg border border-violet/50 bg-violet/10 px-3 py-2.5 text-sm">
          <Sparkles size={16} className="mt-0.5 shrink-0 text-violet" aria-hidden="true" />
          <p className="min-w-0">
            <span className="font-semibold text-violet">The chamber falls silent. </span>
            <span className="text-fg">{committed}</span>
          </p>
        </div>
      ) : null}

      <div className="grid gap-4 lg:grid-cols-[1fr_1.1fr]">
        <div className="flex flex-col gap-4">
          <div className="rounded-xl border border-crimson/50 bg-crimson/5 p-3">
            <SectionLabel right={`${count} fodder`}>Forecast</SectionLabel>
            <div className="grid grid-cols-2 gap-x-4 gap-y-2">
              {gains.map((attr) => (
                <div key={attr.key} className="flex items-baseline justify-between font-mono text-xs">
                  <span className="text-muted">{attr.label}</span>
                  <span className={cx("font-semibold", attr.gain > 0 ? "text-emerald" : "text-muted")}>
                    +{attr.gain.toFixed(1)}
                  </span>
                </div>
              ))}
              <div className="flex items-baseline justify-between font-mono text-xs">
                <span className="text-muted">XP</span>
                <span className={cx("font-semibold", xpGain > 0 ? "text-cyan" : "text-muted")}>+{xpGain}</span>
              </div>
              <div className="flex items-baseline justify-between font-mono text-xs">
                <span className="text-muted">Skill fragment</span>
                <span className={cx("font-semibold", count > 0 ? "text-violet" : "text-muted")}>
                  {count > 0 ? "1 skill → rank 1" : "—"}
                </span>
              </div>
            </div>

            <div className="mt-3 grid gap-2">
              <Meter
                label={`Host sanity (−${sanityLoss})`}
                value={hostSanityAfter}
                tone={hostSanityAfter < 35 ? "bg-crimson" : "bg-violet"}
                display={host ? `${Math.round(host.sanity)} → ${Math.round(hostSanityAfter)}` : "no host"}
                title={`Sanity loss is ${SYNTH.sanityPerFodder} per fodder`}
              />
              <Meter
                label={`Lobby panic (+${panic})`}
                value={lobbyStress + panic}
                tone={lobbyStress + panic >= 75 ? "bg-crimson" : "bg-gold"}
                display={`${Math.round(lobbyStress)} → ${Math.round(Math.min(100, lobbyStress + panic))}`}
                title={`Lobby panic is ${SYNTH.lobbyPanic} per fodder`}
              />
            </div>

            <ul className="mt-3 grid gap-1.5 text-xs text-muted">
              <li className="flex items-start gap-1.5">
                <Skull size={13} className="mt-0.5 shrink-0 text-crimson" aria-hidden="true" />
                <span>
                  Fodder is erased forever:{" "}
                  <span className="text-fg">{count > 0 ? fodderHeroes.map((hero) => hero.name).join(", ") : "nobody yet"}</span>
                </span>
              </li>
              <li className="flex items-start gap-1.5">
                <HeartCrack size={13} className="mt-0.5 shrink-0 text-crimson" aria-hidden="true" />
                <span>
                  Host sanity −{SYNTH.sanityPerFodder} per fodder, stress +10, origin memory +0.05. Each fodder also leaves a relic.
                </span>
              </li>
              <li className="flex items-start gap-1.5">
                <Users size={13} className="mt-0.5 shrink-0 text-gold" aria-hidden="true" />
                <span>
                  Lobby panic +{SYNTH.lobbyPanic} per fodder. Every other living hero loses 3 loyalty.
                </span>
              </li>
            </ul>
          </div>

          {armed ? (
            <div className="m-anim-rise rounded-xl border border-crimson bg-crimson/10 p-3">
              <p className="flex items-center gap-2 font-display text-xl font-semibold uppercase leading-none tracking-wide text-crimson">
                <ShieldAlert size={18} aria-hidden="true" /> Irreversible
              </p>
              <p className="mt-2 text-sm text-fg">
                {host?.name} will absorb {fodderHeroes.map((hero) => hero.name).join(", ")}. They do not come back.
              </p>
              <div className="mt-3 flex flex-col gap-2 sm:flex-row">
                <button type="button" onClick={confirm} className="m-btn m-btn-danger flex-1">
                  <Skull size={17} aria-hidden="true" /> Confirm irreversible synthesis
                </button>
                <button type="button" onClick={() => setArmed(false)} className="m-btn">
                  Cancel
                </button>
              </div>
            </div>
          ) : (
            <div>
              <button
                type="button"
                disabled={Boolean(blockReason)}
                title={blockReason ?? "Arm the sacrifice to continue"}
                onClick={() => setArmed(true)}
                className="m-btn w-full border-crimson/70 bg-crimson/10 text-crimson hover:border-crimson hover:bg-crimson/20 hover:text-crimson"
              >
                <FlaskConical size={17} aria-hidden="true" /> Arm sacrifice
              </button>
              <Hint className="mt-2" tone={blockReason ? "text-crimson" : "text-muted"}>
                  {blockReason ?? "Arming does not commit anything. The next step asks for final confirmation."}
                </Hint>
            </div>
          )}
        </div>

        <div>
          <SectionLabel right={`${living.length} living`}>Roster</SectionLabel>
          {living.length === 0 ? (
            <div className="m-note">No one is left to stand in the chamber.</div>
          ) : (
            <ul className="grid gap-2">
              {living.map((hero) => {
                const isHost = hero.id === hostId;
                const isFodder = fodder.includes(hero.id) && !isHost;
                return (
                  <li
                    key={hero.id}
                    className={cx(
                      "rounded-lg border p-2.5 transition-colors",
                      isHost ? "border-cyan bg-cyan/5" : isFodder ? "border-crimson/70 bg-crimson/10" : "border-line bg-bg/50",
                    )}
                  >
                    <div className="flex items-start justify-between gap-2">
                      <div className="min-w-0">
                        <p className="truncate font-display text-lg font-semibold uppercase leading-none tracking-wide text-fg">
                          {hero.name}
                        </p>
                        <p className="mt-1 font-mono text-[11px] text-muted">
                          <span className="text-gold">{stars(hero.star)}</span> {hero.profession} · Lv {hero.level}/{starCap(hero.star)}
                        </p>
                        <p className="mt-1 font-mono text-[11px] text-muted">
                          STR {Math.round(hero.strength)} · DEX {Math.round(hero.dexterity)} · INT {Math.round(hero.intelligence)} · STA{" "}
                          {Math.round(hero.stamina)}
                        </p>
                      </div>
                      <div className="flex shrink-0 flex-col gap-1.5">
                        <button
                          type="button"
                          onClick={() => setSynthHost(hero.id)}
                          aria-pressed={isHost}
                          className={cx("m-btn m-btn-sm px-3", isHost ? "m-btn-primary" : "")}
                        >
                          Host
                        </button>
                        <button
                          type="button"
                          disabled={isHost}
                          onClick={() => toggleFodder(hero.id)}
                          aria-pressed={isFodder}
                          title={isHost ? "A host cannot be fodder" : undefined}
                          className={cx("m-btn m-btn-sm px-3", isFodder ? "m-btn-danger" : "")}
                        >
                          Fodder
                        </button>
                      </div>
                    </div>
                    {isFodder ? (
                      <p className="mt-1.5 font-mono text-[11px] text-crimson">
                        +{ATTRS.map((attr) => `${attr.label} ${(hero[attr.key] * SYNTH.statFraction).toFixed(1)}`).join(" · ")}
                      </p>
                    ) : null}
                  </li>
                );
              })}
            </ul>
          )}
        </div>
      </div>
    </OverlayShell>
  );
}
