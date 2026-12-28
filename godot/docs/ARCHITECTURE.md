# Architecture — Moebius: First Expedition (Godot 4.8)

How the Godot project is wired: modules, boot order, who owns which state, the lobby and
combat loops, RNG streams, ironman saves, the UI ↔ simulation boundary, externalised data,
the headless harness, and where to extend it.

**Snapshot.** This document describes the files present under `godot/` on 2026-12-28
(~02:22 UTC, refreshed at 02:27 UTC when `tests/suites/TestUI.gd` landed), while wave-1 Godot
agents were still landing work. Anything not present at that moment is marked **planned per
contracts** and cites `docs/CONTRACTS.md`. For API-level detail
the contracts file is canonical; this file explains how the pieces fit together and calls out
where the landed code differs from the contracts.

Sources of truth: `docs/CONTRACTS.md` (module APIs), `AGENTS.md` (engine + coding rules),
`README.md` (player-facing overview), `docs/TESTING.md` (harness detail),
`docs/DATA_SCHEMAS.md` (JSON field tables), and the scripts themselves.

---

## 1. Module map

### 1.1 Mermaid

```mermaid
flowchart TB
    subgraph Entry["Entry / presentation (godot-ui)"]
        MAIN["render/citadel/ThreeTerraceCitadel.tscn + .gd<br/>(main scene, Node3D)"]
        HUD["ui/hud/MasterCommandHUD.tscn + .gd<br/>(CanvasLayer, polling HUD + boot panel)"]
        OVL["ui/hud/*Overlay.gd<br/>Summon, Synthesis, Tower, Memorial,<br/>Promotion, Debrief, Workshop, Iselle"]
        DOS["ui/dossier/HeroDossierPanel.tscn + .gd"]
        TAC["ui/combat/TacticalSwipeOverlay.gd"]
        ECG["ui/widgets/ECGCanvas.gd"]
        KIT["ui/UiKit.gd"]
        SPR["render/hero/ModularSpriteAssembler.gd"]
        SHADER["render/shaders/billboard_palette.gdshader"]
    end

    subgraph Auto["Autoloads (project.godot order)"]
        SEED["SeedManager"]
        BUS["EventBus"]
        GSTATE["GameState"]
    end

    FACADE["core/GameController.gd<br/>(single facade, owns sim modules)"]

    subgraph Sim["core simulation (RefCounted only)"]
        CIT["citadel/CitadelState.gd"]
        SYN["citadel/SynthesisEngine.gd"]
        PRO["citadel/PromotionEngine.gd"]
        FOR["citadel/ForgeEngine.gd"]
        LUA["ai/LobbyUtilityAI.gd"]
        SOC["ai/SocialBondManager.gd"]
        ARC["ai/MemorialArchive.gd"]
        CMB["combat/CombatSimulator.gd"]
        INT["combat/InterferenceController.gd"]
        SKF["combat/SkillFusionGraph.gd"]
        TOW["tower/TowerGenerator.gd"]
        MON["tower/MonsterFactory.gd"]
        FBP["tower/FloorBlueprint.gd"]
        SUM["gacha/MoebiusSummoner.gd"]
        MVG["world/MultiverseGenerator.gd"]
        DIM["world/DimensionData.gd"]
        HERO["hero/HeroData.gd"]
        ENG["hero/EngravingData.gd"]
        DS["rng/DeterministicStream.gd"]
        CLK["time/DilationClock.gd"]
        SER["save/IronmanSerializer.gd"]
        RIF["endgame/RiftRaidManager.gd<br/>(feature-gated)"]
        RHQ["endgame/ReverseHeavenQuest.gd<br/>(feature-gated)"]
    end

    DATA["data/*.json"]
    TESTS["tests/HeadlessSuite.gd + SuiteBase.gd<br/>suites/Test*.gd"]
    TOOLS["tools/godot-check.mjs, tools/validate_data.mjs"]

    MAIN --> HUD
    MAIN --> DOS
    MAIN --> TAC
    MAIN --> SPR
    SPR --> SHADER
    HUD --> OVL
    OVL --> ECG
    HUD --> DOS
    HUD --> TAC
    OVL --> KIT
    HUD --> KIT
    DOS --> KIT
    TAC --> KIT

    MAIN -->|"GameState.get_controller() poll 0.25 s"| GSTATE
    HUD -->|"GameState.get_controller() / boot"| GSTATE
    DOS --> GSTATE
    TAC --> GSTATE
    MAIN --> HUD
    GSTATE -->|"controller ref"| FACADE

    FACADE --> CIT
    FACADE --> SUM
    FACADE --> TOW
    FACADE --> CMB
    FACADE --> ARC
    FACADE --> CLK
    FACADE --> PRO
    FACADE --> FOR
    FACADE --> SYN
    FACADE --> LUA
    FACADE --> SOC
    FACADE --> RIF
    FACADE --> RHQ

    SUM --> MVG
    SUM --> ENG
    MVG --> DIM
    SUM --> HERO
    CIT --> HERO
    CIT --> LUA
    CMB --> INT
    CMB --> MON
    CMB --> SKF
    CMB --> SOC
    CMB --> ARC
    CMB --> CIT
    CMB --> HERO
    TOW --> FBP
    TOW --> MON
    LUA --> SKF
    PRO --> ENG
    PRO --> SKF

    SEED --> DS
    SUM --> SEED
    MVG --> SEED
    SKF --> SEED
    PRO --> SEED
    CMB --> SEED
    TOW --> SEED
    RIF --> SEED
    FACADE --> SEED

    CIT -.->|"emits"| BUS
    SUM -.->|"emits"| BUS
    PRO -.->|"emits"| BUS
    SYN -.->|"emits"| BUS
    CMB -.->|"emits"| BUS
    SOC -.->|"emits"| BUS
    ARC -.->|"emits"| BUS
    LUA -.->|"emits"| BUS
    FACADE -.->|"emits"| BUS
    BUS -.->|"trial_telemetry"| OVL
    FACADE --> SER

    CIT --> DATA
    SKF --> DATA
    ENG --> DATA
    TOW --> DATA
    MON --> DATA

    TESTS -.->|"loads suites at runtime"| FACADE
    TOOLS --> TESTS
```

Dotted edges are EventBus signals. At the snapshot only `PromotionOverlay` connects to
EventBus (`trial_telemetry`); every other UI element polls the controller.

### 1.2 ASCII directory map

```
godot/
├── project.godot                autoloads, main scene, Mobile renderer, 1280×720, Nearest
├── export_presets.cfg           export presets (T15, not referenced by runtime)
├── core/                        pure simulation; only the 3 autoloads extend Node
│   ├── rng/                     SeedManager.gd (autoload), DeterministicStream.gd
│   ├── world/                   DimensionData.gd, MultiverseGenerator.gd
│   ├── hero/                    HeroData.gd, EngravingData.gd
│   ├── gacha/                   MoebiusSummoner.gd
│   ├── citadel/                 CitadelState.gd, SynthesisEngine.gd, PromotionEngine.gd, ForgeEngine.gd
│   ├── ai/                      LobbyUtilityAI.gd, SocialBondManager.gd, MemorialArchive.gd
│   ├── tower/                   FloorBlueprint.gd, TowerGenerator.gd, MonsterFactory.gd
│   ├── combat/                  CombatSimulator.gd, InterferenceController.gd, SkillFusionGraph.gd
│   ├── save/                    IronmanSerializer.gd
│   ├── time/                    DilationClock.gd
│   ├── endgame/                 RiftRaidManager.gd, ReverseHeavenQuest.gd   (feature-gated)
│   ├── EventBus.gd              autoload (signals only)
│   ├── GameState.gd             autoload (controller registry)
│   └── GameController.gd        class_name GameController — single UI/test facade
├── render/
│   ├── citadel/                 ThreeTerraceCitadel.gd + .tscn   (main scene)
│   ├── hero/                    ModularSpriteAssembler.gd
│   └── shaders/                 billboard_palette.gdshader
├── ui/
│   ├── UiKit.gd                 palette tokens, 48 dp / 56 dp touch sizes, widget helpers
│   ├── hud/                     MasterCommandHUD.gd/.tscn, MoebiusOverlay.gd (base),
│   │                            Summon/Synthesis/Tower/Memorial/Promotion/Workshop/Iselle/Debrief overlays,
│   │                            PostRaidDebriefPanel.gd
│   ├── dossier/                 HeroDossierPanel.gd + .tscn
│   ├── combat/                  TacticalSwipeOverlay.gd
│   └── widgets/                 ECGCanvas.gd
├── data/                        skills, engravings, facilities, floors_1_20 (core)
│                                + gifts, injuries, rival_masters, catastrophes,
│                                  codex_entries, iselle_lines, zones_21_100 (catalogs)
├── tests/                       HeadlessSuite.gd, SuiteBase.gd, suites/Test*.gd
├── tools/                       godot-check.mjs (two-phase wrapper), validate_data.mjs (JSON validator)
├── assets/                      brand/ (icons, splash, share card), sprites/ (generated mask art)
└── docs/                        CONTRACTS, ARCHITECTURE, DATA_SCHEMAS, TESTING, DEVICE_PROFILING, EXPORTING
```

**Landed vs planned at the snapshot**

| Area | Present | Planned per contracts (not present at snapshot) |
| --- | --- | --- |
| `core/**` | every module listed above | — |
| `render/**`, `ui/**` | all UI scripts + 3 `.tscn` scenes | — |
| `tests/suites/` | `TestFoundation.gd`, `TestCore.gd`, `TestUI.gd`, `TestIntegration.gd` | `TestSimulation.gd` |
| `data/` catalogs | all 7 catalog files present | (runtime wiring into `TowerGenerator`/`MonsterFactory`/`GameController`/UI) |

Because `HeadlessSuite.gd` **skips** missing suites without failing, a green run at this
snapshot only proves the four landed suites (see §10 and `docs/TESTING.md`).

---

## 2. Autoloads and boot order

`project.godot` registers three autoloads, in this order:

| # | Name | Script | Role | Holds state? |
| --- | --- | --- | --- | --- |
| 1 | `SeedManager` | `res://core/rng/SeedManager.gd` | root of the SplitMix64 stream tree | `account_seed`, `difficulty`, `is_initialized` |
| 2 | `EventBus` | `res://core/EventBus.gd` | observer signals ("Simulation modules emit; UI and tests listen") | none (signals only) |
| 3 | `GameState` | `res://core/GameState.gd` | registry shared by UI, main scene and tests | `controller`, `account_seed`, `difficulty`, `is_initialized` |

Rules and details from the landed code:

- Autoloads have **no `class_name`**; their global names come from `project.godot`.
  `SeedManager` must register before `EventBus`/`GameState` because `CitadelState`,
  `GameController`, `TowerGenerator` etc. reference `SeedManager` at class load.
