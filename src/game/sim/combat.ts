import { CE, COMBAT_STEP, COMBAT_TUNING, OBJECTIVE_LABELS } from "@/game/balance";
import { rngFromMaster, type Rng } from "@/game/rng";
import type { CombatState, CombatUnit, Debrief, GameSnapshot, Hero, LogLine } from "@/game/types";
import { floorGold } from "@/game/sim/economy";
import { applyFusion } from "@/game/sim/fusion";
import { levelUpHero } from "@/game/sim/heroes";
import { rollInjury } from "@/game/sim/injuries";
import { bury } from "@/game/sim/memorial";
import { buildFloor } from "@/game/sim/tower";
import { engravedDamage, sagePulse } from "@/game/sim/engrave";
import { tryAdvanceClass } from "@/game/sim/classes";

const T = COMBAT_TUNING;
const LOG_CAP = 80;
const RNG_STRIDE = 128;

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

function copyUnit(unit: CombatUnit): CombatUnit {
  return { ...unit, skillUse: { ...unit.skillUse }, order: unit.order ? { ...unit.order } : null };
}

function copyCombat(combat: CombatState): CombatState {
  return {
    ...combat,
    units: combat.units.map(copyUnit),
    log: [...combat.log],
    fusions: [...combat.fusions],
    rally: combat.rally ? { ...combat.rally } : null,
    portal: combat.portal ? { ...combat.portal } : null,
  };
}

function pushLog(combat: CombatState, line: string): void {
  combat.log.push(line);
  if (combat.log.length > LOG_CAP) combat.log = combat.log.slice(-LOG_CAP);
}

function hasSkill(unit: CombatUnit, id: string): boolean {
  return (unit.skillUse[id] ?? 0) > 0;
}

function cooldownFor(unit: CombatUnit): number {
  return unit.archetype === "ranged" || unit.archetype === "magic" ? T.rangedCooldown : T.meleeCooldown;
}

function gainStress(unit: CombatUnit, amount: number): void {
  if (unit.side !== "hero" || unit.structure || amount <= 0) return;
  const scaled = hasSkill(unit, "indomitable") ? amount * 0.5 : amount;
  unit.stress = clamp(unit.stress + scaled, 0, 100);
}

function loseSanity(unit: CombatUnit, amount: number): void {
  if (unit.side !== "hero" || unit.structure) return;
  unit.sanity = clamp(unit.sanity - amount, 0, 100);
}

function heroUnit(hero: Hero, index: number): CombatUnit {
  const improvised = hero.weaponDurability <= 0;
  const hp = Math.max(20, T.heroHpBase + hero.stamina * T.heroHpStamina + hero.star * T.heroHpStar - hero.injuries.length * T.heroHpInjury);
  const baseAtk =
    hero.archetype === "melee"
      ? hero.strength * T.meleeAtk
      : hero.archetype === "ranged"
        ? hero.dexterity * T.rangedAtk
        : hero.archetype === "magic"
          ? hero.intelligence * T.magicAtk
          : (hero.strength + hero.intelligence) * T.supportAtk;
  const atk = baseAtk * (improvised ? T.improvisedAtkMult : 1);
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
    def: hero.stamina * T.heroDefStamina + hero.star * T.heroDefStar,
    speed: T.heroSpeedBase + hero.dexterity * T.heroSpeedDex,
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
    improvised,
    lowHpFlag: false,
    baseComposure: hero.composure,
    hitTimer: 0,
  };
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
    structures.push(structureUnit("gate", "Citadel Gate", 12, 50, 200 + floor * floor * 4, 4));
  }
  if (built.objective === "escort") {
    structures.push({
      ...structureUnit("cart", "Supply Cart", 20, 62, 100 + floor * floor * 3, 2),
      speed: 3.2,
      order: { x: 92, y: 55 },
    });
  }
  const combat: CombatState = {
    floor,
    title: built.title,
    objective: built.objective,
    objectiveLabel: built.objectiveLabel || OBJECTIVE_LABELS[built.objective] || built.objective,
    timeLeft: built.time,
    elapsed: 0,
    ce: CE.max,
    ceRegen: CE.regen,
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
    accum: 0,
    tick: 0,
  };
  return { ...state, combat, screen: "combat", overlay: null, notice: null, debrief: null };
}

