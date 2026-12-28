class_name CombatSimulator
extends RefCounted
## Deterministic fixed-timestep raid simulator (FIXED_DT = 1/30 s).
##
## - Slicing real_dt differently never changes the outcome: state only advances
##   in whole fixed steps and every random draw comes from a freshly derived
##   per-(step, unit) stream:
##       SeedManager.get_stream_for(derive_key("CBT", floor), "CBT_STEP", step_index * 64 + unit_index)
## - Tactical Slow-Mo (0.25x) drains Command Energy in real time (8 CE/s) while
##   every simulated timer (cooldowns, stress, rally, portal) advances in sim time.
## - Derived psychological states are recomputed at runtime from the five
##   canonical attributes (stress / composure / loyalty / sanity + bonds):
##       [Panicked]         stress > 78 and composure < 42
##       [Distrusts Master] loyalty < 32 and composure > 58
##       [Protecting Ally]  bonded ally below 30% HP and the target is farther from them
## - Actions, consequences and the debrief are documented in docs/CONTRACTS.md.

const FIXED_DT: float = 1.0 / 30.0
const ARENA_SIZE: Vector2 = Vector2(32.0, 18.0)
const ARENA_MARGIN: float = 0.5
const MAX_FRAME_DT: float = 0.1
const MAX_STEPS_PER_CALL: int = 8
const RNG_STRIDE: int = 64
const LOG_CAP: int = 140
const TIMELINE_CAP: int = 260

# --- Key positions (arena metres; origin top-left, x -> right, y -> down/forward)
const PORTAL_POS: Vector2 = Vector2(2.5, 9.0)
const GATE_POS: Vector2 = Vector2(3.0, 9.0)
const CART_START: Vector2 = Vector2(4.0, 9.0)
const CART_GOAL: Vector2 = Vector2(28.0, 9.0)
const CART_ARRIVE_X: float = 27.5
const CART_SPEED: float = 0.6
const INFILTRATION_GOAL: Vector2 = Vector2(29.5, 9.0)
const INFILTRATION_REACH_X: float = 28.5
const GATE_HP_BASE: float = 520.0
const GATE_HP_PER_FLOOR: float = 40.0
const GATE_DEFENSE: float = 6.0
const CART_HP_BASE: float = 260.0
const CART_HP_PER_FLOOR: float = 20.0
const CART_DEFENSE: float = 3.0

# --- Hero combat stat mapping
const HERO_HP_BASE: float = 48.0
const HERO_HP_PER_STAMINA: float = 3.2
const HERO_HP_PER_STAR: float = 12.0
const HERO_HP_PER_INJURY: float = 14.0
const HERO_MIN_HP: float = 20.0
const HERO_DEF_PER_STAMINA: float = 0.6
const HERO_DEF_PER_STAR: float = 1.5
const HERO_SPEED_BASE: float = 2.6
const HERO_SPEED_PER_DEX: float = 0.06
const HERO_SPEED_PER_STAR: float = 0.05
const ATK_MELEE: float = 1.35
const ATK_RANGED: float = 1.30
const ATK_MAGIC: float = 1.45
const ATK_SUPPORT: float = 0.65
const RANGE_MELEE: float = 1.6
const RANGE_RANGED: float = 6.5
const RANGE_MAGIC: float = 5.5
const RANGE_SUPPORT: float = 4.0
const INTERVAL_MELEE: float = 1.25
const INTERVAL_RANGED: float = 1.5
const INTERVAL_MAGIC: float = 1.65
const INTERVAL_SUPPORT: float = 1.55
const DEFENSE_FACTOR: float = 0.5
const STRIKE_VARIANCE: float = 0.15
const KITE_DESIRED_RATIO: float = 0.6
const KITE_BACKOFF_RATIO: float = 0.8
const RANGED_APPROACH_RATIO: float = 0.92
const MELEE_APPROACH_RATIO: float = 0.8
const ORDER_ARRIVE_EPS: float = 0.5
const FLEE_SPEED_MULT: float = 1.1
const INFILTRATION_SPEED_MULT: float = 1.0
const EVAC_SPEED_MULT: float = 1.25
const IMPROVISED_ATTACK_MULT: float = 0.6
const IMPROVISED_STRESS_PER_ATTACK: float = 2.0
const IMPROVISED_ENEMY_ATTACK_MULT: float = 1.0

# --- Psychology / pacing tuning
const THREAT_RANGE_M: float = 6.0
const LOW_HP_FRAC: float = 0.35
const LOW_HP_STRESS_PER_SEC: float = 3.0
const LOW_HP_SPIKE_STRESS: float = 6.0
const HEAVY_BLOW_FRAC: float = 0.12
const HIT_STRESS: float = 1.0
const HEAVY_BLOW_STRESS: float = 4.0
const HIT_MEMORY_SEC: float = 1.2
const TERROR_STRESS: float = 90.0
const TERROR_COMPOSURE_PER_SEC: float = 2.5
const CALM_STRESS_PER_SEC: float = 2.5
const CALM_COMPOSURE_PER_SEC: float = 0.8
const CALM_SANITY_PER_SEC: float = 0.25
const CALM_STRESS_FLOOR: float = 70.0
const CALM_FLOOR_THRESHOLD: float = 50.0
const PANIC_STRESS: float = 78.0
const PANIC_COMPOSURE: float = 42.0
const DISTRUST_LOYALTY: float = 32.0
const DISTRUST_COMPOSURE: float = 58.0
const PROTECT_ALLY_HP_FRAC: float = 0.3
const RALLY_STRESS_PER_SEC: float = 30.0
const RALLY_COMPOSURE_PER_SEC: float = 1.5
const RALLY_SANITY_PER_SEC: float = 0.6
const RALLY_INSTANT_STRESS_RELIEF: float = 20.0
const RALLY_DEFENSE_MULT: float = 1.15
const RALLY_DEFENSE_FLAT: float = 0.87
const EVAC_RADIUS_M: float = 4.0
const ALLY_DEATH_STRESS: float = 8.0
const ALLY_DEATH_SANITY: float = 3.0
const ALLY_DEATH_COMPOSURE: float = 5.0
const BONDED_DEATH_STRESS: float = 20.0
const BONDED_DEATH_SANITY: float = 10.0
const BONDED_DEATH_COMPOSURE: float = 10.0
const CLEAVE_RADIUS_M: float = 2.6
const CLEAVE_FRACTION: float = 0.55
const CLEAVE_STRESS: float = 2.0
const POISON_DURATION: float = 4.0
const POISON_DPS: float = 2.5

# --- Consequences
const VICTORY_STRESS: float = 6.0
const EXTRACT_STRESS: float = 8.0
const DEFEAT_STRESS: float = 16.0
const DURABILITY_LOSS_BASE: float = 8.0
const DURABILITY_LOSS_PER_FLOOR: float = 4.0
const INJURY_MODERATE_HP: float = 0.70
const INJURY_HEAVY_HP: float = 0.35
const INJURY_LIGHT_CHANCE: float = 0.30
const INJURY_MAX: int = 3
const INJURY_LIGHT_STRESS: float = 10.0
const INJURY_HEAVY_STRESS: float = 18.0
const ENGRAVE_NEAR_DEATH_HP: float = 0.20
const GARRISON_PATROL_FACTOR: float = 0.5
const EXTRACT_GOLD_FACTOR: float = 0.5
const EXTRACT_XP_FACTOR: float = 0.6
const DEFEAT_GOLD_FACTOR: float = 0.35
const DEFEAT_XP_FACTOR: float = 0.25
const NIGHT_MARKET_GOLD_MULT: float = 1.10
const INJURY_POOL: Array[String] = ["Fractured Rib", "Maimed Sword-Arm", "Mana Burn", "Concussion", "Deep Laceration", "Sprained Knee"]

# --- Public state (read by UI and tests)
var active: bool = false
var status: String = "idle"
var blueprint: FloorBlueprint = null
var floor_number: int = 0
var mission_mode: String = ""
var objective_text: String = ""
var time_elapsed: float = 0.0
var time_left: float = 0.0
var ce: float = InterferenceController.MAX_CE
var slow_mo: bool = false
var units: Array[Dictionary] = []
var log: Array[String] = []
var fusions: Array[String] = []
var rally: Dictionary = {}
var portal: Dictionary = {}
var interference: InterferenceController = InterferenceController.new()
var debrief: Dictionary = {}
var boss_name: String = ""
var kills: int = 0
var step_accumulator: float = 0.0

# --- Additional state (exposed for UI / save)
var floor_title: String = ""
var timeline: Array[Dictionary] = []
var step_index: int = 0
var boss_slain: bool = false

var _citadel: CitadelState = null
var _archive: MemorialArchive = null
var _hero_map: Dictionary = {}
var _rng_key: int = 0
var _emitted_fusions: Dictionary = {}


func _init() -> void:
	reset()


# ============================================================================
#  Battle setup
# ============================================================================

func start_battle(p_blueprint: FloorBlueprint, squad: Array[HeroData], citadel: CitadelState, archive: MemorialArchive, opts: Dictionary = {}) -> Dictionary:
	if p_blueprint == null:
		return {"ok": false, "reason": "No floor blueprint."}
	if citadel == null or archive == null:
		return {"ok": false, "reason": "Battle requires a citadel and a memorial archive."}
	if squad == null or squad.is_empty():
		return {"ok": false, "reason": "No one left who can deploy."}
	if active and status == "live":
		return {"ok": false, "reason": "An expedition is already live."}
	var living: Array[HeroData] = []
	for hero in squad:
		if hero != null and hero.alive:
			living.append(hero)
	if living.is_empty():
		return {"ok": false, "reason": "No one left who can deploy."}

	reset()
	_citadel = citadel
	_archive = archive
	blueprint = p_blueprint
	floor_number = p_blueprint.floor_number
	floor_title = p_blueprint.floor_title
	mission_mode = p_blueprint.mission_mode
	boss_name = str(p_blueprint.boss_definition.get("name", "")) if not p_blueprint.boss_definition.is_empty() else ""
	objective_text = _objective_text_for(p_blueprint)
	time_left = maxf(1.0, p_blueprint.time_limit_sec)
	interference.reset()
	interference.tactic_post_level = citadel.facility_level("tactical_post")
	ce = interference.ce
	slow_mo = false
	_rng_key = SeedManager.derive_key("CBT", floor_number)
	citadel.current_expedition_is_boss = p_blueprint.is_boss_floor or mission_mode == "Boss"

	# Heroes (index order == squad order; hero index is used for injury rolls).
	var broken_weapons: Array[String] = []
	for i in range(living.size()):
		var hero: HeroData = living[i]
		_hero_map[hero.hero_id] = hero
		var unit: Dictionary = _build_hero_unit(hero, i)
		units.append(unit)
		if hero.equipped_weapon_durability <= 0.0:
			broken_weapons.append(hero.hero_name)

	# Enemies expanded from grouped squad definitions.
	var enemy_defs: Array[Dictionary] = []
	for entry in p_blueprint.enemy_squad_definitions:
		var tid: String = str(entry.get("template", ""))
		var count: int = maxi(1, int(entry.get("count", 1)))
		for n in range(count):
			enemy_defs.append(MonsterFactory.build_enemy(tid, floor_number, citadel.difficulty, enemy_defs.size()))
	var non_boss_total: int = 0
	for def in enemy_defs:
		if not bool(def.get("is_boss", false)):
			non_boss_total += 1
	var non_boss_seen: int = 0
	for j in range(enemy_defs.size()):
		var def: Dictionary = enemy_defs[j]
		var is_boss_unit: bool = bool(def.get("is_boss", false))
		var pos: Vector2
		if is_boss_unit:
			pos = Vector2(25.6, 9.0)
		else:
			var spacing: float = 0.0
			if non_boss_total > 1:
				spacing = minf(2.6, 12.4 / float(non_boss_total - 1))
			var y: float = 9.0 + (float(non_boss_seen) - float(non_boss_total - 1) * 0.5) * spacing
			var x: float = 22.4 + float(non_boss_seen % 2) * 2.0
			pos = _clamp_to_arena(Vector2(x, y))
			non_boss_seen += 1
		if is_boss_unit and boss_name == "":
			boss_name = str(def.get("name", "Boss"))
		units.append(_build_enemy_unit(def, j, pos))

	# Objective structures.
	if mission_mode == "Siege":
		units.append(_build_structure_unit("gate", "Citadel Gate", GATE_POS, GATE_HP_BASE + GATE_HP_PER_FLOOR * float(floor_number), GATE_DEFENSE))
	elif mission_mode == "Escort":
		units.append(_build_structure_unit("cart", "Supply Cart", CART_START, CART_HP_BASE + CART_HP_PER_FLOOR * float(floor_number), CART_DEFENSE))

	status = "live"
	active = true
	time_elapsed = 0.0
	step_accumulator = 0.0
	step_index = 0
	kills = 0
	boss_slain = false
	_append_log("Floor %d — %s. %s" % [floor_number, floor_title, objective_text])
	if boss_name != "":
		_append_log("%s blocks the way." % boss_name)
	_add_timeline("Floor %d — %s (%s)." % [floor_number, floor_title, mission_mode], "info")
	for broken_name in broken_weapons:
		_append_log("%s's weapon is broken — fighting improvised at 60%% attack." % broken_name)
		_add_timeline("%s's weapon is broken; fighting improvised." % broken_name, "bad")
	EventBus.state_changed.emit()
	return {"ok": true, "reason": ""}


