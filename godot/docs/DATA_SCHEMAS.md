# Data schemas — `godot/data/*.json`

Reference for every JSON data table in the Godot project, plus the rules enforced by
[`godot/tools/validate_data.mjs`](../tools/validate_data.mjs).

**Presence when this document was authored** (wave 2, T4):

| File | Owner | Status at authoring |
| --- | --- | --- |
| `skills.json`, `engravings.json`, `facilities.json`, `floors_1_20.json` | lead (core) | **present** — tables below are based on the real files |
| `gifts.json`, `injuries.json`, `rival_masters.json`, `catastrophes.json` | T2 | **present** — tables below are based on the real files |
| `zones_21_100.json` | T1 | **present** — table below is based on the real file (landed while this doc was being written; the shape stays within the `docs/SWARM_PACK.md` T1 brief) |
| `codex_entries.json`, `iselle_lines.json` | T3 | **present** — tables below are based on the real files (landed while this doc was being written) |

T1–T3 were writing concurrently with this document. Re-run the validator before relying on the
status table; it validates optional catalogs automatically as soon as they exist and prints
`[SKIP]` for any that are still missing.

## Running the validator

```bash
node godot/tools/validate_data.mjs                       # defaults to <repo-root>/godot/data
node godot/tools/validate_data.mjs --data-dir godot/data # explicit directory (relative to cwd)
```

- Prints one `[PASS]`, `[FAIL]` or `[SKIP]` line per check, then a summary and `Result: PASS|FAIL`.
- Exits `0` when every executed check passes and `1` on any failure (or bad CLI usage).
- Core files are **required**: a missing/unparseable core file is a `[FAIL]`.
- Optional catalogs are **validated when present** and reported as `[SKIP]` when absent.
- No dependencies (Node ESM, standard library only).

## Conventions

- Every file is a single JSON object with an integer `version` (`1` today). A `notes` string is
  allowed on any file (informational only; present on core files, `zones_21_100.json`,
  `codex_entries.json` and `iselle_lines.json`).
- IDs are lower `snake_case` strings (`/^[a-z][a-z0-9_]*$/`) unless stated otherwise; they are
  unique within their collection.
- Numbers are finite JSON numbers. Fields marked **R** are required; **O** are optional.
- Unknown extra fields are preserved/ignored by the validator so content can grow compatibly.
- **Mission modes:** `Annihilation`, `Siege`, `Escort`, `Infiltration`, `Boss`.
- **Citadel material IDs** accepted for floor drops:
  `lower_fire_stone`, `lower_water_stone`, `lower_wind_stone`, `lower_attribute_stone`,
  `drake_scale`, `tonic`. `attribute_stone` (the alias used in the SWARM_PACK T1 brief) is also
  accepted. `Core CitadelState.MATERIAL_KEYS` uses `lower_attribute_stone`.

---

## Core files

### `skills.json`

Top-level: `version` (R, int), `proficiency_notes` (O, string), `skills[]` (R), `recipes[]` (R).

`skills[]` — 15 base skills followed by 8 fused/achievement skills (each non-base skill has a
matching recipe with the same `id`, and every recipe has a matching skill).

| Field | Type | Req | Notes |
| --- | --- | --- | --- |
| `id` | string (snake_case) | R | Unique. Recipe ids match their fused/achievement skill id. |
| `name` | string | R | Display name. |
| `kind` | `"base"` \| `"fused"` \| `"achievement"` | R | Exactly 15 `base`; ≥ 8 fused/achievement. |
| `max_level` | int ≥ 1 | R | Typically 10; `exceed`/`dragon_slayer` use 1. |
| `counter` | string | R (base only) | Proficiency counter key; unique per base skill (e.g. `sword_exp`). |
| `uses_per_level` | int ≥ 1 | R (base only) | `level = clamp(1 + floor(counter / uses_per_level), 1, max_level)`. |
| `description` | string | R | One-line flavour. |

`recipes[]` — 8 entries; **file order matters** because a requirement may reference a recipe id
declared earlier in the array (`intermediate_sword_technique` requires
`sword_shield_technique`).

