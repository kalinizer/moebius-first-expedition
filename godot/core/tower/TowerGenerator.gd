class_name TowerGenerator
extends RefCounted
## Builds every FloorBlueprint of the 100-floor tower:
##  - Floors 1-20 are authored in res://data/floors_1_20.json (Floors 1-3 are
##    the Prototype 0.1 gate: two Annihilation skirmishes then the Chieftain).
##  - Floors 21-100 are procedural: 8 zone brackets of 10 floors, a boss every
##    10th floor, an elite every 5th, rotating mission modes, bracket hazards,
##    scaled rewards/drops and a connected room navigation graph.
##
## enemy_squad_definitions are GROUPED entries:
##     [{"template": String, "count": int, "is_boss": bool}, ...]
## The total enemy count is the sum of "count"; CombatSimulator expands them.

const DATA_PATH: String = "res://data/floors_1_20.json"
const MIN_FLOOR: int = 1
const MAX_FLOOR: int = 100
const MAX_AUTHORED_FLOOR: int = 20
const ROTATION: Array[String] = ["Annihilation", "Siege", "Escort", "Infiltration"]
const MAX_ROOMS: int = 8

const ZONE_INFO: Dictionary = {
	3: {"name": "Frozen Bastion", "hazard": "blizzard", "biome": "Frozen Bastion"},
	4: {"name": "Cinder Foundry", "hazard": "magma", "biome": "Cinder Foundry"},
	5: {"name": "Clockwork Labyrinth", "hazard": "shifting_walls", "biome": "Clockwork Labyrinth"},
	6: {"name": "Abyssal Mire", "hazard": "abyssal_pressure", "biome": "Abyssal Mire"},
	7: {"name": "Skyward Sanctum", "hazard": "narrow_bridges", "biome": "Skyward Sanctum"},
	8: {"name": "Blood Coliseum", "hazard": "crowd_frenzy", "biome": "Blood Coliseum"},
	9: {"name": "Void Fracture", "hazard": "reality_warp", "biome": "Void Fracture"},
	10: {"name": "Moebius Throne", "hazard": "celestial_guardians", "biome": "Moebius Throne"},
}

const STONE_ROTATION: Array[String] = ["lower_fire_stone", "lower_water_stone", "lower_wind_stone"]
const MODE_TIME_LIMITS: Dictionary = {
	"Annihilation": 170.0,
	"Siege": 200.0,
	"Escort": 190.0,
	"Infiltration": 150.0,
	"Boss": 220.0,
}

static var _authored_data: Dictionary = {}

var difficulty: String = "Standard"
var _cache: Dictionary = {}


func _init() -> void:
	setup("Standard")


func setup(p_difficulty: String = "Standard") -> void:
	difficulty = p_difficulty if SeedManager.DIFFICULTIES.has(p_difficulty) else SeedManager.DIFFICULTY_STANDARD
	_cache.clear()


static func _load_authored() -> Dictionary:
	if not _authored_data.is_empty():
		return _authored_data
	if not FileAccess.file_exists(DATA_PATH):
		return _authored_data
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not (parsed is Dictionary):
		return _authored_data
	_authored_data = parsed as Dictionary
	return _authored_data


## Cached FloorBlueprint for floor 1..100 (clamped).
func get_floor(floor_number: int) -> FloorBlueprint:
	var f: int = clampi(floor_number, MIN_FLOOR, MAX_FLOOR)
	if _cache.has(f):
		return _cache[f] as FloorBlueprint
	var bp: FloorBlueprint = _build_authored(f) if f <= MAX_AUTHORED_FLOOR else _build_procedural(f)
	_cache[f] = bp
	return bp


func get_authored_floor(floor_number: int) -> Dictionary:
	var data: Dictionary = _load_authored()
	var list: Variant = data.get("floors", [])
	if list is Array:
		for entry in list:
			if entry is Dictionary and int((entry as Dictionary).get("floor_number", 0)) == floor_number:
				return entry as Dictionary
	return {}


