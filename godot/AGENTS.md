# AGENTS.md — Moebius: First Expedition (Godot 4.8)

Operating rulebook for AI agents working in `godot/` (the Godot 4.8 project of the
Prototype 0.1 "Master-POV" colony autobattler). Design intent lives in
`../attachments/Pasted text.txt` (GDD). Module boundaries and exact APIs live in
`docs/CONTRACTS.md` — read it before touching any file.

## 1. Engine & CLI verification protocol (Godot 4.8 Stable)

- Target engine: **Godot 4.8 Stable**, Mobile renderer (`renderer/rendering_method="mobile"`),
  GDScript 2.0, MIT licence. Binary on this machine: `/tmp/opencode/bin/godot`.
- Mandatory two-step headless validation, run from `godot/`:

  ```bash
  /tmp/opencode/bin/godot --headless --path . --import
  /tmp/opencode/bin/godot --headless --path . --script res://tests/HeadlessSuite.gd
  ```

- Exit code 0 with zero `SCRIPT ERROR` / `ERROR:` lines and zero failing checks is the gate.
- `--import` refreshes the global `class_name` cache and imports assets. Run it after adding
  or renaming a `class_name` script, before running the suite.
- `tests/HeadlessSuite.gd` is compiled before autoloads register as globals — it must never
  reference `SeedManager`, `EventBus` or `GameState` directly. Suite scripts are loaded at
  runtime and may use them freely.

## 2. Eight mandatory coding-agent operating rules

1. Inspect the actual repository before changing anything.
2. Never replace working systems simply because implementing them from scratch is easier.
3. Never create placeholder implementations to satisfy tests.
4. Never modify acceptance tests just to make an implementation pass.
5. Implement and verify one module at a time.
6. Report actual test output and distinguish successful tests from unverified requirements.
7. Stop expansion when a vertical-slice requirement fails.
8. Never claim mobile performance based solely on headless testing (gacha RNG and logic use
   deterministic boundary tests; GPU/FPS and draw-call claims need physical device profiling).

## 3. Scope boundary: Prototype 0.1 gate

Active scope is strictly Prototype 0.1 (one compact three-terrace settlement, a roster of
5–8 unique procedural recruits, Goblin Frontier floors 1–3 with the Floor 3 Hobgoblin
Chieftain boss, autonomous 5-person autobattler with Interference Force commands, the
Synthesis sacrifice, the Promotion Chamber blackout trial, permadeath + Memorial Archive).
Floors 4–100 are supported by the procedural tower generator; the Crack of Time & Space,
Trainee Dispatch, 7★ / Book of Reverse Heaven endgame and rival-Master rifts stay behind
clean feature gates (locked in Prototype 0.1).

## 4. Data contracts (externalised JSON, `res://data/`)

Balance and content definitions live outside GDScript logic:

- `res://data/skills.json` — base skills, proficiency counters/thresholds, 8 fusion and
  achievement recipes with effects.
- `res://data/engravings.json` — dormant/awakened engravings, grades, trigger tags, effects.
- `res://data/facilities.json` — citadel halls, terrace assignment, costs, caps, effects.
- `res://data/floors_1_20.json` — monster templates and authored floors 1–20 (boss floors
  5/10/15/20; floors 1–3 are the Prototype 0.1 gate).

## 5. Canonical layout

```
res://
├── project.godot
├── core/
│   ├── rng/        SeedManager.gd (autoload), DeterministicStream.gd
│   ├── world/      DimensionData.gd, MultiverseGenerator.gd
│   ├── hero/       HeroData.gd, EngravingData.gd
│   ├── gacha/      MoebiusSummoner.gd
│   ├── citadel/    CitadelState.gd, SynthesisEngine.gd, PromotionEngine.gd, ForgeEngine.gd
│   ├── ai/         LobbyUtilityAI.gd, SocialBondManager.gd, MemorialArchive.gd
│   ├── tower/      FloorBlueprint.gd, TowerGenerator.gd, MonsterFactory.gd
│   ├── combat/     CombatSimulator.gd, SkillFusionGraph.gd, InterferenceController.gd
│   ├── save/       IronmanSerializer.gd
│   ├── time/       DilationClock.gd
│   ├── endgame/    RiftRaidManager.gd, ReverseHeavenQuest.gd
│   ├── EventBus.gd (autoload), GameState.gd (autoload), GameController.gd (facade)
├── render/
│   ├── citadel/    ThreeTerraceCitadel.tscn (+ .gd)
│   ├── hero/       ModularSpriteAssembler.gd
│   └── shaders/    billboard_palette.gdshader
├── ui/
│   ├── hud/        MasterCommandHUD.tscn (+ .gd, overlays, debrief)
│   ├── dossier/    HeroDossierPanel.tscn (+ .gd)
│   └── combat/     TacticalSwipeOverlay.gd
├── data/           skills.json, engravings.json, facilities.json, floors_1_20.json
└── tests/          HeadlessSuite.gd, SuiteBase.gd, suites/Test*.gd
```

Autoload order in `project.godot`: `SeedManager` → `EventBus` → `GameState`.
`rendering/textures/canvas_textures/default_texture_filter=0` (Nearest), landscape mobile
viewport 1280×720, `window/handheld/orientation=4` (sensor landscape).

## 6. Persistent simulation conventions

- 1:3 time dilation: 1 real day = 3 in-world days; 1 real hour = 3 in-world hours; 1 in-world
  day = 8 real hours. Shifts are 8 in-world hours. Offline catch-up caps at 24 real hours
  (72 in-world hours / 9 shifts) and pauses before lethal events or a starvation wipe.
- Active raids run on the real-time raid clock; Tactical Slow-Mo is 0.25× timescale and
  drains Command Energy (5 CE activation + 8 CE/s; directional arrow 25 CE; rally flare 40 CE,
  15 s cooldown, 4 m radius, 6 s buff; Emergency Evacuate 80 CE, 4 s portal window).
- Combat runs on a fixed timestep with RNG keyed per (tick, unit), never per frame, so
  outcomes are frame-rate independent and ironman saves cannot be re-rolled by frame slicing.
- The dead stay dead and every pull is unique: no resurrection, no clones, no save-scumming.
  Dead or sacrificed heroes are removed from the roster; weapons of the fallen go to the
  Memorial Archive.
- Derived psychological states (fear, panic, obedience, refusals) are computed at runtime
  from the five canonical attributes (`loyalty`, `stress`, `composure`, `sanity`,
  `origin_memory`) plus bonds/engraving/fusion effects — never stored as raw meters.

## 7. Reporting

Report raw test output (counts + failing names), files changed, and any contract deviations.
Do not git commit; the lead integrates and commits.
