import type { ReactNode } from "react";
import { Activity, Clock3, Coins, Flame, Gem, Hexagon, Landmark, Users } from "lucide-react";
import { DIFFICULTY_LABEL } from "@/game/balance";
import { clockLabel } from "@/game/sim/clock";
import { useGame } from "@/game/store";
import type { Difficulty } from "@/game/types";
import { cx } from "@/components/game/ui";

const DIFF_TONE: Record<Difficulty, string> = {
  standard: "border-emerald/40 bg-emerald/10 text-emerald",
  hardcore: "border-gold/40 bg-gold/10 text-gold",
  unmeasurable: "border-crimson/40 bg-crimson/10 text-crimson",
};

function Stat({
  icon,
  label,
  tone = "text-fg",
  iconTone = "text-muted",
  children,
}: {
  icon: ReactNode;
  label: string;
  tone?: string;
  iconTone?: string;
  children: ReactNode;
}) {
  return (
    <span className="inline-flex shrink-0 items-center gap-1.5 whitespace-nowrap font-mono text-xs leading-none">
      <span className={cx("inline-flex", iconTone)} aria-hidden="true">
        {icon}
      </span>
      <span className="text-muted">{label}</span>
      <span className={cx("font-semibold tabular-nums", tone)}>{children}</span>
    </span>
  );
}

export function TelemetryBar() {
  const accountLabel = useGame((state) => state.accountLabel);
  const difficulty = useGame((state) => state.difficulty);
  const day = useGame((state) => state.day);
  const hour = useGame((state) => state.hour);
  const gold = useGame((state) => state.gold);
  const gems = useGame((state) => state.gems);
  const stones = useGame((state) => state.stones);
  const renown = useGame((state) => state.renown);
  const housingCap = useGame((state) => state.housingCap);
  const heroes = useGame((state) => state.heroes);
  const highest = useGame((state) => state.highestFloor);
  const stress = useGame((state) => state.lobbyStress);

  const living = heroes.filter((hero) => hero.alive).length;
  const stressTone = stress >= 60 ? "text-crimson" : stress >= 35 ? "text-gold" : "text-emerald";
  const livingTone = living > housingCap ? "text-crimson" : living >= housingCap ? "text-gold" : "text-fg";
  const clock = clockLabel(day, hour);

  const stats = (
    <>
      <Stat icon={<Coins size={14} />} label="Gold" tone="text-gold" iconTone="text-gold">
        {gold.toLocaleString()}
      </Stat>
      <Stat icon={<Gem size={14} />} label="Gems" tone="text-cyan" iconTone="text-cyan">
        {gems}
      </Stat>
      <Stat icon={<Hexagon size={13} />} label="Stones" tone="text-violet" iconTone="text-violet">
        {stones}
      </Stat>
      <Stat icon={<Users size={14} />} label="Roster" tone={livingTone}>
        {living}/{housingCap}
      </Stat>
      <Stat icon={<Flame size={14} />} label="Renown" tone="text-emerald" iconTone="text-emerald">
        {renown}
      </Stat>
      <Stat icon={<Landmark size={14} />} label="Tower" tone="text-cyan" iconTone="text-cyan">
        {highest}/100
      </Stat>
      <Stat icon={<Activity size={14} />} label="Stress" tone={stressTone} iconTone={stressTone}>
        {Math.round(stress)}
      </Stat>
    </>
  );

  return (
    <header className="shrink-0 border-b border-line bg-surface/95">
      {/* Desktop telemetry strip */}
      <div className="hidden h-14 items-center gap-4 px-4 md:flex">
        <span className="font-display text-2xl font-semibold uppercase leading-none tracking-[0.14em] text-fg">
          Moebius<span className="text-cyan">.</span>
        </span>
        <span className="h-6 w-px bg-line" aria-hidden="true" />
        <span className="min-w-0 truncate font-mono text-xs text-cyan">{accountLabel}</span>
        <span
          className={cx(
            "shrink-0 rounded-md border px-2 py-1 font-mono text-xs font-semibold uppercase leading-none tracking-wider",
            DIFF_TONE[difficulty],
          )}
        >
          {DIFFICULTY_LABEL[difficulty]}
        </span>
        <span className="inline-flex shrink-0 items-center gap-1.5 whitespace-nowrap font-mono text-xs text-fg">
          <Clock3 size={14} className="text-muted" aria-hidden="true" />
          {clock}
        </span>
        <span className="hidden shrink-0 font-mono text-xs text-muted xl:inline">1 real hour = 3 in-world</span>
        <div className="m-scroll-x ml-auto flex min-w-0 items-center gap-5 overflow-x-auto">{stats}</div>
      </div>

      {/* Mobile telemetry: fixed title row + horizontally scrollable stat strip */}
      <div className="flex h-11 items-center gap-2 px-3 md:hidden">
        <span className="font-display text-xl font-semibold uppercase leading-none tracking-[0.14em] text-fg">
          Moebius<span className="text-cyan">.</span>
        </span>
        <span className="h-4 w-px bg-line" aria-hidden="true" />
        <span className="min-w-0 flex-1 truncate font-mono text-xs text-cyan">{accountLabel}</span>
        <span className={cx("shrink-0 font-mono text-xs font-semibold uppercase", DIFF_TONE[difficulty].split(" ").pop())}>
          {DIFFICULTY_LABEL[difficulty]}
        </span>
        <span className="inline-flex shrink-0 items-center gap-1 font-mono text-xs text-fg">
          <Clock3 size={13} className="text-muted" aria-hidden="true" />
          {clock}
        </span>
      </div>
      <div className="m-scroll-x flex items-center gap-4 overflow-x-auto px-3 pb-2 md:hidden" aria-label="Resources">
        {stats}
      </div>
    </header>
  );
}
