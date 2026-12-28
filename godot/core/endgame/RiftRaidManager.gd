class_name RiftRaidManager
extends RefCounted
## Post-prototype expansion scaffold: Crack of Time & Space — rival Masters,
## Rift raids and Trainee Dispatch contracts (GDD Parts II.5, XV.5, XX).
##
## Everything here is feature-gated OFF for Prototype 0.1:
##   is_unlocked()            -> false unless expansion_enabled and Master Lv 20+
##   can_dispatch_trainee()   -> locked reason while the gate is off
##   dispatch_trainee()       -> locked reason while the gate is off
##   start_rift_raid()        -> locked reason while the gate is off
##
## `expansion_enabled` defaults to PROTOTYPE_EXPANSION_ENABLED (false) and is
## exported/imported with the rest of the manager state. Tests flip it to
## exercise the unlocked guardrails; shipping code never does.
##
## Trainee Dispatch guardrails (anti infinite-currency loop):
##   - expansion unlocked (Master Level 20+)
##   - hero is alive, Lv. 15+, 2★ or higher (the Self-Aware Anomaly is allowed)
##   - one contract per 3 in-world days (72 in-world hours)
##   - the hero is permanently erased from the roster
##   - reward: 500 Gems
##
## Citadel access uses the CitadelState contract: gems, roster, master_level,
## clock_hours (absolute in-world hour since founding), get_hero(id),
## remove_hero(id) and last_dispatch_in_world_hour.

const PROTOTYPE_EXPANSION_ENABLED: bool = false
const UNLOCK_MASTER_LEVEL: int = 20
const TRAINEE_DISPATCH_GEMS: int = 500
const TRAINEE_MIN_LEVEL: int = 15
const TRAINEE_MIN_STAR: int = 2
const DISPATCH_INTERVAL_IN_WORLD_DAYS: int = 3
const DISPATCH_INTERVAL_IN_WORLD_HOURS: float = 72.0
const RIVAL_COUNT: int = 24
const RIFT_STREAM_TAG: String = "RIFT"
const LOCKED_REASON: String = "Crack of Time & Space unlocks at Master Level 20 (post-prototype expansion)"
const NO_DISPATCH_SENTINEL: float = -999.0
const COOLDOWN_EPSILON: float = 0.0001
const WORLD_HOURS_PER_DAY: float = 24.0

const DOCTRINES: Array[String] = [
	"P2W Tyrant",
	"Synthesis Grinder",
	"1★ Purist",
	"Tactician",
	"Cautious Veteran",
	"Whale Synthesis Abuser",
]

const RIVAL_HANDLES: Array[String] = [
	"Kael", "Mira", "Draven", "Sable", "Orin", "Yuna", "Talon", "Vesper",
	"Rook", "Liora", "Cassian", "Nyra", "Bram", "Iris", "Corvin", "Thessaly",
	"Juno", "Malik", "Seren", "Odo", "Vale", "Petra", "Ashby", "Rhea",
]

const RIVAL_TITLES: Array[String] = [
	"the Unbroken", "of Niflheimr", "of Unity", "the Ledger-King",
	"the Ash Steward", "the Ninefold", "the Quiet Blade", "the Star Broker",
	"the Chain-Master", "the Last Ranker", "the Hollow Crown", "the Dawn Chorus",
]

const RIVAL_EMBLEMS: Array[String] = [
	"Gilded Serpent", "Broken Crown", "Three-Fold Sun", "Iron Lattice",
	"Ashen Wing", "Twin Comet", "Silent Bell", "Crimson Gate",
	"Hollow Star", "Ninefold Chain", "Pale Lantern", "Void Anchor",
	"Shattered Ledger", "Thorned Moon", "Copper Mask", "Frozen Flame",
]

## Mutable gate (defaults to PROTOTYPE_EXPANSION_ENABLED) + persistent record
## of dispatch contracts. Both are exported by export_state().
static var expansion_enabled: bool = PROTOTYPE_EXPANSION_ENABLED
static var dispatch_state: Dictionary = {}


## Restores defaults: gate off, no dispatches, no active rift.
static func reset_defaults() -> void:
	expansion_enabled = PROTOTYPE_EXPANSION_ENABLED
	dispatch_state = _blank_dispatch_state()


static func _blank_dispatch_state() -> Dictionary:
	return {
		"last_dispatch_in_world_hour": NO_DISPATCH_SENTINEL,
		"dispatched_ids": [],
		"total_dispatched": 0,
		"active_rift": {},
	}


static func _ensure_state() -> void:
	if dispatch_state.is_empty():
		dispatch_state = _blank_dispatch_state()
		return
	for key in ["last_dispatch_in_world_hour", "dispatched_ids", "total_dispatched", "active_rift"]:
		if not dispatch_state.has(key):
			dispatch_state[key] = _blank_dispatch_state()[key]


