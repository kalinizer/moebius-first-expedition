class_name SkillFusionGraph
extends RefCounted
## Static skill / fusion graph loaded from res://data/skills.json.
##
## Base skills derive their level from proficiency counters:
##     level = clamp(1 + floor(counter / uses_per_level), 1, max_level)
## Fused / achievement recipes unlock when every skill requirement is met and
## the trigger counter has reached its threshold. Recipes are walked in file
## order, so a recipe may require an earlier recipe unlocked in the same pass.

const DATA_PATH: String = "res://data/skills.json"

const MULT_KEYS: Array[String] = [
	"damage_mult",
	"physical_damage_mult",
	"ranged_damage_mult",
	"magic_damage_mult",
	"damage_taken_mult",
	"stress_gain_mult",
	"dragon_damage_mult",
]

static var _cache: Dictionary = {}


## Cached parse of res://data/skills.json:
## {"skills": {id: entry}, "base": [entries with counter], "recipes": [entries],
##  "recipes_by_id": {id: entry}}.
static func load_data() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	var result: Dictionary = {"skills": {}, "base": [], "recipes": [], "recipes_by_id": {}}
	if not FileAccess.file_exists(DATA_PATH):
		return result
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not (parsed is Dictionary):
		return result
	var data: Dictionary = parsed as Dictionary
	var skills_raw: Variant = data.get("skills", [])
	if skills_raw is Array:
		for entry in skills_raw:
			if not (entry is Dictionary):
				continue
			var skill: Dictionary = entry as Dictionary
			var sid: String = str(skill.get("id", ""))
			if sid == "":
				continue
			result["skills"][sid] = skill
			if str(skill.get("kind", "")) == "base" and str(skill.get("counter", "")) != "":
				(result["base"] as Array).append(skill)
	var recipes_raw: Variant = data.get("recipes", [])
	if recipes_raw is Array:
		for entry in recipes_raw:
			if not (entry is Dictionary):
				continue
			var recipe: Dictionary = entry as Dictionary
			var rid: String = str(recipe.get("id", ""))
			if rid == "":
				continue
			(result["recipes"] as Array).append(recipe)
			result["recipes_by_id"][rid] = recipe
	_cache = result
	return _cache


## Keep the static cache fresh after a test mutates nothing (data is lead-owned).
static func reload() -> void:
	_cache = {}
	load_data()


static func skill_name(skill_id: String) -> String:
	var data: Dictionary = load_data()
	var skills: Dictionary = data.get("skills", {})
	if skills.has(skill_id):
		return str((skills[skill_id] as Dictionary).get("name", skill_id))
	return skill_id


static func skill_meta(skill_id: String) -> Dictionary:
	var data: Dictionary = load_data()
	var skills: Dictionary = data.get("skills", {})
	if skills.has(skill_id):
		return (skills[skill_id] as Dictionary).duplicate(true)
	return {}


static func base_skills() -> Array:
	var data: Dictionary = load_data()
	return (data.get("base", []) as Array).duplicate(true)


static func recipes() -> Array:
	var data: Dictionary = load_data()
	return (data.get("recipes", []) as Array).duplicate(true)


## Derives base skill levels from proficiency counters on a HeroData.
## Never lowers an existing level (pre-seeded levels survive).
static func sync_base_skills(hero: HeroData) -> void:
	if hero == null:
		return
	sync_counters(hero.skill_proficiencies, hero.skill_levels)


## Dictionary-based base-skill sync used by CombatSimulator on unit copies.
static func sync_counters(counters: Dictionary, skill_levels: Dictionary) -> void:
	var data: Dictionary = load_data()
	for entry in (data.get("base", []) as Array):
		var skill: Dictionary = entry as Dictionary
		var counter: String = str(skill.get("counter", ""))
		if counter == "":
			continue
		var uses: int = maxi(1, int(skill.get("uses_per_level", 1)))
		var max_level: int = maxi(1, int(skill.get("max_level", 10)))
		var prof: int = int(counters.get(counter, 0))
		var level: int = clampi(1 + int(floor(float(prof) / float(uses))), 1, max_level)
		var sid: String = str(skill.get("id", ""))
		if level > int(skill_levels.get(sid, 0)):
			skill_levels[sid] = level


## Walks recipes in file order and grants every newly qualifying recipe.
## Returns the display names of the newly gained fused / achievement skills.
static func check_fusions(hero: HeroData) -> Array[String]:
	if hero == null:
		return []
	return check_fusions_dict(hero.skill_levels, hero.acquired_skills, hero.skill_proficiencies)


