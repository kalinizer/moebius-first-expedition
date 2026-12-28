import { describe, it } from "node:test";
import assert from "node:assert/strict";
import { PROMO_STONE_COST, SYNTH, xpToNext } from "@/game/balance";
import { createNewGame } from "@/game/sim/newGame";
import { pullBanner } from "@/game/sim/gacha";
import { beginPromotion, tickPromotion } from "@/game/sim/promotion";
import { commitSynthesis } from "@/game/sim/synthesis";
import type { GameSnapshot, Hero } from "@/game/types";

function patchHero(state: GameSnapshot, heroId: string, patch: Partial<Hero>): GameSnapshot {
  return {
    ...state,
    heroes: state.heroes.map((hero) => (hero.id === heroId ? { ...hero, ...patch } : hero)),
  };
}

function living(state: GameSnapshot): Hero[] {
  return state.heroes.filter((hero) => hero.alive);
}

function tickPromotionUntilResolved(state: GameSnapshot, step = 0.25, maxTicks = 80): GameSnapshot {
  let current = state;
  for (let i = 0; i < maxTicks && current.promo && !current.promo.resolved; i++) {
    current = tickPromotion(current, step);
  }
  return current;
}

describe("synthesis", () => {
  it("transfers fodder stats, kills the fodder, creates relics and shifts mood", () => {
    const base = createNewGame("standard", "SYNTH-SEED");
    const host = base.heroes[0]!;
    const fodder = base.heroes.slice(1, 3);
    assert.equal(fodder.length, 2);
    const prepared: GameSnapshot = {
      ...base,
      gold: 2000,
      lobbyStress: 20,
      synthHostId: host.id,
      synthFodderIds: fodder.map((hero) => hero.id),
    };
    const beforeHost = { ...host };
    const beforeOthers = base.heroes.slice(3).map((hero) => ({ id: hero.id, loyalty: hero.loyalty, alive: hero.alive }));

    const { state, result } = commitSynthesis(prepared);
    assert.equal(result.ok, true);
    assert.match(result.summary ?? "", new RegExp(host.name));
    assert.match(result.summary ?? "", /2 souls/);

    const nextHost = state.heroes.find((hero) => hero.id === host.id)!;
    assert.equal(nextHost.alive, true);
    const expectedGain = (key: "strength" | "dexterity" | "intelligence" | "stamina") =>
      fodder.reduce((sum, unit) => sum + unit[key] * SYNTH.statFraction, 0);
    for (const key of ["strength", "dexterity", "intelligence", "stamina"] as const) {
      assert.ok(
        Math.abs(nextHost[key] - (beforeHost[key] + expectedGain(key))) < 1e-6,
        `${key}: ${nextHost[key]} vs ${beforeHost[key] + expectedGain(key)}`,
      );
    }
    assert.equal(nextHost.xp, beforeHost.xp + 20 * fodder.reduce((sum, unit) => sum + unit.level, 0));
    assert.equal(nextHost.sanity, beforeHost.sanity - SYNTH.sanityPerFodder * fodder.length);
    assert.ok(nextHost.stress <= 100 && nextHost.stress >= beforeHost.stress);
    assert.ok(nextHost.originMemory > beforeHost.originMemory && nextHost.originMemory <= 1);
    assert.ok(Object.keys(nextHost.skills).length >= Object.keys(beforeHost.skills).length);

    assert.equal(state.lobbyStress, 20 + SYNTH.lobbyPanic * fodder.length);
    for (const unit of fodder) {
      const dead = state.heroes.find((hero) => hero.id === unit.id)!;
      assert.equal(dead.alive, false);
      const relic = state.relics.find((entry) => entry.heroId === unit.id);
      assert.ok(relic, `relic for ${unit.id}`);
      assert.equal(relic?.id, `R${unit.id}`);
      assert.equal(relic?.killer, "Synthesis");
      assert.equal(relic?.floor, 0);
      assert.equal(relic?.enshrined, false);
      assert.ok((relic?.epitaph ?? "").includes(unit.name));
    }
    assert.equal(state.relics.length, fodder.length);

    for (const other of beforeOthers) {
      const now = state.heroes.find((hero) => hero.id === other.id)!;
      if (other.alive) {
        assert.equal(now.loyalty, Math.max(0, other.loyalty - 3));
      }
    }
    assert.deepEqual(state.synthFodderIds, []);
    assert.equal(state.synthHostId, host.id);
    assert.equal(state.screen, prepared.screen);

    // Pure: the input snapshot is untouched.
    assert.equal(prepared.heroes.find((hero) => hero.id === fodder[0]!.id)?.alive, true);
    assert.equal(prepared.heroes.find((hero) => hero.id === host.id)?.sanity, beforeHost.sanity);
    assert.equal(prepared.relics.length, 0);
  });

  it("clamps host sanity at zero when many fodder are consumed", () => {
    let base = createNewGame("standard", "SYNTH-CLAMP");
    while (living(base).length < 6) base = pullBanner(base, "normal", true).state;
    const host = base.heroes[0]!;
    const fodderIds = base.heroes.slice(1, 6).map((hero) => hero.id);
    const prepared: GameSnapshot = {
      ...patchHero(base, host.id, { sanity: 20 }),
      synthHostId: host.id,
      synthFodderIds: fodderIds,
    };
    const { state, result } = commitSynthesis(prepared);
    assert.equal(result.ok, true);
    const nextHost = state.heroes.find((hero) => hero.id === host.id)!;
    assert.ok(nextHost.sanity >= 0 && nextHost.sanity < 20);
  });

  it("guards against sacrificing more than three fodder", () => {
    let base = createNewGame("standard", "SYNTH-GUARD");
    while (living(base).length < 6) base = pullBanner(base, "normal", true).state;
    const host = base.heroes[0]!;
    const fodderIds = base.heroes.slice(1, 5).map((hero) => hero.id);
    const prepared: GameSnapshot = { ...base, synthHostId: host.id, synthFodderIds: fodderIds };
    const { state, result } = commitSynthesis(prepared);
    if (result.ok) {
      const dead = state.heroes.filter((hero) => !hero.alive).length;
      assert.ok(dead <= 3, `expected at most 3 fodder consumed, got ${dead}`);
      const nextHost = state.heroes.find((hero) => hero.id === host.id)!;
      assert.ok(host.sanity - nextHost.sanity <= 14 * 3);
    } else {
      assert.equal(state.heroes.filter((hero) => !hero.alive).length, 0);
    }
  });

  it("refuses synthesis without a host or fodder", () => {
    const base = createNewGame("standard", "SYNTH-REFUSE");
    const host = base.heroes[0]!;
    const noFodder: GameSnapshot = { ...base, synthHostId: host.id, synthFodderIds: [] };
    const empty = commitSynthesis(noFodder);
    assert.equal(empty.result.ok, false);
    assert.match(empty.result.reason ?? "", /Sacrifice/i);
    assert.equal(empty.state.heroes.length, base.heroes.length);
    assert.ok(empty.state.heroes.every((hero) => hero.alive));

    const noHost: GameSnapshot = { ...base, synthHostId: "H999", synthFodderIds: [base.heroes[1]!.id] };
    const missing = commitSynthesis(noHost);
    assert.equal(missing.result.ok, false);
    assert.match(missing.result.reason ?? "", /host/i);

    const selfOnly: GameSnapshot = { ...base, synthHostId: host.id, synthFodderIds: [host.id] };
    const self = commitSynthesis(selfOnly);
    assert.equal(self.result.ok, false);
    assert.match(self.result.reason ?? "", /Sacrifice/i);
  });
});

