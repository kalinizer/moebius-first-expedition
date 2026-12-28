class_name SynthesisEngine
extends RefCounted
## Synthesis Chamber: sacrifice living heroes into a host. Fodder is erased
## permanently; 45% of its stats transfer, sanity erodes, the lobby panics.

const STAT_TRANSFER_FRACTION: float = 0.45
const SANITY_LOSS_PER_FODDER: float = 14.0
const LOBBY_PANIC_PER_FODDER: float = 11.0
const LOYALTY_HIT: float = 3.0
const XP_PER_FODDER_LEVEL: int = 20
const FODDER_STRESS: float = 10.0
const FODDER_ORIGIN_MEMORY: float = 0.05


static func _empty_forecast(reason: String) -> Dictionary:
	return {
		"ok": false,
		"reason": reason,
		"stat_gain": {"strength": 0.0, "dexterity": 0.0, "intelligence": 0.0, "stamina": 0.0},
		"xp_gain": 0,
		"sanity_loss": 0.0,
		"lobby_panic": 0.0,
		"skill_fragment": "",
		"fodder_names": [],
	}


## Resolves host + living, distinct fodder from the roster (never the host).
static func _resolve(citadel: CitadelState, host_id: String, fodder_ids: Array) -> Dictionary:
	if citadel == null:
		return {"host": null, "fodder": [], "reason": "No citadel."}
	var host: HeroData = citadel.get_hero(host_id)
	if host == null or not host.alive:
		return {"host": null, "fodder": [], "reason": "Choose a living host."}
	var fodder: Array[HeroData] = []
	var seen: Dictionary = {}
	seen[host_id] = true
	for raw_id in fodder_ids:
		var fid: String = str(raw_id)
		if seen.has(fid):
			continue
		seen[fid] = true
		var hero: HeroData = citadel.get_hero(fid)
		if hero != null and hero.alive and hero.hero_id != host.hero_id:
			fodder.append(hero)
	if fodder.is_empty():
		return {"host": host, "fodder": [], "reason": "Sacrifice at least one other hero."}
	return {"host": host, "fodder": fodder, "reason": ""}


## Picks ONE skill id known by the fodder using the deterministic SYNTHESIS
## stream keyed by citadel.synthesis_count. Same stream is used by forecast
## and commit so the preview always matches the outcome.
static func _pick_skill(fodder: Array[HeroData], synthesis_count: int) -> String:
	var candidates: Array[String] = []
	var seen: Dictionary = {}
	for hero in fodder:
		var keys: Array = hero.skill_levels.keys()
		keys.sort()
		for key in keys:
			var sid: String = str(key)
			if int(hero.skill_levels[key]) > 0 and not seen.has(sid):
				seen[sid] = true
				candidates.append(sid)
	if candidates.is_empty():
		return ""
	var stream: DeterministicStream = SeedManager.get_stream("SYNTHESIS", synthesis_count)
	var index: int = stream.pick_index(candidates.size())
	if index < 0:
		return ""
	return candidates[index]


static func _stat_gain(fodder: Array[HeroData]) -> Dictionary:
	var gain: Dictionary = {"strength": 0.0, "dexterity": 0.0, "intelligence": 0.0, "stamina": 0.0}
	for hero in fodder:
		gain["strength"] = float(gain["strength"]) + hero.strength * STAT_TRANSFER_FRACTION
		gain["dexterity"] = float(gain["dexterity"]) + hero.dexterity * STAT_TRANSFER_FRACTION
		gain["intelligence"] = float(gain["intelligence"]) + hero.intelligence * STAT_TRANSFER_FRACTION
		gain["stamina"] = float(gain["stamina"]) + hero.stamina * STAT_TRANSFER_FRACTION
	return gain


static func _xp_gain(fodder: Array[HeroData]) -> int:
	var total: int = 0
	for hero in fodder:
		total += XP_PER_FODDER_LEVEL * hero.level
	return total


