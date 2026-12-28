# Testing the Godot project (headless harness)

How the validation harness under `godot/tests/` works, how to run all or one suite, how to add a
suite, what each `Test*.gd` covers today, how to read failures, and what headless runs cannot prove.

Binary on this machine: `/tmp/opencode/bin/godot` (Godot **4.8.stable**, Mobile renderer project).
All commands below assume the repo root unless noted; `--path godot` points Godot at `godot/`.

---

## 1. The gate

```bash
/tmp/opencode/bin/godot --headless --path godot --import
/tmp/opencode/bin/godot --headless --path godot --script res://tests/HeadlessSuite.gd
```

A run is green only when **all** of these hold:

1. the `--import` pass exits `0`;
2. the suite run exits `0`;
3. the combined output contains **zero** `SCRIPT ERROR` and zero `ERROR:` lines;
4. `=== RESULT: P passed, 0 failed across N suites (0 skipped) ===` — watch `skipped`;
5. the last marker line is `HEADLESS SUITE PASSED`.

`HeadlessSuite.gd` itself only sets the exit code from condition 4 (failed checks / zero suites
run). Conditions 1–3 are enforced by `godot/tools/godot-check.mjs` or by you reading the output.
(`--path .` works too when your cwd is `godot/`.)

---

## 2. Why two phases

**Phase 1 — `--import`.** Godot refreshes the global `class_name` cache
(`.godot/global_script_class_cache.cfg`), registers script `.uid` files and imports assets. The
`.godot/` directory is git-ignored, so every fresh checkout, and every change that adds or renames
a `class_name` script, needs a fresh import before scripts can resolve globals such as
`SuiteBase`, `HeroData`, `TowerGenerator`, etc. Skipping it typically surfaces as
`Identifier not found: SuiteBase` / `Could not find type "X"` compile errors in phase 2.

**Phase 2 — `--script res://tests/HeadlessSuite.gd`.** Runs the `SceneTree` entry script
headlessly: no window, no GPU rendering, no manual input. The autoloads (`SeedManager`, `EventBus`,
`GameState`) are created from `project.godot`, suites execute synchronously-ish on the main thread
with `await tree.process_frame` yields, checks are printed, and the process exits with
`quit(0|1)`.

---

## 3. How `HeadlessSuite.gd` works

`tests/HeadlessSuite.gd` extends `SceneTree` and is deliberately tiny:

- `_initialize()` schedules `_run.call_deferred()`.
- `_run()` first `await process_frame` (lets the tree and autoloads come up), prints
  `=== MOEBIUS HEADLESS SUITE ===`, then walks `SUITE_PATHS` in order:

  ```gdscript
  const SUITE_PATHS: Array[String] = [
      "res://tests/suites/TestFoundation.gd",
      "res://tests/suites/TestCore.gd",
      "res://tests/suites/TestSimulation.gd",
      "res://tests/suites/TestUI.gd",
      "res://tests/suites/TestIntegration.gd",
  ]
  ```

- For each path:
  - missing resource → prints `[suite] SKIP (missing): <path>`, increments `suites_skipped`,
    **does not fail**;
  - `load(path) as GDScript` returns null → counts as one failure;
  - `script.new()` is not a `SuiteBase` → counts as one failure;
  - otherwise prints `=== SUITE <file> ===`, **`await suite.run(self)`**, reads
    `suite.summary()`, accumulates `passed`/`failed`, prints
    `[suite summary] <file>: P passed, F failed`.
- Finally prints
  `=== RESULT: P passed, F failed across N suites (S skipped) ===`, then
  `HEADLESS SUITE PASSED` + `quit(0)`, or `HEADLESS SUITE FAILED` + `quit(1)`. If no suite ran at
  all it fails with `HEADLESS SUITE FAILED: no suites executed`.

Suites are loaded **at runtime** with `ResourceLoader.exists` + `load`, not preloaded as constants.
That is what makes it safe to call `script.new()` on a script that references autoloads.

### Exit codes

| Exit | Meaning |
| --- | --- |
| `0` | Every executed check passed, at least one suite ran. Missing suites do **not** change this. |
| `1` | A suite failed to load, did not extend `SuiteBase`, had ≥ 1 `[FAIL]` check, or zero suites ran. Also a parse/compile error in the phase-2 entry script. |
| other | Killed by timeout (the wrapper maps this to `124`), signal, or crash. |

