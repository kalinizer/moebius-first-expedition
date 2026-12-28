class_name DilationClock
extends RefCounted
## 1:3 time dilation clock (GDD Part VIII).
##   1 real second  = 3 in-world seconds
##   1 real hour    = 3 in-world hours
##   1 real day     = 72 in-world hours (3 in-world days)
##   1 in-world day = 24 in-world hours = 8 real hours
## A "shift" is 8 in-world hours; offline catch-up caps at 24 real hours
## (72 in-world hours = 9 shifts).
##
## `shifts_due` / `shifts` count the complete 8-in-world-hour shifts contained
## in an elapsed span. This class never resolves a shift itself — the
## GameController applies them (rations, training, starvation pauses).

const IN_WORLD_SECONDS_PER_REAL_SECOND: float = 3.0
const OFFLINE_CAP_REAL_HOURS: float = 24.0
const SHIFT_IN_WORLD_HOURS: float = 8.0
const HOURS_PER_DAY: float = 24.0
const REAL_SECONDS_PER_HOUR: float = 3600.0
const START_DAY: int = 1
const START_HOUR: float = 6.0
const OFFLINE_CAP_REAL_SECONDS: float = 86400.0
const OFFLINE_CAP_IN_WORLD_HOURS: float = 72.0
const OFFLINE_CAP_SHIFTS: int = 9
## Guards exact-boundary float divisions (e.g. 8.0 / 8.0) from rounding down.
const SHIFT_EPSILON: float = 0.000001

var day: int = START_DAY
var hour: float = START_HOUR
var total_in_world_hours: float = START_HOUR


## Advances by real seconds at 1:3. Returns
## {in_world_seconds, shifts_due, day, hour}.
func advance_real_seconds(real_seconds: float) -> Dictionary:
	var clamped_real: float = maxf(0.0, real_seconds) if is_finite(real_seconds) else 0.0
	var in_world_seconds: float = clamped_real * IN_WORLD_SECONDS_PER_REAL_SECOND
	var in_world_hours: float = in_world_seconds / REAL_SECONDS_PER_HOUR
	var shifts_due: int = _whole_shifts(in_world_hours)
	_advance_hours_raw(in_world_hours)
	return {
		"in_world_seconds": in_world_seconds,
		"shifts_due": shifts_due,
		"day": day,
		"hour": hour,
	}


## Advances by in-world hours. Returns {hours, shifts_due, day, hour}.
func advance_in_world_hours(hours: float) -> Dictionary:
	var clamped_hours: float = maxf(0.0, hours) if is_finite(hours) else 0.0
	var shifts_due: int = _whole_shifts(clamped_hours)
	_advance_hours_raw(clamped_hours)
	return {
		"hours": clamped_hours,
		"shifts_due": shifts_due,
		"day": day,
		"hour": hour,
	}


## Offline catch-up calculation only — does NOT move the clock and does NOT
## apply shifts (the GameController resolves up to `shifts` of them and stops
## before starvation/lethal events). Returns
## {capped_real_seconds, in_world_hours, shifts, was_capped}.
func catch_up_offline(real_seconds: float) -> Dictionary:
	var clamped_real: float = maxf(0.0, real_seconds) if is_finite(real_seconds) else 0.0
	var was_capped: bool = clamped_real > OFFLINE_CAP_REAL_SECONDS + SHIFT_EPSILON
	var capped_real: float = minf(clamped_real, OFFLINE_CAP_REAL_SECONDS)
	var in_world_hours: float = capped_real * IN_WORLD_SECONDS_PER_REAL_SECOND / REAL_SECONDS_PER_HOUR
	var shifts: int = clampi(_whole_shifts(in_world_hours), 0, OFFLINE_CAP_SHIFTS)
	return {
		"capped_real_seconds": capped_real,
		"in_world_hours": minf(in_world_hours, OFFLINE_CAP_IN_WORLD_HOURS),
		"shifts": shifts,
		"was_capped": was_capped,
	}


## e.g. "Day 3 · 14:00" (minutes are always floored to the hour).
func get_clock_label() -> String:
	return format_label(day, hour)


static func format_label(p_day: int, p_hour: float) -> String:
	var whole_hour: int = clampi(int(floor(p_hour)), 0, 23)
	return "Day %d · %02d:00" % [p_day, whole_hour]


## Total in-world hours elapsed since world start (day 1, 00:00 = 0.0).
func get_elapsed_in_world_hours() -> float:
	return float(day - 1) * HOURS_PER_DAY + hour


func export_state() -> Dictionary:
	return {
		"day": day,
		"hour": hour,
		"total_in_world_hours": total_in_world_hours,
	}


func import_state(data: Dictionary) -> void:
	day = maxi(START_DAY, int(data.get("day", START_DAY)))
	var raw_hour: float = float(data.get("hour", START_HOUR))
	if not is_finite(raw_hour):
		raw_hour = START_HOUR
	raw_hour = maxf(0.0, raw_hour)
	if raw_hour >= HOURS_PER_DAY:
		day += int(floor(raw_hour / HOURS_PER_DAY))
	hour = fposmod(raw_hour, HOURS_PER_DAY)
	var default_total: float = float(day - 1) * HOURS_PER_DAY + hour
	var raw_total: float = float(data.get("total_in_world_hours", default_total))
	total_in_world_hours = maxf(0.0, raw_total) if is_finite(raw_total) else default_total


static func _whole_shifts(in_world_hours: float) -> int:
	if in_world_hours <= 0.0:
		return 0
	return int(floor(in_world_hours / SHIFT_IN_WORLD_HOURS + SHIFT_EPSILON))


func _advance_hours_raw(hours: float) -> void:
	if hours <= 0.0:
		return
	var total_from_midnight: float = hour + hours
	var extra_days: int = int(floor(total_from_midnight / HOURS_PER_DAY))
	hour = fposmod(total_from_midnight, HOURS_PER_DAY)
	day += extra_days
	# Keep hour strictly below 24.0 (fposmod on an exact multiple yields 0.0).
	if hour >= HOURS_PER_DAY:
		hour = 0.0
	total_in_world_hours += hours