func _build_authored(f: int) -> FloorBlueprint:
	var bp := FloorBlueprint.new()
	bp.floor_number = f
	bp.difficulty_tag = difficulty
	var data: Dictionary = _load_authored()
	var src: Dictionary = get_authored_floor(f)
	if src.is_empty():
		return _build_procedural(f, bp)
	var templates: Dictionary = MonsterFactory.load_templates()
	var boss_template: String = str(src.get("boss", ""))
	bp.floor_title = str(src.get("title", "Floor %d" % f))
	bp.zone_name = str(src.get("zone", "Goblin Frontier"))
	bp.biome_type = str(src.get("biome", bp.zone_name))
	bp.zone_index = MonsterFactory.zone_index_for_floor(f)
	bp.mission_mode = str(src.get("mission_mode", "Annihilation"))
	bp.hazard_tag = str(src.get("hazard_tag", "none"))
	bp.time_limit_sec = maxf(1.0, float(src.get("time_limit_sec", 180.0)))
	bp.room_count = clampi(int(src.get("room_count", 4)), 2, MAX_ROOMS)

	var squads: Array[Dictionary] = []
	for raw in (src.get("enemies", []) as Array):
		if not (raw is Dictionary):
			continue
		var enemy: Dictionary = raw as Dictionary
		var tid: String = str(enemy.get("template", ""))
		var count: int = maxi(1, int(enemy.get("count", 1)))
		if tid == "":
			continue
		var is_boss_entry: bool = tid == boss_template
		if not is_boss_entry and templates.has(tid):
			is_boss_entry = false
		squads.append({"template": tid, "count": count, "is_boss": is_boss_entry})
	# Resolve boss template if the data omitted the explicit "boss" key.
	if boss_template == "" and bp.mission_mode == "Boss":
		for entry in squads:
			var tid2: String = str(entry.get("template", ""))
			if templates.has(tid2) and bool((templates[tid2] as Dictionary).get("boss", false)):
				boss_template = tid2
				entry["is_boss"] = true
				break
	bp.enemy_squad_definitions = squads
	bp.is_boss_floor = boss_template != ""
	if bp.is_boss_floor:
		bp.mission_mode = "Boss"
		bp.boss_definition = MonsterFactory.build_enemy(boss_template, f, difficulty, 0)
	else:
		bp.boss_definition = {}

	var rewards_raw: Dictionary = src.get("rewards", {}) if src.get("rewards", {}) is Dictionary else {}
	bp.rewards = {
		"gold": int(rewards_raw.get("gold", 120 + f * 20)),
		"xp": int(rewards_raw.get("xp", 40 + f * 8)),
		"gems": int(rewards_raw.get("gems", 0)),
	}
	bp.drops = _parse_drops(src.get("drops", []), f)
	var nav: Dictionary = _build_nav(f, bp.room_count, bp.is_boss_floor)
	bp.room_nav_graph = nav["graph"]
	bp.navigation_path = nav["path"]
	return bp