- `SeedManager._ready()` calls `reset_defaults()` when not initialized (seed `0`,
  difficulty `Standard`, `is_initialized = false`). `initialize(seed_value, difficulty)`
  masks the seed to 63 bits, maps `0 → 1`, validates difficulty against `DIFFICULTIES`
  (`Standard`, `Hardcore`, `Unmeasurable`) and falls back to `Standard`.
- `GameState.register_controller(c)` sets `is_initialized = c != null`; `reset()` clears the
  registry. `GameState` stores no rules — `GameController` is the simulation owner.
- `EventBus` defines: `hero_summoned(hero)`, `hero_died(hero, floor_num, killer_name)`,
  `skill_fused(hero, fused_skill_name)`, `order_refused(hero, reason_tag)`,
  `promotion_completed(hero, success, new_star_rank)`, `collapse_clock_expired(dimension_id)`
  (declared, **never emitted** anywhere), plus `hero_synthesized(host, fodder)`,
  `floor_cleared(floor_num)`, `trial_telemetry(tick)`, `lobby_panic_changed(value)`,
  `day_advanced(day, hour)`, `state_changed()`, `expedition_finished(debrief)`.
- `tests/HeadlessSuite.gd` extends `SceneTree` and is compiled **before** autoloads exist as
  global identifiers, so it must not name `SeedManager` / `EventBus` / `GameState`. Suites are
  `load()`ed at runtime and may use them freely.

**Boot sequence (runtime)**

1. Engine creates the three autoloads. `SeedManager` resets to defaults; nothing else runs.
2. `project.godot` main scene `res://render/citadel/ThreeTerraceCitadel.tscn` instantiates
   `ThreeTerraceCitadel` (root `Node3D`, script `render/citadel/ThreeTerraceCitadel.gd`).
   `_ready()` builds, procedurally in code: environment, camera `MasterEye` (pitch 50°,
   FOV 32°), three terraces (Lower Courtyard y=0, Middle Terrace y=1.4, High Keep y=2.8),
   facility pads from `data/facilities.json`, a `ModularSpriteAssembler` per living hero,
   and the UI nodes: `MasterCommandHUD.tscn` (CanvasLayer), a `TacticalSwipeOverlay`, and
   `HeroDossierPanel.tscn` (CanvasLayer above the HUD). Then `_sync_from_controller(true)`.
3. With no controller registered (`GameState.get_controller() == null`) the HUD shows its
   **boot panel** (seed `LineEdit`, difficulty cycle `Standard → Hardcore → Unmeasurable`,
   "Open the client"). `ThreeTerraceCitadel._process` polls `GameState.get_controller()`
   every `POLL_INTERVAL = 0.25 s` and advances sprite animations every frame.
4. Pressing the boot button (`MasterCommandHUD._on_boot_press`): if no controller exists it
   does `load("res://core/GameController.gd").new()` (deliberately dynamic, no static class
   reference), then `start_new_game(seed, difficulty)`, `GameState.register_controller(ctrl)`,
   `setup(ctrl)`. `start_new_game` itself also registers in `GameState`, sets
   `GameState.account_seed/difficulty/is_initialized`, and emits `EventBus.state_changed`.
5. **There is no boot-time save load.** `load_game()` / `has_save()` exist on the controller
   and `save_path` defaults to `user://ironman_slot_1.sav`, but no UI or scene calls them at
   the snapshot (see §7 and §10).

Godot does not instantiate `GameController` or any sim class as a node; every `core/` class
except the autoloads `extends RefCounted`.

---

## 3. State ownership

| Owner (file) | Owns | Persisted via `export_state()`? |
| --- | --- | --- |
| `GameController` (`core/GameController.gd`) | references to `citadel`, `summoner`, `tower`, `combat`, `archive`, `clock`, `trial`, `forge`; `rift_manager_state` (always `{}`), `save_path`, `last_debrief`, `_promo_death_handled` | yes — `version`, `seed`, `seed_str`, `difficulty`, `citadel`, `summoner`, `archive`, `clock`, `trial`, `forge`, `combat`, `last_debrief`, `tower_difficulty`, `rift_manager_state`, `promo_death_handled` |
| `CitadelState` (`core/citadel/CitadelState.gd`) | `difficulty`, `gold`, `gems`, `attribute_stones`, `roster: Array[HeroData]` (**living only**), `facilities: id→level`, `materials: id→count`, `lobby_stress`, `master_level`, `renown`, `highest_floor`, `day`, `hour`, `synthesis_count`, `last_dispatch_in_world_hour`, `current_expedition_is_boss`, `relation_notes` | yes (all; `clock_hours` is a computed getter, not stored) |
| `HeroData` (`core/hero/HeroData.gd`) | full hero record incl. five psych attributes, stats, injuries, skill maps, engravings, bonds, visual DNA | yes via `to_dict()` inside `CitadelState.export_state()` |
| `CombatSimulator` (`core/combat/CombatSimulator.gd`) | live battle: `active`, `status`, `blueprint`, `units`, `interference: InterferenceController`, `log`, `timeline`, `fusions`, `rally`, `portal`, `debrief`, `time_*`, `ce`, `slow_mo`, `kills`, `boss_slain`, `step_accumulator`, `step_index`; private `_hero_map` (hero_id → live `HeroData` in `citadel.roster`), `_emitted_fusions`, `_rng_key` | yes (JSON-safe: `Vector2` → `{x,y}`, blueprint dict, interference state, timeline, emitted fusions; hero map is **not** serialized and is re-bound from `citadel` on load) |
| `InterferenceController` (`core/combat/InterferenceController.gd`) | `ce`, `slow_mo`, `rally_cooldown`, `tactic_post_level` | yes, nested inside combat state |
| `PromotionEngine` (`core/citadel/PromotionEngine.gd`) | one trial: `active`, `hero_id`, `elapsed`, `heart_rate`, `mana_density`, `logs`, `telemetry`, `resolved`, `success`, `death`, `new_star_rank`; private `_hero_name`, `_home_world`, `_last_log_bucket`, `_resolved_hero` | yes except `_resolved_hero` (reset to `null` on import) |
| `ForgeEngine` (`core/citadel/ForgeEngine.gd`) | `active`, `hero_id`, `strikes` | yes |
| `MemorialArchive` (`core/ai/MemorialArchive.gd`) | `relics: Array[Dictionary]` (one per dead hero, deduped by `hero_id`, enshrined flag) | yes |
| `MoebiusSummoner` (`core/gacha/MoebiusSummoner.gd`) | `difficulty`, `atlas: Array[DimensionData]`, `summon_index`, `anomaly_consumed`, `_used_names` | yes (`used_names` sorted names, full atlas dicts) |
| `DilationClock` (`core/time/DilationClock.gd`) | `day`, `hour`, `total_in_world_hours` | yes |
| `TowerGenerator` (`core/tower/TowerGenerator.gd`) | `difficulty`, per-instance `_cache` of `FloorBlueprint` (rebuilt on demand, not saved) | not exported; blueprint is embedded in combat state mid-raid |
| `SeedManager` (autoload) | `account_seed`, `difficulty`, `is_initialized` | seed/difficulty are copied into the controller snapshot (`seed`, `seed_str`, `difficulty`); `SeedManager.initialize` re-derives on import |
| `GameState` (autoload) | only the controller registry + mirrors of seed/difficulty/initialized | re-registered by `GameController.import_state` |
| `EventBus` (autoload) | nothing | — |
| `RiftRaidManager` (static, `core/endgame/RiftRaidManager.gd`) | `static var expansion_enabled: bool`, `static var dispatch_state: Dictionary` — **process-wide, outside GameController** | has its own `export_state()/import_state()/reset_state()`, **not wired** to `GameController.rift_manager_state` |

Process-wide read-only caches (static vars, data never changes during a run):
`SkillFusionGraph._cache`, `EngravingData._cache`, `MonsterFactory._templates_cache`,
`TowerGenerator._authored_data`, `CitadelState._facility_defs/_facility_order`,
`MoebiusSummoner._skill_meta_cache`.

**Identity and lifetime rules**

- `HeroData` objects live only in `citadel.roster` while alive. Death, synthesis fodder and
  promotion failure remove the object from the roster permanently; `alive=false` is set on
  the detached record. There is no resurrection or cloning path (`HeroData.duplicate_hero()`
  exists only for value copies/tests).
- `CombatSimulator` never owns hero state: it builds unit dictionaries copying stats and
  keeps `_hero_map` pointing at the live `HeroData` objects so `_resolve()` writes XP,
  stress, injuries, durability and fusions back to the roster objects. Dead heroes are
  removed from the roster inside `_resolve()` while iterating units (via `_hero_map`, not the
  roster).
- `CitadelState.day/hour` are a **mirror** of `DilationClock`; `GameController` syncs them
  after every clock move (`_sync_citadel_clock`), and `import_state` syncs after restoring
  the clock.
- Derived psychological states are never stored as raw meters: in combat `panicked`,
  `refusal_tag`, `status_tag` are recomputed each step from canonical attributes
  (`stress > 78 and composure < 42` → `[Panicked]`, `loyalty < 32 and composure > 58` →
  `[Distrusts Master]`, bonded ally below 30 % HP and a farther target → `[Protecting Ally]`).
  `lobby_stress` is the one stored aggregate panic meter.
- `last_debrief` overlaps `combat.debrief`: `GameController.tick_combat` copies the debrief
  into `last_debrief` once when the fight leaves `live`; `finish_expedition()` returns it,
  clears it and calls `combat.reset()`.

---

## 4. Lobby loop (citadel)

### 4.1 Time: 1:3 dilation

`DilationClock` (`core/time/DilationClock.gd`):

- `IN_WORLD_SECONDS_PER_REAL_SECOND = 3.0`; start `day = 1`, `hour = 6.0` ("Day 1 · 06:00").
- `advance_real_seconds(real_s)` → `{in_world_seconds, shifts_due, day, hour}`; one shift is
  `SHIFT_IN_WORLD_HOURS = 8.0` in-world hours; `shifts_due` counts complete shifts in the
  span (`floor(hours/8 + 1e-6)`).
- `advance_in_world_hours(h)` → `{hours, shifts_due, day, hour}` (wraps hour mod 24, bumps day).
- `catch_up_offline(real_s)` **only computes** `{capped_real_seconds, in_world_hours, shifts,
  was_capped}` capped at 24 real hours = 72 in-world hours = 9 shifts. It never moves the clock
  or resolves anything.
- The clock itself has no rules: `GameController` decides when shifts resolve.

Two controller entry points:

- `tick_lobby(real_seconds)` — advances the clock at 1:3 and mirrors `citadel.day/hour`; no
  shifts, no lethal events. Intended for a UI timer; **no UI currently calls it** at snapshot.
- `catch_up_offline(real_seconds)` — `clock.catch_up_offline(real_s)`, then (because the clock
  method is pure) `GameController` advances the clock by `res.in_world_hours` itself, syncs
  the citadel, then loops up to `min(shifts, 9)` times: before each shift it checks
  `_would_starve_next_shift()` (`citadel.gold < LobbyUtilityAI.ration_cost(citadel)`) and
  **breaks before the starving shift**; otherwise `_resolve_shift_effects()` (no per-shift
  clock advance — the clock was already moved). Emits `day_advanced` + `state_changed` if any
  shift applied. Returns `{shifts_applied, stopped_for_hunger, was_capped, in_world_hours}`.

