class_name CitadelState
extends RefCounted
## Persistent state of the Master's three-terrace settlement (Prototype 0.1).
## Hosts only living heroes: the dead and the sacrificed are removed forever.

const STARTING_GOLD: int = 5000
const STARTING_GEMS: int = 1500
const STARTING_ATTRIBUTE_STONES: int = 3
const STARTING_ROSTER_SIZE: int = 5
const MAX_MASTER_LEVEL: int = 20

const FACILITIES_PATH: String = "res://data/facilities.json"
const VALID_STATIONS: Array[String] = ["idle", "training", "smithy", "mess", "alchemy", "tactics", "infirmary"]
const DEFAULT_HOUSING_CAP: int = 8

const MATERIAL_KEYS: Array[String] = [
	"lower_fire_stone",
	"lower_water_stone",
	"lower_wind_stone",
	"lower_attribute_stone",
	"drake_scale",
	"tonic",
]

static var _facility_defs: Dictionary = {}
static var _facility_order: Array[String] = []

var difficulty: String = "Standard"
var gold: int = STARTING_GOLD
var gems: int = STARTING_GEMS
var attribute_stones: int = STARTING_ATTRIBUTE_STONES
var roster: Array[HeroData] = []
var facilities: Dictionary = {}
var materials: Dictionary = {}
var lobby_stress: float = 5.0
var master_level: int = 1
var renown: int = 0
var highest_floor: int = 0
var day: int = 1
var hour: float = 6.0
var synthesis_count: int = 0
var last_dispatch_in_world_hour: float = -999.0
## Set by CombatSimulator for the duration of an expedition so that
## SocialBondManager.on_hero_died can tell whether a death happened in a boss fight.
var current_expedition_is_boss: bool = false
## Free-form relation notes keyed by sorted hero-id pair (e.g. "jealous", "pact").
var relation_notes: Dictionary = {}

## Absolute in-world hour since the founding of the citadel (RiftRaidManager helper).
var clock_hours: float:
	get:
		return float((day - 1) * 24) + hour


func _init() -> void:
	setup("Standard")


func _current_in_world_hour() -> float:
	return clock_hours


static func _load_facility_defs() -> void:
	if not _facility_defs.is_empty():
		return
	if not FileAccess.file_exists(FACILITIES_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FACILITIES_PATH))
	if not (parsed is Dictionary):
		return
	var list: Variant = (parsed as Dictionary).get("facilities", [])
	if not (list is Array):
		return
	_facility_order.clear()
	for entry in list:
		if not (entry is Dictionary):
			continue
		var def: Dictionary = entry as Dictionary
		var id: String = str(def.get("id", ""))
		if id == "":
			continue
		_facility_defs[id] = def
		_facility_order.append(id)


func setup(p_difficulty: String = "Standard") -> void:
	difficulty = p_difficulty if SeedManager.DIFFICULTIES.has(p_difficulty) else SeedManager.DIFFICULTY_STANDARD
	_load_facility_defs()
	gold = STARTING_GOLD
	gems = STARTING_GEMS
	attribute_stones = STARTING_ATTRIBUTE_STONES
	roster = []
	lobby_stress = 5.0
	master_level = 1
	renown = 0
	highest_floor = 0
	day = 1
	hour = 6.0
	synthesis_count = 0
	last_dispatch_in_world_hour = -999.0
	current_expedition_is_boss = false
	relation_notes = {}
	facilities = {}
	for id in _facility_order:
		var def: Dictionary = _facility_defs[id]
		facilities[id] = 1 if bool(def.get("starter_built", false)) else 0
	materials = {}
	for key in MATERIAL_KEYS:
		materials[key] = 0


# --- Roster -----------------------------------------------------------------

func housing_cap() -> int:
	_load_facility_defs()
	var def: Dictionary = _facility_defs.get("rookie_barracks", {})
	var cap_list: Array = []
	var effects: Variant = def.get("effects", {})
	if def.has("capacity_by_level"):
		cap_list = def.get("capacity_by_level", [])
	elif effects is Dictionary and (effects as Dictionary).has("capacity_by_level"):
		cap_list = (effects as Dictionary).get("capacity_by_level", [])
	if cap_list.is_empty():
		return DEFAULT_HOUSING_CAP
	var level: int = facility_level("rookie_barracks")
	var index: int = clampi(level - 1, 0, cap_list.size() - 1)
	return int(cap_list[index])


