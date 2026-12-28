# Device profiling protocol — Android & iOS

Physical-device performance protocol for **Moebius: First Expedition** (Godot 4.8 Stable, Mobile
renderer, 1280×720 base viewport, landscape sensor). Scope: Prototype 0.1 and every expansion
phase in `docs/ROADMAP.md`.

> **Headless tests validate logic only.** `tests/HeadlessSuite.gd` and `tools/godot-check.mjs`
> run with `--headless` (no rendering device, no display, no thermals, no GPU driver, no vsync).
> They can prove determinism, state transitions, data shapes and scene-tree logic; they **cannot**
> measure frame time, FPS, draw calls, GPU cost, texture memory on device, thermal throttling or
> battery drain. `AGENTS.md` rule 8 and `docs/CONTRACTS.md` forbid claiming mobile GPU/FPS
> performance from a headless pass. A green headless suite is a *precondition* for this
> protocol, never a substitute for it.

---

## 1. Targets and budget

The GDD invariants (Part VI §3, Part XVI Node 8/Node 10, Part XVII) are:

| ID | Budget | Source | Status at time of writing |
| --- | --- | --- | --- |
| 60 FPS | Frame budget **16.6 ms** (16.67 ms at 60 Hz) | GDD Part VI §3, Node 10 | **Not yet measured on a physical device** |
| Draw calls | **≤ 30** in-frame with **40 active recruits** spawned (also every shipped scene) | GDD Node 8 invariant, Part XVI | **At risk — see §6.** Current assembler issues 5 `MeshInstance3D` layers per recruit (≥ 200 draw calls at 40 recruits) |
| Texture filtering | Nearest / Point; **mipmaps disabled** for pixel sprites & terrain | GDD Part VI §3, Node 8 | Settings partially in place; verify per material (§7) |
| Renderer | Mobile (`renderer/rendering_method="mobile"`), MSAA 3D off | `project.godot` | Configured |

Frame-budget split used for triage (all non-GDD numbers are proposed engineering thresholds,
to be confirmed by the lead at the first baseline run):

| Stage | P50 target | P95 target (hard gate) | Notes |
| --- | --- | --- | --- |
| **Total frame** | ≤ 12.0 ms | **≤ 16.6 ms** | 60 Hz vsync; one missed vsync = 33.3 ms frame |
| CPU main thread (scene + sim + UI) | ≤ 6.0 ms | ≤ 10.0 ms | Combat sim is fixed-step 30 Hz (`CombatSimulator.FIXED_DT = 1/30`); UI label refresh is throttled to ~10 Hz |
| Render CPU submission | ≤ 4.0 ms | ≤ 8.0 ms | `RenderingServer.get_frame_setup_time_cpu()` |
| GPU | ≤ 8.0 ms | ≤ 12.0 ms | Perfetto GPU freq / Instruments Metal System Trace / `--gpu-profile` |
| Draw calls | ≤ 24 | **≤ 30** | Whole frame including HUD CanvasLayer |
| Primitives in frame | ≤ 30 000 | ≤ 60 000 | 2.5D quads + low-poly terrain; UI dominates |
| Objects in frame | ≤ 400 | ≤ 600 | 40 recruits × 5 layers = 200 + terrain/pads + HUD |
| Texture memory | ≤ 16 MB | ≤ 24 MB | `Performance.RENDER_TEXTURE_MEM_USED` |
| Video memory | ≤ 48 MB | ≤ 64 MB | `Performance.RENDER_VIDEO_MEM_USED` |
| Static memory | ≤ 192 MB | ≤ 256 MB | `Performance.MEMORY_STATIC` |
| Process PSS (Android) | ≤ 250 MB | ≤ 350 MB | `adb shell dumpsys meminfo` |
| Orphan nodes | 0 | 0 | `Performance.OBJECT_ORPHAN_NODE_COUNT` in debug build |

60 Hz is the frame-pacing reference even on 120 Hz ProMotion iPhones. If the shipped build runs
uncapped on a 120 Hz panel, record both the actual pacing and the 60 FPS-capped run
(`--max-fps 60` on desktop; project setting `application/run/max_fps` is currently `0`), and
gate on the shipped configuration against 16.6 ms.

---

## 2. Tooling map — what answers which question

| Question | Desktop / editor (sanity only) | Android (physical) | iOS (physical) |
| --- | --- | --- | --- |
| Logic / determinism / contracts | `--headless --script res://tests/HeadlessSuite.gd` | n/a | n/a |
| Coarse FPS print | `--print-fps` on stdout, or project setting `debug/settings/stdout/print_fps = true` | Same stdout lines in `adb logcat` (tag `godot`) when enabled in a debug build | Xcode console (stdout of `print`) |
| CPU/GPU frame breakdown, monitors | Editor **Debugger → Profiler** (Monitors) and **Visual Profiler** (desktop run) | Remote debugger attached to a **debug** build over adb | Remote debugger (local network) + Xcode console |
| GPU task profile | `--gpu-profile` (debug/editor) | `--gpu-profile` output in logcat (debug build); Visual Profiler GPU track when permitted | Instruments **Metal System Trace** |
| Frame pacing / jank (external, zero overhead) | n/a | **Perfetto** System Trace + `dumpsys gfxinfo [framestats]` (FrameTiming) | Instruments **Metal System Trace** / **Time Profiler** |
| Draw calls / primitives / video mem counters | Debugger monitors; probe snippet (§4) | In-engine probe (debug build, logcat/CSV); RenderDoc optional | In-engine probe; **Xcode Metal Frame Capture** (works on release builds) |
| CPU hotspots | Visual Profiler, `--profiling` | Perfetto `sched` + Godot Visual Profiler | Instruments **Time Profiler** |
| Memory growth / leaks | Monitors + probe | `dumpsys meminfo` + probe | Instruments **Allocations** / **Leaks** |
| Thermal / battery | n/a | `dumpsys thermalservice`, `dumpsys battery` | Instruments **Energy Log**, Xcode thermal state, battery % delta |

