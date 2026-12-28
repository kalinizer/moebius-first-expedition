class_name ECGCanvas
extends Control
## Live biometric monitor for the Promotion Chamber blackout trial.
## Plots the heart-rate telemetry as a stylised ECG polyline (QRS blip per sample)
## and the mana density as a softer secondary trace. Pure Control drawing, safe headless.

const HEART_MIN: float = 40.0
const HEART_MAX: float = 180.0
const MANA_MAX: float = 100.0

var telemetry: Array = []
var heart_rate: float = 0.0
var mana_density: float = 0.0
var duration: float = 8.5
var resolved: bool = false
var death: bool = false
var draw_count: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(720.0, 190.0)


func set_telemetry(samples: Array, p_heart_rate: float, p_mana_density: float, p_resolved: bool = false, p_death: bool = false) -> void:
	telemetry = samples if samples != null else []
	heart_rate = p_heart_rate
	mana_density = p_mana_density
	resolved = p_resolved
	death = p_death
	queue_redraw()


func set_duration(seconds: float) -> void:
	duration = maxf(seconds, 0.1)


func sample_count() -> int:
	return telemetry.size()


func get_canvas_size() -> Vector2:
	return _padded_size()


func _padded_size() -> Vector2:
	var w: float = maxf(size.x, custom_minimum_size.x)
	var h: float = maxf(size.y, custom_minimum_size.y)
	return Vector2(w, h)


func _sample_time(index: int, count: int) -> float:
	## Evenly spaces samples across the visible window when timestamps are missing.
	var sample: Dictionary = telemetry[index]
	if sample.has("t"):
		return float(sample["t"])
	return duration * float(index) / float(maxi(count - 1, 1))


func _heart_y(hr: float, h: float) -> float:
	var pad: float = 18.0
	var clamped: float = clampf(hr, HEART_MIN, HEART_MAX)
	var norm: float = (clamped - HEART_MIN) / (HEART_MAX - HEART_MIN)
	return lerpf(h - pad, pad + 22.0, norm)


func _mana_y(mana: float, h: float) -> float:
	var pad: float = 18.0
	var norm: float = clampf(mana, 0.0, MANA_MAX) / MANA_MAX
	return lerpf(h - pad, pad, norm)


func build_heart_polyline() -> PackedVector2Array:
	var points := PackedVector2Array()
	var area: Vector2 = _padded_size()
	var w: float = area.x
	var h: float = area.y
	var span: float = maxf(duration, 0.1)
	if death and resolved:
		# Flatline after the chamber resolves in death.
		var flat_y: float = h - 22.0
		points.append(Vector2(0.0, flat_y))
		points.append(Vector2(w, flat_y))
		return points
	if telemetry.is_empty():
		var idle_y: float = _heart_y(maxf(heart_rate, 72.0), h)
		points.append(Vector2(0.0, idle_y))
		points.append(Vector2(w, idle_y))
		return points
	var count: int = telemetry.size()
	var prev_x: float = 0.0
	for i in range(count):
		var sample: Dictionary = telemetry[i]
		var t: float = _sample_time(i, count)
		var x: float = clampf(t / span, 0.0, 1.0) * w
		var hr: float = float(sample.get("heart_rate", heart_rate))
		var y: float = _heart_y(hr, h)
		var dx: float = maxf(6.0, (x - prev_x) * 0.55)
		# Isoelectric lead-in, Q dip, R peak, S dip, T bump (all clamped to the canvas).
		points.append(Vector2(clampf(maxf(prev_x, x - dx * 1.6), 0.0, w), y))
		points.append(Vector2(clampf(x - dx * 0.55, 0.0, w), y + 3.0))
		points.append(Vector2(clampf(x - dx * 0.25, 0.0, w), y + 8.0))
		points.append(Vector2(clampf(x, 0.0, w), y - 14.0 - (hr - 96.0) * 0.10))
		points.append(Vector2(clampf(x + dx * 0.28, 0.0, w), y + 11.0))
		points.append(Vector2(clampf(x + dx * 0.62, 0.0, w), y))
		points.append(Vector2(clampf(x + dx * 0.95, 0.0, w), y - 5.0))
		prev_x = clampf(x + dx * 0.95, 0.0, w)
	# Live cursor at the current heart rate after the last sample.
	if not resolved:
		var last_x: float = clampf(_sample_time(count - 1, count) / span, 0.0, 1.0) * w
		var cursor_y: float = _heart_y(heart_rate, h)
		if last_x < w - 2.0:
			points.append(Vector2(w, cursor_y))
	return points


