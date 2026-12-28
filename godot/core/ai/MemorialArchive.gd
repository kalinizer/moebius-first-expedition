class_name MemorialArchive
extends RefCounted
## Memorial Archive: relics of the fallen. Enshrining a relic eases lobby
## grief (each enshrined relic −5% bereavement, floor 0.5) and −5 lobby stress.

const BASE_SLOTS: int = 5
const SLOTS_PER_LEVEL: int = 1
const RELIEF_PER_RELIC: float = 0.05
const MIN_RELIEF_MULTIPLIER: float = 0.5
const ENSHRINE_STRESS_RELIEF: float = 5.0

var relics: Array[Dictionary] = []


## Appends one relic per hero (deduped by hero_id) and returns the stored dict.
func add_relic(hero: HeroData, floor_number: int, killer: String) -> Dictionary:
	if hero == null:
		return {}
	for existing in relics:
		if str(existing.get("hero_id", "")) == hero.hero_id:
			return existing
	var home: String = hero.home_world_name if hero.home_world_name != "" else "the Moebius"
	var place: String = (" on floor %d" % floor_number) if floor_number > 0 else ""
	var epitaph: String = "%s of %s fell%s to %s." % [hero.hero_name, home, place, killer if killer != "" else "the frontier"]
	var relic: Dictionary = {
		"id": "R%s" % hero.hero_id,
		"hero_id": hero.hero_id,
		"hero_name": hero.hero_name,
		"weapon": hero.equipped_weapon,
		"maker": hero.weapon_maker,
		"home_world": home,
		"floor": floor_number,
		"killer": killer,
		"enshrined": false,
		"epitaph": epitaph,
		"kills": 0,
	}
	relics.append(relic)
	return relic


static func slots_for(citadel: CitadelState) -> int:
	var level: int = citadel.facility_level("memorial_archive") if citadel != null else 1
	return maxi(0, BASE_SLOTS + level - 1)


## Enshrines a relic (mutates the stored dict in place). Returns
## {"ok", "reason", "relic"}.
func enshrine(citadel: CitadelState, relic_id: String) -> Dictionary:
	var relic: Dictionary = {}
	for entry in relics:
		if str(entry.get("id", "")) == relic_id:
			relic = entry
			break
	if relic.is_empty():
		return {"ok": false, "reason": "No such relic.", "relic": {}}
	if bool(relic.get("enshrined", false)):
		return {"ok": false, "reason": "Already enshrined.", "relic": relic}
	var slots: int = slots_for(citadel)
	if enshrined_count() >= slots:
		return {"ok": false, "reason": "The archive is full (%d relics). Upgrade the Memorial Archive." % slots, "relic": relic}
	relic["enshrined"] = true
	if citadel != null:
		citadel.lobby_stress = clampf(citadel.lobby_stress - ENSHRINE_STRESS_RELIEF, 0.0, 100.0)
		EventBus.lobby_panic_changed.emit(citadel.lobby_stress)
	EventBus.state_changed.emit()
	return {"ok": true, "reason": "", "relic": relic}


func grief_relief_multiplier() -> float:
	return maxf(MIN_RELIEF_MULTIPLIER, 1.0 - RELIEF_PER_RELIC * float(enshrined_count()))


func list_relics() -> Array[Dictionary]:
	return relics.duplicate(true)


func enshrined_count() -> int:
	var count: int = 0
	for relic in relics:
		if bool(relic.get("enshrined", false)):
			count += 1
	return count


func export_state() -> Dictionary:
	return {"relics": relics.duplicate(true)}


func import_state(data: Dictionary) -> void:
	relics = []
	if data.is_empty():
		return
	var raw: Variant = data.get("relics", [])
	if raw is Array:
		for entry in raw:
			if not (entry is Dictionary):
				continue
			var src: Dictionary = entry as Dictionary
			var relic: Dictionary = {
				"id": str(src.get("id", "")),
				"hero_id": str(src.get("hero_id", "")),
				"hero_name": str(src.get("hero_name", "")),
				"weapon": str(src.get("weapon", "")),
				"maker": str(src.get("maker", "")),
				"home_world": str(src.get("home_world", "")),
				"floor": int(src.get("floor", 0)),
				"killer": str(src.get("killer", "")),
				"enshrined": bool(src.get("enshrined", false)),
				"epitaph": str(src.get("epitaph", "")),
				"kills": int(src.get("kills", 0)),
			}
			relics.append(relic)
