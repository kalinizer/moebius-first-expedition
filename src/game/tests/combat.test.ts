import { describe, it } from "node:test";
import assert from "node:assert/strict";
import { xpToNext } from "@/game/balance";
import { FUSIONS } from "@/game/content/skills";
import { advanceShift } from "@/game/sim/citadel";
import { startCombat, stepCombat } from "@/game/sim/combat";
import { floorGold } from "@/game/sim/economy";
import { applyFusion } from "@/game/sim/fusion";
import { createNewGame } from "@/game/sim/newGame";
import { combatStateFor, leaveDebrief, runCombat } from "./helpers";
import type { CombatUnit, GameSnapshot, Hero } from "@/game/types";

interface DuelOptions {
  seed: string;
  heroPatch?: Partial<Hero>;
  heroUnitPatch?: Partial<CombatUnit>;
  enemyUnitPatch?: Partial<CombatUnit>;
  seconds?: number;
  hz?: number;
}

function duel(options: DuelOptions): { state: GameSnapshot; hero: CombatUnit; enemy: CombatUnit } {
  const base = createNewGame("standard", options.seed);
  const hero: Hero = { ...base.heroes[0]!, weaponDurability: 100, stress: 0, ...options.heroPatch };
  const started = startCombat({
    ...base,
    selectedFloor: 1,
    highestFloor: 0,
    party: [hero.id],
    heroes: base.heroes.map((entry) => (entry.id === hero.id ? hero : entry)),
  });
  const combat = started.combat!;
  const heroUnit = combat.units.find((unit) => unit.side === "hero" && unit.heroId === hero.id)!;
  const enemyUnit = combat.units.find((unit) => unit.side === "enemy")!;
  const units: CombatUnit[] = [
    { ...heroUnit, x: 30, y: 50, cooldown: 0, hp: 5000, maxHp: 5000, ...options.heroUnitPatch },
    {
      ...enemyUnit,
      x: 35,
      y: 50,
      cooldown: 0,
      hp: 5000,
      maxHp: 5000,
      atk: 0,
      order: null,
      anim: "idle",
      ...options.enemyUnitPatch,
    },
  ];
  let state: GameSnapshot = { ...started, combat: { ...combat, units, log: [] } };
  const hz = options.hz ?? 60;
  const steps = Math.round((options.seconds ?? 3) * hz);
  for (let i = 0; i < steps; i++) state = stepCombat(state, 1 / hz);
  const final = state.combat!;
  return {
    state,
    hero: final.units.find((unit) => unit.id === heroUnit.id)!,
    enemy: final.units.find((unit) => unit.id === enemyUnit.id)!,
  };
}

function heroUnits(state: GameSnapshot): CombatUnit[] {
  return state.combat?.units.filter((unit) => unit.side === "hero" && unit.heroId) ?? [];
}

