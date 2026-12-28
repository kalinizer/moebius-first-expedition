import { afterEach, describe, it } from "node:test";
import assert from "node:assert/strict";
import { FACILITY_META, SAVE_KEY } from "@/game/balance";
import { startCombat, stepCombat } from "@/game/sim/combat";
import { createNewGame } from "@/game/sim/newGame";
import { fromDisk, normalize, toDisk } from "@/game/sim/save";
import { createHero } from "@/game/sim/heroes";
import { buildAtlas } from "@/game/sim/atlas";
import { useGame } from "@/game/store";
import type { GameSnapshot, Hero } from "@/game/types";

interface FakeStorage {
  data: Map<string, string>;
  failRead: boolean;
  failWrite: boolean;
  getItem: (key: string) => string | null;
  setItem: (key: string, value: string) => void;
  removeItem: (key: string) => void;
}

function makeStorage(initial: Record<string, string> = {}): FakeStorage {
  const data = new Map<string, string>(Object.entries(initial));
  const storage: FakeStorage = {
    data,
    failRead: false,
    failWrite: false,
    getItem(key: string) {
      if (storage.failRead) throw new Error("read blocked");
      return data.has(key) ? (data.get(key) ?? null) : null;
    },
    setItem(key: string, value: string) {
      if (storage.failWrite) throw new Error("QuotaExceededError");
      data.set(key, value);
    },
    removeItem(key: string) {
      data.delete(key);
    },
  };
  return storage;
}

function installWindow(storage: FakeStorage | null): () => void {
  const g = globalThis as { window?: unknown };
  const previous = g.window;
  g.window = storage ? { localStorage: storage } : {};
  return () => {
    if (previous === undefined) delete g.window;
    else g.window = previous;
  };
}

afterEach(() => {
  delete (globalThis as { window?: unknown }).window;
});

describe("persistence round trip", () => {
  it("writes and reads back a complete snapshot unchanged", () => {
    const storage = makeStorage();
    const restore = installWindow(storage);
    try {
      const state = createNewGame("standard", "SAVE-ROUND");
      toDisk(state);
      assert.ok(storage.data.has(SAVE_KEY));
      const loaded = fromDisk();
      assert.ok(loaded);
      assert.deepEqual(loaded, state);
    } finally {
      restore();
    }
  });

  it("round-trips a live mid-raid combat snapshot", () => {
    const storage = makeStorage();
    const restore = installWindow(storage);
    try {
      const base = createNewGame("standard", "SAVE-RAID");
      const state = startCombat({ ...base, selectedFloor: 1, highestFloor: 0 });
      let live = state;
      for (let i = 0; i < 30; i++) live = stepCombat(live, 1 / 60);
      assert.equal(live.combat?.status, "live");
      toDisk(live);
      const loaded = fromDisk();
      assert.ok(loaded?.combat);
      assert.equal(loaded.combat.status, "live");
      assert.equal(loaded.combat.units.length, live.combat?.units.length);
      assert.equal(loaded.combat.units[0]?.id, live.combat?.units[0]?.id);
      assert.ok(Math.abs((loaded.combat.units[0]?.hp ?? 0) - (live.combat?.units[0]?.hp ?? 0)) < 1e-6);
      assert.equal(loaded.screen, "combat");
    } finally {
      restore();
    }
  });

  it("persists a live raid through the store's combatTick so a refresh resumes it", () => {
    const storage = makeStorage();
    const restore = installWindow(storage);
    try {
      const store = useGame.getState();
      store.newGame("standard", "STORE-RAID");
      useGame.getState().setSelectedFloor(1);
      useGame.getState().startExpedition();
      assert.equal(useGame.getState().combat?.status, "live");
      const before = storage.data.get(SAVE_KEY);
      assert.ok(before);
      let persistedMidRaid = false;
      for (let i = 0; i < 90; i++) {
        useGame.getState().combatTick(1 / 60);
        const raw = storage.data.get(SAVE_KEY);
        if (raw && raw !== before) {
          const parsed = JSON.parse(raw) as { screen?: string; combat?: { status?: string; elapsed?: number } };
          if (parsed.screen === "combat" && parsed.combat?.status === "live" && (parsed.combat.elapsed ?? 0) >= 0.5) {
            persistedMidRaid = true;
          }
        }
      }
      assert.equal(persistedMidRaid, true, "mid-raid snapshot should be written during a live fight");
      const saved = fromDisk();
      assert.ok(saved?.combat);
      assert.equal(saved.screen, "combat");
      assert.equal(saved.combat.status, "live");
      assert.ok(saved.combat.units.length > 0);
      assert.ok(useGame.getState().combat?.elapsed !== undefined && useGame.getState().combat!.elapsed >= 0.5);
    } finally {
      restore();
    }
  });

  it("swallows storage write failures and missing window", () => {
    const storage = makeStorage();
    storage.failWrite = true;
    const restore = installWindow(storage);
    try {
      const state = createNewGame("standard", "WRITE-FAIL");
      assert.doesNotThrow(() => toDisk(state));
      assert.equal(storage.data.size, 0);
      const circular: Record<string, unknown> = { ...state };
      circular.self = circular;
      assert.doesNotThrow(() => toDisk(circular as unknown as GameSnapshot));
    } finally {
      restore();
    }
    assert.doesNotThrow(() => toDisk(createNewGame("standard", "NO-WINDOW")));
    const noStorage = installWindow(null);
    try {
      assert.doesNotThrow(() => toDisk(createNewGame("standard", "NO-STORAGE")));
      assert.equal(fromDisk(), null);
    } finally {
      noStorage();
    }
    assert.equal(fromDisk(), null);
  });
});