Engine facts verified against the local `/tmp/opencode/bin/godot` (4.8.stable.official.6b1d9928d):

- `Performance` monitors used here exist: `TIME_FPS`, `TIME_PROCESS`, `TIME_PHYSICS_PROCESS`,
  `MEMORY_STATIC`, `OBJECT_NODE_COUNT`, `OBJECT_ORPHAN_NODE_COUNT`,
  `RENDER_TOTAL_OBJECTS_IN_FRAME`, `RENDER_TOTAL_PRIMITIVES_IN_FRAME`,
  `RENDER_TOTAL_DRAW_CALLS_IN_FRAME`, `RENDER_VIDEO_MEM_USED`, `RENDER_TEXTURE_MEM_USED`,
  `RENDER_BUFFER_MEM_USED`.
- `RenderingServer.get_rendering_info(...)` mirrors these as
  `RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME`, `..._TOTAL_PRIMITIVES_IN_FRAME`,
  `..._TOTAL_OBJECTS_IN_FRAME`, `..._VIDEO_MEM_USED`, `..._TEXTURE_MEM_USED`, and
  `RenderingServer.get_frame_setup_time_cpu()` returns the CPU frame-setup time.
- Godot 4.8 exposes **no** `FrameTiming` class. "Frame timing" on Android means the platform's
  `FrameMetrics` data surfaced by Perfetto's **Frame Timeline** and
  `dumpsys gfxinfo <pkg> framestats`; in-engine it means sampling frame `delta` (§4).
- `--print-fps`, `--gpu-profile`, `--profiling`, `--remote-debug`, `--benchmark`,
  `--benchmark-file` (editor builds only), `--max-fps`, `--fixed-fps`, `--resolution`,
  `--quit-after` exist in `godot --help`.

`--benchmark` / `--benchmark-file` and `--write-movie --fixed-fps` are **desktop editor** tools.
They say nothing about phone GPU or thermals. Do not paste desktop numbers into a device report.

---

## 3. Android protocol

### 3.0 Artifacts and identifiers

- Package id (per `docs/EXPORTING.md` / export preset): `com.moebius.firstexpedition`.
- Launcher activity for Godot 4 Android exports: `com.godot.game.GodotApp`. Resolve it instead of
  assuming:
  ```bash
  adb shell cmd package resolve-activity --brief com.moebius.firstexpedition | tail -1
  ```
- Build outputs: `export_presets.cfg` defines presets **`Android`** (package
  `com.moebius.firstexpedition`, arm64-v8a, package id, APK via the prebuilt template because
  `gradle_build/use_gradle_build=false`) and **`Linux`**. See `docs/EXPORTING.md` §3–4 for
  prerequisites/signing. Build both APKs on a machine with Godot 4.8 export templates and the
  Android SDK (the presets exist and have not been exported on the authoring host):
  ```bash
  godot --headless --path godot --export-debug   "Android" build/android/moebius-0.1.0-debug.apk
  godot --headless --path godot --export-release "Android" build/android/moebius-0.1.0.apk
  ```
  Output paths are examples — keep build artefacts outside the repository or ignored by git.
- **Debug build** = counters, remote debugger, probes, `--gpu-profile`. **Release build** = frame
  time, thermal and battery gates via Perfetto (zero debug overhead). Report both and never mix
  them into one number.

### 3.1 Environment hygiene (every run)

```bash
adb devices -l                               # expect exactly one physical device, state "device"
adb shell settings put global airplane_mode_on 1   # or leave Wi-Fi on only for remote debug
adb shell am broadcast -a android.intent.action.AIRPLANE_MODE   # apply the toggle
adb shell dumpsys battery | grep -E "level|temperature|status|voltage"
adb shell dumpsys thermalservice | grep -E "Thermal Status|mStatus|mTemperature" | head
```

- Unplug USB power before measuring (charging heat contaminates thermals); keep battery 70–90 %.
  Install and start via adb, then unplug if the cable is only used for deployment. For logcat or
  remote debug the cable must stay connected — record that and note that charging heat is
  present, or use `adb connect <phone-ip>:5555` over Wi-Fi for trace-only runs.
- Screen brightness fixed at 50 % (manual), auto-brightness off, screen timeout long, all other
  apps closed, ambient temperature 22–25 °C, device idle for 10 minutes after install.
- Fresh install for baseline runs (`adb uninstall com.moebius.firstexpedition` first) so shader
  pipeline caches, save files and asset imports start from a known state. For warm-start numbers
  state that the cache is warm.

### 3.2 Launch, logcat, FPS print

```bash
adb logcat -c
adb shell am start -n com.moebius.firstexpedition/com.godot.game.GodotApp
adb logcat -v time -s godot:V            # Godot stdout/stderr, incl. print() and script errors
```

`--print-fps` prints one FPS line per second to stdout. On Android there is no shell argument
to a packaged app; enable the equivalent project setting in a **profiling branch/build only**
(`debug/settings/stdout/print_fps=true` in `project.godot`) and read the periodic FPS lines
from the `godot` logcat tag. `--print-fps` is also the right switch for the desktop reference
run (`/tmp/opencode/bin/godot --path godot --print-fps`). Treat per-second FPS as a smoke
signal only — it is a mean over one second and hides P95 jank; gates use §5.

### 3.3 Godot remote debugger (debug builds)

1. Connect the device, enable USB debugging, accept the RSA prompt.
2. In the Godot 4.8 editor open `godot/project.godot`, select the connected Android device in
   the run target selector, enable **Deploy with Remote Debug** (Run menu / remote debug
   toggle), press Run. The editor installs the debug APK, forwards the debugger port (default
   TCP 6007, configurable in Editor Settings → Network → Debugger) and attaches.
3. Open the bottom **Debugger** panel:
   - **Profiler** tab → **Monitors**: FPS, Process, Physics Process, Draw Calls, Primitives,
     Objects, Video Memory, Texture Memory, Static Memory, Node count, Orphan nodes. Read
     values during the scenario windows (§8), not at boot.
   - **Visual Profiler** tab: frame-time graph (CPU main thread, render, GPU when the device
     exposes it). Use it to attribute a frame spike to CPU vs GPU, not for gate numbers.