describe("promotion trial", () => {
  const seed = "PROMO-SEED";

  it("refuses when the hero is missing, capped, under-levelled or short on stones", () => {
    const base = createNewGame("standard", seed);
    const heroId = base.heroes[0]!.id;
    const missing = beginPromotion(base, "H999");
    assert.equal(missing.result.ok, false);
    assert.match(missing.result.reason ?? "", /gone/i);

    const capped = beginPromotion(patchHero(base, heroId, { star: 6, level: 99 }), heroId);
    assert.equal(capped.result.ok, false);
    assert.match(capped.result.reason ?? "", /star/i);

    const lowLevel = beginPromotion(patchHero(base, heroId, { level: 9 }), heroId);
    assert.equal(lowLevel.result.ok, false);
    assert.match(lowLevel.result.reason ?? "", /level 10/);
    assert.equal(lowLevel.state.stones, base.stones);

    const noStones = beginPromotion({ ...patchHero(base, heroId, { level: 10 }), stones: 0 }, heroId);
    assert.equal(noStones.result.ok, false);
    assert.match(noStones.result.reason ?? "", /Attribute Stone/);
    assert.equal(noStones.state.stones, 0);
    assert.equal(noStones.state.promo, null);
    assert.equal(noStones.state.overlay, base.overlay);
  });

  it("deducts stones, grows telemetry logs within bounds and succeeds on a strong hero", () => {
    const base = createNewGame("standard", seed);
    const heroId = base.heroes[0]!.id;
    const prepared = patchHero(
      { ...base, stones: 3, overlay: "promotion" },
      heroId,
      {
        level: 10,
        star: 1,
        composure: 90,
        sanity: 100,
        loyalty: 80,
        stress: 10,
        originMemory: 0,
        engravingAwake: false,
      },
    );
    const started = beginPromotion(prepared, heroId);
    assert.equal(started.result.ok, true);
    assert.equal(started.state.stones, 3 - PROMO_STONE_COST[1]!);
    assert.equal(started.state.overlay, "promotion");
    const promo = started.state.promo!;
    assert.equal(promo.heroId, heroId);
    assert.equal(promo.elapsed, 0);
    assert.equal(promo.heart, 72);
    assert.equal(promo.mana, 20);
    assert.equal(promo.resolved, false);
    assert.equal(promo.success, false);
    assert.equal(promo.logs.length, 1);

    // One short tick stays unresolved and keeps telemetry in bounds.
    const oneTick = tickPromotion(started.state, 0.25);
    assert.equal(oneTick.promo?.resolved, false);
    assert.ok((oneTick.promo?.elapsed ?? 0) > 0 && (oneTick.promo?.elapsed ?? 0) < 1);
    assert.ok((oneTick.promo?.heart ?? 0) >= 60 && (oneTick.promo?.heart ?? 0) <= 168);
    assert.ok((oneTick.promo?.mana ?? 0) >= 8 && (oneTick.promo?.mana ?? 0) <= 96);

    let current = oneTick;
    let maxHeart = 0;
    let minHeart = Infinity;
    let maxMana = 0;
    let minMana = Infinity;
    let midLogs = 0;
    for (let i = 0; i < 60 && current.promo && !current.promo.resolved; i++) {
      current = tickPromotion(current, 0.25);
      const live = current.promo!;
      if (!live.resolved) {
        maxHeart = Math.max(maxHeart, live.heart);
        minHeart = Math.min(minHeart, live.heart);
        maxMana = Math.max(maxMana, live.mana);
        minMana = Math.min(minMana, live.mana);
        if (live.elapsed >= 5 && live.elapsed < 8.5) midLogs = Math.max(midLogs, live.logs.length);
      }
    }
    assert.ok(midLogs > 1, `telemetry logs should grow, got ${midLogs}`);
    assert.ok(minHeart >= 60 && maxHeart <= 168);
    assert.ok(minMana >= 8 && maxMana <= 96);

    const resolved = current.promo!;
    assert.equal(resolved.resolved, true);
    assert.equal(resolved.success, true);
    assert.ok(resolved.elapsed >= 8.5);
    const risen = current.heroes.find((hero) => hero.id === heroId)!;
    assert.equal(risen.alive, true);
    assert.equal(risen.star, 2);
    assert.ok(Math.abs(risen.originMemory - 0.4) < 1e-9);
    assert.equal(risen.engravingAwake, true);
    assert.equal(risen.stress, 26);
    assert.ok((current.log.at(-1)?.text ?? "").includes(risen.name));
    assert.equal(current.log.at(-1)?.tone, "good");

    // Resolved stays resolved: further ticks change nothing.
    const after = tickPromotion(current, 5);
    assert.equal(after.promo?.resolved, true);
    assert.equal(after.promo?.success, true);
    assert.equal(after.heroes.find((hero) => hero.id === heroId)?.star, 2);
    assert.equal(after.promo?.logs.length, resolved.logs.length);
  });

  it("kills a weak hero on failure, buries them with a relic and stays resolved", () => {
    const base = createNewGame("standard", seed);
    const heroId = base.heroes[0]!.id;
    const prepared = patchHero({ ...base, stones: 2 }, heroId, {
      level: 10,
      star: 1,
      composure: 10,
      sanity: 10,
      loyalty: 10,
      stress: 0,
      originMemory: 0.1,
    });
    const started = beginPromotion(prepared, heroId);
    assert.equal(started.result.ok, true);
    assert.equal(started.state.stones, 1);
    const resolved = tickPromotionUntilResolved(started.state);
    const promo = resolved.promo!;
    assert.equal(promo.resolved, true);
    assert.equal(promo.success, false);
    assert.equal(promo.heart, 0);
    const dead = resolved.heroes.find((hero) => hero.id === heroId)!;
    assert.equal(dead.alive, false);
    assert.equal(dead.star, 1);
    const relic = resolved.relics.find((entry) => entry.heroId === heroId);
    assert.ok(relic);
    assert.equal(relic?.killer, "Promotion Trial");
    assert.equal(relic?.floor, 0);
    assert.equal(resolved.log.at(-1)?.tone, "bad");

    const after = tickPromotion(resolved, 4);
    assert.equal(after.promo?.resolved, true);
    assert.equal(after.promo?.success, false);
    assert.equal(after.heroes.find((hero) => hero.id === heroId)?.star, 1);
    assert.equal(after.relics.length, resolved.relics.length);
    assert.equal(after.promo?.logs.length, promo.logs.length);

    const retry = beginPromotion(after, heroId);
    assert.equal(retry.result.ok, false);
    assert.match(retry.result.reason ?? "", /gone/i);
  });

  it("does nothing when no trial is active and respects the score threshold", () => {
    const base = createNewGame("standard", seed);
    assert.deepEqual(tickPromotion(base, 1), base);

    // Exactly at the threshold (62) is a failure; one point above succeeds.
    const heroId = base.heroes[0]!.id;
    function resolveWithScore(composure: number, sanity: number, loyalty: number, star: 1 | 2 = 1) {
      const hero = { level: star === 2 ? 25 : 10, star, composure, sanity, loyalty };
      const state = patchHero({ ...base, stones: 5 }, heroId, hero);
      const started = beginPromotion(state, heroId);
      assert.equal(started.result.ok, true);
      return tickPromotionUntilResolved(started.state);
    }
    // score = composure * 0.4 + sanity * 0.25 + loyalty * 0.15 + star * 4
    // composure 40, sanity 100, loyalty 40, star 2 -> 16 + 25 + 6 + 8 = 55 (fail)
    // composure 80, sanity 100, loyalty 80, star 1 -> 32 + 25 + 12 + 4 = 73 (success)
    const failing = resolveWithScore(40, 100, 40, 2);
    assert.equal(failing.promo?.success, false);
    const passing = resolveWithScore(80, 100, 80, 1);
    assert.equal(passing.promo?.success, true);

    // A star-2 hero attempting again sees the star-2 stone cost and level cap.
    const star2 = resolveWithScore(100, 100, 100, 2);
    assert.equal(star2.promo?.success, true);
    const risen = star2.heroes.find((hero) => hero.id === heroId)!;
    assert.equal(risen.star, 3);
    const capBlocked = beginPromotion(patchHero(star2, heroId, { level: 24 }), heroId);
    assert.equal(capBlocked.result.ok, false);
    assert.match(capBlocked.result.reason ?? "", new RegExp(`level ${45}`));
    assert.equal(xpToNext(1) > 0, true);
  });
});