describe("authored frontier combat (standard, starting levy, no commands)", () => {
  it("clears floors 1 and 2 across multiple seeds", () => {
    for (const seed of ["FLAG-A", "FLAG-B", "FLAG-C", "FLAG-D"]) {
      for (const floor of [1, 2]) {
        const state = combatStateFor(seed, floor, "standard");
        const outcome = runCombat(state, { hz: 60, maxSeconds: 200 });
        const combat = outcome.state.combat!;
        assert.equal(outcome.ended, true, `${seed} floor ${floor} did not resolve`);
        assert.equal(
          combat.status,
          "victory",
          `${seed} floor ${floor}: ${combat.status} at ${combat.elapsed.toFixed(1)}s (kills ${combat.kills})`,
        );
      }
    }
  });

  it("resolves floors 1-3 within duration bounds and never under 10 seconds", () => {
    for (const floor of [1, 2, 3]) {
      const state = combatStateFor("BOUNDS-SEED", floor, "standard");
      const limit = state.combat!.timeLeft;
      const outcome = runCombat(state, { hz: 60, maxSeconds: limit + 5 });
      const combat = outcome.state.combat!;
      assert.equal(outcome.ended, true, `floor ${floor} stayed live`);
      assert.ok(["victory", "defeat"].includes(combat.status), `floor ${floor} status ${combat.status}`);
      assert.ok(combat.elapsed >= 10, `floor ${floor} resolved in ${combat.elapsed.toFixed(2)}s (< 10s)`);
      assert.ok(combat.elapsed <= limit + 0.5, `floor ${floor} elapsed ${combat.elapsed.toFixed(2)}s > ${limit}s`);
      assert.ok(combat.kills >= 0);
    }
  });

  it("makes floor 3 a genuine boss fight with a flagged Chieftain", () => {
    for (const seed of ["BOSS-A", "BOSS-B", "BOSS-C"]) {
      const state = combatStateFor(seed, 3, "standard");
      assert.equal(state.combat?.bossName, "Hobgoblin Chieftain", `${seed} bossName`);
      assert.equal(state.combat?.objective, "subjugation", `${seed} objective`);
      const chieftain = state.combat?.units.find((unit) => unit.side === "enemy" && unit.boss);
      assert.equal(chieftain?.name, "Hobgoblin Chieftain");
      const limit = state.combat!.timeLeft;
      const outcome = runCombat(state, { hz: 60, maxSeconds: limit + 5 });
      const combat = outcome.state.combat!;
      assert.equal(outcome.ended, true, `${seed} F3 stayed live`);
      assert.ok(["victory", "defeat"].includes(combat.status), `${seed} F3 status ${combat.status}`);
      assert.ok(combat.elapsed >= 10, `${seed} F3 resolved in ${combat.elapsed.toFixed(2)}s`);
      assert.ok(combat.elapsed <= limit + 0.5, `${seed} F3 elapsed ${combat.elapsed.toFixed(2)}s > ${limit}s`);
    }
  });

  it("produces identical outcomes when sliced at 30, 60 and 144 Hz", () => {
    for (const [seed, floor] of [
      ["DET-A", 1],
      ["DET-B", 3],
    ] as const) {
      const runs = [30, 60, 144].map((hz) => {
        const state = combatStateFor(seed, floor, "standard");
        return runCombat(state, { hz, maxSeconds: 200 }).state;
      });
      const [reference, ...others] = runs;
      assert.ok(reference?.combat);
      assert.ok(["victory", "defeat"].includes(reference.combat.status));
      for (const other of others) {
        assert.ok(other.combat);
        assert.equal(other.combat.status, reference.combat.status, `${seed} F${floor} status mismatch`);
        assert.equal(other.combat.kills, reference.combat.kills, `${seed} F${floor} kills mismatch`);
        assert.ok(
          Math.abs(other.combat.elapsed - reference.combat.elapsed) < 0.05,
          `${seed} F${floor} elapsed ${other.combat.elapsed} vs ${reference.combat.elapsed}`,
        );
        const refUnits = new Map(reference.combat.units.map((unit) => [unit.id, unit]));
        assert.equal(other.combat.units.length, reference.combat.units.length);
        for (const unit of other.combat.units) {
          const ref = refUnits.get(unit.id);
          assert.ok(ref, `unit ${unit.id} missing from reference`);
          const tolerance = Math.max(0.05, ref.maxHp * 0.001);
          assert.ok(
            Math.abs(unit.hp - ref.hp) <= tolerance,
            `${seed} F${floor} ${unit.id} hp ${unit.hp} vs ${ref.hp} (tol ${tolerance})`,
          );
        }
        const refHeroes = new Map(reference.heroes.map((hero) => [hero.id, hero]));
        for (const hero of other.heroes) {
          const ref = refHeroes.get(hero.id)!;
          assert.equal(hero.alive, ref.alive, `${seed} F${floor} ${hero.id} alive mismatch`);
          assert.deepEqual(hero.injuries, ref.injuries, `${seed} F${floor} ${hero.id} injuries mismatch`);
        }
        assert.equal(other.gold, reference.gold, `${seed} F${floor} gold mismatch`);
        assert.equal(other.debrief?.victory, reference.debrief?.victory);
      }
    }
  });
});

