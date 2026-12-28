import { describe, it } from "node:test";
import assert from "node:assert/strict";
import { xpToNext } from "@/game/balance";
import { advanceHours, clockLabel } from "@/game/sim/clock";
import { advanceShift, assignStation } from "@/game/sim/citadel";
import { rationCost } from "@/game/sim/economy";
import { catchUp } from "@/game/sim/offline";
import { createNewGame } from "@/game/sim/newGame";
import type { GameSnapshot, Hero, Station } from "@/game/types";

const T0 = 1_700_000_000_000;
const HOUR = 60 * 60 * 1000;

function soloState(seed: string, station: Station, patch: Partial<Hero> = {}): GameSnapshot {
  const base = createNewGame("standard", seed);
  const hero: Hero = { ...base.heroes[0]!, terrace: 2, station, ...patch };
  return { ...base, gold: 5000, lastSeen: T0, heroes: [hero], party: [], synthFodderIds: [] };
}

function topSkill(skills: Record<string, number>): [string, number] {
  let best = "sword";
  let amount = -1;
  for (const [key, value] of Object.entries(skills)) {
    if (value > amount) {
      amount = value;
      best = key;
    }
  }
  return [best, amount];
}

describe("clock helpers", () => {
  it("wraps hours into days and labels them", () => {
    assert.deepEqual(advanceHours(1, 22, 5), { day: 2, hour: 3 });
    assert.deepEqual(advanceHours(1, 6, 8), { day: 1, hour: 14 });
    assert.deepEqual(advanceHours(1, 6, 72), { day: 4, hour: 6 });
    assert.equal(clockLabel(1, 6), "Day 1 · 06:00");
    assert.equal(clockLabel(12, 23), "Day 12 · 23:00");
  });
});