static func _objective_text_for(bp: FloorBlueprint) -> String:
	match bp.mission_mode:
		"Annihilation":
			return "Annihilation — slay every hostile."
		"Boss":
			var name_text: String = str(bp.boss_definition.get("name", "the boss")) if not bp.boss_definition.is_empty() else "the boss"
			return "Boss Subjugation — slay %s." % name_text
		"Siege":
			return "Siege Defense — keep the Citadel Gate standing."
		"Escort":
			return "Escort — bring the supply cart to the far gate."
		"Infiltration":
			return "Infiltration — get one hero to the far gate."
	return bp.mission_mode


func _apply_effects_to_unit(unit: Dictionary, effects: Dictionary) -> void:
	var arch: String = str(unit["archetype"])
	var mult: float = float(effects.get("damage_mult", 1.0))
	match arch:
		"melee", "support", "boss", "beast":
			mult *= float(effects.get("physical_damage_mult", 1.0))
		"ranged":
			mult *= float(effects.get("ranged_damage_mult", 1.0))
		"magic":
			mult *= float(effects.get("magic_damage_mult", 1.0))
	unit["dmg_mult"] = mult
	unit["taken_mult"] = float(effects.get("damage_taken_mult", 1.0))
	unit["stress_mult"] = float(effects.get("stress_gain_mult", 1.0))
	unit["armor_pierce"] = float(effects.get("armor_pierce", 0.0))
	unit["dragon_mult"] = float(effects.get("dragon_damage_mult", 1.0))
	unit["sanity_immune"] = float(effects.get("sanity_loss_immune", 0.0))
	unit["status_immune"] = float(effects.get("status_immune", 0.0)) >= 1.0
	var base_eva: float = float(unit.get("base_evasion", 0.0))
	unit["evasion"] = clampf(base_eva + float(effects.get("evasion", 0.0)), 0.0, 0.6)


func _build_hero_unit(hero: HeroData, index: int) -> Dictionary:
	var arch: String = hero.archetype
	if not ["melee", "ranged", "magic", "support"].has(arch):
		arch = "melee"
	var max_hp: float = maxf(HERO_MIN_HP, HERO_HP_BASE + hero.stamina * HERO_HP_PER_STAMINA + float(hero.star_rank) * HERO_HP_PER_STAR - float(hero.persistent_injuries.size()) * HERO_HP_PER_INJURY)
	var base_atk: float = 0.0
	var atk_range: float = RANGE_MELEE
	var interval: float = INTERVAL_MELEE
	match arch:
		"melee":
			base_atk = hero.strength * ATK_MELEE
			atk_range = RANGE_MELEE
			interval = INTERVAL_MELEE
		"ranged":
			base_atk = hero.dexterity * ATK_RANGED
			atk_range = RANGE_RANGED
			interval = INTERVAL_RANGED
		"magic":
			base_atk = hero.intelligence * ATK_MAGIC
			atk_range = RANGE_MAGIC
			interval = INTERVAL_MAGIC
		_:
			base_atk = (hero.strength + hero.intelligence) * ATK_SUPPORT
			atk_range = RANGE_SUPPORT
			interval = INTERVAL_SUPPORT
	var defense: float = hero.stamina * HERO_DEF_PER_STAMINA + float(hero.star_rank) * HERO_DEF_PER_STAR
	var speed: float = HERO_SPEED_BASE + hero.dexterity * HERO_SPEED_PER_DEX + float(maxi(0, hero.star_rank - 1)) * HERO_SPEED_PER_STAR
	var awake: bool = hero.awakened_engraving != ""
	var eng_id: String = hero.awakened_engraving if awake else hero.dormant_engraving
	var base_evasion: float = 0.0
	if awake:
		match eng_id:
			"golden_bloodline":
				max_hp *= 1.15
				base_atk *= 1.15
				defense *= 1.15
			"water_king":
				base_atk *= 1.12
			"wind_arrow":
				if arch == "ranged":
					base_atk *= 1.15
			"sage_tears":
				if arch == "magic":
					base_atk *= 1.20
			"ember_tongue":
				if arch == "magic":
					base_atk *= 1.20
			"iron_root":
				defense *= 1.12
			"night_market":
				base_evasion += 0.05
			"quiet_star":
				base_evasion += 0.08
			"glass_step":
				base_evasion += 0.06
	var start_pos: Vector2 = _clamp_to_arena(Vector2(4.6 + float(index % 2) * 1.1, 4.2 + float(index) * 2.4))
	var unit: Dictionary = {
		"id": "u-%s" % hero.hero_id,
		"name": hero.hero_name,
		"team": "hero",
		"hero_id": hero.hero_id,
		"hp": max_hp,
		"max_hp": max_hp,
		"attack": base_atk,
		"defense": defense,
		"speed": speed,
		"attack_range": atk_range,
		"attack_interval": interval,
		"pos": start_pos,
		"alive": true,
		"anim": "idle",
		"cooldown": float(index) * 0.12,
		"facing": 1,
		"stress": hero.stress,
		"loyalty": hero.loyalty,
		"composure": hero.composure,
		"sanity": hero.sanity,
		"star": hero.star_rank,
		"archetype": arch,
		"weapon": hero.equipped_weapon,
		"durability": hero.equipped_weapon_durability,
		"is_boss": false,
		"is_structure": false,
		"structure_kind": "",
		"status_tag": "",
		"refusal_tag": "",
		"has_order": false,
		"order_pos": start_pos,
		"flash": 0.0,
		"skill_counters": hero.skill_proficiencies.duplicate(),
		"engraving_awake": awake,
		"engraving_id": eng_id,
		"bonded_with": hero.bonded_with,
		"kills": 0,
		# --- extra unit fields (additive; documented in CONTRACTS/report)
		"base_composure": hero.composure,
		"hit_timer": 0.0,
		"low_hp_flag": false,
		"poison_t": 0.0,
		"panicked": false,
		"rally_buffed": false,
		"escaped": false,
		"dragon": false,
		"cleave": false,
		"poison": false,
		"skill_levels": hero.skill_levels.duplicate(),
		"acquired": hero.acquired_skills.duplicate(),
		"new_fusions": [],
		"base_evasion": base_evasion,
		"dmg_mult": 1.0,
		"taken_mult": 1.0,
		"stress_mult": 1.0,
		"armor_pierce": 0.0,
		"evasion": 0.0,
		"dragon_mult": 1.0,
		"sanity_immune": 0.0,
		"status_immune": false,
	}
	_apply_effects_to_unit(unit, SkillFusionGraph.effects_for(hero))
	unit["status_tag"] = "[Panicked]" if (float(unit["stress"]) > PANIC_STRESS and float(unit["composure"]) < PANIC_COMPOSURE) else ""
	return unit


func _build_enemy_unit(def: Dictionary, index: int, pos: Vector2) -> Dictionary:
	var is_boss_unit: bool = bool(def.get("is_boss", false))
	var atk_range: float = float(def.get("attack_range", 1.5))
	var arch: String = "boss" if is_boss_unit else ("ranged" if atk_range >= 5.0 else "beast")
	var max_hp: float = maxf(1.0, float(def.get("max_hp", 50.0)))
	var unit: Dictionary = {
		"id": "e-%d" % index,
		"name": str(def.get("name", "Enemy")),
		"team": "enemy",
		"hero_id": "",
		"hp": max_hp,
		"max_hp": max_hp,
		"attack": float(def.get("attack", 8.0)),
		"defense": float(def.get("defense", 2.0)),
		"speed": float(def.get("speed", 2.0)),
		"attack_range": atk_range,
		"attack_interval": maxf(0.4, float(def.get("attack_interval", 1.5))),
		"pos": pos,
		"alive": true,
		"anim": "idle",
		"cooldown": 0.25 + float(index) * 0.1,
		"facing": -1,
		"stress": 0.0,
		"loyalty": 100.0,
		"composure": 50.0,
		"sanity": 100.0,
		"star": int(def.get("star", 1)),
		"archetype": arch,
		"weapon": "War Cleaver" if is_boss_unit else str(def.get("kind", "Scrap")),
		"durability": 100.0,
		"is_boss": is_boss_unit,
		"is_structure": false,
		"structure_kind": "",
		"status_tag": "",
		"refusal_tag": "",
		"has_order": false,
		"order_pos": pos,
		"flash": 0.0,
		"skill_counters": {},
		"engraving_awake": false,
		"engraving_id": "",
		"bonded_with": "",
		"kills": 0,
		# extra
		"base_composure": 50.0,
		"hit_timer": 0.0,
		"low_hp_flag": false,
		"poison_t": 0.0,
		"panicked": false,
		"rally_buffed": false,
		"escaped": false,
		"dragon": bool(def.get("dragon", false)),
		"cleave": bool(def.get("cleave", false)),
		"poison": bool(def.get("poison", false)),
		"skill_levels": {},
		"acquired": [],
		"new_fusions": [],
		"base_evasion": 0.0,
		"dmg_mult": 1.0,
		"taken_mult": 1.0,
		"stress_mult": 1.0,
		"armor_pierce": 0.0,
		"evasion": 0.0,
		"dragon_mult": 1.0,
		"sanity_immune": 0.0,
		"status_immune": false,
		"template": str(def.get("template", "")),
	}
	return unit


