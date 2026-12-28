import { describe, it } from "node:test";
import assert from "node:assert/strict";
import { CATASTROPHES, FACTIONS, MAGICS, PIGMENTS } from "@/game/content/dimensions";
import { PHONEME_KEYS } from "@/game/content/phonemes";
import { STARTING } from "@/game/balance";
import { buildAtlas } from "@/game/sim/atlas";
import { linkBonds } from "@/game/sim/bonds";
import { createHero } from "@/game/sim/heroes";
import { createNewGame } from "@/game/sim/newGame";
import type { Hero, StarRank } from "@/game/types";

function withHero(base: Hero, patch: Partial<Hero>): Hero {
  return { ...base, ...patch };
}

describe("world atlas", () => {
  it("builds 48 unique worlds with valid catalog fields", () => {
    const atlas = buildAtlas("ATLAS-SEED");
    assert.equal(atlas.length, 48);
    assert.equal(new Set(atlas.map((world) => world.id)).size, 48);
    assert.equal(new Set(atlas.map((world) => world.name)).size, 48);
    for (const world of atlas) {
      assert.ok(Number.isInteger(world.id) && world.id >= 1000 && world.id <= 9999, `id ${world.id}`);
      assert.ok(world.name.trim().length > 0);
      assert.ok(CATASTROPHES.includes(world.catastrophe));
      assert.ok(MAGICS.includes(world.magic));
      assert.ok(PIGMENTS.includes(world.pigment));
      assert.ok(FACTIONS.includes(world.factionBias));
      assert.ok(PHONEME_KEYS.includes(world.phonemeKey));
      assert.ok(world.collapseTicks >= 40 && world.collapseTicks <= 120);
    }
  });

  it("is deterministic per seed and varies across seeds", () => {
    assert.deepEqual(buildAtlas("SAME"), buildAtlas("SAME"));
    const a = buildAtlas("SEED-A");
    const b = buildAtlas("SEED-B");
    assert.notDeepEqual(a, b);
    assert.notEqual(a[0]?.name, b[0]?.name);
  });
});

