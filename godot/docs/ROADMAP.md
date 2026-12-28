# Post-Prototype 0.1 roadmap — Moebius: First Expedition

Status: **planning document** (2026-12-28). Nothing in Phases 1–7 is implemented or promised for
Prototype 0.1; Prototype 0.1 is the gate defined in `AGENTS.md` §3 and the GDD Part XVI
(one three-terrace settlement, 5–8 recruits, Goblin Frontier Floors 1–3 through the Floor 3
Hobgoblin Chieftain, the Promotion trial, the Synthesis sacrifice, permadeath + Memorial
Archive, and the Ironman save). Floors 4–100, the Crack of Time & Space, Trainee Dispatch,
7★ / Exceed / Book of Reverse Heaven, the full skill catalogue, localisation and live ops are
expansion scope.

Design intent: `../attachments/Pasted text.txt` (GDD Parts II, VI, X, XI, XV, XVI, Node 10,
Post-Prototype Expansion Roadmap). Contracts: `docs/CONTRACTS.md`. Performance gates:
`docs/DEVICE_PROFILING.md`. Data schemas: `docs/DATA_SCHEMAS.md` (T4). Exporting: `docs/EXPORTING.md` (T15).

---

## 0. Baseline and feature-gate index

Prototype 0.1 ships with expansion scaffolds in place and locked. Every gate below is real code
or data in the repository at the time of writing; "Phase" is where it is promoted.

| Gate / touchpoint | File and symbol | Prototype 0.1 value | Promoted in |
| --- | --- | --- | --- |
| Crack of Time & Space master gate | `core/endgame/RiftRaidManager.gd` → `const PROTOTYPE_EXPANSION_ENABLED := false`, static `expansion_enabled` (exported/imported via `export_state()` / `import_state()`, reset by `reset_state()`) | `false`; tests flip `expansion_enabled` only in-process | Phase 2 |
| Crack unlock condition | `RiftRaidManager.UNLOCK_MASTER_LEVEL = 20`, `is_unlocked(citadel)` = `expansion_enabled and citadel.master_level >= 20` | Always locked | Phase 2 |
| Crack facility | `data/facilities.json` → `crack_of_time_space`: terrace 4 (Apex Spire), `build_cost 50000`, `upgrade_cost_base 25000`, `max_level 10`, `prototype_max_level 0`, `requires_master_level 20`, `expansion_only true`, effects `{trainee_dispatch_gems: 500, trainee_min_level: 15, trainee_min_star: 2, dispatch_slots_per_week: 1}` | Unbuildable; `CitadelState.upgrade_facility()` rejects `expansion_only` / level 0 caps | Phase 2 |
| Rival roster | `RiftRaidManager.generate_rivals(count = 24)` — stream `"RIVALS"` (GDD Stream 5), `RIVAL_COUNT = 24`, `DOCTRINES`, `RIVAL_HANDLES`, `RIVAL_TITLES`, `RIVAL_EMBLEMS`; returns `rival_id "RIVAL-%02d"`, `name`, `emblem`, `doctrine`, `renown` | Callable in tests; no UI, no raids | Phase 2 |
| Rival catalog (wave-2 data) | `data/rival_masters.json` → `version`, `doctrines[6]`, `emblems[8]`, `rivals[24]` (`R01`..`R24`, `name`, `emblem`, `doctrine`, `renown`, `tagline`) | Present; not yet read by code — differs from the generator (see §11) | Phase 2 |
| Rift entry | `RiftRaidManager.start_rift_raid(citadel, rival_id)` → locked reason, or `{ok, rival_id, rival, rift_key}` using `RIFT_STREAM_TAG = "RIFT"` and `SeedManager.derive_key("RIFT", index)` | Locked | Phase 2 |
| Rift state persistence | `RiftRaidManager.export_state()/import_state()`; `GameController.rift_manager_state` (saved in `export_state()` at `"rift_manager_state"`), currently an empty placeholder dict not yet delegated to the manager | Unwired | Phase 2 |
| Trainee Dispatch eligibility | `RiftRaidManager.can_dispatch_trainee(citadel, hero)`: unlocked, alive, `level >= TRAINEE_MIN_LEVEL (15)`, `star_rank >= TRAINEE_MIN_STAR (2)`, slot free, hero in living roster | Locked | Phase 3 |
| Trainee Dispatch commit | `RiftRaidManager.dispatch_trainee(citadel, hero_id)`: `TRAINEE_DISPATCH_GEMS = 500`, `DISPATCH_INTERVAL_IN_WORLD_DAYS = 3`, `DISPATCH_INTERVAL_IN_WORLD_HOURS = 72.0`, `NO_DISPATCH_SENTINEL = -999.0`; removes hero, sets `alive = false`, +500 gems, updates `CitadelState.last_dispatch_in_world_hour`, records `dispatch_state {last_dispatch_in_world_hour, dispatched_ids, total_dispatched, active_rift}`, emits `EventBus.state_changed` | Locked; no UI surface | Phase 3 |
| Book of Reverse Heaven / 7★ gate | `core/endgame/ReverseHeavenQuest.gd` → `const FEATURE_ENABLED := false`, static `feature_enabled` (reset by `reset_state()`), `REQUIRED_FLOOR = 100`, `REQUIRED_STAR = 6`, `REQUIRED_LEVEL = 99`, `ASCENDED_STAR = 7`, `EXCEED_SKILL_ID = "exceed"`, `LOCKED_REASON = "Post-Prototype Expansion"` | Locked; `status()` returns `{unlocked: false, reason: "Post-Prototype Expansion", floors_cleared, floors_required: 100, book_unlocked: false}`; `can_ascend()` always `{ok: false}` | Phase 4 |
| Ascension | `ReverseHeavenQuest.ascend(citadel, hero)`: sets `star_rank = 7`, `growth_ceiling >= 7`, grants skill `"exceed"`, clamps psych, emits `state_changed` | Unreachable | Phase 4 |
| Star / level caps | `core/hero/HeroData.gd` → `STAR_RANK_MAX = 7`, `STAR_LEVEL_CAPS = [10, 25, 45, 70, 90, 99, 999]`, `level_cap_for_star()`, `is_exceed()` (`star_rank >= 7`) | Caps exist for data/save round-trips | Phase 4 |
| Promotion star cap | `core/citadel/PromotionEngine.gd` → `MAX_STAR = 6` ("No further star is open in this prototype.") | 6★ max through the Promotion Chamber | Stays 6; 7★ only via Phase 4 |
| Exceed combat skill | `data/skills.json` recipe `exceed` (achievement: `berserk 6`, `composure 5`, `pain_tolerance 10`; trigger counter `bonded_ally_deaths >= 1`; effects `damage_mult 1.25`, `stress_gain_mult 0.0`, `sanity_loss_immune 1`; grants `exceed_zero_sanity_rage`) | Live recipe; same id as `EXCEED_SKILL_ID` (see §11) | Phase 4 |
| Skill data | `data/skills.json`: 15 base skills with counters + 8 recipe entries (`kind` base/fused/achievement), 8 ordered recipes; `SkillFusionGraph.load_data/check_fusions/effects_for/skill_effect`; effect keys consumed today: `damage_mult`, `physical_damage_mult`, `ranged_damage_mult`, `magic_damage_mult`, `damage_taken_mult`, `armor_pierce`, `evasion`, `stress_gain_mult`, `dragon_damage_mult`, `sanity_loss_immune` (`dragon_slayer` also declares `status_immune`) | Prototype subset | Phase 5 |
| Floor content | `data/floors_1_20.json` (authored Floors 1–20; Boss floors 3, 5, 10, 15, 20: Hobgoblin Chieftain, Hobgoblin Warlord ×2, Drake Matriarch, Half-Black Dragon); `TowerGenerator.gd` (`DATA_PATH`, `MAX_FLOOR = 100`, `MAX_AUTHORED_FLOOR = 20`, `ZONE_INFO` 3..10) + `MonsterFactory.gd` (`DATA_PATH`, `floor_scale`, `procedural_template_ids`) build Floors 21–100 procedurally | Floors 1–3 are the Prototype 0.1 gate; 4–100 build but are expansion content | Phase 1 (+ daily dungeons) |
| Floor catalog 21–100 (wave-2 data) | `data/zones_21_100.json` → `version`, `notes`, `monster_templates` (33), `zones[8]` (zone_index 3..10: Frozen Bastion 21–30 → Moebius Throne 91–100; boss per zone, Floor 100 = `witness_of_the_gate`, "Witness of the Gate"); 80 floors total | Present; `TowerGenerator`/`MonsterFactory` do not read it yet (see §11) | Phase 1 |
| Catalog data (wave-2) | `data/gifts.json` (6), `data/injuries.json` (8; `hp_penalty` 14), `data/catastrophes.json` (6 catastrophes, 6 magics, 6 pigments, 3 factions), `data/codex_entries.json` (48: 10 `world_chronicle`, 12 `engraving_decipher`, 8 `moebius_intercept`, 10 `floor_tablet`, 8 `tower_bestiary`), `data/isle_lines.json` (onboarding + alerts; landing in wave 2), `data/rival_masters.json` | Present; UI/controller wiring partial | Phases 1–6 as noted |
| Save format | `core/save/IronmanSerializer.gd` → `SAVE_VERSION = 1`, atomic temp-file rename, SHA-256 `checksum(payload_json)`; `GameController.save_path = "user://ironman_slot_1.sav"`, `export_state()/import_state()` | v1 | Versioned per phase (§10) |

