import { describe, it } from "node:test";
import assert from "node:assert/strict";
import { PROMO_STONE_COST, SUMMON_COST, starCap } from "@/game/balance";
import { advanceShift, assignStation, fuseStones } from "@/game/sim/citadel";
import { startCombat } from "@/game/sim/combat";
import { enshrine } from "@/game/sim/memorial";
import { createNewGame } from "@/game/sim/newGame";
import { pullBanner } from "@/game/sim/gacha";
import { beginPromotion, tickPromotion } from "@/game/sim/promotion";
import { commitSynthesis } from "@/game/sim/synthesis";
import { leaveDebrief, livingCount, runCombat } from "./helpers";
import type { GameSnapshot, Hero } from "@/game/types";

function rosterInvariants(state: GameSnapshot): void {
  const ids = state.heroes.map((hero) => hero.id);
  assert.equal(new Set(ids).size, ids.length, "hero ids must be unique");
  const relicOwners = state.relics.map((relic) => relic.heroId);
  assert.equal(new Set(relicOwners).size, relicOwners.length, "one relic per fallen hero");
  for (const hero of state.heroes) {
    assert.ok(hero.star >= 1 && hero.star <= 7, `${hero.id} star ${hero.star}`);
    assert.ok(hero.level >= 1 && hero.level <= 99, `${hero.id} level ${hero.level}`);
    assert.ok(hero.loyalty >= 0 && hero.loyalty <= 100, `${hero.id} loyalty ${hero.loyalty}`);
    assert.ok(hero.stress >= 0 && hero.stress <= 100, `${hero.id} stress ${hero.stress}`);
    assert.ok(hero.composure >= 0 && hero.composure <= 100, `${hero.id} composure ${hero.composure}`);
    assert.ok(hero.sanity >= 0 && hero.sanity <= 100, `${hero.id} sanity ${hero.sanity}`);
    assert.ok(hero.originMemory >= 0 && hero.originMemory <= 1, `${hero.id} originMemory ${hero.originMemory}`);
    assert.ok(hero.injuries.length <= 3, `${hero.id} has ${hero.injuries.length} injuries`);
    assert.ok(hero.weaponDurability >= 0 && hero.weaponDurability <= 100, `${hero.id} durability`);
    if (!hero.alive) {
      assert.ok(
        state.relics.some((relic) => relic.heroId === hero.id),
        `fallen hero ${hero.id} has no relic`,
      );
    }
  }
  assert.ok(Number.isFinite(state.gold) && state.gold >= 0, `gold ${state.gold}`);
  assert.ok(Number.isFinite(state.gems) && state.gems >= 0, `gems ${state.gems}`);
  assert.ok(state.stones >= 0);
  assert.ok(state.lobbyStress >= 0 && state.lobbyStress <= 100, `lobby stress ${state.lobbyStress}`);
  assert.ok(state.highestFloor >= 0 && state.highestFloor <= 100, `highestFloor ${state.highestFloor}`);
  assert.ok(state.selectedFloor >= 1 && state.selectedFloor <= 100, `selectedFloor ${state.selectedFloor}`);
  assert.ok(livingCount(state) <= state.housingCap, `living ${livingCount(state)} > cap ${state.housingCap}`);
  assert.ok(Array.isArray(state.log) && state.log.length > 0);
  assert.ok(state.log.every((line) => line.text.length > 0));
}

function deploy(state: GameSnapshot, floor: number): GameSnapshot {
  return startCombat({
    ...state,
    screen: "citadel",
    overlay: null,
    debrief: null,
    combat: null,
    selectedFloor: floor,
  });
}

function fight(state: GameSnapshot): { state: GameSnapshot; status: string; elapsed: number } {
  const limit = state.combat?.timeLeft ?? 180;
  const outcome = runCombat(state, { hz: 60, maxSeconds: limit + 5 });
  const combat = outcome.state.combat;
  assert.ok(combat);
  assert.equal(outcome.ended, true, "fight did not resolve before the safety cap");
  return { state: outcome.state, status: combat.status, elapsed: combat.elapsed };
}

function ensureRoster(state: GameSnapshot, min: number): GameSnapshot {
  let next = state;
  for (let i = 0; i < 60 && livingCount(next) < Math.min(min, next.housingCap); i++) {
    if (next.gold >= SUMMON_COST.normal) {
      const pulled = pullBanner({ ...next, screen: "citadel" }, "normal", false);
      assert.equal(pulled.result.ok, true, pulled.result.reason ?? "summon failed");
      next = pulled.state;
    } else if (next.gold >= 300 && next.gold >= 800) {
      next = fuseStones(next);
    } else {
      next = advanceShift(next);
    }
  }
  return next;
}

