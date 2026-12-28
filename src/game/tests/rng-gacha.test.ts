import { describe, it } from "node:test";
import assert from "node:assert/strict";
import { BANNER_RATES, HOUSING_CAP, SUMMON_COST } from "@/game/balance";
import { makeRng, mixHash, rngFromMaster, rollWeighted, splitmix64 } from "@/game/rng";
import { buildAtlas } from "@/game/sim/atlas";
import { createHero } from "@/game/sim/heroes";
import { createNewGame } from "@/game/sim/newGame";
import { pullBanner } from "@/game/sim/gacha";
import { buildFloor } from "@/game/sim/tower";
import type { Banner, Difficulty, GameSnapshot } from "@/game/types";

describe("splitmix64 and deterministic streams", () => {
  it("reproduces the reference SplitMix64 outputs for seed 0", () => {
    const next = splitmix64(0n);
    const expected = [
      0xe220a8397b1dcdafn,
      0x6e789e6aa1b965f4n,
      0x06c45d188009454fn,
      0xf88bb8a8724c81ecn,
      0x1b39896a51a8749bn,
    ];
    assert.deepEqual(
      expected.map(() => next()),
      expected,
    );
    assert.notEqual(splitmix64(1n)(), expected[0]);
  });

  it("makes repeatable rng objects with values in [0, 1)", () => {
    const a = makeRng(mixHash(["seed", 1]));
    const b = makeRng(mixHash(["seed", 1]));
    for (let i = 0; i < 64; i++) {
      const value = a.next();
      assert.equal(value, b.next());
      assert.ok(value >= 0 && value < 1);
    }
  });

  it("isolates BANNER pulls from FLOOR, ATLAS and HERO streams", () => {
    const seed = "ISOLATION-SEED";
    const sample = () => ({
      floor: [1, 2, 3].map((i) => rngFromMaster(seed, "FLOOR", i).next()),
      atlas: [0, 7, 47].map((i) => rngFromMaster(seed, "ATLAS", i).next()),
      hero: [1, 5, 99].map((i) => rngFromMaster(seed, "HERO", i).next()),
    });
    const before = sample();
    const atlasBefore = buildAtlas(seed);
    const floorBefore = buildFloor(seed, 3, "standard");

    for (let i = 0; i < 5000; i++) rngFromMaster(seed, "BANNER", i).next();

    assert.deepEqual(sample(), before);
    assert.deepEqual(buildAtlas(seed), atlasBefore);
    assert.deepEqual(buildFloor(seed, 3, "standard"), floorBefore);
  });

  it("derives different streams for different tags and indexes", () => {
    const seed = "DISTINCT";
    const values = new Set<string>();
    for (const tag of ["BANNER", "FLOOR", "ATLAS", "HERO", "CBT"]) {
      for (const index of [0, 1, 2]) {
        values.add(rngFromMaster(seed, tag, index).next().toString());
      }
    }
    assert.equal(values.size, 15);
  });
});