| Field | Type | Req | Notes |
| --- | --- | --- | --- |
| `id` | string (snake_case) | R | Unique; must match a declared fused/achievement skill. |
| `name` | string | R | Display name; `SkillFusionGraph` reports this on unlock. |
| `kind` | `"fused"` \| `"achievement"` | R | Must match the skill entry's `kind`. |
| `requirements` | object `{skill_id: level}` | R | Non-empty. Every key must be a base skill or a recipe declared **earlier** in `recipes[]`; level integer 1..referenced `max_level`. Self-references fail. |
| `trigger` | object `{counter: string, min: int ≥ 0}` | R | Proficiency counter and threshold checked alongside requirements. |
| `effects` | object `{key: number}` | R | Non-empty; finite numeric values (e.g. `damage_mult`, `evasion`, `armor_pierce`). |
| `grants` | string | R | Identifier of the combat behaviour granted. |
| `description` | string | R | Player-facing unlock hint. |

Required recipe ids: `sword_shield_technique`, `intermediate_sword_technique`, `exceed`,
`gale_sniping`, `advanced_magical_formula`, `pierce_point_mastery`, `phantom_step`,
`dragon_slayer`.

### `engravings.json`

Top-level: `version` (R), `notes` (O), `engravings[]` (R, ≥ 8; currently 12).

| Field | Type | Req | Notes |
| --- | --- | --- | --- |
| `id` | string (snake_case) | R | Unique; referenced by `HeroData` and by codex `engraving_decipher` entries. |
| `name` | string | R | Display name. |
| `grade` | `"S"` \| `"A"` \| `"B"` \| `"C"` | R | Rarity grade used by `EngravingData.random_id` weighting. |
| `trigger_tags` | string[] | R | Non-empty, unique, non-empty strings. Used: `near_death`, `promotion`. |
| `effects` | object `{key: number}` | R | Non-empty; numeric modifiers (multiplicative/stat hints read by the simulation). |
| `description` | string | R | Flavour text. |

Current ids: `wind_arrow`, `sage_tears`, `water_king`, `golden_bloodline`, `furnace_heart`,
`glass_oath`, `night_market`, `kiln_hand`, `quiet_star`, `iron_root`, `ember_tongue`, `glass_step`.

### `facilities.json`

Top-level: `version` (R), `notes` (O), `terrace_names` (R, object with keys `"1"`..`"4"` →
non-empty strings), `facilities[]` (R, 15 entries).

| Field | Type | Req | Notes |
| --- | --- | --- | --- |
| `id` | string (snake_case) | R | Unique. The 15 contract ids (see below) must all exist. |
| `name` | string | R | Display name. |
| `terrace` | int 1..4 | R | Must have a matching key in `terrace_names`. |
| `starter_built` | boolean | R | Starter halls start at level 1 and must have `build_cost: 0` and `prototype_max_level ≥ 1`. |
| `build_cost` | int ≥ 0 | R | Cost to build 0→1; `0` for starter halls, `> 0` for other non-expansion halls. |
| `upgrade_cost_base` | int > 0 | R | Upgrading L→L+1 costs `upgrade_cost_base * L`. |
| `max_level` | int ≥ 1 | R | Long-term cap. `prototype_max_level` must not exceed it. |
| `prototype_max_level` | int ≥ 0 | R | Prototype 0.1 cap (5 for normal halls, 0 for expansion-only halls). |
| `capacity_by_level` | int[] | O | If present: length must equal `prototype_max_level`, strictly increasing positive ints (`rookie_barracks`: `[8,10,12,14,16]`). |
| `requires_master_level` | int ≥ 1 | O | Gate for expansion facilities (`crack_of_time_space`: 20). |
| `expansion_only` | boolean | O | `true` for post-Prototype halls; `crack_of_time_space` must set it and have `prototype_max_level: 0`. |
| `description` | string | R | Player-facing description. |
| `effects` | object | R | Non-empty; facility effect keys consumed by the sim (numbers, arrays, or notes). |

`terrace_names` (current): `1` Lower Courtyard, `2` Middle Terrace, `3` High Keep, `4` Apex Spire.

Contract facility ids: `summoning_plaza`, `rookie_barracks`, `training_yard`,
`memorial_archive`, `mess_hall`, `smithy`, `woodworking_alchemy`, `composition_altar`,
`synthesis_chamber`, `vanguard_quarters`, `sparring_arena`, `tactical_post`,
`promotion_chamber`, `gifting_pavilion`, `crack_of_time_space`.

### `floors_1_20.json`

Top-level: `version` (R), `notes` (O), `monsters{}` (R, object map `template_id → template`),
`floors[]` (R, exactly 20 entries covering floors 1..20 once each).

`monsters[<template_id>]` — template id must be `snake_case`; 11 templates today.