static func export_state() -> Dictionary:
	_ensure_state()
	var ids: Array[String] = []
	var raw_ids: Variant = dispatch_state.get("dispatched_ids", [])
	if raw_ids is Array:
		for entry in raw_ids:
			ids.append(str(entry))
	var active: Dictionary = {}
	var raw_active: Variant = dispatch_state.get("active_rift", {})
	if raw_active is Dictionary:
		active = (raw_active as Dictionary).duplicate(true)
	return {
		"expansion_enabled": expansion_enabled,
		"last_dispatch_in_world_hour": float(dispatch_state.get("last_dispatch_in_world_hour", NO_DISPATCH_SENTINEL)),
		"dispatched_ids": ids,
		"total_dispatched": int(dispatch_state.get("total_dispatched", 0)),
		"active_rift": active,
	}


static func import_state(data: Dictionary) -> void:
	expansion_enabled = bool(data.get("expansion_enabled", PROTOTYPE_EXPANSION_ENABLED))
	dispatch_state = _blank_dispatch_state()
	dispatch_state["last_dispatch_in_world_hour"] = float(data.get("last_dispatch_in_world_hour", NO_DISPATCH_SENTINEL))
	var ids: Array[String] = []
	var raw_ids: Variant = data.get("dispatched_ids", [])
	if raw_ids is Array:
		for entry in raw_ids:
			ids.append(str(entry))
	dispatch_state["dispatched_ids"] = ids
	dispatch_state["total_dispatched"] = maxi(0, int(data.get("total_dispatched", 0)))
	var raw_active: Variant = data.get("active_rift", {})
	if raw_active is Dictionary:
		dispatch_state["active_rift"] = (raw_active as Dictionary).duplicate(true)


## Stream 5 ("RIVALS", i) — 24 deterministic rival Earth Masters.
static func generate_rivals(count: int = RIVAL_COUNT) -> Array[Dictionary]:
	var total: int = maxi(0, count)
	var rivals: Array[Dictionary] = []
	var used_names: Dictionary = {}
	var handle_count: int = RIVAL_HANDLES.size()
	var doctrine_count: int = DOCTRINES.size()
	# Seed-dependent rotation keeps the six doctrines evenly spread (4 each for
	# 24 rivals) while still varying which rival starts on which doctrine.
	var doctrine_rotation: int = SeedManager.get_stream("RIVALS", 0).next_int(0, doctrine_count - 1)

	for i in range(total):
		var stream: DeterministicStream = SeedManager.get_stream("RIVALS", i)

		# Unique handles without replacement across the standard roster.
		var handle_index: int = (i + stream.pick_index(handle_count)) % handle_count
		var handle: String = RIVAL_HANDLES[handle_index]
		var title: String = RIVAL_TITLES[stream.pick_index(RIVAL_TITLES.size())]
		var rival_name: String = "%s %s" % [handle, title]
		if used_names.has(rival_name):
			var suffix: int = 2
			var candidate: String = "%s %s" % [rival_name, MoebiusSummoner.roman_numeral(suffix)]
			while used_names.has(candidate):
				suffix += 1
				candidate = "%s %s" % [rival_name, MoebiusSummoner.roman_numeral(suffix)]
			rival_name = candidate
		used_names[rival_name] = true

		var emblem: String = RIVAL_EMBLEMS[stream.pick_index(RIVAL_EMBLEMS.size())]
		# Balanced doctrines: each of the six appears equally often in 24 rivals.
		var doctrine: String = DOCTRINES[(i + doctrine_rotation) % doctrine_count]
		var renown: int = stream.next_int(400, 5400)

		rivals.append({
			"rival_id": "RIVAL-%02d" % (i + 1),
			"name": rival_name,
			"emblem": emblem,
			"doctrine": doctrine,
			"renown": renown,
		})
	return rivals


## Expansion gate: Crack of Time & Space unlocks at Master Level 20+, and only
## once the post-prototype expansion is switched on.
static func is_unlocked(citadel: CitadelState) -> bool:
	if not expansion_enabled or citadel == null:
		return false
	return citadel.master_level >= UNLOCK_MASTER_LEVEL


