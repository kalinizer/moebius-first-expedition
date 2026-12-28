class_name MonsterFactory
extends RefCounted
## Builds scaled enemy definitions from the authored monster templates in
## res://data/floors_1_20.json. Authored floors 1-20 use the authored pacing
## multipliers; procedural floors 21-100 add floor_scale() growth and reuse the
## authored template pool per zone bracket.

const DATA_PATH: String = "res://data/floors_1_20.json"

## Pacing multipliers (tuned headlessly in tests/tuning): the authored JSON
## templates are raw stat blocks; the Godot raids last 3-minute-ish so enemy
## health pools are scaled up while attack is tempered so heroes do not evaporate.
const AUTHORED_HP_PACE: float = 10.2
const AUTHORED_ATTACK_PACE: float = 0.53
const BOSS_HP_MULT: float = 1.08
const BOSS_ATTACK_MULT: float = 1.12
const PROCEDURAL_HP_PACE: float = 3.5
const PROCEDURAL_ATTACK_PACE: float = 0.62
const DEFENSE_PACE: float = 0.85
const MAX_AUTHORED_FLOOR: int = 20
const FLOOR_SCALE_PER_FLOOR: float = 0.09
const DIFFICULTY_MULTIPLIERS: Dictionary = {"Standard": 1.0, "Hardcore": 1.25, "Unmeasurable": 1.45}

## Zone brackets 1..10 (zone 1-2 are the authored floors 1-20).
const ZONE_NAMES: Dictionary = {
	1: "Goblin Frontier",
	2: "Sunken Ruin",
	3: "Frozen Bastion",
	4: "Cinder Foundry",
	5: "Clockwork Labyrinth",
	6: "Abyssal Mire",
	7: "Skyward Sanctum",
	8: "Blood Coliseum",
	9: "Void Fracture",
	10: "Moebius Throne",
}

const ZONE_TEMPLATES: Dictionary = {
	1: {"trash": ["goblin_scout", "goblin_archer", "goblin_shaman"], "elite": "hobgoblin_brute", "boss": "hobgoblin_chieftain"},
	2: {"trash": ["venom_spitter", "drake_hatchling", "rune_sentinel"], "elite": "rune_sentinel", "boss": "drake_matriarch"},
	3: {"trash": ["goblin_archer", "rune_sentinel", "goblin_scout"], "elite": "rune_sentinel", "boss": "hobgoblin_warlord"},
	4: {"trash": ["drake_hatchling", "venom_spitter", "goblin_shaman"], "elite": "drake_hatchling", "boss": "drake_matriarch"},
	5: {"trash": ["rune_sentinel", "goblin_archer", "hobgoblin_brute"], "elite": "hobgoblin_brute", "boss": "hobgoblin_warlord"},
	6: {"trash": ["venom_spitter", "drake_hatchling", "goblin_shaman"], "elite": "venom_spitter", "boss": "drake_matriarch"},
	7: {"trash": ["rune_sentinel", "goblin_archer", "drake_hatchling"], "elite": "rune_sentinel", "boss": "hobgoblin_warlord"},
	8: {"trash": ["hobgoblin_brute", "goblin_scout", "goblin_shaman"], "elite": "hobgoblin_brute", "boss": "drake_matriarch"},
	9: {"trash": ["rune_sentinel", "venom_spitter", "drake_hatchling"], "elite": "rune_sentinel", "boss": "hobgoblin_warlord"},
	10: {"trash": ["rune_sentinel", "hobgoblin_brute", "venom_spitter"], "elite": "hobgoblin_brute", "boss": "half_black_dragon"},
}

static var _templates_cache: Dictionary = {}


static func zone_index_for_floor(floor_number: int) -> int:
	return clampi(int((clampi(floor_number, 1, 100) - 1) / 10) + 1, 1, 10)


static func zone_name_for_floor(floor_number: int) -> String:
	return str(ZONE_NAMES.get(zone_index_for_floor(floor_number), "Goblin Frontier"))


## Template dictionary from res://data/floors_1_20.json: {template_id: {...}}.
## Each entry is augmented with "template": id.
static func load_templates() -> Dictionary:
	if not _templates_cache.is_empty():
		return _templates_cache
	if not FileAccess.file_exists(DATA_PATH):
		return _templates_cache
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not (parsed is Dictionary):
		return _templates_cache
	var monsters: Variant = (parsed as Dictionary).get("monsters", {})
	if not (monsters is Dictionary):
		return _templates_cache
	var out: Dictionary = {}
	for key in (monsters as Dictionary).keys():
		var tid: String = str(key)
		var src: Variant = (monsters as Dictionary)[key]
		if not (src is Dictionary):
			continue
		var entry: Dictionary = (src as Dictionary).duplicate(true)
		entry["template"] = tid
		entry["max_hp"] = float(entry.get("max_hp", 50.0))
		entry["attack"] = float(entry.get("attack", 8.0))
		entry["defense"] = float(entry.get("defense", 2.0))
		entry["speed"] = float(entry.get("speed", 2.0))
		entry["attack_range"] = float(entry.get("attack_range", 1.5))
		entry["attack_interval"] = float(entry.get("attack_interval", 1.5))
		entry["star"] = int(entry.get("star", 1))
		entry["xp"] = int(entry.get("xp", 10))
		entry["gold"] = int(entry.get("gold", 5))
		out[tid] = entry
	_templates_cache = out
	return _templates_cache


