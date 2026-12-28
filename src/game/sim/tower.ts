import { FLOORS } from "@/game/content/floors";
import { MONSTERS } from "@/game/content/monsters";
import { objectiveFor, zoneFor } from "@/game/content/zones";
import { OBJECTIVE_LABELS } from "@/game/balance";
import type { Difficulty } from "@/game/types";
import { rngFromMaster } from "@/game/rng";
import { baseFloorGold } from "@/game/sim/economy";

export interface FloorDrop {
  scrap: number;
  timber: number;
  reagent: number;
  essence: number;
  pages: number;
}

export interface BuiltSpawn {
  id: string;
  name: string;
  x: number;
  y: number;
  hp: number;
  atk: number;
  def: number;
  speed: number;
  range: number;
  star: number;
  boss?: boolean;
  mimic?: boolean;
}

export interface BuiltFloor {
  floor: number;
  title: string;
  zone: string;
  tint: string;
  objective: string;
  objectiveLabel: string;
  time: number;
  gold: number;
  mimic: boolean;
  drops: FloorDrop;
  spawns: BuiltSpawn[];
  bossName?: string;
}

const DIFF: Record<Difficulty, number> = { standard: 1, hardcore: 1.25, unmeasurable: 1.45 };

/** Procedural floors reuse the zone roster but need longer, readable fights. */
const PROC_HP_MULT = 7;
const PROC_ATK_BASE = 0.85;
const PROC_ATK_PER_FLOOR = 0.055;

type ZoneDefMonster = {
  id: string;
  name: string;
  hp: number;
  atk: number;
  def: number;
  speed: number;
  range: number;
  star: number;
};

function dropsFor(floor: number, bossFloor: boolean, eliteFloor: boolean): FloorDrop {
  return {
    scrap: 1 + Math.floor(floor / 8) + (bossFloor ? 3 : 0),
    timber: floor % 2 === 0 ? 1 + Math.floor(floor / 15) : 0,
    reagent: floor % 3 === 0 ? 1 : 0,
    essence: bossFloor ? 1 + Math.floor(floor / 30) : eliteFloor ? 1 : 0,
    pages: bossFloor ? 1 : 0,
  };
}

function buildAuthored(safe: number, difficulty: Difficulty): BuiltFloor | null {
  const authored = FLOORS.find((entry) => entry.floor === safe);
  if (!authored) return null;
  const diff = DIFF[difficulty];
  const zone = zoneFor(safe);
  const spawns: BuiltSpawn[] = authored.spawns.map((spawn, index) => {
    const def = MONSTERS[spawn.id];
    if (!def) throw new Error(`Unknown authored monster ${spawn.id}`);
    return {
      id: `${def.id}-${index}`,
      name: def.name,
      x: spawn.x,
      y: spawn.y,
      hp: def.hp * diff,
      atk: def.atk * diff,
      def: def.def,
      speed: def.speed,
      range: def.range,
      star: def.star,
      boss: def.boss === true,
      mimic: false,
    };
  });
  const boss = spawns.find((spawn) => spawn.boss);
  const bossFloor = Boolean(boss);
  return {
    floor: safe,
    title: authored.title,
    zone: "Goblin Frontier",
    tint: zone.tint,
    objective: authored.objective,
    objectiveLabel: OBJECTIVE_LABELS[authored.objective] ?? authored.objective,
    time: authored.time,
    gold: authored.gold,
    mimic: false,
    drops: dropsFor(safe, bossFloor, false),
    spawns,
    bossName: boss?.name,
  };
}

export function buildFloor(seed: string, floor: number, difficulty: Difficulty): BuiltFloor {
  const safe = Math.max(1, Math.min(100, Math.floor(floor)));
  if (safe <= 3) {
    const authored = buildAuthored(safe, difficulty);
    if (authored) return authored;
  }
  const zone = zoneFor(safe);
  const objective = objectiveFor(safe);
  const diff = DIFF[difficulty];
  const scale = diff * (1 + (safe - 1) * 0.16);
  const atkScale = diff * (PROC_ATK_BASE + (safe - 1) * PROC_ATK_PER_FLOOR);
  const rng = rngFromMaster(seed || "seed", "FLOOR", safe);
  const bossFloor = safe % 10 === 0;
  const eliteFloor = safe % 5 === 0 && !bossFloor;
  const mimic = safe % 7 === 0;
  const count = objective === "infiltrate" ? 3 : Math.min(7, 3 + Math.floor(safe / 12));
  const spawns: BuiltSpawn[] = [];

  const push = (
    src: ZoneDefMonster,
    x: number,
    y: number,
    mult: number,
    boss = false,
    mimicFlag = false,
  ) => {
    spawns.push({
      id: `${src.id}-${spawns.length}`,
      name: mimicFlag ? "Reliquary" : src.name,
      x,
      y,
      hp: src.hp * scale * mult * (mimicFlag ? 1.4 : PROC_HP_MULT),
      atk: src.atk * atkScale * (mimicFlag ? 1.4 : mult),
      def: src.def * (boss ? 1.15 : 1),
      speed: mimicFlag ? 0 : src.speed,
      range: mimicFlag ? 12 : src.range,
      star: src.star,
      boss,
      mimic: mimicFlag,
    });
  };

  if (bossFloor) {
    push(zone.boss, 78, 50, 1, true);
    push(zone.elite, 68, 32, 0.85);
    push(zone.elite, 68, 68, 0.85);
  } else {
    for (let i = 0; i < count; i++) {
      const src = eliteFloor && i === 0 ? zone.elite : zone.trash[i % zone.trash.length]!;
      push(src, 70 + rng.int(16), 18 + ((i * 17) % 64), eliteFloor && i === 0 ? 1 : 0.9);
    }
  }
  if (mimic) push(zone.trash[0]!, 58, 50, 0.7, false, true);

  const boss = spawns.find((spawn) => spawn.boss);
  return {
    floor: safe,
    title: bossFloor ? `${zone.name} — ${zone.boss.name}` : `${zone.name} ${safe}`,
    zone: zone.name,
    tint: zone.tint,
    objective,
    objectiveLabel: OBJECTIVE_LABELS[objective] ?? objective,
    time: objective === "infiltrate" ? 90 : objective === "escort" ? 150 : 120 + Math.min(60, safe),
    gold: baseFloorGold(safe),
    mimic,
    drops: dropsFor(safe, bossFloor, eliteFloor),
    spawns,
    bossName: boss?.name,
  };
}