describe("hero creation", () => {
  it("keeps every hero field inside its contract range", () => {
    const seed = "HERO-RANGE";
    const dimensions = buildAtlas(seed);
    const dimIds = new Set(dimensions.map((world) => world.id));
    const hex = /^#[0-9a-f]{6}$/i;
    for (let i = 1; i <= 400; i++) {
      const star = (((i - 1) % 4) + 1) as StarRank;
      const hero = createHero(seed, i, star, dimensions);
      assert.equal(hero.id, `H${i}`);
      assert.ok(hero.name.trim().includes(" "), `hero ${i} name ${hero.name}`);
      assert.ok(hero.bio.length > 0);
      assert.ok(hero.epithet.length > 0);
      assert.equal(hero.star, star);
      assert.ok(hero.growthCeiling >= star && hero.growthCeiling <= 6);
      assert.equal(hero.level, 1);
      assert.equal(hero.xp, 0);
      assert.equal(hero.alive, true);
      assert.equal(hero.terrace, 1);
      assert.equal(hero.station, "idle");
      assert.equal(hero.weaponDurability, 100);
      assert.equal(hero.weaponMaker, "Unknown");
      assert.deepEqual(hero.injuries, []);
      assert.equal(hero.bondedWith, null);
      assert.equal(hero.swornEnemy, null);
      assert.ok(dimIds.has(hero.homeDimensionId));
      assert.equal(hero.homeWorld, dimensions.find((world) => world.id === hero.homeDimensionId)?.name);
      assert.ok(["Loyalist", "Rebel", "Exile"].includes(hero.faction));
      assert.ok(["melee", "ranged", "magic", "support"].includes(hero.archetype));
      assert.ok(hero.strength >= 9 && hero.strength <= 60);
      assert.ok(hero.dexterity >= 9 && hero.dexterity <= 60);
      assert.ok(hero.intelligence >= 9 && hero.intelligence <= 60);
      assert.ok(hero.stamina >= 9 && hero.stamina <= 60);
      assert.ok(hero.loyalty >= 40 && hero.loyalty <= 60);
      assert.ok(hero.stress >= 0 && hero.stress <= 8);
      assert.ok(hero.composure >= 0 && hero.composure <= 100);
      assert.equal(hero.sanity, 100);
      assert.ok(hero.originMemory >= 0 && hero.originMemory <= 1);
      assert.equal(hero.originMemory, star >= 3 ? 0.45 : 0);
      for (const value of Object.values(hero.aptitudes)) {
        assert.ok(value >= 8 && value <= 100, `aptitude ${value}`);
      }
      for (const value of Object.values(hero.skills)) {
        assert.ok(typeof value === "number" && value > 0);
      }
      assert.ok(hero.palette.length === 4 && hero.palette.every((color) => hex.test(color)));
      assert.ok(hero.look.body >= 0 && hero.look.body <= 4);
      assert.ok(hero.look.hair >= 0 && hero.look.hair <= 4);
      assert.ok(hero.look.mark >= 0 && hero.look.mark <= 4);
      assert.equal(hero.engravingAwake, star >= 4);
      assert.ok(hero.traits.length === 1);
    }
  });

  it("creates the Fallen Ranker anomaly with fixed psychology and skills", () => {
    const dimensions = buildAtlas("ANOM");
    const hero = createHero("ANOM", 1, 1, dimensions, true);
    assert.equal(hero.isAnomaly, true);
    assert.equal(hero.profession, "Fallen Ranker");
    assert.equal(hero.archetype, "melee");
    assert.deepEqual(hero.traits, ["Appraisal Eye"]);
    assert.equal(hero.growthCeiling, 6);
    assert.equal(hero.loyalty, 62);
    assert.equal(hero.composure, 78);
    assert.equal(hero.skills.sword, 8);
    assert.ok((hero.skills.shield ?? 0) > 0);
    assert.equal(hero.epithet, "Self-Aware Anomaly");
    assert.equal(hero.bio.includes("ranker"), true);
  });

  it("guarantees an anomaly in an unmeasurable new game and none on standard", () => {
    const hell = createNewGame("unmeasurable", "HELL-SEED");
    assert.equal(hell.heroes.length, 5);
    assert.ok(hell.heroes.some((hero) => hero.isAnomaly));
    const standard = createNewGame("standard", "HELL-SEED");
    assert.equal(standard.heroes.some((hero) => hero.isAnomaly), false);
    const hardcore = createNewGame("hardcore", "HELL-SEED");
    assert.equal(hardcore.heroes.some((hero) => hero.isAnomaly), false);
  });

  it("starts a coherent standard game snapshot", () => {
    const state = createNewGame("standard", "  START-SEED  ");
    assert.equal(state.version, 1);
    assert.equal(state.seed, "START-SEED");
    assert.equal(state.difficulty, "standard");
    assert.equal(state.accountLabel, "Seed START-SE");
    assert.equal(state.day, STARTING.day);
    assert.equal(state.hour, STARTING.hour);
    assert.equal(state.gold, STARTING.gold);
    assert.equal(state.gems, STARTING.gems);
    assert.equal(state.stones, STARTING.stones);
    assert.equal(state.heroes.length, STARTING.levy);
    assert.equal(state.summonIndex, STARTING.levy);
    assert.equal(state.screen, "citadel");
    assert.equal(state.overlay, null);
    assert.equal(state.combat, null);
    assert.equal(state.debrief, null);
    assert.equal(state.promo, null);
    assert.equal(state.highestFloor, 0);
    assert.equal(state.selectedFloor, 1);
    assert.equal(state.dimensions.length, 48);
    assert.equal(state.facilities.length, 14);
    assert.ok(state.facilities.every((facility) => facility.level === 1));
    assert.equal(state.worldName, state.dimensions[0]?.name);
    assert.equal(state.dimensionNo, state.dimensions[0]?.id);
    assert.equal(state.selectedHeroId, state.heroes[0]?.id);
    assert.ok(state.log.length >= 1);
    assert.deepEqual(state.bag, { scrap: 4, timber: 2, reagent: 2, essence: 0, pages: 0, tonics: 0 });
    assert.equal(state.lobbyStress, 5);
    assert.equal(state.housingCap, 8);
    assert.equal(state.seedNum.length > 0, true);
  });

  it("limits free seed input to 32 characters", () => {
    const long = "X".repeat(80);
    const state = createNewGame("standard", long);
    assert.equal(state.seed.length, 32);
  });
});