### 4.2 A shift (8 in-world hours)

`GameController.advance_shift()`:

1. `clock.advance_in_world_hours(8)`, sync `citadel.day/hour`.
2. `_resolve_shift_effects()`:
   a. `LobbyUtilityAI.resolve_shift(citadel)` (see below).
   b. `citadel.trigger_emergency_levy_if_needed(summoner)` (see 4.4); if a hero joins,
      `SocialBondManager.link_bonds(citadel)` and an event line is appended.
3. Emit `EventBus.day_advanced(day, hour)` then `EventBus.state_changed()`.
4. Return `{ok: true, rations_cost, hungry, levied_hero: HeroData|null, events, hours}`.

`LobbyUtilityAI.resolve_shift(citadel)` (`core/ai/LobbyUtilityAI.gd`) in order:

- **Ration cost** `ration_cost = round(22 * living_count * (1 - min(0.25, 0.05 * mess_hall_level)))`
  (`0` with no living heroes).
- **Hungry** if `gold < cost`: no payment; each living hero `stress +10`, `loyalty −4`,
  `hunger +25` (clamp), one event line. No XP/station work happens on a hungry shift.
- **Fed** otherwise: pay `cost`; every living hero `stress − (7 + max(0, mess_hall_level − 1))`,
  `hunger −40`; terrace 3 gains `+2` loyalty if `vanguard_quarters` is built else `+1`;
  terrace 1 gains `+1` stress; then per-station effects:

  | Station | Effect |
  | --- | --- |
  | `training` | XP `round((22 + floor(strength/4)) * (1 + 0.15 * max(0, training_yard_level − 1)))`; `add_experience` (level-ups logged); `SkillFusionGraph.grant_counter` for the archetype counter (`melee→sword_exp`, `ranged→bow_exp`, `magic→fire_exp`, `support→shield_exp`) ×2 and `training_drills` ×2; any new fusion names are logged and emit `EventBus.skill_fused` |
  | `smithy` | durability `+20` (clamp 100) |
  | `mess` | `stress −8`, `loyalty +2` |
  | `alchemy` | `stress −12` |
  | `tactics` | `composure +2` |
  | `infirmary` | if injured: `treat_one(hero)` — pop last injury, `stress −14`, `loyalty +2` |
  | `idle` | nothing |

- **Overcrowding**: if `citadel.roster.size() > housing_cap()` → `lobby_stress +12`, logged.
  (`add_hero` refuses at cap, so this is only reachable through tampered saves or future
  housing changes.)
- Returns `{rations_cost, hungry, events: Array[String], hours: 8.0}`.

`treat_one(hero)` is also called by `GameController.heal_hero(hero_id)` (40 gold, requires
an injury; emits `state_changed`).

### 4.3 Utility AI

`LobbyUtilityAI.score_actions(hero, citadel)` returns non-negative floats for
`train, craft, eat, rest, duel, mourn`, derived from facility levels (`training_yard`,
`smithy`, `woodworking_alchemy`, `composition_altar`, `mess_hall`, `sparring_arena`,
`memorial_archive`), terrace identity (1→train, 2→craft, 3→rest/duel/eat), best artisan
aptitude, and psychological pressure (`stress ≥ 50`, panic `stress > 78 && composure < 42`,
`sanity < 50`, `loyalty < 35`, `lobby_stress > 40`, support/cook bias). It has **no caller**
in `core/`, `ui/` or `render/` at the snapshot — it is a pure scoring API for UI hints or
future autonomous off-duty behaviour (verification belongs to the planned `TestSimulation`).

### 4.4 Levy (two kinds)

- **Starting levy** (`GameController.start_new_game`): up to `LEVY_SIZE = 5` free
  `summoner.pull("normal", true)` calls (max `MAX_TRIES_LEVY = 15` attempts) added through
  `citadel.add_hero`, then `SocialBondManager.link_bonds`.
- **Emergency Desperate Levy** (`CitadelState.trigger_emergency_levy_if_needed(summoner)`):
  fires only when `roster.size() < 3` **and** `gold < 800` **and** `living_count() <
  housing_cap()`. Does one free normal pull; sets `loyalty = clamp(loyalty − 25, 5, 35)`,
  epithet `"Emergency Levy"` if empty, `add_hero`; returns the hero or `null`. Called after
  every shift (including offline catch-up shifts). Both levies consume the same
  monotonic `summon_index` streams (`BANNER`, `HERO`) as paid pulls.

### 4.5 Other citadel actions (all through `GameController`)

| Action | Implementation | Notes |
| --- | --- | --- |
| `pull(banner)` | checks `living_count < housing_cap`, cost vs gold/gems, then `summoner.pull(banner, false)`, `citadel.add_hero`, `link_bonds` | cost deducted **after** `add_hero` succeeds |
| `assign_hero_to_station` / `set_hero_terrace` | `CitadelState.assign_station` / `set_terrace` | stations: `idle, training, smithy, mess, alchemy, tactics, infirmary`; terrace 1..3 |
| `gift_hero(hero_id, gift_id)` | `GameController.GIFTS` (hardcoded 4 gifts) + `gifting_pavilion` multiplier `1 + 0.10 * level` | see §10 inconsistency #2 |
| `comfort_hero` / `seal_pact` / `spar_hero` | `SocialBondManager.comfort/seal_pact/spar` (30 / 120 gold, spar free) | not exposed in UI at snapshot |
| `fuse_stones()` | needs `composition_altar ≥ 1`, 1 each of `lower_fire_stone`, `lower_water_stone`, `lower_wind_stone`, 300 gold; chance `0.87 + 0.01*(altar_level−1) + 0.005*max(0, best_stationed_alchemist_int−20)` capped 0.99; stream `ALTAR` | pays and consumes stones even on failure; success `attribute_stones += 1` and `materials.lower_attribute_stone += 1` |
| `upgrade_facility(id)` | `CitadelState.upgrade_facility` | cost 0→1 = `build_cost`, L→L+1 = `upgrade_cost_base * L`; cap `min(prototype_max_level, max_level)` (5 in Prototype 0.1); refuses `expansion_only` halls (`crack_of_time_space`) |
| `forecast_synthesis` / `commit_synthesis` | `SynthesisEngine` (static) | 45 % stat transfer, `20*level` XP per fodder, sanity −14 each, stress +10, origin_memory +0.05, lobby stress +11 each, other heroes loyalty −3, one skill picked from fodder `skill_levels` via stream `SYNTHESIS` (same stream for forecast and commit), fodder erased from roster, bonds to fodder cleared, emits `hero_synthesized` per fodder, `lobby_panic_changed`, `state_changed` |
| `start_promotion` / `tick_promotion` / `close_promotion` | `PromotionEngine` instance | see 4.6 |
| `start_forge` / `forge_strike` / `forge_commit` | `ForgeEngine` instance | sweet spot 0.72, max 3 strikes, 200 gold on commit, strength gain `round(4 + quality*10 + (smithy−1)*0.5 + (kiln_hand ? 1.5 : 0))`, "Masterwork " prefix above 0.66, durability 100, `weapon_maker = hero_name`; deterministic (no RNG) |
| `enshrine_relic(relic_id)` | `MemorialArchive.enshrine` | needs free slot (`5 + archive_level − 1`), lobby stress −5, emits `lobby_panic_changed` + `state_changed` |

### 4.6 Promotion trial

`PromotionEngine` states and flow (`core/citadel/PromotionEngine.gd`):

1. `can_attempt`: hero alive, `star_rank < 6`, `level >= level_cap_for_star(star)`, and
   `attribute_stones >= STONE_COST[star]` (1..6).
2. `start`: deducts stones; sets `active`, first log line
   `"Blast doors sealed. Camera signal blocked."`; no signal yet.
3. `tick(citadel, archive, real_dt)` while active and unresolved: per call it computes
   `bucket = floor(elapsed/1.3)` and derives stream `PROMO` keyed `hero_id.hash() + bucket`
   for heart/mana noise (heart 96±36 + noise clamped 60..168; mana 40±28 + noise clamped
   8..96), appends one thematic log per new bucket, appends a telemetry entry, emits
   `EventBus.trial_telemetry(entry)`. At `elapsed >= 8.5` calls `_resolve`.
4. `_resolve`: `score = composure*0.4 + sanity*0.25 + loyalty*0.15 + star*4 + (chamber_level−1)*2`.
   - `score > 62`: `star_rank += 1` (cap 6), `origin_memory += 0.4`, `stress += 16`; if a
     dormant engraving exists it becomes `awakened_engraving` (dormant cleared), otherwise
     `EngravingData.random_id` with stream `PROMO` index `hero_id.hash() + 900000 + risen`;
     emits `promotion_completed(hero, true, risen)`.
   - else: `heart_rate = 0`, final log, `citadel.kill_hero(hero, 0, "Promotion Trial")`
     (emits `hero_died` + `state_changed`), `archive.add_relic(hero, 0, "Promotion Trial")`,
     emits `promotion_completed(hero, false, old_star)`.
5. `close()` clears only a resolved trial.
6. `GameController.tick_promotion` adds the bond consequence once
   (`SocialBondManager.on_hero_died(citadel, trial._resolved_hero, false)` on death, guarded
   by `_promo_death_handled`) and emits `state_changed`. The controller is what the HUD
   calls each frame while a trial is active.

---

## 5. Combat loop

### 5.1 Deploy

`GameController.start_expedition(floor_number, squad_ids = [])`:

- Refuses if a live battle exists, `floor_number` outside 1..100, or
  `floor_number > citadel.highest_floor + 1` ("sealed", reason names the prerequisite floor).
- Refuses with no living heroes. Squad = living heroes matching `squad_ids` in order,
  capped at `MAX_SQUAD = 5`; if none match, the top 5 living heroes sorted by
  `(star_rank desc, level desc, stat sum desc, hero_id asc)`.
- `tower.get_floor(floor_number)` returns the cached `FloorBlueprint`
  (`TowerGenerator`: Floors 1–20 from `data/floors_1_20.json`, 21–100 procedural).
- `combat.start_battle(bp, squad, citadel, archive, {"renown": citadel.renown})`.

`CombatSimulator.start_battle` (`core/combat/CombatSimulator.gd`):

- Rejects null blueprint/citadel/archive, empty living squad, or `active && status == "live"`.
- `reset()`, stores `_citadel`/`_archive`, copies floor/mode/boss name, sets `time_left =
  max(1.0, blueprint.time_limit_sec)`, resets `InterferenceController` with
  `tactic_post_level = citadel.facility_level("tactical_post")`, sets
  `_rng_key = SeedManager.derive_key("CBT", floor_number)`,
  `citadel.current_expedition_is_boss = is_boss_floor or mode == "Boss"`.