function stepToward(unit: CombatUnit, x: number, y: number, sim: number, keepAnim = false): void {
  const dx = x - unit.x;
  const dy = y - unit.y;
  const d = Math.hypot(dx, dy) || 1;
  const step = Math.min(d, unit.speed * sim * T.moveFactor);
  unit.x = clamp(unit.x + (dx / d) * step, 2, 98);
  unit.y = clamp(unit.y + (dy / d) * step, 6, 94);
  if (dx !== 0) unit.facing = dx >= 0 ? 1 : -1;
  if (unit.anim !== "death" && !keepAnim) unit.anim = step > 0.02 ? "walk" : "idle";
}

function nearest(unit: CombatUnit, pool: CombatUnit[], pick = 0): CombatUnit | undefined {
  const living = pool.filter((other) => other.hp > 0);
  if (living.length <= 1) return living[0];
  const ranked = living
    .map((other) => ({ other, d: dist(unit, other) }))
    .sort((a, b) => a.d - b.d || (a.other.id < b.other.id ? -1 : a.other.id > b.other.id ? 1 : 0));
  return ranked[Math.min(pick, ranked.length - 1)]?.other;
}

function bumpSkill(unit: CombatUnit, id: string, amount = 1): void {
  unit.skillUse[id] = (unit.skillUse[id] ?? 0) + amount;
}

function fusionAttackMult(attacker: CombatUnit, defender: CombatUnit): number {
  let mult = 1;
  if (hasSkill(attacker, "gale") && attacker.archetype === "ranged") mult *= T.galeBonus;
  if (hasSkill(attacker, "formula") && attacker.archetype === "magic") mult *= T.formulaBonus;
  if (hasSkill(attacker, "intermediate_sword") && (attacker.archetype === "melee" || attacker.archetype === "support")) {
    mult *= T.intermediateSwordBonus;
  }
  if (hasSkill(attacker, "dragon_slayer") && defender.boss) mult *= T.dragonSlayerBonus;
  return mult;
}

function unitRng(seed: string, tick: number, unitIndex: number): Rng {
  return rngFromMaster(seed, "CBT", tick * RNG_STRIDE + unitIndex);
}

function onHeroDown(combat: CombatState, fallen: CombatUnit): void {
  pushLog(combat, `${fallen.name} falls.`);
  for (const ally of combat.units) {
    if (ally.side !== "hero" || ally.structure || ally.hp <= 0 || ally.id === fallen.id) continue;
    const bonded = Boolean(ally.bondedWith && fallen.heroId && ally.bondedWith === fallen.heroId);
    if (bonded) {
      gainStress(ally, T.bondedDeathStress);
      loseSanity(ally, T.bondedDeathSanity);
      ally.composure = clamp(ally.composure - T.bondedDeathComposure, 0, 100);
      pushLog(combat, `${ally.name} sees ${fallen.name} fall and reels.`);
    } else {
      gainStress(ally, T.allyDeathStress);
      loseSanity(ally, T.allyDeathSanity);
      ally.composure = clamp(ally.composure - T.allyDeathComposure, 0, 100);
    }
  }
}