func _build_procedural(f: int, existing: FloorBlueprint = null) -> FloorBlueprint:
	var bp: FloorBlueprint = existing if existing != null else FloorBlueprint.new()
	bp.floor_number = f
	bp.difficulty_tag = difficulty
	var zone_index: int = MonsterFactory.zone_index_for_floor(f)
	var zone: Dictionary = ZONE_INFO.get(zone_index, ZONE_INFO[3]) as Dictionary
	var zone_name: String = str(zone.get("name", "Frozen Bastion"))
	var pool: Dictionary = MonsterFactory.procedural_template_ids(zone_index)
	var trash: Array = pool.get("trash", ["goblin_scout"])
	var elite_id: String = str(pool.get("elite", "hobgoblin_brute"))
	var boss_id: String = str(pool.get("boss", "hobgoblin_warlord"))
	var is_boss: bool = f % 10 == 0
	var is_elite: bool = (f % 5 == 0) and not is_boss
	var mode: String = "Boss" if is_boss else ROTATION[(f - MAX_AUTHORED_FLOOR - 1) % ROTATION.size()]

	bp.zone_name = zone_name
	bp.zone_index = zone_index
	bp.biome_type = str(zone.get("biome", zone_name))
	bp.hazard_tag = str(zone.get("hazard", "none"))
	bp.mission_mode = mode
	bp.is_boss_floor = is_boss
	bp.time_limit_sec = float(MODE_TIME_LIMITS.get(mode, 170.0))
	if is_elite:
		bp.floor_title = "%s Elite %d" % [zone_name, f]
	elif is_boss:
		bp.floor_title = "%s — %s" % [zone_name, MonsterFactory.template_name(boss_id)]
	else:
		bp.floor_title = "%s %d" % [zone_name, f]

	# Squad composition.
	var squads: Array[Dictionary] = []
	var base_n: int = clampi(3 + int((f - MAX_AUTHORED_FLOOR) / 14), 3, 7)
	if mode == "Infiltration":
		base_n = maxi(3, base_n - 1)
	if is_boss:
		squads.append({"template": boss_id, "count": 1, "is_boss": true})
		squads.append({"template": elite_id, "count": 2, "is_boss": false})
		bp.boss_definition = MonsterFactory.build_enemy(boss_id, f, difficulty, 0)
		bp.room_count = clampi(6 + (f % 2), 6, MAX_ROOMS)
	elif is_elite:
		squads.append({"template": elite_id, "count": 1, "is_boss": false})
		var rest: int = maxi(2, base_n - 1)
		var first: int = int(ceil(float(rest) * 2.0 / 3.0))
		squads.append({"template": str(trash[0]), "count": first, "is_boss": false})
		if rest - first > 0:
			squads.append({"template": str(trash[trash.size() - 1]), "count": rest - first, "is_boss": false})
		bp.boss_definition = {}
		bp.room_count = clampi(5 + (f % 2), 4, MAX_ROOMS)
	else:
		for i in range(trash.size()):
			var count_i: int = base_n / trash.size()
			if i < base_n % trash.size():
				count_i += 1
			if count_i > 0:
				squads.append({"template": str(trash[i]), "count": count_i, "is_boss": false})
		bp.boss_definition = {}
		bp.room_count = clampi(4 + (f % 3), 4, MAX_ROOMS)
	if squads.is_empty():
		squads.append({"template": "goblin_scout", "count": 3, "is_boss": false})
	bp.enemy_squad_definitions = squads

	# Rewards and drops scale with floor; bosses and elites pay more.
	var reward_mult: float = 2.2 if is_boss else (1.4 if is_elite else 1.0)
	var gold: int = int(round((70.0 + 18.0 * float(f)) * reward_mult))
	var xp: int = int(round((30.0 + 9.0 * float(f)) * reward_mult))
	var gems: int = 0
	if is_boss:
		gems = 20 + int(f / 5)
	elif is_elite:
		gems = 5
	bp.rewards = {"gold": gold, "xp": xp, "gems": gems}

	var drops: Array[Dictionary] = []
	var stone_a: String = STONE_ROTATION[f % 3]
	var stone_b: String = STONE_ROTATION[(f + 1) % 3]
	if is_boss:
		drops.append({"item": "lower_attribute_stone", "chance": 0.8})
		drops.append({"item": "drake_scale", "chance": 0.7})
		drops.append({"item": "lower_wind_stone", "chance": 0.5})
	elif is_elite:
		drops.append({"item": "lower_attribute_stone", "chance": 0.35})
		drops.append({"item": "drake_scale", "chance": 0.4})
		drops.append({"item": stone_a, "chance": 0.5})
	else:
		drops.append({"item": stone_a, "chance": 0.5})
		drops.append({"item": stone_b, "chance": 0.4})
	bp.drops = drops

	var nav: Dictionary = _build_nav(f, bp.room_count, is_boss)
	bp.room_nav_graph = nav["graph"]
	bp.navigation_path = nav["path"]
	return bp


