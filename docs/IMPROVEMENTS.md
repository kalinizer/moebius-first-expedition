# Prototype 0.1 — Improvement Pass (working brief)

Source of truth for design intent: `attachments/Pasted text.txt` (the Master-POV GDD), `src/game/CONTRACT.md` (older, partially superseded by the 100-floor commit), and the current code + `src/game/types.ts`.
Where CONTRACT.md and the current code disagree, the code is real and the GDD is the target.

## Baseline audit (what is actually wrong today)

1. **Crash (fixed in lead commit)**: `SynthesisPanel`, `PromotionOverlay`, `TowerPanel`, `RelationsPanel` used `useGame((s) => s.heroes.filter(...))`; zustand v5 + React 19 treats the fresh array as a changed snapshot and loops forever ("Maximum update depth exceeded"). Fixed by selecting `state.heroes` and filtering in render.
2. **Combat is over in 2–7 seconds.** Headless runs of Floors 1–6 across 8 seeds clear everything with zero training in 2–7 s per floor. No time for Tactical Slow-Mo, arrows, rallies.
3. **Injuries are not damage-driven.** Every surviving hero rolls a 45 % injury chance after every fight, even at full HP. Squads accumulate 2–3 injuries each within a few floors.
4. **Floors 1–3 ignore the authored Prototype 0.1 gate.** `buildFloor` uses `objectiveFor(floor)` = `OBJECTIVES[floor % 5]`, so F1 = siege, F2 = escort, F3 = infiltrate; no boss until floor 10. `content/floors.ts` (Mud Trench, Palisade Road, Chieftain's Stake) and `MONSTERS` are unused by the tower.
5. **Combat gives no XP; level-ups give no stats.** Only training shifts grant XP, and `bumpLevel` only changes `level`/`xp`. Player power growth is nearly flat outside promotions/smithy/synthesis.
6. **Psychological model barely fires in combat.** Stress only falls (rally), never rises from wounds or ally deaths; sanity never moves in combat; `[Panicked]` / `[Distrusts Master]` / `[Protecting Ally]` only fire if a hero entered the fight already over the threshold.
7. **Weapon durability has no effect.** At 0 durability nothing changes in combat.
8. **Only 5 fusion recipes**, none with an explicit combat effect beyond the `fusions` log.
9. **Facility upgrades are cosmetic** except Barracks (housing) and Training Yard (XP multiplier).
10. **Extraction counts as clearing a floor**: `highestFloor` advances on `extract` (evacuation) as well as victory.
11. **Frame-rate-dependent combat RNG**: `rngFromMaster(seed, "CBT", floor(elapsed * 20))` is re-seeded from wall-clock-derived elapsed and consumed sequentially per frame, so 30 fps and 144 fps can produce different outcomes. No fixed-step accumulator.
12. **No game tests.** `npm test` only runs platform/sandbox template tests (4 of which fail in a plain checkout because `.grok/` is absent). CI runs typecheck + build only.
13. **Save hardening**: `fromDisk` trusts any JSON with `version: 1` + `seed`; `normalize` patches a handful of fields. A corrupt/partial save can throw inside components. Mid-raid state is deliberately not saved until the fight ends (force-close rewinds the raid).
14. **UI gaps vs. GDD**: combat HUD has no boss HP bar, no CE arc/gauge (CE is a text line), no squad cards with durability/stress, no first-fight hint, slow-mo makes a full-screen 8 % cyan wash but no scanline framing; Promotion overlay draws a bar instead of an ECG; Synthesis has no explicit confirm step; Escape does not close overlays; mobile bottom rail is an unlabeled horizontal scroller; overlays rely on the browser scrollbar.

## File ownership (three parallel agents — do not edit files you do not own)

| Agent | Owns |
| --- | --- |
| **sim-balance** | `src/game/balance.ts`, `src/game/types.ts` (additive/optional fields only), `src/game/store.ts`, `src/game/sim/{combat,commands,tower,heroes,injuries,fusion,classes,engrave,economy}.ts`, `src/game/content/{skills,floors,zones,monsters,professions}.ts` |
| **ui-polish** | `src/components/game/**`, `src/styles.css`, new files under `src/components/game/` |
| **quality-infra** | `src/game/sim/save.ts`, `src/game/sim/offline.ts`, new `src/game/tests/**`, new `scripts/game-test-*.mjs`, `package.json` (scripts only), `.github/workflows/prototype.yml`, `README.md`, `docs/**` except this file |
| **lead** | `src/game/sim/{newGame,gacha,citadel,craft,relations,lobby,synthesis,promotion,memorial}.ts`, `src/game/content/{dimensions,engravings,gifts,iselle,recipes,phonemes,facilities}.ts`, integration, final verification. Lead may touch anything at integration time. |

Rules for everyone: no `any`, strict TS, no TODOs/placeholders, never weaken existing behaviour to make a check pass, do not run `npm run build` (the lead does the final build), do not commit. Keep `npm run typecheck` green for your files. If you need a change in a file you do not own, note it in your final report instead of editing it.

## Target behaviour

### sim-balance

- **Authored Goblin Frontier floors 1–3** from `content/floors.ts` + `content/monsters.ts`:
  - F1 "Mud Trench", annihilation, 150 s, 4× goblin_scrapper + 1× goblin_slinger, 180 gold.
  - F2 "Palisade Road", annihilation, 160 s, 3× scrapper + 2× slinger + 1× shaman, 260 gold.
  - F3 "Chieftain's Stake", boss (subjugation), 180 s, hob_chieftain + 2× hob_brute + 1× shaman, 480 gold. Boss flagged `boss: true`, shown as boss bar in UI.
  - Difficulty scaling: standard ×1, hardcore ×1.25, unmeasurable ×1.45 on enemy HP and ATK (as today).
  - Floors 4–100: procedural via zones. `subjugation` only on boss floors (every 10th); elite on floors ≡ 5 (mod 10); regular floors rotate annihilation / siege / escort / infiltrate. Boss floors must always contain the zone boss with `boss: true`; floor 100 keeps the final boss.
- **Pacing**: a normal F1/F2 clear lasts roughly 25–75 s, F3 boss roughly 45–110 s. Starting 5 levy heroes on standard clear F1 and F2 with no commands (auto-battle) in headless fixed-step runs across many seeds, and F3 is a genuine fight (decisive win or loss, deaths/injuries possible, never a timeout loop). No fight should resolve in under ~10 s. Tune speeds, cooldowns, HP, damage, enemy stat lines, and reward values; keep CE costs as specified (slow-mo 5 + 8/s, arrow 25, rally 40, evacuate 80) and all existing API shapes.
- **Injuries are earned**: no injury roll for heroes who end at high HP; e.g. hp ≥ 70 % → none; 35–70 % → ~30 % light injury; < 35 % or surviving a defeat → guaranteed heavy injury (+ stress). Max 3 injuries per hero.
- **Level growth**: on level-up grant archetype-weighted stat growth (deterministic, no RNG) so training/XP translates into combat power; combat victory grants XP to surviving participants (include it in the debrief/highlights and `log`). Keep level cap by star rank.
- **Psychological dynamics in combat**:
  - stress climbs when a hero is below ~35 % HP, takes a heavy blow, or sees an ally fall; a bonded ally's death also cuts sanity (−8 … −15) and spikes stress; sane/rallied heroes recover.
  - Refusals stay derived at runtime: `[Panicked]` (stress > 78 && composure < 40), `[Distrusts Master]` (loyalty < 32 && composure > 58), `[Protecting Ally]` (bonded ally < 30 % HP and the arrow pulls away). Because stress now moves, these tags must be reachable mid-fight; refused orders log `refuses [Tag]` so the debrief picks them up. Refusals cost no CE (current behaviour) — keep that.
- **Weapon durability**: at ≤ 0 durability a hero fights improvised (attack × ~0.6) and gains extra stress; after-action durability loss stays; forging/repair restores to 100.
- **Fusion recipes**: grow to 8 total with unique ids; keep existing ids (`sword_shield`, `gale`, `formula`, `pierce`, `indomitable`) and add e.g. `phantom_step` (dagger + stealth 8/8), `dragon_slayer` (indomitable + pain), `intermediate_sword` (sword_shield + sword). Chained recipes must work in one `applyFusion` pass (ordered). Each fused / indomitable-style skill should have a small combat effect (e.g. sword_shield: −12 % damage taken; gale: +15 % ranged damage; formula: +15 % magic damage; pierce: ignores part of enemy DEF; indomitable: halves stress gain; phantom_step: +evasion/dodge; dragon_slayer: bonus vs bosses; intermediate_sword: extra attack damage). Keep effects deterministic.
- **Determinism**: fixed-step simulation inside `stepCombat` (accumulate realDt, run fixed ticks, carry remainder; optional `accum` field on `CombatState`). Combat RNG must be a pure function of (seed, tick index, unit index) — no sequential per-frame consumption. Slicing the same battle at 30/60/144 Hz must give identical outcomes (status, survivors, HP within tiny float tolerance). `mid-raid save`: in `store.combatTick`, persist to disk periodically during a live fight (e.g., when the half-second bucket of `elapsed` changes) so a refresh resumes the raid.
- **Extraction ≠ clear**: advancing `highestFloor` only on `victory` (not `extract`, not daily). Gold on extraction should be reduced vs. a clear (e.g., defeat-rate scrap or 50 % of victory gold).
- Keep `store.ts` actions wired; add new actions only if needed. Do not break UI imports: `CombatStage` uses `combat.units`, `rally`, `portal`, `slowMo`, `ce`, `timeLeft`, `title`, `objective`, `log`, `fusions`; `TowerPanel` calls `buildFloor(seed, floor, difficulty)` and reads `.zone`, `.objective`, `.title`, `.time`, `.gold`, `.spawns`, `.bossName`; `DebriefPanel` reads `debrief.{floor,title,victory,highlights,gold,renown,deaths,injuries,fusions}`. Additive fields are fine; never rename/remove existing ones.

### ui-polish

Everything in `src/components/game/**` + `src/styles.css`. Work against the existing store API (`useGame`) and current types; Agent sim-balance only adds optional fields. No sim/store edits.

- **Global**: Escape closes the top overlay (call `closeOverlay`); focus-visible styles for keyboard; overlays scroll within `max-h` without page overflow; consistent token usage (`bg-bg`, `bg-surface`, `bg-elevated`, `text-fg`, `text-muted`, `text-cyan/gold/emerald/crimson/violet`, `border-line`, `font-display/mono/sans`); `type="button"` and ≥ 48 dp targets on every interactive control; no emoji, lucide icons only, no arbitrary hex in `className`.
- **CitadelStage**: richer canvas scene (three legible terraces with labels: Lower Courtyard / Middle Terrace / High Keep; stairs; facility pads with distinct tinted outlines and compact names; hero sprites built from `hero.palette` + `look` with selection ring, station/status pips — red stress pip ≥ 70, anomaly violet reticle, anvil spark for smithy, etc.); bottom action dock usable on mobile: primary actions first (Tower, Summon, Shift), the rest grouped/scrollable with a visible edge fade or chevron so users know it scrolls; keep every rail action reachable. Canvas hit-testing must stay in sync with the drawing.
- **CombatStage**: top HUD with floor/title, objective display name (capitalised: Annihilation, Siege Defense, Escort, Infiltration, Boss Subjugation), large countdown timer, boss HP bar when `combat.bossName` matches a living boss unit, CE gauge (bar/arc) with slow-mo state; squad strip with per-hero HP, stress/durability hints and tap-to-focus; action buttons (Rally 40, Focus 30, Tonic, Evacuate 80) disabled when CE/tonics insufficient; a one-line gesture hint ("Hold + drag: slow-mo arrow · Tap: rally"); refusal chips drawn over units (existing) and aggregated in a status row; slow-mo cyan frame/scanline treatment; keep rAF loop and existing store calls intact.
- **PromotionOverlay**: hero list shows eligibility and a reason when blocked (level vs `starCap(star)`, star ≥ 6, stones < `PROMO_STONE_COST[star]`); blackout monitor draws a real ECG polyline on a canvas from `promo.heart` samples over time (no animation lib), shows heart/mana numbers, elapsed timer, scrolling telemetry logs, `[CAMERA SIGNAL BLOCKED]`; on resolve show success/death clearly with the door-opening line.
- **SynthesisPanel**: forecast (sum of fodder attributes × 0.45 transferred, sanity loss 14 per fodder, lobby panic, skill fragment) and a two-step confirm ("Arm sacrifice" → "Confirm irreversible synthesis"); clear crimson warning.
- **HeroDossier**: readable skill names via `SKILLS` (fused skills too), engraving blurb via `ENGRAVINGS`, station & terrace highlight, injuries/durability bars, origin memory, quick actions kept.
- **TowerPanel**: boss/elite/objective badges, enemy preview, reward/drop summary, floor pager for 10-floor decades, party selector, disabled Deploy when floor is sealed (`floor > highestFloor + 1`, `highestFloor` starts at 0), hall upgrades with level, cost, cap and effect text (look up `FACILITY_META`; the hall list shows all facilities).
- **SummonPlaza / GiftPanel / CraftPanel / Relationships / Memorial / Codex / Smithy / Debrief**: tighten layout/overflow on 390 px, show costs vs. current resources, disabled states with a reason, debrief highlights as a compact timeline, Smithy sweet-spot feedback. Codex (`CodexPanel`) can list dims/engravings; keep existing behaviour.
- Verify with Playwright against the running dev server at `http://127.0.0.1:8080` (desktop 1440×900 and mobile 390×844) and save QA screenshots under `/tmp/opencode/shots-ui/`. Check `document.documentElement.scrollWidth <= innerWidth`, no console errors, every button ≥ 44 px, overlay usable without clipping. Write your throwaway QA scripts under `/tmp/opencode/`, not in the repo.

### quality-infra

- **Game test runner**: `npm run test:game` that runs `node --experimental-strip-types --test` over `src/game/tests/**/*.test.ts` with a tiny resolve hook mapping `@/...` to `src/...` (+ `.ts`) and registering via `module.registerHooks` (Node 26) in a register script (so no deprecation warnings). Keep the test files inside `src/` so `npm run typecheck` covers them. Do not break the existing `npm test` script or its platform tests.
- **Tests to write** (grouped files, node:test + node:assert/strict, no external test deps):
  - RNG/seed isolation: stream `"BANNER"` pulls don't shift `"FLOOR"`/`"ATLAS"`/`"HERO"` results; SplitMix64 known first outputs; gacha rate sanity over 20k pulls per difficulty/banner within tolerance; zero duplicate hero ids/names across 1,000 pulls.
  - Atlas/heroes/bonds: 48 unique world ids and names; hero fields stay in range; anomaly guarantees in unmeasurable; `linkBonds` creates bonds/feuds without self-links.
  - Synthesis: host gains, fodder permanently dead and relic created, sanity −14 per fodder, lobby stress +11 per fodder, max 3 guard; refusing without fodder.
  - Promotion: refusal reasons (level, stones, star), stones deducted, blackout logs grow, telemetry bounds, success stars up + origin memory + engraving awake, failure = dead + relic, resolved stays resolved.
  - Injuries: clean full-HP victory yields no injuries; low-HP survivor can roll one; max 3; `treatOne` removes one.
  - Refusal tags via `withArrow` (panicked, distrusts, protecting ally) and CE deduction rules; rally/evacuate/slow-mo costs.
  - Anti-softlock levy: roster < 3 and gold < 800 after `advanceShift` produces a free new living hero with no duplicate id; housing cap respected.
  - Offline catch-up: cap 24 real hours (≤ 72 in-world hours = 9 shifts), stops before starving heroes, moves the clock.
  - Save robustness: `fromDisk` returns null for garbage/missing/wrong-version; `normalize` repairs partial legacy objects (missing bag/relations/party/heroes fields) and never throws; localStorage write failure is swallowed.
  - Tower structure: floors 1..100 each build with a non-empty spawn list, valid objective, positive time limit; floors 1–3 match the authored gate (F1/F2 annihilation, F3 boss with Hobgoblin Chieftain); floors 10/20/.../100 are boss floors; every floor has at least one `boss: true` spawn on boss floors.
  - Combat invariants (target behaviour, see sim-balance): F1/F2 clearable on standard with starting 5 in fixed-step headless runs; F3 boss decisive; fight duration bounds (≥ 10 s, ≤ time limit); determinism across 30/60/144 Hz slicing; extraction does not advance `highestFloor`; combat XP granted on victory; durability 0 lowers damage; weapons/fusions; `[Panicked]` reachable dynamically.
  - End-to-end headless prototype loop: new game → levy → training shifts → F1 → F2 → F3 → debrief → enshrine → promotion → synthesis, asserting gold/roster/relic invariants and zero exceptions.
- **Harden `save.ts`** (`normalize` must accept unknown/partial input and return a coherent `GameSnapshot`, guarding arrays/objects/numbers; `fromDisk` validates shape; version stays 1) and **`offline.ts`** (cap 24 real h, ≤ 9 shifts, never kills, stops before a starvation wipe, sets `lastSeen`; safe on missing fields). Keep exports unchanged.
- **CI**: add `npm run test:game` to `.github/workflows/prototype.yml` between typecheck and build.
- **README**: rewrite for a human: what the game is, how to run (`npm run dev`, `npm run build`, `npm run typecheck`, `npm run test:game`), the Prototype 0.1 scope (3-floor Goblin Frontier, 100-floor continuation), controls, architecture map, save/ironman notes, and known limits (e.g., `npm test` includes Grok-sandbox template tests that need `.grok/`).
- If your tests fail because sim-balance has not landed a target behaviour yet, leave the test in place, mark it clearly in your report (file + test name), and report the failure — the lead will reconcile.

## Definition of done (lead)

`npm run typecheck`, `npm run test:game`, `npm run build` pass; Playwright desktop + mobile journey has zero console errors, no horizontal overflow, ≥ 44 px buttons; the Prototype 0.1 loop (new game → pull → train → F1–F3 with boss → debrief → memorial → promotion → synthesis) works end to end.