/** One fixed simulation tick. Mutates the freshly copied CombatState passed in. */
function tickCombat(seed: string, combat: CombatState): void {
  const tick = combat.tick ?? 0;
  combat.tick = tick + 1;
  const sim = COMBAT_STEP * (combat.slowMo ? 0.25 : 1);

  if (combat.slowMo) {
    combat.ce -= CE.slowmoPerSec * COMBAT_STEP;
    if (combat.ce <= 0) {
      combat.ce = 0;
      combat.slowMo = false;
      pushLog(combat, "Command Energy spent. Time snaps back.");
    }
  } else {
    combat.ce = clamp(combat.ce + CE.regen * COMBAT_STEP, 0, CE.max);
  }
  combat.timeLeft = Math.max(0, combat.timeLeft - sim);
  combat.elapsed += sim;
  if (combat.rally) {
    combat.rally.t -= sim;
    if (combat.rally.t <= 0) combat.rally = null;
  }
  if (combat.portal) combat.portal.t -= sim;

  for (let index = 0; index < combat.units.length; index++) {
    const unit = combat.units[index]!;
    unit.flash = Math.max(0, unit.flash - sim);
    if (unit.hp <= 0) {
      unit.anim = "death";
      unit.cooldown = 0;
      continue;
    }
    if (unit.structure) {
      if (unit.structure === "cart" && unit.order) {
        stepToward(unit, unit.order.x, unit.order.y, sim);
        if (dist(unit, unit.order) < 3) unit.order = null;
      }
      continue;
    }
    unit.cooldown -= sim;

    const foes = combat.units.filter((other) => other.side !== unit.side && other.hp > 0);
    // Melee rank-and-file spread across the two closest targets; bosses, ranged foes and
    // heroes commit to the nearest one so fights cannot thrash between targets.
    const spread = unit.side === "enemy" && !unit.boss && unit.range <= 12 ? index % 2 : 0;
    let foe = nearest(unit, foes, spread);
    if (unit.mimic) {
      const near = combat.units.some((other) => other.side === "hero" && !other.structure && other.hp > 0 && dist(unit, other) < 14);
      if (!near) {
        unit.anim = "idle";
        continue;
      }
      unit.speed = 9;
      unit.cooldown = Math.min(unit.cooldown, 0.2);
    }
    if (unit.side === "enemy" && combat.objective === "siege") {
      const gate = combat.units.find((other) => other.structure === "gate" && other.hp > 0);
      if (gate) foe = gate;
    }

    const onHero = unit.side === "hero";
    const rallyHere = Boolean(onHero && combat.rally && dist(unit, combat.rally) < 16);
    let panicked = false;
    if (onHero) {
      unit.hitTimer = Math.max(0, (unit.hitTimer ?? 0) - sim);
      const hpFrac = unit.hp / unit.maxHp;
      if (rallyHere && combat.rally) {
        unit.stress = clamp(unit.stress - T.rallyStressPerSec * sim, 0, 100);
        unit.sanity = clamp(unit.sanity + T.rallySanityPerSec * sim, 0, 100);
        unit.composure = clamp(unit.composure + T.rallyComposurePerSec * sim, 0, 100);
        unit.refusal = null;
      } else {
        const threatened = (unit.hitTimer ?? 0) > 0 || Boolean(foe && dist(unit, foe) < T.threatRange);
        if (hpFrac < T.lowHpFrac && threatened) {
          gainStress(unit, T.lowHpStressPerSec * sim);
          if (!unit.lowHpFlag) {
            unit.lowHpFlag = true;
            gainStress(unit, T.lowHpSpikeStress);
          }
        }
        if (unit.improvised) gainStress(unit, T.improvisedStressPerSec * sim);
        // Sustained terror erodes composure, which can tip a stressed hero into panic.
        if (unit.stress > T.terrorStress) unit.composure = clamp(unit.composure - T.terrorComposurePerSec * sim, 0, 100);
        // Once out of the line of fire, panic and fear subside: no permanent flee loops.
        if (!threatened && hpFrac < T.lowHpFrac) {
          unit.stress = clamp(unit.stress - T.outOfFireStressPerSec * sim, 0, 100);
        } else if ((unit.hitTimer ?? 0) <= 0 && hpFrac >= T.lowHpFrac) {
          unit.stress = clamp(unit.stress - T.outOfFireStressPerSec * sim, 0, 100);
        }
        if (unit.stress < 70) {
          const base = unit.baseComposure ?? 100;
          if (unit.composure < base) unit.composure = clamp(unit.composure + T.calmComposurePerSec * sim, 0, base);
          if (unit.sanity >= 40) unit.sanity = Math.min(100, unit.sanity + T.calmSanityPerSec * sim);
        }
        if (unit.stress < 50) unit.stress = Math.max(0, unit.stress - T.calmStressPerSec * sim);
      }
      if (rallyHere) {
        if (unit.stress <= T.panicReleaseStress || unit.composure >= T.panicComposure) unit.panicked = false;
      } else if (unit.panicked) {
        if (unit.stress <= T.panicReleaseStress || unit.composure >= T.panicComposure) unit.panicked = false;
      } else if (unit.stress > T.panicStress && unit.composure < T.panicComposure) {
        unit.panicked = true;
      }
      panicked = Boolean(unit.panicked);
      if (panicked) {
        unit.refusal = "[Panicked]";
      } else if (unit.refusal === "[Panicked]") {
        unit.refusal = null;
      }
    }

    if (panicked && foe) {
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
    if (unit.atk <= 0) continue;

    // Pure per-(tick, unit index) stream: no sequential frame consumption.
    const rng = unitRng(seed, tick, index);
    const variance = 1 - T.strikeVariance + rng.next() * T.strikeVariance * 2;
    const pierce = hasSkill(unit, "pierce") ? T.pierceDefFactor : 1;
    const raw = Math.max(1, unit.atk * variance - foe.def * T.defenseFactor * pierce);
    unit.cooldown = cooldownFor(unit);
    unit.facing = foe.x >= unit.x ? 1 : -1;

    if (hasSkill(foe, "phantom_step") && rng.next() < T.dodgeChance) {
      foe.anim = "block";
      unit.anim = unit.archetype === "melee" || unit.archetype === "beast" ? "weapon_swing" : "attack";
      continue;
    }

    let scaled = raw * fusionAttackMult(unit, foe);
    if (hasSkill(foe, "sword_shield")) scaled *= T.swordShieldMitigation;
    const damage = engravedDamage(scaled, unit, foe);
    foe.hp = Math.max(0, foe.hp - damage);
    foe.flash = 0.16;
    foe.anim = foe.hp <= 0 ? "death" : "hit";
    unit.anim = unit.archetype === "melee" || unit.archetype === "beast" ? "weapon_swing" : "attack";

    if (onHero) {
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
        if (!combat.fusions.includes(gained.name)) {
          combat.fusions.push(gained.name);
          pushLog(combat, `${unit.name} awakens ${gained.name}.`);
        }
      }
      sagePulse(
        unit,
        combat.units.filter((other) => other.side === "hero"),
      );
    }

    if (foe.side === "hero" && !foe.structure) {
      bumpSkill(foe, "pain");
      foe.hitTimer = T.hitMemorySec;
      if (foe.hp > 0) {
        const heavy = damage >= foe.maxHp * T.heavyBlowFrac;
        gainStress(foe, T.hitStress + (heavy ? T.heavyBlowStress : 0));
      }
    }

    if (foe.hp <= 0) {
      foe.hp = 0;
      foe.anim = "death";
      foe.cooldown = 0;
      if (foe.side === "enemy") {
        combat.kills += 1;
        pushLog(combat, `${unit.name} drops ${foe.name}.`);
      } else if (!foe.structure) {
        onHeroDown(combat, foe);
      }
    }
  }

  const heroesAlive = combat.units.some((unit) => unit.side === "hero" && unit.hp > 0 && !unit.structure);
  const enemiesAlive = combat.units.some((unit) => unit.side === "enemy" && unit.hp > 0);
  const cart = combat.units.find((unit) => unit.structure === "cart");
  const gate = combat.units.find((unit) => unit.structure === "gate");
  const slipped = combat.units.some((unit) => unit.side === "hero" && !unit.structure && unit.hp > 0 && unit.x >= 85);
  if ((cart && cart.hp <= 0) || (gate && gate.hp <= 0)) combat.status = "defeat";
  else if (cart && cart.x >= 88) combat.status = "victory";
  else if (combat.objective === "infiltrate" && slipped) combat.status = "victory";
  else if (!enemiesAlive && heroesAlive) combat.status = "victory";
  else if (!heroesAlive) combat.status = "defeat";
  else if (combat.timeLeft <= 0) combat.status = "defeat";
  else if (combat.portal && combat.portal.t <= 0) {
    for (const unit of combat.units) {
      if (unit.side === "hero" && !unit.structure && unit.hp > 0 && dist(unit, combat.portal) >= 8) unit.hp = 0;
    }
    combat.status = combat.units.some((unit) => unit.side === "hero" && !unit.structure && unit.hp > 0) ? "extract" : "defeat";
  }
}