- Units: one hero unit per squad member in squad order (index = injury-roll index); enemy
  units expanded from grouped `enemy_squad_definitions` via
  `MonsterFactory.build_enemy(template, floor, difficulty, global_enemy_index)`; boss at
  `(25.6, 9)`, trash in two columns around x≈22.4–24.4; mission structures:
  `gate` at `(3, 9)` for Siege (HP `520 + 40*floor`, defense 6), `cart` at `(4, 9)` moving to
  `(28, 9)` at 1.05 m/s for Escort (HP `260 + 20*floor`, defense 3).
- Hero unit stats: `max_hp = max(20, 48 + stamina*3.2 + star*12 − injuries*14)`;
  attack from archetype factors (`melee 1.35`, `ranged 1.30`, `magic 1.45`, `support 0.65`);
  ranges 1.6 / 6.5 / 5.5 / 4.0 m; intervals 1.25 / 1.5 / 1.65 / 1.55 s; speed
  `2.6 + dex*0.06 + star*0.05`; defense from stamina/star; engraving and fused effects merged
  from `SkillFusionGraph.effects_from` / `EngravingData`.
- Opens with log lines for floor/title/objective and boss; `status = "live"`, `active =
  true`; emits `EventBus.state_changed()`.
- Arena: `ARENA_SIZE = Vector2(32, 18)` metres, origin top-left, x→right, y→down/forward;
  positions clamped with 0.5 m margin; portal `(2.5, 9)`; infiltration goal x≈29.5.

### 5.2 Tick order and fixed-step determinism

`CombatSimulator.tick(real_dt)` (called by `GameController.tick_combat`, which is driven by
the HUD `_process` at display frame rate while `combat.status == "live"`):

```
tick(real_dt):
  if not active or status != "live": return
  dt = clamp(real_dt, 0.0, MAX_FRAME_DT=0.1); if dt <= 0: return
  1. interference.update_ce(dt)                 # REAL time: +regen or -8/s slow-mo drain;
                                                #   auto-disables slow-mo at CE 0
                                                #   (rally_cooldown also decremented here)
  2. mirror ce / slow_mo; log if slow-mo auto-disabled
  3. step_accumulator += dt
  4. while step_accumulator >= FIXED_DT (1/30 s) and status == "live"
       and steps < MAX_STEPS_PER_CALL (8):
         step_accumulator -= FIXED_DT
         _step(FIXED_DT)
         steps += 1
  5. mirror ce / slow_mo

_step(FIXED_DT):
  sim = FIXED_DT * (0.25 if interference.slow_mo else 1.0)   # 0.25× = Tactical Slow-Mo
  time_elapsed += sim; time_left = max(0, time_left - sim)
  tick rally["t"] by sim (clear at <= 0); tick portal["t"] by sim
  for unit_index in 0..units.size()-1:
      _process_unit(unit_index, sim)
  step_index += 1
  _evaluate_status()        # may call _finish(status, text) -> _resolve()

_process_unit(unit_index, sim):
  flash decays
  dead / hp<=0 -> anim "death", return
  structure   -> cart advances toward (28, 9); gate static
  escaped     -> anim "idle", return
  cooldown -= sim
  hero:
      poison tick (min hp 1, never kills; skipped if status_immune)
      _process_hero:
        hit_timer -= sim; rally aura check (radius 4 m)
        _process_hero_psychology (rally / threat / low-HP stress / calm / composure/sanity
          regen; derives panicked + status_tag)
        if portal active: move to portal; inside 4 m -> escaped, return
        if panicked and not rally-covered: flee nearest foe, return
        if has_order: move to order_pos; on arrival clear order, return
        else autonomous: Infiltration -> head for far gate; ranged/magic -> kite at 60–80 %
          of range; melee -> approach to 80 % of range
        cooldown <= 0 and target in range -> _perform_attack(unit_index, ...)
  enemy:
      _enemy_pick_target (heroes, or gate/cart as valid targets in Siege/Escort)
      move until ~80–90 % of range; in range and cooldown ready -> _perform_attack(...)
```

Attack resolution (`_perform_attack`):

1. Fresh stream per attack: `SeedManager.get_stream_for(_rng_key, "CBT_STEP", step_index * 64 +
   attacker_index)` (`RNG_STRIDE = 64`).
2. Strike variance `1 ± 0.15` from the first `next_float()`; cooldown reset to
   `attack_interval`; facing/anim set.
3. Evasion: if target not a structure and `evasion > 0`, next `next_float() < evasion` →
   block/miss (counters still bumped, hero attacker counters see `landed=false`).
4. `raw = attack * variance * _attack_mult(attacker, target)`;
   `def_eff = target.defense * (1.15 if rally_buffed) * 0.5 * (1 − attacker.armor_pierce)`;
   `damage = max(1, max(1, raw − def_eff) * target.taken_mult)`; apply to HP, flash, anim.
5. Hero attacker updates counters (`_hero_attack_counters`, live skill checks/fusions can
   fire mid-raid and emit `skill_fused`). Target reactions: hero struck → stress/memory
   (`_on_hero_struck`); poison weapons set `poison_t = 4 s`. HP ≤ 0 → `_handle_death`
   (cleave for cleave attackers hits up to 3 nearby heroes at 55 %; hero kills counter;
   boss_slain flag; ally-death psychology).
6. Durability ≤ 0 → improvised attack ×0.6 and +2 stress per attack, logged once.

Determinism contract:

- Simulation state advances **only** in whole `FIXED_DT` steps; `real_dt` slicing changes
  how many steps run per call but not the step sequence. Every combat damage/evasion draw
  comes from a fresh stream keyed by `(floor, step_index, attacker_index)`, so step N's draw
  never depends on earlier frames or earlier draws.
- Slow-Mo multiplies **simulated** dt by 0.25 while CE drains in real time (8 CE/s), so
  time-limited mission timers, cooldowns, stress, rally and portal windows all slow down.
- Consequences rolled at resolution use separate, fixed streams: `HURT`
  (`floor*100 + hero_index`) and `DROP` (`floor*7 + drop_slot_index`).
- Caveats in the landed code (not in the contracts):
  - CE regeneration, slow-mo drain, auto-disable and rally cooldown advance once per
    `tick(real_dt)` call in **real** time, not per fixed step. Damage rolls are
    frame-rate independent, but the frame at which slow-mo cuts out (and therefore `sim`
    for the steps in that call) can depend on how `real_dt` is sliced when CE crosses 0.
  - `MAX_FRAME_DT = 0.1` and `MAX_STEPS_PER_CALL = 8` are defensive bounds (inclusive).
  - `RNG_STRIDE = 64` assumes no more than 64 attacker keys per step.
  - The "determinism across 30/60/144 Hz slicing" assertion lives in the planned
    `TestSimulation.gd`; it was not present at this snapshot.

### 5.3 Status evaluation, win/lose, extraction

`_evaluate_status()` runs after every step and evaluates in this order:

1. gate (Siege) destroyed → `defeat` "The Citadel Gate falls."
2. cart (Escort) destroyed → `defeat` "The supply cart is destroyed."
3. no living heroes → `defeat` "The last hero falls."
4. portal active: if `portal.t <= 0` → `_resolve_extraction()`; else if `time_left <= 0` →
   `defeat` (timeout while the portal is open).
5. Infiltration and any living hero at `x >= 28.5` → `victory` "A hero slips through the far gate."
6. Escort and cart `x >= 27.5` → `victory` "The supply cart reaches the far gate."
7. no living enemies → `victory` "All hostiles are down."
8. Boss mode and the boss unit dead → `victory` "The boss falls and the warband breaks."
9. `time_left <= 0` → `defeat` "The expedition runs out of time."

`_finish(status, text)` sets `status`, `active = false`, appends the reason to log/timeline,
and calls `_resolve()` exactly once. `_resolve_extraction()` marks heroes inside 4 m of the
portal (or already `escaped`) as escaped; any living hero outside is killed/lost (counted in
deaths, relic recovered); if at least one escaped → `_finish("extract", ...)` else `defeat`.

`status` values: `idle | live | victory | defeat | extract` (`victory` includes Boss and
objective completions).

### 5.4 Interference Force commands

`InterferenceController` owns only the meter (`ce` 0..100, `slow_mo`, `rally_cooldown`,
`tactic_post_level`; regen `4 + 0.5*tactic_post_level` CE/s when not slow; start cost 5,
drain 8/s; `spend()`/`can_afford()`). `CombatSimulator` validates live state and refusal
logic; every command returns `{ok, reason, refused, tag}`.

| Command | CE | Rules | Effect |
| --- | --- | --- | --- |
| `set_slow_mo(true/false)` | 5 on enable, 8/s real drain | live only; cannot enable below 5 CE; `true` while already on is a no-op success; auto-offs at 0 CE with a log line | `interference.slow_mo` → sim dt ×0.25 while draining |
| `issue_arrow(hero_id, target_pos)` | 25, **only if accepted** | live; CE ≥ 25 required up front; hero must be living/not escaped; refusals in order: `[Panicked]` (stress > 78 && composure < 42) → `[Distrusts Master]` (loyalty < 32 && composure > 58) → `[Protecting Ally]` (bonded ally alive with HP < 30 % and target farther from ally than hero is, by > 0.01 m). Refused: sets `refusal_tag`/`status_tag`, logs `"<name> refuses <tag>"`, adds timeline, emits `EventBus.order_refused(heroData, tag)`, returns `{ok: true, refused: true, tag}` and costs **0 CE**. Accepted: spends 25, sets `order_pos` (clamped) + `has_order`, clears tags | hero walks to the point before resuming autonomous AI |
| `drop_rally_flare(pos)` | 40 | live; rally cooldown (15 s, decremented in real time) must be 0 | sets `rally = {pos, t: 6.0}` (sim seconds); heroes within 4 m instantly lose 20 stress, panic clears, and while inside gain defense ×1.15, stress −30/s, composure/sanity recovery; panicked heroes stop fleeing |
| `emergency_evacuate()` | 80 | live | sets `portal = {pos: (2.5, 9.0), t: 4.0}` (sim seconds), clears all hero orders; heroes run for the portal; resolution as in 5.3 |
| `use_tonic()` | 0 | live; `citadel.materials["tonic"] >= 1` | consumes one tonic, heals the lowest-HP-fraction living hero by 30 % of max HP; returns `hero_id`, `healed` |

### 5.5 Resolution (`_resolve`) — consequences and debrief

Order in `CombatSimulator._resolve()`:

1. Determine `killer` label (boss name → first living enemy name → `"Goblin Frontier"`), base
   rewards from `blueprint.rewards`.
2. Compute payout factors: `full_gold = base_gold`; ×0.5 if `floor_number <= citadel.highest_floor`
   (Garrison Patrol); ×1.10 if any surviving hero has awake engraving `night_market`.
   - victory: gold `round(full_gold)`, gems `base_gems`, renown `6 + floor/2`, XP share
     `floor(base_xp / survivors)` each;
   - extract: gold ×0.5, gems 0, renown 2, XP share `floor(base_xp * 0.6 / survivors)`;
   - defeat: gold ×0.35, gems 0, renown 1, XP share `floor(base_xp * 0.25 / survivors)`.