func living_count() -> int:
	var count: int = 0
	for hero in roster:
		if hero != null and hero.alive:
			count += 1
	return count


func get_hero(hero_id: String) -> HeroData:
	for hero in roster:
		if hero != null and hero.hero_id == hero_id:
			return hero
	return null


func add_hero(hero: HeroData) -> bool:
	if hero == null or not hero.alive:
		return false
	if get_hero(hero.hero_id) != null:
		return false
	if living_count() >= housing_cap():
		return false
	roster.append(hero)
	EventBus.state_changed.emit()
	return true


func remove_hero(hero_id: String) -> HeroData:
	for i in range(roster.size()):
		var hero: HeroData = roster[i]
		if hero != null and hero.hero_id == hero_id:
			roster.remove_at(i)
			EventBus.state_changed.emit()
			return hero
	return null


func kill_hero(hero: HeroData, floor_number: int, killer: String) -> void:
	if hero == null:
		return
	hero.alive = false
	hero.death_floor = floor_number
	hero.killer_name = killer
	for i in range(roster.size() - 1, -1, -1):
		if roster[i] == hero or (roster[i] != null and roster[i].hero_id == hero.hero_id):
			roster.remove_at(i)
	EventBus.hero_died.emit(hero, floor_number, killer)
	EventBus.state_changed.emit()


# --- Facilities -------------------------------------------------------------

func facility_level(id: String) -> int:
	return int(facilities.get(id, 0))


func facility_max_level(id: String) -> int:
	_load_facility_defs()
	var def: Dictionary = _facility_defs.get(id, {})
	if def.is_empty():
		return 0
	var proto_cap: int = int(def.get("prototype_max_level", 5))
	var hard_cap: int = int(def.get("max_level", 5))
	return clampi(proto_cap, 0, hard_cap)


func facility_upgrade_cost(id: String) -> int:
	_load_facility_defs()
	var def: Dictionary = _facility_defs.get(id, {})
	if def.is_empty():
		return 0
	var level: int = facility_level(id)
	if level >= facility_max_level(id):
		return 0
	if level == 0:
		return int(def.get("build_cost", 0))
	return int(def.get("upgrade_cost_base", 0)) * level


func upgrade_facility(facility_id: String) -> Dictionary:
	_load_facility_defs()
	if not _facility_defs.has(facility_id):
		return {"ok": false, "reason": "Unknown hall.", "cost": 0, "level": 0}
	var def: Dictionary = _facility_defs[facility_id]
	var level: int = facility_level(facility_id)
	var max_level: int = facility_max_level(facility_id)
	var display_name: String = str(def.get("name", facility_id))
	if bool(def.get("expansion_only", false)) or max_level <= 0:
		return {"ok": false, "reason": "%s is a post-prototype expansion." % display_name, "cost": 0, "level": level}
	if level >= max_level:
		return {"ok": false, "reason": "%s is at prototype cap (level %d)." % [display_name, max_level], "cost": 0, "level": level}
	var req: int = int(def.get("requires_master_level", 0))
	if req > 0 and master_level < req:
		return {"ok": false, "reason": "%s needs Master Level %d." % [display_name, req], "cost": 0, "level": level}
	var cost: int = facility_upgrade_cost(facility_id)
	if gold < cost:
		return {"ok": false, "reason": "Need %d gold to raise %s." % [cost, display_name], "cost": cost, "level": level}
	gold -= cost
	facilities[facility_id] = level + 1
	EventBus.state_changed.emit()
	return {"ok": true, "reason": "", "cost": cost, "level": level + 1}


# --- Assignments ------------------------------------------------------------

func assign_station(hero_id: String, station: String) -> Dictionary:
	var hero: HeroData = get_hero(hero_id)
	if hero == null or not hero.alive:
		return {"ok": false, "reason": "No such living hero."}
	if not VALID_STATIONS.has(station):
		return {"ok": false, "reason": "Unknown station: %s" % station}
	hero.station = station
	EventBus.state_changed.emit()
	return {"ok": true, "reason": ""}