describe("debrief, extraction and progression", () => {
  it("does not advance highestFloor on extraction and pays less than a clear", () => {
    const base = combatStateFor("EXTRACT-SEED", 1, "standard");
    const combat = base.combat!;
    const heroes = heroUnits(base);
    assert.ok(heroes.length >= 2);
    const extractor = heroes[0]!;
    const staged: GameSnapshot = {
      ...base,
      highestFloor: 0,
      gold: 1000,
      combat: {
        ...combat,
        ce: 100,
        portal: { x: 8, y: 50, t: 0.01 },
        units: combat.units.map((unit) => {
          if (unit.id === extractor.id) return { ...unit, x: 9, y: 50, hp: unit.maxHp, cooldown: 99 };
          if (unit.side === "hero" && unit.heroId) return { ...unit, x: 95, y: 95, cooldown: 99 };
          return { ...unit, x: 90, y: 10, cooldown: 99 };
        }),
      },
    };
    const out = stepCombat(staged, 1 / 60);
    assert.equal(out.combat?.status, "extract");
    assert.equal(out.screen, "debrief");
    assert.ok(out.debrief);
    assert.equal(out.highestFloor, 0, "extraction must not unlock the next floor");
    const gained = out.gold - staged.gold;
    assert.ok(gained > 0, "extraction should still pay some scrap");
    assert.ok(
      gained < floorGold(1, "standard", true),
      `extraction gold ${gained} should be below full clear ${floorGold(1, "standard", true)}`,
    );
    assert.equal(out.heroes.find((hero) => hero.id === extractor.heroId)?.alive, true);
    assert.equal(out.heroes.find((hero) => hero.id === extractor.heroId)?.injuries.length, 0);
    const after = leaveDebrief(out);
    assert.equal(after.screen, "citadel");
    assert.equal(after.combat, null);
    assert.equal(after.debrief, null);
    assert.equal(after.highestFloor, 0);
  });

  it("never advances highestFloor on a daily run", () => {
    const base = combatStateFor("DAILY-SEED", 1, "standard");
    const combat = base.combat!;
    const staged: GameSnapshot = {
      ...base,
      highestFloor: 2,
      selectedFloor: 3,
      dailyRun: true,
      combat: {
        ...combat,
        daily: true,
        units: combat.units.map((unit) => (unit.side === "enemy" ? { ...unit, hp: 0 } : unit)),
      },
    };
    const out = stepCombat(staged, 1 / 60);
    assert.equal(out.combat?.status, "victory");
    assert.equal(out.highestFloor, 2);
    assert.equal(out.dailyRun, false);
    assert.equal(out.debrief?.victory, true);
  });

  it("grants combat XP to surviving participants and records it in the debrief/log", () => {
    const state = combatStateFor("XP-SEED", 1, "standard");
    const before = new Map(state.heroes.map((hero) => [hero.id, { level: hero.level, xp: hero.xp }]));
    const outcome = runCombat(state, { hz: 60, maxSeconds: 200 });
    const combat = outcome.state.combat!;
    assert.equal(combat.status, "victory");
    const survivors = heroUnits(outcome.state).filter((unit) => unit.hp > 0);
    assert.ok(survivors.length > 0);
    for (const unit of survivors) {
      const hero = outcome.state.heroes.find((entry) => entry.id === unit.heroId)!;
      const prev = before.get(hero.id)!;
      assert.ok(
        hero.level > prev.level || hero.xp > prev.xp,
        `${hero.name} survived victory without gaining XP (level ${prev.level}->${hero.level}, xp ${prev.xp}->${hero.xp})`,
      );
    }
    const debrief = outcome.state.debrief!;
    const haystack = [...debrief.highlights, ...combat.log, ...outcome.state.log.map((line) => line.text)].join("\n");
    assert.match(haystack, /xp|experience/i);
  });

  it("turns level-ups from training into deterministic stat growth", () => {
    const base = createNewGame("standard", "GROWTH-SEED");
    const hero = base.heroes[0]!;
    const state: GameSnapshot = {
      ...base,
      gold: 5000,
      heroes: [{ ...hero, station: "training", terrace: 2, xp: xpToNext(hero.level) - 1 }],
    };
    const next = advanceShift(state);
    const after = next.heroes[0]!;
    assert.ok(after.level > hero.level, `expected level up, still level ${after.level}`);
    const sumBefore = hero.strength + hero.dexterity + hero.intelligence + hero.stamina;
    const sumAfter = after.strength + after.dexterity + after.intelligence + after.stamina;
    assert.ok(sumAfter > sumBefore, `level-up granted no stats (${sumBefore} -> ${sumAfter})`);
    assert.ok(after.strength >= hero.strength && after.dexterity >= hero.dexterity);
    assert.ok(after.intelligence >= hero.intelligence && after.stamina >= hero.stamina);

    const repeat = advanceShift(state).heroes[0]!;
    assert.equal(repeat.strength, after.strength);
    assert.equal(repeat.dexterity, after.dexterity);
    assert.equal(repeat.intelligence, after.intelligence);
    assert.equal(repeat.stamina, after.stamina);
  });
});