3. **Drops** (victory only): for each `blueprint.drops` slot, stream `DROP`
   `floor_number*7 + i`, `chance(chance)`: `attribute_stone` / `lower_attribute_stone` →
   `citadel.attribute_stones += 1`; anything else → `citadel.materials[item] += 1`.
4. For each hero unit in unit order:
   - **Fallen**: debrief `deaths` entry; `archive.add_relic(hero, floor, killer)` and relic
     `kills` copied; log/timeline "Relic recovered"; `citadel.kill_hero` (emits `hero_died`);
     `SocialBondManager.on_hero_died(citadel, hero, is_boss_floor)` (partner sanity −10,
     stress +25, `bonded_ally_deaths` counter in boss fights; witnesses stress +4; lobby
     stress +5); partner's fusion check + `skill_fused` events and effect refresh.
   - **Survivor**: copy unit skill counters/levels/acquired skills back to `HeroData`
     (monotonic max), award `silent_infiltration_clears` on cleared Infiltration and
     `ambush_survivals` when cleared on a boss floor with end HP < 35 %; sync base skills +
     `check_fusions` (emit `skill_fused` once per hero/name); stress = unit stress +
     `VICTORY_STRESS 6` / `EXTRACT_STRESS 8` / `DEFEAT_STRESS 16`; sanity/composure synced;
     durability `− (8 + floor*4)`; XP via `add_experience(xp_share)`; **injuries**: defeat
     survivors always heavy; else HP fraction < 35 % → guaranteed heavy; 35–70 % → 30 %
     chance one light injury via `HURT` stream; < 70 % untouched; stress +10 (light) / +18
     (heavy); max 3 injuries, names from `INJURY_POOL`; **near-death engraving**: dormant
     engraving becomes awakened when end HP < 20 % or a heavy injury was taken; append to
     `survivors`.
5. Rewards: if `cleared`, `citadel.highest_floor = max(highest_floor, floor)` and emit
   `floor_cleared(floor)`; add gold/gems/renown to citadel.
6. Final timeline entry, highlights (first line `"<title> cleared."` / `"… failed."` /
   evacuation line; kills; rewards; boss slain; level-ups; fusions; engravings; injuries;
   deaths; last 3 refusal/evacuation log lines), build `debrief`:
   `{floor, title, zone, victory, extracted, status, highlights, timeline, gold, xp, gems,
   renown, kills, elapsed, ce_left, deaths, injuries, fusions, survivors, drops}`.
7. Clear `citadel.current_expedition_is_boss`, emit `EventBus.expedition_finished(debrief)`.

`get_debrief()` returns `{}` until resolved. `get_snapshot()` returns
`{active, status, floor, title, mission_mode, objective_text, time_elapsed, time_left, ce,
slow_mo, units (live array), log, fusions, rally, portal, boss_name, debrief, rally_cooldown,
kills, timeline}`.

### 5.6 Mid-raid persistence hooks

- `CombatSimulator.export_state()` stores everything needed to resume (blueprint dict, units
  with `Vector2 → {x,y}`, `interference`, `rally`, `portal`, `step_accumulator`,
  `step_index`, `log`, `timeline`, `fusions`, `emitted_fusions`, `debrief`).
- `import_state(data, citadel, archive)` restores units (normalising JSON float/bool types and
  filling defaults for missing keys), re-derives `_rng_key = SeedManager.derive_key("CBT",
  floor_number)`, and re-binds `_hero_map` from `citadel.get_hero(hero_id)`. If the payload
  has no blueprint, it regenerates one from `TowerGenerator` using the citadel difficulty.
- Saving mid-raid is explicit: `GameController.save_game()` after any `tick_combat` (tests do
  this; the UI does not).

---

## 6. RNG stream tag table

Streams are pure functions of `(account_seed, tag, index)`. `SeedManager.get_stream(tag,
index)` derives `mix64(mix64(mix64((seed ^ DOMAIN_SALT) & MASK63) ^ (tag.hash() &
0xFFFFFFFF)) ^ (index & MASK63))` (zero → 1, 63-bit); `get_stream_for(owner_seed, tag,
index)` is the same construction with an explicit owner key. The returned
`DeterministicStream` is SplitMix64 (`next_u64`, `next_float` 53-bit, `next_int` inclusive,
`chance`, `pick`, `weighted_index`, `shuffled`, `clone`, `get/set_state`); consuming one stream
never affects another. `core/` simulation must not use `randi()`, `RandomNumberGenerator` or
`Time`.

| Tag | Index / key | Created / consumed by | Purpose |
| --- | --- | --- | --- |
| `ATLAS` | dimension index `i` (0..47) | `MultiverseGenerator.generate_atlas(48)` | one isolated stream per generated dimension (id, name, magic, catastrophe, collapse ticks, palette seed, phonemes, lore) |
| `BANNER` | next `summon_index` (1-based) | `MoebiusSummoner.pull` via `roll_star` | single uniform draw → 1★..4★ via difficulty/banner `RATES`; `roll_star_only` previews the same index without consuming |
| `HERO` | same next `summon_index` | `MoebiusSummoner._generate_hero` | whole hero record: dimension pick, profession, engraving (`EngravingData.random_id` consumes this stream), faction, stats, aptitudes, skills, psych, name, visual DNA |
| `TOWER_NAV` | `floor_number` | `TowerGenerator._build_nav` | room kinds, spanning-tree edges, extra corridors for the floor's nav graph (1..100) |
| `SYNTHESIS` | `citadel.synthesis_count` | `SynthesisEngine._pick_skill` (called by both `forecast` and `commit`) | one skill id picked from fodder-known skills; same key in forecast and commit so the preview matches |
| `PROMO` | `hero_id.hash() + bucket` (`bucket = floor(elapsed / 1.3)`) | `PromotionEngine.tick` | heart-rate noise `next_range(-8, 8)` and mana noise `next_range(-6, 10)` per 1.3 s log bucket |
| `PROMO` | `hero_id.hash() + 900000 + risen` | `PromotionEngine._resolve` on success without dormant engraving | `EngravingData.random_id(stream, risen)` awakening roll |
| `RIVALS` | rival index `i` | `RiftRaidManager.generate_rivals(count)` (locked expansion) | deterministic rival name/emblem/doctrine/renown generation |
| `RIFT` | `derive_key("RIFT", found_index)` (key, not stream) | `RiftRaidManager.start_rift_raid` (locked expansion) | seeds a rival rift run; returns locked in Prototype 0.1 |
| `CBT` → `CBT_STEP` | owner key `derive_key("CBT", floor_number)`; index `step_index * 64 + attacker_index` | `CombatSimulator._perform_attack` via `get_stream_for(_rng_key, "CBT_STEP", ...)` | per-attack strike variance and evasion draw; fresh stream per (step, attacker) so slicing frames never changes rolls |
| `HURT` | `floor_number * 100 + hero_index` (hero index = position in deployed squad, 0-based) | `CombatSimulator._roll_injury` at `_resolve` | light-injury 30 % chance and injury-pool start offset (pool scan picks next injury the hero does not already have) |
| `DROP` | `floor_number * 7 + drop_slot_index` | `CombatSimulator._resolve` (victory only) | one chance draw per `blueprint.drops` entry |
| `ALTAR` | `citadel.day * 100 + citadel.synthesis_count + 1` | `GameController.fuse_stones` | one chance draw against the Composition Altar success rate |

Notes:

- `"TOWER"` appears only in `TestFoundation.gd` as a throwaway tag to prove isolation against
  `"HERO"`; nothing in `core/` consumes `"TOWER"`.