func _build_structure_unit(kind: String, display_name: String, pos: Vector2, hp: float, defense: float) -> Dictionary:
	var speed: float = CART_SPEED if kind == "cart" else 0.0
	return {
		"id": kind,
		"name": display_name,
		"team": "hero",
		"hero_id": "",
		"hp": hp,
		"max_hp": hp,
		"attack": 0.0,
		"defense": defense,
		"speed": speed,
		"attack_range": 0.0,
		"attack_interval": 99.0,
		"pos": pos,
		"alive": true,
		"anim": "idle",
		"cooldown": 99.0,
		"facing": 1,
		"stress": 0.0,
		"loyalty": 100.0,
		"composure": 100.0,
		"sanity": 100.0,
		"star": 1,
		"archetype": "support",
		"weapon": kind,
		"durability": 100.0,
		"is_boss": false,
		"is_structure": true,
		"structure_kind": kind,
		"status_tag": "",
		"refusal_tag": "",
		"has_order": false,
		"order_pos": pos,
		"flash": 0.0,
		"skill_counters": {},
		"engraving_awake": false,
		"engraving_id": "",
		"bonded_with": "",
		"kills": 0,
		# extra
		"base_composure": 100.0,
		"hit_timer": 0.0,
		"low_hp_flag": false,
		"poison_t": 0.0,
		"panicked": false,
		"rally_buffed": false,
		"escaped": false,
		"dragon": false,
		"cleave": false,
		"poison": false,
		"skill_levels": {},
		"acquired": [],
		"new_fusions": [],
		"base_evasion": 0.0,
		"dmg_mult": 1.0,
		"taken_mult": 1.0,
		"stress_mult": 1.0,
		"armor_pierce": 0.0,
		"evasion": 0.0,
		"dragon_mult": 1.0,
		"sanity_immune": 0.0,
		"status_immune": false,
	}


# ============================================================================
#  Fixed-step simulation
# ============================================================================

func tick(real_dt: float) -> void:
	if not active or status != "live":
		return
	var dt: float = clampf(real_dt, 0.0, MAX_FRAME_DT)
	if dt <= 0.0:
		return
	interference.update_ce(dt)
	if interference.auto_disabled_last_update:
		_append_log("Command Energy spent. Time snaps back.")
		_add_timeline("Slow-mo collapses — Command Energy spent.", "info")
	ce = interference.ce
	slow_mo = interference.slow_mo
	step_accumulator += dt
	var steps: int = 0
	while step_accumulator + 1e-9 >= FIXED_DT and status == "live" and steps < MAX_STEPS_PER_CALL:
		step_accumulator = maxf(0.0, step_accumulator - FIXED_DT)
		_step(FIXED_DT)
		steps += 1
	if step_accumulator < 1e-9:
		step_accumulator = 0.0
	ce = interference.ce
	slow_mo = interference.slow_mo


func _step(dt: float) -> void:
	var sim: float = dt * (InterferenceController.SLOW_MO_TIMESCALE if interference.slow_mo else 1.0)
	time_elapsed += sim
	time_left = maxf(0.0, time_left - sim)
	if not rally.is_empty():
		rally["t"] = float(rally["t"]) - sim
		if float(rally["t"]) <= 0.0:
			rally = {}
	if not portal.is_empty():
		portal["t"] = float(portal["t"]) - sim
	var count: int = units.size()
	for unit_index in range(count):
		_process_unit(unit_index, sim)
	step_index += 1
	_evaluate_status()


func _process_unit(unit_index: int, sim: float) -> void:
	var unit: Dictionary = units[unit_index]
	unit["flash"] = maxf(0.0, float(unit["flash"]) - sim)
	if not bool(unit["alive"]) or float(unit["hp"]) <= 0.0:
		unit["anim"] = "death"
		return
	if bool(unit["is_structure"]):
		_process_structure(unit, sim)
		return
	if bool(unit.get("escaped", false)):
		unit["anim"] = "idle"
		return
	var is_hero: bool = str(unit["team"]) == "hero"
	unit["cooldown"] = float(unit["cooldown"]) - sim
	if is_hero:
		# lingering poison burns but never lands the killing blow by itself
		if float(unit.get("poison_t", 0.0)) > 0.0 and not bool(unit.get("status_immune", false)):
			unit["poison_t"] = maxf(0.0, float(unit["poison_t"]) - sim)
			unit["hp"] = maxf(1.0, float(unit["hp"]) - POISON_DPS * sim)
		_process_hero(unit_index, unit, sim)
	else:
		_process_enemy(unit_index, unit, sim)


func _process_structure(unit: Dictionary, sim: float) -> void:
	if not bool(unit["alive"]) or float(unit["hp"]) <= 0.0:
		unit["anim"] = "death"
		return
	if str(unit["structure_kind"]) == "cart":
		var pos: Vector2 = unit["pos"] as Vector2
		if pos.x < CART_GOAL.x:
			pos.x = minf(CART_GOAL.x, pos.x + CART_SPEED * sim)
			pos.y = CART_GOAL.y
			unit["pos"] = pos
			unit["anim"] = "walk"
		else:
			unit["anim"] = "idle"
	else:
		unit["anim"] = "idle"


func _process_hero(unit_index: int, unit: Dictionary, sim: float) -> void:
	unit["hit_timer"] = maxf(0.0, float(unit.get("hit_timer", 0.0)) - sim)
	# --- rally aura ---------------------------------------------------------
	var rally_active: bool = false
	if not rally.is_empty():
		var rpos: Vector2 = rally["pos"] as Vector2
		if _dist(unit["pos"] as Vector2, rpos) <= InterferenceController.RALLY_RADIUS_M:
			rally_active = true
	_process_hero_psychology(unit, sim, rally_active)
	var panicked: bool = bool(unit.get("panicked", false))

	# --- emergency evacuation overrides everything ---------------------------
	if not portal.is_empty():
		var portal_pos: Vector2 = portal["pos"] as Vector2
		if _dist(unit["pos"] as Vector2, portal_pos) <= EVAC_RADIUS_M:
			unit["escaped"] = true
			unit["has_order"] = false
			unit["anim"] = "idle"
			_append_log("%s reaches the portal." % unit["name"])
			_add_timeline("%s escapes through the portal." % unit["name"], "good")
			return
		_move_toward(unit, portal_pos, sim, EVAC_SPEED_MULT)
		return

	# --- panic: flee the nearest foe -----------------------------------------
	if panicked and not rally_active:
		var flee_foe: Dictionary = _nearest_foe(unit, false)
		var upos_p: Vector2 = unit["pos"] as Vector2
		if not flee_foe.is_empty():
			var fpos_p: Vector2 = flee_foe["pos"] as Vector2
			var away: Vector2 = upos_p - fpos_p
			if away.length() < 0.01:
				away = Vector2(-1.0, 0.0)
			_move_toward(unit, _clamp_to_arena(upos_p + away.normalized() * 3.0), sim, FLEE_SPEED_MULT)
		else:
			_move_toward(unit, _clamp_to_arena(Vector2(0.8, upos_p.y)), sim, 1.0)
		return

	# --- commanded movement ---------------------------------------------------
	if bool(unit["has_order"]):
		var opos: Vector2 = unit["order_pos"] as Vector2
		if _dist(unit["pos"] as Vector2, opos) <= ORDER_ARRIVE_EPS:
			unit["has_order"] = false
		else:
			_move_toward(unit, opos, sim, 1.0)
			return

	# --- autonomous behaviour -------------------------------------------------
	unit["anim"] = "idle"
	var foe: Dictionary = _nearest_foe(unit, false)
	if foe.is_empty():
		return
	var upos: Vector2 = unit["pos"] as Vector2
	var fpos: Vector2 = foe["pos"] as Vector2
	var gap: float = _dist(upos, fpos)
	var ranged: bool = str(unit["archetype"]) == "ranged" or str(unit["archetype"]) == "magic"
	var moved: bool = false
	# Infiltration: push toward the far gate, but stop to fight once a hostile is in reach.
	var infil_advancing: bool = mission_mode == "Infiltration" and gap > float(unit["attack_range"]) and upos.x < INFILTRATION_REACH_X
	if infil_advancing:
		var goal: Vector2 = Vector2(INFILTRATION_GOAL.x, clampf(upos.y + (9.0 - upos.y) * 0.04, 2.0, 16.0))
		moved = _move_toward(unit, goal, sim, INFILTRATION_SPEED_MULT)
		if not moved:
			unit["anim"] = "idle"
	elif ranged:
		var desired: float = float(unit["attack_range"]) * KITE_DESIRED_RATIO
		if gap < desired * KITE_BACKOFF_RATIO:
			var away_r: Vector2 = upos - fpos
			if away_r.length() < 0.01:
				away_r = Vector2(-1.0, 0.0)
			moved = _move_toward(unit, _clamp_to_arena(upos + away_r.normalized() * 2.0), sim, 1.0)
			if not moved:
				unit["anim"] = "idle"
		elif gap > float(unit["attack_range"]) * RANGED_APPROACH_RATIO:
			moved = _move_toward(unit, fpos, sim, 1.0)
		else:
			unit["anim"] = "idle"
	else:
		if gap > float(unit["attack_range"]) * MELEE_APPROACH_RATIO:
			moved = _move_toward(unit, fpos, sim, 1.0)
		else:
			unit["anim"] = "idle"

	if float(unit["cooldown"]) > 0.0 or float(unit["attack"]) <= 0.0:
		return
	var target: Dictionary = _nearest_foe_in_range(unit, float(unit["attack_range"]))
	if target.is_empty():
		return
	_perform_attack(unit_index, unit, target, moved)


func _process_hero_psychology(unit: Dictionary, sim: float, rally_active: bool) -> void:
	var base_comp: float = float(unit.get("base_composure", unit["composure"]))
	if rally_active:
		unit["rally_buffed"] = true
		unit["stress"] = clampf(float(unit["stress"]) - RALLY_STRESS_PER_SEC * sim, 0.0, 100.0)
		if float(unit["composure"]) < base_comp:
			unit["composure"] = minf(base_comp, float(unit["composure"]) + RALLY_COMPOSURE_PER_SEC * sim * 4.0)
		if float(unit["sanity"]) < 100.0:
			unit["sanity"] = minf(100.0, float(unit["sanity"]) + RALLY_SANITY_PER_SEC * sim)
		unit["refusal_tag"] = ""
	else:
		unit["rally_buffed"] = false
		var hp_frac: float = float(unit["hp"]) / maxf(1.0, float(unit["max_hp"]))
		var foe: Dictionary = _nearest_foe(unit, false)
		var threatened: bool = float(unit.get("hit_timer", 0.0)) > 0.0 or (not foe.is_empty() and _dist(unit["pos"] as Vector2, foe["pos"] as Vector2) <= THREAT_RANGE_M)
		if hp_frac < LOW_HP_FRAC and threatened:
			_gain_stress(unit, LOW_HP_STRESS_PER_SEC * sim)
			if not bool(unit.get("low_hp_flag", false)):
				unit["low_hp_flag"] = true
				_gain_stress(unit, LOW_HP_SPIKE_STRESS)
		if float(unit["stress"]) > TERROR_STRESS:
			unit["composure"] = clampf(float(unit["composure"]) - TERROR_COMPOSURE_PER_SEC * sim, 0.0, 100.0)
		if not threatened or (float(unit.get("hit_timer", 0.0)) <= 0.0 and hp_frac >= LOW_HP_FRAC):
			unit["stress"] = clampf(float(unit["stress"]) - CALM_STRESS_PER_SEC * sim, 0.0, 100.0)
		if float(unit["stress"]) < CALM_STRESS_FLOOR:
			if float(unit["composure"]) < base_comp:
				unit["composure"] = minf(base_comp, float(unit["composure"]) + CALM_COMPOSURE_PER_SEC * sim)
			if float(unit["sanity"]) >= 40.0 and float(unit["sanity"]) < 100.0:
				unit["sanity"] = minf(100.0, float(unit["sanity"]) + CALM_SANITY_PER_SEC * sim)
		if float(unit["stress"]) < CALM_FLOOR_THRESHOLD:
			unit["stress"] = clampf(float(unit["stress"]) - 0.5 * sim, 0.0, 100.0)
	# Derived at runtime: never stored as a raw meter.
	var panicked: bool = float(unit["stress"]) > PANIC_STRESS and float(unit["composure"]) < PANIC_COMPOSURE
	unit["panicked"] = panicked
	if panicked:
		unit["refusal_tag"] = "[Panicked]"
	elif str(unit["refusal_tag"]) == "[Panicked]":
		unit["refusal_tag"] = ""
	unit["status_tag"] = "[Panicked]" if panicked else str(unit["refusal_tag"])