Because missing paths are skipped and not failed, a green `HeadlessSuite` with
`(3 skipped)` only proves the remaining two suites passed. Check the `skipped` count (and the
`[suite summary]` lines) before treating a run as complete.

---

## 4. Autoload compile caveat

`project.godot` registers three autoloads, in order: `SeedManager` → `EventBus` → `GameState`.
When Godot starts with `--script res://tests/HeadlessSuite.gd`, that top-level script is compiled
**before** the autoload singletons exist as global identifiers. Therefore:

- **`HeadlessSuite.gd` must never name `SeedManager`, `EventBus` or `GameState` directly.** No
  type annotations, no calls, not even inside strings-as-code. Keep it to paths, `load`, `new`,
  `await`, `summary`, `quit`.
- Suite scripts (`tests/suites/Test*.gd`) are `load`ed later, once the autoloads are live, so they
  may call `SeedManager.initialize(...)`, listen to `EventBus`, use `GameState`, etc. directly —
  as `TestFoundation.gd` and `TestIntegration.gd` do.
- The same rule applies to any temporary runner script you pass via `--script`: it must extend
  `SceneTree`, must not reference autoloads at top level, and must `load` suites at runtime.
- Autoload scripts themselves declare no `class_name`; their names come only from `project.godot`.

---

## 5. `SuiteBase` API

`tests/SuiteBase.gd` is `class_name SuiteBase extends RefCounted`. Every suite does
`extends SuiteBase` and overrides `func run(tree: SceneTree) -> void`.

| Member | Behaviour |
| --- | --- |
| `var results: Array[Dictionary]` | Every recorded check as `{"name", "passed", "detail"}`. |
| `section(title: String) -> void` | Prints `  -- <title>` as a section header. |
| `check(condition: bool, test_name: String, detail: String = "") -> bool` | Records a result, prints `  [PASS] <name>` or `  [FAIL] <name> — <detail>`, returns `condition`. Use the return value for early exits or branching. |
| `eq(actual, expected, test_name) -> bool` | Passes when `actual == expected`; on failure prints both values' types. |
| `not_eq(actual, unexpected, test_name) -> bool` | Passes when `actual != unexpected`. |
| `approx(actual: float, expected: float, tolerance: float, test_name) -> bool` | Passes when `absf(actual - expected) <= tolerance`; failure detail shows `expected ± tol, got`. |
| `is_true(condition, test_name, detail = "")` / `is_false(...)` | Strict boolean variants. |
| `summary() -> Dictionary` | `{"passed", "failed", "total"}` computed from `results`. |
| `run(_tree: SceneTree) -> void` | Base implementation is a no-op; suites override it. |

Conventions that matter:

- `run(tree)` **must `await tree.process_frame` as its first statement** (the base class contract,
  and what the suite runner expects). Suites that instantiate scenes/Controls should await one or
  two more frames after `add_child` so `_ready`, layout and `size` settle.
- A failed check does **not** abort the suite; execution continues to the next line. Use
  `if not check(...): return` or `check(...)` return values to guard follow-up assertions that
  would crash, and remember that an uncaught GDScript runtime error in `run()` kills the coroutine
  before `quit()` — the process then hangs until the timeout kills it (see §9).
- `suite.run(self)` is awaited by `HeadlessSuite`; `summary()` is read right after it returns, so
  checks recorded inside deferred callbacks (`call_deferred`, `_process`, signals fired later) are
  not counted. Drive everything from inside `run()` or awaited frames.
- `results` is per-instance; a suite is constructed fresh on every run.

---

## 6. Running all suites

```bash
# From the repo root
/tmp/opencode/bin/godot --headless --path godot --import
/tmp/opencode/bin/godot --headless --path godot --script res://tests/HeadlessSuite.gd
echo "exit=$?"

# From godot/
/tmp/opencode/bin/godot --headless --path . --import
/tmp/opencode/bin/godot --headless --path . --script res://tests/HeadlessSuite.gd
```

Expected tail of a green run:

```text
[suite summary] TestFoundation.gd: 68 passed, 0 failed
...
=== RESULT: <P> passed, 0 failed across <N> suites (0 skipped) ===
HEADLESS SUITE PASSED
```

Raw output is verbose (one line per check). Pipe through `tail` or `rg` while iterating, e.g.
`... | grep -E '^\s*\[FAIL\]|=== RESULT|HEADLESS|SCRIPT ERROR|ERROR:'`.

---

## 7. Running a single suite (temporary `SceneTree` runner)

There is **no built-in single-suite flag**, and you **cannot** run a suite file directly:

```bash
# Does NOT work — suite extends SuiteBase (RefCounted), not SceneTree, and its
# top-level references to autoloads fail to compile in --script mode:
/tmp/opencode/bin/godot --headless --path godot --script res://tests/suites/TestFoundation.gd
# -> SCRIPT ERROR: Compile Error: Identifier not found: SeedManager (exit 1)
```

Instead, keep a small runner **outside** the project (do not add it under `godot/`) and pass it to
`--script` by absolute path. Godot still runs it with the project's autoloads because `--path
godot` sets the resource root; the runner `load`s the one suite at runtime.

Copy-pasteable `/tmp/opencode/run_one.gd` (verified against `TestFoundation.gd`: 68 passed,
0 failed, exit 0):

```gdscript
extends SceneTree
## Temporary single-suite runner.
##   /tmp/opencode/bin/godot --headless --path godot --script /tmp/opencode/run_one.gd -- TestFoundation
## The argument is a file in res://tests/suites/ (with or without .gd).

const SUITE_DIR := "res://tests/suites/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		print("[run_one] usage: -- <SuiteName>  (e.g. TestFoundation)")
		quit(2)
		return
	var path: String = SUITE_DIR + args[0] + ("" if args[0].ends_with(".gd") else ".gd")
	if not ResourceLoader.exists(path):
		print("[run_one] suite not found: %s" % path)
		quit(2)
		return
	var script: GDScript = load(path) as GDScript
	if script == null:
		print("[run_one] failed to load: %s" % path)
		quit(1)
		return
	var suite: Variant = script.new()
	if suite == null or not (suite is SuiteBase):
		print("[run_one] %s does not extend SuiteBase" % path)
		quit(1)
		return
	print("=== SUITE %s ===" % path.get_file())
	await suite.run(self)
	var summary: Dictionary = suite.summary()
	print("[suite summary] %s: %d passed, %d failed" % [path.get_file(), int(summary.get("passed", 0)), int(summary.get("failed", 0))])
	var failed: int = int(summary.get("failed", 0))
	quit(1 if failed > 0 else 0)
```

Usage:

```bash
# Run --import first whenever class_name scripts changed since the last import
/tmp/opencode/bin/godot --headless --path godot --import
/tmp/opencode/bin/godot --headless --path godot --script /tmp/opencode/run_one.gd -- TestFoundation
/tmp/opencode/bin/godot --headless --path godot --script /tmp/opencode/run_one.gd -- TestIntegration
```

Notes:

- `--` separates Godot's own options from user args read by `OS.get_cmdline_user_args()`.
- The runner needs the same discipline as `HeadlessSuite.gd`: no autoload identifiers at top level.
  `SuiteBase` resolves from the class cache, so `--import` must have run at least once.
- A single-suite run skips the other four suites, so it is a fast inner loop and a way to verify
  your own suite while another owner's suite is red — but it is **not** the gate. Run all suites
  before reporting.
- To check for script errors, look at stderr as well as stdout; a compiled runner can log engine
  `ERROR:` lines and still exit 0.

---

## 8. Adding a suite

1. Create `godot/tests/suites/Test<Area>.gd` starting with `extends SuiteBase` (tabs for
   indentation, static types where Godot allows). Do **not** call `new()`-time work in `_init`.
2. Implement `func run(tree: SceneTree) -> void:` with `await tree.process_frame` first.
3. Register it in `SUITE_PATHS` in `godot/tests/HeadlessSuite.gd` (lead-owned file; the order in
   that array is execution order and the array is the only registry — there is no auto-discovery).
4. Follow the ownership table in `docs/CONTRACTS.md`; never weaken another owner's assertions to
   make yours pass.
5. Run `--import` (new file, and any new `class_name` it uses), then the single-suite runner, then
   the full suite.

Checklist for a well-behaved suite:

- **Reset globals you touch.** Suites share the three autoloads. `TestIntegration.gd` wraps itself
  with `GameState.reset()` before and after and `SeedManager.reset_defaults()` at the end. Any
  suite that calls `SeedManager.initialize(...)` changes the seed seen by later suites unless it
  restores it.
- **Determinism.** Never use `Time`, `randi()`, `RandomNumberGenerator` or real frame deltas in
  assertions; seed through `SeedManager.initialize(seed, difficulty)` and drive combat with a fixed
  `dt = 1.0 / 30.0` loop (see `_run_battle()` in `TestIntegration.gd`). `SeedManager.get_stream(tag,
  index)` is pure and indexed, so tests should use isolated tags/indices rather than consuming a
  shared stream in an order-dependent way.
- **Save files.** If you write snapshots, use a unique path under `user://` (for example
  `user://test_<area>.sav`, as `TestIntegration` uses `user://test_prototype_integration.sav`) and
  delete it at the end with `IronmanSerializer.delete_snapshot(path)` even on failure paths.
