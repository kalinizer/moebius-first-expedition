import { objectiveFor, zoneFor } from "@/game/content/zones";
import type { Difficulty } from "@/game/types";
import { rngFromMaster } from "@/game/rng";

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
  time: number;
  gold: number;
  mimic: boolean;
  drops: FloorDrop;
  spawns: BuiltSpawn[];
}

const DIFF: Record<Difficulty, number> = { standard: 1, hardcore: 1.25, unmeasurable: 1.45 };

export function buildFloor(seed: string, floor: number, difficulty: Difficulty): BuiltFloor {
  const safe = Math.max(1, Math.min(100, Math.floor(floor)));
  const zone = zoneFor(safe);
  const objective = objectiveFor(safe);
  const scale = DIFF[difficulty] * (1 + (safe - 1) * 0.16);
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
      hp: src.hp * scale * mult,
      atk: src.atk * scale * (mimicFlag ? 1.4 : mult),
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

  const drops: FloorDrop = {
    scrap: 1 + Math.floor(safe / 8) + (bossFloor ? 3 : 0),
    timber: safe % 2 === 0 ? 1 + Math.floor(safe / 15) : 0,
    reagent: safe % 3 === 0 ? 1 : 0,
    essence: bossFloor ? 1 + Math.floor(safe / 30) : eliteFloor ? 1 : 0,
    pages: bossFloor ? 1 : 0,
  };

  return {
    floor: safe,
    title: bossFloor ? `${zone.name} — ${zone.boss.name}` : `${zone.name} ${safe}`,
    zone: zone.name,
    tint: zone.tint,
    objective,
    time: objective === "infiltrate" ? 90 : objective === "escort" ? 150 : 120 + Math.min(60, safe),
    gold: Math.round((70 + safe * 18) * (bossFloor ? 2.2 : eliteFloor ? 1.4 : 1)),
    mimic,
    drops,
    spawns,
  };
}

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