| Field | Type | Req | Notes |
| --- | --- | --- | --- |
| `name` | string | R | Display name. |
| `kind` | string | R | Archetype label (e.g. `goblin`, `drake`, `ruin`, `dragon`, `boss`). `kind: "boss"` requires `boss: true`. |
| `max_hp` | number > 0 | R | |
| `attack` | number > 0 | R | |
| `defense` | number ≥ 0 | R | |
| `speed` | number > 0 | R | |
| `attack_range` | number > 0 | R | |
| `attack_interval` | number > 0 | R | Seconds between attacks. |
| `star` | int 1..6 | R | |
| `xp` | number ≥ 0 | R | |
| `gold` | number ≥ 0 | R | |
| `boss` | boolean | O | Boss flag; required `true` on templates used as a floor boss. |
| `cleave` | boolean | O | |
| `poison` | boolean | O | |
| `dragon` | boolean | O | Floor 20 boss requires `boss: true` and `dragon: true`. |

`floors[]` — one entry per floor 1..20.

| Field | Type | Req | Notes |
| --- | --- | --- | --- |
| `floor_number` | int 1..20 | R | Unique; all 1..20 must appear. |
| `title` | string | R | |
| `zone` | string | R | Zone display name (e.g. `Goblin Frontier`, `Sunken Ruin`). |
| `biome` | string | R | Biome display name. |
| `mission_mode` | mission mode | R | One of `Annihilation`, `Siege`, `Escort`, `Infiltration`, `Boss`. |
| `hazard_tag` | string | R | Hazard label (`none`, `flooded`, `dragon_flame`). |
| `time_limit_sec` | int 150..240 | R | |
| `room_count` | int ≥ 1 | R | |
| `enemies` | object[] | R | Non-empty; `{template: string, count: int ≥ 1}`; every `template` must exist in `monsters`. |
| `boss` | string | O (required on Boss floors; forbidden otherwise) | Template id; must exist, have `boss: true`, appear in `enemies` with `count: 1`. |
| `rewards` | object `{gold, xp, gems}` | R | `gold`/`xp` positive ints; `gems` int ≥ 0 (boss floors award gems). |
| `drops` | object[] | R | Non-empty; `{item: material_id, chance: number in (0,1]}`. |

Cadence rules enforced: floor 1 and 2 are `Annihilation`; boss floors are exactly **3, 5, 10, 15,
20**; floor 3's boss is `hobgoblin_chieftain` and it appears in floor 3's `enemies`; floor 20's boss
template carries `boss` + `dragon`.

---

## Optional catalogs (T1–T3)

### `zones_21_100.json` (T1)

Top-level: `version` (R), `notes` (O, string), `monster_templates` (R), `zones[]` (R, exactly 8
zones). The real file uses an object map `id → template` for `monster_templates` (33 templates);
the validator also accepts an array of templates that each carry an `id` (matching the SWARM_PACK
T1 brief wording).

`monster_templates[<id>]` — same fields and constraints as `floors_1_20.json` `monsters[]`
(`name`, `kind`, `max_hp`, `attack`, `defense`, `speed`, `attack_range`, `attack_interval`,
`star` 1..6, `xp`, `gold`, optional boolean `boss`, `cleave`, `dragon`, `poison`). Each template is
declared once globally and reused across its zone's floors. Current kinds: `frost`, `boss`,
`construct`, `elemental`, `dragon`, `abyss`, `wyvern`, `sanctum`, `gladiator`, `void`,
`celestial`.

`zones[]`:

| Field | Type | Req | Notes |
| --- | --- | --- | --- |
| `zone_index` | int 3..10 | R | Unique; all of 3..10 must appear. |
| `id` | string (snake_case) | R | Unique. |
| `name` | string | R | Must match the table below. |
| `from`, `to` | int | R | Inclusive floor range; must match the table below. |
| `biome` | string | R | |
| `tint` | string | R | Zone tint / palette hint. |
| `hazard_tag` | string | R | Must match the hazard bracket below. |
| `trash` | string[] | R | ≥ 2 unique template ids, all declared in `monster_templates`; must not contain `elite`. Floor enemies at non-boss/non-elite slots should come from this list. |
| `elite` | string | R | Template id; declared; different from `boss` and not in `trash`. |
| `boss` | string | R | Template id; declared. |
| `boss_title` | string | R | Display title for the zone boss. |
| `floors` | object[] | R | Exactly 10 floors covering `from..to` once each. |

