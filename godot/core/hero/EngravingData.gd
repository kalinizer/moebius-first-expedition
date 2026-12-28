class_name EngravingData
extends RefCounted
## Dormant / awakened engravings loaded from res://data/engravings.json and
## cached by id. Rolls are deterministic: random_id() consumes the caller's
## stream, weighting grade by star rank (S rare at 1★, common at 6★–7★).
##
## Instances returned by load_all()/get_engraving() are a shared read-only
## registry; use to_dict() when a mutable copy is needed.

const DATA_PATH: String = "res://data/engravings.json"
const GRADES: Array[String] = ["C", "B", "A", "S"]
const GRADE_ORDER: Array[String] = ["C", "B", "A", "S"]
const MIN_STARS: int = 1
const MAX_STARS: int = 7

## Grade probability weights per star rank (1★..7★ index = stars - 1).
## Each row sums to 1.0; higher stars shift mass from C/B toward A/S.
const GRADE_WEIGHTS_BY_STAR: Array = [
	{"S": 0.01, "A": 0.09, "B": 0.30, "C": 0.60},
	{"S": 0.03, "A": 0.17, "B": 0.35, "C": 0.45},
	{"S": 0.08, "A": 0.26, "B": 0.38, "C": 0.28},
	{"S": 0.15, "A": 0.35, "B": 0.35, "C": 0.15},
	{"S": 0.28, "A": 0.42, "B": 0.25, "C": 0.05},
	{"S": 0.40, "A": 0.45, "B": 0.15, "C": 0.00},
	{"S": 0.50, "A": 0.45, "B": 0.05, "C": 0.00},
]

static var _cache: Dictionary = {}

var id: String = ""
var name: String = ""
var grade: String = ""
var trigger_tags: Array[String] = []
var effects: Dictionary = {}
var description: String = ""


## All engravings keyed by id. Parsed once from res://data/engravings.json.
static func load_all() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	if not FileAccess.file_exists(DATA_PATH):
		return _cache
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not (parsed is Dictionary):
		return _cache
	var entries: Variant = (parsed as Dictionary).get("engravings", [])
	if not (entries is Array):
		return _cache
	for entry in entries:
		if entry is Dictionary:
			var engraving: EngravingData = EngravingData.from_dict(entry)
			if engraving.id != "":
				_cache[engraving.id] = engraving
	return _cache


## Looks up one engraving by id; null when unknown.
static func get_engraving(engraving_id: String) -> EngravingData:
	var all: Dictionary = load_all()
	if not all.has(engraving_id):
		return null
	return all[engraving_id] as EngravingData


## Display name for an engraving id; "" when unknown.
static func name_of(engraving_id: String) -> String:
	var engraving: EngravingData = get_engraving(engraving_id)
	if engraving == null:
		return ""
	return engraving.name


## Grade weights for a star rank (clamped to 1★..7★). Returns a fresh copy:
## {"S": float, "A": float, "B": float, "C": float}.
static func grade_weights_for_star(stars: int) -> Dictionary:
	var index: int = clampi(stars, MIN_STARS, MAX_STARS) - 1
	var row: Dictionary = GRADE_WEIGHTS_BY_STAR[index]
	return {
		"S": float(row["S"]),
		"A": float(row["A"]),
		"B": float(row["B"]),
		"C": float(row["C"]),
	}


## Rolls an engraving id from the caller's stream, weighted by grade for the
## given star rank. Consumes one weighted roll plus one uniform pick.
static func random_id(stream: DeterministicStream, stars: int) -> String:
	var all: Dictionary = load_all()
	if all.is_empty():
		return ""
	var weights: Dictionary = grade_weights_for_star(stars)
	var weight_list: Array = []
	for grade in GRADE_ORDER:
		weight_list.append(float(weights.get(grade, 0.0)))
	var grade_index: int = stream.weighted_index(weight_list)
	var grade: String = GRADE_ORDER[grade_index] if grade_index >= 0 else "C"

	var pool: Array[String] = []
	for key in all.keys():
		var engraving: EngravingData = all[key] as EngravingData
		if engraving != null and engraving.grade == grade:
			pool.append(str(key))
	if pool.is_empty():
		for key in all.keys():
			pool.append(str(key))
	pool.sort()
	var pick: int = stream.pick_index(pool.size())
	if pick < 0:
		return ""
	return pool[pick]


func to_dict() -> Dictionary:
	var tags: Array[String] = []
	for tag in trigger_tags:
		tags.append(tag)
	return {
		"id": id,
		"name": name,
		"grade": grade,
		"trigger_tags": tags,
		"effects": effects.duplicate(true),
		"description": description,
	}


static func from_dict(data: Dictionary) -> EngravingData:
	var engraving := EngravingData.new()
	engraving.id = str(data.get("id", ""))
	engraving.name = str(data.get("name", ""))
	engraving.grade = str(data.get("grade", "C")).to_upper()
	engraving.trigger_tags = []
	var raw_tags: Variant = data.get("trigger_tags", [])
	if raw_tags is Array:
		for tag in raw_tags:
			engraving.trigger_tags.append(str(tag))
	var raw_effects: Variant = data.get("effects", {})
	if raw_effects is Dictionary:
		engraving.effects = (raw_effects as Dictionary).duplicate(true)
	else:
		engraving.effects = {}
	engraving.description = str(data.get("description", ""))
	return engraving