## Trainee Dispatch eligibility. Returns {ok, reason}.
static func can_dispatch_trainee(citadel: CitadelState, hero: HeroData) -> Dictionary:
	if not is_unlocked(citadel):
		return {"ok": false, "reason": LOCKED_REASON}
	if hero == null:
		return {"ok": false, "reason": "Hero not found."}
	if not hero.alive:
		return {"ok": false, "reason": "Only a living recruit can be dispatched."}
	if hero.level < TRAINEE_MIN_LEVEL:
		return {"ok": false, "reason": "Trainee must be Lv. %d+ (current Lv. %d)." % [TRAINEE_MIN_LEVEL, hero.level]}
	if hero.star_rank < TRAINEE_MIN_STAR:
		return {"ok": false, "reason": "Trainee must be %d★ or higher (current %d★)." % [TRAINEE_MIN_STAR, hero.star_rank]}
	var current_hour: float = _current_in_world_hour(citadel)
	var last_hour: float = _last_dispatch_hour(citadel)
	if last_hour > NO_DISPATCH_SENTINEL + 1.0 and (current_hour - last_hour) < DISPATCH_INTERVAL_IN_WORLD_HOURS - COOLDOWN_EPSILON:
		return {"ok": false, "reason": "Trainee Dispatch contract slot is on cooldown (1 contract per %d in-world days)." % DISPATCH_INTERVAL_IN_WORLD_DAYS}
	if citadel.get_hero(hero.hero_id) != hero:
		return {"ok": false, "reason": "Hero is not in the living roster."}
	return {"ok": true, "reason": ""}


## Permanently dispatches a trainee: removes the hero from the roster, grants
## 500 Gems and starts the 3-in-world-day contract cooldown.
## Returns {ok, reason, reward_gems}.
static func dispatch_trainee(citadel: CitadelState, hero_id: String) -> Dictionary:
	if not is_unlocked(citadel):
		return {"ok": false, "reason": LOCKED_REASON, "reward_gems": 0}
	_ensure_state()
	var hero: HeroData = citadel.get_hero(hero_id)
	if hero == null:
		return {"ok": false, "reason": "Hero not found.", "reward_gems": 0}
	var eligibility: Dictionary = can_dispatch_trainee(citadel, hero)
	if not bool(eligibility.get("ok", false)):
		return {"ok": false, "reason": str(eligibility.get("reason", "Trainee is not eligible for dispatch.")), "reward_gems": 0}

	var current_hour: float = _current_in_world_hour(citadel)
	var removed: HeroData = citadel.remove_hero(hero_id)
	if removed == null:
		return {"ok": false, "reason": "Hero could not be removed from the roster.", "reward_gems": 0}

	# The dispatched recruit is erased from this lobby for good.
	hero.alive = false
	citadel.gems += TRAINEE_DISPATCH_GEMS
	citadel.last_dispatch_in_world_hour = current_hour

	dispatch_state["last_dispatch_in_world_hour"] = current_hour
	var ids: Array = dispatch_state.get("dispatched_ids", [])
	ids.append(hero_id)
	dispatch_state["dispatched_ids"] = ids
	dispatch_state["total_dispatched"] = int(dispatch_state.get("total_dispatched", 0)) + 1

	EventBus.state_changed.emit()
	return {"ok": true, "reason": "", "reward_gems": TRAINEE_DISPATCH_GEMS}


## Rift raids against rival Masters. Locked in Prototype 0.1; when the gate is
## switched on it returns the deterministic raid briefing for a known rival.
## Returns {ok, reason, rival_id, ...}.
static func start_rift_raid(citadel: CitadelState, rival_id: String) -> Dictionary:
	if not is_unlocked(citadel):
		return {"ok": false, "reason": LOCKED_REASON, "rival_id": rival_id}
	_ensure_state()
	var rivals: Array[Dictionary] = generate_rivals(RIVAL_COUNT)
	var found_index: int = -1
	var found: Dictionary = {}
	for i in range(rivals.size()):
		if str(rivals[i].get("rival_id", "")) == rival_id:
			found_index = i
			found = rivals[i]
			break
	if found_index < 0:
		return {"ok": false, "reason": "Unknown rival: %s" % rival_id, "rival_id": rival_id}
	dispatch_state["active_rift"] = {
		"rival_id": rival_id,
		"started_in_world_hour": _current_in_world_hour(citadel),
	}
	return {
		"ok": true,
		"reason": "",
		"rival_id": rival_id,
		"rival": found,
		"rift_key": SeedManager.derive_key(RIFT_STREAM_TAG, found_index),
	}


# --- Citadel time helpers --------------------------------------------------

static func _current_in_world_hour(citadel: CitadelState) -> float:
	# CitadelState.clock_hours = (day - 1) * 24 + hour, mirrored from the
	# DilationClock by GameController (day 1, 06:00 start).
	if citadel == null:
		return 0.0
	if "clock_hours" in citadel:
		return float(citadel.get("clock_hours"))
	return float(maxi(1, citadel.day) - 1) * WORLD_HOURS_PER_DAY + float(citadel.hour)


static func _last_dispatch_hour(citadel: CitadelState) -> float:
	_ensure_state()
	var from_citadel: float = citadel.last_dispatch_in_world_hour if citadel != null else NO_DISPATCH_SENTINEL
	var from_state: float = float(dispatch_state.get("last_dispatch_in_world_hour", NO_DISPATCH_SENTINEL))
	return maxf(from_citadel, from_state)