function pickCandidate(state: GameSnapshot): Hero | undefined {
  return [...state.heroes]
    .filter((hero) => hero.alive && hero.star < 6 && state.stones >= (PROMO_STONE_COST[hero.star] ?? 1))
    .sort((a, b) => a.star - b.star || b.level - a.level)[0];
}

function trainToCap(state: GameSnapshot): { state: GameSnapshot; candidate: Hero } {
  let next = state;
  let candidate = pickCandidate(next);
  assert.ok(candidate, "expected a promotion candidate with enough stones");
  if (candidate.level < starCap(candidate.star)) {
    next = assignStation(next, candidate.id, "training");
    for (let i = 0; i < 260; i++) {
      const current = next.heroes.find((hero) => hero.id === candidate!.id);
      assert.ok(current?.alive);
      if (current.level >= starCap(current.star)) break;
      next = advanceShift(next);
      rosterInvariants(next);
    }
  }
  candidate = next.heroes.find((hero) => hero.id === candidate!.id)!;
  assert.ok(candidate.level >= starCap(candidate.star), `candidate reached level ${candidate.level} < ${starCap(candidate.star)}`);
  return { state: next, candidate };
}

function runPromotion(state: GameSnapshot): { state: GameSnapshot; success: boolean } {
  let next = state;
  let candidate = pickCandidate(next);
  if (!candidate) {
    for (let i = 0; i < 30 && !candidate && next.gold >= 300; i++) {
      next = fuseStones(next);
      candidate = pickCandidate(next);
    }
  }
  assert.ok(candidate, "expected a promotion candidate");
  const trained = trainToCap(next);
  next = trained.state;
  candidate = trained.candidate;
  const cost = PROMO_STONE_COST[candidate.star] ?? 1;
  const stonesBefore = next.stones;
  const started = beginPromotion(next, candidate.id);
  assert.equal(started.result.ok, true, started.result.reason);
  assert.equal(started.state.stones, stonesBefore - cost);
  assert.equal(started.state.overlay, "promotion");
  assert.ok(started.state.promo);
  next = started.state;
  for (let i = 0; i < 80 && next.promo && !next.promo.resolved; i++) {
    next = tickPromotion(next, 0.25);
  }
  const promo = next.promo!;
  assert.equal(promo.resolved, true);
  assert.ok(promo.logs.length > 1);
  const after = next.heroes.find((hero) => hero.id === candidate!.id)!;
  if (promo.success) {
    assert.equal(promo.success, true);
    assert.equal(after.alive, true);
    assert.equal(after.star, candidate.star + 1);
    assert.equal(after.engravingAwake, true);
    assert.ok(after.originMemory >= candidate.originMemory);
    assert.equal(next.log.at(-1)?.tone, "good");
  } else {
    assert.equal(after.alive, false);
    assert.ok(next.relics.some((relic) => relic.heroId === candidate!.id && relic.killer === "Promotion Trial"));
    assert.equal(next.log.at(-1)?.tone, "bad");
  }
  rosterInvariants(next);
  // Mirrors store.closeOverlay clearing a resolved trial.
  next = { ...next, overlay: null, promo: null };
  return { state: next, success: promo.success };
}

function runSynthesis(state: GameSnapshot): GameSnapshot {
  let next = ensureRoster(state, 2);
  const living = next.heroes.filter((hero) => hero.alive);
  assert.ok(living.length >= 2, `need at least two living heroes for synthesis, have ${living.length}`);
  const host = living[0]!;
  const fodder = living[1]!;
  next = { ...next, synthHostId: host.id, synthFodderIds: [fodder.id], screen: "citadel", overlay: "synthesis" };
  const beforeStress = next.lobbyStress;
  const beforeRelics = next.relics.length;
  const beforeLiving = livingCount(next);
  const outcome = commitSynthesis(next);
  assert.equal(outcome.result.ok, true, outcome.result.reason);
  next = outcome.state;
  const hostAfter = next.heroes.find((hero) => hero.id === host.id)!;
  const fodderAfter = next.heroes.find((hero) => hero.id === fodder.id)!;
  assert.equal(hostAfter.alive, true);
  assert.equal(fodderAfter.alive, false);
  assert.ok(hostAfter.strength >= host.strength + fodder.strength * 0.45 - 1e-9);
  assert.ok(hostAfter.sanity <= host.sanity);
  assert.ok(next.lobbyStress >= beforeStress);
  assert.equal(next.relics.length, beforeRelics + 1);
  assert.ok(next.relics.some((relic) => relic.heroId === fodder.id && relic.killer === "Synthesis"));
  assert.equal(livingCount(next), beforeLiving - 1);
  assert.deepEqual(next.synthFodderIds, []);
  return next;
}

