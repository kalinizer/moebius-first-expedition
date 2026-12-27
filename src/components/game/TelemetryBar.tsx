import { DIFFICULTY_LABEL } from "@/game/balance";
import { clockLabel } from "@/game/sim/clock";
import { useGame } from "@/game/store";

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
  const living = useGame((state) => state.heroes.filter((hero) => hero.alive).length);
  const highest = useGame((state) => state.highestFloor);
  const stress = useGame((state) => state.lobbyStress);

  return (
    <header className="flex h-14 shrink-0 items-center gap-3 overflow-x-auto border-b border-line bg-surface px-3 font-mono text-xs">
      <span className="text-cyan">{accountLabel}</span>
      <span className="text-gold">{DIFFICULTY_LABEL[difficulty]}</span>
      <span>{clockLabel(day, hour)}</span>
      <span className="text-muted">1:3 dilation</span>
      <span className="ml-auto text-gold">{gold} G</span>
      <span className="text-cyan">{gems} gems</span>
      <span className="text-violet">{stones} stones</span>
      <span>{living}/{housingCap}</span>
      <span className="text-muted">stress {Math.round(stress)}</span>
      <span className="text-emerald">renown {renown}</span>
      <span className="text-cyan">tower {highest}/100</span>
    </header>
  );
}
