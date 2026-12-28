# Exporting — Moebius: First Expedition (Godot 4.8)

This document covers `godot/export_presets.cfg` (Android + Linux desktop presets) and what is
needed to turn the project into installable artifacts. The presets target **Godot 4.8 stable**
with the **Mobile renderer**, which is configured at project level in `godot/project.godot`
(`renderer/rendering_method="mobile"`, `renderer/rendering_method.mobile="mobile"`,
`config/features=PackedStringArray("4.8", "Mobile")`). The renderer is *not* a per-preset
option; the Android and Linux presets inherit it from the project.

> **Status: authored without export templates installed.**
> The presets were written on a machine with an empty
> `~/.local/share/godot/export_templates/` directory. No APK, AAB, or Linux binary has been
> produced yet, and installing export templates / the Android SDK was intentionally out of
> scope. Preset option names were cross-checked against the local Godot 4.8 binary, but the
> first real export is still unverified. See [Verification checklist](#verification-checklist).

## 1. Presets at a glance

| | `preset.0` — Android (primary) | `preset.1` — Linux (desktop convenience) |
| --- | --- | --- |
| `name` | `Android` | `Linux` |
| `platform` | `Android` | `Linux/X11` |
| `runnable` | `true` | `true` |
| `export_filter` | `all_resources` | `all_resources` |
| `export_path` | empty (pass path on CLI / choose in editor) | empty |
| Package / bundle id | `com.moebius.firstexpedition` | n/a (executable name chosen by export path) |
| Display name | `Moebius: First Expedition` | project name at runtime |
| Version | `version/name="0.1.0"`, `version/code=1` | none in preset (project version at runtime) |
| Architecture | `arm64-v8a` only (`armeabi-v7a=false`, `x86_64=false`) | `x86_64` |
| Renderer | Mobile (from `project.godot`) | Mobile (from `project.godot`) |
| Signing | `package/signed=true`; keystore fields empty (see §4) | none |
| Icon | `launcher_icons/main_192x192="res://assets/brand/icon_192.png"`; adaptive slots empty (see §7) | project icon (once set) |

### Android preset specifics (`[preset.0.options]`)

- **Build path:** `gradle_build/use_gradle_build=false` → uses the prebuilt APK export template
  (`export_format=0` = APK). An Android App Bundle (`.aab`) for Google Play requires enabling
  Gradle build and switching `gradle_build/export_format` to `1`; that is a deliberate
  post-prototype step and needs the Android SDK/NDK setup anyway.
- **Screen:** `screen/immersive_mode=true`, `screen/edge_to_edge=false`,
  `screen/support_small=true`, `screen/support_normal=true`, `screen/support_large=true`,
  `screen/support_xlarge=true`. Landscape **sensor landscape** comes from
  `project.godot` (`window/handheld/orientation=4`); the Android exporter reads the project
  orientation.
- **Colors:** `screen/background_color` and `splash_screen/background_color` are set to the
  project boot/clear color `#0E1218` (`Color(0.054902, 0.0705882, 0.0941176, 1)`), matching
  `boot_splash/bg_color` and `environment/defaults/default_clear_color`.
- **Offline posture:**
  - `permissions/custom_permissions=PackedStringArray()` — no custom permissions.
  - Every standard Android permission toggle exposed by Godot 4.8 is written explicitly as
    `permissions/<name>=false` (142 entries: network, location, camera, microphone, storage,
    contacts, SMS, Bluetooth, notifications, etc.).
  - `user_data_backup/allow=false` — no Android auto-backup; the ironman save stays in
    `user://ironman_slot_1.sav` on device.
  - `xr_features/xr_mode=0` (Regular), `graphics/opengl_debug=false`,
    `command_line/extra_args=""`, no XR plugins, no ad/analytics services.
  - Note: Godot debug APKs normally receive the `android.permission.INTERNET` permission
    automatically so remote debugging can attach. Verify with `aapt dump permissions` that
    the *release* APK has no network permission (see checklist).
- **Icons / splash:** see §7.
- **Keystores:** `keystore/debug`, `keystore/debug_user`, `keystore/debug_password`,
  `keystore/release`, `keystore/release_user`, `keystore/release_password` are all left empty
  (defaults). They are machine/secret-specific and must not be committed. See §4.
- **Not enabled:** `apk_expansion/*` keys no longer exist in Godot 4.8; Gradle-only options
  (minification, custom theme attributes, min/target SDK overrides, AAB/AAR export, TV/launcher
  aliases) are left at defaults and are inert while `use_gradle_build=false`.

## 2. Prerequisites

### 2.1 Export templates (required for every preset)

The export template version must match the engine version exactly (`4.8.stable`).

- **Editor:** *Editor → Manage Export Templates… → Download and Install*. Or download the
  `Godot_v4.8-stable_export_templates.tpz` from the Godot release page and extract it to
  `~/.local/share/godot/export_templates/4.8.stable/`.
- **Expected files used by these presets:**
  - `linux_debug.x86_64`, `linux_release.x86_64`
  - `android_debug.apk`, `android_release.apk`
  - (iOS, if ever added on macOS: `ios.zip`)
- On this machine the templates directory exists but is **empty**:
  `~/.local/share/godot/export_templates/` contains no `4.8.stable/` folder.

### 2.2 Android SDK, JDK and debug keystore

Configure these in **Editor Settings → Export → Android** (they are editor/machine settings,
not stored in the repo):

| Setting (editor key) | What to provide |
| --- | --- |
| `export/android/android_sdk_path` | Android SDK root containing `platform-tools`, `build-tools`, `platforms`, `cmdline-tools` |
| `export/android/java_sdk_path` | JDK 17+ (set `JAVA_HOME` too if exporting from a plain shell) |
| `export/android/debug_keystore` (+ `_user`, `_pass`) | Debug keystore; the editor can create `~/.local/share/godot/keystores/debug.keystore` automatically |
| `export/android/keystore` (+ `_user`, `_pass`) | Release keystore (or fill `keystore/release*` in the preset; see §4) |

The simplest way to get the SDK is *Editor → Manage Export Templates / Android SDK Manager*
(Godot's built-in installer) or Android Studio's SDK Manager. The local Godot 4.8 build's SDK
manager references `cmdline-tools/latest`, `platform-tools`, `build-tools/36.1.0`,
`platforms/android-36`, and for Gradle builds `ndk/29.0.14206865` + `cmake/3.22.1`. Without
Gradle builds (`use_gradle_build=false`) the prebuilt `android_release.apk` template embeds
the native libraries, so only the SDK build tools, `platform-tools`, a JDK, and a keystore
are needed for APK signing.

### 2.3 Linux desktop (optional)

Nothing beyond the export templates. The `Linux` preset produces a single x86_64 executable
with an external `.pck` (`binary_format/embed_pck=false`). It is a debugging/convenience
target, not a shipping target for Prototype 0.1.

### 2.4 iOS (later, macOS only)

Not required for the presets in this repo. See §8.

## 3. Export steps

### 3.1 From the editor

1. Install the 4.8 export templates (§2.1).
2. Open `godot/project.godot` in Godot 4.8.
3. Configure Android SDK/JDK/keystore in *Editor Settings → Export → Android* (§2.2).
4. *Project → Export…* — the **Android** and **Linux** presets should be listed. Selecting a
   preset shows missing-template/SDK/keystore warnings in the dialog until §2 is satisfied.
5. Select **Android**, leave **Export With Debug** unchecked for a release build, click
   **Export Project…**, and choose an output path (e.g. `build/android/moebius-0.1.0.apk`).
6. For Linux, select **Linux**, export to `build/linux/moebius-0.1.0.x86_64`, and copy the
   generated `.pck` next to the executable.

### 3.2 From the command line (headless)

Run from the repository root. `--export-*` matches the preset **name** (`Android` or `Linux`),
not the platform id (`Linux/X11`). The presets leave `export_path` empty, so always pass the
output path explicitly.

```bash
# 1) Refresh the import cache first (as with any headless run)
/tmp/opencode/bin/godot --headless --path godot --import

# 2) Optional: keep artifacts out of the repo
mkdir -p /tmp/opencode/moebius-build

# 3) Android debug APK (debug keystore, remote debugging possible)
/tmp/opencode/bin/godot --headless --path godot --export-debug "Android" \
  /tmp/opencode/moebius-build/moebius-0.1.0-debug.apk

# 4) Android release APK (requires a configured release keystore — see §4)
/tmp/opencode/bin/godot --headless --path godot --export-release "Android" \
  /tmp/opencode/moebius-build/moebius-0.1.0.apk

# 5) Linux desktop release (executable + .pck; templates required)
/tmp/opencode/bin/godot --headless --path godot --export-release "Linux" \
  /tmp/opencode/moebius-build/moebius-0.1.0.x86_64
```

Classes in `class_name` caches are refreshed by step 1; always run `--import` first in CI, as
required by `godot/AGENTS.md`. `godot/.gitignore` currently ignores only `.godot/`; prefer
exporting outside the repository or add a `build/` ignore entry separately.

### 3.3 What was actually run while authoring this

- `/tmp/opencode/bin/godot --headless --path godot --import` → **exit 0**. Output contains two
  pre-existing errors unrelated to export presets (the main scene was being written by a
  parallel wave-1 agent at the time):
  `ERROR: Cannot open file 'res://render/citadel/ThreeTerraceCitadel.tscn'` and
  `Failed loading resource: res://render/citadel/ThreeTerraceCitadel.tscn`. There are no
  `export_presets.cfg` parsing or option errors.
- A fast-failing probe `/tmp/opencode/bin/godot --headless --path godot --export-release "Linux" /tmp/opencode/export-test.x86_64`
  → **exit 1** after a few seconds, only because templates are absent:
  `No export template found at the expected path: .../export_templates/4.8.stable/linux_debug.x86_64`
  / `linux_release.x86_64`. No artifact was created.
- The same probe for `--export-release "Android"` → **exit 1**, only expected configuration
  gaps: missing `android_debug.apk` / `android_release.apk` templates,
  `Debug keystore not configured in the Editor Settings nor in the preset.`,
  `Invalid Java SDK setup.`, `Unable to find Android SDK package 'platform-tools'.`
  No preset parsing, package-name, option-type, or architecture errors were reported.
- No export templates were installed and no `--export-release` command was expected to
  succeed.

## 4. Signing (Android)

- The preset sets `package/signed=true`; both debug and release APKs are signed.
- **Debug:** handled by the Godot editor's debug keystore (`export/android/debug_keystore`, or
  auto-generated under `~/.local/share/godot/keystores/debug.keystore`). The preset's
  `keystore/debug*` fields are empty so they fall back to Editor Settings. Do not put a local
  debug keystore path in the committed preset.
- **Release:** the release keystore is intentionally not configured. Create one once and keep
  it outside the repository:

  ```bash
  keytool -genkeypair -v -keystore ~/.config/moebius/moebius-release.keystore \
    -alias moebius -keyalg RSA -keysize 2048 -validity 10000
  ```

  Then either fill Editor Settings → Export → Android release keystore fields, or fill the
  preset keys locally (never commit them):

  ```ini
  keystore/release="/absolute/path/to/moebius-release.keystore"
  keystore/release_user="moebius"
  keystore/release_password="<store/key password>"
  ```

  In Godot 4 the keystore user is the key alias; the export plugin uses the same password for
  the store and the key (the PKCS12 keystore created by the command above does).
- `keystore/*` keys are real Godot 4.8 Android preset keys (verified in the 4.8 binary);
  leaving them empty is the default state.
- **Verify a signed APK:**

  ```bash
  apksigner verify --verbose --print-certs build/android/moebius-0.1.0.apk
  keytool -list -v -keystore ~/.config/moebius/moebius-release.keystore -alias moebius
  ```

- **Protect the keystore.** Losing it means you can never update an install published under
  that signing identity. Never commit `*.keystore`, `*.jks`, or passwords.

## 5. Versioning

Two places carry the Prototype 0.1 version and must be kept in sync manually:

| Where | Key | Current value |
| --- | --- | --- |
| `godot/project.godot` → `[application]` | `config/version` | `0.1.0` |
| `godot/export_presets.cfg` → `[preset.0.options]` | `version/name` | `0.1.0` |
| `godot/export_presets.cfg` → `[preset.0.options]` | `version/code` | `1` |

- `version/name` becomes Android `versionName` (user-visible); `version/code` becomes the
  integer `versionCode`. Google Play requires `versionCode` to increase for every uploaded
  artifact, even when `versionName` stays the same (e.g. `0.1.0` → code `2`).
- For the next version, bump `config/version` and both preset fields together (e.g. `0.2.0` /
  code `2`). The preset fields are pinned literals, not placeholders; do not rely on Godot
  syncing them from the project setting.
- The Linux preset has no version field; the desktop binary reports the project version at
  runtime. Encode the version in the output filename instead.
- Use `--export-debug` only for local testing (debug keystore, larger, slower, pull-based
  remote debug). Release artifacts use `--export-release`.

## 6. Resource inclusion

Both presets use `export_filter="all_resources"` with empty `include_filter` and
`exclude_filter`, so every imported resource under `res://` is packed into the `.pck`/APK.
The only export-time asset path in the presets is
`launcher_icons/main_192x192="res://assets/brand/icon_192.png"`, which points at a file that
exists (see §7). Test files (`tests/**`), docs, and unreferenced data remain in the pack for
now; trimming them is a post-0.1 packaging decision. `seed=0`, `encrypt_pck=false`,
`encrypt_directory=false`, `script_export_mode=2` (text scripts) are the defaults.

## 7. Icon and splash wiring

**State when the presets were first written:** `godot/assets/brand/` did not exist yet
(T6 brand assets had not landed), so the Android icon slot was initially left empty. T6's
`icon_192.png` (192×192 RGBA PNG) landed at `godot/assets/brand/icon_192.png` while this
task was still running, after which the preset was updated to reference it. `project.godot`
still has no `application/config/icon` set (the export task must not edit `project.godot`).
Current preset values:

```ini
launcher_icons/main_192x192="res://assets/brand/icon_192.png"
launcher_icons/adaptive_foreground_432x432=""
launcher_icons/adaptive_background_432x432=""
launcher_icons/adaptive_monochrome_432x432=""
splash_screen/background_color=Color(0.054902, 0.0705882, 0.0941176, 1)
splash_screen/icon=""
splash_screen/branding_image=""
splash_screen/disable_godot_boot_splash=false
```

If `icon_192.png` were ever removed, clear `launcher_icons/main_192x192` to `""` so Godot
falls back to the project icon instead of failing on a missing file.

**Remaining wiring for the lead (see `docs/BRAND.md` once T6 publishes it):**

1. In `godot/project.godot`: set `application/config/icon="res://assets/brand/icon_192.png"`
   (or `res://assets/brand/icon.svg`) — not edited by the export task. This also gives Linux
   and in-editor windows the brand icon.
2. (`launcher_icons/main_192x192` is already wired in `godot/export_presets.cfg`.)
3. Optional adaptive icon (Android 8+): provide 432×432 foreground/background/monochrome
   layers (e.g. derived from `icon_512.png`) and set
   `launcher_icons/adaptive_foreground_432x432`, `launcher_icons/adaptive_background_432x432`,
   `launcher_icons/adaptive_monochrome_432x432`. Leave empty to fall back to the regular icon.
4. Optional splash art: `splash_screen/icon` (`@drawable/splash_icon`, shadows the launcher
   icon on the Android 12+ splash) and/or `splash_screen/branding_image`. Otherwise the
   launcher icon is shown on the `#0E1218` splash background.
5. **Boot splash:** `project.godot` sets `boot_splash/bg_color=Color(0.054902, 0.0705882,
   0.0941176, 1)` and `boot_splash/show_image=false`, so the in-engine boot splash is a solid
   `#0E1218` frame. If a `res://assets/brand/splash_1280x720.png` splash is wanted later, set
   `boot_splash/show_image=true` and `boot_splash/image="res://assets/brand/splash_1280x720.png"`
   in `project.godot` (do not link it from the preset; the preset splash keys are Android
   12+ native splash options).
6. Linux uses `application/config/icon` from `project.godot`; there is no icon option in the
   Linux preset.

`docs/BRAND.md` is the source of truth for the brand files, dimensions, and palette; do not
invent asset paths in presets before the files exist.

## 8. iOS notes (not configured)

No iOS preset is included. iOS exports need a macOS host with Xcode, the `ios.zip` export
templates, an Apple Developer team, signing certificates and provisioning profiles, and can
only be built/tested on macOS — none of which exists in this Linux authoring environment.
When iOS work starts:

- Bundle identifier: `com.moebius.firstexpedition`; display name `Moebius: First Expedition`;
  short version `0.1.0`, bundle version `1` (same versioning rule as Android).
- Landscape: the project sets sensor landscape (`window/handheld/orientation=4`), which maps
  to landscape left/right on iPhone; verify `UISupportedInterfaceOrientations` and the iPad
  orientation keys in the generated Info.plist.
- Renderer: Mobile renderer on iOS (Metal through MoltenVK in Godot 4's mobile renderer).
- Icons: 1024×1024 App Store icon plus device sizes generated from `assets/brand/icon_512.png`
  once available; launch screen colors should use the same `#0E1218` background.
- Touch input and safe-area insets on notched devices must be verified on hardware; headless
  tests cannot validate them. See `docs/DEVICE_PROFILING.md` for the on-device protocol.

## 9. Verification checklist

Authoring-time checks (done in this task):

- [x] `godot/export_presets.cfg` parses in Godot 4.8: both presets are found by
      `--export-release "Android"` / `--export-release "Linux"` with no preset/option errors.
- [x] `--headless --path godot --import` exits 0; no output mentions `export_presets.cfg`.
      (The two `ThreeTerraceCitadel.tscn` load errors in the log are pre-existing wave-1
      in-flight issues, not caused by the presets.)
- [x] Export probes fail fast only on missing prerequisites (templates, Android SDK/JDK,
      debug keystore); no artifact was produced.
- [x] All Android permission keys are explicit `false`; custom permissions empty;
      `user_data_backup/allow=false`.

Still to verify once templates and the Android SDK are installed (none of this has been run):

- [ ] Editor shows **Android** and **Linux** presets with no configuration warnings.
- [ ] `--export-debug "Android" …apk` succeeds; `adb install -r` works on an arm64 device.
- [ ] Landscape sensor rotation, immersive mode, touch targets, and 1280×720 `canvas_items`
      + `expand` scaling behave on device.
- [ ] Release APK builds with the release keystore and passes
      `apksigner verify --verbose --print-certs`.
- [ ] `aapt dump badging build/android/moebius-0.1.0.apk` shows
      `package: name='com.moebius.firstexpedition' versionCode='1' versionName='0.1.0'`,
      `application-label:'Moebius: First Expedition'`, and only `arm64-v8a` native code.
- [ ] `aapt dump permissions build/android/moebius-0.1.0.apk` shows no dangerous permissions
      and, for the **release** build, no `android.permission.INTERNET` (debug builds may carry
      INTERNET for remote debugging — check and document). `aapt dump xmltree … AndroidManifest.xml`
      shows `android:allowBackup="false"`, `android:screenOrientation` landscape/sensorLandscape,
      and `android:isGame="true"`.
- [ ] Offline check: airplane mode, cold start, verify boots to the citadel, ironman save
      round-trips in `user://ironman_slot_1.sav`, offline catch-up caps at 24 h / 9 shifts.
- [ ] Icon/splash: launcher icon is the Moebius brand icon (not the Godot default; the preset
      references `res://assets/brand/icon_192.png`), Android 12+ splash uses `#0E1218`, and
      `project.godot`'s `application/config/icon` is wired per §7.
- [ ] `--export-release "Linux" …x86_64` succeeds; the executable runs from a folder
      containing its `.pck`.
- [ ] Real-device FPS/frame-time/draw-call/memory measurements follow
      `docs/DEVICE_PROFILING.md`; headless tests alone do not validate mobile performance.

## 10. Known gaps / left for the lead

- No export template is installed, so nothing here proves an artifact builds or runs.
- `launcher_icons/main_192x192` is wired to `res://assets/brand/icon_192.png` (T6 asset landed
  after the preset was first written); adaptive icons, the project icon in `project.godot`,
  and splash art remain per §7.
- Google Play distribution needs an `.aab` with Gradle build enabled, a release keystore, and
  a privacy/data-safety pass — out of scope for Prototype 0.1.
- No iOS preset (macOS-only); see §8.
- `export_path` is deliberately empty and `godot/.gitignore` does not ignore a `build/`
  directory; choose the output path in the editor or pass it on the CLI, and keep artifacts
  out of git.