describe("gacha rates and pulls", () => {
  it("stays within statistical tolerance over 20k pulls per difficulty and banner", () => {
    const N = 20_000;
    const difficulties: Difficulty[] = ["standard", "hardcore", "unmeasurable"];
    const banners: Banner[] = ["normal", "advanced"];
    for (const difficulty of difficulties) {
      for (const banner of banners) {
        const weights = BANNER_RATES[difficulty][banner];
        const counts = [0, 0, 0, 0];
        for (let i = 1; i <= N; i++) {
          const index = rollWeighted(rngFromMaster("RATE-SEED", "BANNER", i), weights);
          assert.ok(index >= 0 && index < weights.length);
          counts[index] = (counts[index] ?? 0) + 1;
        }
        assert.equal(
          counts.reduce((a, b) => a + b, 0),
          N,
        );
        weights.forEach((p, i) => {
          const observed = (counts[i] ?? 0) / N;
          const sigma = Math.sqrt((p * (1 - p)) / N);
          const tolerance = Math.max(0.004, 5 * sigma);
          assert.ok(
            Math.abs(observed - p) <= tolerance,
            `${difficulty}/${banner} star ${i + 1}: observed ${observed.toFixed(5)} vs ${p} (tol ${tolerance.toFixed(5)})`,
          );
        });
      }
    }
  });

  it("uses the BANNER stream for the summon index and charges the banner currency", () => {
    const seed = "PULL-SEED";
    const base = { ...createNewGame("standard", seed), gold: 20_000, gems: 5_000, heroes: [] as GameSnapshot["heroes"] };
    const before = base.summonIndex;
    const pulled = pullBanner(base, "normal", false);
    assert.equal(pulled.result.ok, true);
    assert.ok(pulled.result.hero);
    const hero = pulled.result.hero!;
    assert.equal(hero.id, `H${before + 1}`);
    const weights = BANNER_RATES.standard.normal;
    const expectedStar = rollWeighted(rngFromMaster(seed, "BANNER", before + 1), weights) + 1;
    assert.equal(hero.star, expectedStar);
    assert.equal(pulled.state.gold, base.gold - SUMMON_COST.normal);
    assert.equal(pulled.state.gems, base.gems);
    assert.equal(pulled.state.summonIndex, before + 1);
    assert.deepEqual(pulled.state.summonFlash, { heroId: hero.id, banner: "normal" });
    assert.equal(pulled.state.selectedHeroId, hero.id);
    assert.equal(pulled.state.heroes.length, 1);
    assert.ok(pulled.state.log.length > base.log.length);
  });

  it("charges gems on advanced pulls and keeps free pulls free", () => {
    const base = { ...createNewGame("standard", "GEM-SEED"), gold: 0, gems: 600, heroes: [] as GameSnapshot["heroes"] };
    const paid = pullBanner(base, "advanced", false);
    assert.equal(paid.result.ok, true);
    assert.equal(paid.state.gems, 600 - SUMMON_COST.advanced);
    assert.equal(paid.state.gold, 0);
    const free = pullBanner(base, "normal", true);
    assert.equal(free.result.ok, true);
    assert.equal(free.state.gold, 0);
    assert.equal(free.state.gems, 600);
  });

  it("produces 1,000 unique hero ids and names with no duplicate roster entries", () => {
    let state: GameSnapshot = {
      ...createNewGame("standard", "THOUSAND"),
      heroes: [],
      summonIndex: 0,
      gold: 1_000_000_000,
      gems: 1_000_000,
    };
    const ids = new Set<string>();
    const names = new Set<string>();
    for (let i = 0; i < 1000; i++) {
      const banner: Banner = i % 2 === 0 ? "normal" : "advanced";
      const pulled = pullBanner(state, banner, false);
      assert.equal(pulled.result.ok, true, `pull ${i} failed: ${pulled.result.reason ?? ""}`);
      const hero = pulled.result.hero!;
      assert.equal(hero.id, `H${i + 1}`);
      ids.add(hero.id);
      names.add(hero.name);
      assert.ok(hero.alive);
      assert.ok(hero.star >= 1 && hero.star <= 4);
      assert.ok(hero.palette.length === 4);
      assert.ok(hero.name.trim().length > 0);
      // Keep the roster empty so the housing cap never blocks the rate sample.
      state = { ...pulled.state, heroes: [] };
    }
    assert.equal(ids.size, 1000);
    assert.equal(names.size, 1000);
    assert.equal(state.summonIndex, 1000);
  });

  it("creates unique ids and names through createHero directly as well", () => {
    const dimensions = buildAtlas("DIRECT-HEADS");
    const ids = new Set<string>();
    const names = new Set<string>();
    for (let i = 1; i <= 1000; i++) {
      const hero = createHero("DIRECT-HEADS", i, ((i % 4) + 1) as 1 | 2 | 3 | 4, dimensions);
      ids.add(hero.id);
      names.add(hero.name);
    }
    assert.equal(ids.size, 1000);
    assert.equal(names.size, 1000);
  });

  it("refuses pulls when housing is full or funds are short without mutating state", () => {
    let state = createNewGame("standard", "CAP-REFUSAL");
    while (state.heroes.length < HOUSING_CAP) {
      state = pullBanner({ ...state, gold: 100_000 }, "normal", false).state;
    }
    assert.equal(state.heroes.length, HOUSING_CAP);
    const full = pullBanner(state, "normal", false);
    assert.equal(full.result.ok, false);
    assert.match(full.result.reason ?? "", /Housing/i);
    assert.equal(full.state.heroes.length, HOUSING_CAP);
    assert.equal(full.state.gold, state.gold);

    const broke = { ...createNewGame("standard", "BROKE"), heroes: [], gold: 0, gems: 0 };
    const poorGold = pullBanner(broke, "normal", false);
    assert.equal(poorGold.result.ok, false);
    assert.match(poorGold.result.reason ?? "", /gold/i);
    assert.equal(poorGold.state.summonIndex, broke.summonIndex);
    const poorGems = pullBanner(broke, "advanced", false);
    assert.equal(poorGems.result.ok, false);
    assert.match(poorGems.result.reason ?? "", /gems/i);
    const levy = pullBanner(broke, "normal", true);
    assert.equal(levy.result.ok, true);
    assert.equal(levy.state.gold, 0);
  });

  it("guarantees the anomaly on the first unmeasurable pull only", () => {
    const fresh = createNewGame("unmeasurable", "ANOMALY-SEED");
    assert.ok(fresh.heroes.some((hero) => hero.isAnomaly));

    let state: GameSnapshot = {
      ...createNewGame("unmeasurable", "ANOMALY-SEED"),
      heroes: [],
      summonIndex: 0,
      gold: 100_000,
      gems: 10_000,
    };
    const first = pullBanner(state, "normal", false);
    assert.equal(first.result.ok, true);
    assert.equal(first.result.hero?.isAnomaly, true);
    state = first.state;
    const second = pullBanner(state, "normal", false);
    assert.equal(second.result.ok, true);
    assert.equal(second.result.hero?.isAnomaly, false);

    let standard: GameSnapshot = { ...createNewGame("standard", "ANOMALY-SEED"), heroes: [], summonIndex: 0, gold: 100_000 };
    for (let i = 0; i < 30; i++) {
      const pulled = pullBanner(standard, "normal", false);
      assert.equal(pulled.result.hero?.isAnomaly, false);
      standard = { ...pulled.state, heroes: [] };
    }
  });
});
