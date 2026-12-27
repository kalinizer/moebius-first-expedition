import { rngFromMaster } from "@/game/rng";
import type { Archetype, CombatState, CombatUnit, Debrief, GameSnapshot, Hero } from "@/game/types";
import { floorGold } from "@/game/sim/economy";
import { applyFusion } from "@/game/sim/fusion";
import { rollInjury } from "@/game/sim/injuries";
import { bury } from "@/game/sim/memorial";
import { buildFloor } from "@/game/sim/tower";
import { engravedDamage, sagePulse } from "@/game/sim/engrave";
import { tryAdvanceClass } from "@/game/sim/classes";

function clamp(n: number, a: number, b: number): number {
  return Math.max(a, Math.min(b, n));
}

function dist(a: { x: number; y: number }, b: { x: number; y: number }): number {
  return Math.hypot(a.x - b.x, a.y - b.y);
}

function copyHero(hero: Hero): Hero {
  return {
    ...hero,
    skills: { ...hero.skills },
    injuries: [...hero.injuries],
    traits: [...hero.traits],
    aptitudes: { ...hero.aptitudes },
    palette: [...hero.palette] as Hero["palette"],
    look: { ...hero.look },
  };
}

function heroUnit(hero: Hero, index: number): CombatUnit {
  const hp = Math.max(20, 48 + hero.stamina * 3.2 + hero.star * 12 - hero.injuries.length * 14);
  const atk =
    hero.archetype === "melee"
      ? hero.strength * 1.35
      : hero.archetype === "ranged"
        ? hero.dexterity * 1.3
        : hero.archetype === "magic"
          ? hero.intelligence * 1.45
          : (hero.strength + hero.intelligence) * 0.65;
  const range = hero.archetype === "ranged" ? 22 : hero.archetype === "magic" ? 16 : 8;
  return {
    id: `u-${hero.id}`,
    name: hero.name,
    side: "hero",
    heroId: hero.id,
    x: 16 + (index % 3) * 6,
    y: 28 + index * 12,
    hp,
    maxHp: hp,
    atk,
    def: hero.stamina * 0.35 + hero.star * 1.2,
    speed: 7 + hero.dexterity * 0.12,
    range,
    cooldown: index * 0.15,
    anim: "idle",
    facing: 1,
    order: null,
    refusal: null,
    stress: hero.stress,
    loyalty: hero.loyalty,
    composure: hero.composure,
    sanity: hero.sanity,
    star: hero.star,
    archetype: hero.archetype,
    weapon: hero.weapon,
    bondedWith: hero.bondedWith,
    engraving: hero.engraving,
    engravingAwake: hero.engravingAwake,
    flash: 0,
    skillUse: { ...hero.skills },
  };
}

export function startCombat(state: GameSnapshot): GameSnapshot {
  const livingAll = state.heroes.filter((hero) => hero.alive);
  const picked = state.party
    .map((id) => livingAll.find((hero) => hero.id === id))
    .filter((hero): hero is Hero => Boolean(hero));
  const living = (picked.length ? picked : livingAll.slice().sort((a, b) => b.terrace - a.terrace || b.level - a.level)).slice(0, 5);
  if (living.length === 0) return { ...state, notice: "No one left who can deploy." };
  const floor = state.dailyRun ? Math.max(1, Math.min(100, 4 + (state.day % 17))) : state.selectedFloor || 1;
  if (!state.dailyRun && floor > (state.highestFloor ?? 0) + 1) {
    return { ...state, notice: `Floor ${floor} is still sealed. Clear ${floor - 1} first.` };
  }
  const built = buildFloor(state.seed, floor, state.difficulty);
  const enemies: CombatUnit[] = built.spawns.map((spawn, index) => ({
    id: `e-${floor}-${index}`,
    name: spawn.name,
    side: "enemy" as const,
    x: spawn.x,
    y: spawn.y,
    hp: spawn.hp,
    maxHp: spawn.hp,
    atk: spawn.atk,
    def: spawn.def,
    speed: spawn.mimic ? 0 : spawn.speed,
    range: spawn.range,
    cooldown: spawn.mimic ? 99 : 0.2 + index * 0.08,
    anim: "idle" as const,
    facing: -1 as const,
    order: null,
    refusal: null,
    stress: 0,
    loyalty: 100,
    composure: 50,
    sanity: 100,
    star: spawn.star,
    archetype: spawn.range > 12 ? "ranged" : "beast",
    weapon: spawn.boss ? "War Cleaver" : "Scrap",
    boss: spawn.boss,
    mimic: spawn.mimic,
    flash: 0,
    skillUse: {},
  }));
  const structures: CombatUnit[] = [];
  if (built.objective === "siege") {
    structures.push(structureUnit("gate", "Citadel Gate", 12, 50, 180 + floor * 8, 4));
  }
  if (built.objective === "escort") {
    structures.push({
      ...structureUnit("cart", "Supply Cart", 20, 62, 90 + floor * 4, 2),
      speed: 3.2,
      order: { x: 92, y: 55 },
    });
  }
  const combat: CombatState = {
    floor,
    title: built.title,
    objective: built.objective,
    timeLeft: built.time,
    elapsed: 0,
    ce: 100,
    ceRegen: 4,
    slowMo: false,
    slowMoHold: 0,
    units: [...living.map(heroUnit), ...structures, ...enemies],
    log: [`Floor ${floor}. ${built.zone}. ${built.objective}.`],
    status: "live",
    kills: 0,
    rally: null,
    portal: null,
    fusions: [],
    goldPending: 0,
    bossName: enemies.find((unit) => unit.boss)?.name,
    zone: built.zone,
    tint: built.tint,
    daily: state.dailyRun,
    drops: built.drops,
  };
  return { ...state, combat, screen: "combat", overlay: null, notice: null, debrief: null };
}