describe("end-to-end Prototype 0.1 headless loop", () => {
  it("runs new game -> levy -> shifts -> F1 -> F2 -> F3 -> debrief -> enshrine -> promotion -> synthesis", () => {
    let state = createNewGame("standard", "PROTOTYPE-01");
    assert.equal(state.dimensions.length, 48);
    assert.equal(livingCount(state), 5);
    assert.equal(state.screen, "citadel");
    assert.equal(state.highestFloor, 0);
    rosterInvariants(state);

    // Training shifts before the expedition.
    const trainee = state.heroes[0]!;
    state = assignStation(state, trainee.id, "training");
    const goldAtStart = state.gold;
    for (let i = 0; i < 2; i++) {
      state = advanceShift(state);
      rosterInvariants(state);
    }
    assert.equal(state.day, 1);
    assert.equal(state.hour, 22);
    assert.equal(state.gold, goldAtStart - 2 * 110);
    assert.ok((state.heroes.find((hero) => hero.id === trainee.id)?.xp ?? 0) > 0);

    // Floor 1.
    let goldBefore = state.gold;
    state = deploy(state, 1);
    assert.equal(state.combat?.status, "live");
    const f1 = fight(state);
    state = f1.state;
    assert.equal(f1.status, "victory", `F1 ${f1.status} at ${f1.elapsed.toFixed(1)}s`);
    assert.equal(state.screen, "debrief");
    assert.equal(state.debrief?.floor, 1);
    assert.equal(state.debrief?.victory, true);
    assert.equal(state.highestFloor, 1);
    assert.ok(state.gold > goldBefore);
    assert.equal(state.gold - goldBefore, state.debrief?.gold);
    rosterInvariants(state);
    state = leaveDebrief(state);
    assert.equal(state.screen, "citadel");
    assert.equal(state.combat, null);
    assert.equal(state.debrief, null);

    // Floor 2.
    goldBefore = state.gold;
    state = deploy(state, 2);
    const f2 = fight(state);
    state = f2.state;
    assert.equal(f2.status, "victory", `F2 ${f2.status} at ${f2.elapsed.toFixed(1)}s`);
    assert.equal(state.debrief?.floor, 2);
    assert.equal(state.highestFloor, 2);
    assert.ok(state.gold > goldBefore);
    rosterInvariants(state);
    state = leaveDebrief(state);

    // Floor 3 boss.
    goldBefore = state.gold;
    state = deploy(state, 3);
    assert.equal(state.combat?.bossName, "Hobgoblin Chieftain");
    const f3 = fight(state);
    state = f3.state;
    assert.ok(["victory", "defeat"].includes(f3.status), `F3 ${f3.status}`);
    assert.equal(state.screen, "debrief");
    assert.equal(state.debrief?.floor, 3);
    if (f3.status === "victory") {
      assert.equal(state.highestFloor, 3);
      assert.ok(state.gold > goldBefore);
      assert.equal(state.debrief?.victory, true);
    } else {
      assert.equal(state.highestFloor, 2);
      assert.equal(state.debrief?.victory, false);
    }
    rosterInvariants(state);
    state = leaveDebrief(state);

    // Enshrine any fallen relic.
    const relic = state.relics.find((entry) => !entry.enshrined);
    if (relic) {
      const stressBefore = state.lobbyStress;
      state = enshrine(state, relic.id);
      assert.equal(state.relics.find((entry) => entry.id === relic.id)?.enshrined, true);
      assert.ok(state.lobbyStress <= stressBefore);
      const again = enshrine(state, relic.id);
      assert.equal(again.notice, "Already enshrined.");
      assert.deepEqual(again.relics, state.relics);
      rosterInvariants(state);
    }

    // Promotion trial.
    const promotion = runPromotion(state);
    state = promotion.state;
    rosterInvariants(state);

    // Synthesis.
    state = runSynthesis(state);
    rosterInvariants(state);
    assert.ok(state.relics.length >= 1);
    assert.ok(state.heroes.some((hero) => hero.alive));
  });

  it("completes the citadel loop (shifts -> promotion -> synthesis) independently of combat luck", () => {
    let state = createNewGame("standard", "CITADEL-LOOP");
    state = assignStation(state, state.heroes[0]!.id, "training");
    for (let i = 0; i < 2; i++) state = advanceShift(state);
    rosterInvariants(state);
    const promotion = runPromotion(state);
    state = promotion.state;
    rosterInvariants(state);
    state = runSynthesis(state);
    rosterInvariants(state);
    assert.ok(state.log.some((line) => line.tone === "bad"));
  });
});