## Preview of a synthesis without mutating anything.
static func forecast(citadel: CitadelState, host_id: String, fodder_ids: Array) -> Dictionary:
	var ctx: Dictionary = _resolve(citadel, host_id, fodder_ids)
	if ctx["host"] == null or (ctx["fodder"] as Array).is_empty():
		return _empty_forecast(str(ctx["reason"]))
	var fodder: Array[HeroData] = []
	for hero in (ctx["fodder"] as Array):
		fodder.append(hero as HeroData)
	var names: Array[String] = []
	for hero in fodder:
		names.append(hero.hero_name)
	var count: int = fodder.size()
	return {
		"ok": true,
		"reason": "",
		"stat_gain": _stat_gain(fodder),
		"xp_gain": _xp_gain(fodder),
		"sanity_loss": SANITY_LOSS_PER_FODDER * float(count),
		"lobby_panic": LOBBY_PANIC_PER_FODDER * float(count),
		"skill_fragment": _pick_skill(fodder, citadel.synthesis_count),
		"fodder_names": names,
	}


## Commits the sacrifice: mutates the host, erases the fodder, panics the lobby.
static func commit(citadel: CitadelState, host_id: String, fodder_ids: Array) -> Dictionary:
	var fail: Dictionary = {"ok": false, "reason": "", "summary": "", "host": null, "fodder_ids": [], "new_skill": ""}
	var ctx: Dictionary = _resolve(citadel, host_id, fodder_ids)
	if ctx["host"] == null or (ctx["fodder"] as Array).is_empty():
		fail["reason"] = str(ctx["reason"])
		return fail
	var host: HeroData = ctx["host"] as HeroData
	var fodder: Array[HeroData] = []
	for hero in (ctx["fodder"] as Array):
		fodder.append(hero as HeroData)
	var count: int = fodder.size()
	var picked: String = _pick_skill(fodder, citadel.synthesis_count)

	for hero in fodder:
		host.strength += hero.strength * STAT_TRANSFER_FRACTION
		host.dexterity += hero.dexterity * STAT_TRANSFER_FRACTION
		host.intelligence += hero.intelligence * STAT_TRANSFER_FRACTION
		host.stamina += hero.stamina * STAT_TRANSFER_FRACTION
		host.add_experience(XP_PER_FODDER_LEVEL * hero.level)
		host.sanity = clampf(host.sanity - SANITY_LOSS_PER_FODDER, 0.0, 100.0)
		host.stress = clampf(host.stress + FODDER_STRESS, 0.0, 100.0)
		host.origin_memory = clampf(host.origin_memory + FODDER_ORIGIN_MEMORY, 0.0, 1.0)
	if picked != "" and host.get_skill_level(picked) <= 0:
		host.skill_levels[picked] = 1
		if not host.acquired_skills.has(picked):
			host.acquired_skills.append(picked)
	host.clamp_psych()

	citadel.lobby_stress = clampf(citadel.lobby_stress + LOBBY_PANIC_PER_FODDER * float(count), 0.0, 100.0)

	var fodder_ids_out: Array[String] = []
	for hero in fodder:
		fodder_ids_out.append(hero.hero_id)
	# Every OTHER living hero loses loyalty; stale bonds to the erased are cut.
	for other in citadel.roster:
		if other == null or not other.alive or other.hero_id == host.hero_id:
			continue
		if fodder_ids_out.has(other.hero_id):
			continue
		other.loyalty = clampf(other.loyalty - LOYALTY_HIT, 0.0, 100.0)
		if fodder_ids_out.has(other.bonded_with):
			other.bonded_with = ""
		if fodder_ids_out.has(other.sworn_enemy):
			other.sworn_enemy = ""
	if fodder_ids_out.has(host.bonded_with):
		host.bonded_with = ""
	if fodder_ids_out.has(host.sworn_enemy):
		host.sworn_enemy = ""

	for hero in fodder:
		hero.alive = false
		hero.killer_name = "Synthesis"
		citadel.remove_hero(hero.hero_id)
		EventBus.hero_synthesized.emit(host, hero)

	citadel.synthesis_count += 1
	EventBus.lobby_panic_changed.emit(citadel.lobby_stress)
	EventBus.state_changed.emit()

	var summary: String = "%s absorbs %d soul%s. Sanity %d. The courtyard goes quiet." % [
		host.hero_name,
		count,
		"" if count == 1 else "s",
		int(round(host.sanity)),
	]
	return {
		"ok": true,
		"reason": "",
		"summary": summary,
		"host": host,
		"fodder_ids": fodder_ids_out,
		"new_skill": picked,
	}