4. To expose the GPU track on Android, Godot's documented step is to enable developer mode and
   run `adb shell setprop security.perf_harden 0` on the debuggable build (the property resets
   on reboot; some OEM builds ignore it). If the GPU track stays empty, fall back to
   `--gpu-profile` in logcat and Perfetto `freq` counters.
5. Remote debugger + profiler instrumentation adds CPU overhead. **Gate frame times come from
   Perfetto on the release build**, never from an attached debugger.

Troubleshooting: if the debugger does not attach, check `adb devices -l` state, revoke and
re-authorise USB debugging, confirm Editor Settings' debug port is not blocked, and try
`adb forward tcp:6007 tcp:6007` / `adb reverse tcp:6007 tcp:6007` as appropriate for the
setting. `adb logcat -s godot:V` still shows script errors when the debugger is detached.

### 3.4 `--gpu-profile` and GPU frame timing

- `--gpu-profile` (debug/editor) prints the most expensive GPU render tasks after a run. In the
  editor run: `godot --path godot --gpu-profile --profiling`; on Android enable the equivalent
  project setting / run argument in the profiling debug build and read the `godot` logcat lines.
- Primary Android GPU-frame evidence is Perfetto: the **Frame Timeline** (SurfaceFlinger
  deadline misses / jank) plus GPU frequency residency (`freq` category) and render-thread
  scheduling (`sched`). Vendor profilers are optional deep-dives: Arm Streamline / Android GPU
  Inspector (Mali) and Snapdragon Profiler (Adreno). They require the same `perf_harden`
  relaxation and are not required for pass/fail.
- Record: average GPU frequency during the scenario, frames over 16.6 ms and over 33.3 ms in
  Frame Timeline, and the per-stage breakdown used in §1.

### 3.5 Perfetto / System Trace (release build, primary frame-pacing evidence)

```bash
# 1. Reset platform frame stats (supporting evidence only)
adb shell dumpsys gfxinfo com.moebius.firstexpedition reset

# 2. Record a 30 s trace while you drive the scenario (example: F3 boss combat)
adb shell perfetto -o /data/misc/perfetto-traces/moebius_f3boss_<device>.pftrace \
  -t 30s sched freq idle am wm gfx view binder_driver hal dalvik input res memory
# If /data/misc/perfetto-traces is not writable by shell, use /data/local/tmp/trace.pftrace

# 3. Pull and open at https://ui.perfetto.dev (local, no upload required)
adb pull /data/misc/perfetto-traces/moebius_f3boss_<device>.pftrace artifacts/

# 4. Supporting FrameTiming summary (may read zero for Vulkan native surfaces on some OEMs —
#    Perfetto Frame Timeline is authoritative when they disagree)
adb shell dumpsys gfxinfo com.moebius.firstexpedition
adb shell dumpsys gfxinfo com.moebius.firstexpedition framestats | head -40
```

Trace categories are deliberately minimal (`sched freq idle am wm gfx view binder_driver hal
dalvik input res memory`). Add `power` only if the device accepts it; trace buffers are small on
low-RAM phones. In Perfetto:

1. **Frame Timeline** (Android 12+): select the app, read P50/P90/P95/P99 frame duration and
   the "Janky frames" / "App deadline missed" counters for the steady-state window.
2. **CPU Scheduling**: main thread and RenderThread slices during the scenario; check prime/big
   core residency and whether the Godot main thread blocks on `RenderThread`.
3. **GPU frequency / memory counters** (`freq`, `memory`): note throttling (frequency clamp) in
   the final 5 minutes of the 20-minute soak.
4. `dumpsys gfxinfo` percentiles (50th/90th/95th/99th) are recorded as a secondary check.

### 3.6 `--gpu-profile` vs profiler expectations

`--gpu-profile` and Visual Profiler GPU timings are driver-dependent. A blank GPU track is not a
pass: it means the gate was not measured. If neither the Godot GPU track nor Perfetto's GPU
counters are available on a device, record "GPU frame time: unverified on this device" in the
report and do not sign off that device.

---

## 4. In-engine probe (debug builds only)

Counters such as draw calls, primitives, texture memory and orphan nodes cannot be read from
Perfetto. Add a debug-only probe for the profiling build (this is a recipe for the profiling
branch — **no probe file exists in Prototype 0.1 and none may ship in a release export**).
Suggested location when created: `res://tools/device/PerfProbe.gd`, autoloaded or added to the
main scene only when `OS.is_debug_build()`.

```gdscript
# res://tools/device/PerfProbe.gd — debug-only profiling helper (does not ship).
extends Node

var label: String = "citadel_8"
var warmup_frames: int = 120
var sample_frames: int = 1800          # 30 s at 60 FPS
var _frame_ms: Array[float] = []
var _draws: Array[int] = []
var _rows: Array[String] = []
var _started: bool = false

func _ready() -> void:
	set_process(OS.is_debug_build())
	_started = true

func _process(delta: float) -> void:
	if not _started:
		return
	var n: int = _frame_ms.size()
	if n >= warmup_frames + sample_frames:
		return
	if n >= warmup_frames:
		_frame_ms.append(delta * 1000.0)
		_draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	_rows.append("%d,%.2f,%.2f,%.2f,%d,%d,%d,%d,%d,%d,%d" % [
		n, delta * 1000.0,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
		int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
	])
	if _frame_ms.size() == sample_frames:
		_flush()

func _flush() -> void:
	var sorted: Array = _frame_ms.duplicate()
	sorted.sort()
	var draws_sorted: Array = _draws.duplicate()
	draws_sorted.sort()
	var m: int = sorted.size()
	if m == 0:
		return
	var p50: float = float(sorted[clampi(int(ceil(0.50 * m)) - 1, 0, m - 1)])
	var p95: float = float(sorted[clampi(int(ceil(0.95 * m)) - 1, 0, m - 1)])
	var p99: float = float(sorted[clampi(int(ceil(0.99 * m)) - 1, 0, m - 1)])
	var max_ms: float = float(sorted[m - 1])
	var draw_p95: int = int(draws_sorted[clampi(int(ceil(0.95 * m)) - 1, 0, m - 1)])
	var path: String = "user://perf_%s.csv" % label
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_line("frame,frame_ms,process_ms,physics_ms,draw_calls,primitives,objects,video_mem,texture_mem,static_mem,orphan_nodes")
		for row in _rows:
			f.store_line(row)
		f.close()
	# One parseable line for logcat even when the CSV cannot be pulled.
	print("PERF_SUMMARY label=%s frames=%d p50_ms=%.2f p95_ms=%.2f p99_ms=%.2f max_ms=%.2f draw_p50=%d draw_p95=%d draw_max=%d" % [
		label, m, p50, p95, p99, max_ms,
		int(draws_sorted[int(0.50 * (m - 1))]), draw_p95, int(draws_sorted[m - 1]),
	])
```