func _process_enemy(unit_index: int, unit: Dictionary, sim: float) -> void:
	unit["anim"] = "idle"
	var target: Dictionary = _enemy_pick_target(unit)
	if target.is_empty():
		return
	var upos: Vector2 = unit["pos"] as Vector2
	var tpos: Vector2 = target["pos"] as Vector2
	var gap: float = _dist(upos, tpos)
	if gap > float(unit["attack_range"]) * 0.85:
		# ranged enemies stop at ~90% of their range; melee close to contact
		var stop_ratio: float = 0.9 if str(unit["archetype"]) == "ranged" else 0.8
		if gap > float(unit["attack_range"]) * stop_ratio:
			_move_toward(unit, tpos, sim, 1.0)
			gap = _dist(unit["pos"] as Vector2, tpos)
	if gap > float(unit["attack_range"]) + 0.02 or float(unit["cooldown"]) > 0.0 or float(unit["attack"]) <= 0.0:
		if str(unit["anim"]) == "":
			unit["anim"] = "idle"
		return
	_perform_attack(unit_index, unit, target, false)


func _perform_attack(attacker_index: int, attacker: Dictionary, target: Dictionary, moved: bool) -> void:
	var rng: DeterministicStream = SeedManager.get_stream_for(_rng_key, "CBT_STEP", step_index * 64 + attacker_index)
	var variance: float = 1.0 - STRIKE_VARIANCE + rng.next_float() * STRIKE_VARIANCE * 2.0
	attacker["cooldown"] = float(attacker["attack_interval"])
	var apos: Vector2 = attacker["pos"] as Vector2
	var tpos: Vector2 = target["pos"] as Vector2
	if absf(tpos.x - apos.x) > 0.01:
		attacker["facing"] = 1 if tpos.x > apos.x else -1
	var arch: String = str(attacker["archetype"])
	attacker["anim"] = "weapon_swing" if (arch == "melee" or arch == "beast" or arch == "boss" or arch == "support") else "attack"
	var hero_attacker: bool = str(attacker["team"]) == "hero"

	# Evasion: flat miss chance (fused Phantom Step, awake engravings).
	if not bool(target["is_structure"]) and float(target.get("evasion", 0.0)) > 0.0:
		if rng.next_float() < float(target["evasion"]):
			target["anim"] = "block"
			_append_log("%s slips past %s's blow." % [target["name"], attacker["name"]])
			if hero_attacker:
				_hero_attack_counters(attacker, target, 0.0, moved, false)
			if str(target["team"]) == "hero" and not bool(target["is_structure"]):
				_bump_counter(target, "block_count", 1)
				_live_skill_check(target)
			return

	var raw: float = float(attacker["attack"]) * variance * _attack_mult(attacker, target)
	var defense_mult: float = RALLY_DEFENSE_MULT if bool(target.get("rally_buffed", false)) else 1.0
	var def_eff: float = float(target["defense"]) * defense_mult * DEFENSE_FACTOR * (1.0 - float(attacker.get("armor_pierce", 0.0)))
	var damage: float = maxf(1.0, raw - def_eff)
	damage = maxf(1.0, damage * _taken_mult(target))
	target["hp"] = maxf(0.0, float(target["hp"]) - damage)
	target["flash"] = 0.16
	if float(target["hp"]) <= 0.0:
		target["anim"] = "death"
	else:
		target["anim"] = "hit"

	if hero_attacker:
		_hero_attack_counters(attacker, target, damage, moved, true)

	# Target reactions.
	if str(target["team"]) == "hero" and not bool(target["is_structure"]) and float(target["hp"]) > 0.0:
		_on_hero_struck(target, damage)
		if bool(attacker.get("poison", false)) and not bool(target.get("status_immune", false)):
			target["poison_t"] = POISON_DURATION

	# Death of the primary target.
	if float(target["hp"]) <= 0.0:
		_handle_death(target, attacker)
	# Boss cleave splashes up to two more nearby heroes (never on a dead boss swing).
	if bool(attacker.get("cleave", false)) and float(attacker["hp"]) > 0.0:
		_cleave(attacker, target, damage)


func _cleave(attacker: Dictionary, primary: Dictionary, damage: float) -> void:
	var ppos: Vector2 = primary["pos"] as Vector2
	var hits: int = 0
	for other in units:
		if hits >= 2:
			break
		if other == primary or other == attacker:
			continue
		if str(other["team"]) != "hero" or bool(other["is_structure"]):
			continue
		if not bool(other["alive"]) or float(other["hp"]) <= 0.0 or bool(other.get("escaped", false)):
			continue
		if _dist(other["pos"] as Vector2, ppos) > CLEAVE_RADIUS_M:
			continue
		var splash: float = maxf(1.0, damage * CLEAVE_FRACTION - float(other["defense"]) * DEFENSE_FACTOR * (RALLY_DEFENSE_MULT if bool(other.get("rally_buffed", false)) else 1.0) * 0.5)
		other["hp"] = maxf(0.0, float(other["hp"]) - splash)
		other["flash"] = 0.16
		hits += 1
		if float(other["hp"]) <= 0.0:
			other["anim"] = "death"
			_handle_death(other, attacker)
		else:
			other["anim"] = "hit"
			_on_hero_struck(other, splash)
			_gain_stress(other, CLEAVE_STRESS)


func _hero_attack_counters(attacker: Dictionary, target: Dictionary, _damage: float, moved: bool, landed: bool) -> void:
	var arch: String = str(attacker["archetype"])
	match arch:
		"melee", "support":
			_bump_counter(attacker, "sword_exp", 1)
			_bump_counter(attacker, "shield_exp", 1)
		"ranged":
			_bump_counter(attacker, "bow_exp", 1)
			_bump_counter(attacker, "breath_exp", 1)
			if moved:
				_bump_counter(attacker, "moving_shots", 1)
		"magic":
			_bump_counter(attacker, "fire_exp", 1)
			_bump_counter(attacker, "mana_exp", 1)
			if landed and float(attacker["hp"]) / maxf(1.0, float(attacker["max_hp"])) > 0.9:
				_bump_counter(attacker, "mana_overflow_casts", 1)
	if float(attacker.get("durability", 100.0)) <= 0.0:
		_gain_stress(attacker, IMPROVISED_STRESS_PER_ATTACK)
	if landed and bool(target.get("is_boss", false)):
		_bump_counter(attacker, "boss_blows", 1)
	_live_skill_check(attacker)


func _attack_mult(attacker: Dictionary, target: Dictionary) -> float:
	var mult: float = float(attacker.get("dmg_mult", 1.0))
	if float(attacker.get("durability", 100.0)) <= 0.0:
		mult *= IMPROVISED_ATTACK_MULT
	if bool(attacker.get("engraving_awake", false)):
		match str(attacker.get("engraving_id", "")):
			"furnace_heart":
				if float(attacker["hp"]) < float(attacker["max_hp"]) * 0.5:
					mult *= 1.25
			"glass_oath":
				if str(attacker.get("refusal_tag", "")) != "":
					mult *= 1.30
			"quiet_star":
				if float(attacker["stress"]) < 30.0:
					mult *= 1.15
	if bool(target.get("dragon", false)):
		mult *= float(attacker.get("dragon_mult", 1.0))
	return mult


func _taken_mult(target: Dictionary) -> float:
	var mult: float = float(target.get("taken_mult", 1.0))
	if bool(target.get("engraving_awake", false)) and str(target.get("engraving_id", "")) == "furnace_heart":
		if float(target["hp"]) < float(target["max_hp"]) * 0.4:
			mult *= 0.85
	return mult


func _on_hero_struck(hero_unit: Dictionary, damage: float) -> void:
	hero_unit["hit_timer"] = HIT_MEMORY_SEC
	var frac: float = damage / maxf(1.0, float(hero_unit["max_hp"]))
	_gain_stress(hero_unit, HIT_STRESS + (HEAVY_BLOW_STRESS if frac >= HEAVY_BLOW_FRAC else 0.0))
	_bump_counter(hero_unit, "pain_count", 1)
	_bump_counter(hero_unit, "block_count", 1)


func _handle_death(target: Dictionary, attacker: Dictionary) -> void:
	target["hp"] = 0.0
	target["alive"] = false
	target["anim"] = "death"
	target["cooldown"] = 0.0
	var t_name: String = str(target["name"])
	var a_name: String = str(attacker.get("name", "the frontier"))
	if str(target["team"]) == "enemy":
		kills += 1
		attacker["kills"] = int(attacker.get("kills", 0)) + 1
		_append_log("%s drops %s." % [a_name, t_name])
		_add_timeline("%s cuts down %s." % [a_name, t_name], "good")
		if bool(target.get("is_boss", false)):
			boss_slain = true
			_append_log("%s is slain!" % t_name)
			_add_timeline("%s slain." % t_name, "good")
		if str(attacker["team"]) == "hero" and not bool(attacker["is_structure"]) and float(attacker.get("durability", 100.0)) <= 0.0 and bool(target.get("dragon", false)):
			_bump_counter(attacker, "barehanded_dragon_kills", 1)
			_live_skill_check(attacker)
	elif str(target["team"]) == "hero" and not bool(target["is_structure"]):
		_append_log("%s falls." % t_name)
		_add_timeline("%s falls to %s." % [t_name, a_name], "bad")
		_on_hero_down(target)


func _on_hero_down(fallen: Dictionary) -> void:
	var fallen_hero_id: String = str(fallen.get("hero_id", ""))
	for other in units:
		if str(other["team"]) != "hero" or bool(other["is_structure"]):
			continue
		if other == fallen or not bool(other["alive"]) or float(other["hp"]) <= 0.0 or bool(other.get("escaped", false)):
			continue
		var bonded: bool = fallen_hero_id != "" and str(other.get("bonded_with", "")) == fallen_hero_id
		if bonded:
			_gain_stress(other, BONDED_DEATH_STRESS)
			_lose_sanity(other, BONDED_DEATH_SANITY)
			other["composure"] = clampf(float(other["composure"]) - BONDED_DEATH_COMPOSURE, 0.0, 100.0)
			_append_log("%s sees %s fall and reels." % [other["name"], fallen["name"]])
			_add_timeline("%s reels as %s falls." % [other["name"], fallen["name"]], "bad")
		else:
			_gain_stress(other, ALLY_DEATH_STRESS)
			_lose_sanity(other, ALLY_DEATH_SANITY)
			other["composure"] = clampf(float(other["composure"]) - ALLY_DEATH_COMPOSURE, 0.0, 100.0)


func _gain_stress(unit: Dictionary, amount: float) -> void:
	if str(unit["team"]) != "hero" or bool(unit["is_structure"]) or amount <= 0.0:
		return
	if bool(unit.get("escaped", false)):
		return
	var scaled: float = amount * float(unit.get("stress_mult", 1.0))
	unit["stress"] = clampf(float(unit["stress"]) + scaled, 0.0, 100.0)


func _lose_sanity(unit: Dictionary, amount: float) -> void:
	if str(unit["team"]) != "hero" or bool(unit["is_structure"]) or amount <= 0.0:
		return
	if float(unit.get("sanity_immune", 0.0)) >= 1.0:
		return
	unit["sanity"] = clampf(float(unit["sanity"]) - amount, 0.0, 100.0)