static func template_name(template_id: String) -> String:
	var templates: Dictionary = load_templates()
	if templates.has(template_id):
		return str((templates[template_id] as Dictionary).get("name", template_id))
	return template_id


static func difficulty_multiplier(difficulty: String) -> float:
	if DIFFICULTY_MULTIPLIERS.has(difficulty):
		return float(DIFFICULTY_MULTIPLIERS[difficulty])
	return 1.0


## Gentle growth for procedural floors; authored floors 1-20 stay at 1.0.
static func floor_scale(floor_number: int) -> float:
	if floor_number <= MAX_AUTHORED_FLOOR:
		return 1.0
	return 1.0 + float(floor_number - MAX_AUTHORED_FLOOR) * FLOOR_SCALE_PER_FLOOR


## Template pools per zone bracket 1..10: {"trash": [ids], "elite": id, "boss": id}.
static func procedural_template_ids(zone_index: int) -> Dictionary:
	var clamped: int = clampi(zone_index, 1, 10)
	var src: Dictionary = ZONE_TEMPLATES.get(clamped, ZONE_TEMPLATES[1]) as Dictionary
	return {
		"trash": (src.get("trash", []) as Array).duplicate(),
		"elite": str(src.get("elite", "hobgoblin_brute")),
		"boss": str(src.get("boss", "hobgoblin_chieftain")),
	}


static func _fallback_template(template_id: String, floor_number: int, index: int) -> Dictionary:
	var templates: Dictionary = load_templates()
	if templates.is_empty():
		return {
			"template": template_id,
			"name": template_id.capitalize(),
			"kind": "unknown",
			"max_hp": 50.0,
			"attack": 8.0,
			"defense": 2.0,
			"speed": 2.0,
			"attack_range": 1.5,
			"attack_interval": 1.5,
			"star": 1,
			"xp": 10,
			"gold": 5,
		}
	var zone: int = zone_index_for_floor(floor_number)
	var pool: Dictionary = procedural_template_ids(zone)
	var trash: Array = pool.get("trash", [])
	var pick: String = str(trash[index % maxi(1, trash.size())]) if not trash.is_empty() else "goblin_scout"
	if templates.has(pick):
		return templates[pick] as Dictionary
	return templates[templates.keys()[0]] as Dictionary


## Builds one scaled enemy definition.
## Returns {"template","name","kind","max_hp","attack","defense","speed",
##          "attack_range","attack_interval","star","xp","gold","is_boss",
##          "dragon","cleave","poison","floor"}.
static func build_enemy(template_id: String, floor_number: int, difficulty: String, index: int) -> Dictionary:
	var floor_clamped: int = clampi(floor_number, 1, 100)
	var templates: Dictionary = load_templates()
	var t: Dictionary
	if templates.has(template_id):
		t = templates[template_id] as Dictionary
	else:
		t = _fallback_template(template_id, floor_clamped, index)
		template_id = str(t.get("template", template_id))
	var diff_mult: float = difficulty_multiplier(difficulty)
	var authored: bool = floor_clamped <= MAX_AUTHORED_FLOOR
	var scale: float = diff_mult * floor_scale(floor_clamped)
	var hp_pace: float = AUTHORED_HP_PACE if authored else PROCEDURAL_HP_PACE
	var atk_pace: float = AUTHORED_ATTACK_PACE if authored else PROCEDURAL_ATTACK_PACE
	var is_boss_template: bool = bool(t.get("boss", false))
	if is_boss_template:
		hp_pace *= BOSS_HP_MULT
		atk_pace *= BOSS_ATTACK_MULT
	var max_hp: float = maxf(1.0, round(float(t.get("max_hp", 50.0)) * scale * hp_pace))
	var attack: float = maxf(1.0, round(float(t.get("attack", 8.0)) * scale * atk_pace * 100.0) / 100.0)
	var defense: float = round(float(t.get("defense", 2.0)) * diff_mult * DEFENSE_PACE * 100.0) / 100.0
	return {
		"template": template_id,
		"name": str(t.get("name", template_id)),
		"kind": str(t.get("kind", "goblin")),
		"max_hp": max_hp,
		"attack": attack,
		"defense": defense,
		"speed": float(t.get("speed", 2.0)),
		"attack_range": float(t.get("attack_range", 1.5)),
		"attack_interval": float(t.get("attack_interval", 1.5)),
		"star": int(t.get("star", 1)),
		"xp": int(round(float(t.get("xp", 10)) * (scale if not authored else diff_mult))),
		"gold": int(round(float(t.get("gold", 5)) * (scale if not authored else diff_mult))),
		"is_boss": bool(t.get("boss", false)),
		"dragon": bool(t.get("dragon", false)),
		"cleave": bool(t.get("cleave", false)),
		"poison": bool(t.get("poison", false)),
		"floor": floor_clamped,
	}