static func _parse_drops(raw: Variant, floor_number: int) -> Array[Dictionary]:
	var drops: Array[Dictionary] = []
	if raw is Array:
		for entry in raw:
			if entry is Dictionary:
				var item: String = str((entry as Dictionary).get("item", ""))
				if item != "":
					drops.append({"item": item, "chance": clampf(float((entry as Dictionary).get("chance", 0.5)), 0.0, 1.0)})
	if drops.is_empty():
		drops.append({"item": STONE_ROTATION[floor_number % 3], "chance": 0.5})
	return drops


## Connected room navigation graph: spanning tree over rooms 1..room_count plus
## a few extra corridors. navigation_path is the BFS shortest path from spawn 1
## to the objective/boss room (last id).
static func _build_nav(floor_number: int, room_count: int, is_boss_floor: bool) -> Dictionary:
	var n: int = clampi(room_count, 2, MAX_ROOMS)
	var stream: DeterministicStream = SeedManager.get_stream("TOWER_NAV", floor_number)
	var rooms: Array = []
	for id in range(1, n + 1):
		var kind: String = "combat"
		if id == 1:
			kind = "spawn"
		elif id == n:
			kind = "boss" if is_boss_floor else "objective"
		else:
			var roll: int = stream.pick_index(6)
			match roll:
				0:
					kind = "combat"
				1:
					kind = "elite"
				2:
					kind = "hazard"
				3:
					kind = "treasure"
				4:
					kind = "rest"
				_:
					kind = "combat"
		rooms.append({"id": id, "kind": kind})
	var edges: Array = []
	var edge_set: Dictionary = {}
	for id in range(2, n + 1):
		var parent: int = stream.next_int(1, id - 1)
		_add_edge(edges, edge_set, parent, id)
	var extra_count: int = 1 + stream.next_int(0, 2)
	for k in range(extra_count):
		var a: int = stream.next_int(1, n)
		var b: int = stream.next_int(1, n)
		if a != b:
			_add_edge(edges, edge_set, a, b)
	var adjacency: Dictionary = {}
	for id in range(1, n + 1):
		adjacency[id] = []
	for edge in edges:
		var pair: Array = edge as Array
		(adjacency[int(pair[0])] as Array).append(int(pair[1]))
		(adjacency[int(pair[1])] as Array).append(int(pair[0]))
	for id in adjacency.keys():
		(adjacency[id] as Array).sort()
	# BFS shortest path from 1 to n.
	var parent_of: Dictionary = {1: 0}
	var queue: Array[int] = [1]
	var head: int = 0
	while head < queue.size():
		var current: int = queue[head]
		head += 1
		if current == n:
			break
		for nxt in (adjacency.get(current, []) as Array):
			var ni: int = int(nxt)
			if not parent_of.has(ni):
				parent_of[ni] = current
				queue.append(ni)
	var path: Array[int] = []
	if parent_of.has(n):
		var cursor: int = n
		while cursor != 0:
			path.append(cursor)
			cursor = int(parent_of[cursor])
		path.reverse()
	else:
		# Spanning tree guarantees connectivity; this is a defensive fallback.
		path = [1, n]
	var graph: Dictionary = {"rooms": rooms, "edges": edges, "spawn": 1, "objective": n}
	return {"graph": graph, "path": path}


static func _add_edge(edges: Array, edge_set: Dictionary, a: int, b: int) -> void:
	if a == b:
		return
	var lo: int = mini(a, b)
	var hi: int = maxi(a, b)
	var key: String = "%d-%d" % [lo, hi]
	if edge_set.has(key):
		return
	edge_set[key] = true
	edges.append([lo, hi])