describe("fromDisk validation", () => {
  it("returns null for every malformed or missing save instead of throwing", () => {
    const cases: (string | null)[] = [
      null,
      "",
      "not json at all {{{",
      "null",
      "[]",
      "42",
      '"a string"',
      JSON.stringify({}),
      JSON.stringify({ version: 2, seed: "FUTURE" }),
      JSON.stringify({ version: 0, seed: "OLD" }),
      JSON.stringify({ version: "1", seed: "STRING-VERSION" }),
      JSON.stringify({ version: 1 }),
      JSON.stringify({ version: 1, seed: "" }),
      JSON.stringify({ version: 1, seed: "   " }),
      JSON.stringify({ version: 1, seed: 12345 }),
    ];
    for (const raw of cases) {
      const storage = makeStorage(raw === null ? {} : { [SAVE_KEY]: raw });
      const restore = installWindow(storage);
      try {
        assert.equal(fromDisk(), null, `expected null for ${String(raw)}`);
      } finally {
        restore();
      }
    }
  });

  it("returns null when storage reads throw", () => {
    const storage = makeStorage({ [SAVE_KEY]: JSON.stringify({ version: 1, seed: "X" }) });
    storage.failRead = true;
    const restore = installWindow(storage);
    try {
      assert.equal(fromDisk(), null);
    } finally {
      restore();
    }
  });

  it("repairs a version-1 save that only has a seed", () => {
    const storage = makeStorage({ [SAVE_KEY]: JSON.stringify({ version: 1, seed: "PARTIAL" }) });
    const restore = installWindow(storage);
    try {
      const loaded = fromDisk();
      assert.ok(loaded);
      assert.equal(loaded.version, 1);
      assert.equal(loaded.seed, "PARTIAL");
      assert.equal(loaded.seedNum.length > 0, true);
      assert.deepEqual(loaded.heroes, []);
      assert.deepEqual(loaded.relics, []);
      assert.deepEqual(loaded.party, []);
      assert.deepEqual(loaded.synthFodderIds, []);
      assert.deepEqual(loaded.relations, []);
      assert.deepEqual(loaded.deeds, []);
      assert.deepEqual(loaded.library, []);
      assert.equal(loaded.facilities.length, FACILITY_META.length);
      assert.equal(loaded.highestFloor, 0);
      assert.equal(loaded.selectedFloor, 1);
      assert.equal(loaded.housingCap, 8);
      assert.equal(loaded.gold, 0);
      assert.ok(loaded.lastSeen > 0);
    } finally {
      restore();
    }
  });
});