**Wave-2 catalog caveat.** `data/{zones_21_100,rival_masters,gifts,injuries,catastrophes,codex_entries,isle_lines}.json`
are being authored in parallel with this document (SWARM_PACK T1–T3). Run
`node godot/tools/validate_data.mjs` (T4) before wiring or citing them; treat the counts above
as observed at write time, not as frozen contracts.

---

## 1. Phase overview

| Phase | Theme | Version | Flips / lands | Depends on | Primary GDD anchor |
| --- | --- | --- | --- | --- | --- |
| 1 | Floors 4–100 content + Daily Dungeons | v0.2 | Catalog wired into `TowerGenerator`/`MonsterFactory`; Tower pager; daily dungeon data/entry | Prototype 0.1 gate; device baseline | Part XI, Part XVI (Nodes 5–6), Part II.5 |
| 2 | Crack of Time & Space + rival doctrines | v0.3 | `RiftRaidManager.PROTOTYPE_EXPANSION_ENABLED` → `true`; `crack_of_time_space` facility unlock; master level 20 progression; rival ladder + rift raids | Phase 1; device gates at 40 recruits; MultiMesh batching (this phase's entry) | Part II.6, Part XV.5, Part XX, Node 10 |
| 3 | Trainee Dispatch guardrails | v0.4 | Productise `can_dispatch_trainee` / `dispatch_trainee` with UI, ledger and extra soft-lock guardrails | Phase 2 | Part II.6 (Niflheimr), §7 guardrails |
| 4 | 7★ / Exceed / Book of Reverse Heaven | v0.5 | `ReverseHeavenQuest.FEATURE_ENABLED` → `true`; quest state persistence; ascension UI; Exceed semantics | Phases 1–3 | Part I.3–4, Part IX.3, Node 10 |
| 5 | Skill & recipe growth | v0.6 | 150+ skills/fusions, classes, Combat Shop books, effect vocabulary | Phase 4 (Exceed settled); DATA_SCHEMAS | Part IX.3, Part XVI |
| 6 | Localisation & accessibility | v0.7 | `res://locale/`, `tr()` coverage, font coverage, a11y controls and audits | Phases 1–5 content/text stabilised | Part VI.1/§4, Part XII, Part XVII |
| 7 | Live Ops | v1.0+ | Seasonal cadence, remote tuning, store releases, migrations, telemetry | Phases 1–6 shipped | Part VI.1, Part II.2, Part XI.1 |

Sequencing rules: (a) no phase starts while the Prototype 0.1 vertical slice is red
(`AGENTS.md` rules 7–8); (b) every phase ends with a `docs/DEVICE_PROFILING.md` report on the
gate devices — headless green is a precondition, not a pass; (c) data catalogs and code are
reconciled to one source of truth before a gate flips; (d) each phase bumps
`IronmanSerializer.SAVE_VERSION` only if the save payload changes, with a migration test.

---

## 2. Phase 1 — Floors 4–100 content + Daily Dungeons (v0.2)

**Scope**

- **Authored Floors 4–20** (`data/floors_1_20.json`): balance/tune the expansion floors
  (Goblin Trails → Half-Black Dragon on Floor 20; boss floors 5/10/15/20), hazards `flooded`
  and `dragon_flame`, drops (`lower_attribute_stone`, `drake_scale`).
- **Floors 21–100**: wire the authored catalog `data/zones_21_100.json` into the runtime or
  make it the validated spec for the procedural generator. Eight 10-floor zones: Frozen
  Bastion (21–30, `blizzard`), Cinder Foundry (31–40, `magma`), Clockwork Labyrinth (41–50,
  `shifting_walls`), Abyssal Mire (51–60, `abyssal_pressure`), Skyward Sanctum (61–70,
  `narrow_bridges`), Blood Coliseum (71–80, `crowd_frenzy`), Void Fracture (81–90,
  `reality_warp`), Moebius Throne (91–100, `celestial_guardians`). Boss on each zone's 10th
  floor (`rimecrown_castellan`, `furnaceheart_colossus`, `the_grand_escapement`,
  `the_hollow_tide`, `sunward_regent`, `the_red_emperor`, `the_unmirrored_king`,
  `witness_of_the_gate`); elite-led floor on ≡ 5 (mod 10); other floors rotate
  `Annihilation, Siege, Escort, Infiltration`; time limits 150–240 s; gems only on boss floors.
  Floor 100 "Witness of the Gate" is the gate to Phase 4.
- **Elite tier**: elite floors currently field the elite template among squad entries; add an
  explicit `is_elite` flag/definition and reward multiplier (×1.4) in `FloorBlueprint` /
  `MonsterFactory` if the catalog's `"elite"` field is adopted.
- **Hazards**: decide per hazard whether Phase 1 implements mechanics (blizzard stamina drain,
  magma armour checks, abyssal DEX penalty, reality-warp skill mimicry) or ships them as
  presentation-only tags; whatever is not mechanical must be labelled as such in the floor
  briefing so the catalog's implied difficulty is not misrepresented.
- **Daily Dungeons** (GDD Part XI.1, Part II.5): weekday-rotating compact dungeons with
  Attribute Stone / Promotion Material drop tables. New data `data/daily_dungeons.json`
  (planned: `weekday 0..6 → {blueprint template, drops, rewards}`), deterministic RNG via a
  new stream tag `"DAILY"` keyed by in-world day, reuse `CombatSimulator` with a generated
  `FloorBlueprint`, entry from the Tower overlay / citadel, capped rewards so it complements
  rather than replaces Tower farming.
- **UI**: `ui/hud/TowerOverlay.gd` pager across Floors 1–100 (zone headers, boss/elite
  badges, sealed-floor message), Garrison Patrol label/expected yield for floors
  `<= citadel.highest_floor` (already 50 % gold, 0 gems in `CombatSimulator`), daily dungeon
  tile.
- **Balance/telemetry**: per-bracket win rate under Standard/Hardcore/Unmeasurable; 100-floor
  headless soak (`TowerGenerator` + `CombatSimulator` auto-battle) confirming zero nulls,
  finite numbers and acceptable duration.

**Entry criteria**

- Prototype 0.1 gate green (`node godot/tools/godot-check.mjs`; two-phase headless, exit 0).
- `docs/DEVICE_PROFILING.md` baseline run filed for the gate devices (or the lead explicitly
  accepts a "no-device" baseline with its gaps listed).
- `validate_data.mjs` green on `data/floors_1_20.json` and `data/zones_21_100.json`; schema
  rows added to `docs/DATA_SCHEMAS.md`.
- Decision recorded on catalog-as-runtime vs catalog-as-spec, and on `attribute_stone` drop
  ids (§11).

**Feature-gate touchpoints**

- `core/tower/TowerGenerator.gd` (`DATA_PATH = "res://data/floors_1_20.json"`,
  `MAX_FLOOR = 100`, `MAX_AUTHORED_FLOOR = 20`, `ZONE_INFO`, `ROTATION`, `MODE_TIME_LIMITS`,
  `_build_procedural`), `core/tower/MonsterFactory.gd` (`DATA_PATH`, `floor_scale`,
  `procedural_template_ids`, `difficulty_multiplier`), `core/tower/FloorBlueprint.gd`.
- Data: `data/zones_21_100.json` (new `ZONES_PATH`), `data/floors_1_20.json`,
  `data/daily_dungeons.json` (new).
- `core/combat/CombatSimulator.gd`: drops (`attribute_stone` / `lower_attribute_stone` →
  `citadel.attribute_stones`, others → `citadel.materials`), Garrison Patrol reward rule,
  hazard hooks; `core/GameController.gd` (`start_expedition` validates `1..100` and
  `floor <= highest_floor + 1`).
- No Prototype 0.1 boolean gate covers Floors 4–100; the scope cap is a content cap only.
  If the lead wants a hard prototype lock, add one constant in `TowerGenerator` and test it
  in both states rather than hiding floors in the UI.

**Risks**

- **Double scaling**: `MonsterFactory.floor_scale()` grows 21+ floors (`1 + (floor-20) * 0.09`
  → ×8.2 at Floor 100) while the catalog's zone templates are already anchored at full strength
  (Frozen Bastion trash ≈ 130 HP / 19 ATK at Floor 21 → Moebius Throne ≈ 650 HP / 62 ATK at
  Floor 100, ×5). Applying both inflates Floor 100 enemies several-fold. Pick one scaling
  authority.
- **Drop id mismatch**: the catalog uses `attribute_stone`; `CitadelState.MATERIAL_KEYS` lists
  `lower_attribute_stone` and the dedicated `attribute_stones` counter. `CombatSimulator`
  already accepts both, but the drop table, `MATERIAL_KEYS`, the debrief and the validator
  must agree.
- **Catalog vs generator divergence** (titles, stats, rewards, drops drift between
  `zones_21_100.json` and `_build_procedural`).
- **Hazard mechanics** are absent from `CombatSimulator`; advertising hazards without effect
  misleads players.
- **Performance** at Floor 71–80 multi-wave squads and larger podiums; re-run device gates.
- 100-floor soak runtime/memory; Daily Dungeon reward inflation.

**Definition of done**

- Every floor 1–100 builds through `TowerGenerator.get_floor()`; Floors 4–20 match
  `floors_1_20.json`; Floors 21–100 match the chosen source of truth (catalog or documented
  generator parity), with boss floor 100 = `witness_of_the_gate`.
- `TestSimulation` adds: 100-floor structural soak (connected path, mode in
  `FloorBlueprint.MISSION_MODES`, boss floors contain boss, drops non-empty, drops use known
  ids, time limits in range, elite on ≡ 5, rewards monotonic), a deterministic auto-battle
  sample across each bracket, and a Daily Dungeon rotation test (7 weekdays, deterministic
  drops, bounded rewards). `TestUI`: Tower pager reaches 1–100 with ≥ 48×48 dp controls.
- `validate_data.mjs` green; `docs/DATA_SCHEMAS.md` updated.
- `docs/DEVICE_PROFILING.md` report filed for the new biomes (S1–S5, at least Tier B/F) with
  no new gate failures; new floors listed in the report's notes.
- Roadmap status updated (Phase 1 → shipped) and release notes written.

---

## 3. Phase 2 — Crack of Time & Space + rival doctrines (v0.3)

**Scope**

- **Master level progression to 20**: `CitadelState.master_level` currently starts at 1 and
  only round-trips through save data; there is no progression source in `core/`. Define one
  (e.g. renown thresholds, first-clear milestones, facility levels) capped by
  `CitadelState.MAX_MASTER_LEVEL = 20`, exposed in the telemetry bar (`Master · Rank N`), and
  tested. Without it `RiftRaidManager.is_unlocked()` can never become true in normal play.
- **Apex Spire facility**: promote `data/facilities.json → crack_of_time_space` to buildable
  (set `prototype_max_level` to its real cap, 10; relax `expansion_only` behind the Phase 2
  feature flag so Prototype 0.1 builds still reject it), terrace 4 "Apex Spire" pad in
  `ThreeTerraceCitadel`, 50,000 gold build + 25,000 × level upgrades, `requires_master_level: 20`.
- **Rival Masters**: reconcile `RiftRaidManager.generate_rivals(24)` with
  `data/rival_masters.json` into one source of truth (catalog as canonical data; code reads
  it, with stream `"RIVALS"` used where procedural variance is wanted). 24 rivals across six
  doctrines, 8 emblems, `renown`, `tagline`; deterministic renown drift per in-world day so
  the ladder lives without multiplayer.
- **Doctrine AI**: behavioural profiles for `P2W Tyrant`, `Synthesis Grinder`, `1★ Purist`,
  `Tactician`, `Cautious Veteran`, `Whale Synthesis Abuser` — squad composition bias, growth
  and synthesis behaviour, rift defence layout, renown drift. Each doctrine must be
  observably different in a deterministic test.
- **Rift raids**: `start_rift_raid()` briefing → seeded rift blueprint (`RIFT_STREAM_TAG`,
  `SeedManager.derive_key("RIFT", rival_index)`) → combat via the existing simulator and
  debrief; asynchronous single-player model (the rival is a deterministic snapshot, never a
  live opponent); entry cost/cooldown; rewards in renown, attribute stones and materials
  (bounded, no gems or a capped trickle); loss consequences defined (working assumption:
  rifts are incursions, not Tower floors — no `highest_floor` advance, no permadeath unless the
  design lead rules otherwise; record the decision in `CONTRACTS.md`).
- **Leaderboard**: local Moebius Ranking Board overlay (24 rivals + player sorter by
  renown), Archive access, rival dossier card with emblem, doctrine, tagline, rift status.
- **Persistence**: wire `RiftRaidManager.export_state()/import_state()` into
  `GameController.rift_manager_state` and the save payload; bump `SAVE_VERSION` with a
  migration from v1; `expansion_enabled` must default to `false` on a migrated v1 save until
  the Phase 2 release flag promotes it.

**Entry criteria**

- Phase 1 DoD met.
- Per-layer MultiMesh batching shipped and G3/G9 passing at 40 recruits (see
  `docs/DEVICE_PROFILING.md` §6) — Phase 2 raises housing toward 20+ and shows rival lobbies;
  the current per-hero 5-layer draw-call path cannot meet the ≤ 30 invariant.
- `data/rival_masters.json` passes the validator; emblem/doctrine/id format decision recorded
  (§11).
- Master level source designed and tested; save migration plan written.
- Prototype 0.1 device reports show no open FAIL.

**Feature-gate touchpoints**

- `core/endgame/RiftRaidManager.gd`: `PROTOTYPE_EXPANSION_ENABLED` (compile-time default),
  `expansion_enabled` (runtime, saved), `UNLOCK_MASTER_LEVEL = 20`, `is_unlocked()`,
  `RIVAL_COUNT = 24`, `DOCTRINES`, `RIVAL_EMBLEMS`, `RIFT_STREAM_TAG = "RIFT"`,
  `generate_rivals()`, `start_rift_raid()`, `export_state()/import_state()/reset_state()`.
  Ship with the constant `true` only in the Phase 2 release branch; tests keep toggling the
  mutable flag.
- `core/citadel/CitadelState.gd`: `upgrade_facility()` `expansion_only` /
  `prototype_max_level` / `requires_master_level` branches (`crack_of_time_space`),
  `master_level`, `MAX_MASTER_LEVEL`.
- `data/facilities.json → crack_of_time_space` (terrace 4, costs, effects).
- `data/rival_masters.json`.
- `core/GameController.gd` (`rift_manager_state`, `export_state`/`import_state`),
  `core/save/IronmanSerializer.gd` (`SAVE_VERSION`).
- `ui/hud/` new Rift/Leaderboard overlay, `render/citadel/ThreeTerraceCitadel.gd` Apex pad.

**Risks**

- **Data/code divergence** (`RIVAL-01` vs `R01`, 16 code emblems vs 8 catalog emblems, no
  `tagline` in code) — reconcile before any UI.
- **Master level inflation / absence** — no source exists today; inventing one late changes
  the whole economy.
- **Unbounded rift rewards** → gem/stone faucet inflation; cap and audit.
- **Save bloat**: 24 rival lobbies with rosters must stay compact (summary stats, not full
  heroes), and deterministic.
- **Housing explosion vs performance**: roster growth raises on-screen recruit counts → G1/G3
  re-gated at 40 recruits.
- **Scope creep into multiplayer/PvP** — GDD is explicit: local AI, asynchronous, single-player.

**Definition of done**

- With the release flag on and `master_level >= 20`, the facility builds on Apex Spire, the
  leaderboard lists 24 deterministic rivals matching `rival_masters.json`, and a rift raid runs
  from briefing to debrief with a debrief stored in `last_debrief`.
- Tests (`TestCore`/`TestSimulation`/`TestIntegration`): gate locked by default;
  `is_unlocked` false below level 20; 24 rivals deterministic, unique, matching catalog;
  each doctrine observably distinct; renown ladder ordering deterministic across days; rift
  rewards bounded; `export_state()/import_state()` round-trip including active rift; v1 → v2
  save migration; locked reasons unchanged for Prototype 0.1 tests not marked for the
  expansion.
- UI controls ≥ 48 dp with accessible labels; localisation-ready strings (Phase 6 will
  extract them).
- Device report: G1–G9 pass at S5 with 40 recruits (Tier B/F), new overlays included in S2,
  soak S6 passes.
- `docs/CONTRACTS.md` updated for the new manager APIs; roadmap status updated.

---

## 4. Phase 3 — Trainee Dispatch guardrails (v0.4)

**Scope**

- **Player surface**: "Dispatch Trainee" action in `ui/dossier/HeroDossierPanel.gd` (GDD Part
  XVII dossier quick commands) and/or a Rift/Leaderboard overlay panel: eligible hero list with
  Lv, star, role; explicit irreversible-confirmation dialog ("transferred to an allied
  mega-lobby; removed permanently from your roster; 500 gems"); refusal reasons shown verbatim
  from `can_dispatch_trainee()`.
- **Ledger**: a Dispatch Ledger (who, when in-world, level, star, profession, receiving
  doctrine) persisted in `dispatch_state.dispatched_ids` / `total_dispatched` with enough
  detail for UI; surface next contract slot time from `last_dispatch_in_world_hour`.
- **Guardrail hardening** (keep the existing rules and add the missing ones):
  - existing: expansion unlocked (`is_unlocked`, Master Lv 20+); alive; Lv ≥ 15; 2★+; one
    contract per 72 in-world hours (3 in-world days = 1 real day under 1:3 dilation);
    permanent roster removal (`remove_hero`, `alive = false`); 500 gems; hero must be in the
    living roster; `dispatched_ids` history.
  - add: block while an expedition / promotion trial / dungeon is active; block dispatching
    the last living recruit (anti-softlock — GDD also expects the Emergency Desperate Levy to
    fire if the roster is later emptied, so test the interaction); exclude heroes currently in
    an active squad; decide equipment handling (a dispatched hero's forged weapon is
    transferred with them, not added to the Memorial Archive — the archive is for the dead).
  - slot semantics: current check is a rolling 72 in-world hours from the last dispatch; the
    GDD wording is "1 Contract Slot per in-world week (every 3 in-world days)". Keep rolling
    72 h or switch to weekday buckets — pick one, document it, and test the boundary
    (`71.99 h` vs `72.0 h`, day rollover, offline catch-up shifts).
- **Economy audit**: 500 gems exceeds the 500-gem Advanced pull price, so the Lv 15 / 2★
  training cost is the real limiter; add a test/analysis that gem faucets (boss first clears,
  rifts, dispatches) cannot compound faster than the in-world clock allows.

**Entry criteria**

- Phase 2 DoD met (unlocked ladder, facility, persistence).
- `TestCore` RiftRaid guardrail tests green and reviewed.
- Save migration path for any new ledger fields (bump `SAVE_VERSION` if the payload changes).
- Design decision recorded on: notification to bonded partner on dispatch (stress/grief
  ping), equipment handling, last-hero rule.

**Feature-gate touchpoints**

- `core/endgame/RiftRaidManager.gd`: `TRAINEE_MIN_LEVEL = 15`, `TRAINEE_MIN_STAR = 2`,
  `TRAINEE_DISPATCH_GEMS = 500`, `DISPATCH_INTERVAL_IN_WORLD_DAYS = 3`,
  `DISPATCH_INTERVAL_IN_WORLD_HOURS = 72.0`, `NO_DISPATCH_SENTINEL = -999.0`,
  `COOLDOWN_EPSILON`, `WORLD_HOURS_PER_DAY`, `can_dispatch_trainee()`, `dispatch_trainee()`,
  `dispatch_state` (`last_dispatch_in_world_hour`, `dispatched_ids`, `total_dispatched`).
  All remain gated by `is_unlocked()`.
- `core/citadel/CitadelState.gd`: `last_dispatch_in_world_hour`, `clock_hours`, `remove_hero`,
  `trigger_emergency_levy_if_needed`; `core/combat/CombatSimulator.gd` active-expedition check.
- `data/facilities.json → crack_of_time_space.effects`: `trainee_dispatch_gems`,
  `trainee_min_level`, `trainee_min_star`, `dispatch_slots_per_week` — validator and tests
  must assert these match the constants in `RiftRaidManager` (single source: read the
  facility effects or keep constants and assert equality).
- `ui/dossier/HeroDossierPanel.gd`, new ledger panel, `core/GameController.gd` wrapper method.

**Risks**

- **Infinite gem loop** (summon → train → dispatch → summon): 500 gems per hero vs 1,000 gold
  or 500 gems per pull; the Lv 15 / 2★ gate and 72 h slot are the brakes. Verify the training
  yard's xp rate under the 1:3 clock cannot be gamed by offline catch-up (≤ 9 shifts per 24 h).
- **Permadeath optics**: players may read "dispatch" as death or as exploit; copy must say
  "transferred", and the hero must not appear in the Memorial Archive or reach the death
  hooks (`EventBus.hero_died`, `SocialBondManager.on_hero_died`).
- **Last-hero softlock**: dispatching a recruit can drop the roster below 3 with low gold;
  confirm the Emergency Levy covers it or add the last-hero rule.
- **Off-by-one slots** at day rollover / offline catch-up; clock restore from save.
- **Test fixture flags**: `expansion_enabled` and feature flags must never be flipped by
  importing untrusted save data in a way that unlocks content on a Prototype 0.1 build.

**Definition of done**

- End-to-end tests: locked reason; Lv 14 vs 15, 1★ vs 2★, dead/missing/not-in-roster; active
  battle/trial refusal; cooldown at 0 h, 71.99 h, 72.0 h and after day rollover/offline
  catch-up; success removes hero permanently, grants exactly 500 gems once, records ledger
  and slot, emits `state_changed`, adds no memorial relic and emits no death signal; second
  dispatch of the same id refused; `export_state()/import_state()` round-trip; v1 save never
  unlocks dispatch; gem-faucet bound test.
- Dossier/ledger UI controls ≥ 48 dp, confirmation dialog present, refusal reasons visible.
- Validator asserts facility effects == constants.
- Device report covering the new dossier/ledger overlays (S2) with no new failures.
- Roadmap and `CONTRACTS.md` updated.

---

## 5. Phase 4 — 7★ / Exceed / Book of Reverse Heaven (v0.5)

**Scope**

- **Book questline**: `ReverseHeavenQuest.status(citadel, highest_floor)` becomes unlocked
  under the feature flag; `book_unlocked` when `highest_floor >= REQUIRED_FLOOR (100)` after
  Floor 100 "Witness of the Gate" (`witness_of_the_gate`, `data/zones_21_100.json`, Moebius
  Throne). Quest state machine (chapter beats: tablets 91–100 read → Moebius intercepts
  deciphered → engraving deciphers → Witness cleared → Book claimed), tracked in save data.
- **Codex integration**: `data/codex_entries.json` already carries 48 entries — 10
  `floor_tablet` (one per decade, 1–10 … 91–100), 8 `moebius_intercept`, 12
  `engraving_decipher` (one per engraving in `data/engravings.json`), 10 `world_chronicle`, 8
  `tower_bestiary`; add unlock triggers (tablet pickup on decades' 10th floor, engraving
  awakening/promotion, Witness kill, rift milestones) and a Codex/Archive overlay with the
  Moebius Intercept sequence readable only as entries unlock.
- **7★ Sovereign ascension**: `can_ascend()` (feature on, alive, not already 7★,
  `highest_floor >= 100`, `star_rank >= 6`, `level >= 99`) → `ascend()` sets star rank 7,
  growth ceiling ≥ 7, grants `exceed`, emits `state_changed`. UI: ascension ceremony from the
  dossier/High Keep, 7★ gold presentation, sprite/aura overlay, level cap raised to 999.
  `PromotionEngine.MAX_STAR` stays 6 — 7★ is only reachable through the Book.
- **Exceed semantics** (decide and document): the combat Exceed skill (`data/skills.json`
  recipe `exceed`, triggered by a bonded ally's death in a boss fight; +25 % damage, zero
  stress gain, sanity-loss immunity) is the mid-battle breakthrough; 7★ Sovereign ascension
  grants the same `"exceed"` skill id idempotently. Precedence: one skill record, no double
  stacking; `ReverseHeavenQuest.EXCEED_SKILL_ID` and the recipe id are the same string.
- **Lv 100–999 progression**: extend `HeroData.add_experience()` / stat growth and XP sources
  (Floors 91–100, rifts, daily) so 7★ is a long-tail goal, not an exploit; cap at 999.
- **Lore surfaces**: Iselle quest beats via `data/isle_lines.json` (add keys), `data/catastrophes.json`
  (magics/pigments/factions) referenced in Rift/Book text, and `world_chronicle` entries
  crossing into the seed-specific Book coordinates (GDD Part XV.5).

**Entry criteria**

- Phases 1–3 DoD met (Floors 1–100, rifts, dispatch; 100-floor headless soak green).
- Design decisions recorded: Exceed double-path semantics; 7★ death stays permanent; rift
  defeat consequences; whether ascension consumes the Book (one 7★ per save vs many); whether
  7★ heroes can be dispatched (design leak risk) or enter rifts.
- Save migration plan for quest flags, star 7 and Lv > 99 (bump `SAVE_VERSION`).
- Text and catalog review complete (`data/isle_lines.json` present and validated).

**Feature-gate touchpoints**

- `core/endgame/ReverseHeavenQuest.gd`: `FEATURE_ENABLED = false` → release flag only in
  Phase 4; `feature_enabled`; `REQUIRED_FLOOR = 100`, `REQUIRED_STAR = 6`,
  `REQUIRED_LEVEL = 99`, `ASCENDED_STAR = 7`, `EXCEED_SKILL_ID = "exceed"`, `LOCKED_REASON`;
  `status()`, `can_ascend()`, `ascend()`, `reset_state()`. **Gap:** the class has no
  `export_state()/import_state()` for quest progress today; add it (or a dedicated quest
  state) and persist through `GameController.export_state()`.
- `core/hero/HeroData.gd`: `STAR_RANK_MAX = 7`, `STAR_LEVEL_CAPS = [10, 25, 45, 70, 90, 99, 999]`,
  `level_cap_for_star()`, `is_exceed()`, `add_experience()`, `growth_ceiling` clamp.
- `data/skills.json` → `recipes[id=exceed]` (`grants: "exceed_zero_sanity_rage"`), `effects`;
  `SkillFusionGraph.check_fusions()`; `CombatSimulator` Exceed handling.
- `data/zones_21_100.json` → zone 10 boss `witness_of_the_gate` (Floor 100), `data/codex_entries.json`,
  `data/engravings.json`, `data/isle_lines.json`, `data/catastrophes.json`.
- `core/citadel/PromotionEngine.gd` → `MAX_STAR = 6` (unchanged).
- `core/save/IronmanSerializer.gd` (`SAVE_VERSION`), `core/GameController.gd`.

**Risks**

- Two systems both called "Exceed" (fusion skill vs ascension rank) confusing players and
  tests; settle wording in UI ("Exceed state" vs "Sovereign 7★").
- **Power and numeric creep** to Lv 999 / 7★ breaks combat balance and Floor 100 pacing;
  needs a stat curve and sim soak.
- Existing tests/prototype assumptions that max star is 6★ (`PromotionEngine`) may fail if
  written too broadly; add explicit new tests rather than loosening old ones.
- Ironman integrity: 7★ heroes must still die permanently with no resurrection path; duplicates
  of the Book must be impossible (one Floor 100 first clear, idempotent `ascend()`).
- Quest state absent from save; old v1–v3 saves must load with the quest locked and no free
  ascensions.
- Codex spoilers before the player reaches Floor 100 — gate visibility by unlock triggers.

**Definition of done**

- Tests: locked `status()`/`can_ascend()` by default; failure matrix (feature off, dead,
  already 7★, star < 6, level < 99, `highest_floor < 100`, missing hero); `ascend()` effects
  (star 7, cap 999, `exceed` granted once, emits signal); idempotent second call refused;
  Exceed recipe path vs ascension path in `CombatSimulator` (one source of effects, no double
  application); Lv 99→100 and 998→999 XP math; 7★ death remains permanent; codex unlock
  triggers; validator cross-checks (12 engraving deciphers = 12 engravings, 10 tablets =
  10 decades, Floor 100 boss present).
- Book quest playable end to end via controller on a seeded save: Floor 100 clear → Book
  claimed → 6★ Lv 99 hero ascends → 7★; v1/v2/v3 save migration tests.
- UI: quest tracker + Codex overlay + ascension screen, ≥ 48 dp, strings keyed for Phase 6.
- Device report (new overlays, 7★ sprites/auras, 40-recruit stress) with G1–G9 passing.
- `CONTRACTS.md`, `DATA_SCHEMAS.md`, roadmap updated.

---

## 6. Phase 5 — Skill & recipe growth (v0.6)

**Scope**

- Grow the skill graph from 23 base entries (15 counter-driven base skills + 8 fused/achievement
  skills) and 8 recipes to the GDD target of **150+ skills/fusions** across the ten floor
  brackets: 10–12 new base skills with counters, 25–35 fused/achievement recipes per tier band,
  every recipe resolving to earlier skills/recipes in file order (`validate_data.mjs` enforces
  this).
- **Effect vocabulary**: extend beyond the keys `SkillFusionGraph.effects_for()` merges today
  (`damage_mult`, `physical_damage_mult`, `ranged_damage_mult`, `magic_damage_mult`,
  `damage_taken_mult`, `armor_pierce`, `evasion`, `stress_gain_mult`, `dragon_damage_mult`,
  `sanity_loss_immune`) to cover `status_immune` (already declared by `dragon_slayer`),
  crowd-control, shields, regen, hazard resistance, and CE costs; every effect key must have a
  consumer in `CombatSimulator` or be explicitly marked narrative.
- **Class advancement** (GDD Part I.3): `hero_class` promoted from `"novice"` at stat and
  weapon-proficiency thresholds (Warrior, Archer, Mage, Assassin, Knight, Priest); either
  data-driven (`data/classes.json`, planned) or documented thresholds in `HeroData` /
  `SkillFusionGraph`.
- **Combat Shop books** (GDD Part I.3, Part XI.3): mid-raid gem purchases for utility skills
  (Basic Horse Riding, Torch Mastery, Antidote Craft) and emergency consumables; effect on
  the hero or squad for the rest of the raid; spends gems through the controller; shown in the
  combat HUD (currently `GameController` has `use_tonic`; Combat Shop is new).
- **Counter taxonomy**: register hidden counters next to the current set (`sword_exp`,
  `shield_exp`, `bow_exp`, `fire_exp`, `mana_exp`, `pain_count`, `block_count`,
  `ambush_survivals`, `bonded_ally_deaths`, `moving_shots`, `mana_overflow_casts`,
  `training_drills`, `silent_infiltration_clears`, `barehanded_dragon_kills`, …) and wire
  new `CombatSimulator` / `LobbyUtilityAI.resolve_shift()` increments for them.
- **UI/balance**: dossier skill rings, fusion toasts, debrief highlights; balance sweep so
  the 150+ catalogue spreads across 1★–7★ without trivialising Floors 21–100, rifts or
  daily dungeons.

**Entry criteria**

- Phase 4 DoD (Exceed semantics settled, 7★ exists).
- `docs/DATA_SCHEMAS.md` documents `skills.json` and `recipes[]`; `validate_data.mjs` checks
  recipe ordering, requirement resolution, unique ids, known effect keys.
- Design sheet (spreadsheet/markdown) for 150+ original names, triggers, effects, grants.
- Combat simulator tests for counter increments are in place.

**Feature-gate touchpoints**

- `data/skills.json` (`skills[]`, `recipes[]`, `kind` base/fused/achievement, `counter`,
  `uses_per_level`, `requirements`, `trigger`, `effects`, `grants`).
- `core/combat/SkillFusionGraph.gd`: `load_data()`, `sync_base_skills()`, `check_fusions()`,
  `grant_counter()`, `skill_effect()`, `effects_for()` (additive vs multiplicative merge,
  clamps).
- `core/combat/CombatSimulator.gd`: counter increments, effect application, Combat Shop
  actions; `core/ai/LobbyUtilityAI.gd` shift counters; `core/hero/HeroData.gd`
  (`skill_proficiencies`, `skill_levels`, `acquired_skills`, `hero_class`).
- `core/citadel/CitadelState.gd` material/gem spending for books; `ui/combat/` /
  `ui/hud/` Combat Shop entry.
- No boolean gate: the catalogue is data; mark new recipes behind floor/star eligibility if
  needed rather than a global flag.

**Risks**

- **Silent no-ops**: recipes whose effect keys nothing reads (e.g. `status_immune` today).
  Validator + runtime coverage test are mandatory.
- Recipe cycles/ordering errors break `check_fusions()` in file order; requirements must
  point backwards.
- **Power creep** against fixed Tower enemy scaling; win-rate regressions on Floors 1–20.
- Save bloat in `acquired_skills` per hero and snapshot size; keep ids short and deterministic.
- Text volume increases localisation load (Phase 6 dependency).
- Combat Shop gem spending creating a pay-to-win feel is off-model: gems are in-game only and
  strictly optional; price and cap need playtesting.

**Definition of done**

- ≥ 150 skill/recipe entries, all validated; ≥ 1 recipe per tier band with end-to-end test
  evidence (counter increments → fusion triggers once → effects applied → debrief highlight).
- Every effect key is consumed by `CombatSimulator` or listed as narrative in
  `DATA_SCHEMAS.md`; validator fails on unknown keys.
- Combat Shop purchase/consume tests; class advancement tests; no clone/duplication of skill
  awards on reload.
- Balance sweep results (per-bracket win rates) recorded in the PR; dossier rings render and
  pass touch-size tests.
- Device report: dossier/debrief/Combat Shop overlays and 40-recruit S5 within gates.
- Docs updated (`DATA_SCHEMAS.md`, `CONTRACTS.md`, roadmap).

---

## 7. Phase 6 — Localisation & accessibility (v0.7)

**Scope**

- **String externalisation**: all player-facing text in `ui/**`, `render/**` and engine-to-UI
  strings from `core/**` (debrief highlights, refusal tags, Iselle lines, catalog names/blurbs)
  moved to translation keys via `TranslationServer` / `tr()`; translations compiled as `.po`
  or CSV under `res://locale/` and registered in `project.godot`
  (`internationalization/locale/translations`, fallback `"en"`).
  - Canonical identifiers stay English and untranslated: `[Panicked]`, `[Distrusts Master]`,
    `[Protecting Ally]`, `[Sworn Enemy]`, skill/recipe/engraving ids, event tags.
    Presentation strings are looked up by id (`refusal_tag` → display via `tr()`), so tests
    asserting identifiers keep passing.
  - Data catalogs (`gifts.json`, `injuries.json`, `rival_masters.json`, `catastrophes.json`,
    `codex_entries.json`, `isle_lines.json`, `zones_21_100.json` titles, `skills.json`,
    `engravings.json`) adopt key-based or per-locale fields; placeholders `{hero}` / `{count}`
    in `isle_lines.json` are substituted after translation.
- **Languages** (tiering): English source; Tier 1 — Korean, Japanese, Simplified Chinese,
  Spanish (LatAm), Portuguese (Brazil), German, French; plus a pseudo-locale for layout QA.
  All prose is original (no novel text). Notes on font licensing and CJK coverage (Noto Sans
  CJK / region-appropriate pixel-friendly UI fonts, subset by glyph coverage actually used).
- **Layout QA**: translated text expansion vs the 36 dp telemetry bar, 48 dp buttons, dossier
  and overlays; automated overflow audit in-engine (analogous to `scripts/ui-audit.mjs` for
  the web prototype) at 1280×720, common phone aspect ratios and tablet; locale-aware number
  formatting for gold/gems/large totals (no digit jitter in tabular numerals).
- **Accessibility**:
  - Touch ergonomics: keep every interactive target ≥ 48×48 dp (already a `TestUI` invariant)
    and spacing; one-thumb reach for the bottom-right cluster; no gesture-only actions — add
    button/long-press equivalents for Tactical Slow-Mo, directed arrows, rally, evacuate
    (hold-drag remains available).
  - Vision: contrast audit of the telemetry palette pairs (`#0E1218`, `#161C26`, `#2B3544`,
    `#38BDF8`, `#FBBF24`, `#34D399`, `#F43F5E`, `#A78BFA`); never colour-only status (always
    pair the crimson/violet pulses with text tags/icons); colour-vision-deficiency check;
    UI scale / text-size option (with layout reflow).
  - Motion/photosensitivity: reduced-motion option (crimson edge pulse at < 15 % HP / stress
    ≥ 90, Promotions ECG animation, slow-mo scanlines, flash white, screen shake); ECG canvas
    offers a static snapshot mode as well as the waveform; no rapid full-screen flashing.
  - Hearing: captions/labels for audio-cued events (refusal click, fusion chime, heartbeat,
    hydraulic door) and optional haptics toggle.
  - Assistive tech: `accessibility_name` / `tooltip_text` on icon-only and custom-drawn
    controls; focus order for keyboard/gamepad on the Linux desktop preset; Godot's
    `--accessibility auto|always|disabled` mode (exists in 4.8) tested with a screen reader
    on at least Android + one desktop.
- **Content warnings**: permadeath, sacrifice (Synthesis) and trial-death themes flagged in
  the store/onboarding copy and a first-run toggle where useful.

**Entry criteria**

- Phases 1–5 shipped and text-heavy content stabilised (feature freeze on user-facing copy
  except bug fixes).
- Baseline audit of hard-coded strings in `ui/**`, `render/**`, `core/**` completed and
  triaged.
- Font sourcing/licensing approved; subsetting pipeline chosen; `res://locale/` convention
  agreed.
- Localisation vendors/tools selected if outsourced; pseudo-locale generator available.
- `docs/DEVICE_PROFILING.md` texture-memory budget headroom confirmed for CJK fonts.

**Feature-gate touchpoints**

- New: `res://locale/*.po|csv` and imported `.translation`; `project.godot`
  `internationalization/locale/fallback`, `.../translations`; `TranslationServer` usage.
- `ui/hud/*.gd` (`MasterCommandHUD` overlays, `DebriefOverlay`, `PromotionOverlay`,
  `TowerOverlay`, `SummonOverlay`, `SynthesisOverlay`, `MemorialOverlay`, `IselleOverlay`,
  `WorkshopOverlay`), `ui/dossier/HeroDossierPanel.gd`, `ui/combat/TacticalSwipeOverlay.gd`,
  `ui/widgets/ECGCanvas.gd`, `render/citadel/ThreeTerraceCitadel.gd` (`Label3D` pad names,
  debrief/log display), `render/hero/ModularSpriteAssembler.gd` (no text).
- `core/**` display strings returned to UI (`CombatSimulator` log/highlights/debrief,
  `LobbyUtilityAI` events, `PromotionEngine` logs, `RiftRaidManager` refusal reason strings,
  `ReverseHeavenQuest` reasons) — keep stable machine reason codes alongside translated text.
- Data catalogs listed above; `data/isle_lines.json` placeholders.
- Accessibility settings stored in `user://` and save-independent (device preference), plus
  `--accessibility` support; `GameController.export_state()` untouched unless options belong
  to the save.

**Risks**

- String-extraction churn against evolving UI; tests that assert English prose break —
  migrate tests to ids/tags first.
- **Text overflow** in tight HUD regions; CJK/Latin glyph coverage gaps (tofu); German/
  Spanish string growth.
- **Font memory**: CJK atlases can raise texture memory past the §1 budget and hurt first-use
  hitching — subset, preload, and re-run device gates.
- Custom-drawn Controls (`ECGCanvas`, overlays) bypass normal accessibility labels.
- Hold-drag alternatives for Slow-Mo/arrow may change combat feel; tune costs/cooldowns.
- Translation quality of lore and tone; placeholders mis-substituted.
- Colour palette identity vs contrast — adjust contrast with tokens rather than breaking brand.

**Definition of done**

- Grep/CI gate: zero unexplained hard-coded player-facing literals in `ui/**`, `render/**`,
  display paths of `core/**` (allowlist documented in `docs/LOCALISATION.md`).
- All data catalogs keyed/validated; every `tr()` key exists in the EN source; pseudo-locale
  build runs all scenarios with zero overflow/clipping in the automated audit.
- Accessibility checklist per screen (targets, contrast, colour independence, captions,
  reduced motion, labels, keyboard/gamepad reachability) signed off; automated tests cover
  target size, focus order, reduced-motion toggle, caption presence, and the button
  alternatives for every gesture.
- Device report: S1–S6 with CJK locale active within memory/frame gates; screen-reader pass
  noted per platform.
- `docs/LOCALISATION.md` and roadmap updated.

---

## 8. Phase 7 — Live Ops (v1.0 →)

**Scope**

- **Cadence**: weekday Daily Dungeons rotation (7-day real cycle), periodic Rift ladder
  resets (tie to the 1:3 clock: 3 in-world days = 1 real day; a 7-real-day season = 21
  in-world days), seasonal cosmetic rewards and rotating event floors/templates, community
  challenges using deterministic seeds.
- **Monetisation ethics** (GDD Part VI.1): buy-to-play ($4.99–7.99) or cosmetic-only F2P with
  **zero real-money gem purchases**; rates and costs published in the client; no loot boxes
  for real money.
- **Leaderboards / async competition**: local deterministic rival Masters + player renown
  (Phase 2 ladder); if online boards are added, they are asynchronous snapshots of
  seed-verified renown with no live PvP, plus privacy notice.
- **Remote tuning**: versioned data catalogs (`data/*.json`) with schema version and checksum
  so balance can be tuned without an app update; feature flags promoted from compile-time
  constants (`PROTOTYPE_EXPANSION_ENABLED`, `FEATURE_ENABLED`, `expansion_enabled`,
  `feature_enabled`) to a single config/flag source with safe defaults on old saves.
  Offline-first: remote config is additive; the game remains fully playable offline.
- **Telemetry (opt-in)**: crash/ANR reporting, funnel metrics (tutorial completion, floor
  reach, first Promotion/Synthesis, crash-free sessions), device-tier performance
  histograms aligned with `docs/DEVICE_PROFILING.md`; consent screen and data-minimisation.
- **Release engineering**: Android App Bundle + iOS TestFlight/App Store builds per phase;
  store listings, age ratings, gacha disclosure, content warnings; staged rollouts; rollback
  plan; save-compatibility policy (§10); support runbook and incident checklist.
- **Content pipeline**: quarterly content drops (new zone overlays/event floors, cosmetic
  sets, new rivals/doctrines, codex chapters) sourced from the same JSON catalogs, validated
  in CI, profiled on the device matrix before rollout.

**Entry criteria**

- Phases 1–6 shipped; `1.0` save format frozen with automated migrations from every prior
  `SAVE_VERSION`.
- Device matrix green on current OS versions; crash-free baseline known.
- Live-ops calendar and content template approved; privacy/consent review done; telemetry
  endpoint (if any) has retention policy.
- Rollback rehearsed; store accounts/assets ready; support channel staffed.

**Feature-gate touchpoints**

- `core/save/IronmanSerializer.gd`: `SAVE_VERSION`, checksum, atomic write; migration chain.
- `core/GameController.gd`: `save_path`, `export_state()/import_state()`, `rift_manager_state`;
  promotion of gate constants to config.
- `core/endgame/RiftRaidManager.gd` (`expansion_enabled`, `dispatch_state`, cooldowns);
  `core/endgame/ReverseHeavenQuest.gd` (`feature_enabled`, quest state).
- `data/facilities.json` (`crack_of_time_space` and future event hooks), `data/daily_dungeons.json`,
  `data/rival_masters.json`, `data/zones_21_100.json` and all catalogs (schema version).
- `core/rng/SeedManager.gd` / `DeterministicStream.gd`: new stream tags (`"DAILY"`, `"SEASON"`,
  `"EVENT"`) registered in one table so save determinism and replay stay auditable.
- `core/time/DilationClock.gd`: 1:3 constants and offline cap (any live-ops timer must not
  create offline catch-up exploits).

**Risks**

- **Live-ops scope creep** before single-player polish and device gates are solid; sequence
  strictly after Phase 6.
- Always-online assumptions creeping into an offline-first design (GDD: single-player
  asynchronous); no forced login to play.
- **Ironman save corruption** during updates: atomic rename + checksum protect writes, but
  migrations must be tested from every prior version; never mutate a save before validating.
- Gacha/loot-box store policy and disclosure (zero real-money gems); app-store review.
- Power creep from seasonal rewards and event floors.
- Burn-out cadence for a small team; keep seasons low-overhead (data-driven).
- If online leaderboards/telemetry are added: server cost, GDPR/CCPA, abuse handling, and no
  pay-to-win ranking incentives.

**Definition of done**

- Live-ops calendar published; content drop template and validator green; two consecutive
  migration rehearsals from a v1 Prototype save through every `SAVE_VERSION` with checksum
  verification and rollback.
- Remote-config/flag runbook tested: a flag can be disabled server-side or in config without
  breaking saves; offline behaviour unchanged when the network is absent.
- Crash-free sessions ≥ 99.5 % target across the device matrix for a full release cycle;
  performance reports filed per device per season.
- Store listings, disclosures, ratings and support runbook complete; 1.0 release signed off
  with a `docs/DEVICE_PROFILING.md` report per tier.

---

## 9. Cross-cutting rules

- **Headless is logic only.** Every phase's CI gate is `node godot/tools/godot-check.mjs`
  (two-phase import + `HeadlessSuite`) plus `node godot/tools/validate_data.mjs`, but no phase
  is "done" until its device report passes or the lead signs a written exception.
- **Performance budgets travel with content.** 60 FPS / 16.6 ms and ≤ 30 draw calls with 40
  active recruits are architecture constraints. The current per-recruit 5-`MeshInstance3D`
  path must be replaced with per-layer MultiMesh batching before any phase expands visible
  recruit counts (Phase 2 housing growth, Phase 4 7★ VFX, Phase 7 events).
- **One source of truth per system.** Catalog JSON vs generated GDScript (`zones_21_100.json`
  vs `TowerGenerator`; `rival_masters.json` vs `RiftRaidManager.generate_rivals`) must be
  reconciled before wiring, with the validator asserting the link.
- **Determinism.** All new randomness uses `SeedManager.get_stream(tag, index)` /
  `get_stream_for(...)`; no `Time`, `randi()` or `RandomNumberGenerator` in `core/`
  simulation. Register new stream tags in one place; `"RIVALS"`, `"RIFT"`, `"DAILY"`,
  `"SEASON"` included.
- **Permadeath and ironman integrity** are non-negotiable across every phase: no resurrection,
  no clones, no save-scumming; new systems (rifts, dispatch, ascension, events) must not create
  a rollback path or duplicate rewards.
- **Original content only** — names, lore and prose stay original to this project; the GDD's
  cosmology is the design source, not text to copy.
- **Rulebook.** Wave/phase work obeys `AGENTS.md` (inspect first, no placeholders, never alter
  tests to pass, one module at a time, report actual output, stop expansion when a slice fails).

---

## 10. Save and data migration policy

- `IronmanSerializer.SAVE_VERSION` (currently `1`) bumps once per payload change; loads of
  older versions run an explicit migration chain and re-checksum on the next save. A save that
  fails checksum or version parsing returns `{}` and never partially mutates live state.
- Feature flags are **not** unlocked by save data: a v1 save imported on a Prototype 0.1 build
  must keep `expansion_enabled = false`, `feature_enabled = false`; a newer save loaded on an
  older build fails closed (keep the save, refuse the load with a clear message, never wipe).
- New persistent state per phase: Phase 2 — `rift_manager_state` (rivals renown, active rift,
  dispatch state, master level), Phase 3 — dispatch ledger detail, Phase 4 — quest progress,
  codex unlocks, star 7 / Lv > 99, Phase 5 — new skill ids in `acquired_skills`, Phase 6 —
  device-level a11y/locale preferences stored outside the save, Phase 7 — season/event state.
- Test every phase with: fresh save → round-trip; every prior-version fixture → migration;
  tampered payload → rejected; mid-raid save → restore.

---

## 11. Open decisions for the lead (discrepancy register)

1. **≤ 30 draw calls vs current renderer.** `ModularSpriteAssembler` builds 5 `MeshInstance3D`
   + 5 `ShaderMaterial` per recruit (≥ 200 draw calls at 40 recruits) while GDD Node 8 requires
   ≤ 30 with 40 recruits. Decide whether per-layer MultiMesh batching is built before Phase 1
   sign-off or as Phase 2's first deliverable; Prototype 0.1 reports must mark G3/G9 failed or
   unverified meanwhile. See `docs/DEVICE_PROFILING.md` §6.
2. **Rival identity format.** Code: `RIVAL-01..RIVAL-24`, 16 `RIVAL_EMBLEMS`, renown 400–5400,
   no tagline, handle+title names. Catalog: `R01..R24`, 8 emblems, `tagline`, 24 authored
   names. Pick the catalog as canonical (it is authored, localisable and stable) and adapt
   `RiftRaidManager` + tests.
3. **Drop ids.** Catalog uses `attribute_stone`; `floors_1_20.json` and
   `CitadelState.MATERIAL_KEYS` use `lower_attribute_stone` while `CitadelState.attribute_stones`
   is a separate counter. `CombatSimulator` routes both to `attribute_stones`. Standardise the
   drop id (prefer `attribute_stone` everywhere, or map at load) and validator-check it.
4. **Monster scaling authority.** `zones_21_100.json` templates are already zone-anchored at
   full strength; `MonsterFactory.floor_scale()` adds ×1.09 per floor above 20. Do not apply
   both; choose catalog stats as truth or generator scaling with catalog as story spec.
5. **`exceed` id collision.** `data/skills.json` recipe `exceed` (combat breakthrough) and
   `ReverseHeavenQuest.EXCEED_SKILL_ID = "exceed"` (ascension grant) share one id. Define one
   record, idempotent grant, no double effects.
6. **Master level source.** `CitadelState.master_level` starts at 1 with no progression path;
   Phase 2's `UNLOCK_MASTER_LEVEL = 20` needs a source (renown/milestones) and a level cap test.
7. **Endgame persistence wiring.** `GameController.rift_manager_state` is an empty dict
   placeholder today; it must call `RiftRaidManager.export_state()/import_state()`.
   `ReverseHeavenQuest` has no state export at all yet. Both need save-versioned persistence.
8. **Facility lock mechanics.** `CitadelState.upgrade_facility()` rejects `expansion_only`
   facilities and levels above `prototype_max_level`; Phase 2 must tie those checks to the
   Phase 2 flag rather than deleting them (Prototype 0.1 tests assert expansion halls stay 0).
9. **Hazard tags.** Eight zone hazards and `flooded` / `dragon_flame` are data-only today.
   Decide which become mechanical in Phase 1 and label the rest as presentation.
10. **Localisation vs identifier tests.** Refusal tags, log lines and debrief strings are
    asserted in tests and shown in UI. Keep canonical English identifiers and translate only
    at the display layer, or tests will need rewriting in Phase 6.
11. **Trainee Dispatch details.** Bonded-partner notification, equipment handling, last-hero
    rule and rolling-72 h vs weekday-bucket slot semantics need a design decision before
    Phase 3 implementation.
12. **iOS export preset.** T15 authored Android and Linux presets only; the iOS preset and
    signing setup must be added on the Mac before any iOS row in `docs/DEVICE_PROFILING.md`
    can be measured.