- **Runtime.** Keep each suite within its budget (≈10 s for `TestCore`, ≈20 s for
  `TestSimulation`; the wrapper allows 300 s for the whole run). Prefer fixed-step loops that stop
  as soon as `status != "live"` or `resolved == true` over fixed-iteration loops. Large statistical
  gacha loops belong in `TestCore`; avoid repeating them in integration tests.
- **Headless-safe UI tests.** Instantiate scenes, `add_child`, `await tree.process_frame` (often
  twice), set an explicit `size = Vector2(1280, 720)` on top-level `Control`s before asserting
  layout or touch-target sizes. No simulated mouse events; call the testable methods directly.
- **Don't leak nodes.** `queue_free()` anything added to `tree.root`, or use a local helper node and
  free it before `run()` returns, so later suites do not see stray HUDs or `_process` callbacks.
- `load(path)` for a suite can compile its dependencies; if a required class from another owner is
  missing, the suite prints `[suite] FAILED TO LOAD` and counts as one failure, not a crash.

---

## 9. Coverage map (as present at write time)

State when this document was written (2026-12-28): `HeadlessSuite.gd` lists five suites, but only
**`TestFoundation.gd` (68 checks)** and **`TestIntegration.gd`** exist in `tests/suites/`.
`TestCore.gd`, `TestSimulation.gd`, `TestUI.gd` are owned by wave-1 agents and were **not yet
written**; the harness prints `[suite] SKIP (missing)` for each and continues. The sections below
mark what the files actually test, and what the missing suites are contracted to cover
(`docs/CONTRACTS.md`) — treat those as *in progress*, not evidence of passing behaviour.

| Suite | File | Status at write time | Role |
| --- | --- | --- | --- |
| Foundation | `TestFoundation.gd` | Present; 68 checks, passed via `/tmp/opencode/run_one.gd` at write time | RNG streams, `HeroData` contract, JSON data files, `DimensionData`/`FloorBlueprint` round-trip |
| Core | `TestCore.gd` | **In progress** (missing at write time) | Seed/stream isolation, atlas, gacha, engravings, serializer, clock, endgame gates |
| Simulation | `TestSimulation.gd` | **In progress** (missing at write time) | Citadel, synthesis, promotion, forge, AI, bonds, archive, skills, tower, combat, controller |
| UI | `TestUI.gd` | **In progress** (missing at write time) | Shader, citadel scene, HUD, dossier, assembler, tactical overlay, touch targets |
| Integration | `TestIntegration.gd` | Present; end-to-end Prototype 0.1 flow | Full loop through `GameController` incl. save/load mid-raid |

### `TestFoundation.gd` (present)

Lead-owned foundation checks. Methods called sequentially from `run()`:

- **`_test_stream_determinism`** — `DeterministicStream`: identical seed produces identical
  64-draw `next_u64` sequence and lockstep state; `clone()` continues the same sequence;
  `next_float()` stays in `[0, 1)` and spans the interval over 2000 draws; `next_int(3, 7)`
  inclusive bounds; `pick_index(0) == -1`; `weighted_index` never picks a zero-weight entry and
  favours the heavier weight.
- **`_test_stream_isolation`** — `SeedManager`: after `initialize`, 500 draws on `("TOWER", 3)` do
  not change subsequent draws from `("HERO", 1)`; `derive_key` differs by index and by tag;
  re-initialising the same seed reproduces the stream; unknown difficulty falls back to
  `Standard`; `export_state`/`import_state` round-trip seed and streams.
- **`_test_hero_data`** — level caps by star (1★→10, 4★→70, 7★→999), XP level-up math (58 XP for
  level 2, +1.6 strength / +1.2 stamina for melee), star-cap clamping and return value of
  `add_experience`, `duplicate_hero`/`to_dict`/`from_dict` round-trip without shared arrays,
  restored skill levels and aptitudes, injury HP penalty (14 per injury).