describe("weapons, durability and fusions", () => {
  it("lowers damage when weapon durability is zero", () => {
    const fresh = duel({ seed: "DUR-SEED", heroPatch: { weaponDurability: 100 } });
    const broken = duel({ seed: "DUR-SEED", heroPatch: { weaponDurability: 0 } });
    const damageFresh = 5000 - fresh.enemy.hp;
    const damageBroken = 5000 - broken.enemy.hp;
    assert.ok(damageFresh > 0, "hero should have landed hits");
    assert.ok(
      damageBroken < damageFresh,
      `broken weapon should deal less damage: ${damageBroken.toFixed(2)} vs ${damageFresh.toFixed(2)}`,
    );
  });

  it("ships eight unique fusion recipes including the original five and chained paths", () => {
    assert.ok(FUSIONS.length >= 8, `expected 8 fusions, got ${FUSIONS.length}`);
    const ids = FUSIONS.map((recipe) => recipe.id);
    assert.equal(new Set(ids).size, ids.length, "fusion ids must be unique");
    for (const id of ["sword_shield", "gale", "formula", "pierce", "indomitable", "phantom_step", "dragon_slayer", "intermediate_sword"]) {
      assert.ok(ids.includes(id), `missing fusion ${id}`);
    }
    for (const recipe of FUSIONS) {
      assert.ok(recipe.name.trim().length > 0);
      assert.ok(recipe.blurb.trim().length > 0);
      assert.ok(recipe.a.length > 0 && recipe.b.length > 0);
      assert.ok(recipe.needA > 0 && recipe.needB > 0);
    }
  });

  it("resolves all recipes and chained recipes in a single ordered pass", () => {
    const all: Record<string, number> = {
      sword: 10,
      shield: 10,
      bow: 10,
      dagger: 10,
      spear: 10,
      fire: 10,
      mana: 10,
      pain: 10,
      composure: 10,
      stealth: 10,
      breath: 10,
    };
    const snapshot = { ...all };
    const fused = applyFusion(all);
    assert.deepEqual(all, snapshot, "applyFusion must not mutate its input");
    for (const recipe of FUSIONS) {
      assert.ok(
        fused.gained.some((entry) => entry.id === recipe.id),
        `recipe ${recipe.id} did not awaken from maxed base skills`,
      );
      assert.ok((fused.skills[recipe.id] ?? 0) > 0);
    }
    assert.equal(new Set(fused.gained.map((entry) => entry.id)).size, fused.gained.length);
    assert.deepEqual(applyFusion(all), fused, "fusion is deterministic");

    const chainSword = applyFusion({ sword: 8, shield: 8 });
    assert.ok(chainSword.gained.some((entry) => entry.id === "sword_shield"));
    assert.ok(
      chainSword.gained.some((entry) => entry.id === "intermediate_sword"),
      "intermediate_sword should chain after sword_shield in one pass",
    );
    const chainDragon = applyFusion({ pain: 8, composure: 8 });
    assert.ok(chainDragon.gained.some((entry) => entry.id === "indomitable"));
    assert.ok(chainDragon.gained.some((entry) => entry.id === "dragon_slayer"));
    const phantom = applyFusion({ dagger: 8, stealth: 8 });
    assert.ok(phantom.gained.some((entry) => entry.id === "phantom_step"));

    const none = applyFusion({ sword: 2, shield: 1 });
    assert.deepEqual(none.gained, []);
    assert.deepEqual(none.skills, { sword: 2, shield: 1 });
  });

  it("applies fused combat effects", () => {
    const plain = duel({
      seed: "FUSE-SEED",
      heroPatch: { skills: { sword: 1, pain: 1, composure: 1 } },
      heroUnitPatch: { atk: 0 },
      enemyUnitPatch: { atk: 60, range: 30 },
      seconds: 4,
    });
    const guarded = duel({
      seed: "FUSE-SEED",
      heroPatch: { skills: { sword: 1, pain: 1, composure: 1, sword_shield: 1 } },
      heroUnitPatch: { atk: 0 },
      enemyUnitPatch: { atk: 60, range: 30 },
      seconds: 4,
    });
    assert.ok(guarded.hero.hp < 5000, "enemy should have hit the hero");
    assert.ok(
      guarded.hero.hp > plain.hero.hp,
      `sword_shield should reduce damage taken: ${guarded.hero.hp} vs ${plain.hero.hp}`,
    );

    const plainGale = duel({
      seed: "GALE-SEED",
      heroPatch: { archetype: "ranged", dexterity: 40, skills: { bow: 8, breath: 8 } },
    });
    const gale = duel({
      seed: "GALE-SEED",
      heroPatch: { archetype: "ranged", dexterity: 40, skills: { bow: 8, breath: 8, gale: 1 } },
    });
    const plainDamage = 5000 - plainGale.enemy.hp;
    const galeDamage = 5000 - gale.enemy.hp;
    assert.ok(plainDamage > 0);
    assert.ok(galeDamage > plainDamage, `gale should raise ranged damage: ${galeDamage} vs ${plainDamage}`);
  });
});