func _bump_counter(unit: Dictionary, counter: String, amount: int) -> void:
	var counters: Dictionary = unit["skill_counters"]
	counters[counter] = int(counters.get(counter, 0)) + amount


func _live_skill_check(unit: Dictionary) -> void:
	var levels: Dictionary = unit["skill_levels"]
	var acquired: Array = unit["acquired"]
	var counters: Dictionary = unit["skill_counters"]
	SkillFusionGraph.sync_counters(counters, levels)
	var gained: Array[String] = SkillFusionGraph.check_fusions_dict(levels, acquired, counters)
	if gained.is_empty():
		return
	_apply_effects_to_unit(unit, SkillFusionGraph.effects_from(levels, acquired))
	for fused_name in gained:
		_announce_fusion(unit, fused_name)


func _announce_fusion(unit: Dictionary, fused_name: String) -> void:
	if not fusions.has(fused_name):
		fusions.append(fused_name)
	if not (unit["new_fusions"] as Array).has(fused_name):
		(unit["new_fusions"] as Array).append(fused_name)
	var hero_id: String = str(unit.get("hero_id", ""))
	if not _emitted_fusions.has(fused_name):
		_emitted_fusions[fused_name] = {}
	if hero_id != "" and not (_emitted_fusions[fused_name] as Dictionary).has(hero_id):
		(_emitted_fusions[fused_name] as Dictionary)[hero_id] = true
		var hero: HeroData = _hero_map.get(hero_id) as HeroData
		if hero != null:
			EventBus.skill_fused.emit(hero, fused_name)
	_append_log("%s awakens %s." % [unit["name"], fused_name])
	_add_timeline("%s crosses a hidden threshold — %s awakened." % [unit["name"], fused_name], "violet")


func _refresh_unit_skills_from_hero(unit: Dictionary, hero: HeroData) -> void:
	var levels: Dictionary = unit["skill_levels"]
	for key in hero.skill_levels.keys():
		var sid: String = str(key)
		if int(hero.skill_levels[key]) > int(levels.get(sid, 0)):
			levels[sid] = int(hero.skill_levels[key])
	var acquired: Array = unit["acquired"]
	for sid in hero.acquired_skills:
		if not acquired.has(sid):
			acquired.append(sid)
	_apply_effects_to_unit(unit, SkillFusionGraph.effects_from(levels, acquired))


# --- Targeting / movement helpers -------------------------------------------

func _dist(a: Vector2, b: Vector2) -> float:
	return a.distance_to(b)


func _clamp_to_arena(pos: Vector2) -> Vector2:
	return Vector2(clampf(pos.x, ARENA_MARGIN, ARENA_SIZE.x - ARENA_MARGIN), clampf(pos.y, ARENA_MARGIN, ARENA_SIZE.y - ARENA_MARGIN))


func _move_toward(unit: Dictionary, target: Vector2, sim: float, speed_mult: float) -> bool:
	var pos: Vector2 = unit["pos"] as Vector2
	var delta: Vector2 = target - pos
	var d: float = delta.length()
	if d <= 0.0001:
		return false
	var step: float = float(unit["speed"]) * speed_mult * sim
	var next_pos: Vector2
	if step >= d:
		next_pos = target
	else:
		next_pos = pos + (delta / d) * step
	next_pos = _clamp_to_arena(next_pos)
	var moved: bool = _dist(next_pos, pos) > 0.00001
	unit["pos"] = next_pos
	if absf(delta.x) > 0.001:
		unit["facing"] = 1 if delta.x > 0.0 else -1
	if moved and str(unit["anim"]) != "death":
		unit["anim"] = "walk"
	return moved


func _nearest_foe(unit: Dictionary, include_structures: bool) -> Dictionary:
	var team: String = str(unit["team"])
	var upos: Vector2 = unit["pos"] as Vector2
	var best: Dictionary = {}
	var best_d: float = INF
	for other in units:
		if other == unit or str(other["team"]) == team:
			continue
		if not bool(other["alive"]) or float(other["hp"]) <= 0.0:
			continue
		if bool(other["is_structure"]) and not include_structures:
			continue
		if bool(other.get("escaped", false)):
			continue
		var d: float = _dist(upos, other["pos"] as Vector2)
		if d < best_d - 0.0001 or (absf(d - best_d) <= 0.0001 and not best.is_empty() and str(other["id"]) < str(best["id"])):
			best = other
			best_d = d
	return best


func _nearest_foe_in_range(unit: Dictionary, reach: float) -> Dictionary:
	var team: String = str(unit["team"])
	var upos: Vector2 = unit["pos"] as Vector2
	var best: Dictionary = {}
	var best_d: float = INF
	for other in units:
		if other == unit or str(other["team"]) == team:
			continue
		if not bool(other["alive"]) or float(other["hp"]) <= 0.0:
			continue
		if bool(other.get("escaped", false)):
			continue
		var d: float = _dist(upos, other["pos"] as Vector2)
		if d > reach + 0.03:
			continue
		if d < best_d - 0.0001 or (absf(d - best_d) <= 0.0001 and not best.is_empty() and str(other["id"]) < str(best["id"])):
			best = other
			best_d = d
	return best


func _enemy_pick_target(enemy: Dictionary) -> Dictionary:
	if mission_mode == "Siege":
		var gate: Dictionary = _find_structure("gate")
		if not gate.is_empty() and bool(gate["alive"]) and float(gate["hp"]) > 0.0:
			return gate
	var epos: Vector2 = enemy["pos"] as Vector2
	var best: Dictionary = {}
	var best_d: float = INF
	for other in units:
		if str(other["team"]) != "hero" or bool(other["is_structure"]):
			continue
		if not bool(other["alive"]) or float(other["hp"]) <= 0.0 or bool(other.get("escaped", false)):
			continue
		var d: float = _dist(epos, other["pos"] as Vector2)
		if d < best_d - 0.0001 or (absf(d - best_d) <= 0.0001 and not best.is_empty() and str(other["id"]) < str(best["id"])):
			best = other
			best_d = d
	if mission_mode == "Escort":
		var cart: Dictionary = _find_structure("cart")
		if not cart.is_empty() and bool(cart["alive"]) and float(cart["hp"]) > 0.0:
			var cd: float = _dist(epos, cart["pos"] as Vector2)
			if best.is_empty() or cd <= best_d + 0.0001:
				return cart
	return best


func _find_structure(kind: String) -> Dictionary:
	for unit in units:
		if bool(unit["is_structure"]) and str(unit["structure_kind"]) == kind:
			return unit
	return {}


# --- Status evaluation ------------------------------------------------------

func _evaluate_status() -> void:
	if status != "live":
		return
	var heroes_alive: int = 0
	var enemies_alive: int = 0
	var boss_unit: Dictionary = {}
	var gate_unit: Dictionary = {}
	var cart_unit: Dictionary = {}
	var infiltration_reached: bool = false
	for unit in units:
		var team: String = str(unit["team"])
		if team == "hero":
			if bool(unit["is_structure"]):
				var kind: String = str(unit["structure_kind"])
				if kind == "gate":
					gate_unit = unit
				elif kind == "cart":
					cart_unit = unit
			elif bool(unit["alive"]) and float(unit["hp"]) > 0.0:
				heroes_alive += 1
				if mission_mode == "Infiltration" and (unit["pos"] as Vector2).x >= INFILTRATION_REACH_X:
					infiltration_reached = true
		else:
			if bool(unit["alive"]) and float(unit["hp"]) > 0.0:
				enemies_alive += 1
				if bool(unit["is_boss"]):
					boss_unit = unit
	if not gate_unit.is_empty() and (not bool(gate_unit["alive"]) or float(gate_unit["hp"]) <= 0.0):
		_finish("defeat", "The Citadel Gate falls.")
		return
	if not cart_unit.is_empty() and (not bool(cart_unit["alive"]) or float(cart_unit["hp"]) <= 0.0):
		_finish("defeat", "The supply cart is destroyed.")
		return
	if heroes_alive <= 0:
		_finish("defeat", "The last hero falls.")
		return
	if not portal.is_empty():
		if float(portal["t"]) <= 0.0:
			_resolve_extraction()
			return
		if time_left <= 0.0:
			_finish("defeat", "The expedition runs out of time.")
		return
	if mission_mode == "Infiltration" and infiltration_reached:
		_finish("victory", "A hero slips through the far gate.")
		return
	if mission_mode == "Escort" and not cart_unit.is_empty() and (cart_unit["pos"] as Vector2).x >= CART_ARRIVE_X:
		_finish("victory", "The supply cart reaches the far gate.")
		return
	if enemies_alive <= 0:
		_finish("victory", "All hostiles are down.")
		return
	if mission_mode == "Boss" and not boss_unit.is_empty() and (not bool(boss_unit["alive"]) or float(boss_unit["hp"]) <= 0.0):
		_finish("victory", "The boss falls and the warband breaks.")
		return
	if time_left <= 0.0:
		_finish("defeat", "The expedition runs out of time.")


func _finish(new_status: String, reason_text: String) -> void:
	status = new_status
	active = false
	if reason_text != "":
		_append_log(reason_text)
		var tone: String = "info"
		if new_status == "victory":
			tone = "good"
		elif new_status == "defeat":
			tone = "bad"
		_add_timeline(reason_text, tone)
	_resolve()


func _resolve_extraction() -> void:
	var portal_pos: Vector2 = portal["pos"] as Vector2
	var escaped_count: int = 0
	for unit in units:
		if str(unit["team"]) != "hero" or bool(unit["is_structure"]):
			continue
		if not bool(unit["alive"]) or float(unit["hp"]) <= 0.0:
			continue
		if bool(unit.get("escaped", false)) or _dist(unit["pos"] as Vector2, portal_pos) <= EVAC_RADIUS_M:
			unit["escaped"] = true
			escaped_count += 1
		else:
			unit["hp"] = 0.0
			unit["alive"] = false
			unit["anim"] = "death"
			_append_log("%s is lost as the portal closes." % unit["name"])
			_add_timeline("%s does not reach the portal." % unit["name"], "bad")
	if escaped_count > 0:
		_finish("extract", "%d survivor%s escape through the portal." % [escaped_count, "" if escaped_count == 1 else "s"])
	else:
		_finish("defeat", "The portal closes on no one.")


# ============================================================================
#  Commands (Interference Force)
# ============================================================================

func _is_live() -> bool:
	return active and status == "live"


static func _cmd_result(ok: bool, reason: String, refused: bool = false, tag: String = "") -> Dictionary:
	return {"ok": ok, "reason": reason, "refused": refused, "tag": tag}


func _sync_interference() -> void:
	ce = interference.ce
	slow_mo = interference.slow_mo


func set_slow_mo(active_flag: bool) -> Dictionary:
	if not _is_live():
		return _cmd_result(false, "No live expedition.")
	if active_flag == interference.slow_mo:
		return _cmd_result(true, "")
	var res: Dictionary = interference.set_slow_mo(active_flag)
	if not bool(res.get("ok", false)):
		return _cmd_result(false, str(res.get("reason", "Not enough Command Energy.")))
	if active_flag:
		_append_log("Tactical slow-mo. The heartbeat drops.")
		_add_timeline("Tactical slow-mo engaged (0.25x).", "info")
	else:
		_append_log("Time snaps back to full speed.")
	_sync_interference()
	return _cmd_result(true, "")