- **`_test_data_contracts`** — the four JSON files exist and parse; `skills.json` has ≥ 10 base
  skills, ≥ 8 recipes, recipe requirements resolve to base skills or earlier recipes, `exceed` and
  `sword_shield_technique` recipes exist; `floors_1_20.json` has exactly 20 floors, F1/F2
  Annihilation, F3 Boss with `hobgoblin_chieftain`, bosses at 5/10/15/20, every floor enemy
  template exists in `monsters`; `facilities.json` declares the required hall ids.
- **`_test_floor_blueprint`** — `DimensionData` round-trip; `FloorBlueprint.to_dict()` keeps floor
  number, mission mode, and enemy squads.

### `TestIntegration.gd` (present)

Lead-owned Prototype 0.1 end-to-end gate. `run()` resets `GameState`, constructs a
`GameController`, points `save_path` at `user://test_prototype_integration.sav`, calls
`start_new_game(424242, "Standard")`, runs the steps below **only if recruitment succeeds**, then
deletes the save file and resets `GameState` / `SeedManager`.

- **`_test_new_game`** — 5 living uniquely-identified levy heroes, housing cap 8, starting
  gold 5000 / gems 1500 / attribute stones 3, barracks and promotion chamber built, summoner cursor
  at 5, controller registered in `GameState`, clock Day 1 06:00, tower ready.
- **`_test_recruitment`** — `controller.pull("normal")` costs 1000 gold, `"advanced"` costs 500
  gems, roster grows 5→7→8, pull over the cap is refused without adding a hero, zero duplicate ids.
- **`_test_labour_and_shifts`** — assigns stations, runs `advance_shift()`: rations deducted,
  clock advances, training grants XP, smithy restores durability, mess lowers stress; several
  training shifts produce a level-up with stat growth.
- **`_test_forge`** — `start_forge`, `forge_strike(0.72)` accuracy, three strikes, `forge_commit`
  costs 200 gold, raises strength, sets `weapon_maker`, yields a `Masterwork ` prefix, durability
  100.
- **`_test_authoring_and_gates`** — tower floors 1–3 modes/boss metadata (`Hobgoblin Chieftain`),
  Floor 3 sealed before Floors 1–2 are cleared.
- **`_test_floor1`**, **`_test_floor2_and_prep`**, **`_test_floor3_boss`** — deploys via
  `start_expedition`, drives `tick_combat(1/30)` up to 240/300/360 simulated seconds
  (`_run_battle`), asserts victory, debrief fields, gold/XP/kills, floor progression,
  `finish_expedition()` clearing combat state; Floor 3 asserts a decisive outcome and that the
  *prepared* squad wins (the Prototype 0.1 gate).
- **`_test_synthesis`** — forecast (14 sanity loss), commit removes fodder from roster, host gains
  45% of each fodder stat, sanity −14, lobby stress +11, other heroes loyalty −3, fodder dead.
- **`_test_promotion_success_and_death`** — strong hero passes after ~8.5 s of 0.1 s ticks: stone
  consumed, star +1, origin memory +0.4, engraving awakened, telemetry heartbeat/logs including
  the camera-blackout line; weak hero fails and dies: flatline heart rate, removed from roster,
  relic recovered in archive; `close_promotion` clears the overlay.
- **`_test_memorial`** — relic starts unenshrined, `enshrine_relic` succeeds, marks it, lowers
  lobby stress by 5, double enshrine refused, grief multiplier < 1.
- **`_test_save_load`** — `save_game`/`has_save`; starts a Floor 1 replay, ticks 45 steps, saves
  mid-raid, loads into a second `GameController`, compares gold/gems/stones/floor/roster/relics/
  clock and live combat state (status, timer, CE, unit count, hero id order).
- **`_test_endgame_gates`** — 24 deterministic rivals, Crack of Time & Space and rival raids
  locked, Reverse Heaven locked, Floor 100 blueprint exists and is a boss floor.

### `TestCore.gd` — in progress (not present at write time)

Contracted scope (`docs/CONTRACTS.md`, godot-core): seed/stream isolation, 48-world atlas uniqueness
and deterministic names, gacha zero-clone guarantee across 1,000 free pulls and rate sanity via
large pull loops, Unmeasurable first-summon anomaly, costs, `EngravingData` loading, serializer
round-trip + checksum-tamper rejection + atomic save, `DilationClock` 1:3 math and 24 h / 9-shift
cap, `RiftRaidManager` guardrails, `ReverseHeavenQuest` locked. Target runtime < ~10 s.

### `TestSimulation.gd` — in progress (not present at write time)