function structureUnit(kind: "gate" | "cart", name: string, x: number, y: number, hp: number, def: number): CombatUnit {
  return {
    id: kind,
    name,
    side: "hero",
    x,
    y,
    hp,
    maxHp: hp,
    atk: 0,
    def,
    speed: 0,
    range: 0,
    cooldown: 99,
    anim: "idle",
    facing: 1,
    order: null,
    refusal: null,
    stress: 0,
    loyalty: 100,
    composure: 100,
    sanity: 100,
    star: 1,
    archetype: "support",
    weapon: kind,
    structure: kind,
    flash: 0,
    skillUse: {},
  };
}

function stepToward(unit: CombatUnit, x: number, y: number, sim: number): void {
  const dx = x - unit.x;
  const dy = y - unit.y;
  const d = Math.hypot(dx, dy) || 1;
  const step = Math.min(d, unit.speed * sim * 1.5);
  unit.x = clamp(unit.x + (dx / d) * step, 2, 98);
  unit.y = clamp(unit.y + (dy / d) * step, 6, 94);
  unit.facing = dx >= 0 ? 1 : -1;
  if (unit.anim !== "death") unit.anim = step > 0.02 ? "walk" : "idle";
}

function nearest(unit: CombatUnit, pool: CombatUnit[]): CombatUnit | undefined {
  let best: CombatUnit | undefined;
  let bestD = Infinity;
  for (const other of pool) {
    if (other.hp <= 0) continue;
    const d = dist(unit, other);
    if (d < bestD) {
      best = other;
      bestD = d;
    }
  }
  return best;
}

function bumpSkill(unit: CombatUnit, id: string, amount = 1): void {
  unit.skillUse[id] = (unit.skillUse[id] ?? 0) + amount;
}