func issue_arrow(hero_id: String, target_pos: Vector2) -> Dictionary:
	if not _is_live():
		return _cmd_result(false, "No live expedition.")
	if not interference.can_afford(InterferenceController.ARROW_COST):
		return _cmd_result(false, "Not enough Command Energy.")
	var unit: Dictionary = {}
	for entry in units:
		if str(entry["team"]) == "hero" and not bool(entry["is_structure"]) and str(entry["hero_id"]) == hero_id and bool(entry["alive"]) and float(entry["hp"]) > 0.0 and not bool(entry.get("escaped", false)):
			unit = entry
			break
	if unit.is_empty():
		return _cmd_result(false, "That hero cannot take the order.")
	var target: Vector2 = _clamp_to_arena(target_pos)
	var tag: String = ""
	if float(unit["stress"]) > PANIC_STRESS and float(unit["composure"]) < PANIC_COMPOSURE:
		tag = "[Panicked]"
	elif float(unit["loyalty"]) < DISTRUST_LOYALTY and float(unit["composure"]) > DISTRUST_COMPOSURE:
		tag = "[Distrusts Master]"
	else:
		var ally: Dictionary = {}
		var bonded_id: String = str(unit.get("bonded_with", ""))
		if bonded_id != "":
			for entry in units:
				if str(entry["team"]) == "hero" and not bool(entry["is_structure"]) and str(entry["hero_id"]) == bonded_id and bool(entry["alive"]) and float(entry["hp"]) > 0.0 and not bool(entry.get("escaped", false)):
					ally = entry
					break
		if not ally.is_empty() and float(ally["hp"]) / maxf(1.0, float(ally["max_hp"])) < PROTECT_ALLY_HP_FRAC:
			var ally_pos: Vector2 = ally["pos"] as Vector2
			var now_dist: float = _dist(unit["pos"] as Vector2, ally_pos)
			var later_dist: float = _dist(target, ally_pos)
			if later_dist > now_dist + 0.01:
				tag = "[Protecting Ally]"
	if tag != "":
		unit["refusal_tag"] = tag
		unit["status_tag"] = tag
		var hero_obj: HeroData = _hero_map.get(hero_id) as HeroData
		_append_log("%s refuses %s" % [unit["name"], tag])
		_add_timeline("%s refuses %s." % [unit["name"], tag], "bad")
		if hero_obj != null:
			EventBus.order_refused.emit(hero_obj, tag)
		return _cmd_result(true, "The hero refused the order.", true, tag)
	if not interference.spend(InterferenceController.ARROW_COST):
		return _cmd_result(false, "Not enough Command Energy.")
	unit["order_pos"] = target
	unit["has_order"] = true
	unit["refusal_tag"] = ""
	unit["status_tag"] = ""
	_append_log("%s takes the arrow." % unit["name"])
	_add_timeline("%s takes the arrow toward (%.1f, %.1f)." % [unit["name"], target.x, target.y], "info")
	_sync_interference()
	return _cmd_result(true, "")


func drop_rally_flare(pos: Vector2) -> Dictionary:
	if not _is_live():
		return _cmd_result(false, "No live expedition.")
	if interference.rally_cooldown > 0.0:
		return _cmd_result(false, "Rally flare is recharging (%.1f s)." % interference.rally_cooldown)
	if not interference.can_afford(InterferenceController.RALLY_COST):
		return _cmd_result(false, "Not enough Command Energy.")
	if not interference.spend(InterferenceController.RALLY_COST):
		return _cmd_result(false, "Not enough Command Energy.")
	var rally_pos: Vector2 = _clamp_to_arena(pos)
	rally = {"pos": rally_pos, "t": InterferenceController.RALLY_BUFF_SEC}
	interference.rally_cooldown = InterferenceController.RALLY_COOLDOWN_SEC
	for unit in units:
		if str(unit["team"]) != "hero" or bool(unit["is_structure"]):
			continue
		if not bool(unit["alive"]) or float(unit["hp"]) <= 0.0 or bool(unit.get("escaped", false)):
			continue
		if _dist(unit["pos"] as Vector2, rally_pos) <= InterferenceController.RALLY_RADIUS_M:
			unit["stress"] = maxf(0.0, float(unit["stress"]) - RALLY_INSTANT_STRESS_RELIEF)
			unit["refusal_tag"] = ""
			unit["status_tag"] = ""
			unit["panicked"] = false
	_append_log("Rally flare. Panic breaks in the ring.")
	_add_timeline("Rally flare at (%.1f, %.1f) — panic breaks, +15%% defense for 6 s." % [rally_pos.x, rally_pos.y], "good")
	_sync_interference()
	return _cmd_result(true, "")


func emergency_evacuate() -> Dictionary:
	if not _is_live():
		return _cmd_result(false, "No live expedition.")
	if not interference.spend(InterferenceController.EVACUATE_COST):
		return _cmd_result(false, "Not enough Command Energy.")
	portal = {"pos": PORTAL_POS, "t": InterferenceController.EVACUATE_WINDOW_SEC}
	_append_log("Evacuate. Four seconds. Anyone left is lost.")
	_add_timeline("Emergency evacuation started — 4 second portal window at the gate.", "bad")
	for unit in units:
		unit["has_order"] = false
	_sync_interference()
	return _cmd_result(true, "")


func use_tonic() -> Dictionary:
	if not _is_live():
		return _cmd_result(false, "No live expedition.")
	if _citadel == null:
		return _cmd_result(false, "No field tonics.")
	var stock: int = int(_citadel.materials.get("tonic", 0))
	if stock < 1:
		return _cmd_result(false, "No field tonics.")
	var weakest: Dictionary = {}
	var worst_frac: float = INF
	for unit in units:
		if str(unit["team"]) != "hero" or bool(unit["is_structure"]):
			continue
		if not bool(unit["alive"]) or float(unit["hp"]) <= 0.0 or bool(unit.get("escaped", false)):
			continue
		var frac: float = float(unit["hp"]) / maxf(1.0, float(unit["max_hp"]))
		if frac < worst_frac:
			worst_frac = frac
			weakest = unit
	if weakest.is_empty():
		return _cmd_result(false, "No one left to treat.")
	_citadel.materials["tonic"] = stock - 1
	var heal: float = float(weakest["max_hp"]) * 0.30
	var before: float = float(weakest["hp"])
	weakest["hp"] = minf(float(weakest["max_hp"]), float(weakest["hp"]) + heal)
	weakest["flash"] = 0.16
	_append_log("Tonic on %s." % weakest["name"])
	_add_timeline("Field tonic on %s (+%d HP)." % [weakest["name"], int(round(float(weakest["hp"]) - before))], "good")
	var result: Dictionary = _cmd_result(true, "")
	result["hero_id"] = str(weakest["hero_id"])
	result["healed"] = float(weakest["hp"]) - before
	return result


# ============================================================================
#  Logging helpers
# ============================================================================

func _append_log(text: String) -> void:
	log.append(text)
	if log.size() > LOG_CAP:
		log = log.slice(log.size() - LOG_CAP)


func _add_timeline(text: String, tone: String) -> void:
	timeline.append({"t": snappedf(time_elapsed, 0.01), "text": text, "tone": tone})
	if timeline.size() > TIMELINE_CAP:
		timeline = timeline.slice(timeline.size() - TIMELINE_CAP)


# ============================================================================
#  Resolution: consequences + debrief
# ============================================================================

func _engraving_name(eng_id: String) -> String:
	var display: String = EngravingData.name_of(eng_id)
	return display if display != "" else eng_id


func _roll_injury(hero: HeroData, hero_index: int, heavy: bool) -> String:
	if hero.persistent_injuries.size() >= INJURY_MAX:
		return ""
	var stream: DeterministicStream = SeedManager.get_stream("HURT", floor_number * 100 + hero_index)
	if not heavy and not stream.chance(INJURY_LIGHT_CHANCE):
		return ""
	var start_index: int = stream.pick_index(INJURY_POOL.size())
	if start_index < 0:
		return ""
	for offset in range(INJURY_POOL.size()):
		var candidate: String = INJURY_POOL[(start_index + offset) % INJURY_POOL.size()]
		if not hero.persistent_injuries.has(candidate):
			hero.persistent_injuries.append(candidate)
			return candidate
	return ""