func build_mana_polyline() -> PackedVector2Array:
	var points := PackedVector2Array()
	var area: Vector2 = _padded_size()
	var w: float = area.x
	var h: float = area.y
	var span: float = maxf(duration, 0.1)
	if telemetry.is_empty():
		var idle_y: float = _mana_y(mana_density, h)
		points.append(Vector2(0.0, idle_y))
		points.append(Vector2(w, idle_y))
		return points
	var count: int = telemetry.size()
	for i in range(count):
		var sample: Dictionary = telemetry[i]
		var t: float = _sample_time(i, count)
		var x: float = clampf(t / span, 0.0, 1.0) * w
		points.append(Vector2(x, _mana_y(float(sample.get("mana_density", mana_density)), h)))
	if resolved:
		points.append(Vector2(w, _mana_y(0.0 if death else mana_density, h)))
	else:
		points.append(Vector2(w, _mana_y(mana_density, h)))
	return points


func heart_color() -> Color:
	if resolved and death:
		return UiKit.CRIMSON
	if resolved and not death:
		return UiKit.EMERALD
	return UiKit.EMERALD


func _draw() -> void:
	draw_count += 1
	var area: Vector2 = _padded_size()
	var w: float = area.x
	var h: float = area.y
	if w <= 1.0 or h <= 1.0:
		return
	draw_rect(Rect2(Vector2.ZERO, area), Color(UiKit.OBSIDIAN, 0.94), true)
	# Telemetry grid.
	for i in range(1, 12):
		var gx: float = w * float(i) / 12.0
		draw_line(Vector2(gx, 0.0), Vector2(gx, h), Color(UiKit.HAIRLINE, 0.45), 1.0)
	for j in range(1, 6):
		var gy: float = h * float(j) / 6.0
		draw_line(Vector2(0.0, gy), Vector2(w, gy), Color(UiKit.HAIRLINE, 0.45), 1.0)
	# Mana trace first (dimmer, behind the heart trace).
	var mana_line: PackedVector2Array = build_mana_polyline()
	if mana_line.size() >= 2:
		draw_polyline(mana_line, Color(UiKit.VIOLET, 0.85), 2.0, true)
	var heart_line: PackedVector2Array = build_heart_polyline()
	if heart_line.size() >= 2:
		var hc: Color = heart_color()
		draw_polyline(heart_line, Color(hc, 0.22), 7.0, true)
		draw_polyline(heart_line, hc, 2.5, true)
	# Live cursor dot.
	if not resolved and not telemetry.is_empty():
		var cursor_y: float = _heart_y(heart_rate, h)
		draw_circle(Vector2(w - 6.0, cursor_y), 4.0, UiKit.EMERALD)
	if resolved and death:
		draw_line(Vector2(0.0, h - 22.0), Vector2(w, h - 22.0), UiKit.CRIMSON, 3.0)
	# Frame + corner ticks.
	draw_rect(Rect2(Vector2.ZERO, area), UiKit.HAIRLINE, false, 1.0)
	draw_line(Vector2(0.0, 12.0), Vector2(12.0, 0.0), Color(UiKit.CYAN, 0.7), 2.0)
	draw_line(Vector2(w - 12.0, h), Vector2(w, h - 12.0), Color(UiKit.CYAN, 0.7), 2.0)