- `DROP` uses the drop-slot index (not the contract's suggested `floor*7 + step`), so the same
  floor's drops repeat identically on every clear. `ALTAR` uses the contract formula; because
  the key has no per-attempt counter, repeated attempts on the same day with the same
  `synthesis_count` and an unchanged chance draw the same result.
- `SeedManager` seeds are masked to 63 bits; ironman JSON carries the seed both as a number
  and as `seed_str` because numbers above 2^53 lose precision in Godot's JSON reader
  (import prefers `seed_str`).

---

## 7. Save / ironman flow

### 7.1 Envelope and atomic write (`core/save/IronmanSerializer.gd`)

```
{"version":1,"checksum":"<sha256 hex of payload JSON>","payload":{ ...snapshot... }}
```

- `SAVE_VERSION = 1`.
- `checksum(payload_json)` = lowercase SHA-256 hex over the UTF-8 payload text using
  `HashingContext` (an empty buffer skips `update()`, yielding the SHA-256 of the empty
  string).
- `save_snapshot(path, snapshot)`: JSON-stringifies `snapshot`, computes the checksum, builds
  the envelope as a single minified line, then writes atomically:
  1. `ProjectSettings.globalize_path(path)`; create the base directory recursively if needed;
  2. open `abs_path + ".tmp"` for writing, `store_string(envelope_json)`, `flush()`,
     check `get_error()`, `close()`;
  3. `DirAccess.rename_absolute(tmp, path)`;
  4. on any failure remove the `.tmp` and return `false` (never throws, never leaves a
     half-written destination).
- `load_snapshot(path)` → `{}` for: empty path/missing file/empty text; no `"payload":`
  marker; unparseable envelope; `version` not a number equal to 1; checksum not 64 chars;
  checksum mismatch; payload not a JSON object. Otherwise returns the payload dictionary.
  `_read_envelope` extracts the payload substring with a string- and escape-aware brace scan
  starting at `"payload":` (`_extract_payload_json`, independent of key order/whitespace),
  parses via a shared `JSON.new().parse()` (`_parse_json`, so corrupt saves do not print
  engine errors), and accepts `stored_checksum` if it equals **either**
  `checksum(payload_json)` (exact payload text) **or** `checksum(JSON.stringify(payload))`
  (canonical re-serialisation fallback, where JSON numbers canonicalise to floats). The file
  header comment still says re-serialisation is rejected; the fallback line relaxes that.
- `has_valid_snapshot(path)` runs the same validation; `delete_snapshot(path)` removes both
  the save and any leftover `.tmp`.
- **JSON number caveat** documented in the serializer: every number parsed back is a float
  (`5 → 5.0`); `HeroData.from_dict`, `CitadelState.import_state`, `CombatSimulator._import_unit`
  etc. cast via `int()`/`float()`/`bool()`. Integers above 2^53 (seeds) cannot round-trip as
  JSON numbers — the controller carries `seed_str` for that reason.

### 7.2 Snapshot contents (`GameController.export_state`)

```
{
  version: 1, seed, seed_str, difficulty, tower_difficulty,
  citadel: CitadelState.export_state(),
  summoner: {difficulty, summon_index, anomaly_consumed, used_names[], atlas[]},
  archive:  {relics[]},
  clock:    {day, hour, total_in_world_hours},
  trial:    PromotionEngine.export_state(),
  forge:    ForgeEngine.export_state(),
  combat:   CombatSimulator.export_state(),
  last_debrief: {},
  rift_manager_state: {},
  promo_death_handled: bool
}
```

`save_game()` = `IronmanSerializer.save_snapshot(save_path, export_state())`; `save_path`
defaults to `user://ironman_slot_1.sav`; `has_save()` = `has_valid_snapshot(save_path)`.

### 7.3 Load order (`GameController.import_state`)

1. Seed from `seed_str` (fallback `seed`), difficulty validated; `SeedManager.initialize`.
2. `citadel.import_state` (requires a non-empty `citadel` dict; calls `CitadelState.setup`
   then restores numbers/facilities/materials/roster of living heroes via `HeroData.from_dict`;
   resets `relation_notes`, `day/hour`, clamps lobby stress).
3. `tower.setup(tower_difficulty or difficulty)` (clears blueprint cache).
4. `archive.import_state`; `clock.import_state` + `_sync_citadel_clock()`.
5. `summoner`: if `atlas` is empty, `setup(diff, generate_atlas(48))`; then `import_state`
   (restores difficulty, atlas, `summon_index`, `anomaly_consumed`, `_used_names`).
6. `trial.import_state`, `forge.import_state`.
7. `combat.import_state(combat, citadel, archive)` — restores units/timers/CE/flags/debrief and
   re-binds `_hero_map` from the restored roster.
8. Restore `last_debrief`, `rift_manager_state` (copy only), `_promo_death_handled`.
9. `GameState.register_controller(self)` + seed/difficulty/initialized mirrors; emit
   `EventBus.state_changed()`.

`load_game()` = `load_snapshot(save_path)` → `import_state(data)` (returns `false` on empty).

### 7.4 Mid-raid save

- Allowed at any point: `export_state()` includes the full live `combat` state (units,
  positions, cooldowns, skill counters, stress, rally/portal timers, CE, slow-mo, `step_index`,
  `step_accumulator`, timeline, emitted fusions). `TestIntegration._test_save_load` saves mid
  Floor-1 raid, loads into a fresh `GameController`, and compares timer, CE, unit count,
  roster ids and live status.
- The saved payload is self-contained for the active battle (blueprint dict included), so a
  restored live raid can be continued with `tick_combat`. Hero objects are re-bound from the
  restored roster, so `_resolve()` after a load writes to the same `HeroData` records.
- Nothing calls `save_game()` automatically (no autosave on shift/pull/expedition/death and
  no save on app exit); the planned UI integration list is in §10.

### 7.5 Ironman rules realised by the flow

- One slot, checksum-enforced, wrong version/tampered/truncated → `{}` → load fails cleanly.
- No resurrection, no clones: dead/fodder heroes are absent from `citadel.export_state().roster`
  (only living heroes are serialized), so loading cannot bring them back.
- Combat RNG is derived from `(account_seed, "CBT", floor)` and the saved `step_index`, not
  from saved per-frame RNG state; reloading a mid-raid snapshot reproduces the same rolls for
  the same steps.

---

## 8. UI ↔ GameController boundary

### 8.1 Contract of the boundary

- `GameController` is the **single** facade every UI script talks to. The UI never mutates
  simulation objects' rules; it calls controller methods and reads controller fields /
  snapshots. `GameState.get_controller()` is the lookup; scripts are written with
  `controller: Variant` and `has_method(...)` guards so a missing controller or method
  degrades to the boot panel / no-op rather than a crash (headless-safe).
- Data flow is **polling**, not signal-driven:
  - `MasterCommandHUD._process(delta)`: if no controller, poll `GameState.get_controller()`
    and refresh the boot panel every 0.5 s; with a controller, if combat is live call
    `controller.tick_combat(delta)` (enter/leave combat mode, refresh combat HUD at 10 Hz),
    else if a promotion trial is active call `controller.tick_promotion(delta)`; auto-open
    the debrief overlay once a debrief exists (deduped by signature); refresh telemetry and
    the active overlay at 10 Hz (`REFRESH_INTERVAL`), roster strip at 4 Hz
    (`POLL_INTERVAL = 0.25 s`).
  - `ThreeTerraceCitadel._process`: advances hero sprites and re-syncs HUD/dossier/pads/sprites
    from `GameState.get_controller()` every 0.25 s.
- The only direct EventBus connection in UI code is `PromotionOverlay` listening to
  `EventBus.trial_telemetry` to append telemetry entries; `ECGCanvas` draws the heart-rate
  polyline from `PromotionEngine.get_snapshot().telemetry`.

### 8.2 What the UI calls on the controller

| UI script | Controller calls |
| --- | --- |
| `ui/hud/MasterCommandHUD.gd` | `start_new_game`, `tick_combat`, `tick_promotion`, `advance_shift`, `finish_expedition`, `pull`, `start_expedition`, `issue_tactical_arrow`, `set_slow_mo`, `drop_rally_flare`, `emergency_evacuate`, `use_tonic`, `get_combat_snapshot`, `get_combat_debrief`, `get_promotion_snapshot`, `get_roster`; plus overlay delegates |
| `ui/hud/SummonOverlay.gd` | `pull("normal" / "advanced")` |
| `ui/hud/SynthesisOverlay.gd` | `forecast_synthesis`, `commit_synthesis` |
| `ui/hud/TowerOverlay.gd` | `tower.get_floor(floor)`, `start_expedition(floor, squad_ids)`, sealed check from `citadel.highest_floor` |
| `ui/hud/MemorialOverlay.gd` | `archive.relics`, `enshrine_relic` |
| `ui/hud/PromotionOverlay.gd` | `start_promotion`, `close_promotion`, `get_promotion_snapshot`, `EventBus.trial_telemetry` |
| `ui/hud/WorkshopOverlay.gd` | `fuse_stones`, `start_forge`, `forge_strike`, `forge_commit`, `get_forge_active`, `heal_hero` |
| `ui/hud/DebriefOverlay.gd` + `PostRaidDebriefPanel.gd` | reads `get_combat_debrief()`; `return_requested` → HUD `finish_expedition()` |
| `ui/dossier/HeroDossierPanel.gd` | `assign_hero_to_station`, `set_hero_terrace`, `start_promotion`, `gift_hero`, `heal_hero` |
| `ui/combat/TacticalSwipeOverlay.gd` | `drop_rally_flare`, `set_slow_mo`, `issue_tactical_arrow`, `get_combat_snapshot`; gesture arbitration: tap (< 180 ms, < 12 px) → rally; hold/drag → slow-mo while held, arrow on release; `simulate_gesture()` drives the same path for tests |
| `render/citadel/ThreeTerraceCitadel.gd` | reads `GameState.get_controller()`, `citadel.roster/facilities`, `get_controller()` null-safe |
| Boot button (`_on_boot_press`) | `load("res://core/GameController.gd").new()`, `start_new_game(seed, diff)`, `GameState.register_controller` |

Direct field reads from UI code are frequent and part of the de-facto boundary:
`controller.citadel` (≈54 references), `controller.combat` (14), `controller.trial` (12),
`controller.archive` (6), `controller.summoner` (3), `controller.clock` (3),
`controller.tower` (2), `controller.forge` (2). `has_method` appears ≈24 times as a guard.

### 8.3 Scene composition (`render/citadel/ThreeTerraceCitadel.gd`)

- Owns the 3D scene: `Camera3D` "MasterEye" (pitch 50°, FOV 32°, distance 30, target
  `(0, 1.6, 0.3)`), `DirectionalLight3D`, `WorldEnvironment`, three terrace meshes with
  stairs, facility pads with `Label3D` names loaded from `data/facilities.json`, pixel-textured
  boxes (nearest filter), one `ModularSpriteAssembler` per living hero (5 billboard layers,
  `billboard_palette.gdshader`, procedural atlas + 16×1 palette LUTs).
- Instantiates `res://ui/hud/MasterCommandHUD.tscn` (layer 20), a `CanvasLayer` holding
  `TacticalSwipeOverlay` above the 3D scene below the HUD, and
  `res://ui/dossier/HeroDossierPanel.tscn` on a layer above the HUD. It wires HUD
  `attach_dossier` / `attach_tactical_overlay` and forwards dossier `promotion_requested`.
- `ModularSpriteAssembler` (`render/hero/`) is presentation-only: `setup_from_hero(hero)`,
  `set_state(state)` (validates against `ANIM_STATES = idle, walk, attack, block, hit, death,
  weapon_swing`), `advance(delta)`, `set_flash`, `set_star_rank`, `get_layer_count() == 5`.
- `UiKit.gd` holds palette tokens (`OBSIDIAN`, `ELEVATED`, `HAIRLINE`, `TEXT`, `MUTED`,
  `CYAN`, `GOLD`, `EMERALD`, `CRIMSON`, `VIOLET`), `MIN_TOUCH = 48`, `PRIMARY_TOUCH = 56`,
  station labels/tones, facility tones, and widget builders. Every overlay extends
  `MoebiusOverlay` (`ui/hud/MoebiusOverlay.gd`) for the framed panel + close/Escape handling.

### 8.4 What the UI does **not** wire (at snapshot)

No UI path calls: `save_game`, `load_game`, `has_save`, `tick_lobby`, `catch_up_offline`,
`upgrade_facility`, `comfort_hero`, `seal_pact`, `spar_hero`, `get_state_snapshot`,
`get_relation_summary`, `RiftRaidManager`, `ReverseHeavenQuest`, or the catalog data files
(`gifts.json`, `injuries.json`, `codex_entries.json`, `iselle_lines.json`,
`rival_masters.json`, `catastrophes.json`, `zones_21_100.json`). The boot panel always starts
a new game; there is no "continue ironman save" affordance, no facility-upgrade button, and
no real-time clock advance in the HUD (the telemetry clock label shows the stored clock).

---

## 9. Externalised data files (`godot/data/`)

All tables are single JSON objects with `version: 1`. Field-level schemas and validation rules
live in `docs/DATA_SCHEMAS.md`; `tools/validate_data.mjs` enforces them (`[PASS]/[FAIL]/[SKIP]`,
exit 1 on failure; core files required, catalogs validated only when present).

| File | Present | Top-level keys | Runtime consumer at snapshot |
| --- | --- | --- | --- |
| `skills.json` | yes | `version, proficiency_notes, skills[23] (15 base + 8 fused/achievement), recipes[8]` | `SkillFusionGraph.load_data()`; `MoebiusSummoner` reads `skills[]` for `uses_per_level` / seeded proficiencies (`SKILLS_PATH`) |
| `engravings.json` | yes | `version, notes, engravings[12]` | `EngravingData.load_all()` |
| `facilities.json` | yes | `version, notes, terrace_names{1..4}, facilities[15]` | `CitadelState._load_facility_defs()` (names, terraces, starter flags, costs, caps, `expansion_only`, `requires_master_level`, effects/capacity); `ThreeTerraceCitadel._load_facilities()` for pad labels |
| `floors_1_20.json` | yes | `version, notes, monsters{11 templates}, floors[20]` | `TowerGenerator._load_authored()` (floors), `MonsterFactory.load_templates()` (monsters) |
| `gifts.json` | yes | `version, gifts[6]` | **not referenced** — `GameController.GIFTS` hardcodes 4 gifts |
| `injuries.json` | yes | `version, injuries[8]` | **not referenced** — `CombatSimulator.INJURY_POOL` hardcodes the 6 canonical names |
| `rival_masters.json` | yes | `version, doctrines[6], emblems[8], rivals[24]` | **not referenced** — `RiftRaidManager` hardcodes handles/titles/emblems/doctrines (feature-gated) |
| `catastrophes.json` | yes | `version, catastrophes[6], magics[6], pigments[6], factions[3]` | **not referenced** — `MultiverseGenerator` hardcodes the lists; `MoebiusSummoner.PALETTES` hardcodes pigment colors |
| `codex_entries.json` | yes | `version, entries[48]` across 5 categories | **not referenced** (no codex/archive UI yet) |
| `iselle_lines.json` | yes | `version, notes, onboarding[6], alerts{10}` | **not referenced** — `IselleOverlay.GUIDE_STEPS` hardcodes 5 onboarding cards; alerts unused |
| `zones_21_100.json` | yes | `version, notes, monster_templates{33}, zones[8 × 10 floors]` | **not referenced** — Floors 21–100 come from hardcoded `TowerGenerator.ZONE_INFO` + `MonsterFactory.ZONE_TEMPLATES` reusing `floors_1_20` templates |

Assets and tools alongside the data:

- `assets/brand/` (`icon.svg`, `icon_192.png`, `icon_512.png`, `splash_1280x720.png`,
  `share_card_1200x630.png`, generated by `tools/assets/gen_brand.py`; see `docs/BRAND.md`)
  and `assets/sprites/` (T5 output; `ModularSpriteAssembler` currently generates its 32×32
  atlas cell / palette LUT textures procedurally in code and does not read these PNGs).
- `tools/godot-check.mjs`: Node ESM wrapper around the two-phase headless protocol; resolves
  the Godot binary (`--godot`, `GODOT_BIN`, `/tmp/opencode/bin/godot`, PATH `godot`), runs
  `--import` (120 s timeout) then `--script res://tests/HeadlessSuite.gd` (300 s / `--timeout`),
  streams raw output to stderr unless `--quiet`, prints one JSON verdict
  `{ok, godot, project, import:{exit, errors, ms}, suite:{exit, passed, failed, suites, errors, ms, result}, tail}`
  on stdout, exit 0 only when both phases exit 0 and neither emits `SCRIPT ERROR` / `ERROR:`
  lines.
- `export_presets.cfg` (+ `docs/EXPORTING.md`): export presets, not referenced at runtime.
- `docs/`: `CONTRACTS.md`, `ARCHITECTURE.md` (this file), `DATA_SCHEMAS.md`, `TESTING.md`,
  `DEVICE_PROFILING.md`, `ROADMAP.md`, `BRAND.md`, `EXPORTING.md`.

---

## 10. Test harness

Detailed mechanics are in `docs/TESTING.md`; summary:

- **Two-phase gate** (must be run from `godot/` or with `--path godot`):
  1. `/tmp/opencode/bin/godot --headless --path godot --import` — refreshes the
     `class_name` cache (`.godot/global_script_class_cache.cfg`), `.uid` files and imports;
     required after adding/renaming any `class_name` script.
  2. `/tmp/opencode/bin/godot --headless --path godot --script res://tests/HeadlessSuite.gd` —
     runs every suite and exits 0/1.
  Green means: import exit 0, suite exit 0, zero `SCRIPT ERROR` / `ERROR:` lines,
  `=== RESULT: P passed, 0 failed across N suites (S skipped) ===` with no unexpected skips,
  and `HEADLESS SUITE PASSED`.
- **`tests/HeadlessSuite.gd`** (`extends SceneTree`) defers `_run`, awaits one
  `process_frame`, then iterates `SUITE_PATHS`:
  `TestFoundation.gd → TestCore.gd → TestSimulation.gd → TestUI.gd → TestIntegration.gd`.
  For each path: missing resource → prints `[suite] SKIP (missing)` and counts it as skipped
  (**does not fail**); load failure / non-`SuiteBase` → one failure; otherwise
  `await suite.run(self)`, reads `suite.summary()`, prints `[suite summary] <file>: P passed,
  F failed`. Totals → `=== RESULT: ... ===`, then `HEADLESS SUITE PASSED` + `quit(0)` or
  `HEADLESS SUITE FAILED` + `quit(1)`. Zero suites run is a failure.
- **`tests/SuiteBase.gd`** (`class_name SuiteBase extends RefCounted`): `section(title)`,
  `check(cond, name, detail)`, `eq`, `not_eq`, `approx`, `is_true`, `is_false`, `summary()`
  → `{passed, failed, total}`; suites override `run(tree)` (coroutine; `await
  tree.process_frame` first). Each check prints `  [PASS] name` / `  [FAIL] name — detail`.
- **Autoload caveat**: `HeadlessSuite.gd` is compiled before autoloads register as globals
  and must not reference `SeedManager`/`EventBus`/`GameState`; suites are `load()`ed at
  runtime and may use them.
- **Suites at snapshot**:

  | Suite | Present | Covers (from the file) |
  | --- | --- | --- |
  | `TestFoundation.gd` | yes | DeterministicStream determinism/clone/ranges; SeedManager stream isolation + export/import; HeroData caps/XP growth/round-trip; core JSON contracts (`skills`, `engravings`, `facilities`, `floors_1_20` incl. F1/F2/F3, bosses 5/10/15/20, facility ids); DimensionData and FloorBlueprint round-trips |
  | `TestCore.gd` | yes | stream determinism/isolation, 48-world atlas uniqueness, phoneme grammar, engravings, gacha rates config/pull contract/hero generation/1000-pull zero clones/anomaly on first Unmeasurable summon/determinism + persistence/rate sanity, serializer round-trip + tamper/truncation rejection + atomic/nested save, DilationClock 1:3 + 24 h cap, RiftRaidManager guardrails, ReverseHeaven locked |
  | `TestSimulation.gd` | **no — planned per contracts** | CitadelState, Synthesis, Forge, Promotion, SkillFusionGraph, TowerGenerator (all 100 floors), CombatSimulator (outcomes, determinism 30/60/144 Hz, extract, injuries, refusals, commands, durability, panic), MemorialArchive, GameController loop |
  | `TestUI.gd` | yes (landed 02:27 UTC; headless result not run by T12) | shader parse/uniforms, `ModularSpriteAssembler`, HUD without controller, `ThreeTerraceCitadel` instantiation/camera (pitch 50°, FOV 32°)/terraces/HUD/recruit sprites, overlay open/close, `HeroDossierPanel`, Summoning Plaza pulls, Synthesis Chamber, Workshop forge, Tower deploy, `TacticalSwipeOverlay` gesture arbitration in a live F1 battle, post-raid debrief, Promotion overlay (ECG blackout), promotion failure + Memorial Archive, ≥ 48×48 touch targets, HUD teardown + null controller |
  | `TestIntegration.gd` | yes | Lead-owned end-to-end Prototype 0.1 loop with seed `424242`: new game (5 levy, 5000 gold / 1500 gems / 3 stones, cap 8, built halls), recruitment + housing cap, labour shifts/rations/training, forge, authored floor gates/sealed floor, Floor 1 auto-battle + debrief + finish, Floor 2, Floor 3 Hobgoblin Chieftain (must be beaten by prepared squad), synthesis, promotion success + lethal failure, Memorial Archive enshrine, ironman save/load incl. mid-raid state, post-prototype gates (24 rivals, locked rift, locked quest, Floor 100 boss blueprint) |

- At the snapshot, a full-suite run would report `TestSimulation.gd` as **SKIP (missing)**;
  do not read `HEADLESS SUITE PASSED` as full coverage until it lands and the `(0 skipped)`
  count is zero. (`TestUI.gd` landed at 02:27 UTC and is listed in `SUITE_PATHS` already.)
- `tools/godot-check.mjs` is the CI-friendly wrapper (§9); it enforces the `SCRIPT ERROR` /
  `ERROR:` scan that the raw `HeadlessSuite.gd` exit code alone does not.
- Headless runs validate logic and scene instantiation only; GPU/FPS and draw-call claims need
  physical-device profiling (`docs/DEVICE_PROFILING.md`).

---

## 11. Extension points

| Want to add | Touch points |
| --- | --- |
| **New content for Floors 21–100 / use the T1 catalog** | Make `MonsterFactory.load_templates()` merge `data/zones_21_100.json` `monster_templates` and `TowerGenerator` read `zones[].floors` (replacing hardcoded `ZONE_INFO`/`ZONE_TEMPLATES`); `FloorBlueprint` stays the currency consumed by `CombatSimulator` and `TowerOverlay` |
| **New floor / mission mode** | `FloorBlueprint.MISSION_MODES`, `TowerGenerator._build_procedural` (and `MODE_TIME_LIMITS`), `CombatSimulator._objective_text_for` / `_evaluate_status` / `_process_hero` / `_enemy_pick_target` for the new win condition; `tools/validate_data.mjs` mission-mode allowlist |
| **New monster template** | `data/floors_1_20.json` `monsters` (or the zones catalog once wired); `MonsterFactory.build_enemy` fields (`boss`, `cleave`, `poison`, `dragon` flags); `CombatSimulator._cleave` / poison tick / `dragon_damage_mult` already read them |
| **New skill / fusion recipe / effect** | `data/skills.json` (`skills[]` with a proficiency `counter` and `uses_per_level`, or `recipes[]` in dependency order); `SkillFusionGraph.MULT_KEYS` + `_merge` for new effect keys; `CombatSimulator._attack_mult/_taken_mult` to consume them; counters are granted in `LobbyUtilityAI.resolve_shift` and `CombatSimulator._hero_attack_counters` |
| **New engraving** | `data/engravings.json` (`grade` C/B/A/S, `trigger_tags`, `effects`); rolls come from `EngravingData.random_id(stream, stars)` (grade weights `GRADE_WEIGHTS_BY_STAR`); combat effects are applied in `CombatSimulator._apply_effects_to_unit` and named special cases (e.g. `night_market` gold) |
| **New gift** | Currently `GameController.GIFTS` (+ `gift_hero`); the intended path is reading `data/gifts.json` and reconciling the `stress` sign convention (JSON negative delta vs code magnitude) |
| **New injury** | Currently `CombatSimulator.INJURY_POOL`; intended source `data/injuries.json` (`hp_penalty` must stay 14 to match `HeroData.injury_hp_penalty`) |
| **New facility / upgrade effect** | `data/facilities.json` entry (`terrace`, `starter_built`, costs, `prototype_max_level`, `effects`); engine effects read facility ids by name (`CitadelState.housing_cap`, `LobbyUtilityAI`, `GameController.gift_hero/fuse_stones/start_forge`, `PromotionEngine`, `MemorialArchive.slots_for`); `ThreeTerraceCitadel` pad layout is procedural from the facilities list; UI needs an upgrade entry point (none at snapshot) |
| **New station** | `CitadelState.VALID_STATIONS`, the `match hero.station` in `LobbyUtilityAI.resolve_shift`, `UiKit.STATION_LABELS`, `HeroDossierPanel.STATION_ORDER` |
| **New overlay** | Extend `MoebiusOverlay` (`_frame_size`, `_on_build`, `refresh`, `open_overlay`/`close_overlay`); register the key in `MasterCommandHUD.OVERLAY_ALIASES` / `OVERLAY_NODE_NAMES` and `_build_overlays`; add a button in `_build_citadel_mode` |
| **New event consumer** | Signals on `EventBus` (never store state there) and/or snapshots on the owning module; UI should keep polling as the primary path and treat signals as notifications |
| **New RNG domain** | Add a new tag + index scheme in the calling module (never reuse a tag with a colliding index space); register it in the §6 table; keep indexes pure functions of persistent state so saves reproduce |
| **Unlock post-prototype content** | `RiftRaidManager.PROTOTYPE_EXPANSION_ENABLED` / `expansion_enabled` (and wire `GameController.rift_manager_state` to `RiftRaidManager.export_state()/import_state()/reset_state()`), `ReverseHeavenQuest.FEATURE_ENABLED`, and build `crack_of_time_space` in `facilities.json` (`expansion_only: true`, `prototype_max_level: 0` today) |
| **Save schema change** | Bump `IronmanSerializer.SAVE_VERSION` and `GameController.SAVE_VERSION` together; `load_snapshot` rejects any other envelope version; keep `seed_str` for 64-bit seeds and add tolerant defaults in `import_state`/`from_dict` for new fields |
| **New offline/time behaviour** | `DilationClock` stays pure arithmetic; put rule application in `GameController.catch_up_offline` / `advance_shift` (lobby) — combat timers belong in `CombatSimulator._step` |
| **New autoload** | Avoid unless truly global; if required, add to `project.godot` after `SeedManager`, never give it a `class_name`, and remember `HeadlessSuite.gd` must not reference it |

---

## 12. Contract vs implementation notes (snapshot)

Items found while writing this document, with evidence. None were changed here (docs-only task).

| # | Area | `docs/CONTRACTS.md` says | Landed code does | Where |
| --- | --- | --- | --- | --- |
| 1 | Floors 21–100 content | T1 catalog (`data/zones_21_100.json`) authors 8 zones × 10 floors + 33 new monster templates; validator cross-checks it | File exists but **nothing loads it**. `TowerGenerator`/`MonsterFactory` read only `data/floors_1_20.json` and hardcode `ZONE_INFO` + `ZONE_TEMPLATES` reusing goblin/drake templates (no renamed titles), so late floors show early enemy names/stats that differ from the catalog | `core/tower/TowerGenerator.gd:21-39`, `core/tower/MonsterFactory.gd:22-47`, `data/zones_21_100.json` |
| 2 | Catalog data files | Wave-2 catalogs (`gifts`, `injuries`, `rival_masters`, `catastrophes`, `codex_entries`, `iselle_lines`) externalise content | **Zero references** to these files in `core/`, `ui/`, `render/`. Hardcoded duplicates: `GameController.GIFTS` (4 gifts vs 6 in JSON), `CombatSimulator.INJURY_POOL` (6 vs 8), `RiftRaidManager` names/emblems/doctrines, `MultiverseGenerator` catastrophes/magics/pigments/factions + `MoebiusSummoner.PALETTES`, `IselleOverlay.GUIDE_STEPS` (5 cards vs 6 onboarding + 10 alerts) | `core/GameController.gd:21-26`, `core/combat/CombatSimulator.gd:139`, `core/endgame/RiftRaidManager.gd:41-67`, `core/world/MultiverseGenerator.gd:25-47`, `ui/hud/IselleOverlay.gd:6-19` |
| 3 | `MoebiusSummoner.pull` wallet | "Charges cost unless `free`; checks cost" | Summoner has no wallet: never checks or deducts; returns `cost_gold`/`cost_gems` (documented in its header). `GameController.pull` checks housing/cost first, calls `summoner.pull`, adds the hero, then deducts — if `add_hero` fails after a successful pull the hero and `summon_index` advance are lost without charge | `core/gacha/MoebiusSummoner.gd:10-13,165-205`, `core/GameController.gd:215-248` |
| 4 | Promotion death handling | `tick` resolves failure; GameController calls `SocialBondManager.on_hero_died` for death | `GameController.tick_promotion` reads private `trial._resolved_hero`; `PromotionEngine.import_state` sets `_resolved_hero = null`, so a snapshot taken after resolution but before that call loses the bond consequence (mitigated in practice because `_promo_death_handled` is persisted) | `core/GameController.gd:432-441`, `core/citadel/PromotionEngine.gd:52-53,273` |
| 5 | Fixed-step determinism | Outcomes frame-rate independent; RNG keyed per (tick, unit); test slices 30/60/144 Hz | Damage/evasion rolls are per-(step, attacker) as specified. **But** `interference.update_ce(real_dt)` + rally cooldown advance once per `tick(real_dt)` call in real time, so slow-mo auto-disable timing (and thus `sim` for steps in that call) can depend on frame slicing. `MAX_FRAME_DT=0.1`, `MAX_STEPS_PER_CALL=8`, `RNG_STRIDE=64` are additional undocumented bounds | `core/combat/CombatSimulator.gd:18-25,576-615` |
| 6 | Drop RNG index | `SeedManager.get_stream("DROP", floor*7 + step)` | Uses `floor_number * 7 + drop_slot_index`; drops for a given floor repeat identically on every clear (HURT matches the contract's `floor*100 + hero_index`) | `core/combat/CombatSimulator.gd:1543` |
| 7 | Altar RNG | Formula `ALTAR, day*100 + synthesis_count + 1` | Implemented verbatim; same-day attempts with unchanged chance and no synthesis share the same single draw, so repeat outcomes correlate until day or `synthesis_count` changes | `core/GameController.gd:374-375` |
| 8 | Extract/defeat stress, XP, extras | Victory stress +6, otherwise +16; defeat XP 25 %; extract gold 50 % | `VICTORY_STRESS 6`, `EXTRACT_STRESS 8`, `DEFEAT_STRESS 16`; extract XP factor 0.6; extra `night_market` +10 % gold; extract survivors use normal HP-band injuries (only defeat forces heavy) | `core/combat/CombatSimulator.gd:121-139,1521-1532,1631-1657` |
| 9 | Monster balance | `difficulty_multiplier`, `floor_scale` only | Additional pacing multipliers `AUTHORED_HP_PACE 8.5`, `AUTHORED_ATTACK_PACE 0.72`, `PROCEDURAL_HP_PACE 3.5`, `PROCEDURAL_ATTACK_PACE 0.72`, `DEFENSE_PACE 0.85` (documented as headless tuning) | `core/tower/MonsterFactory.gd:13-19,165-172` |
| 10 | Offline catch-up | `clock.catch_up_offline` then apply up to 9 shifts via `_apply_shift()` | Clock method is pure (never moves clock, as its own contract states); controller advances the clock by the whole capped span up-front, then loops shifts without per-shift clock advance. Returned keys match contract + extra `in_world_hours` | `core/time/DilationClock.gd:62-77`, `core/GameController.gd:147-176` |
| 11 | `rift_manager_state` persistence | export/import "everything … rift_manager_state"; RiftRaidManager persists via its own `export_state` | `GameController.rift_manager_state` is always `{}`; `RiftRaidManager` keeps process-wide `static var expansion_enabled/dispatch_state` and is never synced, reset on new game, or imported. A test flipping the gate leaks into later suites unless it calls `reset_state()` | `core/GameController.gd:36,62,662,727-730`, `core/endgame/RiftRaidManager.gd:69-72,99-127` |
| 12 | Gift scaling & sign | `gifting_pavilion` scales loyalty "+10 %/level above 0"; gift catalog in `data/gifts.json` | Multiplier is `1 + 0.10 * pavilion_level`, so level 1 already grants +10 %; `GIFTS` stores stress as a positive relief magnitude (JSON stores negative deltas); only 4 gifts exist in code | `core/GameController.gd:21-26,289-292` |
| 13 | Unused event / dimension clock | `collapse_clock_expired(dimension_id)` in EventBus; dimensions carry `collapse_clock_ticks` | Signal declared, never emitted; no collapse countdown logic exists yet | `core/EventBus.gd:10`, `core/world/MultiverseGenerator.gd` |
| 14 | `get_state_snapshot` key | `"printable legacy"` mentioned loosely | Returned key is `printable_legacy` (plus additive `master_level`, `seed`, `relics`, …) | `core/GameController.gd:95-118` |
| 15 | UI coverage of controller API | UI delegates every action to the controller | Not wired in UI at snapshot: `save_game`/`load_game`/`has_save`, `tick_lobby`, `catch_up_offline`, `upgrade_facility`, `comfort_hero`/`seal_pact`/`spar_hero`; boot always starts a new game. UI also reads controller internals directly (`controller.citadel` etc.) and guards with `has_method`, so absent methods fail silently | `ui/hud/MasterCommandHUD.gd`, §8.4 |
| 16 | Test suite completeness | `HeadlessSuite` lists five suites (`TestFoundation`, `TestCore`, `TestSimulation`, `TestUI`, `TestIntegration`) | `TestSimulation.gd` was still absent at snapshot → reported as SKIP, not failure; a green run proves only `TestFoundation`, `TestCore`, `TestUI`, `TestIntegration`. (Combat determinism, mid-raid command tests and per-module sim tests are not yet present in a runnable suite, and the "planned" rows in §10 are not verified by T12.) | `tests/HeadlessSuite.gd:12-18`, `tests/suites/` |
| 17 | Serializer checksum fallback | "SHA-256 checksum over the exact payload JSON … any … re-serialisation … rejected" | `_read_envelope` accepts `checksum(payload_json)` **or** `checksum(JSON.stringify(payload))` (canonical re-serialisation fallback); file header still claims re-serialisation is rejected. Also `_extract_payload_json` was upgraded from `rfind("}")` to a string/escape-aware brace scan, and parsing switched to `JSON.new().parse()` to avoid engine error spam | `core/save/IronmanSerializer.gd:3-14,138-196` |
| 18 | Small additive fields | Contracts are a floor | Additive fields/methods exist (e.g. `CitadelState.clock_hours`, `current_expedition_is_boss`, `relation_notes`; `SocialBondManager.on_hero_died(..., in_boss := false)`; `SkillFusionGraph.sync_counters/check_fusions_dict/effects_from`; `CombatSimulator.get_snapshot()` extra `rally_cooldown/kills/timeline`; `MoebiusSummoner.roll_star/roll_star_only`) — callers and tests should tolerate them | respective files |