func _resolve() -> void:
	active = false
	if _citadel == null or blueprint == null:
		return
	var citadel: CitadelState = _citadel
	var archive: MemorialArchive = _archive
	var cleared: bool = status == "victory"
	var extracted: bool = status == "extract"
	var is_boss_floor: bool = blueprint.is_boss_floor or mission_mode == "Boss"

	var killer: String = boss_name
	if killer == "":
		for unit in units:
			if str(unit["team"]) == "enemy" and bool(unit["alive"]) and float(unit["hp"]) > 0.0:
				killer = str(unit["name"])
				break
	if killer == "":
		killer = "Goblin Frontier"

	var base_gold: int = int((blueprint.rewards as Dictionary).get("gold", 0))
	var base_xp: int = int((blueprint.rewards as Dictionary).get("xp", 0))
	var base_gems: int = int((blueprint.rewards as Dictionary).get("gems", 0))

	var survivor_units: Array = []
	for unit in units:
		if str(unit["team"]) != "hero" or bool(unit["is_structure"]):
			continue
		if bool(unit["alive"]) and float(unit["hp"]) > 0.0:
			survivor_units.append(unit)
	var survivor_count: int = survivor_units.size()

	var night_market: bool = false
	for unit in survivor_units:
		if bool(unit.get("engraving_awake", false)) and str(unit.get("engraving_id", "")) == "night_market":
			night_market = true
	var full_gold: float = float(base_gold)
	if floor_number <= citadel.highest_floor:
		full_gold *= GARRISON_PATROL_FACTOR
	if night_market:
		full_gold *= NIGHT_MARKET_GOLD_MULT

	var gold_awarded: int = 0
	var gems_awarded: int = 0
	var xp_share: int = 0
	var renown_gain: int = 0
	if cleared:
		gold_awarded = int(round(full_gold))
		gems_awarded = base_gems
		renown_gain = 6 + int(floor_number / 2)
		if survivor_count > 0:
			xp_share = int(floor(float(base_xp) / float(survivor_count)))
	elif extracted:
		gold_awarded = int(round(full_gold * EXTRACT_GOLD_FACTOR))
		gems_awarded = 0
		renown_gain = 2
		if survivor_count > 0:
			xp_share = int(floor(float(base_xp) * EXTRACT_XP_FACTOR / float(survivor_count)))
	else:
		gold_awarded = int(round(full_gold * DEFEAT_GOLD_FACTOR))
		gems_awarded = 0
		renown_gain = 1
		if survivor_count > 0:
			xp_share = int(floor(float(base_xp) * DEFEAT_XP_FACTOR / float(survivor_count)))
	var xp_total: int = xp_share * survivor_count

	# Drops (victory only), rolled with DROP stream per drop slot.
	var drops_out: Dictionary = {}
	if cleared:
		for i in range(blueprint.drops.size()):
			var drop: Dictionary = blueprint.drops[i]
			var item: String = str(drop.get("item", ""))
			if item == "":
				continue
			var drop_stream: DeterministicStream = SeedManager.get_stream("DROP", floor_number * 7 + i)
			if drop_stream.chance(float(drop.get("chance", 0.0))):
				if item == "lower_attribute_stone" or item == "attribute_stone":
					citadel.attribute_stones += 1
				else:
					citadel.materials[item] = int(citadel.materials.get(item, 0)) + 1
				drops_out[item] = int(drops_out.get(item, 0)) + 1

	var deaths_out: Array = []
	var injuries_out: Array = []
	var survivors_out: Array[String] = []
	var highlights_levels: Array[String] = []
	var highlights_engrave: Array[String] = []
	var highlights_injuries: Array[String] = []
	var highlights_deaths: Array[String] = []

	var hero_index: int = 0
	for unit in units:
		if str(unit["team"]) != "hero" or bool(unit["is_structure"]):
			continue
		var current_index: int = hero_index
		hero_index += 1
		var hero: HeroData = _hero_map.get(str(unit["hero_id"])) as HeroData
		if hero == null:
			continue
		if not bool(unit["alive"]) or float(unit["hp"]) <= 0.0:
			# --- fallen hero: relic, death, bond consequences -----------------
			deaths_out.append({"name": hero.hero_name, "weapon": hero.equipped_weapon, "hero_id": hero.hero_id})
			var relic: Dictionary = archive.add_relic(hero, floor_number, killer)
			if not relic.is_empty():
				relic["kills"] = int(unit.get("kills", 0))
			_append_log("Relic recovered: %s of %s." % [hero.equipped_weapon, hero.hero_name])
			_add_timeline("Relic recovered — %s of %s." % [hero.equipped_weapon, hero.hero_name], "violet")
			highlights_deaths.append("%s fell." % hero.hero_name)
			citadel.kill_hero(hero, floor_number, killer)
			var bond_info: Dictionary = SocialBondManager.on_hero_died(citadel, hero, is_boss_floor)
			var partner_id: String = str(bond_info.get("partner_id", ""))
			if partner_id != "":
				var partner: HeroData = citadel.get_hero(partner_id)
				if partner != null and partner.alive:
					var partner_gained: Array[String] = SkillFusionGraph.check_fusions(partner)
					for fused_name in partner_gained:
						if not fusions.has(fused_name):
							fusions.append(fused_name)
						_append_log("%s awakens %s." % [partner.hero_name, fused_name])
						_add_timeline("%s crosses a hidden threshold — %s awakened." % [partner.hero_name, fused_name], "violet")
						EventBus.skill_fused.emit(partner, fused_name)
					# Apply newly unlocked effects (e.g. Exceed) to the ally still standing in the raid.
					for u2 in units:
						if str(u2["team"]) == "hero" and not bool(u2["is_structure"]) and str(u2["hero_id"]) == partner_id and bool(u2["alive"]) and float(u2["hp"]) > 0.0:
							_refresh_unit_skills_from_hero(u2, partner)
			continue

		# --- surviving hero ---------------------------------------------------
		var counters: Dictionary = unit["skill_counters"]
		for key in counters.keys():
			var counter_key: String = str(key)
			hero.skill_proficiencies[counter_key] = maxi(int(hero.skill_proficiencies.get(counter_key, 0)), int(counters[key]))
		var unit_levels: Dictionary = unit["skill_levels"]
		for key in unit_levels.keys():
			var sid: String = str(key)
			if int(unit_levels[key]) > int(hero.skill_levels.get(sid, 0)):
				hero.skill_levels[sid] = int(unit_levels[key])
		for acquired_id in (unit["acquired"] as Array):
			if not hero.acquired_skills.has(str(acquired_id)):
				hero.acquired_skills.append(str(acquired_id))

		if cleared and mission_mode == "Infiltration":
			hero.skill_proficiencies["silent_infiltration_clears"] = int(hero.skill_proficiencies.get("silent_infiltration_clears", 0)) + 1
		var hp_frac: float = float(unit["hp"]) / maxf(1.0, float(unit["max_hp"]))
		if cleared and is_boss_floor and hp_frac < LOW_HP_FRAC:
			hero.skill_proficiencies["ambush_survivals"] = int(hero.skill_proficiencies.get("ambush_survivals", 0)) + 1
		SkillFusionGraph.sync_base_skills(hero)
		var gained_now: Array[String] = SkillFusionGraph.check_fusions(hero)
		for fused_name in gained_now:
			if not fusions.has(fused_name):
				fusions.append(fused_name)
			_append_log("%s awakens %s." % [hero.hero_name, fused_name])
			_add_timeline("%s crosses a hidden threshold — %s awakened." % [hero.hero_name, fused_name], "violet")
		# Live fusions were already emitted by _announce_fusion; emit the rest once.
		for fused_name in gained_now:
			var emitted_for_hero: bool = _emitted_fusions.has(fused_name) and (_emitted_fusions[fused_name] as Dictionary).has(hero.hero_id)
			if not emitted_for_hero:
				if not _emitted_fusions.has(fused_name):
					_emitted_fusions[fused_name] = {}
				(_emitted_fusions[fused_name] as Dictionary)[hero.hero_id] = true
				EventBus.skill_fused.emit(hero, fused_name)

		# Psychology sync.
		var stress_bonus: float = VICTORY_STRESS if cleared else (EXTRACT_STRESS if extracted else DEFEAT_STRESS)
		hero.stress = clampf(float(unit["stress"]) + stress_bonus, 0.0, 100.0)
		hero.sanity = clampf(float(unit["sanity"]), 0.0, 100.0)
		hero.composure = clampf(float(unit["composure"]), 0.0, 100.0)
		hero.equipped_weapon_durability = clampf(hero.equipped_weapon_durability - (DURABILITY_LOSS_BASE + float(floor_number) * DURABILITY_LOSS_PER_FLOOR), 0.0, 100.0)
		hero.clamp_psych()

		# XP.
		if xp_share > 0:
			var levels_gained: int = hero.add_experience(xp_share)
			if levels_gained > 0:
				_append_log("%s reaches level %d." % [hero.hero_name, hero.level])
				_add_timeline("%s reaches level %d." % [hero.hero_name, hero.level], "gold")
				highlights_levels.append("%s reached level %d." % [hero.hero_name, hero.level])

		# Injuries.
		var injury_name: String = ""
		var heavy: bool = false
		if not cleared and not extracted:
			heavy = true
			injury_name = _roll_injury(hero, current_index, true)
		elif hp_frac < INJURY_HEAVY_HP:
			heavy = true
			injury_name = _roll_injury(hero, current_index, true)
		elif hp_frac < INJURY_MODERATE_HP:
			injury_name = _roll_injury(hero, current_index, false)
		if injury_name != "":
			hero.stress = clampf(hero.stress + (INJURY_HEAVY_STRESS if heavy else INJURY_LIGHT_STRESS), 0.0, 100.0)
			injuries_out.append({"name": hero.hero_name, "injury": injury_name, "hero_id": hero.hero_id})
			_append_log("%s suffers %s." % [hero.hero_name, injury_name])
			_add_timeline("%s suffers %s." % [hero.hero_name, injury_name], "bad")
			highlights_injuries.append("%s: %s." % [hero.hero_name, injury_name])

		# Engraving near-death awakening.
		if hero.dormant_engraving != "" and hero.awakened_engraving == "" and (hp_frac < ENGRAVE_NEAR_DEATH_HP or heavy):
			hero.awakened_engraving = hero.dormant_engraving
			var eng_name: String = _engraving_name(hero.awakened_engraving)
			_append_log("%s's dormant engraving awakens: %s." % [hero.hero_name, eng_name])
			_add_timeline("%s's dormant engraving awakens — %s." % [hero.hero_name, eng_name], "violet")
			highlights_engrave.append("%s's engraving awakens: %s." % [hero.hero_name, eng_name])
		hero.clamp_psych()
		survivors_out.append(hero.hero_name)

	# Rewards & progression.
	if cleared:
		citadel.highest_floor = maxi(citadel.highest_floor, floor_number)
		EventBus.floor_cleared.emit(floor_number)
	citadel.gold += gold_awarded
	citadel.gems += gems_awarded
	citadel.renown += renown_gain

	# Final timeline entry + debrief highlights.
	var final_text: String = ""
	if cleared:
		final_text = "%s cleared in %.1f s." % [floor_title, time_elapsed]
		_add_timeline(final_text, "good")
	elif extracted:
		final_text = "%s — evacuated with %d survivor%s." % [floor_title, survivor_count, "" if survivor_count == 1 else "s"]
		_add_timeline(final_text, "info")
	else:
		final_text = "%s failed." % floor_title
		_add_timeline(final_text, "bad")

	var highlights: Array[String] = []
	if cleared:
		highlights.append("%s cleared." % floor_title)
	elif extracted:
		highlights.append("%s — evacuated with survivors." % floor_title)
	else:
		highlights.append("%s failed." % floor_title)
	highlights.append("%d hostiles down." % kills)
	highlights.append("+%d gold, +%d XP, +%d renown." % [gold_awarded, xp_total, renown_gain])
	if boss_slain and boss_name != "":
		highlights.append("%s slain." % boss_name)
	for line in highlights_levels:
		highlights.append(line)
	for fused_name in fusions:
		highlights.append("Fusion: %s." % fused_name)
	for line in highlights_engrave:
		highlights.append(line)
	for line in highlights_injuries:
		highlights.append(line)
	for line in highlights_deaths:
		highlights.append(line)
	var refusal_lines: Array[String] = []
	for line in log:
		if line.contains("refuses") or line.contains("Evacuate"):
			refusal_lines.append(line)
	for line in refusal_lines.slice(maxi(0, refusal_lines.size() - 3)):
		highlights.append(line)

	debrief = {
		"floor": floor_number,
		"title": floor_title,
		"zone": blueprint.zone_name,
		"victory": cleared,
		"extracted": extracted,
		"status": status,
		"highlights": highlights,
		"timeline": timeline.duplicate(true),
		"gold": gold_awarded,
		"xp": xp_total,
		"gems": gems_awarded,
		"renown": renown_gain,
		"kills": kills,
		"elapsed": time_elapsed,
		"ce_left": interference.ce,
		"deaths": deaths_out,
		"injuries": injuries_out,
		"fusions": fusions.duplicate(),
		"survivors": survivors_out,
		"drops": drops_out,
	}
	_append_log(final_text)
	citadel.current_expedition_is_boss = false
	EventBus.expedition_finished.emit(debrief)


# ============================================================================
#  Snapshot / lifecycle / persistence
# ============================================================================

func get_snapshot() -> Dictionary:
	return {
		"active": active,
		"status": status,
		"floor": floor_number,
		"title": floor_title,
		"mission_mode": mission_mode,
		"objective_text": objective_text,
		"time_elapsed": time_elapsed,
		"time_left": time_left,
		"ce": ce,
		"slow_mo": slow_mo,
		"units": units,
		"log": log,
		"fusions": fusions,
		"rally": rally,
		"portal": portal,
		"boss_name": boss_name,
		"debrief": debrief,
		# additive convenience keys for the HUD
		"rally_cooldown": interference.rally_cooldown,
		"kills": kills,
		"timeline": timeline,
	}


func get_debrief() -> Dictionary:
	return debrief


func reset() -> void:
	if _citadel != null:
		_citadel.current_expedition_is_boss = false
	active = false
	status = "idle"
	blueprint = null
	floor_number = 0
	floor_title = ""
	mission_mode = ""
	objective_text = ""
	time_elapsed = 0.0
	time_left = 0.0
	ce = InterferenceController.MAX_CE
	slow_mo = false
	units = []
	log = []
	fusions = []
	rally = {}
	portal = {}
	if interference == null:
		interference = InterferenceController.new()
	else:
		interference.reset()
	debrief = {}
	boss_name = ""
	kills = 0
	step_accumulator = 0.0
	step_index = 0
	timeline = []
	boss_slain = false
	_hero_map = {}
	_emitted_fusions = {}
	_rng_key = 0


# --- Persistence (JSON-safe: no Vector2 / 64-bit integers in the payload) ----

func _export_vec_dict(source: Dictionary) -> Dictionary:
	if source.is_empty():
		return {}
	var out: Dictionary = {}
	for key in source.keys():
		var value: Variant = source[key]
		if value is Vector2:
			out[key] = {"x": (value as Vector2).x, "y": (value as Vector2).y}
		else:
			out[key] = value
	return out


