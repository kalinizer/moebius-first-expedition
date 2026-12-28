import { useEffect, useState } from "react";
import {
  Check,
  ChevronLeft,
  ChevronRight,
  Coins,
  Crown,
  Hexagon,
  Landmark,
  Lock,
  Package,
  Skull,
  Sparkles,
  Star,
  Swords,
} from "lucide-react";
import { FACILITY_META } from "@/game/balance";
import { floorGold } from "@/game/sim/economy";
import { buildFloor } from "@/game/sim/tower";
import { useGame } from "@/game/store";
import { Hint, OverlayShell, ResChip, SectionLabel, TERRACE_NAMES, cx, objectiveLabel, stars } from "@/components/game/ui";

const OBJECTIVE_TONE: Record<string, string> = {
  annihilation: "border-crimson/50 text-crimson",
  siege: "border-gold/50 text-gold",
  escort: "border-emerald/50 text-emerald",
  infiltrate: "border-violet/50 text-violet",
  subjugation: "border-crimson/50 text-crimson",
};

const DROP_LABELS: { key: "scrap" | "timber" | "reagent" | "essence" | "pages"; label: string }[] = [
  { key: "scrap", label: "Scrap" },
  { key: "timber", label: "Timber" },
  { key: "reagent", label: "Reagent" },
  { key: "essence", label: "Essence" },
  { key: "pages", label: "Pages" },
];

const HALL_CAP = 5;
const HALL_COST_PER_LEVEL = 450;

function decadeOf(floor: number): number {
  return Math.floor((Math.max(1, Math.min(100, floor)) - 1) / 10) * 10;
}