export function stepCombat(state: GameSnapshot, realDt: number): GameSnapshot {
  const combat = state.combat;
  if (!combat || combat.status !== "live") return state;
  const dt = clamp(realDt, 0, 0.05);
  const next: CombatState = {
    ...combat,
    units: combat.units.map((unit) => ({ ...unit, skillUse: { ...unit.skillUse }, order: unit.order ? { ...unit.order } : null })),
    log: [...combat.log],
    fusions: [...combat.fusions],
    rally: combat.rally ? { ...combat.rally } : null,
    portal: combat.portal ? { ...combat.portal } : null,
  };
  if (next.slowMo) {
    next.ce -= 8 * dt;
    if (next.ce <= 0) {
      next.ce = 0;
      next.slowMo = false;
      next.log.push("Command Energy spent. Time snaps back.");
    }
  } else {
    next.ce = clamp(next.ce + 4 * dt, 0, 100);
  }
  const sim = dt * (next.slowMo ? 0.25 : 1);
  next.timeLeft -= sim;
  next.elapsed += sim;
  if (next.rally) {
    next.rally.t -= sim;
    if (next.rally.t <= 0) next.rally = null;
  }
  if (next.portal) next.portal.t -= sim;

  const rng = rngFromMaster(state.seed || "seed", "CBT", Math.floor(next.elapsed * 20));

  for (const unit of next.units) {
    unit.flash = Math.max(0, unit.flash - sim);
    if (unit.hp <= 0) {
      unit.anim = "death";
      unit.cooldown = 0;
      continue;
    }
    unit.cooldown -= sim;
    const foes = next.units.filter((other) => other.side !== unit.side && other.hp > 0);
    let foe = nearest(unit, foes);
    if (unit.mimic) {
      const near = next.units.some((other) => other.side === "hero" && !other.structure && other.hp > 0 && dist(unit, other) < 14);
      if (!near) {
        unit.anim = "idle";
        continue;
      }
      unit.speed = 9;
      unit.cooldown = Math.min(unit.cooldown, 0.2);
    }
    if (unit.side === "enemy" && next.objective === "siege") {
      const gate = next.units.find((other) => other.structure === "gate" && other.hp > 0);
      if (gate) foe = gate;
    }
    const rallyHere =
      next.rally && unit.side === "hero" && dist(unit, next.rally) < 16;
    if (rallyHere) {
      unit.stress = clamp(unit.stress - 30 * sim, 0, 100);
      unit.refusal = null;
    }
    const panicked = unit.side === "hero" && unit.stress > 78 && unit.composure < 42 && !rallyHere;
    if (panicked && foe) {
      unit.refusal = "[Panicked]";
      stepToward(unit, unit.x + (unit.x - foe.x), unit.y + (unit.y - foe.y), sim);
    } else if (unit.order) {
      stepToward(unit, unit.order.x, unit.order.y, sim);
      if (dist(unit, unit.order) < 3) unit.order = null;
    } else if (foe) {
      const gap = dist(unit, foe);
      const ranged = unit.archetype === "ranged" || unit.archetype === "magic";
      if (ranged && gap < 9) stepToward(unit, unit.x + (unit.x - foe.x), unit.y, sim);
      else if (gap > unit.range * 0.85) stepToward(unit, foe.x, foe.y, sim);
      else unit.anim = "idle";
    }
    if (!foe || unit.hp <= 0 || unit.cooldown > 0) continue;
    if (dist(unit, foe) > unit.range) continue;
    if (unit.structure || unit.atk <= 0) continue;
    const raw = Math.max(1, unit.atk * (0.85 + rng.next() * 0.3) - foe.def * 0.4);
    const damage = engravedDamage(raw, unit, foe);
    foe.hp -= damage;
    foe.flash = 0.16;
    foe.anim = "hit";
    unit.anim = unit.archetype === "melee" || unit.archetype === "beast" ? "weapon_swing" : "attack";
    unit.cooldown = unit.archetype === "ranged" ? 0.85 : 0.7;
    unit.facing = foe.x >= unit.x ? 1 : -1;
    if (unit.side === "hero") {
      if (unit.archetype === "melee" || unit.archetype === "support") {
        bumpSkill(unit, "sword");
        bumpSkill(unit, "shield");
      } else if (unit.archetype === "ranged") {
        bumpSkill(unit, "bow");
        bumpSkill(unit, "breath");
      } else if (unit.archetype === "magic") {
        bumpSkill(unit, "fire");
        bumpSkill(unit, "mana");
      }
      const fused = applyFusion(unit.skillUse);
      unit.skillUse = fused.skills;
      for (const gained of fused.gained) {
        if (!next.fusions.includes(gained.name)) {
          next.fusions.push(gained.name);
          next.log.push(`${unit.name} awakens ${gained.name}.`);
        }
      }
      sagePulse(
        unit,
        next.units.filter((other) => other.side === "hero"),
      );
    }
    if (foe.side === "hero") bumpSkill(foe, "pain");
    if (foe.hp <= 0) {
      foe.hp = 0;
      foe.anim = "death";
      if (foe.side === "enemy") next.kills += 1;
      next.log.push(`${unit.name} drops ${foe.name}.`);
    }
  }

  const heroesAlive = next.units.some((unit) => unit.side === "hero" && unit.hp > 0 && !unit.structure);
  const enemiesAlive = next.units.some((unit) => unit.side === "enemy" && unit.hp > 0);
  const cart = next.units.find((unit) => unit.structure === "cart");
  const gate = next.units.find((unit) => unit.structure === "gate");
  const slipped = next.units.some((unit) => unit.side === "hero" && !unit.structure && unit.hp > 0 && unit.x >= 85);
  if ((cart && cart.hp <= 0) || (gate && gate.hp <= 0)) next.status = "defeat";
  else if (cart && cart.x >= 88) next.status = "victory";
  else if (next.objective === "infiltrate" && slipped) next.status = "victory";
  else if (!enemiesAlive && heroesAlive) next.status = "victory";
  else if (!heroesAlive) next.status = "defeat";
  else if (next.timeLeft <= 0) next.status = "defeat";
  else if (next.portal && next.portal.t <= 0) {
    for (const unit of next.units) {
      if (unit.side === "hero" && unit.hp > 0 && dist(unit, next.portal) >= 8) unit.hp = 0;
    }
    next.status = next.units.some((unit) => unit.side === "hero" && unit.hp > 0) ? "extract" : "defeat";
  }

  if (next.status === "live") return { ...state, combat: next };
  return resolve(state, next);
}

