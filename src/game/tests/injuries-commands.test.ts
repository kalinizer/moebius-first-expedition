import { describe, it } from "node:test";
import assert from "node:assert/strict";
import { CE } from "@/game/balance";
import { withArrow, withEvacuate, withRally, withSlow } from "@/game/sim/commands";
import { rollInjury, treatOne } from "@/game/sim/injuries";
import { combatStateFor, fixedRng, runCombat } from "./helpers";
import type { CombatUnit, GameSnapshot, Hero } from "@/game/types";

function heroUnit(state: GameSnapshot, index = 0): CombatUnit {
  const units = state.combat?.units.filter((unit) => unit.side === "hero" && unit.heroId) ?? [];
  const unit = units[index];
  assert.ok(unit, `hero unit ${index} exists`);
  return unit;
}

function patchUnit(
  state: GameSnapshot,
  match: (unit: CombatUnit) => boolean,
  patch: Partial<CombatUnit>,
): GameSnapshot {
  const combat = state.combat!;
  return {
    ...state,
    notice: null,
    combat: {
      ...combat,
      units: combat.units.map((unit) => (match(unit) ? { ...unit, ...patch } : unit)),
    },
  };
}

function arrowState(seed = "CMD-SEED"): GameSnapshot {
  const state = combatStateFor(seed, 1, "standard");
  const combat = state.combat!;
  return {
    ...state,
    notice: null,
    combat: {
      ...combat,
      ce: 100,
      slowMo: false,
      units: combat.units.map((unit) =>
        unit.side === "hero" ? { ...unit, refusal: null, order: null, stress: 10, composure: 60, loyalty: 60 } : unit,
      ),
    },
  };
}

describe("earned injuries", () => {
  const base = combatStateFor("INJURY-SEED", 1, "standard").heroes[0]!;

  it("only rolls a light injury when the RNG says so", () => {
    const clean = rollInjury(fixedRng(false), base, false);
    assert.equal(clean.injuries.length, 0);
    assert.equal(clean.stress, base.stress);

    const hurt = rollInjury(fixedRng(true), base, false);
    assert.equal(hurt.injuries.length, 1);
    assert.equal(hurt.injuries[0], "Fractured Rib");
    assert.equal(hurt.stress, Math.min(100, base.stress + 10));
    assert.equal(base.injuries.length, 0, "input hero is not mutated");
  });

  it("always applies a heavy injury and stress", () => {
    const hurt = rollInjury(fixedRng(false), base, true);
    assert.equal(hurt.injuries.length, 1);
    assert.equal(hurt.stress, Math.min(100, base.stress + 18));
  });

  it("caps injuries at three but still adds stress", () => {
    const wounded: Hero = { ...base, injuries: ["Fractured Rib", "Concussion", "Mana Burn"], stress: 20 };
    const heavy = rollInjury(fixedRng(true), wounded, true);
    assert.equal(heavy.injuries.length, 3);
    assert.equal(heavy.stress, 38);
    const light = rollInjury(fixedRng(true), wounded, false);
    assert.equal(light.injuries.length, 3);
    assert.equal(light.stress, 30);
  });

  it("treatOne removes one injury and eases stress while lifting loyalty", () => {
    const wounded: Hero = { ...base, injuries: ["Fractured Rib", "Concussion"], stress: 50, loyalty: 50 };
    const treated = treatOne(wounded);
    assert.deepEqual(treated.injuries, ["Fractured Rib"]);
    assert.equal(treated.stress, 36);
    assert.equal(treated.loyalty, 52);
    assert.deepEqual(wounded.injuries, ["Fractured Rib", "Concussion"]);
    assert.equal(wounded.stress, 50);

    const calm = treatOne({ ...base, injuries: [], stress: 5, loyalty: 99 });
    assert.equal(calm.stress, 0);
    assert.equal(calm.loyalty, 100);
  });

  it("does not injure heroes who end a victory above 70% HP", () => {
    const state = combatStateFor("CLEAN-WIN", 1, "standard");
    const before = new Map(state.heroes.map((hero) => [hero.id, hero.injuries.length]));
    const outcome = runCombat(state, { hz: 60 });
    assert.equal(outcome.state.combat?.status, "victory");
    const debrief = outcome.state.debrief;
    assert.ok(debrief);
    const units = outcome.state.combat?.units ?? [];
    for (const unit of units) {
      if (unit.side !== "hero" || !unit.heroId) continue;
      const ratio = unit.hp / unit.maxHp;
      if (ratio >= 0.7) {
        const hero = outcome.state.heroes.find((entry) => entry.id === unit.heroId)!;
        assert.equal(hero.injuries.length, before.get(hero.id), `${hero.name} at ${(ratio * 100).toFixed(0)}% HP was injured`);
      }
    }
  });
});

