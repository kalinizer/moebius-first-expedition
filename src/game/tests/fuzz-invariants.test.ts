import { describe, it } from "node:test";
import assert from "node:assert/strict";
import { CE, FACILITY_META, PROMO_STONE_COST, starCap } from "@/game/balance";
import { BOOKS, RECIPES } from "@/game/content/recipes";
import { GIFTS } from "@/game/content/gifts";
import { advanceShift, assignStation, forgeCommit, fuseStones, giftHero, setTerrace } from "@/game/sim/citadel";
import { startCombat, stepCombat } from "@/game/sim/combat";
import { withArrow, withEvacuate, withFocus, withRally, withSlow, withTonic } from "@/game/sim/commands";
import { buyBook, craftItem, upgradeFacility } from "@/game/sim/craft";
import { pullBanner } from "@/game/sim/gacha";
import { enshrine } from "@/game/sim/memorial";
import { createNewGame } from "@/game/sim/newGame";
import { catchUp } from "@/game/sim/offline";
import { beginPromotion, tickPromotion } from "@/game/sim/promotion";
import { normalize } from "@/game/sim/save";
import { commitSynthesis } from "@/game/sim/synthesis";
import { combatStateFor, leaveDebrief, runCombat } from "./helpers";
import type { Banner, GameSnapshot, Hero, Station, Terrace } from "@/game/types";

const T0 = 1_700_000_000_000;
const HOUR = 60 * 60 * 1000;

/** Tiny deterministic LCG for driving fuzz loops (independent of the game RNG). */
function lcg(seed: number) {
  let state = seed >>> 0;
  const next = (): number => {
    state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
    return state / 0x100000000;
  };
  return {
    next,
    int: (max: number) => Math.floor(next() * max),
    pick: <T>(arr: readonly T[]): T => arr[Math.floor(next() * arr.length)] as T,
    chance: (p: number) => next() < p,
    range: (min: number, max: number) => min + next() * (max - min),
  };
}