function resolve(state: GameSnapshot, combat: CombatState): GameSnapshot {
  const victory = combat.status === "victory" || combat.status === "extract";
  const gold = floorGold(combat.floor, state.difficulty, victory);
  const killer =
    combat.bossName ??
    combat.units.find((unit) => unit.side === "enemy" && unit.hp > 0)?.name ??
    "Goblin Frontier";
  let next: GameSnapshot = { ...state, heroes: state.heroes.map(copyHero), relics: [...state.relics], log: [...state.log] };
  const deaths: Debrief["deaths"] = [];
  const injuries: Debrief["injuries"] = [];
  const fusions = [...combat.fusions];

  for (const unit of combat.units) {
    if (unit.side !== "hero" || !unit.heroId) continue;
    const index = next.heroes.findIndex((hero) => hero.id === unit.heroId);
    if (index < 0) continue;
    let hero = next.heroes[index]!;
    hero = {
      ...hero,
      stress: clamp(unit.stress + (victory ? 6 : 16), 0, 100),
      weaponDurability: clamp(hero.weaponDurability - 8 - combat.floor * 4, 0, 100),
      skills: { ...unit.skillUse },
    };
    const fused = applyFusion(hero.skills);
    hero.skills = fused.skills;
    for (const gained of fused.gained) {
      if (!fusions.includes(gained.name)) fusions.push(gained.name);
    }
    if (unit.hp <= 0) {
      deaths.push({ name: hero.name, weapon: hero.weapon });
      next.heroes[index] = hero;
      next = bury(next, hero, combat.floor, killer);
    } else {
      const before = hero.injuries.length;
      const wounded = rollInjury(
        rngFromMaster(state.seed || "seed", "HURT", combat.floor * 10 + index),
        hero,
        unit.hp < unit.maxHp * 0.35 || !victory,
      );
      if (wounded.injuries.length > before) {
        injuries.push({ name: hero.name, injury: wounded.injuries[wounded.injuries.length - 1]! });
      }
      next.heroes[index] = tryAdvanceClass(wounded);
    }
  }

  const debrief: Debrief = {
    floor: combat.floor,
    title: combat.title,
    victory,
    gold,
    renown: victory ? 6 + Math.floor(combat.floor / 2) : 1,
    highlights: [
      victory ? `${combat.title} cleared.` : `${combat.title} failed.`,
      `${combat.kills} hostiles down.`,
      ...fusions.map((name) => `Fusion: ${name}.`),
      ...combat.log.filter((line) => line.includes("refuses") || line.includes("Evacuate")).slice(-3),
    ],
    deaths,
    injuries,
    fusions,
  };

  const drop = victory && combat.drops ? combat.drops : { scrap: 0, timber: 0, reagent: 0, essence: 0, pages: 0 };
  const bag = {
    scrap: (next.bag?.scrap ?? 0) + drop.scrap,
    timber: (next.bag?.timber ?? 0) + drop.timber,
    reagent: (next.bag?.reagent ?? 0) + drop.reagent,
    essence: (next.bag?.essence ?? 0) + drop.essence,
    pages: (next.bag?.pages ?? 0) + drop.pages,
    tonics: next.bag?.tonics ?? 0,
  };
  const bossDown = victory && Boolean(combat.bossName);
  const deed = bossDown ? `boss-${combat.floor}` : "";
  const deeds = deed && !next.deeds.includes(deed) ? [...next.deeds, deed] : next.deeds;
  if (bossDown) {
    next = {
      ...next,
      heroes: next.heroes.map((hero) => {
        if (!hero.alive) return hero;
        const fought = combat.units.some((unit) => unit.heroId === hero.id && unit.hp > 0);
        if (!fought) return hero;
        return { ...hero, skills: { ...hero.skills, composure: (hero.skills.composure ?? 0) + 1 } };
      }),
    };
  }

  return {
    ...next,
    gold: next.gold + gold,
    bag,
    deeds,
    highestFloor: victory && !combat.daily ? Math.max(next.highestFloor ?? 0, combat.floor) : next.highestFloor ?? 0,
    dailyRun: false,
    renown: next.renown + debrief.renown,
    combat: { ...combat, goldPending: gold },
    debrief,
    screen: "debrief",
    notice: null,
    log: [
      ...next.log.slice(-36),
      {
        id: `L${next.day}-${next.hour}-${next.log.length}`,
        tone: victory ? "good" : "bad",
        text: victory
          ? `Extraction logged. +${gold} gold. Renown +${debrief.renown}.`
          : `The frontier keeps the rest. +${gold} gold scraped back.`,
      },
    ],
  };
}