func set_terrace(hero_id: String, terrace: int) -> Dictionary:
	var hero: HeroData = get_hero(hero_id)
	if hero == null or not hero.alive:
		return {"ok": false, "reason": "No such living hero."}
	if terrace < 1 or terrace > 3:
		return {"ok": false, "reason": "Terrace must be 1, 2 or 3."}
	hero.terrace = terrace
	EventBus.state_changed.emit()
	return {"ok": true, "reason": ""}


# --- Anti-softlock levy -----------------------------------------------------

## If the roster has collapsed below 3 heroes and the treasury cannot fund a
## pull, the Moebius grants one free, low-loyalty levy hero.
func trigger_emergency_levy_if_needed(summoner: MoebiusSummoner) -> HeroData:
	if summoner == null:
		return null
	if roster.size() >= 3 or gold >= 800:
		return null
	if living_count() >= housing_cap():
		return null
	var res: Dictionary = summoner.pull("normal", true)
	if not bool(res.get("ok", false)):
		return null
	var hero: HeroData = res.get("hero") as HeroData
	if hero == null:
		return null
	hero.loyalty = clampf(hero.loyalty - 25.0, 5.0, 35.0)
	hero.clamp_psych()
	hero.epithet = "Emergency Levy" if hero.epithet == "" else hero.epithet
	if not add_hero(hero):
		return null
	return hero


# --- Persistence ------------------------------------------------------------

func export_state() -> Dictionary:
	var hero_dicts: Array = []
	for hero in roster:
		if hero != null:
			hero_dicts.append(hero.to_dict())
	return {
		"difficulty": difficulty,
		"gold": gold,
		"gems": gems,
		"attribute_stones": attribute_stones,
		"roster": hero_dicts,
		"facilities": _string_int_dict(facilities),
		"materials": _string_int_dict(materials),
		"lobby_stress": lobby_stress,
		"master_level": master_level,
		"renown": renown,
		"highest_floor": highest_floor,
		"day": day,
		"hour": hour,
		"synthesis_count": synthesis_count,
		"last_dispatch_in_world_hour": last_dispatch_in_world_hour,
		"current_expedition_is_boss": current_expedition_is_boss,
		"relation_notes": relation_notes.duplicate(true),
	}


func import_state(data: Dictionary) -> bool:
	if data.is_empty():
		return false
	_load_facility_defs()
	var diff: String = str(data.get("difficulty", "Standard"))
	setup(diff)
	gold = int(data.get("gold", STARTING_GOLD))
	gems = int(data.get("gems", STARTING_GEMS))
	attribute_stones = int(data.get("attribute_stones", STARTING_ATTRIBUTE_STONES))
	lobby_stress = float(data.get("lobby_stress", 5.0))
	master_level = int(data.get("master_level", 1))
	renown = int(data.get("renown", 0))
	highest_floor = int(data.get("highest_floor", 0))
	day = int(data.get("day", 1))
	hour = float(data.get("hour", 6.0))
	synthesis_count = int(data.get("synthesis_count", 0))
	last_dispatch_in_world_hour = float(data.get("last_dispatch_in_world_hour", -999.0))
	current_expedition_is_boss = bool(data.get("current_expedition_is_boss", false))
	var raw_facilities: Variant = data.get("facilities", {})
	if raw_facilities is Dictionary:
		for key in (raw_facilities as Dictionary).keys():
			facilities[str(key)] = int((raw_facilities as Dictionary)[key])
	var raw_materials: Variant = data.get("materials", {})
	if raw_materials is Dictionary:
		for key in (raw_materials as Dictionary).keys():
			materials[str(key)] = int((raw_materials as Dictionary)[key])
	for key in MATERIAL_KEYS:
		if not materials.has(key):
			materials[key] = 0
	relation_notes = {}
	var raw_notes: Variant = data.get("relation_notes", {})
	if raw_notes is Dictionary:
		for key in (raw_notes as Dictionary).keys():
			relation_notes[str(key)] = str((raw_notes as Dictionary)[key])
	roster = []
	var raw_roster: Variant = data.get("roster", [])
	if raw_roster is Array:
		for entry in raw_roster:
			if entry is Dictionary:
				var hero: HeroData = HeroData.from_dict(entry as Dictionary)
				if hero.alive:
					roster.append(hero)
	lobby_stress = clampf(lobby_stress, 0.0, 100.0)
	hour = fposmod(hour, 24.0)
	day = maxi(1, day)
	return true


static func _string_int_dict(source: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in source.keys():
		out[str(key)] = int(source[key])
	return out