describe("command energy and order refusals", () => {
  it("withSlow costs 5 CE to start, toggles freely off and refuses when broke", () => {
    const base = arrowState();
    const on = withSlow(base, true);
    assert.equal(on.combat?.slowMo, true);
    assert.equal(on.combat?.ce, 100 - CE.slowmoStart);
    assert.ok(on.combat?.log.length && on.combat.log.length > base.combat!.log.length);
    assert.equal(on.combat?.log.at(-1)?.includes("slow-mo"), true);

    const same = withSlow(on, true);
    assert.equal(same.combat?.ce, on.combat?.ce);
    const off = withSlow(on, false);
    assert.equal(off.combat?.slowMo, false);
    assert.equal(off.combat?.ce, on.combat?.ce);

    const broke = { ...base, notice: null, combat: { ...base.combat!, ce: CE.slowmoStart - 1 } };
    const denied = withSlow(broke, true);
    assert.equal(denied.combat?.slowMo, false);
    assert.equal(denied.combat?.ce, CE.slowmoStart - 1);
    assert.equal(denied.notice, "Not enough Command Energy.");

    const noCombat: GameSnapshot = { ...base, combat: null };
    assert.deepEqual(withSlow(noCombat, true), noCombat);
    const finished: GameSnapshot = { ...base, combat: { ...base.combat!, status: "victory" } };
    assert.deepEqual(withSlow(finished, true), finished);
  });

  it("withArrow costs 25 CE and assigns an order to an obedient hero", () => {
    const base = arrowState();
    const unit = heroUnit(base, 0);
    const issued = withArrow(base, unit.heroId!, 55, 45);
    assert.equal(issued.result.ok, true);
    assert.equal(issued.result.tag, undefined);
    assert.equal(issued.state.combat?.ce, 100 - CE.arrow);
    const ordered = issued.state.combat?.units.find((entry) => entry.id === unit.id)!;
    assert.deepEqual(ordered.order, { x: 55, y: 45 });
    assert.equal(ordered.refusal, null);
    assert.equal(issued.state.combat?.log.at(-1), `${unit.name} takes the arrow.`);
    assert.equal(base.combat?.units.find((entry) => entry.id === unit.id)?.order, null);
  });

  it("refuses when CE is short, the battle is over or the hero is not deployed", () => {
    const base = arrowState();
    const unit = heroUnit(base, 0);
    const broke: GameSnapshot = { ...base, combat: { ...base.combat!, ce: CE.arrow - 1 } };
    const poor = withArrow(broke, unit.heroId!, 50, 40);
    assert.equal(poor.result.ok, false);
    assert.equal(poor.result.reason, "Not enough Command Energy.");
    assert.equal(poor.state.combat?.ce, CE.arrow - 1);
    assert.equal(poor.state.combat?.units.find((entry) => entry.id === unit.id)?.order, null);

    const missing = withArrow(base, "H999", 50, 40);
    assert.equal(missing.result.ok, false);
    assert.equal(missing.result.reason, "That hero cannot take the order.");
    assert.equal(missing.state.combat?.ce, 100);

    const ended: GameSnapshot = { ...base, combat: { ...base.combat!, status: "defeat" } };
    const late = withArrow(ended, unit.heroId!, 50, 40);
    assert.equal(late.result.ok, false);
    assert.equal(late.result.reason, "No live expedition.");
  });

  it("derives [Panicked] when stress is over 78 and composure under 40", () => {
    const base = arrowState();
    const unit = heroUnit(base, 0);
    const panicked = patchUnit(base, (entry) => entry.id === unit.id, { stress: 90, composure: 30, loyalty: 80 });
    const before = panicked.combat!.ce;
    const out = withArrow(panicked, unit.heroId!, 60, 50);
    assert.equal(out.result.ok, true);
    assert.equal(out.result.tag, "[Panicked]");
    const after = out.state.combat?.units.find((entry) => entry.id === unit.id)!;
    assert.equal(after.refusal, "[Panicked]");
    assert.equal(after.order, null);
    assert.equal(out.state.combat?.log.at(-1), `${unit.name} refuses [Panicked]`);
    assert.equal(out.state.combat!.ce, before, "a refused order costs no Command Energy");
    assert.ok((out.state.combat?.log.at(-1) ?? "").includes("refuses"));
  });

  it("derives [Distrusts Master] when loyalty is under 32 and composure over 58", () => {
    const base = arrowState();
    const unit = heroUnit(base, 0);
    const distrust = patchUnit(base, (entry) => entry.id === unit.id, { stress: 10, composure: 70, loyalty: 20 });
    const out = withArrow(distrust, unit.heroId!, 60, 50);
    assert.equal(out.result.tag, "[Distrusts Master]");
    const after = out.state.combat?.units.find((entry) => entry.id === unit.id)!;
    assert.equal(after.refusal, "[Distrusts Master]");
    assert.equal(after.order, null);
    assert.equal(out.state.combat?.log.at(-1), `${unit.name} refuses [Distrusts Master]`);
  });

  it("derives [Protecting Ally] when the arrow pulls away from a badly hurt bond", () => {
    const base = arrowState();
    const unit = heroUnit(base, 0);
    const ally = heroUnit(base, 1);
    let state = patchUnit(base, (entry) => entry.id === unit.id, {
      bondedWith: ally.heroId,
      x: 20,
      y: 50,
      stress: 10,
      composure: 60,
      loyalty: 60,
    });
    state = patchUnit(state, (entry) => entry.id === ally.id, { x: 20, y: 30, hp: ally.maxHp * 0.2 });

    const away = withArrow(state, unit.heroId!, 95, 95);
    assert.equal(away.result.tag, "[Protecting Ally]");
    const refused = away.state.combat?.units.find((entry) => entry.id === unit.id)!;
    assert.equal(refused.refusal, "[Protecting Ally]");
    assert.equal(refused.order, null);

    // Pulling toward the ally or leaving a healthy ally behind is accepted.
    const toward = withArrow(state, unit.heroId!, 22, 32);
    assert.equal(toward.result.tag, undefined);
    assert.equal(toward.result.ok, true);

    const healthy = patchUnit(state, (entry) => entry.id === ally.id, { hp: ally.maxHp });
    const healthyAway = withArrow(healthy, unit.heroId!, 95, 95);
    assert.equal(healthyAway.result.tag, undefined);

    const unbonded = patchUnit(state, (entry) => entry.id === unit.id, { bondedWith: null });
    const unbondedAway = withArrow(unbonded, unit.heroId!, 95, 95);
    assert.equal(unbondedAway.result.tag, undefined);
  });

  it("withRally costs 40, calms heroes inside the ring and clears refusals there", () => {
    const base = arrowState();
    const near = heroUnit(base, 0);
    const far = heroUnit(base, 1);
    let state = patchUnit(base, (entry) => entry.id === near.id, { x: 20, y: 20, stress: 60, refusal: "[Panicked]" });
    state = patchUnit(state, (entry) => entry.id === far.id, {
      x: 90,
      y: 90,
      stress: 60,
      refusal: "[Distrusts Master]",
    });
    const rallied = withRally(state, 22, 22);
    assert.equal(rallied.combat?.ce, 100 - CE.rally);
    assert.deepEqual(rallied.combat?.rally, { x: 22, y: 22, t: 6 });
    const nearAfter = rallied.combat?.units.find((entry) => entry.id === near.id)!;
    const farAfter = rallied.combat?.units.find((entry) => entry.id === far.id)!;
    assert.equal(nearAfter.stress, 40);
    assert.equal(nearAfter.refusal, null);
    assert.equal(farAfter.stress, 60);
    assert.equal(farAfter.refusal, "[Distrusts Master]");

    const broke: GameSnapshot = { ...base, combat: { ...base.combat!, ce: CE.rally - 1 } };
    const denied = withRally(broke, 20, 20);
    assert.equal(denied.combat?.ce, CE.rally - 1);
    assert.equal(denied.combat?.rally, null);
    assert.equal(denied.notice, "Not enough Command Energy.");
    const ended: GameSnapshot = { ...base, combat: { ...base.combat!, status: "extract" } };
    assert.deepEqual(withRally(ended, 20, 20), ended);
  });

  it("withEvacuate costs 80 and opens the four-second portal", () => {
    const base = arrowState();
    const out = withEvacuate(base);
    assert.equal(out.combat?.ce, 100 - CE.evacuate);
    assert.deepEqual(out.combat?.portal, { x: 8, y: 50, t: 4 });
    assert.ok((out.combat?.log.at(-1) ?? "").length > 0);

    const broke: GameSnapshot = { ...base, combat: { ...base.combat!, ce: CE.evacuate - 1 } };
    const denied = withEvacuate(broke);
    assert.equal(denied.combat?.ce, CE.evacuate - 1);
    assert.equal(denied.combat?.portal, null);
    assert.equal(denied.notice, "Not enough Command Energy.");
    const ended: GameSnapshot = { ...base, combat: { ...base.combat!, status: "victory" } };
    assert.deepEqual(withEvacuate(ended), ended);
  });
});