describe("citadel shifts", () => {
  it("advances 8 hours, charges rations, trains and writes a log line", () => {
    const base = createNewGame("standard", "SHIFT-SEED");
    const heroId = base.heroes[0]!.id;
    const state = assignStation(base, heroId, "training");
    const before = state.heroes.find((hero) => hero.id === heroId)!;
    const [topKey, topValue] = topSkill(before.skills);
    const next = advanceShift(state);
    assert.equal(next.day, 1);
    assert.equal(next.hour, 14);
    assert.equal(next.gold, base.gold - rationCost(5));
    assert.ok(next.log.some((line) => line.text.includes("Rations 110 gold")));
    assert.equal(next.notice, null);
    const trained = next.heroes.find((hero) => hero.id === heroId)!;
    assert.equal(trained.xp, 22 + Math.floor(before.strength / 4));
    assert.equal(trained.skills[topKey], topValue + 1);
    // Input snapshot is untouched.
    assert.equal(state.heroes.find((hero) => hero.id === heroId)?.xp, before.xp);
  });

  it("applies every station effect in a solo roster", () => {
    const training = soloState("ST-TRAIN", "training", { strength: 17, xp: 0 });
    const t = advanceShift(training);
    assert.equal(t.heroes[0]?.xp, 22 + Math.floor(17 / 4));
    const [key, value] = topSkill(training.heroes[0]!.skills);
    assert.equal(t.heroes[0]?.skills[key], value + 1);
    assert.equal(t.heroes[0]?.stress, Math.max(0, training.heroes[0]!.stress - 7));

    const smithy = advanceShift(soloState("ST-SMITH", "smithy", { weaponDurability: 50 }));
    assert.equal(smithy.heroes[0]?.weaponDurability, 70);
    const capped = advanceShift(soloState("ST-SMITH", "smithy", { weaponDurability: 95 }));
    assert.equal(capped.heroes[0]?.weaponDurability, 100);

    const infirmary = advanceShift(
      soloState("ST-INFIRM", "infirmary", {
        injuries: ["Fractured Rib", "Concussion"],
        stress: 60,
        loyalty: 50,
      }),
    );
    assert.deepEqual(infirmary.heroes[0]?.injuries, ["Fractured Rib"]);
    assert.equal(infirmary.heroes[0]?.stress, 60 - 7 - 14);
    assert.equal(infirmary.heroes[0]?.loyalty, 52);

    const mess = advanceShift(soloState("ST-MESS", "mess", { stress: 60, loyalty: 50 }));
    assert.equal(mess.heroes[0]?.stress, 60 - 7 - 8);
    assert.equal(mess.heroes[0]?.loyalty, 52);

    const alchemy = advanceShift(soloState("ST-ALCH", "alchemy", { stress: 60 }));
    assert.equal(alchemy.heroes[0]?.stress, 60 - 7 - 12);

    const tactics = advanceShift(soloState("ST-TACT", "tactics", { composure: 50 }));
    assert.equal(tactics.heroes[0]?.composure, 52);

    const shattered = advanceShift(soloState("ST-SMITH", "smithy", { weaponDurability: 0 }));
    assert.equal(shattered.heroes[0]?.weaponDurability, 20);
  });

  it("starves without killing: stress rises, loyalty falls, no one dies", () => {
    const state = soloState("STARVE", "idle", { stress: 50, loyalty: 50 });
    const hungry: GameSnapshot = { ...state, gold: 0 };
    const next = advanceShift(hungry);
    assert.equal(next.gold, 0);
    assert.equal(next.day, 1);
    assert.equal(next.hour, 14);
    const starved = next.heroes.find((hero) => hero.id === state.heroes[0]!.id)!;
    assert.equal(starved.alive, true);
    assert.equal(starved.stress, 50 + 10);
    assert.equal(starved.loyalty, 50 - 4);
    assert.ok(next.log.some((line) => line.text === "The mess runs dry."));
    assert.ok(next.log.some((line) => line.tone === "bad"));
    // A hungry, tiny roster also trips the free emergency levy; nobody dies.
    assert.equal(next.heroes.filter((hero) => hero.alive).length, 2);
    assert.ok(next.log.some((line) => line.text.includes("Emergency Desperate Levy")));
  });

  it("triggers a free emergency levy when the roster drops under three and gold under 800", () => {
    const base = createNewGame("standard", "LEVY-SEED");
    const state: GameSnapshot = { ...base, gold: 100, heroes: base.heroes.slice(0, 2) };
    const beforeIds = new Set(state.heroes.map((hero) => hero.id));
    const next = advanceShift(state);
    assert.equal(next.gold, 100 - rationCost(2));
    assert.equal(next.summonIndex, base.summonIndex + 1);
    const living = next.heroes.filter((hero) => hero.alive);
    assert.equal(living.length, 3);
    const recruit = living.find((hero) => !beforeIds.has(hero.id));
    assert.ok(recruit, "a new living hero joined");
    assert.equal(new Set(next.heroes.map((hero) => hero.id)).size, next.heroes.length);
    assert.ok(next.log.some((line) => line.text.includes("Emergency Desperate Levy")));
    assert.ok(next.heroes.filter((hero) => hero.alive).length <= next.housingCap);
  });

  it("does not levy when the treasury can cover an emergency or the roster is large enough", () => {
    const base = createNewGame("standard", "NO-LEVY");
    const rich: GameSnapshot = { ...base, gold: 5000, heroes: base.heroes.slice(0, 2) };
    const afterRich = advanceShift(rich);
    assert.equal(afterRich.heroes.filter((hero) => hero.alive).length, 2);
    assert.equal(afterRich.gold, 5000 - rationCost(2));
    assert.equal(afterRich.summonIndex, base.summonIndex);

    const healthy: GameSnapshot = { ...base, gold: 0 };
    const afterHealthy = advanceShift(healthy);
    assert.equal(afterHealthy.heroes.filter((hero) => hero.alive).length, 5);
    assert.equal(afterHealthy.summonIndex, base.summonIndex);
  });
});