Contracted scope: `CitadelState` (cap, add/remove/kill, stations, facilities, levy anti-softlock,
export/import), `SynthesisEngine`, `ForgeEngine`, `PromotionEngine` (eligibility, stones, telemetry
bounds, success/failure/relic/signal), `SkillFusionGraph`, `TowerGenerator` (all 100 floors valid,
connected nav path, bosses), `CombatSimulator` (F1/F2/F3 outcomes, frame-slicing determinism,
extract payout/floor rules, refusal tags, rally/slow-mo/evacuate costs, tonic, durability, panic),
`MemorialArchive`, and a `GameController` end-to-end path. Target runtime < ~20 s.

### `TestUI.gd` — in progress (not present at write time)

Contracted scope: shader load and required uniforms/source tokens, `ThreeTerraceCitadel.tscn`
instantiation after a new game (camera pitch 45–55°, FOV 25–35°, ≥ 3 terraces, HUD present,
assemblers per hero), HUD/dossier/overlay/tactical-overlay instantiation headless, all Buttons
≥ 48×48 dp at 1280×720, overlay open/close, dossier bind output, `ModularSpriteAssembler` 7 valid
states + 5 layers + invalid-state rejection, `TacticalSwipeOverlay` tap-vs-drag arbitration against
a live battle, promotion ECG canvas existence, null-controller `refresh()` safety.

If a file is still missing when you run the suite, do not infer anything from its absence beyond
"not written yet" — the checks it would add have not run.

---

## 10. Reading failures

Per-check lines are indented:

```text
  -- DeterministicStream
  [PASS] same seed yields identical u64 sequence
  [FAIL] hero level becomes 2 — expected 2 (int), got 1 (int)
```

`eq` failures include expected and actual values **and `type_string`**, which catches the common
`"2"` vs `2` or `1.0` vs `1` mismatches. `approx` failures print `expected ± tol, got`. `check`
only prints the caller's `detail` if provided — when writing assertions, pass a useful detail
string for anything non-obvious.

Suite-level lines to grep for:

| Line | Meaning |
| --- | --- |
| `[suite] SKIP (missing): <path>` | Registered suite file does not exist; not a failure. |
| `[suite] FAILED TO LOAD: <path>` | `load()` returned null (parse/compile error, or missing class cache → run `--import`). Counted as one failure; the real compiler message is usually on stderr just above. |
| `[suite] INVALID SUITE (must extend SuiteBase): <path>` | The script did not `extend SuiteBase` or `new()` returned null. |
| `[suite summary] <file>: P passed, F failed` | Per-suite tally. |
| `=== RESULT: ... (S skipped) ===` | Overall tally; `S > 0` means some registered suites did not run. |
| `HEADLESS SUITE PASSED` / `HEADLESS SUITE FAILED` | Final verdict from `quit(0)` / `quit(1)`. |
| `SCRIPT ERROR: ...` | Parse/runtime error in GDScript. Always investigate even if exit code is 0; the wrapper treats any such line as a failure. |
| `ERROR: ...` | Engine-level error (missing resource, load failure, invalid call, etc.). Also treated as a failure by the wrapper. |

Typical causes:

- **`Identifier not found: SeedManager` at the top level of a script** — the script was launched
  directly via `--script res://tests/suites/...` instead of through `HeadlessSuite.gd` or a temp
  runner. See §7.
- **`Identifier not found: <ClassName>` / `Could not find type`** — stale class cache; run
  `--import`.
- **A check fails only after another suite ran** — shared autoload state (seed, `GameState`
  controller, `EventBus` listeners) leaked; reset what you touch.
- **No `=== RESULT` line and the process seems hung** — a runtime error aborted the `_run`
  coroutine before `quit()`; the wrapper hits its timeout (300 s default, exit 124). Run the single
  suite or inspect the tail to locate the error.
- **Passing checks but wrapper `ok: false`** — an `ERROR:` / `SCRIPT ERROR` line appeared in phase 1
  or phase 2 (or one phase timed out). Read `import.errors` / `suite.errors` and `tail` in the
  wrapper JSON.

---

## 11. Common headless pitfalls

- **Class cache needs `--import`.** `.godot/` is git-ignored and disposable. After pulling or
  adding/renaming a `class_name` script, run `--import` before the suite; otherwise you get
  spurious compile errors or `FAILED TO LOAD`.
