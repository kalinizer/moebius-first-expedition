class_name InterferenceController
extends RefCounted
## Interference Force resource model: Command Energy (CE) regeneration,
## Tactical Slow-Mo drain, and rally cooldown. Orders/refusal logic lives in
## CombatSimulator; this class only owns the meter and its rates.

const MAX_CE: float = 100.0
const REGEN_PER_SEC: float = 4.0
const SLOW_MO_START_COST: float = 5.0
const SLOW_MO_DRAIN_PER_SEC: float = 8.0
const ARROW_COST: float = 25.0
const RALLY_COST: float = 40.0
const RALLY_RADIUS_M: float = 4.0
const RALLY_BUFF_SEC: float = 6.0
const RALLY_COOLDOWN_SEC: float = 15.0
const EVACUATE_COST: float = 80.0
const EVACUATE_WINDOW_SEC: float = 4.0
const SLOW_MO_TIMESCALE: float = 0.25
const TACTIC_POST_REGEN_BONUS: float = 0.5

var ce: float = MAX_CE
var slow_mo: bool = false
var rally_cooldown: float = 0.0
var tactic_post_level: int = 0
## True for the single update tick where slow-mo ran out of CE and auto-disabled.
var auto_disabled_last_update: bool = false


func reset() -> void:
	ce = MAX_CE
	slow_mo = false
	rally_cooldown = 0.0
	auto_disabled_last_update = false


func regen_rate() -> float:
	return REGEN_PER_SEC + TACTIC_POST_REGEN_BONUS * float(maxi(0, tactic_post_level))


## Advances the meter in real time: regen when not slow, 8 CE/s drain while
## slow-mo is active (auto-disables at 0). Returns the updated rates/state.
func update_ce(real_dt: float) -> Dictionary:
	var dt: float = maxf(0.0, real_dt)
	auto_disabled_last_update = false
	if rally_cooldown > 0.0:
		rally_cooldown = maxf(0.0, rally_cooldown - dt)
	if slow_mo:
		ce -= SLOW_MO_DRAIN_PER_SEC * dt
		if ce <= 0.0:
			ce = 0.0
			slow_mo = false
			auto_disabled_last_update = true
	else:
		ce = minf(MAX_CE, ce + regen_rate() * dt)
	return {
		"ce": ce,
		"slow_mo": slow_mo,
		"rally_cooldown": rally_cooldown,
		"auto_disabled": auto_disabled_last_update,
	}


func set_slow_mo(active: bool) -> Dictionary:
	if active == slow_mo:
		return {"ok": true, "reason": ""}
	if not active:
		slow_mo = false
		return {"ok": true, "reason": ""}
	if ce < SLOW_MO_START_COST:
		return {"ok": false, "reason": "Not enough Command Energy."}
	ce -= SLOW_MO_START_COST
	slow_mo = true
	return {"ok": true, "reason": ""}


func can_afford(amount: float) -> bool:
	return ce + 0.000001 >= amount


func spend(amount: float) -> bool:
	if not can_afford(amount):
		return false
	ce = maxf(0.0, ce - amount)
	return true


func export_state() -> Dictionary:
	return {
		"ce": ce,
		"slow_mo": slow_mo,
		"rally_cooldown": rally_cooldown,
		"tactic_post_level": tactic_post_level,
	}


func import_state(data: Dictionary) -> void:
	ce = clampf(float(data.get("ce", MAX_CE)), 0.0, MAX_CE)
	slow_mo = bool(data.get("slow_mo", false))
	rally_cooldown = maxf(0.0, float(data.get("rally_cooldown", 0.0)))
	tactic_post_level = maxi(0, int(data.get("tactic_post_level", 0)))
	auto_disabled_last_update = false