Notes:

- Percentiles use nearest-rank on the sorted sample after dropping `warmup_frames` (shader
  pipeline warm-up, first overlay open). `PERF_SUMMARY` is captured by `adb logcat -s godot:V`
  even if the CSV cannot be pulled.
- Pull the CSV from a debuggable build (`user://` is the app's internal files dir by default):
  ```bash
  adb shell run-as com.moebius.firstexpedition ls files
  adb exec-out run-as com.moebius.firstexpedition cat files/perf_citadel_40.csv > artifacts/perf_citadel_40.csv
  ```
  If `application/config/use_custom_user_dir` is enabled or the device blocks `run-as`, copy the
  file from the app's external files dir instead (`/sdcard/Android/data/com.moebius.firstexpedition/files/`).
- On iOS, Xcode's Devices window → app container → Download Container exposes `user://`
  files; `PERF_SUMMARY` also appears in the Xcode console.
- The probe measures the debug build. Expect debug numbers a few percent worse than release;
  the **release** build's frame pacing comes from Perfetto / Instruments, the probe supplies
  counters (draw calls, memory, orphans) and a debug cross-check.

---

## 5. Scenarios

Drive the same scenarios on every device; state the seed (use a fixed seed, e.g. `4812`), the
difficulty, and the scene.

| ID | Scenario | Duration | How to stage | What it exercises |
| --- | --- | --- | --- | --- |
| S0 | Cold start → boot → new game (seed 4812, Standard) | until citadel visible | Fresh install, `am start`, stopwatch from process start to citadel HUD; also record time-to-interactive | Init, asset import cache, 5 levy pulls, first-frame shader compiles |
| S1 | Citadel idle, 8 recruits (housing cap) | 60 s | New game, do not touch input after load settles | Baseline draw calls, idle CPU, thermals |
| S2 | Overlay tour | 60 s | Open/close every HUD overlay that exists: Summon, Synthesis (forecast only), Tower, Memorial, Promotion (eligibility), Dossier, Debrief if available; leave the Promotion blackout running 10 s once | Canvas draw calls, ECG `queue_redraw` cost, label churn |
| S3 | Floor 1 skirmish (Annihilation) | 30–60 s | Tower → deploy top 5 | Combat loop, sprite animation, tactical overlay idle |
| S4 | Floor 3 Hobgoblin Chieftain boss, full run with arrows/rally/slow-mo/evacuate | whole fight (~60–180 s) | Tower → Floor 3 | Peak unit counts, boss cleave, CE commands, debrief timeline |
| S5 | 40-recruit stress stage | 60 s | **Debug-only stress harness** (below) with 40 `ModularSpriteAssembler` recruits visible simultaneously | The ≤ 30 draw-call invariant with 40 active recruits; memory at max sprite load |
| S6 | 20-minute soak | 20 min | Loop S1 (30 s) → S2 (30 s) → S3 (30 s) → S4 — for 20 min on battery | Sustained frame pacing, throttling, battery drain, memory growth/leaks, thermal state |
| S7 | Background/foreground + offline catch-up | 2 min | Home button 60 s, resume; kill and relaunch to trigger offline catch-up (≤ 9 shifts) | Resume pacing, save integrity, no paused-app crashes |

**S5 staging.** Normal play cannot reach 40 visible recruits (`CitadelState.DEFAULT_HOUSING_CAP`
is 8 in Prototype 0.1, and the citadel spawns one assembler per living hero). Create a
debug-only harness scene (not exported) that builds 40 synthetic `HeroData` (or instantiates 40
`ModularSpriteAssembler`) under the same camera/terrain/HUD as `ThreeTerraceCitadel`. The
harness must use the shipped render path and shaders — no measurement-specific shader hacks.
Record the harness path and commit in the report. On Android, `S5` cannot be driven from the
release APK unless the harness is included behind a debug setting; if it is debug-build-only,
say so and report S5 counters from the debug build with S5 frame time from Perfetto only if the
same rendering path runs in release.

If a device cannot complete a scenario (crash, ANR, > 60 s hang), that is a **FAIL** with the
logcat/Xcode console excerpt attached; do not average it away.

---

## 6. Draw-call ≤ 30 with 40 recruits — verification and current gap

### 6.1 Gate procedure

1. Run S5 with the probe and with the debugger's Monitors tab open; record draw calls P50, P95
   and max over the steady-state window (first 120 frames dropped), plus primitives/objects.
2. Cross-check with the **Debugger → Profiler → Monitors → Draw Calls** graph and, on iOS,
   with **Xcode → Debug Navigator / Metal Frame Capture → draw calls per frame** on a release
   build.
3. Attribute draw calls: run S5 with the HUD hidden and visible, and with the hero batches
   hidden and visible, so the 30-call budget can be split between 3D scene and 2D HUD. Hidden
   `Control`s must be `visible = false` (not merely alpha 0 or off-screen), otherwise they
   still submit canvas items.
4. Pass = **max draw calls ≤ 30** in the steady-state window of S5 and of S1/S2/S3/S4. > 30 is
   an immediate FAIL regardless of frame time. Zero additional draws from an overlay that is
   supposed to be closed is also required.

### 6.2 MultiMesh / layer batching (target architecture, from GDD Part VI §3)

- One `MultiMeshInstance3D` per sprite **layer type** (5 layers: Body/Armor, Head/Hair,
  Main-Hand, Off-Hand, Aura), each with `instance_count = 40` and
  `visible_instance_count = 40`, sharing one mesh and one `ShaderMaterial` per layer. Expected
  3D hero cost: 5 draw calls, not 5 × 40.
- `billboard_palette.gdshader` currently samples one `palette_lut` texture per material, and
  `ModularSpriteAssembler` gives every hero its own 5 `ShaderMaterial`s and 16×1 LUT texture.
  To batch across heroes the per-instance inputs must move into the MultiMesh buffer:
  `INSTANCE_CUSTOM` (or per-instance colour/colour+data) carries the palette bank index,
  animation cell (atlas column/row), flash and glow; the shader resolves the palette through a
  palette-bank texture (e.g. 16 × N rows) or arithmetic. `uv_rect` stops being a per-material
  uniform and becomes an instance attribute. Update transforms/custom data with
  `multimesh.set_instance_transform` / `set_instance_custom_data` (or a buffer write) once per
  frame per layer — never one material mutation per hero per frame.
- Verification checklist once the batch exists:
  - `rg -n "MultiMeshInstance3D|MultiMesh" godot/render godot/ui` lists the batch scripts.
  - Scene tree at S5 contains exactly 5 hero `MultiMeshInstance3D` nodes named per layer, each
    `multimesh.instance_count == 40` (or preallocated capacity with `visible_instance_count == 40`),
    `multimesh.transform_format == MultiMesh.TRANSFORM_3D`, and one shared material.
  - Zero per-hero `MeshInstance3D`/`MeshInstance3D`-layer nodes remain in the recruit path.
  - Shader compile log is clean (no `ERROR:` lines) and the palette/sprite look matches the
    pre-batch reference screenshots at the same seed.
  - Draw-call count in S5 differs from S1 by at most the number of batches (≤ 5), not by 5 per
    recruit.

### 6.3 Current implementation status (inspected 2026-12-28)

- `render/hero/ModularSpriteAssembler.gd` builds **5 `MeshInstance3D` (`QuadMesh`) children and
  5 `ShaderMaterial`s per recruit**, plus a per-hero 16×1 LUT `ImageTexture` (`_make_palette_texture`),
  sharing only the generated 256×160 atlas (`_get_shared_atlas`). It is not a MultiMesh.
- Therefore the shipped prototype path costs **≥ 5 draw calls per visible recruit before
  terrain, pads, labels and HUD**: ~40 at the 8-recruit housing cap and ~200 at 40 recruits.
- **The ≤ 30 draw-call gate is not met by the current code and has not been measured on a
  device.** This is an architecture gap to be fixed (per-layer MultiMesh batching above), not a
  documentation gap. Until it is fixed, every device report must mark G3/G9 as **FAIL —
  architecture** (or **BLOCKED — not measured** if no S5 run was possible), and the lead must
  decide whether Prototype 0.1 ships with that known deviation.
- `render/citadel/ThreeTerraceCitadel.tscn/.gd` and `ui/hud/MasterCommandHUD.tscn/.gd` were not
  present on disk at the time of writing (wave 1 in flight). When they land, re-run the call
  inventory: terrain boxes/pads, `Label3D`s (each distinct label/font can add a draw call),
  HUD buttons/labels/fonts, overlay panels. Every distinct texture/font atlas switch can split
  a 2D batch.

---

## 7. Texture memory, Nearest filtering, mipmaps

### 7.1 What is configured today (verified in `project.godot`)

| Setting | Current value | Verdict |
| --- | --- | --- |
| `rendering/renderer/rendering_method` (+ `.mobile`) | `mobile` | OK |
| `rendering/textures/canvas_textures/default_texture_filter` | `0` (Nearest) | OK for Control/CanvasItem textures |
| `rendering/anti_aliasing/quality/msaa_3d` | `0` | OK |
| `rendering/textures/default_filters/use_nearest_mipmap_filter` | `true` (default) | Only changes *how* mipmaps are sampled; it does **not** disable mipmaps |
| `rendering/textures/default_filters/anisotropic_filtering_level` | `2` (2×, engine default — not set by the project) | **Recommend explicitly `0`** for pixel art and mobile fill cost |
| `gui/theme/default_font_generate_mipmaps` | `false` (default) | OK |
| `application/run/max_fps` | `0` (uncapped) | Record actual pacing; gate at 60 FPS / 16.6 ms |

`render/shaders/billboard_palette.gdshader` already declares both samplers
`filter_nearest, repeat_disable`, which overrides material filter modes for the sprite layers.
The generated atlas (`ImageTexture.create_from_image`) and LUTs are created without
`generate_mipmaps()`, so they carry no mip chain.

### 7.2 Checks on every device run

1. **Tree audit (debug build):** walk the scene tree and report any `BaseMaterial3D`,
   `ShaderMaterial`, `Sprite3D`, `TextureRect`, `Label`/`Label3D`, `MeshInstance3D` or
   `MultiMeshInstance3D` whose texture filter is not nearest / whose texture has mipmaps, plus
   every texture's dimensions and estimated bytes (RGBA8 = w × h × 4). A compact probe:

   ```gdscript
   # Debug-only audit; prints offenders and a texture inventory.
   func audit_textures(root: Node) -> void:
   	var stack: Array[Node] = [root]
   	while not stack.is_empty():
   		var n: Node = stack.pop_back()
   		for c in n.get_children():
   			stack.append(c)
   		if n is MeshInstance3D or n is MultiMeshInstance3D:
   			var mi: GeometryInstance3D = n as GeometryInstance3D
   			var mat: Material = mi.material_override
   			if mat == null and n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
   				mat = (n as MeshInstance3D).mesh.surface_get_material(0)
   			if mat is BaseMaterial3D:
   				var bm: BaseMaterial3D = mat as BaseMaterial3D
   				if bm.texture_filter != BaseMaterial3D.TEXTURE_FILTER_NEAREST:
   					print("TEX_AUDIT filter!=nearest ", n.get_path(), " ", bm.texture_filter)
   				var tex: Texture2D = bm.albedo_texture
   				if tex != null and tex.get_image() != null and tex.get_image().has_mipmaps():
   					print("TEX_AUDIT mipmaps ", n.get_path(), " ", tex.resource_path)
   			elif mat is ShaderMaterial:
   				var sm: ShaderMaterial = mat as ShaderMaterial
   				for u in ["sprite_atlas", "palette_lut"]:
   					var t: Variant = sm.get_shader_parameter(u)
   					if t is Texture2D and (t as Texture2D).get_image() != null and (t as Texture2D).get_image().has_mipmaps():
   						print("TEX_AUDIT mipmaps ", n.get_path(), " ", u)
   		elif n is Sprite3D:
   			var tf: int = (n as Sprite3D).texture_filter
   			if tf != BaseMaterial3D.TEXTURE_FILTER_NEAREST:
   				print("TEX_AUDIT Sprite3D filter ", n.get_path(), " ", tf)
   		elif n is TextureRect:
   			var tr: TextureRect = n as TextureRect
   			if tr.texture != null and tr.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST \
   					and tr.texture_filter != CanvasItem.TEXTURE_FILTER_PARENT_NODE:
   				print("TEX_AUDIT TextureRect override ", n.get_path(), " ", tr.texture_filter)
   	print("TEX_AUDIT done")
   ```
   (Run from a debug-only harness node; the inline `tr` variable name shadows the built-in
   `tr()` only inside that branch, which is fine for a throwaway probe — rename it if the
   project's linting objects.)
2. **Shader/material check:** the sprite shader source must keep `filter_nearest, repeat_disable`
   on both samplers; any `StandardMaterial3D` used for terrain/pads must set
   `texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST` explicitly (do not rely only on the
   canvas default, which covers 2D only).
3. **Memory check:** record `Performance.RENDER_TEXTURE_MEM_USED` and
   `Performance.RENDER_VIDEO_MEM_USED` at the end of S1 and S5; on Android cross-check
   `adb shell dumpsys meminfo com.moebius.firstexpedition | grep -E "Graphics|GL|TOTAL PSS"`.
   Expected texture footprint for Prototype 0.1 art is tiny (T5 sprite atlas 672×240 RGBA8
   ≈ 630 KB, 8 terrain tiles at 32×32, 8 icons at 32×32, assembler runtime atlas 256×160
   ≈ 160 KB, 16×1 LUTs); fonts and any full-screen brand/splash textures dominate. Budgets in
   §1. If `RENDER_TEXTURE_MEM_USED` is far above the size of the listed assets, look for
   duplicate generated textures (e.g. one atlas per assembler) and uncompressed UI/screenshot
   resources.
4. **Locales:** once localisation lands (ROADMAP Phase 6), add CJK font atlases to the texture
   inventory and re-measure S1/S5 memory before shipping.

---

## 8. iOS protocol

Requirements: macOS with Xcode, the Godot 4.8 iOS export template, an Apple Developer team and
a **physical** iPhone/iPad (simulator numbers are not acceptable). `export_presets.cfg` currently
defines Android and Linux presets only (see `docs/EXPORTING.md` §2 and its iOS notes), so create
and sign an iOS preset on the Mac before profiling. Use the same bundle id
`com.moebius.firstexpedition`.

### 8.1 Build, deploy, remote debug

1. In Godot 4.8 (macOS): Project → Export → iOS preset → **Export Project** to a folder, let it
   create the Xcode project, open the `.xcodeproj`, set the signing team, select the physical
   device, Run (debug scheme). For release measurements archive with the **Release** scheme to
   the device.
2. Godot remote debugger: device and Mac on the same local network; launch with **Deploy with
   Remote Debug** from the editor (debug build only), then use **Debugger → Profiler / Visual
   Profiler** as on Android. Xcode's console pane shows Godot's `print()` output (including
   `PERF_SUMMARY` and `--print-fps`-equivalent prints if enabled in the build).
3. Launch/attach from the shell when needed:
   ```bash
   xcrun devicectl list devices
   xcrun devicectl device process launch --device <udid> com.moebius.firstexpedition
   ```
4. Device hygiene mirrors §3.1: unplug power for the measured window (build/install first),
   brightness 50 % manual, auto-lock off, Low Power Mode off, notifications/background apps
   closed, ambient 22–25 °C, 10-minute settle, same fixed seed `4812`. A connected cable for the
   Godot remote debugger adds charging heat — note it in the report or use the external
   Instruments/Xcode console route for thermal runs.

### 8.2 Xcode Instruments

| Instrument / template | Use | What to record |
| --- | --- | --- |
| **Time Profiler** (CPU) | Main thread + render thread hotspots during S1–S4 | Heaviest symbols by self time, main-thread busy % per scenario |
| **Metal System Trace** (GPU) | GPU frame time, command-buffer/encoder time, shader and vertex/fragment cost | GPU frame time P50/P95, GPU utilization, frames > 16.6 ms, draw calls per frame where exposed |
| **Metal Frame Capture** (Xcode debugger, works on release builds) | Authoritative draw-call / primitive count per captured frame, shader inspection | Draw calls and primitives for a captured S1 and S5 frame |
| **Allocations** | Memory growth over S7 / 20-min soak | Persistent bytes trend (record at minute 5 vs minute 20), largest allocations |
| **Leaks** | Leak check after the soak | Leaks count = 0 expected |
| **Energy Log** | Thermal + energy impact on device | Thermal state, energy impact, CPU/GPU/display weights; battery % start/end |

Profile with the release scheme in Instruments (debug builds distort CPU time). The
"Time Profiler" and "Metal System Trace" templates can be combined; save one `.trace` per
device per scenario under `artifacts/ios/<device>/`.

Thermal / battery on iOS:

- `ProcessInfo.thermalState` (`nominal`, `fair`, `serious`, `critical`) is surfaced in the
  Energy Log / Instruments and in the Xcode device gauges. Pass = no `serious` or `critical`
  during a 20-minute S6 soak.
- Record battery % at start, at minute 10 and at minute 20 (screen on, fixed brightness).
  Proposed gate: ≤ 3 % per 10 minutes on the reference iPhone (i.e. ≤ 6 % over the 20-minute
  soak), to be confirmed at baseline.
- Frame time in the final 5 minutes of the soak must still meet the §10 gates (no sustained
  throttle cliff).

---

## 9. Device test matrix

Emulators/simulators are for layout smoke tests only and never satisfy a gate. At minimum one
physical Android and one physical iOS device from Tier B/F must be profiled for a sign-off;
tiers A and C–H are the regression matrix for each phase. Exact models are examples — record
the real `Build.MODEL` / `ro.product.model`, OS build and GPU in the report.

| Tier | Example devices | SoC / GPU | RAM | OS | Role | Gate requirement |
| --- | --- | --- | --- | --- | --- | --- |
| **A — Android minimum** | Redmi Note 12 4G, Galaxy A14, Moto G Power | Snapdragon 685 / Adreno 610, Helio G85 / Mali-G52 MC2 | 4 GB | Android 13 | Minimum spec floor | S1–S4: P95 ≤ 16.6 ms, no sustained jank; S5: draw calls ≤ 30 and frame time **measured & reported** (baseline may flag for lead decision); all other gates |
| **B — Android reference (gate)** | Pixel 6a, Galaxy A54 | Tensor G1 / Mali-G78 MP20, Exynos 1380 / Mali-G68 MP5 | 6–8 GB | Android 14 | Reference device for all pass/fail | All gates G1–G9 including S5/S6 |
| **C — Android high-end** | Pixel 8, Galaxy S24, OnePlus 12 | Tensor G3 / Mali-G715, Snapdragon 8 Gen 3 / Adreno 750 | 12 GB | Android 15 | Headroom & regression | All gates; P50 ≤ 8 ms expected |
| **D — Android tablet** | Galaxy Tab A9+, Tab S9 | Helio G99 / Mali-G57, Snapdragon 8 Gen 2 | 4–12 GB | Android 14 | 16:10/landscape layout, touch reach, draw calls at larger resolution | All gates on at least one tablet |
| **E — iOS minimum** | iPhone SE (3rd gen) | A15 Bionic, 4.7" 60 Hz | 4 GB | iOS 17/18 | iOS minimum-spec floor | S1–S4: P95 ≤ 16.6 ms; S5 measured & reported; all other gates |
| **F — iOS reference (gate)** | iPhone 13 / iPhone 14 | A15/A16, 60 Hz | 4–6 GB | current iOS | Reference device for all pass/fail | All gates G1–G9 including S5/S6 |
| **G — iOS high-end** | iPhone 15 Pro | A17 Pro, ProMotion 120 Hz | 8 GB | current iOS | Frame cap behaviour, headroom | All gates at shipped frame cap; P50 ≤ 8 ms expected |
| **H — iPad** | iPad (9th gen) | A13, 60 Hz | 3 GB | current iPadOS | Tablet layout & legibility | All gates on at least one iPad |

Record per device: `Build.MODEL`, `Build.DISPLAY` / OS version, GPU renderer string (from Godot
log header `--verbose` or Visual Profiler), screen resolution and refresh rate, build type
(debug/release) and exact build hash. A device missing from this table may be added, but a tier
cannot be silently dropped: mark it "not tested" in the verdict.

---

## 10. Pass / fail gates

All frame-time gates are measured on the **release** build with the external tool of record
(Perfetto Frame Timeline on Android; Instruments Metal System Trace/Time Profiler on iOS), on
the steady-state window (warm-up excluded). Counters (draw calls, primitives, memory) come from
the probe / Metal Frame Capture as specified. Any single FAIL blocks sign-off for that device;
a BLOCKED (tool unavailable / scenario not run) is not a PASS.

| Gate | Metric | Pass threshold | Tool of record |
| --- | --- | --- | --- |
| **G1 Frame pacing** | Frame time P50 and P95 in S1, S2, S3, S4 and S5 | P50 ≤ 12.0 ms **and** P95 ≤ **16.6 ms** on Tiers B, C, F, G; Tiers A, E, D, H: P95 ≤ 16.6 ms on S1–S4 | Perfetto Frame Timeline / Instruments |
| **G2 Jank** | Frames > 16.6 ms and > 33.3 ms in steady-state windows | ≤ 5 % of frames > 16.6 ms; ≤ 1 % > 33.3 ms; zero frames > 50 ms except a scripted scene transition (which must be named in notes) | Perfetto / Instruments |
| **G3 Draw calls** | Max draw calls per frame | **≤ 30** in S1–S5 (hard gate, including HUD); **≤ 30 with 40 active recruits in S5** | Probe + Debugger Monitors; Metal Frame Capture on iOS; Perfetto cross-check |
| **G4 Geometry** | Primitives / objects in frame | Primitives ≤ 60 000, objects ≤ 600 in S5 | Probe |
| **G5 Memory** | Texture mem, video mem, static mem, PSS/allocations | Texture ≤ 24 MB; video ≤ 64 MB; static ≤ 256 MB; PSS ≤ 350 MB (Android) / persistent growth minute 5 → 20 ≤ 10 % and no monotonic climb; orphan nodes = 0 in debug at idle | Probe + `dumpsys meminfo` / Instruments Allocations |
| **G6 Filtering** | Texture audit | 0 offenders: every sprite/terrain/UI texture Nearest; 0 mipmapped game textures; shader samplers still `filter_nearest, repeat_disable` | `TEX_AUDIT` probe + shader source |
| **G7 Thermal** | Thermal status, battery temperature, drain | No `serious`/`critical` (iOS) or `SEVERE`+ (Android) during 20-min S6; Android battery temperature ≤ 43 °C; drain ≤ 3 % per 10 min on Tiers B/F; final-5-minute P95 ≤ 16.6 ms (no throttle cliff) | Perfetto / Instruments Energy Log + `dumpsys thermalservice` / `dumpsys battery` |
| **G8 Stability & logs** | Crashes, ANRs, errors | Zero crashes/ANRs across S0–S7; zero `SCRIPT ERROR`/`ERROR:` lines in `adb logcat -s godot:V` or Xcode console (excluding known engine warnings listed in notes) | logcat / Xcode console |
| **G9 Batching architecture** | Scene/structure audit (S5) | 5 hero `MultiMeshInstance3D` layer batches, 40 instances each, 1 shared material per layer, zero per-hero `MeshInstance3D` layers; palette/UV per instance | Scene tree audit + code inspection |
| **G10 Logic regression (precondition)** | Headless suite | Two-phase headless protocol green *before* a device run counts (exit 0, zero `SCRIPT ERROR`/`ERROR:`) — logic only, not a perf result | `tools/godot-check.mjs` |

Known gate state at time of writing (2026-12-28): **no physical-device run has been performed
and no export has been produced yet** (`export_presets.cfg` exists; export templates are not
installed on this host); G3/G9 are additionally failed by architecture (§6.3). Everything in
this document is the protocol to close that gap, not a performance claim.

---

## 11. Report template

Copy this block into `artifacts/device-reports/<date>-<phase>-<device>.md` (or paste into the
PR/issue) and fill every field; write `not measured` / `blocked` rather than guessing. Attach
raw artifacts next to it: `perf_*.csv`, `*.pftrace`, `*.trace`, `logcat_*.txt`, probe
`PERF_SUMMARY` lines, screenshots of 40-recruit S5 and of the Debugger monitors.

```markdown
# Device profiling report — <phase/build> — <device>

- Date / tester:
- Build: commit `<hash>`, Godot 4.8.stable (4.8.stable.official.6b1d9928d), preset `<name>`
- Artifacts: debug APK/IPA `<sha256>`; release APK/IPA `<sha256>`; header/verbose GPU line:
- Seed / difficulty: 4812 / Standard

## Device
| Field | Value |
| --- | --- |
| Model / codename | |
| OS / build number | |
| SoC / GPU | |
| RAM | |
| Screen res / refresh (Hz) | |
| Tier (A–H) | |
| Ambient temp, start battery %, charging during run? | |

## Results (release build; steady-state windows)
| Scenario | Tool | Frames | Frame P50 (ms) | Frame P95 (ms) | Frame max (ms) | >16.6 ms % | >33.3 ms % | Draw P50 / P95 / max | Prims | Objects | Texture / Video / Static MB | PSS MB / alloc trend |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| S0 boot → citadel | stopwatch/log | — | — | — | startup: ___ s | — | — | — | — | — | — | — |
| S1 citadel 8 recruits | | | | | | | | | | | | |
| S2 overlay tour | | | | | | | | | | | | |
| S3 Floor 1 skirmish | | | | | | | | | | | | |
| S4 Floor 3 boss | | | | | | | | | | | | |
| S5 40-recruit stress (harness path: ___) | | | | | | | | | | | | |
| S6 20-min soak (minute 15–20 window) | | | | | | | | | | | | |
| S7 background/resume/offline | | | | | | | | | | | | |

## Thermal / battery (S6)
| Time | Battery % | Battery temp (°C) | Thermal status | Notes (charging, throttle) |
| --- | --- | --- | --- | --- |
| 0 min | | | | |
| 10 min | | | | |
| 20 min | | | | |

## Gate verdicts
| Gate | Verdict (PASS / FAIL / BLOCKED) | Evidence / note |
| --- | --- | --- |
| G1 Frame pacing | | |
| G2 Jank | | |
| G3 Draw calls ≤ 30 (incl. 40 recruits) | | |
| G4 Geometry | | |
| G5 Memory / leaks | | |
| G6 Filtering / mipmaps | | |
| G7 Thermal / battery | | |
| G8 Stability / logs | | |
| G9 Batching architecture | | |
| G10 Headless precondition (logic only) | | `godot-check.mjs` result attached |

## Structure / batching audit (S5)
- Hero batch nodes (expected 5 × MultiMeshInstance3D, 40 instances each):
- Per-hero MeshInstance3D layers remaining (expected 0):
- TEX_AUDIT offenders (expected 0):
- Draw-call attribution (HUD hidden vs visible; heroes hidden vs visible):

## Not verified / carried forward
- (e.g. GPU frame time unverified on <device>; S5 only run on debug build; tier D not tested)
```

The same template is used for a "no-device" report where every gate is `BLOCKED — no physical
device available`; such a report is an honest status document, never a pass. Headless results
(if included) sit only in G10 and are labelled **logic only**.

---

## 12. Execution checklist (one page)

1. Headless precondition green: `node godot/tools/godot-check.mjs` (logic only).
2. Build debug + release APK/IPA from the phase's commit; record hashes.
3. Per device: hygiene (§3.1/§8.1) → install debug → attach remote debugger → `TEX_AUDIT` +
   structure audit → run S1–S5 with probe → pull CSVs.
4. Release build: Perfetto 30 s trace per S1/S2/S4/S5 + `dumpsys gfxinfo`; Instruments Time
   Profiler / Metal System Trace on iOS; Metal Frame Capture for draw calls.
5. Release build: 20-minute S6 soak on battery with thermal/battery sampling at 0/10/20 min.
6. Fill §11 template, attach artifacts, mark every gate PASS/FAIL/BLOCKED, list what was not
   verified on which device.
7. Any FAIL or BLOCKED on a gate keeps the phase out of "device-verified"; update
   `docs/ROADMAP.md` phase status only after the report is filed.