- **Missing `.uid` files.** Godot 4.4+ tracks script/resource UIDs in `*.gd.uid` / `*.shader.uid`
  sidecars that `--import` generates. Files created outside the editor (by agents) may lack them
  until the next import; commit them along with the script, and don't treat a missing `.uid` as a
  code bug — but do run `--import` so Godot assigns stable ones. Never hand-edit UID text.
- **`user://` paths.** `user://` is per-project and outside the repo: on Linux it is under
  `~/.local/share/godot/app_userdata/<project name>/` (`Moebius: First Expedition`). It persists
  between runs, so a crashed test can leave a stale `.sav` or `.tmp`; tests that write saves must
  delete them on normal exit and ideally overwrite on start. `res://` is read-only in exported
  builds — never write test artifacts under `res://`.
- **Headless has no GPU/window.** The `headless` display driver creates no rendering device
  surface; there is no real viewport rendering, no meshes drawn, no shader pixels produced, no
  swapchain, no input events. Consequences:
  - Shader tests can assert that the resource loads and that `shader.code` contains expected
    uniforms/tokens; they cannot prove the shader compiles on a mobile GPU or looks correct.
  - Scene tests prove the scene instantiates, nodes exist, `_ready`/`_process` don't crash, and
    layout properties compute; they do not prove anything is visible, legible, or performant.
  - Control sizes can be zero until added to the tree and a frame has passed; set `size`
    explicitly on standalone Controls (the UI contract specifies 1280×720) before measuring
    touch targets.
  - `_process(delta)` still ticks when the SceneTree runs, but `delta` is wall-clock-derived;
    tests must call `tick_combat(1/30)` / `tick_promotion(0.1)` / `advance_shift()` directly rather
    than waiting on frames.
- **No wall-clock timing assumptions.** Never `await` a timer for game logic; drive simulation
  functions with explicit `dt`.
- **File order / import ordering.** `--import` may print benign progress lines; only `ERROR:` /
  `SCRIPT ERROR` lines count. First import of a fresh checkout is slower than later ones.
- **Memory.** Several Godot processes at once are heavy; run one at a time, and prefer the
  single-suite runner while iterating.
- **`--headless` does not run the main scene.** It only runs the `--script` entry; autoloads and
  `project.godot` settings still apply. Anything wired only in `ThreeTerraceCitadel.tscn` is not
  exercised unless a suite instantiates it.
- **Stdout vs stderr.** Godot writes the `print()` stream and engine diagnostics to different
  streams; piping only stdout can hide `SCRIPT ERROR`/`ERROR:` lines. Capture both (the wrapper
  does).

---

## 12. CI usage via `godot/tools/godot-check.mjs`

`godot/tools/godot-check.mjs` is a dependency-free Node ESM wrapper around the two-phase protocol.
It locates Godot in this order: `--godot <path>` → `$GODOT_BIN` → `/tmp/opencode/bin/godot` →
`godot` on `PATH`; runs exactly the two commands from §1 with timeouts (**120 s** for import,
**300 s** or `--timeout <sec>` for the suite), captures stdout+stderr, and prints **one JSON
document on stdout** (raw Godot output is streamed to stderr unless `--quiet`).

```bash
node godot/tools/godot-check.mjs                        # from repo root; project defaults to godot/
node godot/tools/godot-check.mjs --quiet                # JSON only on stdout
node godot/tools/godot-check.mjs --godot /path/to/godot --project godot --timeout 300
node godot/tools/godot-check.mjs --help
```

Options: `--godot <path>`, `--project <dir>` (default `godot`, resolved from cwd), `--timeout <sec>`
(suite phase only), `--quiet`/`-q`, `--help`/`-h`. Both `--opt value` and `--opt=value` forms work.
Invalid usage exits `2`.

Exit codes: `0` only when both phases exit `0`, neither hit its timeout, there was no spawn
error, and `import.errors == 0` and `suite.errors == 0`; `1` otherwise (including Godot binary not
found or project dir missing); `2` for bad arguments.

JSON shape:

```json
{
  "ok": true,
  "godot": "/tmp/opencode/bin/godot",
  "project": "/.../godot",
  "import": { "exit": 0, "errors": 0, "ms": 1234 },
  "suite": {
    "exit": 0,
    "passed": 68,
    "failed": 0,
    "suites": 1,
    "errors": 0,
    "ms": 2345,
    "result": "PASSED",
    "skipped": 4,
    "summaries": [{ "file": "TestFoundation.gd", "passed": 68, "failed": 0 }]
  },
  "tail": "...last 30 lines of combined output..."
}
```