describe("bonds and feuds", () => {
  const seed = "BOND-SEED";
  const dimensions = buildAtlas(seed);
  const base = createHero(seed, 1, 1, dimensions);

  it("bonds same-faction compatriots and feuds opposite poles in the same world", () => {
    const a = withHero(base, { id: "A", name: "A", homeDimensionId: 77, faction: "Loyalist", bondedWith: null, swornEnemy: null });
    const b = withHero(base, { id: "B", name: "B", homeDimensionId: 77, faction: "Loyalist", bondedWith: null, swornEnemy: null });
    const c = withHero(base, { id: "C", name: "C", homeDimensionId: 77, faction: "Rebel", bondedWith: null, swornEnemy: null });
    const d = withHero(base, { id: "D", name: "D", homeDimensionId: 88, faction: "Loyalist", bondedWith: null, swornEnemy: null });
    const linked = linkBonds([a, b, c, d]);
    const byId = (id: string) => linked.find((hero) => hero.id === id)!;
    assert.equal(byId("A").bondedWith, "B");
    assert.equal(byId("B").bondedWith, "A");
    assert.equal(byId("A").swornEnemy, "C");
    assert.equal(byId("C").swornEnemy, "A");
    assert.equal(byId("C").bondedWith, null);
    assert.equal(byId("D").bondedWith, null);
    assert.equal(byId("D").swornEnemy, null);
    for (const hero of linked) {
      assert.notEqual(hero.bondedWith, hero.id);
      assert.notEqual(hero.swornEnemy, hero.id);
    }
    // Input heroes are not mutated.
    assert.equal(a.bondedWith, null);
    assert.equal(a.swornEnemy, null);
  });

  it("does not create bonds between exiles and loyalists and preserves existing bonds", () => {
    const a = withHero(base, { id: "A", homeDimensionId: 55, faction: "Exile", bondedWith: null, swornEnemy: null });
    const b = withHero(base, { id: "B", homeDimensionId: 55, faction: "Loyalist", bondedWith: null, swornEnemy: null });
    const c = withHero(base, { id: "C", homeDimensionId: 55, faction: "Exile", bondedWith: "Z", swornEnemy: null });
    const d = withHero(base, { id: "D", homeDimensionId: 55, faction: "Exile", bondedWith: null, swornEnemy: null });
    const linked = linkBonds([a, b, c, d]);
    const byId = (id: string) => linked.find((hero) => hero.id === id)!;
    // A (Exile) and B (Loyalist) never bond or feud; C keeps its existing bond;
    // D is the only free Exile left, so A and D pair up.
    assert.equal(byId("A").swornEnemy, null);
    assert.equal(byId("B").bondedWith, null);
    assert.equal(byId("B").swornEnemy, null);
    assert.equal(byId("C").bondedWith, "Z");
    assert.equal(byId("A").bondedWith, "D");
    assert.equal(byId("D").bondedWith, "A");
  });

  it("leaves a single hero untouched with no self-links", () => {
    const solo = withHero(base, { id: "SOLO", bondedWith: null, swornEnemy: null });
    const linked = linkBonds([solo]);
    assert.equal(linked[0]?.bondedWith, null);
    assert.equal(linked[0]?.swornEnemy, null);
  });
});
