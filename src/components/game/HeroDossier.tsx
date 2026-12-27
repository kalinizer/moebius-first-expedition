import { X } from "lucide-react";
import { starCap } from "@/game/balance";
import { useGame } from "@/game/store";
import type { Station, Terrace } from "@/game/types";

function Bar({ label, value, max = 100, tone }: { label: string; value: number; max?: number; tone: string }) {
  return (
    <div>
      <div className="flex justify-between font-mono text-xs text-muted">
        <span>{label}</span>
        <span>{Math.round(value)}</span>
      </div>
      <div className="mt-1 h-1.5 bg-bg">
        <div className={`h-full ${tone}`} style={{ width: `${Math.max(0, Math.min(100, (value / max) * 100))}%` }} />
      </div>
    </div>
  );
}

export function HeroDossier() {
  const overlay = useGame((state) => state.overlay);
  const hero = useGame((state) => state.heroes.find((entry) => entry.id === state.selectedHeroId && entry.alive));
  const closeOverlay = useGame((state) => state.closeOverlay);
  const assignStation = useGame((state) => state.assignStation);
  const setTerrace = useGame((state) => state.setTerrace);
  const treat = useGame((state) => state.treat);
  const spar = useGame((state) => state.spar);
  const startPromotion = useGame((state) => state.startPromotion);
  const openOverlay = useGame((state) => state.openOverlay);
  if (overlay !== "dossier" || !hero) return null;

  const stations: Station[] = ["training", "smithy", "mess", "infirmary", "alchemy", "tactics", "idle"];
  const terraces: Terrace[] = [1, 2, 3];

  return (
    <aside className="absolute inset-y-0 right-0 z-20 flex w-full flex-col overflow-y-auto border-l border-line bg-surface/95 p-4 md:w-[38%]">
      <div className="flex items-start justify-between gap-3">
        <div>
          <p className="font-mono text-xs text-cyan">{hero.homeWorld}</p>
          <h2 className="font-display text-3xl leading-none">{hero.name}</h2>
          <p className="text-gold">{"★".repeat(hero.star)} {hero.profession}</p>
        </div>
        <button type="button" onClick={closeOverlay} className="min-h-12 min-w-12 border border-line" aria-label="Close dossier">
          <X className="mx-auto" size={18} />
        </button>
      </div>
      <div className="mt-4 flex h-24 items-end gap-2 border border-line bg-bg p-3">
        <span className="h-16 w-8" style={{ background: hero.palette[2] }} />
        <span className="h-8 w-8" style={{ background: hero.palette[0] }} />
        <span className="mb-8 h-4 w-10" style={{ background: hero.palette[1] }} />
        <span className="font-mono text-xs text-muted">{hero.epithet}</span>
      </div>
      <p className="mt-3 text-sm text-muted">{hero.bio}</p>
      <p className="mt-2 font-mono text-xs">
        Lv {hero.level}/{starCap(hero.star)} · {hero.faction} · ceiling {hero.growthCeiling}★
      </p>
      <div className="mt-3 grid grid-cols-4 gap-2 font-mono text-xs">
        <span>STR {Math.round(hero.strength)}</span>
        <span>DEX {Math.round(hero.dexterity)}</span>
        <span>INT {Math.round(hero.intelligence)}</span>
        <span>STA {Math.round(hero.stamina)}</span>
      </div>
      <div className="mt-4 grid gap-2">
        <Bar label="Loyalty" value={hero.loyalty} tone="bg-emerald" />
        <Bar label="Stress" value={hero.stress} tone="bg-crimson" />
        <Bar label="Composure" value={hero.composure} tone="bg-cyan" />
        <Bar label="Sanity" value={hero.sanity} tone="bg-violet" />
        <Bar label="Origin memory" value={hero.originMemory} max={1} tone="bg-gold" />
      </div>
      <p className="mt-3 font-mono text-xs text-muted">
        {hero.weapon} · {hero.weaponMaker} · dur {Math.round(hero.weaponDurability)}
      </p>
      <p className="mt-1 text-sm text-gold">
        {hero.engravingAwake ? "Awake" : "Dormant"} · {hero.engraving}
      </p>
      <p className="mt-1 text-xs text-muted">{hero.traits.join(" · ") || "No trait yet"}</p>
      <p className="mt-1 text-xs text-crimson">{hero.injuries.join(", ") || "Uninjured"}</p>
      <div className="mt-2 flex flex-wrap gap-2">
        {Object.entries(hero.skills).map(([id, value]) => (
          <span key={id} className="border border-line px-2 py-1 font-mono text-xs">
            {id} {value}
          </span>
        ))}
      </div>
      <div className="mt-4 flex flex-wrap gap-2">
        {stations.map((station) => (
          <button key={station} type="button" className="min-h-12 border border-line px-3 text-sm" onClick={() => assignStation(hero.id, station)}>
            {station}
          </button>
        ))}
        {terraces.map((terrace) => (
          <button key={terrace} type="button" className="min-h-12 border border-line px-3 text-sm" onClick={() => setTerrace(hero.id, terrace)}>
            T{terrace}
          </button>
        ))}
        <button type="button" className="min-h-12 border border-line px-3 text-sm" onClick={() => treat(hero.id)}>Treat</button>
        <button type="button" className="min-h-12 border border-line px-3 text-sm" onClick={() => spar(hero.id)}>Spar</button>
        <button type="button" className="min-h-12 border border-cyan px-3 text-sm text-cyan" onClick={() => { openOverlay("promotion"); startPromotion(hero.id); }}>
          Promotion
        </button>
      </div>
    </aside>
  );
}