Notes:

- `suite.passed/failed/suites` come from the `=== RESULT: ... ===` line (falling back to the
  `[suite summary]` lines if no result line was printed); `suite.result` is `PASSED`/`FAILED` from
  the `HEADLESS SUITE ...` marker; `suite.skipped` is present only when the RESULT line reports
  skipped suites; `suite.summaries` lists each suite that ran.
- `import.errors` / `suite.errors` count lines matching `SCRIPT ERROR` or `ERROR:` in that phase's
  combined output. Any such line makes `ok` false even if checks passed.
- `timed_out`, `spawn_error`, `result_detail` (e.g. `no suites executed`) may be added on failure.
- **`ok: true` does not mean every registered suite ran.** Missing suites are reported as
  `skipped`; `ok` ignores `skipped` (the harness treats missing suites as non-fatal). In CI, also
  assert `suite.skipped` is absent/0 if all five suites are expected to exist.
- A timeout is killed with SIGTERM, then SIGKILL after 3 s, and maps to exit `124` in the JSON.
- `godot/tools/validate_data.mjs` (if present) is a separate Node validator for
  `godot/data/*.json`; it is not part of `godot-check.mjs`.

Minimal CI job (single step):

```bash
node godot/tools/godot-check.mjs --quiet > godot-check.json || { cat godot-check.json; exit 1; }
```

(or install Godot 4.8 and set `GODOT_BIN` in the runner environment).

---

## 13. Limits of headless testing

Headless runs validate **deterministic logic and headless-safe scene construction only**:

- **Not validated:** GPU rendering, shader compilation on Mobile/GLES/Vulkan drivers, pixel output,
  camera framing, lighting, UI legibility/overlap, animation feel, touch input handling, audio,
  export/packaging, Android/iOS lifecycle, save-file permissions on device, FPS/frame-time, draw
  calls, memory, thermal/battery behaviour, and real-time `_process(delta)` pacing.
- **Timing is simulated.** Combat/promotion tests call tick functions with fixed `dt`, so they
  prove determinism and math, not that the game keeps 60 FPS or that UI reacts smoothly in real
  time.
- **Statistics are bounded samples.** Gacha rate tests check configured probabilities within a
  tolerance over a finite sample; they cannot prove the long-run distribution beyond that bound.
  Determinism tests prove repeatability for a given seed, not fairness or fun.
- **Autoloads are shared.** There is one `SeedManager`, `EventBus`, `GameState` per process; the
  suite does not sandbox suites from each other. Ordering or missing resets can hide or create
  failures that would not occur in a fresh process.
- **UI scenes are tested as objects, not as an experience.** Scene tests instantiate scripts and
  call methods directly; they do not simulate taps, gestures, or rendering.
- **Feature-gated content is asserted locked, not exercised.** Rival raids, Trainee Dispatch,
  7★ Exceed / Book of Reverse Heaven are expected to report locked in Prototype 0.1.
- **Headless results never justify performance claims.** Frame-time/draw-call/mobile claims need
  physical-device profiling — see `docs/DEVICE_PROFILING.md` and `AGENTS.md` §2 rule 8.

---

## 14. Notes on existing docs (discrepancies at write time)

- `docs/CONTRACTS.md` (top) says a single suite can be run in isolation with
  `--script res://tests/suites/TestCore.gd` because "each suite file has a tiny `_initialize`
  wrapper". That is **not true** of the suite files that exist: they `extend SuiteBase`
  (`RefCounted`), have no `_initialize`, and fail to compile as a top-level `--script` (verified:
  `Identifier not found: SeedManager`, exit 1). Use the temp runner in §7 instead.
- `README.md` "Verification status" describes `TestCore`, `TestSimulation` and `TestUI` as part of
  what `HeadlessSuite.gd` executes. At write time those three files did not exist yet; they are
  skipped by the harness. Update the status once they land.
- `AGENTS.md` §1 and `docs/CONTRACTS.md` state "exit code 0 with zero `SCRIPT ERROR` / `ERROR:`
  lines is the gate". `HeadlessSuite.gd` itself only returns exit 1 on failed checks (or no suites
  run); error lines do not affect its exit code. `godot/tools/godot-check.mjs` is what enforces
  the zero-error-lines rule, so prefer it (or grep output) in CI.
- Missing suite files are counted as `skipped`, not failures, so a green `HEADLESS SUITE PASSED`
  can be printed with `(N skipped)`. Check the RESULT line / `suite.skipped`.
