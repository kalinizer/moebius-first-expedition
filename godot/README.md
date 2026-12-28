# Moebius: First Expedition — Godot 4.8 project

Prototype 0.1 of the Master-POV colony autobattler, implemented in **Godot 4.8 Stable**
(GDScript 2.0, Mobile renderer, 2.5D semi-pixel presentation, tilted bird's-eye camera).

You are the **Master** behind the Moebius client: pull unique recruits (zero clones,
permadeath), run a three-terrace citadel, sacrifice fodder in the Synthesis Chamber, wait
outside the sealed Promotion Chamber reading only heart-rate telemetry, and steer five
autonomous heroes through the Goblin Frontier with Command Energy, arrows, rally flares and
Tactical Slow-Mo.

## Run it

Requirements: Godot **4.8** (standard build; no C#/.NET needed). On this machine the binary is
`/tmp/opencode/bin/godot`.

```bash
# Headless import: refreshes the class_name cache and imports assets (run first)
/tmp/opencode/bin/godot --headless --path godot --import

# Headless validation suite (exit code 0 = green)
/tmp/opencode/bin/godot --headless --path godot --script res://tests/HeadlessSuite.gd

# Play it (desktop or Android/iOS export using the Mobile renderer)
/tmp/opencode/bin/godot --path godot
```

From the editor: open `godot/project.godot` in Godot 4.8 and press **F5**. The main scene is
`res://render/citadel/ThreeTerraceCitadel.tscn`.

## Controls

| Input | Action |
| --- | --- |
| One-finger tap / left click | Select a hero (dossier), use a pad, press a HUD button |
| Two-finger drag / pinch | Pan and zoom the citadel camera (single-finger input never moves the camera) |
| Combat: tap the ground | Drop a **Rally Flare** (40 CE, 15 s cooldown, 4 m radius, clears panic) |
| Combat: hold + drag on the ground | **Tactical Slow-Mo** (0.25×; 5 CE activation + 8 CE/s) and draw a directional order arrow (25 CE) |
| Combat HUD | Boss HP bar, countdown, CE gauge, squad strip, Tonic, **Evacuate** (80 CE, 4 s portal) |

Autonomous heroes obey only when their derived psychological state allows it. A refused
order is free, logs `refuses [Tag]`, and shows one of `[Panicked]`, `[Distrusts Master]`,
`[Protecting Ally]` — computed at runtime from `loyalty`, `stress`, `composure`, `sanity`
and `origin_memory` plus bonds, engraving and fusion effects.

## Prototype 0.1 scope

- One stepped three-terrace settlement: Lower Courtyard (Summoning Plaza, Rookie Barracks
  cap 8, Training Yard, Memorial Archive), Middle Terrace (Mess Hall, Smithy, Woodworking &
  Alchemy, Composition Altar, Synthesis Chamber), High Keep (Vanguard Quarters, Sparring
  Arena, Tactical Post, Promotion Chamber, Gifting Pavilion).
- 5 levy recruits + zero-clone gacha (Normal 1,000 gold / Advanced 500 gems) on Standard,
  Hardcore and Unmeasurable account seeds; Unmeasurable guarantees a 1★ Self-Aware Anomaly.
- Goblin Frontier **Floors 1–3**: two Annihilation skirmishes then the **Hobgoblin Chieftain**
  boss at Floor 3 (`data/floors_1_20.json`). Floors 4–20 are authored; Floors 21–100 are
  procedural (10 biome brackets, boss every 10th floor, elite every 5th).
- 5-person autobattler with fixed-step deterministic simulation, eight fusion/achievement
  recipes, in-combat stress/sanity dynamics, weapon durability, XP and level growth.
- Synthesis (permanent fodder deletion, 45% stat transfer, sanity loss, lobby panic),
  Promotion Chamber blackout trial (8.5 s ECG + mana telemetry, success or permadeath),
  permadeath → Memorial Archive relics, anti-softlock Emergency Desperate Levy.
- 1:3 time dilation (1 real hour = 3 in-world hours), 8-hour shifts, offline catch-up cap
  24 real hours / 9 shifts that pauses before starvation.
- Ironman saves: atomic SHA-256-checksummed snapshot under `user://ironman_slot_1.sav`,
  including mid-raid state.

Locked behind feature gates for the post-prototype roadmap: Crack of Time & Space rival
Master rifts, Trainee Dispatch contracts, 7★ Exceed ascension and the Book of Reverse Heaven
(`core/endgame/`).

## Architecture map

```
core/
  rng/        SeedManager (autoload, SplitMix64 stream tree), DeterministicStream
  world/      DimensionData, MultiverseGenerator (48-world atlas)
  hero/       HeroData (three-axis schema), EngravingData
  gacha/      MoebiusSummoner (banners, rates, unique hero factory)
  citadel/    CitadelState, SynthesisEngine, PromotionEngine, ForgeEngine
  ai/         LobbyUtilityAI, SocialBondManager, MemorialArchive
  tower/      FloorBlueprint, TowerGenerator, MonsterFactory
  combat/     CombatSimulator, SkillFusionGraph, InterferenceController
  save/       IronmanSerializer        time/ DilationClock
  endgame/    RiftRaidManager, ReverseHeavenQuest (feature-gated)
  EventBus, GameState (autoloads), GameController (single simulation facade)
render/       ThreeTerraceCitadel.tscn/.gd, ModularSpriteAssembler.gd,
              shaders/billboard_palette.gdshader
ui/           hud/MasterCommandHUD (+ overlays, blotting ECG blackout, debrief),
              dossier/HeroDossierPanel, combat/TacticalSwipeOverlay
data/         skills.json, engravings.json, facilities.json, floors_1_20.json
tests/        HeadlessSuite.gd, SuiteBase.gd, suites/Test*.gd
```

`docs/CONTRACTS.md` is the module contract (APIs, data shapes, ownership); `AGENTS.md` holds
the operating rules and verification protocol. Design intent lives in the repository's
`attachments/Pasted text.txt` (GDD).

## Verification status

`tests/HeadlessSuite.gd` executes `TestFoundation` (seed tree, typed contracts, JSON data),
`TestCore` (atlas, gacha, engravings, serializer, clock, endgame gates), `TestSimulation`
(citadel, synthesis, promotion, forge, AI, tower, combat, GameController), `TestUI` (shader,
citadel scene, HUD, dossier, assembler, tactical overlay, 48 dp touch targets) and
`TestIntegration` (the complete Prototype 0.1 loop end to end, including save/load mid-raid).
Headless results validate simulation logic and scene instantiation only; real-device
GPU/FPS and draw-call profiling must be done on physical Android/iOS hardware.
