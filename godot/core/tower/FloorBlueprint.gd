class_name FloorBlueprint
extends RefCounted
## Generated floor description consumed by CombatSimulator and the Tower UI.

const MISSION_MODES: Array[String] = ["Annihilation", "Siege", "Escort", "Infiltration", "Boss"]

var floor_number: int = 1
var biome_type: String = "Goblin Frontier"
var mission_mode: String = "Annihilation"
var hazard_tag: String = ""
var time_limit_sec: float = 180.0
var enemy_squad_definitions: Array[Dictionary] = []
var room_nav_graph: Dictionary = {}

# Additive fields.
var floor_title: String = ""
var zone_name: String = ""
var zone_index: int = 0
var is_boss_floor: bool = false
var boss_definition: Dictionary = {}
var rewards: Dictionary = {} # {"gold": int, "xp": int, "gems": int}
var drops: Array[Dictionary] = [] # [{"item": String, "chance": float}]
var room_count: int = 0
var navigation_path: Array[int] = [] # ordered room ids: spawn ... objective/boss
var difficulty_tag: String = "Standard"


func to_dict() -> Dictionary:
	return {
		"floor_number": floor_number,
		"biome_type": biome_type,
		"mission_mode": mission_mode,
		"hazard_tag": hazard_tag,
		"time_limit_sec": time_limit_sec,
		"enemy_squad_definitions": enemy_squad_definitions.duplicate(true),
		"room_nav_graph": room_nav_graph.duplicate(true),
		"floor_title": floor_title,
		"zone_name": zone_name,
		"zone_index": zone_index,
		"is_boss_floor": is_boss_floor,
		"boss_definition": boss_definition.duplicate(true),
		"rewards": rewards.duplicate(true),
		"drops": drops.duplicate(true),
		"room_count": room_count,
		"navigation_path": navigation_path.duplicate(),
		"difficulty_tag": difficulty_tag,
	}