export function TowerPanel() {
  const overlay = useGame((state) => state.overlay);
  const seed = useGame((state) => state.seed);
  const difficulty = useGame((state) => state.difficulty);
  const floor = useGame((state) => state.selectedFloor);
  const highestRaw = useGame((state) => state.highestFloor);
  const allHeroes = useGame((state) => state.heroes);
  const party = useGame((state) => state.party);
  const bag = useGame((state) => state.bag);
  const facilities = useGame((state) => state.facilities);
  const gold = useGame((state) => state.gold);
  const stones = useGame((state) => state.stones);
  const setSelectedFloor = useGame((state) => state.setSelectedFloor);
  const toggleParty = useGame((state) => state.toggleParty);
  const startExpedition = useGame((state) => state.startExpedition);
  const startDaily = useGame((state) => state.startDaily);
  const upgradeFacility = useGame((state) => state.upgradeFacility);
  const closeOverlay = useGame((state) => state.closeOverlay);
  const [page, setPage] = useState(() => decadeOf(floor));

  useEffect(() => {
    if (overlay === "tower") setPage(decadeOf(floor));
  }, [overlay, floor]);

  if (overlay !== "tower") return null;

  const safeFloor = Math.max(1, Math.min(100, floor || 1));
  const highest = Math.max(0, highestRaw ?? 0);
  const living = allHeroes.filter((hero) => hero.alive);
  const built = buildFloor(seed || "seed", safeFloor, difficulty);
  const sealed = safeFloor > highest + 1;
  const isBoss = built.spawns.some((spawn) => spawn.boss);
  const isElite = safeFloor % 5 === 0 && safeFloor % 10 !== 0;
  const canDeploy = !sealed && living.length > 0;
  const deployReason = sealed
    ? `Floor ${safeFloor} is sealed. Clear Floor ${highest + 1} first.`
    : living.length === 0
      ? "No living heroes to deploy."
      : null;
  const partyLiving = party.filter((id) => living.some((hero) => hero.id === id));
  const rewardGold = floorGold(safeFloor, difficulty, true);
  const drops = DROP_LABELS.filter((entry) => (built.drops?.[entry.key] ?? 0) > 0);
  const fullParty = party.length >= 5;

  // Group the enemy preview by name so five scrappers read as one line.
  const enemyGroups: {
    name: string;
    count: number;
    hp: number;
    atk: number;
    def: number;
    range: number;
    star: number;
    boss: boolean;
    mimic: boolean;
  }[] = [];
  for (const spawn of built.spawns) {
    const existing = enemyGroups.find((group) => group.name === spawn.name && Boolean(group.boss) === Boolean(spawn.boss));
    if (existing) {
      existing.count += 1;
      continue;
    }
    enemyGroups.push({
      name: spawn.name,
      count: 1,
      hp: Math.round(spawn.hp),
      atk: Math.round(spawn.atk),
      def: Math.round(spawn.def),
      range: spawn.range,
      star: spawn.star,
      boss: Boolean(spawn.boss),
      mimic: Boolean(spawn.mimic),
    });
  }

  const floors = Array.from({ length: 10 }, (_, index) => page + index + 1);

  return (
    <OverlayShell
      eyebrow={`Tower progress · ${highest}/100`}
      title="Expedition Tower"
      icon={<Landmark size={24} className="text-cyan" aria-hidden="true" />}
      onClose={closeOverlay}
      closeLabel="Close tower"
      size="max-w-4xl"
    >
      <div className="flex flex-wrap items-center gap-2">
        <ResChip icon={<Coins size={13} />} label="Gold" value={gold.toLocaleString()} tone="text-gold" />
        <ResChip icon={<Hexagon size={13} />} label="Stones" value={stones} tone="text-violet" />
        <span className="m-chip">
          <Package size={12} aria-hidden="true" /> Scrap <span className="font-semibold text-fg">{bag.scrap}</span>
        </span>
        <span className="m-chip">
          Timber <span className="font-semibold text-fg">{bag.timber}</span>
        </span>
        <span className="m-chip">
          Reagent <span className="font-semibold text-fg">{bag.reagent}</span>
        </span>
        <span className="m-chip">
          Essence <span className="font-semibold text-fg">{bag.essence}</span>
        </span>
        <span className="m-chip">
          Pages <span className="font-semibold text-fg">{bag.pages}</span>
        </span>
        <span className="m-chip">
          Tonics <span className={cx("font-semibold", bag.tonics > 0 ? "text-emerald" : "text-muted")}>{bag.tonics}</span>
        </span>
      </div>

      <div className="mt-4 grid gap-4 lg:grid-cols-2">
        {/* Floor briefing */}
        <div className="flex flex-col gap-4">
          <div className="rounded-xl border border-line bg-bg/50 p-3">
            <div className="flex flex-wrap items-start justify-between gap-2">
              <div className="min-w-0">
                <p className="m-eyebrow">Floor {safeFloor} · {built.zone}</p>
                <h3 className="mt-1 font-display text-2xl font-semibold uppercase leading-none tracking-wide text-fg">
                  {built.title}
                </h3>
              </div>
              <div className="flex flex-wrap gap-1.5">
                <span className={cx("m-chip font-semibold", OBJECTIVE_TONE[built.objective] ?? "border-line text-fg")}>
                  <Swords size={12} aria-hidden="true" /> {objectiveLabel(built.objective)}
                </span>
                {isBoss ? (
                  <span className="m-chip border-crimson/60 bg-crimson/10 font-semibold text-crimson">
                    <Crown size={12} aria-hidden="true" /> Boss
                  </span>
                ) : null}
                {isElite ? (
                  <span className="m-chip border-gold/60 bg-gold/10 font-semibold text-gold">
                    <Star size={12} aria-hidden="true" /> Elite
                  </span>
                ) : null}
                {built.mimic ? (
                  <span className="m-chip border-violet/60 bg-violet/10 font-semibold text-violet">
                    <Sparkles size={12} aria-hidden="true" /> Mimic aboard
                  </span>
                ) : null}
              </div>
            </div>

            <div className="mt-3 grid grid-cols-2 gap-2 sm:grid-cols-4">
              <div className="m-card px-2.5 py-2">
                <p className="font-mono text-[11px] uppercase tracking-wider text-muted">Victory gold</p>
                <p className="mt-0.5 font-display text-xl font-semibold leading-none text-gold">+{rewardGold}</p>
              </div>
              <div className="m-card px-2.5 py-2">
                <p className="font-mono text-[11px] uppercase tracking-wider text-muted">Time limit</p>
                <p className="mt-0.5 font-display text-xl font-semibold leading-none text-fg">{built.time}s</p>
              </div>
              <div className="m-card px-2.5 py-2">
                <p className="font-mono text-[11px] uppercase tracking-wider text-muted">Hostiles</p>
                <p className="mt-0.5 font-display text-xl font-semibold leading-none text-fg">{built.spawns.length}</p>
              </div>
              <div className="m-card px-2.5 py-2">
                <p className="font-mono text-[11px] uppercase tracking-wider text-muted">Status</p>
                <p
                  className={cx(
                    "mt-0.5 font-display text-xl font-semibold uppercase leading-none",
                    sealed ? "text-crimson" : safeFloor <= highest ? "text-emerald" : "text-cyan",
                  )}
                >
                  {sealed ? "Sealed" : safeFloor <= highest ? "Cleared" : "Open"}
                </p>
              </div>
            </div>

            <div className="mt-3">
              <SectionLabel right={`${built.spawns.length} hostile${built.spawns.length === 1 ? "" : "s"}`}>
                Enemy preview
              </SectionLabel>
              <ul className="grid gap-1.5">
                {enemyGroups.map((enemy) => (
                  <li
                    key={`${enemy.name}-${enemy.boss ? "boss" : "trash"}`}
                    className={cx(
                      "flex flex-wrap items-center justify-between gap-x-3 gap-y-1 rounded-md border px-2.5 py-2",
                      enemy.boss ? "border-crimson/50 bg-crimson/10" : "border-line bg-bg/40",
                    )}
                  >
                    <span className="flex min-w-0 items-center gap-2">
                      {enemy.boss ? (
                        <Crown size={15} className="shrink-0 text-crimson" aria-hidden="true" />
                      ) : enemy.mimic ? (
                        <Sparkles size={15} className="shrink-0 text-violet" aria-hidden="true" />
                      ) : (
                        <Skull size={15} className="shrink-0 text-muted" aria-hidden="true" />
                      )}
                      <span className="truncate font-semibold text-fg">
                        {enemy.count > 1 ? `${enemy.count}× ` : ""}
                        {enemy.name}
                      </span>
                      <span className="shrink-0 text-gold">{"★".repeat(Math.max(1, Math.min(5, enemy.star)))}</span>
                    </span>
                    <span className="shrink-0 font-mono text-[11px] text-muted">
                      HP <span className="text-fg">{enemy.hp}</span> · ATK <span className="text-fg">{enemy.atk}</span> · DEF{" "}
                      <span className="text-fg">{enemy.def}</span>
                    </span>
                  </li>
                ))}
              </ul>
            </div>

            <div className="mt-3">
              <SectionLabel>Drops on victory</SectionLabel>
              {drops.length === 0 && rewardGold <= 0 ? (
                <p className="font-mono text-xs text-muted">Nothing but scars.</p>
              ) : (
                <div className="flex flex-wrap gap-1.5">
                  {drops.map((entry) => (
                    <span key={entry.key} className="m-chip border-emerald/40">
                      <span className="text-muted">{entry.label}</span>
                      <span className="font-semibold text-emerald">+{built.drops[entry.key]}</span>
                    </span>
                  ))}
                  <span className="m-chip border-gold/40">
                    <Coins size={12} aria-hidden="true" /> <span className="font-semibold text-gold">+{rewardGold} gold</span>
                  </span>
                </div>
              )}
            </div>
          </div>
        </div>

        {/* Pager, squad and deploy */}
        <div className="flex flex-col gap-4">
          <div className="rounded-xl border border-line bg-bg/50 p-3">
            <SectionLabel right={`Decade ${page / 10 + 1} / 10`}>Floor pager</SectionLabel>
            <div className="flex items-center justify-between gap-2">
              <button
                type="button"
                onClick={() => setPage((current) => Math.max(0, current - 10))}
                disabled={page === 0}
                className="m-btn m-btn-sm min-w-12 px-2"
                aria-label="Previous decade"
              >
                <ChevronLeft size={17} aria-hidden="true" />
                <span className="hidden sm:inline">Decade</span>
              </button>
              <span className="min-w-0 flex-1 text-center font-mono text-xs text-muted">
                Floors <span className="font-semibold text-fg">{page + 1}–{page + 10}</span>
              </span>
              <button
                type="button"
                onClick={() => setPage((current) => Math.min(90, current + 10))}
                disabled={page === 90}
                className="m-btn m-btn-sm min-w-12 px-2"
                aria-label="Next decade"
              >
                <span className="hidden sm:inline">Decade</span>
                <ChevronRight size={17} aria-hidden="true" />
              </button>
            </div>

            <div className="mt-2 grid grid-cols-5 gap-1.5 sm:grid-cols-10">
              {floors.map((n) => {
                const locked = n > highest + 1;
                const cleared = n <= highest;
                const bossFloor = n % 10 === 0;
                const eliteFloor = n % 5 === 0 && !bossFloor;
                const current = n === safeFloor;
                return (
                  <button
                    key={n}
                    type="button"
                    disabled={locked}
                    aria-pressed={current}
                    onClick={() => setSelectedFloor(n)}
                    title={locked ? `Sealed — clear Floor ${n - 1} first` : `Floor ${n}${bossFloor ? " · boss" : eliteFloor ? " · elite" : ""}`}
                    className={cx(
                      "flex min-h-12 min-w-12 flex-col items-center justify-center gap-0.5 rounded-lg border px-1 py-1 transition-colors",
                      current
                        ? "border-cyan bg-cyan/10 text-cyan"
                        : locked
                          ? "border-line/70 bg-surface text-muted opacity-45"
                          : bossFloor
                            ? "border-crimson/50 bg-crimson/5 text-fg hover:border-crimson"
                            : eliteFloor
                              ? "border-gold/50 bg-gold/5 text-fg hover:border-gold"
                              : "border-line bg-surface text-fg hover:border-cyan/60",
                    )}
                  >
                    <span className="flex items-center gap-0.5 font-display text-lg font-semibold leading-none tabular-nums">
                      {locked ? <Lock size={13} aria-hidden="true" /> : cleared ? <Check size={13} className="text-emerald" aria-hidden="true" /> : null}
                      {n}
                    </span>
                    <span
                      className={cx(
                        "font-mono text-[10px] uppercase leading-none tracking-wide",
                        bossFloor ? "text-crimson" : eliteFloor ? "text-gold" : cleared ? "text-emerald" : "text-muted",
                      )}
                    >
                      {locked ? "Sealed" : bossFloor ? "Boss" : eliteFloor ? "Elite" : cleared ? "Cleared" : "Open"}
                    </span>
                  </button>
                );
              })}
            </div>

            <div className="mt-2 flex flex-wrap items-center justify-between gap-2">
              <button
                type="button"
                onClick={() => setSelectedFloor(safeFloor - 1)}
                disabled={safeFloor <= 1}
                className="m-btn m-btn-sm"
              >
                <ChevronLeft size={16} aria-hidden="true" /> Floor {Math.max(1, safeFloor - 1)}
              </button>
              <span className="font-mono text-[11px] text-muted">
                {highest >= 100 ? "Tower cleared" : `Next unlock: Floor ${Math.min(100, highest + 1)}`}
              </span>
              <button
                type="button"
                onClick={() => setSelectedFloor(safeFloor + 1)}
                disabled={safeFloor >= 100}
                className="m-btn m-btn-sm"
              >
                Floor {Math.min(100, safeFloor + 1)} <ChevronRight size={16} aria-hidden="true" />
              </button>
            </div>
          </div>

          <div className="rounded-xl border border-line bg-bg/50 p-3">
            <SectionLabel right={`${party.length}/5 picked`}>Squad</SectionLabel>
            <Hint className="mb-2">
                Tap up to five heroes. With none picked, the raid deploys the five highest-terrace leaders.
                {partyLiving.length < party.length ? " Fallen heroes are skipped." : ""}
              </Hint>
            {living.length === 0 ? (
              <div className="m-note">No living heroes to pick.</div>
            ) : (
              <ul className="grid grid-cols-2 gap-1.5">
                {living.map((hero) => {
                  const picked = party.includes(hero.id);
                  const blocked = !picked && fullParty;
                  return (
                    <li key={hero.id}>
                      <button
                        type="button"
                        aria-pressed={picked}
                        disabled={blocked}
                        title={blocked ? "Squad is full (5). Remove one hero first." : picked ? "Remove from squad" : "Add to squad"}
                        onClick={() => toggleParty(hero.id)}
                        className={cx(
                          "flex min-h-12 w-full items-center justify-between gap-2 rounded-lg border px-2.5 py-2 text-left transition-colors",
                          picked
                            ? "border-gold bg-gold/10 text-gold"
                            : blocked
                              ? "border-line/70 bg-surface text-muted opacity-50"
                              : "border-line bg-surface text-fg hover:border-gold/60",
                        )}
                      >
                        <span className="min-w-0">
                          <span className="block truncate font-display text-lg font-semibold uppercase leading-none tracking-wide">
                            {hero.name}
                          </span>
                          <span className="mt-1 block font-mono text-[11px] text-muted">
                            Lv {hero.level} · {hero.className || hero.profession}
                          </span>
                        </span>
                        <span className="shrink-0 text-right">
                          <span className="block text-sm leading-none text-gold">{stars(hero.star)}</span>
                          <span className="mt-1 block font-mono text-[10px] uppercase text-muted">T{hero.terrace}</span>
                        </span>
                      </button>
                    </li>
                  );
                })}
              </ul>
            )}
            {fullParty ? (
              <p className="mt-2 font-mono text-[11px] text-muted">Squad full — five heroes will deploy.</p>
            ) : null}
          </div>

          <div className="rounded-xl border border-line bg-bg/50 p-3">
            <div className="grid grid-cols-1 gap-2 sm:grid-cols-[1.3fr_1fr]">
              <button
                type="button"
                disabled={!canDeploy}
                title={deployReason ?? `Deploy to Floor ${safeFloor}`}
                onClick={startExpedition}
                className="m-btn m-btn-primary w-full text-xl"
              >
                {sealed ? <Lock size={18} aria-hidden="true" /> : <Swords size={18} aria-hidden="true" />}
                Deploy · Floor {safeFloor}
              </button>
              <button
                type="button"
                disabled={living.length === 0}
                title={living.length === 0 ? "No living heroes" : "Daily dungeon — fixed floor, does not advance the tower"}
                onClick={startDaily}
                className="m-btn m-btn-violet w-full"
              >
                <Sparkles size={17} aria-hidden="true" /> Daily dungeon
              </button>
            </div>
            {deployReason ? (
              <p className="mt-2 flex items-start gap-1.5 font-mono text-[11px] leading-snug text-crimson">
                <Lock size={12} className="mt-0.5 shrink-0" aria-hidden="true" />
                <span>{deployReason}</span>
              </p>
            ) : (
              <p className="mt-2 font-mono text-[11px] leading-snug text-muted">
                {partyLiving.length > 0 ? `${partyLiving.length} chosen hero${partyLiving.length === 1 ? "" : "es"}` : "Top 5 by terrace"} ·{" "}
                {objectiveLabel(built.objective)} · {built.time}s · {built.spawns.length} hostiles
              </p>
            )}
          </div>
        </div>
      </div>

      {/* Halls */}
      <div className="mt-5">
        <SectionLabel right={`${FACILITY_META.length} halls · cap ${HALL_CAP}`}>Citadel halls</SectionLabel>
        <ul className="grid gap-2 xl:grid-cols-2">
          {FACILITY_META.map((meta) => {
            const facility = facilities.find((entry) => entry.id === meta.id);
            const level = facility?.level ?? 1;
            const cost = level * HALL_COST_PER_LEVEL;
            const maxed = level >= HALL_CAP;
            const poor = !maxed && gold < cost;
            const blocked = maxed || poor;
            const reason = maxed ? "Max level (prototype cap)" : poor ? `Need ${cost - gold} more gold` : null;
            const bedsNow = 8 + (level - 1) * 2;
            const effect =
              meta.id === "barracks"
                ? `Beds ${bedsNow}${maxed ? " (max 16)" : ` → ${bedsNow + 2} at Lv ${level + 1}`}`
                : meta.id === "yard"
                  ? "Trains one skill per shift; higher levels drill veterans harder."
                  : meta.blurb;
            return (
              <li key={meta.id} className={cx("m-card p-3", blocked && "opacity-85")}>
                <div className="flex flex-wrap items-start justify-between gap-2">
                  <div className="min-w-0 flex-1 basis-44">
                    <p className="flex flex-wrap items-baseline gap-x-2 gap-y-1">
                      <span className="font-display text-lg font-semibold uppercase leading-none tracking-wide text-fg">
                        {meta.name}
                      </span>
                      <span className="font-mono text-[10px] uppercase tracking-wider text-muted">
                        T{meta.terrace} · {TERRACE_NAMES[meta.terrace]}
                      </span>
                    </p>
                    <p className="mt-1.5 text-xs leading-snug text-muted">{effect}</p>
                    <div className="mt-2 flex items-center gap-2">
                      <span className="flex gap-1" aria-hidden="true">
                        {Array.from({ length: HALL_CAP }, (_, index) => (
                          <span
                            key={index}
                            className={cx(
                              "h-1.5 w-4 rounded-full",
                              index < level ? (level >= HALL_CAP ? "bg-gold" : "bg-cyan") : "bg-line",
                            )}
                          />
                        ))}
                      </span>
                      <span className="font-mono text-[11px] text-muted">
                        Lv <span className="font-semibold text-fg">{level}</span>/{HALL_CAP}
                      </span>
                    </div>
                  </div>
                  <div className="flex shrink-0 flex-col items-stretch gap-1 sm:items-end">
                    <button
                      type="button"
                      disabled={blocked}
                      title={reason ?? `Upgrade ${meta.name} to Lv ${level + 1}`}
                      onClick={() => upgradeFacility(meta.id)}
                      className="m-btn m-btn-sm m-btn-gold w-full sm:w-auto"
                    >
                      {maxed ? "Maxed" : `Upgrade · ${cost}g`}
                    </button>
                    {reason ? (
                      <p className="text-right font-mono text-[10px] text-crimson sm:max-w-32">{reason}</p>
                    ) : (
                      <p className="text-right font-mono text-[10px] text-muted">to Lv {level + 1}</p>
                    )}
                  </div>
                </div>
              </li>
            );
          })}
        </ul>
      </div>
    </OverlayShell>
  );
}
