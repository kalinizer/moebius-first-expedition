# Game simulation tests

`npm run test:game` runs the headless game suite:

```bash
node --import ./scripts/game-test-register.mjs --experimental-strip-types --test 'src/game/tests/**/*.test.ts'
```

## Why the loader scripts exist

Game modules import each other through the `@/` alias (`@/game/sim/combat`) and omit `.ts` extensions. Node's built-in type stripping executes the TypeScript but does not resolve the bundler alias. Two tiny scripts bridge that without adding dependencies:

- `scripts/game-test-loader.mjs` exports a `resolve(specifier, context, nextResolve)` hook. `@/x` maps to `<repo>/src/x` (trying `.ts`, `.tsx`, `/index.ts`, …); extensionless relative value imports also fall back to the same lookup. Everything else goes to Node's default resolver.
- `scripts/game-test-register.mjs` registers the hook with `module.registerHooks({ resolve })` from `node:module`. `registerHooks` is synchronous (Node 22.15+ / 26), so there is no loader worker thread and no deprecation warning.

Tests live under `src/game/tests/` so `npm run typecheck` checks them too. They use only `node:test` and `node:assert/strict`.

## Test map

| File | Covers |
| --- | --- |
| `helpers.ts` | Headless fixed-slice combat runner, state builders, deterministic stub RNG |
| `rng-gacha.test.ts` | SplitMix64 known vectors, stream isolation (`BANNER` vs `FLOOR`/`ATLAS`/`HERO`), 20k-pull rate sanity per difficulty/banner, 1,000 unique ids/names, pull refusals, anomaly guarantee |
| `atlas-heroes.test.ts` | 48 unique worlds, hero field ranges, anomaly fields, new-game snapshot invariants, `linkBonds` bonds/feuds without self-links |
| `synthesis-promotion.test.ts` | Synthesis transfer/death/relic/sanity/lobby/loyalty rules, refusal paths, max-3 fodder guard; promotion refusals, stone cost, telemetry bounds/logs, success/failure/resolved behaviour |
| `injuries-commands.test.ts` | Injury rolls (light/heavy/max 3/treat), clean high-HP victory safety, CE costs for slow-mo/arrow/rally/evacuate and derived refusal tags |
| `citadel-offline.test.ts` | Clock helpers, `advanceShift` rations/stations/starvation/emergency levy, offline cap (24 real h = 9 shifts), starvation stop, stat growth, partial-field tolerance |
| `save.test.ts` | Round-trip persistence, mid-raid store persistence, `fromDisk` rejection cases, `normalize` repair of partial/hostile/legacy data, swallowed storage failures |
| `tower.test.ts` | Floors 1–100 structure, authored floors 1–3, boss/elite/subjugation placement, difficulty scaling, determinism |
| `combat.test.ts` | F1/F2 clearability across seeds, duration bounds, F3 boss decisiveness, 30/60/144 Hz determinism, extraction vs clear, daily runs, combat XP, level stat growth, durability, fusion recipes/effects, dynamic panic |
| `prototype-loop.test.ts` | End-to-end headless loop: new game → shifts → F1 → F2 → F3 → debrief → enshrine → promotion → synthesis, with roster/gold/relic invariants |

## Adding a test

Create `src/game/tests/<name>.test.ts` with `node:test`/`node:assert/strict`, import game modules through `@/...`, and keep assertions qualitative (bounds and invariants) rather than pinning exact tuning numbers that `balance.ts` may adjust. Run `npm run test:game` and `npm run typecheck`.
