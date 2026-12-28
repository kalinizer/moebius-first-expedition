# Moebius: First Expedition

A **Master-POV colony autobattler** prototype built with React 19, TypeScript, Vite, TanStack Start and zustand.

You are the Master behind the Moebius client: a three-terrace citadel full of unique, procedurally generated recruits pulled from dying dimensions. Send squads up a 100-floor tower, spend Command Energy to slow time, redirect arrows, rally panicking heroes and evacuate — then live with the ledger. Death is permanent: fallen heroes leave relics in the Memorial Archive, and a fallen recruit can be folded into a stronger host through synthesis. The Prototype 0.1 slice is the authored three-floor **Goblin Frontier** (Mud Trench → Palisade Road → Chieftain's Stake) with a full 100-floor procedural continuation behind it.

## Quick start

```bash
npm install
npm run dev
```

The dev server listens on `http://localhost:8080` (bound to `0.0.0.0`). Open the client, pick a difficulty (Standard / Hardcore / Unmeasurable) and optional seed, and press **Open the client**.

```bash
npm run typecheck   # strict tsc across src/ and server/
npm run test:game   # headless game simulation suite (node:test, no extra deps)
npm run build       # production build + migration check
npm run preview     # serve the production build
npm test            # platform/sandbox-template suites (see note below)
npm run lint        # eslint
npm run format      # prettier
```

### About `npm test` vs `npm run test:game`

- **`npm run test:game`** is the game's own suite. It runs `node --experimental-strip-types --test` over `src/game/tests/**/*.test.ts`, with a tiny synchronous resolve hook (`scripts/game-test-loader.mjs`, registered by `scripts/game-test-register.mjs` via `module.registerHooks`) that maps the `@/...` alias to `src/...` and adds `.ts`/`.tsx`/`/index.ts`. No extra test dependencies; tests live inside `src/` so `npm run typecheck` covers them too.
- **`npm test`** is the workspace template suite (`scripts/**/*.test.mjs` and `src/lib/**`). Several of those tests assert the Grok sandbox template (`.grok/` skills, platform chrome, app-env wrapper) and **fail in a plain checkout** where those sandbox files are absent. They are unrelated to the game and are intentionally left untouched. Because the script chains both halves with `&&`, a failure in the template half also skips the `src/lib` half.

See [`docs/TESTING.md`](docs/TESTING.md) for the test-file map and how to add a test.

## Controls

**Citadel**

- Click a hero on the canvas (or in the dossier) to select them; click a facility pad or use the bottom action rail (Tower, Summon, Shift, Memorial, Synthesis, Promotion, Smithy, Gift, …) to act.
- `Shift` advances 8 in-world hours: charges rations, applies station work, trains skills, heals in the infirmary, and triggers a free emergency levy if the roster falls under 3 while gold is under 800.
- On mobile the bottom action rail scrolls horizontally with a visible edge fade — every action stays reachable.
- `Esc` closes the top overlay.

**Combat**

- Your squad auto-battles; you spend **Command Energy (CE)** (max 100, regenerates 4/s).
- **Tap / hold-drag the battlefield:** holding slows time (5 CE to engage, then 8 CE/s, simulation runs at 25 % speed); dragging draws an arrow and releasing issues an order to the selected hero (25 CE); a short tap is a rally at that point (40 CE).
- Buttons: **Rally** (40 CE, clears panic and calms heroes in the ring), **Focus** (30 CE, squad focus-fire order), **Tonic** (uses a crafted field tonic on the weakest hero), **Evacuate** (80 CE, opens a 4-second portal — only heroes inside it escape, every other deployed hero is lost).
- Refusals are derived from the hero's state, cost no CE and are logged for the debrief:
  - `[Panicked]` — stress above 78 with composure below 40
  - `[Distrusts Master]` — loyalty below 32 with composure above 58
  - `[Protecting Ally]` — a bonded ally is below 30 % HP and the arrow pulls away from them
- Stress climbs in combat from heavy blows, low HP, terror and seeing allies fall; psych attributes move, and a low-composure hero can tip into panic mid-fight. Injuries are earned, not rolled blindly: heroes ending a victory at ≥ 70 % HP are safe, 35–70 % can take a light injury, below 35 % or surviving a defeat takes a heavy one (max 3 per hero). Zero weapon durability means fighting improvised (about ×0.6 attack and extra stress).

## Prototype 0.1 scope

**Authored Goblin Frontier (floors 1–3)**

| Floor | Title | Objective | Timer | Enemies | Gold |
| --- | --- | --- | --- | --- | --- |
| 1 | Mud Trench | Annihilation | 150 s | 4× Goblin Scrapper, 1× Goblin Slinger | 180 |
| 2 | Palisade Road | Annihilation | 160 s | 3× Scrapper, 2× Slinger, 1× Goblin Shaman | 260 |
| 3 | Chieftain's Stake | Boss subjugation | 180 s | Hobgoblin Chieftain (boss) + 2× Hobgoblin Brute + 1× Shaman | 480 |

**100-floor continuation:** floors 4–100 are built from ten zones (Mud Trench → Reverse Gate). Every 10th floor is a boss/subjugation floor with the zone boss flagged `boss: true`; every 5th floor (not boss) fields the zone elite; regular floors rotate annihilation / siege / escort / infiltrate; every 7th floor hides a Reliquary mimic.

**Systems**

- **Difficulties:** Standard ×1, Hardcore ×1.25, Unmeasurable ×1.45 enemy HP/ATK; Unmeasurable guarantees a Fallen Ranker anomaly on the first pull.
- **Recruitment:** Normal banner (gold) and Advanced banner (gems); hero ids are unique, names are composed from shared phoneme sets with no duplicates across 1,000 pulls.
- **Citadel:** stations (training, smithy, mess, alchemy, tactics, infirmary), terraces, gifts, sparring, facility upgrades, crafting/books, pacts and comfort, enshrining relics.
- **Injuries, growth and fusions:** earned injuries with `treatOne`/infirmary/mend kits; combat victory grants survivors XP and level-ups grant deterministic archetype-weighted stat growth; eight fusion recipes (the original five — Sword-Shield, Gale Sniping, Advanced Formula, Pierce-Point, Indomitability — plus Phantom Step, Dragon Slayer and Intermediate Sword), each with a combat effect, resolved in one ordered `applyFusion` pass.
- **Synthesis:** irreversible sacrifice of fodder into a host (45 % of fodder stats, +20 × fodder level XP, −14 sanity and +11 lobby panic per fodder, relic per fodder).
- **Promotion trial:** level-capped, stone-costed blackout trial; telemetry-only overlay; success raises a star and wakes the engraving, failure buries the hero.
- **Deterministic combat:** fixed 1/60 s simulation step with accumulator and pure per-(seed, tick, unit) RNG streams, so slicing a battle at 30, 60 or 144 Hz yields the same outcome. Extraction pays half gold and 60 % XP and **does not** advance `highestFloor`; only a clear does.

## Architecture map

```text
src/game/
  types.ts            Shared contracts (GameSnapshot, Hero, CombatState, ...)
  balance.ts          Currencies, banners, CE costs, tuning constants, growth tables, facility meta
  rng.ts              SplitMix64 + isolated named streams (BANNER, FLOOR, ATLAS, HERO, CBT, ...)
  content/            Static data: dimensions, phonemes, professions, skills/fusions, engravings,
                      monsters, authored floors, zones, gifts, facilities, recipes, Iselle steps
  sim/                Pure simulation modules (return new snapshots, never mutate inputs):
                      newGame, atlas, heroes, gacha, bonds, clock, economy, lobby, citadel,
                      fusion, classes, injuries, engrave, memorial, synthesis, promotion,
                      relations, craft, save, offline, tower, combat, commands
  store.ts            zustand store wiring every action to the sim, persisting after mutations
  tests/              node:test suites + helpers (covered by `npm run typecheck`)
  CONTRACT.md         Historical Prototype 0.1 file contract (partially superseded by code)
src/components/game/  React UI: BootScreen, TelemetryBar, CitadelStage, CombatStage,
                      DebriefPanel, HeroDossier, overlays, panels, audio/UI helpers
src/routes/, src/lib/ TanStack Start shell and platform helpers
scripts/game-test-loader.mjs / game-test-register.mjs   Headless test resolve hook
docs/IMPROVEMENTS.md  Improvement-pass brief and ownership map
docs/TESTING.md       Test runner notes and test-file map
```

All game rules live in `src/game/sim` as pure functions over `GameSnapshot`. The UI reads the store; the store calls the sim; tests call the sim (and a few store actions) headlessly.

## Save / ironman notes

- The save is **ironman**: one slot in `window.localStorage` under `moebius-ironman-v1`. Every store mutation persists; during a live raid `store.combatTick` also writes at least twice per simulated second, so refreshing mid-fight resumes the raid. Force-closing between the last bucket write and the end of a fight rewinds at most that fraction of a second.
- **No manual saves, no rewind, no cloud sync.** Clearing site data / using a private window starts a fresh account; the seed determines the atlas and all streams.
- `sim/save.ts` `normalize()` accepts unknown or partial JSON and repairs it into a coherent `GameSnapshot` (heroes, relics, facilities, dimensions, relations, log, party, deeds, library, fodder ids, bag, combat/debrief/promo state, numbers clamped, references filtered, duplicate hero ids reassigned, missing fields defaulted) without throwing. `fromDisk()` returns `null` for missing, non-JSON, wrong-version or seed-less saves; `toDisk()` swallows quota/privacy errors and is a no-op outside the browser.
- **Offline catch-up:** 1 real hour = 3 in-world hours, capped at 24 real hours (72 in-world hours = 9 eight-hour shifts). Shifts pay rations, train, feed and heal as assigned; catch-up **stops before a starvation wipe** (if gold cannot cover the next ration it stops with a bad log line and never kills anyone) and always updates `lastSeen`.

## CI

`.github/workflows/prototype.yml` runs on push to `main`/`master`, pull requests and manual dispatch: checkout → setup Node → `npm ci` → `npm run typecheck` → `npm run test:game` → `npm run build`, plus a small dispatch-note job for `workflow_dispatch`.

## Known limits

- Prototype 0.1: systems are broad but shallow; balance and pacing are still being tuned, and the 100-floor continuation is procedural rather than authored.
- Browser-only single-player: no accounts, no server-authoritative saves, no cross-device sync; losing `localStorage` loses the run.
- `npm test` includes Grok-sandbox template tests that need `.grok/` and platform files; they fail in a plain checkout and are not part of the game's checks — use `npm run test:game`.
- The README's combat/balance numbers describe the current prototype; `src/game/balance.ts` is the source of truth.
- UI is English-only, desktop + mobile web (verified around 390 × 844 and 1440 × 900); no native app, no gamepad support.