function hashSeed(text: string): number {
  let h = 2166136261;
  for (let i = 0; i < text.length; i++) {
    h ^= text.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}

type Lcg = ReturnType<typeof lcg>;

function assertFiniteDeep(value: unknown, label: string, path = "state", seen = new WeakSet<object>()): void {
  if (typeof value === "number") {
    assert.ok(Number.isFinite(value), `${label}: non-finite number at ${path} (${String(value)})`);
    return;
  }
  if (typeof value !== "object" || value === null) return;
  if (seen.has(value)) return;
  seen.add(value);
  if (Array.isArray(value)) {
    for (let i = 0; i < value.length; i++) assertFiniteDeep(value[i], label, `${path}[${i}]`, seen);
    return;
  }
  for (const [key, entry] of Object.entries(value)) {
    assertFiniteDeep(entry, label, `${path}.${key}`, seen);
  }
}

function assertPsychRange(label: string, who: string, state: {
  stress: number;
  loyalty: number;
  composure: number;
  sanity: number;
}): void {
  for (const [key, value] of Object.entries({
    stress: state.stress,
    loyalty: state.loyalty,
    composure: state.composure,
    sanity: state.sanity,
  })) {
    assert.ok(
      Number.isFinite(value) && value >= 0 && value <= 100,
      `${label}: ${who}.${key}=${value} outside 0..100`,
    );
  }
}

/** Core snapshot invariants that must hold after every fuzz action. */
function assertInvariants(state: GameSnapshot, label: string): void {
  assertFiniteDeep(state, label);
  assert.ok(Number.isFinite(state.gold) && state.gold >= 0, `${label}: gold ${state.gold}`);
  assert.ok(Number.isFinite(state.gems) && state.gems >= 0, `${label}: gems ${state.gems}`);
  assert.ok(Number.isFinite(state.stones) && state.stones >= 0, `${label}: stones ${state.stones}`);
  assert.ok(Number.isFinite(state.day) && state.day >= 1, `${label}: day ${state.day}`);
  assert.ok(Number.isInteger(state.hour) && state.hour >= 0 && state.hour <= 23, `${label}: hour ${state.hour}`);
  assert.ok(state.lobbyStress >= 0 && state.lobbyStress <= 100, `${label}: lobbyStress ${state.lobbyStress}`);
  assert.ok(state.highestFloor >= 0 && state.highestFloor <= 100, `${label}: highestFloor ${state.highestFloor}`);
  assert.ok(state.selectedFloor >= 1 && state.selectedFloor <= 100, `${label}: selectedFloor ${state.selectedFloor}`);

  const heroIds = state.heroes.map((hero) => hero.id);
  assert.equal(new Set(heroIds).size, heroIds.length, `${label}: duplicate hero ids`);
  for (const hero of state.heroes) {
    assertPsychRange(label, `hero ${hero.id}`, hero);
    assert.ok(hero.originMemory >= 0 && hero.originMemory <= 1, `${label}: ${hero.id} originMemory ${hero.originMemory}`);
    assert.ok(
      hero.weaponDurability >= 0 && hero.weaponDurability <= 100,
      `${label}: ${hero.id} durability ${hero.weaponDurability}`,
    );
    assert.ok(hero.injuries.length <= 3, `${label}: ${hero.id} injuries ${hero.injuries.length}`);
    if (!hero.alive) {
      assert.equal(hero.alive, false);
      assert.ok(
        state.relics.some((relic) => relic.heroId === hero.id),
        `${label}: dead hero ${hero.id} has no relic`,
      );
      assert.ok(!state.party.includes(hero.id), `${label}: dead hero ${hero.id} is still in the party`);
      assert.ok(!state.synthFodderIds.includes(hero.id), `${label}: dead hero ${hero.id} is synth fodder`);
    }
  }

  const relicIds = state.relics.map((relic) => relic.id);
  assert.equal(new Set(relicIds).size, relicIds.length, `${label}: duplicate relic ids`);
  const relicOwners = state.relics.map((relic) => relic.heroId);
  assert.equal(new Set(relicOwners).size, relicOwners.length, `${label}: duplicate relic owners`);

  if (state.combat) {
    const combat = state.combat;
    assert.ok(combat.timeLeft >= 0, `${label}: combat timeLeft ${combat.timeLeft}`);
    assert.ok(combat.elapsed >= 0, `${label}: combat elapsed ${combat.elapsed}`);
    assert.ok(combat.ce >= 0 && combat.ce <= CE.max, `${label}: combat ce ${combat.ce}`);
    assert.ok(["live", "victory", "defeat", "extract"].includes(combat.status), `${label}: status ${combat.status}`);
    for (const unit of combat.units) {
      assertPsychRange(label, `unit ${unit.id}`, unit);
      assert.ok(unit.hp >= 0, `${label}: ${unit.id} hp ${unit.hp}`);
      assert.ok(unit.maxHp > 0, `${label}: ${unit.id} maxHp ${unit.maxHp}`);
      assert.ok(unit.hp <= unit.maxHp + 1e-9, `${label}: ${unit.id} hp ${unit.hp} > maxHp ${unit.maxHp}`);
      assert.ok(Number.isFinite(unit.x) && Number.isFinite(unit.y), `${label}: ${unit.id} position`);
      assert.ok(unit.x >= 0 && unit.x <= 100 && unit.y >= 0 && unit.y <= 100, `${label}: ${unit.id} out of bounds`);
    }
  }
  if (state.promo && state.promo.resolved) {
    assert.ok(state.promo.elapsed >= 8.5, `${label}: resolved promo elapsed ${state.promo.elapsed}`);
  }
}

const STATIONS: readonly Station[] = ["idle", "training", "smithy", "mess", "alchemy", "tactics", "infirmary"];
const TERRACES: readonly Terrace[] = [1, 2, 3];
const RECIPE_IDS = [...RECIPES.map((recipe) => recipe.id), "bogus_recipe"];
const FACILITY_IDS = [...FACILITY_META.map((facility) => facility.id), "bogus_hall"];
const GIFT_IDS = [...GIFTS.map((gift) => gift.id), "bogus_gift"];
const BOOK_IDS = [...BOOKS.map((book) => book.id), "bogus_book"];

const ACTIONS = [
  "pull",
  "assign",
  "shift",
  "combatSlice",
  "slow",
  "arrow",
  "rally",
  "evacuate",
  "synthesis",
  "promotion",
  "enshrine",
  "craft",
  "upgrade",
  "dismissDebrief",
  "gift",
  "fuseStones",
  "terrace",
  "buyBook",
  "focus",
  "tonic",
  "forge",
] as const;

type ActionName = (typeof ACTIONS)[number];

const REQUIRED_ACTIONS: readonly ActionName[] = [
  "pull",
  "assign",
  "shift",
  "combatSlice",
  "slow",
  "arrow",
  "rally",
  "evacuate",
  "synthesis",
  "promotion",
  "enshrine",
  "craft",
  "upgrade",
  "dismissDebrief",
];

function livingHeroes(state: GameSnapshot): Hero[] {
  return state.heroes.filter((hero) => hero.alive);
}

function liveCombatStep(state: GameSnapshot, steps: number, label: string): GameSnapshot {
  let current = state;
  for (let i = 0; i < steps; i++) {
    if (!current.combat || current.combat.status !== "live") break;
    current = stepCombat(current, 1 / 60);
    if (i % 20 === 19) assertInvariants(current, `${label} tick ${i + 1}`);
  }
  return current;
}

function runActionSequence(seed: string, iterations: number): {
  state: GameSnapshot;
  counts: Record<ActionName, number>;
} {
  const rng = lcg(hashSeed(`FUZZ-ACTIONS-${seed}`));
  let state: GameSnapshot = { ...createNewGame("standard", seed), lastSeen: T0 };
  const counts = Object.fromEntries(ACTIONS.map((name) => [name, 0])) as Record<ActionName, number>;
  assertInvariants(state, `${seed} start`);

  for (let step = 0; step < iterations; step++) {
    const action = rng.pick(ACTIONS);
    counts[action] += 1;
    const label = `${seed} step ${step} ${action}`;

    switch (action) {
      case "pull": {
        const banner: Banner = rng.chance(0.5) ? "normal" : "advanced";
        state = pullBanner(state, banner, rng.chance(0.1)).state;
        break;
      }
      case "assign": {
        const living = livingHeroes(state);
        const heroId = living.length && rng.chance(0.9) ? rng.pick(living).id : "H404";
        state = assignStation(state, heroId, rng.pick(STATIONS));
        break;
      }
      case "shift": {
        state = advanceShift(state);
        assertInvariants(state, `${label} post-shift`);
        break;
      }
      case "combatSlice": {
        const live = Boolean(state.combat && state.combat.status === "live");
        if (!live) {
          const unlocked = Math.max(1, Math.min(6, state.highestFloor + 1));
          const floor = rng.chance(0.15) ? Math.min(100, unlocked + 1 + rng.int(3)) : 1 + rng.int(unlocked);
          state = startCombat({ ...state, selectedFloor: floor, screen: "citadel", overlay: null, combat: null });
        }
        state = liveCombatStep(state, 6 + rng.int(85), label);
        break;
      }
      case "slow": {
        state = withSlow(state, rng.chance(0.5));
        break;
      }
      case "arrow": {
        const living = livingHeroes(state);
        const heroId = living.length && rng.chance(0.85) ? rng.pick(living).id : "H404";
        state = withArrow(state, heroId, rng.range(0, 100), rng.range(0, 100)).state;
        break;
      }
      case "rally": {
        state = withRally(state, rng.range(0, 100), rng.range(0, 100));
        break;
      }
      case "evacuate": {
        state = withEvacuate(state);
        break;
      }
      case "focus": {
        state = withFocus(state, rng.range(0, 100), rng.range(0, 100));
        break;
      }
      case "tonic": {
        state = withTonic(state);
        break;
      }
      case "synthesis": {
        const living = livingHeroes(state);
        if (living.length >= 2) {
          const host = rng.pick(living);
          const others = living.filter((hero) => hero.id !== host.id);
          const fodder = others.slice(0, 1 + rng.int(Math.min(3, others.length)));
          const staged: GameSnapshot = { ...state, synthHostId: host.id, synthFodderIds: fodder.map((hero) => hero.id) };
          const outcome = commitSynthesis(staged);
          state = outcome.result.ok
            ? outcome.state
            : { ...outcome.state, notice: outcome.result.reason ?? "Synthesis refused." };
        } else {
          // Still exercise the refusal path with whatever ids exist.
          const outcome = commitSynthesis({ ...state, synthHostId: rng.pick(living)?.id ?? null, synthFodderIds: [] });
          state = { ...outcome.state, notice: outcome.result.reason ?? "Synthesis refused." };
        }
        break;
      }
      case "promotion": {
        const living = livingHeroes(state);
        const heroId = living.length && rng.chance(0.9) ? rng.pick(living).id : "H404";
        let started = beginPromotion(state, heroId);
        if (!started.result.ok) {
          // Stage a qualified candidate so success/failure trial paths are both fuzzed.
          const candidates = state.heroes.filter((hero) => hero.alive && hero.star < 6);
          if (candidates.length) {
            const candidate = rng.pick(candidates);
            const cost = PROMO_STONE_COST[candidate.star] ?? 1;
            const staged: GameSnapshot = {
              ...state,
              stones: Math.max(state.stones, cost),
              heroes: state.heroes.map((hero) =>
                hero.id === candidate.id ? { ...hero, level: Math.max(hero.level, starCap(hero.star)) } : hero,
              ),
            };
            started = beginPromotion(staged, candidate.id);
          }
        }
        state = started.result.ok ? started.state : { ...started.state, notice: started.result.reason ?? "Refused." };
        if (state.promo && !state.promo.resolved) {
          const dt = rng.pick([0.1, 0.25, 0.5] as const);
          let guard = 0;
          while (state.promo && !state.promo.resolved && guard < 90) {
            state = tickPromotion(state, dt);
            guard += 1;
          }
          if (state.promo?.resolved) {
            // Mirrors store.closeOverlay clearing a resolved trial.
            state = { ...state, overlay: null, promo: null };
          }
        }
        break;
      }
      case "enshrine": {
        const relicId = state.relics.length && rng.chance(0.9) ? rng.pick(state.relics).id : "R404";
        state = enshrine(state, relicId);
        break;
      }
      case "craft": {
        state = craftItem(state, rng.pick(RECIPE_IDS));
        break;
      }
      case "buyBook": {
        state = buyBook(state, rng.pick(BOOK_IDS));
        break;
      }
      case "upgrade": {
        state = upgradeFacility(state, rng.pick(FACILITY_IDS));
        break;
      }
      case "gift": {
        const living = livingHeroes(state);
        const heroId = living.length && rng.chance(0.9) ? rng.pick(living).id : "H404";
        state = giftHero(state, heroId, rng.pick(GIFT_IDS));
        break;
      }
      case "fuseStones": {
        state = fuseStones(state);
        break;
      }
      case "terrace": {
        const living = livingHeroes(state);
        const heroId = living.length && rng.chance(0.9) ? rng.pick(living).id : "H404";
        state = setTerrace(state, heroId, rng.pick(TERRACES));
        break;
      }
      case "forge": {
        const living = livingHeroes(state);
        const staged = rng.chance(0.7) && living.length
          ? { ...state, selectedHeroId: rng.pick(living).id }
          : state;
        state = forgeCommit(staged, rng.next());
        break;
      }
      case "dismissDebrief": {
        state = leaveDebrief(state);
        break;
      }
    }

    assertInvariants(state, label);
  }

  return { state, counts };
}

describe("(a) deterministic scripted+random action fuzz", () => {
  it("keeps invariants and replay parity across three seeds", () => {
    const totalCounts = Object.fromEntries(ACTIONS.map((name) => [name, 0])) as Record<ActionName, number>;
    for (const seed of ["FUZZ-SEED-A", "FUZZ-SEED-B", "FUZZ-SEED-C"]) {
      const first = runActionSequence(seed, 140);
      const second = runActionSequence(seed, 140);
      assert.deepEqual(first.counts, second.counts, `${seed}: action counts diverged`);
      assert.equal(
        JSON.stringify(first.state),
        JSON.stringify(second.state),
        `${seed}: replay was not deterministic`,
      );
      assert.deepEqual(first.state, second.state, `${seed}: replay state diverged`);
      for (const name of ACTIONS) totalCounts[name] += first.counts[name];
    }
    for (const name of REQUIRED_ACTIONS) {
      assert.ok(totalCounts[name] > 0, `required action ${name} was never exercised`);
    }
  });
});

// ---------------------------------------------------------------------------
// (b) save normalisation fuzz
// ---------------------------------------------------------------------------

function garbageValue(rng: Lcg): unknown {
  const choice = rng.int(18);
  switch (choice) {
    case 0:
      return null;
    case 1:
      return undefined;
    case 2:
      return true;
    case 3:
      return false;
    case 4:
      return 0;
    case 5:
      return -1;
    case 6:
      return NaN;
    case 7:
      return Infinity;
    case 8:
      return -Infinity;
    case 9:
      return "";
    case 10:
      return "garbage";
    case 11:
      return "x".repeat(64);
    case 12:
      return [];
    case 13:
      return {};
    case 14:
      return [null, 1, "a", { bad: true }];
    case 15:
      return { id: "H1", level: "max", stress: NaN, nested: { nope: [1, 2, 3] } };
    case 16:
      return Math.floor(rng.range(-1_000_000, 1_000_000));
    default:
      return 1e309;
  }
}

function assertCoherentSave(state: GameSnapshot, label: string): void {
  assertFiniteDeep(state, label);
  assert.equal(state.version, 1, `${label}: version`);
  assert.equal(typeof state.seed, "string", `${label}: seed`);
  assert.equal(typeof state.seedNum, "string", `${label}: seedNum`);
  assert.ok(state.seedNum.length > 0, `${label}: seedNum empty`);
  assert.ok(["standard", "hardcore", "unmeasurable"].includes(state.difficulty), `${label}: difficulty`);
  assert.ok(Number.isInteger(state.day) && state.day >= 1, `${label}: day ${state.day}`);
  assert.ok(Number.isInteger(state.hour) && state.hour >= 0 && state.hour <= 23, `${label}: hour ${state.hour}`);
  assert.ok(Number.isInteger(state.gold) && state.gold >= 0, `${label}: gold ${state.gold}`);
  assert.ok(Number.isInteger(state.gems) && state.gems >= 0, `${label}: gems ${state.gems}`);
  assert.ok(Number.isInteger(state.stones) && state.stones >= 0, `${label}: stones ${state.stones}`);
  assert.ok(Number.isInteger(state.housingCap) && state.housingCap >= 1, `${label}: housingCap`);
  assert.ok(state.lobbyStress >= 0 && state.lobbyStress <= 100, `${label}: lobbyStress ${state.lobbyStress}`);
  assert.ok(state.highestFloor >= 0 && state.highestFloor <= 100, `${label}: highestFloor`);
  assert.ok(state.selectedFloor >= 1 && state.selectedFloor <= 100, `${label}: selectedFloor`);
  assert.ok(Number.isFinite(state.lastSeen) && state.lastSeen > 0, `${label}: lastSeen ${state.lastSeen}`);
  assert.ok(Array.isArray(state.heroes), `${label}: heroes array`);
  assert.ok(Array.isArray(state.relics), `${label}: relics array`);
  assert.ok(Array.isArray(state.dimensions), `${label}: dimensions array`);
  assert.ok(Array.isArray(state.log), `${label}: log array`);
  assert.ok(Array.isArray(state.party), `${label}: party array`);
  assert.ok(Array.isArray(state.relations), `${label}: relations array`);
  assert.ok(Array.isArray(state.deeds), `${label}: deeds array`);
  assert.ok(Array.isArray(state.library), `${label}: library array`);
  assert.ok(Array.isArray(state.synthFodderIds), `${label}: synthFodderIds array`);

  const heroIds = state.heroes.map((hero) => hero.id);
  assert.equal(new Set(heroIds).size, heroIds.length, `${label}: duplicate hero ids`);
  const heroSet = new Set(heroIds);
  for (const hero of state.heroes) {
    assertPsychRange(label, `hero ${hero.id}`, hero);
    assert.ok(hero.star >= 1 && hero.star <= 7, `${label}: hero star ${hero.star}`);
    assert.ok(hero.level >= 1 && hero.level <= 99, `${label}: hero level ${hero.level}`);
    assert.ok(hero.originMemory >= 0 && hero.originMemory <= 1, `${label}: hero originMemory`);
    assert.ok(hero.weaponDurability >= 0 && hero.weaponDurability <= 100, `${label}: hero durability`);
    assert.ok(hero.injuries.length <= 3, `${label}: hero injuries`);
    assert.equal(typeof hero.alive, "boolean", `${label}: hero alive`);
    assert.ok(Array.isArray(hero.traits), `${label}: hero traits`);
    assert.equal(hero.palette.length, 4, `${label}: hero palette`);
    assert.ok(hero.palette.every((color) => typeof color === "string" && color.length > 0), `${label}: palette color`);
    for (const value of Object.values(hero.skills)) {
      assert.ok(Number.isFinite(value) && value >= 0, `${label}: hero skill ${value}`);
    }
    for (const value of Object.values(hero.aptitudes)) {
      assert.ok(Number.isFinite(value) && value >= 0 && value <= 100, `${label}: hero aptitude ${value}`);
    }
  }

  const relicIds = state.relics.map((relic) => relic.id);
  const relicHeroes = state.relics.map((relic) => relic.heroId);
  assert.equal(new Set(relicIds).size, relicIds.length, `${label}: duplicate relic ids`);
  assert.equal(new Set(relicHeroes).size, relicHeroes.length, `${label}: duplicate relic owners`);

  assert.equal(state.facilities.length, FACILITY_META.length, `${label}: facility count`);
  assert.deepEqual(
    state.facilities.map((facility) => facility.id),
    FACILITY_META.map((facility) => facility.id),
    `${label}: facility ids`,
  );
  for (const facility of state.facilities) {
    assert.ok(Number.isInteger(facility.level) && facility.level >= 1 && facility.level <= 5, `${label}: facility level`);
  }

  for (const [key, value] of Object.entries(state.bag)) {
    assert.ok(Number.isInteger(value) && value >= 0, `${label}: bag.${key}=${value}`);
  }
  for (const id of state.party) assert.ok(heroSet.has(id), `${label}: party references missing hero ${id}`);
  assert.ok(state.party.length <= 5, `${label}: party too large`);
  for (const id of state.synthFodderIds) {
    const hero = state.heroes.find((entry) => entry.id === id);
    assert.ok(hero?.alive, `${label}: fodder ${id} is missing or dead`);
  }
  if (state.synthHostId !== null) assert.ok(heroSet.has(state.synthHostId), `${label}: synthHost missing`);
  if (state.selectedHeroId !== null) assert.ok(heroSet.has(state.selectedHeroId), `${label}: selectedHero missing`);
  for (const relation of state.relations) {
    assert.equal(typeof relation.id, "string", `${label}: relation id`);
    assert.ok(relation.id.length > 0, `${label}: relation id empty`);
    assert.ok(["pact", "rift", "jealous", "kin"].includes(relation.kind), `${label}: relation kind`);
  }
  if (state.combat) {
    const combat = state.combat;
    assert.ok(["live", "victory", "defeat", "extract"].includes(combat.status), `${label}: combat status`);
    assert.ok(Array.isArray(combat.units), `${label}: combat units`);
    for (const unit of combat.units) {
      assertPsychRange(label, `unit ${unit.id}`, unit);
      assert.ok(unit.hp >= 0 && unit.maxHp >= 1, `${label}: unit hp`);
      assert.ok(Number.isFinite(unit.x) && Number.isFinite(unit.y), `${label}: unit position`);
    }
  }
  if (state.debrief) {
    assert.ok(state.debrief.floor >= 1 && state.debrief.floor <= 100, `${label}: debrief floor`);
    assert.ok(state.debrief.gold >= 0 && state.debrief.renown >= 0, `${label}: debrief payout`);
    assert.ok(Array.isArray(state.debrief.highlights), `${label}: debrief highlights`);
  }
  if (state.promo) {
    assert.equal(typeof state.promo.heroId, "string", `${label}: promo heroId`);
    assert.ok(state.promo.heroId.length > 0, `${label}: promo heroId empty`);
  }

  // JSON round-trip: serialisable, and normalising the round-tripped copy is a fixed point.
  const json = JSON.stringify(state);
  assert.equal(typeof json, "string", `${label}: JSON.stringify`);
  const parsed = JSON.parse(json) as GameSnapshot;
  const again = normalize(parsed);
  assert.deepEqual(JSON.parse(JSON.stringify(again)), parsed, `${label}: normalize is not idempotent through JSON`);
}

function forgeSaveFuzzInputs(rng: Lcg): { input: unknown; label: string }[] {
  const cases: { input: unknown; label: string }[] = [];
  const primitives: unknown[] = [undefined, null, 0, 42, -1, NaN, Infinity, true, false, "", "nope", "[]", [], [1, 2, 3], { version: 1 }, { version: 99 }];
  primitives.forEach((input, index) => cases.push({ input, label: `primitive-${index}` }));

  const citadel = createNewGame("standard", "SAVE-FUZZ-BASE");
  const live = startCombat({ ...citadel, selectedFloor: 1, highestFloor: 0 });
  const liveMid: GameSnapshot = (() => {
    let state = live;
    for (let i = 0; i < 45; i++) state = stepCombat(state, 1 / 60);
    return state;
  })();
  const bases: { name: string; state: GameSnapshot }[] = [
    { name: "citadel", state: citadel },
    { name: "live-combat", state: liveMid },
  ];
  const keys = Object.keys(citadel) as (keyof GameSnapshot)[];

  for (let i = 0; i < 36; i++) {
    const base = bases[i % bases.length]!;
    const clone = JSON.parse(JSON.stringify(base.state)) as Record<string, unknown>;
    const mode = i % 4;
    if (mode === 0) {
      // Partial object with random garbage fields.
      const out: Record<string, unknown> = {};
      for (const key of keys) if (rng.chance(0.35)) out[key] = clone[key];
      for (let n = 0; n < 1 + rng.int(4); n++) out[rng.pick(keys)] = garbageValue(rng);
      cases.push({ input: out, label: `${base.name}-partial-${i}` });
    } else if (mode === 1) {
      // Whole snapshot with random top-level fields replaced by garbage.
      for (let n = 0; n < 1 + rng.int(5); n++) clone[rng.pick(keys)] = garbageValue(rng);
      cases.push({ input: clone, label: `${base.name}-top-${i}` });
    } else if (mode === 2) {
      // Corrupt individual heroes, facilities, relics, bag, party and combat unit fields.
      const heroes = Array.isArray(clone.heroes) ? (clone.heroes as Record<string, unknown>[]) : [];
      for (const hero of heroes) {
        const heroKeys = Object.keys(hero);
        for (let n = 0; n < 1 + rng.int(5); n++) {
          if (heroKeys.length) hero[rng.pick(heroKeys)] = garbageValue(rng);
        }
      }
      if (Array.isArray(clone.facilities)) {
        const facilities = clone.facilities as Record<string, unknown>[];
        for (const facility of facilities) {
          if (rng.chance(0.4)) facility.level = garbageValue(rng);
          if (rng.chance(0.2)) facility.id = garbageValue(rng);
        }
      }
      if (Array.isArray(clone.relics)) {
        clone.relics = [garbageValue(rng), ...(clone.relics as unknown[]), garbageValue(rng)];
      }
      if (Array.isArray(clone.party)) {
        clone.party = [...(clone.party as unknown[]), "H404", garbageValue(rng)];
      }
      if (Array.isArray(clone.synthFodderIds)) {
        clone.synthFodderIds = [...(clone.synthFodderIds as unknown[]), "H404", garbageValue(rng)];
      }
      if (clone.bag && typeof clone.bag === "object") {
        const bag = clone.bag as Record<string, unknown>;
        for (const key of Object.keys(bag)) if (rng.chance(0.5)) bag[key] = garbageValue(rng);
      }
      const combat = clone.combat as Record<string, unknown> | null;
      if (combat && typeof combat === "object") {
        if (rng.chance(0.6)) combat.ce = garbageValue(rng);
        if (rng.chance(0.6)) combat.status = garbageValue(rng);
        if (Array.isArray(combat.units)) {
          for (const unit of combat.units as Record<string, unknown>[]) {
            if (rng.chance(0.35)) {
              const unitKeys = Object.keys(unit);
              if (unitKeys.length) unit[rng.pick(unitKeys)] = garbageValue(rng);
            }
          }
          if (rng.chance(0.5)) combat.units = [garbageValue(rng), ...(combat.units as unknown[])];
        }
      }
      cases.push({ input: clone, label: `${base.name}-nested-${i}` });
    } else {
      // Hostile values in the fields that drive save coherence checks.
      clone.version = garbageValue(rng);
      clone.day = rng.pick([-5, 0, 1.9, "3", NaN, 1_000_000_000]);
      clone.hour = rng.pick([-1, 24, 99, 6.5, "6", NaN]);
      clone.gold = rng.chance(0.5) ? -50 : 1e309;
      clone.gems = garbageValue(rng);
      clone.stones = rng.pick([NaN, -3, Infinity, 2.5, "2"]);
      clone.lobbyStress = rng.pick([-10, 999, NaN, 50.5]);
      clone.selectedFloor = rng.pick([0, 500, -2, 3.9, NaN]);
      clone.highestFloor = rng.pick([-2, 500, NaN]);
      clone.lastSeen = rng.pick([-1, 0, NaN, Infinity, "soon", T0]);
      clone.screen = rng.pick(["nowhere", 5, null, "combat"]);
      clone.overlay = rng.pick(["not-real", 7, "tower"]);
      clone.promo = rng.pick([{ heroId: 5 }, { heroId: "H1", elapsed: NaN, heart: "x" }, "promo", null]);
      clone.debrief = rng.pick([
        "x",
        { floor: 500, victory: "yes", gold: NaN, renown: -4, deaths: [null, 5, { name: 7 }], highlights: "x" },
        null,
      ]);
      clone.log = rng.pick([1, null, [{ tone: "scream", text: 123 }, { id: "ok", tone: "bad", text: "kept" }], "log"]);
      cases.push({ input: clone, label: `${base.name}-hostile-${i}` });
    }
  }

  // Explicit partial legacy snapshot.
  cases.push({
    input: {
      version: 1,
      seed: "LEGACY-PARTIAL",
      heroes: [
        {
          id: "H1",
          name: "Old Timer",
          star: 2,
          injuries: ["A", "B", "C", "D"],
          skills: { sword: 4, broken: "x", bad: -1 },
          loyalty: 500,
          stress: -10,
          sanity: 42,
          weaponDurability: -20,
          terrace: 9,
          station: "moon",
          bondedWith: "H1",
          swornEnemy: "H1",
          alive: "yes",
        },
        "garbage",
        null,
        { id: "H1", name: "Duplicate", star: 99 },
      ],
      facilities: [{ id: "yard", level: 99 }, { id: "bogus", level: 2 }, "x", { id: "mess", level: -3 }],
      party: "H1",
      synthFodderIds: "H2",
      bag: { scrap: "lots", timber: -5, reagent: NaN, essence: 2.7, tonics: Infinity },
    },
    label: "legacy-partial",
  });

  return cases;
}

describe("(b) save normalisation fuzz", () => {
  it("turns garbage and partial inputs into coherent JSON-serialisable snapshots", () => {
    const rng = lcg(hashSeed("FUZZ-SAVE"));
    const cases = forgeSaveFuzzInputs(rng);
    let checked = 0;
    for (const { input, label } of cases) {
      let state: GameSnapshot | undefined;
      assert.doesNotThrow(() => {
        state = normalize(input as GameSnapshot);
      }, `${label}: normalize threw`);
      assert.ok(state, `${label}: normalize returned nothing`);
      assertCoherentSave(state, label);
      checked += 1;
    }
    assert.ok(checked >= 50, `expected a broad save corpus, checked ${checked}`);
  });
});

// ---------------------------------------------------------------------------
// (c) combat fuzz
// ---------------------------------------------------------------------------

describe("(c) combat fuzz (10 seeds x floors 1..6)", () => {
  it("terminates every auto-battle at fixed step with finite numbers and a debrief", () => {
    const seeds = Array.from({ length: 10 }, (_, index) => `FUZZ-CBT-${index + 1}`);
    let fights = 0;
    const statuses = new Set<string>();
    for (const seed of seeds) {
      for (let floor = 1; floor <= 6; floor++) {
        const state = combatStateFor(seed, floor, "standard");
        const combat = state.combat;
        assert.ok(combat, `${seed} F${floor}: combat did not start`);
        const limit = combat.timeLeft;
        assert.ok(Number.isFinite(limit) && limit > 0, `${seed} F${floor}: bad time limit ${limit}`);
        const outcome = runCombat(state, { hz: 60, maxSeconds: limit + 5 });
        const after = outcome.state;
        const done = after.combat;
        assert.ok(done, `${seed} F${floor}: combat vanished`);
        assert.equal(outcome.ended, true, `${seed} F${floor}: stayed live after ${outcome.steps} steps`);
        assert.ok(
          ["victory", "defeat", "extract"].includes(done.status),
          `${seed} F${floor}: bad status ${done.status}`,
        );
        statuses.add(done.status);
        assertFiniteDeep(after, `${seed} F${floor}`);
        assert.ok(done.elapsed >= 0 && done.elapsed <= limit + 0.5, `${seed} F${floor}: elapsed ${done.elapsed} vs ${limit}`);
        assert.ok(done.kills >= 0 && Number.isInteger(done.kills), `${seed} F${floor}: kills ${done.kills}`);
        for (const unit of done.units) {
          assert.ok(Number.isFinite(unit.hp) && unit.hp >= 0 && unit.hp <= unit.maxHp + 1e-9, `${seed} F${floor}: unit ${unit.id} hp`);
          assert.ok(Number.isFinite(unit.x) && Number.isFinite(unit.y), `${seed} F${floor}: unit ${unit.id} position`);
        }
        const debrief = after.debrief;
        assert.ok(debrief, `${seed} F${floor}: missing debrief`);
        assert.equal(debrief.floor, floor, `${seed} F${floor}: debrief floor`);
        assert.equal(debrief.victory, done.status === "victory" || done.status === "extract");
        assert.equal(debrief.extracted, done.status === "extract");
        assert.ok(Number.isFinite(debrief.gold) && debrief.gold >= 0, `${seed} F${floor}: debrief gold`);
        assert.ok(Number.isFinite(debrief.renown) && debrief.renown >= 0, `${seed} F${floor}: debrief renown`);
        assert.ok(Array.isArray(debrief.highlights) && Array.isArray(debrief.deaths) && Array.isArray(debrief.injuries));
        assert.equal(after.screen, "debrief");
        assert.equal(after.gold >= state.gold, true, `${seed} F${floor}: gold decreased after battle`);
        assertInvariants(after, `${seed} F${floor} resolved`);
        fights += 1;
      }
    }
    assert.equal(fights, 60);
    assert.ok(statuses.size >= 1);
  });
});

// ---------------------------------------------------------------------------
// (d) offline catch-up fuzz
// ---------------------------------------------------------------------------

describe("(d) offline catch-up fuzz", () => {
  it("caps catch-up at 9 shifts and stays coherent for 0..72h gaps", () => {
    const rng = lcg(hashSeed("FUZZ-OFFLINE"));
    const base = createNewGame("standard", "OFFLINE-FUZZ");
    // Mix decent treasuries with near-empty ones so starvation stops are fuzzed too.
    for (let i = 0; i < 60; i++) {
      const gapHours = i < 6 ? [0, 72, 24, 8 / 3, 16, 1][i]! : rng.range(0, 72);
      const gold = i % 3 === 0 ? rng.int(20) : rng.pick([1_000, 10_000, 100_000, 5_000 + rng.int(50_000)]);
      const state: GameSnapshot = {
        ...base,
        gold,
        lastSeen: T0 - gapHours * HOUR,
      };
      let next: GameSnapshot | undefined;
      assert.doesNotThrow(() => {
        next = catchUp(state, T0);
      }, `offline gap ${gapHours}h threw`);
      assert.ok(next);
      assertInvariants(next, `offline gap ${gapHours}h`);
      assert.equal(next.lastSeen, T0, `offline gap ${gapHours}h: lastSeen not moved`);
      assert.ok(next.gold >= 0 && next.gold <= state.gold, `offline gap ${gapHours}h: gold ${next.gold}`);
      const advancedHours = (next.day - state.day) * 24 + (next.hour - state.hour);
      assert.ok(advancedHours >= 0, `offline gap ${gapHours}h: clock went backwards (${advancedHours}h)`);
      assert.ok(advancedHours <= 72, `offline gap ${gapHours}h: clock advanced ${advancedHours}h > 72h cap`);
      assert.ok(advancedHours % 8 === 0, `offline gap ${gapHours}h: clock advanced ${advancedHours}h (not whole shifts)`);
      assert.ok(advancedHours / 8 <= 9, `offline gap ${gapHours}h: ${advancedHours / 8} shifts > 9 cap`);
      assert.ok(Array.isArray(next.log) && next.log.length > 0, `offline gap ${gapHours}h: missing log`);
      assert.ok(next.heroes.every((hero) => hero.alive), `offline gap ${gapHours}h: offline killed a hero`);
    }

    // Future / corrupt lastSeen timestamps never throw or rewind the clock.
    for (const lastSeen of [T0 + 10 * HOUR, 0, -1, NaN, Infinity]) {
      let next: GameSnapshot | undefined;
      assert.doesNotThrow(() => {
        next = catchUp({ ...base, lastSeen } as GameSnapshot, T0);
      }, `offline lastSeen ${String(lastSeen)} threw`);
      assert.ok(next);
      assertFiniteDeep(next, `offline lastSeen ${String(lastSeen)}`);
      assert.equal(next.day, base.day);
      assert.equal(next.hour, base.hour);
      assert.equal(next.lastSeen, T0);
    }
  });
});