export function stepCombat(state: GameSnapshot, realDt: number): GameSnapshot {
  const combat = state.combat;
  if (!combat || combat.status !== "live") return state;
  const next = copyCombat(combat);
  next.accum = (combat.accum ?? 0) + clamp(realDt, 0, T.maxCatchUp);
  let ticks = 0;
  while (next.status === "live" && next.accum + 1e-9 >= COMBAT_STEP && ticks < T.maxTicksPerCall) {
    next.accum = Math.max(0, next.accum - COMBAT_STEP);
    tickCombat(state.seed || "seed", next);
    ticks += 1;
  }
  if (next.accum <= 1e-9) next.accum = 0;
  if (next.status === "live") return { ...state, combat: next };
  return resolve(state, next);
}

function combatXp(floor: number, extracted: boolean, boss: boolean): number {
  const base = T.xpClearBase + floor * T.xpPerFloor + (boss ? T.xpBossBonus : 0);
  return extracted ? Math.round(base * T.extractXpFactor) : base;
}

function resolve(state: GameSnapshot, combat: CombatState): GameSnapshot {
  const cleared = combat.status === "victory";
  const extracted = combat.status === "extract";
  const victory = cleared || extracted;
  const fullGold = floorGold(combat.floor, state.difficulty, victory);
  const gold = extracted ? Math.round(fullGold * T.extractionGoldFactor) : fullGold;
  const xpEach = victory ? combatXp(combat.floor, extracted, Boolean(combat.bossName)) : 0;
  const killer =
    combat.bossName ??
    combat.units.find((unit) => unit.side === "enemy" && unit.hp > 0)?.name ??
    "Goblin Frontier";
  let next: GameSnapshot = { ...state, heroes: state.heroes.map(copyHero), relics: [...state.relics], log: [...state.log] };
  const deaths: Debrief["deaths"] = [];
  const injuries: Debrief["injuries"] = [];
  const levelUps: { name: string; level: number }[] = [];
  const fusions = [...combat.fusions];

  for (const unit of combat.units) {
    if (unit.side !== "hero" || !unit.heroId) continue;
    const index = next.heroes.findIndex((hero) => hero.id === unit.heroId);
    if (index < 0) continue;
    const base = next.heroes[index]!;
    const fused = applyFusion({ ...unit.skillUse });
    for (const gained of fused.gained) {
      if (!fusions.includes(gained.name)) fusions.push(gained.name);
    }
    let hero: Hero = {
      ...base,
      stress: clamp(unit.stress + (victory ? (extracted ? 8 : 6) : 16), 0, 100),
      sanity: clamp(unit.sanity, 0, 100),
      composure: clamp(unit.composure, 0, 100),
      weaponDurability: clamp(base.weaponDurability - 8 - combat.floor * 4, 0, 100),
      skills: fused.skills,
    };
    if (unit.hp <= 0) {
      deaths.push({ name: hero.name, weapon: hero.weapon });
      next.heroes[index] = hero;
      next = bury(next, hero, combat.floor, killer);
      continue;
    }
    if (xpEach > 0) {
      hero = levelUpHero({ ...hero, xp: hero.xp + xpEach });
      if (hero.level > base.level) levelUps.push({ name: hero.name, level: hero.level });
    }
    const hpFrac = unit.maxHp > 0 ? unit.hp / unit.maxHp : 0;
    const needsRoll = !victory || hpFrac < T.injuryModerateHp;
    if (needsRoll) {
      const heavy = hpFrac < T.injuryHeavyHp || !victory;
      const before = hero.injuries.length;
      hero = rollInjury(rngFromMaster(state.seed || "seed", "HURT", combat.floor * 100 + index), hero, heavy);
      if (hero.injuries.length > before) {
        injuries.push({ name: hero.name, injury: hero.injuries[hero.injuries.length - 1]! });
      }
    }
    next.heroes[index] = tryAdvanceClass(hero);
  }

  const renown = cleared ? 6 + Math.floor(combat.floor / 2) : extracted ? 2 : 1;
  const debrief: Debrief = {
    floor: combat.floor,
    title: combat.title,
    victory,
    gold,
    renown,
    highlights: [
      cleared ? `${combat.title} cleared.` : extracted ? `${combat.title} — evacuated with survivors.` : `${combat.title} failed.`,
      `${combat.kills} hostiles down.`,
      ...(xpEach > 0 ? [`${xpEach} XP to each survivor.`] : []),
      ...levelUps.map((entry) => `${entry.name} reached level ${entry.level}.`),
      ...fusions.map((name) => `Fusion: ${name}.`),
      ...combat.log.filter((line) => line.includes("refuses") || line.includes("Evacuate")).slice(-3),
    ],
    deaths,
    injuries,
    fusions,
    xpGained: xpEach,
    extracted,
  };

  const drop = cleared && combat.drops ? combat.drops : { scrap: 0, timber: 0, reagent: 0, essence: 0, pages: 0 };
  const bag = {
    scrap: (next.bag?.scrap ?? 0) + drop.scrap,
    timber: (next.bag?.timber ?? 0) + drop.timber,
    reagent: (next.bag?.reagent ?? 0) + drop.reagent,
    essence: (next.bag?.essence ?? 0) + drop.essence,
    pages: (next.bag?.pages ?? 0) + drop.pages,
    tonics: next.bag?.tonics ?? 0,
  };
  const bossDown = cleared && Boolean(combat.bossName);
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

  const summary = cleared
    ? `Floor ${combat.floor} cleared. +${gold} gold. Renown +${renown}.${xpEach > 0 ? ` ${xpEach} XP each.` : ""}`
    : extracted
      ? `Evacuated from floor ${combat.floor}. +${gold} gold. Renown +${renown}.${xpEach > 0 ? ` ${xpEach} XP each.` : ""}`
      : `The frontier keeps the rest. +${gold} gold scraped back.`;
  const extraLogs: LogLine[] = [
    ...levelUps.map((entry, offset) => ({
      id: `L${next.day}-${next.hour}-${next.log.length + offset}-lv`,
      tone: "gold" as const,
      text: `${entry.name} reaches level ${entry.level}.`,
    })),
  ];
  const summaryLine: LogLine = {
    id: `L${next.day}-${next.hour}-${next.log.length + extraLogs.length}`,
    tone: victory ? "good" : "bad",
    text: summary,
  };

  return {
    ...next,
    gold: next.gold + gold,
    bag,
    deeds,
    highestFloor: cleared && !combat.daily ? Math.max(next.highestFloor ?? 0, combat.floor) : next.highestFloor ?? 0,
    dailyRun: false,
    renown: next.renown + renown,
    combat: { ...combat, goldPending: gold },
    debrief,
    screen: "debrief",
    notice: null,
    log: [...next.log.slice(-36), ...extraLogs, summaryLine],
  };
}