| `zone_index` | `id` (current) | `name` | Floors | `hazard_tag` |
| --- | --- | --- | --- | --- |
| 3 | `frozen_bastion` | Frozen Bastion | 21–30 | `blizzard` |
| 4 | `cinder_foundry` | Cinder Foundry | 31–40 | `magma` |
| 5 | `clockwork_labyrinth` | Clockwork Labyrinth | 41–50 | `shifting_walls` |
| 6 | `abyssal_mire` | Abyssal Mire | 51–60 | `abyssal_pressure` |
| 7 | `skyward_sanctum` | Skyward Sanctum | 61–70 | `narrow_bridges` |
| 8 | `blood_coliseum` | Blood Coliseum | 71–80 | `crowd_frenzy` |
| 9 | `void_fracture` | Void Fracture | 81–90 | `reality_warp` |
| 10 | `moebius_throne` | Moebius Throne | 91–100 | `celestial_guardians` |

The validator enforces the `zone_index`/`name`/`from`/`to`/`hazard_tag` columns; zone `id`s only
need to be unique `snake_case`.

`zones[].floors[]`:

| Field | Type | Req | Notes |
| --- | --- | --- | --- |
| `floor_number` | int 21..100 | R | Unique across all zones; covers 21..100 once. |
| `title` | string | R | |
| `mission_mode` | mission mode | R | `Boss` iff `floor_number % 10 === 0`; regular modes otherwise. |
| `hazard_tag` | string | R | |
| `time_limit_sec` | int 150..240 | R | |
| `enemies` | object[] | R | Non-empty `{template, count}`; template must exist in `monster_templates` and be listed in the zone's `trash`/`elite`/`boss` roster. |
| `elite` | string | O | Current T1 files tag floors ending in 5 with `"elite": "<zone elite id>"`. If present, must equal `zone.elite` and only appear on floors ending in 5. |
| `boss` | string | O | Required (`zone.boss`) on floors divisible by 10; must be absent/null on all other floors. |
| `rewards` | object `{gold, xp, gems}` | R | `gold`/`xp` positive ints; `gems` int ≥ 0; boss floors have `gems` 20..40. |
| `drops` | object[] | R | Non-empty `{item: material_id, chance in (0,1]}` using citadel material ids only. The current file uses `attribute_stone` alongside `lower_*_stone`, `drake_scale`, `tonic`. |

Cadence and coverage enforced by the validator:

- Floors 21–100 are covered exactly once; combined with `floors_1_20.json`, floors 1–100 are
  covered exactly once.
- Boss floors in 21–100 are exactly 30, 40, 50, 60, 70, 80, 90, 100. Each is `mission_mode: "Boss"`,
  sets `boss` to its zone boss, lists that boss with `count: 1` plus at least 2 escort units, and
  awards 20–40 gems.
- Floors ending in 5 (25, 35, … 95) are elite-led regular floors: `mode` is one of the four regular
  modes and `enemies` includes the zone elite.
- All other non-boss floors use regular mission modes; no `boss` field.
- Floor 100 belongs to `zone_index` 10 (Moebius Throne) and uses that zone's boss.
- Reward scaling guidance from the brief (`gold ≈ 70 + 18·floor`, boss ×2.2, elite ×1.4,
  `xp ≈ 30 + 5·floor`; trash stats ~130 hp / 19 atk at floor 21 → ~650 hp / 62 atk at floor 100;
  bosses ≈ 4–5× trash hp, ≈ 1.6–2× trash atk) is a balance target, not enforced numerically.

### `gifts.json` (T2)

Top-level: `version` (R), `gifts[]` (R, exactly 6 = 4 contract gifts + 2 originals).

| Field | Type | Req | Notes |
| --- | --- | --- | --- |
| `id` | string (snake_case) | R | Unique. |
| `name` | string | R | Display name. |
| `cost` | int > 0 | R | |
| `currency` | `"gold"` \| `"gems"` | R | |
| `loyalty` | number | R | Loyalty delta (contract gifts are positive). |
| `stress` | number | R | Stress delta; contract gifts are negative (stress relief). |
| `personality` | string | R | Matched personality label (e.g. `Glutton`). |
| `blurb` | string | R | Flavour text. |

Contract gifts (values enforced exactly):

| `id` | `cost` | `currency` | `loyalty` | `stress` | `personality` |
| --- | --- | --- | --- | --- | --- |
| `ration_cask` | 200 | gold | 4 | -8 | Glutton |
| `drill_oil` | 450 | gold | 8 | -6 | Martial |
| `ledger_kit` | 800 | gold | 12 | -10 | Scholarly |
| `field_clasp` | 80 | gems | 16 | -14 | Pragmatic |