static func _import_vec_dict(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var src: Dictionary = raw as Dictionary
	if src.is_empty():
		return {}
	var out: Dictionary = {}
	for key in src.keys():
		var value: Variant = src[key]
		if value is Dictionary and (value as Dictionary).has("x") and (value as Dictionary).has("y"):
			out[str(key)] = Vector2(float((value as Dictionary)["x"]), float((value as Dictionary)["y"]))
		elif value is Vector2:
			out[str(key)] = value
		elif key == "t":
			out[str(key)] = float(value)
		else:
			out[str(key)] = value
	return out


static func _export_unit(unit: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in unit.keys():
		var value: Variant = unit[key]
		if value is Vector2:
			out[key] = {"x": (value as Vector2).x, "y": (value as Vector2).y}
		elif value is Dictionary:
			out[key] = (value as Dictionary).duplicate(true)
		elif value is Array:
			out[key] = (value as Array).duplicate(true)
		else:
			out[key] = value
	return out


static func _import_unit(raw: Dictionary) -> Dictionary:
	var unit: Dictionary = {}
	for key in raw.keys():
		var k: String = str(key)
		var value: Variant = raw[key]
		if k == "pos" or k == "order_pos":
			if value is Dictionary:
				unit[k] = Vector2(float((value as Dictionary).get("x", 0.0)), float((value as Dictionary).get("y", 0.0)))
			elif value is Vector2:
				unit[k] = value
			else:
				unit[k] = Vector2.ZERO
		elif k == "skill_counters" or k == "skill_levels":
			var ints: Dictionary = {}
			if value is Dictionary:
				for dk in (value as Dictionary).keys():
					ints[str(dk)] = int((value as Dictionary)[dk])
			unit[k] = ints
		elif k == "acquired" or k == "new_fusions":
			var strings: Array = []
			if value is Array:
				for item in (value as Array):
					strings.append(str(item))
			unit[k] = strings
		else:
			unit[k] = value
	# Normalise numeric / boolean types lost through JSON.
	var float_keys: Array[String] = ["hp", "max_hp", "attack", "defense", "speed", "attack_range", "attack_interval", "cooldown", "stress", "loyalty", "composure", "sanity", "durability", "flash", "base_composure", "hit_timer", "poison_t", "base_evasion", "dmg_mult", "taken_mult", "stress_mult", "armor_pierce", "evasion", "dragon_mult", "sanity_immune"]
	for fk in float_keys:
		if unit.has(fk):
			unit[fk] = float(unit[fk])
	var int_keys: Array[String] = ["star", "kills"]
	for ik in int_keys:
		if unit.has(ik):
			unit[ik] = int(unit[ik])
	var bool_keys: Array[String] = ["alive", "is_boss", "is_structure", "has_order", "engraving_awake", "escaped", "low_hp_flag", "panicked", "rally_buffed", "dragon", "cleave", "poison", "status_immune"]
	for bk in bool_keys:
		if unit.has(bk):
			unit[bk] = bool(unit[bk])
	# Required fields missing from older payloads get safe defaults.
	var defaults: Dictionary = {
		"id": "", "name": "", "team": "enemy", "hero_id": "", "hp": 1.0, "max_hp": 1.0, "attack": 0.0, "defense": 0.0,
		"speed": 0.0, "attack_range": 1.0, "attack_interval": 1.5, "pos": Vector2.ZERO, "alive": true, "anim": "idle",
		"cooldown": 0.0, "facing": 1, "stress": 0.0, "loyalty": 50.0, "composure": 50.0, "sanity": 100.0, "star": 1,
		"archetype": "beast", "weapon": "", "durability": 100.0, "is_boss": false, "is_structure": false, "structure_kind": "",
		"status_tag": "", "refusal_tag": "", "has_order": false, "order_pos": Vector2.ZERO, "flash": 0.0, "skill_counters": {},
		"engraving_awake": false, "engraving_id": "", "bonded_with": "", "kills": 0, "base_composure": 50.0, "hit_timer": 0.0,
		"low_hp_flag": false, "poison_t": 0.0, "panicked": false, "rally_buffed": false, "escaped": false, "dragon": false,
		"cleave": false, "poison": false, "skill_levels": {}, "acquired": [], "new_fusions": [], "base_evasion": 0.0,
		"dmg_mult": 1.0, "taken_mult": 1.0, "stress_mult": 1.0, "armor_pierce": 0.0, "evasion": 0.0, "dragon_mult": 1.0,
		"sanity_immune": 0.0, "status_immune": false,
	}
	for dk in defaults.keys():
		if not unit.has(dk):
			unit[dk] = defaults[dk]
	return unit


static func _blueprint_from_dict(d: Dictionary) -> FloorBlueprint:
	var bp := FloorBlueprint.new()
	bp.floor_number = int(d.get("floor_number", 1))
	bp.biome_type = str(d.get("biome_type", ""))
	bp.mission_mode = str(d.get("mission_mode", "Annihilation"))
	bp.hazard_tag = str(d.get("hazard_tag", ""))
	bp.time_limit_sec = float(d.get("time_limit_sec", 180.0))
	bp.enemy_squad_definitions = []
	var raw_squads: Variant = d.get("enemy_squad_definitions", [])
	if raw_squads is Array:
		for entry in (raw_squads as Array):
			if entry is Dictionary:
				var e: Dictionary = entry as Dictionary
				bp.enemy_squad_definitions.append({
					"template": str(e.get("template", "")),
					"count": int(e.get("count", 1)),
					"is_boss": bool(e.get("is_boss", false)),
				})
	var raw_graph: Variant = d.get("room_nav_graph", {})
	bp.room_nav_graph = (raw_graph as Dictionary).duplicate(true) if raw_graph is Dictionary else {}
	bp.floor_title = str(d.get("floor_title", ""))
	bp.zone_name = str(d.get("zone_name", ""))
	bp.zone_index = int(d.get("zone_index", 0))
	bp.is_boss_floor = bool(d.get("is_boss_floor", false))
	var raw_boss: Variant = d.get("boss_definition", {})
	bp.boss_definition = (raw_boss as Dictionary).duplicate(true) if raw_boss is Dictionary else {}
	var raw_rewards: Variant = d.get("rewards", {})
	bp.rewards = {}
	if raw_rewards is Dictionary:
		for key in (raw_rewards as Dictionary).keys():
			bp.rewards[str(key)] = int((raw_rewards as Dictionary)[key])
	bp.drops = []
	var raw_drops: Variant = d.get("drops", [])
	if raw_drops is Array:
		for entry in (raw_drops as Array):
			if entry is Dictionary:
				bp.drops.append({"item": str((entry as Dictionary).get("item", "")), "chance": float((entry as Dictionary).get("chance", 0.0))})
	bp.room_count = int(d.get("room_count", 0))
	bp.navigation_path = []
	var raw_path: Variant = d.get("navigation_path", [])
	if raw_path is Array:
		for id in (raw_path as Array):
			bp.navigation_path.append(int(id))
	bp.difficulty_tag = str(d.get("difficulty_tag", "Standard"))
	return bp


func export_state() -> Dictionary:
	var exported_units: Array = []
	for unit in units:
		exported_units.append(_export_unit(unit))
	var bp_dict: Dictionary = blueprint.to_dict() if blueprint != null else {}
	return {
		"active": active,
		"status": status,
		"blueprint": bp_dict,
		"floor_number": floor_number,
		"floor_title": floor_title,
		"mission_mode": mission_mode,
		"objective_text": objective_text,
		"time_elapsed": time_elapsed,
		"time_left": time_left,
		"ce": ce,
		"slow_mo": slow_mo,
		"units": exported_units,
		"log": log.duplicate(),
		"fusions": fusions.duplicate(),
		"rally": _export_vec_dict(rally),
		"portal": _export_vec_dict(portal),
		"interference": interference.export_state(),
		"debrief": debrief.duplicate(true),
		"boss_name": boss_name,
		"kills": kills,
		"step_accumulator": step_accumulator,
		"step_index": step_index,
		"timeline": timeline.duplicate(true),
		"boss_slain": boss_slain,
		"emitted_fusions": _emitted_fusions.duplicate(true),
	}


## Restores a live or finished battle; hero references are re-bound from citadel.
func import_state(data: Dictionary, p_citadel: CitadelState = null, p_archive: MemorialArchive = null) -> bool:
	if data.is_empty():
		return false
	if p_citadel != null:
		_citadel = p_citadel
	if p_archive != null:
		_archive = p_archive
	active = bool(data.get("active", false))
	status = str(data.get("status", "idle"))
	floor_number = int(data.get("floor_number", 0))
	floor_title = str(data.get("floor_title", ""))
	mission_mode = str(data.get("mission_mode", ""))
	objective_text = str(data.get("objective_text", ""))
	time_elapsed = float(data.get("time_elapsed", 0.0))
	time_left = float(data.get("time_left", 0.0))
	var raw_bp: Variant = data.get("blueprint", {})
	blueprint = _blueprint_from_dict(raw_bp as Dictionary) if raw_bp is Dictionary and not (raw_bp as Dictionary).is_empty() else null
	if blueprint == null and floor_number > 0:
		var tower := TowerGenerator.new()
		tower.setup(str((_citadel.difficulty if _citadel != null else "Standard")))
		blueprint = tower.get_floor(floor_number)
	units = []
	var raw_units: Variant = data.get("units", [])
	if raw_units is Array:
		for entry in (raw_units as Array):
			if entry is Dictionary:
				units.append(_import_unit(entry as Dictionary))
	log = []
	var raw_log: Variant = data.get("log", [])
	if raw_log is Array:
		for line in (raw_log as Array):
			log.append(str(line))
	fusions = []
	var raw_fusions: Variant = data.get("fusions", [])
	if raw_fusions is Array:
		for item in (raw_fusions as Array):
			fusions.append(str(item))
	rally = _import_vec_dict(data.get("rally", {}))
	portal = _import_vec_dict(data.get("portal", {}))
	interference.import_state(data.get("interference", {}) if data.get("interference", {}) is Dictionary else {})
	ce = float(data.get("ce", interference.ce))
	slow_mo = bool(data.get("slow_mo", interference.slow_mo))
	interference.ce = ce
	interference.slow_mo = slow_mo
	var raw_debrief: Variant = data.get("debrief", {})
	debrief = (raw_debrief as Dictionary).duplicate(true) if raw_debrief is Dictionary else {}
	boss_name = str(data.get("boss_name", ""))
	kills = int(data.get("kills", 0))
	step_accumulator = float(data.get("step_accumulator", 0.0))
	step_index = int(data.get("step_index", 0))
	boss_slain = bool(data.get("boss_slain", false))
	timeline = []
	var raw_timeline: Variant = data.get("timeline", [])
	if raw_timeline is Array:
		for entry in (raw_timeline as Array):
			if entry is Dictionary:
				timeline.append({"t": float((entry as Dictionary).get("t", 0.0)), "text": str((entry as Dictionary).get("text", "")), "tone": str((entry as Dictionary).get("tone", "info"))})
	_emitted_fusions = {}
	var raw_emitted: Variant = data.get("emitted_fusions", {})
	if raw_emitted is Dictionary:
		_emitted_fusions = (raw_emitted as Dictionary).duplicate(true)
	_rng_key = SeedManager.derive_key("CBT", floor_number)
	_hero_map = {}
	if _citadel != null:
		for unit in units:
			if str(unit["team"]) == "hero" and not bool(unit["is_structure"]):
				var hid: String = str(unit["hero_id"])
				var hero: HeroData = _citadel.get_hero(hid)
				if hero != null:
					_hero_map[hid] = hero
	return true
