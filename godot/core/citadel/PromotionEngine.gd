class_name PromotionEngine
extends RefCounted
## Promotion Chamber blackout trial (8.5 s). Telemetry streams heart rate and
## mana density while camera signal is blocked; the doors open on a risen star
## or a corpse. Success needs score > 62; failure is permanently lethal.

const TRIAL_DURATION_SEC: float = 8.5
const LOG_BUCKET_SEC: float = 1.3
const STONE_COST: Dictionary = {1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6}
const MAX_STAR: int = 6
const SUCCESS_THRESHOLD: float = 62.0
const HEART_BASE: float = 96.0
const HEART_AMP: float = 36.0
const HEART_FREQ: float = 5.0
const HEART_NOISE: float = 8.0
const HEART_MIN: float = 60.0
const HEART_MAX: float = 168.0
const MANA_BASE: float = 40.0
const MANA_AMP: float = 28.0
const MANA_FREQ: float = 2.2
const MANA_MIN: float = 8.0
const MANA_MAX: float = 96.0
const ORIGIN_MEMORY_GAIN: float = 0.4
const TRIAL_STRESS: float = 16.0
const OPENING_LOG: String = "Blast doors sealed. Camera signal blocked."

const THEMATIC_LINES: Array[String] = [
	"Muffled steel against the blast door.",
	"Heart rate climbing. Subject will not yield.",
	"Mana density spikes, then gutters.",
	"A name from the homeworld is spoken once.",
	"Impact. Then breathing. Then impact.",
	"The trial asks the question the Master cannot hear.",
]
const FAILURE_LOG: String = "Doors open on an empty room."

var active: bool = false
var hero_id: String = ""
var elapsed: float = 0.0
var heart_rate: float = 0.0
var mana_density: float = 0.0
var logs: Array[Dictionary] = []
var telemetry: Array[Dictionary] = []
var resolved: bool = false
var success: bool = false
var death: bool = false
var new_star_rank: int = 0

var _hero_name: String = ""
var _home_world: String = ""
var _last_log_bucket: int = 0
## Live reference to the subject captured at resolution (for on_hero_died).
var _resolved_hero: HeroData = null


func can_attempt(citadel: CitadelState, p_hero_id: String) -> Dictionary:
	if citadel == null:
		return {"ok": false, "reason": "No citadel."}
	var hero: HeroData = citadel.get_hero(p_hero_id)
	if hero == null or not hero.alive:
		return {"ok": false, "reason": "That hero is already gone."}
	if hero.star_rank >= MAX_STAR:
		return {"ok": false, "reason": "No further star is open in this prototype."}
	var cap: int = HeroData.level_cap_for_star(hero.star_rank)
	if hero.level < cap:
		return {"ok": false, "reason": "Need level %d before the chamber will seal." % cap}
	var cost: int = int(STONE_COST.get(clampi(hero.star_rank, 1, 6), 1))
	if citadel.attribute_stones < cost:
		return {"ok": false, "reason": "Need %d Attribute Stone%s." % [cost, "" if cost == 1 else "s"]}
	return {"ok": true, "reason": ""}


func start(citadel: CitadelState, p_hero_id: String) -> Dictionary:
	if active and not resolved:
		return {"ok": false, "reason": "A trial is already in progress."}
	var check: Dictionary = can_attempt(citadel, p_hero_id)
	if not bool(check.get("ok", false)):
		return check
	var hero: HeroData = citadel.get_hero(p_hero_id)
	var cost: int = int(STONE_COST.get(clampi(hero.star_rank, 1, 6), 1))
	citadel.attribute_stones -= cost
	active = true
	hero_id = p_hero_id
	elapsed = 0.0
	heart_rate = HEART_BASE
	mana_density = MANA_BASE
	logs = [{"t": 0.0, "text": OPENING_LOG}]
	telemetry = []
	resolved = false
	success = false
	death = false
	new_star_rank = hero.star_rank
	_hero_name = hero.hero_name
	_home_world = hero.home_world_name
	_last_log_bucket = 0
	_resolved_hero = null
	return {"ok": true, "reason": ""}


func tick(citadel: CitadelState, archive: MemorialArchive, real_dt: float) -> Dictionary:
	if not active or resolved or citadel == null:
		return get_snapshot()
	var dt: float = maxf(0.0, real_dt)
	var new_elapsed: float = elapsed + dt
	if dt <= 0.0:
		if elapsed >= TRIAL_DURATION_SEC:
			_resolve(citadel, archive)
		return get_snapshot()
	var bucket: int = int(floor(new_elapsed / LOG_BUCKET_SEC))
	var stream: DeterministicStream = SeedManager.get_stream("PROMO", hero_id.hash() + bucket)
	var noise_heart: float = stream.next_range(-HEART_NOISE, HEART_NOISE)
	var noise_mana: float = stream.next_range(-6.0, 10.0)
	heart_rate = clampf(HEART_BASE + sin(new_elapsed * HEART_FREQ) * HEART_AMP + noise_heart, HEART_MIN, HEART_MAX)
	mana_density = clampf(MANA_BASE + sin(new_elapsed * MANA_FREQ) * MANA_AMP + noise_mana, MANA_MIN, MANA_MAX)

	var new_log_text: String = ""
	if bucket > _last_log_bucket:
		for b in range(_last_log_bucket + 1, bucket + 1):
			var line: String = ""
			if b % 2 == 0:
				line = THEMATIC_LINES[b % THEMATIC_LINES.size()]
			else:
				var world: String = _home_world if _home_world != "" else "unknown world"
				line = "Telemetry — %s. %s" % [world, THEMATIC_LINES[(b + 3) % THEMATIC_LINES.size()]]
			logs.append({"t": new_elapsed, "text": line})
			new_log_text = line
		_last_log_bucket = bucket
	elapsed = new_elapsed
	var entry: Dictionary = {"t": elapsed, "heart_rate": heart_rate, "mana_density": mana_density, "log": new_log_text}
	telemetry.append(entry)
	EventBus.trial_telemetry.emit(entry)

	if elapsed >= TRIAL_DURATION_SEC:
		_resolve(citadel, archive)
	return get_snapshot()


