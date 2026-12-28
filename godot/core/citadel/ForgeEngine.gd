class_name ForgeEngine
extends RefCounted
## Smithy forging minigame: up to three timed strikes; accuracy peaks at the
## sweet spot (0.72). Commit pays 200 gold once and rewrites the hero's weapon.

const SWEET_SPOT: float = 0.72
const MAX_STRIKES: int = 3
const COST_GOLD: int = 200
const DEFAULT_QUALITY: float = 0.2
const MASTERWORK_THRESHOLD: float = 0.66
const MASTERWORK_PREFIX: String = "Masterwork "
const BASE_STRENGTH_GAIN: float = 4.0
const QUALITY_STRENGTH_SPAN: float = 10.0
const SMITHY_LEVEL_BONUS: float = 0.5
const KILN_HAND_BONUS: float = 1.5

var active: bool = false
var hero_id: String = ""
var strikes: Array[float] = []


func start(citadel: CitadelState, p_hero_id: String) -> Dictionary:
	if citadel == null:
		return {"ok": false, "reason": "No citadel."}
	if active:
		return {"ok": false, "reason": "The forge is already hot for another blade."}
	var hero: HeroData = citadel.get_hero(p_hero_id)
	if hero == null or not hero.alive:
		return {"ok": false, "reason": "That hero is not at the anvil."}
	if citadel.facility_level("smithy") < 1:
		return {"ok": false, "reason": "Build the Smithy first."}
	if citadel.gold < COST_GOLD:
		return {"ok": false, "reason": "Forging costs %d gold." % COST_GOLD}
	active = true
	hero_id = p_hero_id
	strikes = []
	return {"ok": true, "reason": ""}


func strike(position: float) -> Dictionary:
	if not active:
		return {"ok": false, "reason": "No forge session is open.", "accuracy": 0.0, "strikes": []}
	if strikes.size() >= MAX_STRIKES:
		return {"ok": false, "reason": "The blade has already taken three strikes.", "accuracy": 0.0, "strikes": strikes.duplicate()}
	var clamped: float = clampf(position, 0.0, 1.0)
	var accuracy: float = clampf(1.0 - absf(clamped - SWEET_SPOT) * 2.0, 0.0, 1.0)
	strikes.append(accuracy)
	return {"ok": true, "reason": "", "accuracy": accuracy, "strikes": strikes.duplicate()}


func current_quality() -> float:
	if strikes.is_empty():
		return DEFAULT_QUALITY
	var total: float = 0.0
	for value in strikes:
		total += value
	return clampf(total / float(strikes.size()), 0.0, 1.0)


func commit(citadel: CitadelState) -> Dictionary:
	var result: Dictionary = {"ok": false, "reason": "", "quality": 0.0, "hero_name": "", "weapon": "", "strength_gain": 0}
	if not active or citadel == null:
		result["reason"] = "No forge session is open."
		return result
	var hero: HeroData = citadel.get_hero(hero_id)
	if hero == null or not hero.alive:
		_clear()
		result["reason"] = "That hero is gone."
		return result
	if citadel.gold < COST_GOLD:
		result["reason"] = "Forging costs %d gold." % COST_GOLD
		return result
	var smithy_level: int = maxi(1, citadel.facility_level("smithy"))
	var quality: float = current_quality()
	citadel.gold -= COST_GOLD

	var forge_bonus: float = float(smithy_level - 1) * SMITHY_LEVEL_BONUS
	if _has_kiln_hand(hero):
		forge_bonus += KILN_HAND_BONUS
	var gain: int = int(round(BASE_STRENGTH_GAIN + quality * QUALITY_STRENGTH_SPAN + forge_bonus))
	hero.strength += float(gain)
	if quality > MASTERWORK_THRESHOLD and not hero.equipped_weapon.begins_with(MASTERWORK_PREFIX):
		hero.equipped_weapon = MASTERWORK_PREFIX + hero.equipped_weapon
	hero.weapon_maker = hero.hero_name
	hero.equipped_weapon_durability = 100.0
	hero.weapon_forge_bonus = float(gain)
	hero.clamp_psych()

	result["ok"] = true
	result["quality"] = quality
	result["hero_name"] = hero.hero_name
	result["weapon"] = hero.equipped_weapon
	result["strength_gain"] = gain
	_clear()
	EventBus.state_changed.emit()
	return result


func cancel() -> void:
	_clear()


func _clear() -> void:
	active = false
	hero_id = ""
	strikes = []


static func _has_kiln_hand(hero: HeroData) -> bool:
	return hero.awakened_engraving == "kiln_hand" or hero.dormant_engraving == "kiln_hand"


func export_state() -> Dictionary:
	return {"active": active, "hero_id": hero_id, "strikes": strikes.duplicate()}


func import_state(data: Dictionary) -> void:
	active = bool(data.get("active", false))
	hero_id = str(data.get("hero_id", ""))
	strikes = []
	var raw: Variant = data.get("strikes", [])
	if raw is Array:
		for value in raw:
			strikes.append(float(value))
	if strikes.size() > MAX_STRIKES:
		strikes.resize(MAX_STRIKES)