Current originals: `menders_salve` (120 gold, Merciful), `starlight_locket` (120 gems, Devout).

### `injuries.json` (T2)

Top-level: `version` (R), `injuries[]` (R, exactly 8 = 6 canonical + 2 originals; canonical six are
the **first six entries in the exact order below**).

| Field | Type | Req | Notes |
| --- | --- | --- | --- |
| `id` | string (snake_case) | R | Unique. |
| `name` | string | R | Unique; canonical names exact and ordered (see below). |
| `description` | string | R | |
| `hp_penalty` | number > 0 | R | `14` for every canonical injury (matches `HeroData.injury_hp_penalty`). |
| `heal_shifts` | int ≥ 1 | R | Shifts needed to recover. |
| `combat_tags` | string[] | R | Non-empty strings; combat modifiers. |
| `source_tags` | string[] | R | Non-empty strings; how the injury is inflicted. |

Canonical order: `Fractured Rib`, `Maimed Sword-Arm`, `Mana Burn`, `Concussion`,
`Deep Laceration`, `Sprained Knee`. Current originals: `frostbitten_fingers`, `rift_scar`.

### `rival_masters.json` (T2)

Top-level: `version` (R), `doctrines[]` (R, exactly 6), `emblems[]` (R, exactly 8),
`rivals[]` (R, exactly 24, `R01`..`R24` in order).

`doctrines[]` and `emblems[]` may be non-empty strings or objects with `id`/`name`; entries must
be unique. Rival `doctrine`/`emblem` values must resolve to an entry in the respective array (by
id or name). Current files use strings (doctrines: `P2W Tyrant`, `Synthesis Grinder`, `1★ Purist`,
`Tactician`, `Cautious Veteran`, `Whale Synthesis Abuser`; emblems: `Gilded Serpent`,
`Broken Crown`, `Three-Fold Sun`, `Iron Lattice`, `Ashen Wing`, `Twin Comet`, `Silent Bell`,
`Crimson Gate`).

`rivals[]`:

| Field | Type | Req | Notes |
| --- | --- | --- | --- |
| `rival_id` | string `R01`..`R24` | R | Unique; all 24 present, in order. |
| `name` | string | R | Unique. |
| `emblem` | string | R | Must resolve to an entry in `emblems[]`. |
| `doctrine` | string | R | Must resolve to an entry in `doctrines[]`. |
| `renown` | int ≥ 0 | R | |
| `tagline` | string | R | |

### `catastrophes.json` (T2)

Top-level: `version` (R), `catastrophes[]` (R, 6), `magics[]` (R, 6), `pigments[]` (R, 6),
`factions[]` (R, 3).

`catastrophes[]`:

| Field | Type | Req | Notes |
| --- | --- | --- | --- |
| `id` | string | R | Unique. |
| `name` | string | R | Exact contract name; all six required: `Abyssal Rift`, `Dragon Civil War`, `Eternal Blizzard`, `Clockwork Plague`, `Mana Drought`, `Celestial Harvest`. |
| `description` | string | R | |
| `hazard_affinity` | string \| string[] | R | Non-empty; hazard tag the catastrophe bonds with (e.g. `abyssal_pressure`). |
| `stress_resist_bonus` | number | R | `0.15` for every entry. |

`magics[]`: `{id, name, description}` — all strings, unique ids.

`pigments[]`: `{id, name, hex}` — `hex` is an array of 4..6 `#rgb`/`#rrggbb`/`#rrggbbaa` color
strings; unique ids.

`factions[]`: `{id, name, motto}` — non-empty strings; unique ids.

### `codex_entries.json` (T3)

Top-level: `version` (R), `notes` (O, string), `entries[]` (R, 44+ entries across five categories;
currently **48**). Authored from the real file; count rules follow the SWARM_PACK T3 brief.

| Field | Type | Req | Notes |
| --- | --- | --- | --- |
| `id` | string | R | Unique, non-empty. |
| `category` | enum | R | One of `world_chronicle`, `engraving_decipher`, `moebius_intercept`, `floor_tablet`, `tower_bestiary`. |
| `title` | string | R | |
| `body` | string | R | 1–3 sentences of original prose (length not machine-checked). |
| `source` | string | R | In-world source attribution. |

Category counts enforced:

| Category | Count | Notes |
| --- | --- | --- |
| `world_chronicle` | exactly 10 | |
| `engraving_decipher` | ≥ 8 and ≥ number of engravings in `engravings.json` | Must include at least one entry referencing each engraving id or name somewhere in the entry (currently 12 IDs `engraving_<engraving_id>`, each with the engraving id and name in `source`). With 12 engravings this category needs 12 entries. |
| `moebius_intercept` | exactly 8 | |
| `floor_tablet` | exactly 10 | One per decade: 1–10, 11–20, … 91–100. An entry counts for a decade when its text contains that floor range (e.g. `21-30`), `decade <n>`, or `<ordinal> decade`. |
| `tower_bestiary` | exactly 8 | |

Total ≥ 44. Because `engraving_decipher` needs one entry per engraving (12 today), a compliant file
can legitimately exceed 44 entries (48 when every other category is at its exact count, which is
what the current file does). Current ids: `engraving_<engraving_id>` for decipher entries and
`tablet_<from>_<to>` (`tablet_01_10` … `tablet_91_100`) for floor tablets.

### `iselle_lines.json` (T3)

Top-level: `version` (R), `notes` (O, string), `onboarding[]` (R, exactly 6), `alerts{}` (R).
Authored from the real file; count rules follow the SWARM_PACK T3 brief.

`onboarding[]` — `{title, body}`, both non-empty strings, unique titles. Six onboarding cards
(today: `01 · THE LEVY`, `02 · THE SUMMONING PLAZA`, `03 · THE TRAINING SHIFT`,
`04 · FLOORS ONE TO THREE`, `05 · THE SYNTHESIS WARNING`,
`06 · PROMOTION, BLACKOUT, AND THE MEMORIAL`).

`alerts{}` — object with all ten required keys; each value is an array of **2–3** non-empty
strings (the current file uses 3 lines for every key):

| Key | Use |
| --- | --- |
| `low_housing` | roster at housing cap |
| `hunger` | unmet rations |
| `high_stress` | lobby stress warning |
| `boss_floor` | boss-floor alert |
| `promotion_success` | trial survived |
| `promotion_death` | trial failed |
| `levy` | emergency levy triggered |
| `synthesis` | synthesis panic |
| `memorial` | relic enshrined |
| `ecg_blackout` | blackout-trial ECG cue |

Placeholders: only `{hero}` and `{count}` are allowed in onboarding bodies and alert lines; any
other `{...}` token fails validation.

---

## Cross-file invariants

| Invariant | Checked by |
| --- | --- |
| Skills: recipe requirements resolve to base skills or **earlier** recipes, levels fit caps, recipes ↔ fused/achievement skills 1:1 | `skills.json` checks |
| Floors 1–20: enemy/boss templates exist in `monsters{}`, boss floors 3/5/10/15/20, F1/F2 Annihilation | `floors_1_20.json` checks |
| Floor drops use citadel material ids, chance in (0,1] | `floors_1_20.json`, `zones_21_100.json` |
| Zones: floor enemies come from declared templates + the zone's trash/elite/boss roster; boss/elite cadence | `zones_21_100.json` checks |
| Floors 1–100 covered exactly once across `floors_1_20.json` + `zones_21_100.json` | `floors_1_100` check (only when `zones_21_100.json` exists) |
| Codex `engraving_decipher` references every engraving id/name in `engravings.json` | `codex_entries.json` check (only when both files exist) |
| Gift contract ids/costs/currency/loyalty/stress/personality kept; 2 originals added | `gifts.json` check |
| Injuries: canonical six names first in order, `hp_penalty: 14`, 2 originals | `injuries.json` check |
| Rivals: 24 × `R01`..`R24`, doctrine/emblem references resolve | `rival_masters.json` check |
| Catastrophes: six exact names, `stress_resist_bonus: 0.15`, magics/pigments/factions counts | `catastrophes.json` check |

## Notes / deviations

- **Material id alias:** the SWARM_PACK T1 brief lists `attribute_stone`, the current
  `zones_21_100.json` drops use `attribute_stone`, and `CitadelState.MATERIAL_KEYS` plus the
  authored `floors_1_20.json` use `lower_attribute_stone`. The validator accepts both so data
  written to either spelling passes; code that consumes drop items must map both. New content
  should prefer `lower_attribute_stone` to match `CitadelState`, unless the lead standardises on
  one name across both floors files.
- **Codex total count:** the T3 brief says "44 original entries" while also requiring one
  `engraving_decipher` per engraving (12 today). The validator enforces the per-category counts
  and `total ≥ 44` rather than a hard 44.
- **Reward scaling and stat curves** for floors 21–100 are design targets in the T1 brief, not
  numeric validator gates; the validator checks structure, cadence, references and item ids.