describe("dynamic psychology in combat", () => {
  it("lets stress climb and makes [Panicked] reachable mid-fight", () => {
    let stressRose = false;
    let panicked = false;
    for (const seed of ["PANIC-A", "PANIC-B", "PANIC-C", "PANIC-D"]) {
      const state = combatStateFor(seed, 3, "standard", (draft) => {
        const weakest = [...draft.heroes].sort((a, b) => a.composure - b.composure)[0]!;
        return {
          ...draft,
          heroes: draft.heroes.map((hero) =>
            hero.id === weakest.id ? { ...hero, composure: 30, stress: 5 } : hero,
          ),
        };
      });
      const startStress = new Map(heroUnits(state).map((unit) => [unit.id, unit.stress]));
      runCombat(state, {
        hz: 60,
        maxSeconds: 200,
        onTick: (tick) => {
          for (const unit of tick.combat?.units ?? []) {
            if (unit.side !== "hero" || !unit.heroId || unit.hp <= 0) continue;
            if (unit.stress > (startStress.get(unit.id) ?? 0) + 1) stressRose = true;
            if (unit.stress > 78 && unit.composure < 40) panicked = true;
          }
        },
      });
    }
    assert.ok(stressRose, "wounds and losses should push hero stress up mid-fight");
    assert.ok(panicked, "a low-composure hero should cross the [Panicked] threshold in a boss fight");
  });
});
