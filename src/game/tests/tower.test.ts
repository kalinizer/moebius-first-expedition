import { describe, it } from "node:test";
import assert from "node:assert/strict";
import { zoneFor } from "@/game/content/zones";
import { buildFloor } from "@/game/sim/tower";
import type { Difficulty } from "@/game/types";

const OBJECTIVES = ["annihilation", "siege", "escort", "infiltrate", "subjugation"] as const;
const SEED = "TOWER-SEED";

function countName(spawns: { name: string }[], name: string): number {
  return spawns.filter((spawn) => spawn.name === name).length;
}

describe("tower structure", () => {
  it("builds all 100 floors with valid spawns, objectives and timers", () => {
    for (let floor = 1; floor <= 100; floor++) {
      const built = buildFloor(SEED, floor, "standard");
      assert.equal(built.floor, floor);
      assert.ok(built.title.trim().length > 0, `title floor ${floor}`);
      assert.ok(built.zone.trim().length > 0, `zone floor ${floor}`);
      assert.ok((OBJECTIVES as readonly string[]).includes(built.objective), `objective floor ${floor}: ${built.objective}`);
      assert.ok(built.time > 0 && built.time <= 600, `time floor ${floor}: ${built.time}`);
      assert.ok(built.gold > 0, `gold floor ${floor}`);
      assert.ok(Array.isArray(built.spawns) && built.spawns.length > 0, `spawns floor ${floor}`);
      assert.ok(built.drops);
      for (const value of Object.values(built.drops)) {
        assert.ok(Number.isFinite(value) && value >= 0, `drop floor ${floor}`);
      }
      const ids = new Set<string>();
      for (const spawn of built.spawns) {
        assert.ok(spawn.id.length > 0 && spawn.name.length > 0);
        assert.equal(ids.has(spawn.id), false, `duplicate spawn id on floor ${floor}: ${spawn.id}`);
        ids.add(spawn.id);
        assert.ok(Number.isFinite(spawn.hp) && spawn.hp > 0, `spawn hp floor ${floor}`);
        assert.ok(Number.isFinite(spawn.atk) && spawn.atk > 0, `spawn atk floor ${floor}`);
        assert.ok(Number.isFinite(spawn.def) && spawn.def >= 0, `spawn def floor ${floor}`);
        assert.ok(Number.isFinite(spawn.speed) && spawn.speed >= 0, `spawn speed floor ${floor}`);
        assert.ok(Number.isFinite(spawn.range) && spawn.range >= 0, `spawn range floor ${floor}`);
        assert.ok(spawn.star >= 1, `spawn star floor ${floor}`);
        assert.ok(spawn.x >= 0 && spawn.x <= 100, `spawn x floor ${floor}: ${spawn.x}`);
        assert.ok(spawn.y >= 0 && spawn.y <= 100, `spawn y floor ${floor}: ${spawn.y}`);
      }
    }
  });

  it("matches the authored Goblin Frontier gate on floors 1-3", () => {
    const f1 = buildFloor(SEED, 1, "standard");
    assert.equal(f1.title, "Mud Trench");
    assert.equal(f1.objective, "annihilation");
    assert.equal(f1.time, 150);
    assert.equal(f1.gold, 180);
    assert.equal(f1.spawns.length, 5);
    assert.equal(countName(f1.spawns, "Goblin Scrapper"), 4);
    assert.equal(countName(f1.spawns, "Goblin Slinger"), 1);
    assert.equal(f1.spawns.some((spawn) => spawn.boss), false);

    const f2 = buildFloor(SEED, 2, "standard");
    assert.equal(f2.title, "Palisade Road");
    assert.equal(f2.objective, "annihilation");
    assert.equal(f2.time, 160);
    assert.equal(f2.gold, 260);
    assert.equal(f2.spawns.length, 6);
    assert.equal(countName(f2.spawns, "Goblin Scrapper"), 3);
    assert.equal(countName(f2.spawns, "Goblin Slinger"), 2);
    assert.equal(countName(f2.spawns, "Goblin Shaman"), 1);
    assert.equal(f2.spawns.some((spawn) => spawn.boss), false);

    const f3 = buildFloor(SEED, 3, "standard");
    assert.equal(f3.title, "Chieftain's Stake");
    assert.equal(f3.objective, "subjugation");
    assert.equal(f3.time, 180);
    assert.equal(f3.gold, 480);
    assert.equal(f3.spawns.length, 4);
    assert.equal(countName(f3.spawns, "Hobgoblin Chieftain"), 1);
    assert.equal(countName(f3.spawns, "Hobgoblin Brute"), 2);
    assert.equal(countName(f3.spawns, "Goblin Shaman"), 1);
    const chieftain = f3.spawns.find((spawn) => spawn.name === "Hobgoblin Chieftain");
    assert.equal(chieftain?.boss, true);
    assert.ok((chieftain?.hp ?? 0) > 0);

    // Authored floors do not reshuffle across seeds.
    for (const seed of ["OTHER-SEED", "THIRD-SEED"]) {
      const other = buildFloor(seed, 3, "standard");
      assert.equal(other.title, "Chieftain's Stake");
      assert.equal(other.spawns.filter((spawn) => spawn.boss).length, 1);
      assert.equal(other.spawns.length, 4);
    }
  });

  it("marks every tenth floor as a boss floor with the zone boss flagged boss: true", () => {
    for (let floor = 10; floor <= 100; floor += 10) {
      const built = buildFloor(SEED, floor, "standard");
      assert.equal(built.objective, "subjugation", `floor ${floor} objective`);
      const zone = zoneFor(floor);
      const bosses = built.spawns.filter((spawn) => spawn.boss);
      assert.equal(bosses.length >= 1, true, `floor ${floor} has a boss`);
      assert.ok(
        bosses.some((spawn) => spawn.name === zone.boss.name),
        `floor ${floor} boss ${zone.boss.name} missing from [${built.spawns.map((s) => s.name).join(", ")}]`,
      );
    }
    const finalFloor = buildFloor(SEED, 100, "standard");
    assert.ok(finalFloor.spawns.some((spawn) => spawn.boss && spawn.name === "Witness of the Gate"));
  });

  it("keeps subjugation for boss floors only and places an elite on every fifth floor", () => {
    const regularObjectives = new Set<string>();
    for (let floor = 4; floor <= 100; floor++) {
      const built = buildFloor(SEED, floor, "standard");
      const zone = zoneFor(floor);
      if (floor % 10 !== 0) {
        assert.notEqual(built.objective, "subjugation", `floor ${floor} should not be subjugation`);
        assert.ok(
          ["annihilation", "siege", "escort", "infiltrate"].includes(built.objective),
          `floor ${floor} regular objective ${built.objective}`,
        );
        regularObjectives.add(built.objective);
      }
      if (floor % 5 === 0 && floor % 10 !== 0) {
        assert.ok(
          built.spawns.some((spawn) => !spawn.mimic && spawn.name === zone.elite.name),
          `floor ${floor} should include elite ${zone.elite.name}`,
        );
      }
    }
    assert.ok(regularObjectives.size >= 3, `regular floors rotate objectives: ${[...regularObjectives].join(", ")}`);
  });

  it("scales enemy HP and ATK by difficulty (standard 1, hardcore 1.25, unmeasurable 1.45)", () => {
    for (const floor of [1, 12, 23]) {
      const standard = buildFloor(SEED, floor, "standard");
      const hardcore = buildFloor(SEED, floor, "hardcore");
      const unmeasurable = buildFloor(SEED, floor, "unmeasurable");
      assert.equal(hardcore.spawns.length, standard.spawns.length);
      assert.equal(unmeasurable.spawns.length, standard.spawns.length);
      for (let i = 0; i < standard.spawns.length; i++) {
        const s = standard.spawns[i]!;
        const h = hardcore.spawns[i]!;
        const u = unmeasurable.spawns[i]!;
        assert.ok(h.hp > s.hp && u.hp > h.hp, `floor ${floor} spawn ${i} hp scaling`);
        assert.ok(h.atk > s.atk && u.atk > h.atk, `floor ${floor} spawn ${i} atk scaling`);
        assert.ok(Math.abs(h.hp / s.hp - 1.25) < 0.05, `floor ${floor} hp ratio ${h.hp / s.hp}`);
        assert.ok(Math.abs(u.hp / s.hp - 1.45) < 0.06, `floor ${floor} hp ratio ${u.hp / s.hp}`);
        assert.ok(Math.abs(h.atk / s.atk - 1.25) < 0.05, `floor ${floor} atk ratio ${h.atk / s.atk}`);
        assert.ok(Math.abs(u.atk / s.atk - 1.45) < 0.06, `floor ${floor} atk ratio ${u.atk / s.atk}`);
      }
    }
  });

  it("is deterministic per seed and difficulty and clamps out-of-range floors", () => {
    assert.deepEqual(buildFloor(SEED, 47, "standard"), buildFloor(SEED, 47, "standard"));
    assert.notDeepEqual(buildFloor(SEED, 47, "standard"), buildFloor("OTHER-SEED", 47, "standard"));
    assert.equal(buildFloor(SEED, 0, "standard").floor, 1);
    assert.equal(buildFloor(SEED, 500, "standard").floor, 100);
    const difficulties: Difficulty[] = ["standard", "hardcore", "unmeasurable"];
    for (const difficulty of difficulties) {
      assert.ok(buildFloor(SEED, 1, difficulty).spawns.length > 0);
    }
  });
});