describe("normalize robustness", () => {
  it("turns an empty or missing object into a coherent snapshot", () => {
    for (const input of [{}, null, undefined, 42, "nope", []]) {
      const state = normalize(input as unknown as GameSnapshot);
      assert.equal(state.version, 1);
      assert.equal(state.seed, "");
      assert.equal(state.difficulty, "standard");
      assert.equal(state.day, 1);
      assert.ok(state.hour >= 0 && state.hour <= 23);
      assert.equal(state.gold, 0);
      assert.equal(state.gems, 0);
      assert.equal(state.stones, 0);
      assert.equal(state.housingCap, 8);
      assert.ok(state.lobbyStress >= 0 && state.lobbyStress <= 100);
      assert.equal(state.summonIndex, 0);
      assert.ok(Array.isArray(state.heroes) && state.heroes.length === 0);
      assert.ok(Array.isArray(state.relics));
      assert.ok(Array.isArray(state.dimensions));
      assert.ok(Array.isArray(state.log));
      assert.ok(Array.isArray(state.party));
      assert.ok(Array.isArray(state.relations));
      assert.ok(Array.isArray(state.deeds));
      assert.ok(Array.isArray(state.library));
      assert.ok(Array.isArray(state.synthFodderIds));
      assert.equal(state.facilities.length, FACILITY_META.length);
      assert.equal(state.selectedFloor, 1);
      assert.equal(state.highestFloor, 0);
      assert.equal(state.combat, null);
      assert.equal(state.debrief, null);
      assert.equal(state.promo, null);
      assert.equal(state.summonFlash, null);
      for (const value of Object.values(state.bag)) {
        assert.ok(Number.isFinite(value) && value >= 0);
      }
      assert.ok(Number.isFinite(state.lastSeen) && state.lastSeen > 0);
      assert.equal(state.dailyRun, false);
    }
  });

  it("repairs partial legacy heroes and drops non-object entries", () => {
    const legacy = {
      version: 1,
      seed: "LEGACY",
      heroes: [
        {
          id: "H1",
          name: "Old Timer",
          star: 2,
          injuries: ["A", "B", "C", "D"],
          palette: "red",
          look: null,
          skills: { sword: 4, broken: "x", bad: -1 },
          aptitudes: { smith: 200 },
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
    } as unknown as GameSnapshot;
    const state = normalize(legacy);
    assert.equal(state.heroes.length, 2);
    assert.equal(new Set(state.heroes.map((hero) => hero.id)).size, 2);
    assert.equal(state.summonIndex, 4);
    const first = state.heroes[0]!;
    assert.equal(first.id, "H1");
    assert.equal(first.name, "Old Timer");
    assert.equal(first.star, 2);
    assert.equal(first.injuries.length, 3);
    assert.equal(first.palette.length, 4);
    assert.ok(first.palette.every((color) => typeof color === "string" && color.length > 0));
    assert.deepEqual(first.look, { body: 0, hair: 0, mark: 0 });
    assert.deepEqual(first.skills, { sword: 4 });
    assert.deepEqual(Object.keys(first.aptitudes).sort(), ["alchemy", "cook", "smith", "tactics", "wood"]);
    assert.equal(first.aptitudes.smith, 100);
    assert.equal(first.loyalty, 100);
    assert.equal(first.stress, 0);
    assert.equal(first.sanity, 42);
    assert.equal(first.weaponDurability, 0);
    assert.equal(first.terrace, 1);
    assert.equal(first.station, "idle");
    assert.equal(first.bondedWith, null);
    assert.equal(first.swornEnemy, null);
    assert.equal(first.alive, true);
    assert.equal(first.level, 1);
    assert.equal(first.xp, 0);
    assert.equal(first.originMemory, 0);
    assert.equal(first.engravingAwake, false);
    assert.ok(first.engraving.length > 0);
    assert.ok(first.growthCeiling >= 1 && first.growthCeiling <= 7);
    assert.equal(first.className, "");
    assert.ok(Array.isArray(first.traits));
    assert.equal(state.heroes[1]!.id, "H4");
    assert.equal(state.heroes[1]!.star, 7);
    assert.equal(state.heroes[1]!.level, 1);
    assert.equal(state.heroes[1]!.name, "Duplicate");
  });

  it("survives hostile field types across the whole snapshot", () => {
    const nasty = {
      version: 99,
      seed: 42,
      seedNum: 7,
      difficulty: "nightmare",
      accountLabel: 5,
      dimensionNo: "x",
      worldName: null,
      fairyName: 12,
      day: -5,
      hour: 99,
      gold: -50,
      gems: "lots",
      housingCap: 0,
      lobbyStress: 999,
      renown: -4,
      stones: NaN,
      summonIndex: -3,
      heroes: "nope",
      relics: {},
      facilities: [
        { id: "yard", level: 99 },
        { id: "bogus", level: 2 },
        "x",
        { id: "mess", level: -3 },
        { id: "plaza", level: "three" },
      ],
      dimensions: [null, 5, { id: 5, name: 7, collapseTicks: -1, factionBias: "Nope" }],
      log: [1, null, { tone: "scream", text: 123 }, { id: "ok", tone: "bad", text: "kept" }],
      relations: [
        { a: "H1", b: "H1" },
        { a: "H1", b: "H2", kind: "hate", score: "x", id: "" },
        { a: "H1", b: "H3", kind: "rift", score: 5 },
      ],
      party: "H1",
      deeds: "x",
      library: 42,
      synthFodderIds: "H2",
      bag: { scrap: "lots", timber: -5, reagent: NaN, essence: 2.7, tonics: Infinity },
      selectedFloor: 500,
      highestFloor: -2,
      combat: { units: "bad", status: "weird", ce: 9999 },
      promo: { heroId: 5 },
      debrief: "x",
      summonFlash: { heroId: "" },
      screen: "nowhere",
      overlay: "not-real",
      iselleStep: -9,
      forgedBonus: 100,
      notice: 77,
      lastSeen: -1,
    } as unknown as GameSnapshot;

    const state = normalize(nasty);
    assert.equal(state.version, 1);
    assert.equal(state.seed, "");
    assert.equal(state.difficulty, "standard");
    assert.equal(state.day, 1);
    assert.equal(state.hour, 23);
    assert.equal(state.gold, 0);
    assert.equal(state.gems, 0);
    assert.equal(state.stones, 0);
    assert.equal(state.housingCap, 1);
    assert.equal(state.lobbyStress, 100);
    assert.equal(state.renown, 0);
    assert.equal(state.summonIndex, 0);
    assert.deepEqual(state.heroes, []);
    assert.deepEqual(state.relics, []);
    assert.equal(state.facilities.length, FACILITY_META.length);
    assert.ok(state.facilities.every((facility) => facility.level >= 1 && facility.level <= 5));
    assert.equal(state.facilities.find((facility) => facility.id === "yard")?.level, 5);
    assert.equal(state.facilities.find((facility) => facility.id === "mess")?.level, 1);
    assert.equal(state.facilities.find((facility) => facility.id === "plaza")?.level, 1);
    assert.equal(state.dimensions.length, 1);
    assert.equal(state.dimensions[0]?.id, 5);
    assert.ok(state.dimensions[0]?.name.length);
    assert.ok((state.dimensions[0]?.collapseTicks ?? -1) >= 0);
    assert.equal(state.dimensions[0]?.factionBias, "Exile");
    assert.equal(state.log.length, 1);
    assert.equal(state.log[0]?.text, "kept");
    assert.equal(state.log[0]?.tone, "bad");
    assert.equal(state.relations.length, 2);
    assert.ok(state.relations.some((relation) => relation.kind === "rift" && relation.id === "H1:H3"));
    assert.ok(state.relations.some((relation) => relation.kind === "pact" && relation.id === "H1:H2"));
    assert.deepEqual(state.party, []);
    assert.deepEqual(state.deeds, []);
    assert.deepEqual(state.library, []);
    assert.deepEqual(state.synthFodderIds, []);
    for (const value of Object.values(state.bag)) {
      assert.ok(Number.isInteger(value) && value >= 0);
    }
    assert.equal(state.bag.essence, 2);
    assert.equal(state.selectedFloor, 100);
    assert.equal(state.highestFloor, 0);
    assert.ok(state.combat);
    assert.equal(state.combat.status, "defeat");
    assert.deepEqual(state.combat.units, []);
    assert.equal(state.combat.ce, 100);
    assert.equal(state.promo, null);
    assert.equal(state.debrief, null);
    assert.equal(state.summonFlash, null);
    assert.equal(state.screen, "citadel");
    assert.equal(state.overlay, null);
    assert.equal(state.iselleStep, 0);
    assert.equal(state.forgedBonus, 1);
    assert.equal(state.notice, null);
    assert.ok(state.lastSeen > 0);
    assert.ok(Number.isFinite(state.day));
  });

  it("repairs hero links, party and fodder references against the roster", () => {
    const seed = "REFS";
    const dimensions = buildAtlas(seed);
    const a: Hero = { ...createHero(seed, 1, 1, dimensions), id: "H1", bondedWith: "H1", swornEnemy: "H1" };
    const b: Hero = { ...createHero(seed, 2, 1, dimensions), id: "H2", alive: false };
    const c: Hero = { ...createHero(seed, 3, 1, dimensions), id: "H3" };
    const base = createNewGame("standard", seed);
    const state = normalize({
      ...base,
      party: ["H1", "H1", "H2", "H3", "H404", "H3"],
      selectedHeroId: "H404",
      synthHostId: "H404",
      synthFodderIds: ["H1", "H2", "H3", "H404", "H3"],
      heroes: [a, b, c],
    } as unknown as GameSnapshot);
    assert.deepEqual(state.party, ["H1", "H2", "H3"]);
    assert.equal(state.selectedHeroId, null);
    assert.equal(state.synthHostId, null);
    assert.deepEqual(state.synthFodderIds, ["H1", "H3"]);
    assert.equal(state.heroes[0]?.bondedWith, null);
    assert.equal(state.heroes[0]?.swornEnemy, null);
    assert.equal(state.summonIndex, 5);
  });

  it("keeps corrupted combat units coherent so the battle screen cannot throw", () => {
    const base = createNewGame("standard", "BAD-COMBAT");
    const state = normalize({
      ...base,
      combat: {
        floor: 2,
        title: 5,
        units: [
          null,
          { id: "u-1", side: "hero", hp: "dead", maxHp: -5, archetype: "wizard", facing: 7, order: { x: "a" } },
          {
            id: "e-1",
            name: "Goblin",
            side: "enemy",
            hp: 10,
            maxHp: 10,
            atk: 5,
            def: 1,
            speed: 9,
            range: 7,
            x: 80,
            y: 50,
            archetype: "beast",
            boss: true,
            skillUse: { sword: "bad", bow: 2 },
          },
        ],
        log: ["a", 5, "b"],
        rally: { x: 1, y: 2, t: 3 },
        portal: "no",
        fusions: ["Gale Sniping", 5, "Gale Sniping"],
        slowMo: "yes",
        status: "live",
        bossName: 99,
        zone: "Mud Trench",
        drops: { scrap: "x", timber: 2 },
        accum: "fast",
        tick: -5,
        objectiveLabel: 42,
      },
    } as unknown as GameSnapshot);
    const combat = state.combat!;
    assert.equal(combat.floor, 2);
    assert.equal(typeof combat.title, "string");
    assert.equal(combat.units.length, 2);
    const hero = combat.units[0]!;
    assert.equal(hero.side, "hero");
    assert.equal(hero.hp, 0);
    assert.equal(hero.maxHp, 1);
    assert.equal(hero.archetype, "melee");
    assert.equal(hero.facing, 1);
    assert.equal(hero.order, null);
    assert.deepEqual(hero.skillUse, {});
    const enemy = combat.units[1]!;
    assert.equal(enemy.boss, true);
    assert.deepEqual(enemy.skillUse, { bow: 2 });
    assert.deepEqual(combat.log, ["a", "b"]);
    assert.deepEqual(combat.rally, { x: 1, y: 2, t: 3 });
    assert.equal(combat.portal, null);
    assert.deepEqual(combat.fusions, ["Gale Sniping"]);
    assert.equal(combat.slowMo, false);
    assert.equal(combat.bossName, undefined);
    assert.equal(combat.zone, "Mud Trench");
    assert.equal(combat.drops?.timber, 2);
    assert.equal(combat.drops?.scrap, 0);
    assert.equal(combat.accum, 0);
    assert.equal(combat.tick, 0);
    assert.equal(combat.objectiveLabel, undefined);
  });
});
