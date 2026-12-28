import { X } from "lucide-react";
import { FACILITY_META } from "@/game/balance";
import { floorGold } from "@/game/sim/economy";
import { buildFloor } from "@/game/sim/tower";
import { useGame } from "@/game/store";

export function TowerPanel() {
  const overlay = useGame((state) => state.overlay);
  const seed = useGame((state) => state.seed);
  const difficulty = useGame((state) => state.difficulty);
  const floor = useGame((state) => state.selectedFloor);
  const highest = useGame((state) => state.highestFloor);
  const allHeroes = useGame((state) => state.heroes);
  const heroes = allHeroes.filter((hero) => hero.alive);
  const party = useGame((state) => state.party);
  const bag = useGame((state) => state.bag);
  const facilities = useGame((state) => state.facilities);
  const setSelectedFloor = useGame((state) => state.setSelectedFloor);
  const toggleParty = useGame((state) => state.toggleParty);
  const startExpedition = useGame((state) => state.startExpedition);
  const startDaily = useGame((state) => state.startDaily);
  const upgradeFacility = useGame((state) => state.upgradeFacility);
  const closeOverlay = useGame((state) => state.closeOverlay);
  if (overlay !== "tower") return null;
  const built = buildFloor(seed || "seed", floor, difficulty);
  const decade = Math.floor((floor - 1) / 10) * 10;

  return (
    <section className="absolute inset-0 z-30 overflow-y-auto bg-bg/80 p-3">
      <div className="mx-auto w-full max-w-3xl border border-line bg-surface p-4">
        <div className="flex items-center justify-between">
          <h2 className="font-display text-3xl">Tower · {highest}/100</h2>
          <button type="button" onClick={closeOverlay} className="min-h-12 min-w-12 border border-line" aria-label="Close tower">
            <X className="mx-auto" size={18} />
          </button>
        </div>
        <p className="mt-1 font-mono text-xs text-cyan">
          Floor {floor} · {built.zone} · {built.objective} · {floorGold(floor, difficulty, true)}g
        </p>
        <p className="text-sm text-muted">{built.title}. Scrap {bag.scrap} · timber {bag.timber} · reagent {bag.reagent} · essence {bag.essence} · pages {bag.pages} · tonics {bag.tonics}</p>
        <div className="mt-3 flex flex-wrap gap-2">
          <button type="button" className="min-h-12 border border-line px-3" onClick={() => setSelectedFloor(floor - 1)}>Prev</button>
          <button type="button" className="min-h-12 border border-line px-3" onClick={() => setSelectedFloor(floor + 1)}>Next</button>
          {Array.from({ length: 10 }, (_, index) => decade + index + 1).map((n) => (
            <button
              key={n}
              type="button"
              disabled={n > highest + 1}
              onClick={() => setSelectedFloor(n)}
              className={`min-h-12 min-w-12 border px-2 ${n === floor ? "border-cyan text-cyan" : "border-line"} disabled:opacity-30`}
            >
              {n}
            </button>
          ))}
        </div>
        <p className="mt-4 font-mono text-xs text-muted">Squad (empty deploys the top terrace)</p>
        <div className="mt-2 flex flex-wrap gap-2">
          {heroes.map((hero) => (
            <button
              key={hero.id}
              type="button"
              onClick={() => toggleParty(hero.id)}
              className={`min-h-12 border px-3 text-left ${party.includes(hero.id) ? "border-gold text-gold" : "border-line"}`}
            >
              {hero.name.split(" ")[0]} {hero.className || `${hero.star}★`}
            </button>
          ))}
        </div>
        <div className="mt-4 flex flex-wrap gap-2">
          <button type="button" onClick={startExpedition} className="min-h-12 bg-cyan px-4 font-display text-xl text-bg">Deploy</button>
          <button type="button" onClick={startDaily} className="min-h-12 border border-violet px-4 text-violet">Daily dungeon</button>
        </div>
        <h3 className="mt-6 font-display text-2xl">Halls</h3>
        <ul className="mt-2 grid gap-2">
          {facilities.map((facility) => {
            const meta = FACILITY_META.find((entry) => entry.id === facility.id);
            return (
              <li key={facility.id} className="flex items-center justify-between gap-2 border border-line px-3 py-2">
                <span>{meta?.name ?? facility.id} · Lv {facility.level}</span>
                <button type="button" className="min-h-12 border border-line px-3" onClick={() => upgradeFacility(facility.id)}>
                  Upgrade {facility.level * 450}g
                </button>
              </li>
            );
          })}
        </ul>
      </div>
    </section>
  );
}