describe("offline catch-up", () => {
  it("caps catch-up at 24 real hours (72 in-world hours, 9 shifts)", () => {
    const base = createNewGame("standard", "OFF-CAP");
    const heroId = base.heroes[0]!.id;
    const state: GameSnapshot = {
      ...assignStation(base, heroId, "training"),
      gold: 1_000_000,
      lastSeen: T0,
    };
    const now = T0 + 72 * HOUR;
    const next = catchUp(state, now);
    assert.equal(next.lastSeen, now);
    assert.equal(next.day, 4);
    assert.equal(next.hour, 6);
    assert.equal(next.gold, 1_000_000 - 9 * rationCost(5));
    assert.equal(next.heroes.filter((hero) => hero.alive).length, 5);
    assert.equal(next.log.at(-1)?.tone, "info");
    assert.match(next.log.at(-1)?.text ?? "", /9 shifts passed/);
    const trained = next.heroes.find((hero) => hero.id === heroId)!;
    assert.ok(trained.level > 1 || trained.xp > 0);
    assert.ok((trained.xp > 0 || trained.level > 1) && trained.skills !== undefined);
    // Input snapshot is untouched.
    assert.equal(state.gold, 1_000_000);
    assert.equal(state.day, 1);
  });

  it("applies exactly nine shifts at the 24 hour boundary and fewer below it", () => {
    const base = { ...createNewGame("standard", "OFF-EXACT"), gold: 100_000, lastSeen: T0 };
    const full = catchUp(base, T0 + 24 * HOUR);
    assert.equal(full.day, 4);
    assert.equal(full.hour, 6);
    assert.equal(full.gold, 100_000 - 9 * rationCost(5));

    const sixteen = catchUp(base, T0 + 16 * HOUR);
    assert.equal(sixteen.day, 3);
    assert.equal(sixteen.hour, 6);
    assert.equal(sixteen.gold, 100_000 - 6 * rationCost(5));
    assert.match(sixteen.log.at(-1)?.text ?? "", /6 shifts passed/);

    const tiny = catchUp(base, T0 + 30 * 60 * 1000);
    assert.equal(tiny.day, 1);
    assert.equal(tiny.hour, 6);
    assert.equal(tiny.gold, 100_000);
    assert.equal(tiny.lastSeen, T0 + 30 * 60 * 1000);

    const earlier = catchUp(base, T0 - HOUR);
    assert.equal(earlier.day, 1);
    assert.equal(earlier.gold, 100_000);
    assert.equal(earlier.lastSeen, T0 - HOUR);
  });

  it("trains, calms the mess and heals the infirmary across normal shifts", () => {
    const base = createNewGame("standard", "OFF-NORMAL");
    const [trainer, cook, patient, ...rest] = base.heroes;
    assert.ok(trainer && cook && patient);
    const state: GameSnapshot = {
      ...base,
      gold: 10_000,
      lastSeen: T0,
      heroes: [
        { ...trainer, station: "training", xp: 0 },
        { ...cook, station: "mess", stress: 80, loyalty: 40 },
        { ...patient, station: "infirmary", injuries: ["Fractured Rib", "Concussion"], stress: 70 },
        ...rest.map((hero) => ({ ...hero, station: "idle" as const })),
      ],
    };
    const next = catchUp(state, T0 + 16 * HOUR);
    assert.equal(next.day, 3);
    assert.equal(next.hour, 6);
    assert.equal(next.gold, 10_000 - 6 * rationCost(5));
    const trained = next.heroes.find((hero) => hero.id === trainer.id)!;
    assert.ok(trained.level > 1 || trained.xp > 0);
    const fed = next.heroes.find((hero) => hero.id === cook.id)!;
    assert.equal(fed.stress, 80 - 6 * 10);
    assert.equal(fed.loyalty, Math.min(100, 40 + 6));
    const healed = next.heroes.find((hero) => hero.id === patient.id)!;
    assert.deepEqual(healed.injuries, []);
    assert.equal(healed.alive, true);
  });

  it("stops before a starvation wipe, keeps everyone alive and moves the clock", () => {
    const base = createNewGame("standard", "OFF-STARVE");
    const cost = rationCost(5);
    const state: GameSnapshot = { ...base, gold: cost * 2 + 10, lastSeen: T0 };
    const now = T0 + 48 * HOUR;
    const next = catchUp(state, now);
    assert.equal(next.gold, 10);
    assert.equal(next.day, 1);
    assert.equal(next.hour, 22);
    assert.equal(next.lastSeen, now);
    assert.equal(next.heroes.filter((hero) => hero.alive).length, 5);
    assert.ok(next.heroes.every((hero) => hero.alive));
    const line = next.log.at(-1);
    assert.equal(line?.tone, "bad");
    assert.match(line?.text ?? "", /stopped after 2 shifts/);
    assert.match(line?.text ?? "", /No one was left to die/);

    const broke: GameSnapshot = { ...base, gold: 0, lastSeen: T0 };
    const stopped = catchUp(broke, T0 + 48 * HOUR);
    assert.equal(stopped.gold, 0);
    assert.equal(stopped.day, 1);
    assert.equal(stopped.hour, 6);
    assert.equal(stopped.heroes.filter((hero) => hero.alive).length, 5);
    assert.match(stopped.log.at(-1)?.text ?? "", /stopped after 0 shifts/);
    assert.equal(stopped.lastSeen, T0 + 48 * HOUR);
  });

  it("grants archetype stat growth when offline training levels a hero up", () => {
    const base = createNewGame("standard", "OFF-GROWTH");
    const hero = base.heroes[0]!;
    const state: GameSnapshot = {
      ...base,
      gold: 10_000,
      lastSeen: T0,
      heroes: [{ ...hero, station: "training", terrace: 2, xp: xpToNext(hero.level) - 1 }],
    };
    const next = catchUp(state, T0 + 3 * HOUR);
    const after = next.heroes[0]!;
    assert.ok(after.level > hero.level, `expected level up, still level ${after.level}`);
    const before = hero.strength + hero.dexterity + hero.intelligence + hero.stamina;
    const gained = after.strength + after.dexterity + after.intelligence + after.stamina;
    assert.ok(gained > before, `offline level-up granted no stats (${before} -> ${gained})`);
    assert.ok(after.strength >= hero.strength && after.stamina >= hero.stamina);
  });

  it("tolerates missing or partial snapshot fields", () => {
    const partial = {
      day: 1,
      hour: 6,
      gold: 1000,
      lastSeen: T0,
      heroes: [
        { id: "H1", name: "Partial", alive: true, station: "training", level: 1, star: 1, xp: 0, strength: 12 },
        {
          id: "H2",
          name: "Wounded",
          alive: true,
          station: "infirmary",
          level: 1,
          star: 1,
          xp: 0,
          stress: 30,
          injuries: ["Fractured Rib"],
        },
      ],
    } as unknown as GameSnapshot;
    const now = T0 + 16 * HOUR;
    const next = catchUp(partial, now);
    assert.equal(next.day, 3);
    assert.equal(next.hour, 6);
    assert.equal(next.gold, 1000 - 6 * rationCost(2));
    assert.equal(next.lastSeen, now);
    assert.equal(next.heroes.length, 2);
    assert.equal(next.heroes[0]?.alive, true);
    assert.ok((next.heroes[0]?.xp ?? 0) > 0);
    assert.ok((next.heroes[0]?.level ?? 1) >= 1);
    assert.deepEqual(next.heroes[1]?.injuries, []);
    assert.ok(next.heroes.every((hero) => hero.alive));
    assert.ok(Array.isArray(next.log) && next.log.length > 0);

    const empty = {} as unknown as GameSnapshot;
    const noop = catchUp(empty, T0);
    assert.equal(noop.lastSeen, T0);
    assert.deepEqual(noop.heroes, []);
    assert.ok(Array.isArray(noop.log));

    const noHeroes = { lastSeen: T0, gold: 0, day: 1, hour: 0 } as unknown as GameSnapshot;
    const timeOnly = catchUp(noHeroes, T0 + 8 * HOUR);
    assert.equal(timeOnly.day, 2);
    assert.equal(timeOnly.hour, 0);
    assert.equal(timeOnly.gold, 0);
    assert.equal(timeOnly.lastSeen, T0 + 8 * HOUR);
    assert.ok(Array.isArray(timeOnly.log) && timeOnly.log.length === 1);
  });
});