func _resolve(citadel: CitadelState, archive: MemorialArchive) -> void:
	resolved = true
	var hero: HeroData = citadel.get_hero(hero_id)
	if hero == null or not hero.alive:
		success = false
		death = true
		heart_rate = 0.0
		_append_final_log("No life signs.")
		new_star_rank = new_star_rank if new_star_rank > 0 else 1
		EventBus.promotion_completed.emit(hero, false, new_star_rank)
		return
	_resolved_hero = hero
	var old_star: int = hero.star_rank
	new_star_rank = old_star
	var chamber_level: int = citadel.facility_level("promotion_chamber")
	var score: float = hero.composure * 0.4 + hero.sanity * 0.25 + hero.loyalty * 0.15 + float(old_star) * 4.0 + float(chamber_level - 1) * 2.0
	if score > SUCCESS_THRESHOLD:
		var risen: int = mini(old_star + 1, MAX_STAR)
		hero.star_rank = risen
		new_star_rank = risen
		hero.origin_memory = clampf(hero.origin_memory + ORIGIN_MEMORY_GAIN, 0.0, 1.0)
		hero.stress = clampf(hero.stress + TRIAL_STRESS, 0.0, 100.0)
		if hero.dormant_engraving != "":
			hero.awakened_engraving = hero.dormant_engraving
			hero.dormant_engraving = ""
		else:
			var stream: DeterministicStream = SeedManager.get_stream("PROMO", hero_id.hash() + 900000 + risen)
			var engraved: String = EngravingData.random_id(stream, risen)
			if engraved != "":
				hero.awakened_engraving = engraved
		hero.clamp_psych()
		success = true
		death = false
		_append_final_log("%s steps out. %d★. Origin memory tears open." % [hero.hero_name, risen])
		EventBus.promotion_completed.emit(hero, true, risen)
	else:
		success = false
		death = true
		new_star_rank = old_star
		heart_rate = 0.0
		_append_final_log(FAILURE_LOG)
		citadel.kill_hero(hero, 0, "Promotion Trial")
		if archive != null:
			archive.add_relic(hero, 0, "Promotion Trial")
		EventBus.promotion_completed.emit(hero, false, old_star)


func _append_final_log(text: String) -> void:
	logs.append({"t": elapsed, "text": text})
	var entry: Dictionary = {"t": elapsed, "heart_rate": heart_rate, "mana_density": mana_density, "log": text}
	telemetry.append(entry)
	EventBus.trial_telemetry.emit(entry)


func get_snapshot() -> Dictionary:
	return {
		"active": active,
		"resolved": resolved,
		"success": success,
		"death": death,
		"hero_id": hero_id,
		"hero_name": _hero_name,
		"elapsed": elapsed,
		"duration": TRIAL_DURATION_SEC,
		"heart_rate": heart_rate,
		"mana_density": mana_density,
		"logs": logs.duplicate(true),
		"telemetry": telemetry.duplicate(true),
		"new_star_rank": new_star_rank,
	}


## Clears a resolved trial (idempotent). A live, unresolved trial cannot be closed.
func close() -> void:
	if not resolved:
		return
	active = false
	telemetry = []
	logs = []
	hero_id = ""
	_hero_name = ""
	_home_world = ""
	_resolved_hero = null


func export_state() -> Dictionary:
	return {
		"active": active,
		"hero_id": hero_id,
		"elapsed": elapsed,
		"heart_rate": heart_rate,
		"mana_density": mana_density,
		"logs": logs.duplicate(true),
		"telemetry": telemetry.duplicate(true),
		"resolved": resolved,
		"success": success,
		"death": death,
		"new_star_rank": new_star_rank,
		"hero_name": _hero_name,
		"home_world": _home_world,
		"last_log_bucket": _last_log_bucket,
	}


func import_state(data: Dictionary) -> void:
	active = bool(data.get("active", false))
	hero_id = str(data.get("hero_id", ""))
	elapsed = float(data.get("elapsed", 0.0))
	heart_rate = float(data.get("heart_rate", 0.0))
	mana_density = float(data.get("mana_density", 0.0))
	logs = []
	var raw_logs: Variant = data.get("logs", [])
	if raw_logs is Array:
		for entry in raw_logs:
			if entry is Dictionary:
				logs.append({"t": float((entry as Dictionary).get("t", 0.0)), "text": str((entry as Dictionary).get("text", ""))})
	telemetry = []
	var raw_telemetry: Variant = data.get("telemetry", [])
	if raw_telemetry is Array:
		for entry in raw_telemetry:
			if entry is Dictionary:
				var src: Dictionary = entry as Dictionary
				telemetry.append({
					"t": float(src.get("t", 0.0)),
					"heart_rate": float(src.get("heart_rate", 0.0)),
					"mana_density": float(src.get("mana_density", 0.0)),
					"log": str(src.get("log", "")),
				})
	resolved = bool(data.get("resolved", false))
	success = bool(data.get("success", false))
	death = bool(data.get("death", false))
	new_star_rank = int(data.get("new_star_rank", 0))
	_hero_name = str(data.get("hero_name", ""))
	_home_world = str(data.get("home_world", ""))
	_last_log_bucket = int(data.get("last_log_bucket", int(floor(elapsed / LOG_BUCKET_SEC))))
	_resolved_hero = null