## Dictionary-based fusion check used by CombatSimulator on unit copies.
static func check_fusions_dict(skill_levels: Dictionary, acquired: Array, counters: Dictionary) -> Array[String]:
	var gained: Array[String] = []
	var data: Dictionary = load_data()
	for entry in (data.get("recipes", []) as Array):
		var recipe: Dictionary = entry as Dictionary
		var rid: String = str(recipe.get("id", ""))
		if rid == "" or int(skill_levels.get(rid, 0)) > 0:
			continue
		var reqs: Dictionary = recipe.get("requirements", {}) if recipe.get("requirements", {}) is Dictionary else {}
		var qualified: bool = true
		for req_id in reqs.keys():
			if int(skill_levels.get(str(req_id), 0)) < int(reqs[req_id]):
				qualified = false
				break
		if not qualified:
			continue
		var trigger: Dictionary = recipe.get("trigger", {}) if recipe.get("trigger", {}) is Dictionary else {}
		var counter: String = str(trigger.get("counter", ""))
		var need: int = int(trigger.get("min", 0))
		if counter != "" and int(counters.get(counter, 0)) < need:
			continue
		skill_levels[rid] = 1
		if not acquired.has(rid):
			acquired.append(rid)
		gained.append(str(recipe.get("name", rid)))
	return gained


## Increments a proficiency counter, re-syncs base skills and checks recipes.
## Returns newly gained fusion names (caller emits EventBus.skill_fused).
static func grant_counter(hero: HeroData, counter: String, amount: int = 1) -> Array[String]:
	if hero == null or counter == "" or amount == 0:
		return []
	hero.skill_proficiencies[counter] = int(hero.skill_proficiencies.get(counter, 0)) + amount
	sync_base_skills(hero)
	return check_fusions(hero)


## Effects dictionary of a single fused / achievement recipe ({} if none).
static func skill_effect(skill_id: String) -> Dictionary:
	var data: Dictionary = load_data()
	var by_id: Dictionary = data.get("recipes_by_id", {})
	if by_id.has(skill_id):
		var recipe: Dictionary = by_id[skill_id] as Dictionary
		var effects: Variant = recipe.get("effects", {})
		if effects is Dictionary:
			return (effects as Dictionary).duplicate(true)
	return {}


## Merges skill effect dictionaries from every acquired skill and every
## skill_levels entry > 0. Multiplicative keys multiply, additive keys add.
static func _merge(skill_levels: Dictionary, acquired: Array) -> Dictionary:
	var result: Dictionary = {
		"damage_mult": 1.0,
		"physical_damage_mult": 1.0,
		"ranged_damage_mult": 1.0,
		"magic_damage_mult": 1.0,
		"damage_taken_mult": 1.0,
		"stress_gain_mult": 1.0,
		"dragon_damage_mult": 1.0,
		"armor_pierce": 0.0,
		"evasion": 0.0,
		"sanity_loss_immune": 0.0,
	}
	var data: Dictionary = load_data()
	var by_id: Dictionary = data.get("recipes_by_id", {})
	var applied: Dictionary = {}
	var ids: Array = []
	for id in acquired:
		ids.append(str(id))
	for key in skill_levels.keys():
		if int(skill_levels[key]) > 0:
			ids.append(str(key))
	for sid in ids:
		if applied.has(sid) or not by_id.has(sid):
			continue
		applied[sid] = true
		var recipe: Dictionary = by_id[sid] as Dictionary
		var effects: Variant = recipe.get("effects", {})
		if not (effects is Dictionary):
			continue
		for k in (effects as Dictionary).keys():
			var key: String = str(k)
			var value: float = float((effects as Dictionary)[k])
			if key.ends_with("_mult") or MULT_KEYS.has(key):
				result[key] = float(result.get(key, 1.0)) * value
			else:
				result[key] = float(result.get(key, 0.0)) + value
	result["armor_pierce"] = clampf(float(result.get("armor_pierce", 0.0)), 0.0, 0.8)
	result["evasion"] = clampf(float(result.get("evasion", 0.0)), 0.0, 0.6)
	result["sanity_loss_immune"] = clampf(float(result.get("sanity_loss_immune", 0.0)), 0.0, 1.0)
	return result


## Merged effects for a HeroData (see _merge).
static func effects_for(hero: HeroData) -> Dictionary:
	if hero == null:
		return _merge({}, [])
	return _merge(hero.skill_levels, hero.acquired_skills)


## Dictionary-based merge for CombatSimulator unit copies.
static func effects_from(skill_levels: Dictionary, acquired: Array) -> Dictionary:
	return _merge(skill_levels, acquired)
