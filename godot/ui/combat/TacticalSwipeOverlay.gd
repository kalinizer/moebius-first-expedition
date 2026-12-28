class_name TacticalSwipeOverlay
extends Control
## Full-stage combat stage + Interference Force touch layer (GDD Part VI.2).
##   One-finger TAP  (< 180 ms, < 12 px drift)  -> Rally Flare at the mapped ground point (40 CE).
##   HOLD + DRAG     (>= 180 ms or >= 12 px)    -> 0.25x Tactical Slow-Mo while held, ghost arrow,
##                                                 release commits the arrow for the selected hero (25 CE).
## Two-finger input is ignored (reserved for camera gestures). The arena, units, rally rings,
## portals and the ghost arrow are drawn directly so combat is legible even without the 3D stage.

signal gesture_committed(result: Dictionary, gesture: String, ground: Vector2)

const ARENA: Vector2 = Vector2(32.0, 18.0)
const TAP_MAX_SECONDS: float = 0.18
const DRAG_DRIFT_PX: float = 12.0
const STAGE_MARGIN: float = 24.0
const STAGE_TOP: float = 116.0
const STAGE_BOTTOM: float = 128.0
const RALLY_RADIUS_M: float = 4.0
const RALLY_COST: float = 40.0
const ARROW_COST: float = 25.0

var controller: Variant = null
var _enabled: bool = false
var _selected_hero_id: String = ""
var _use_touch_events: bool = false
var _active_touches: Dictionary = {}
# Live gesture state.
var _pressing: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _current_pos: Vector2 = Vector2.ZERO
var _hold_elapsed: float = 0.0
var _dragging: bool = false
var _slow_mo_started: bool = false
# Feedback flash.
var _flash_text: String = ""
var _flash_tone: Color = UiKit.CYAN
var _flash_timer: float = 0.0
var _redraw_accum: float = 0.0
var _snapshot: Dictionary = {}
var draw_count: int = 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_use_touch_events = DisplayServer.is_touchscreen_available()
	visible = false
	set_process(false)


func setup(bound_controller: Variant) -> void:
	controller = bound_controller
	if controller == null:
		controller = GameState.get_controller()
	if _selected_hero_id == "":
		_selected_hero_id = _resolve_hero_id()
	queue_redraw()


func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	visible = enabled
	set_process(enabled)
	mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
	if not enabled:
		_cancel_gesture()
		_flash_text = ""
		_flash_timer = 0.0
	queue_redraw()


func is_enabled() -> bool:
	return _enabled


func set_selected_hero(hero_id: String) -> void:
	_selected_hero_id = hero_id
	queue_redraw()


func get_selected_hero() -> String:
	return _selected_hero_id


func _stage_size() -> Vector2:
	if size.x > 1.0 and size.y > 1.0:
		return size
	if get_parent() is Control and (get_parent() as Control).size.x > 1.0:
		return (get_parent() as Control).size
	return Vector2(1280.0, 720.0)


func get_stage_rect() -> Rect2:
	var s: Vector2 = _stage_size()
	var w: float = maxf(160.0, s.x - STAGE_MARGIN * 2.0)
	var h: float = maxf(120.0, s.y - STAGE_TOP - STAGE_BOTTOM)
	return Rect2(STAGE_MARGIN, STAGE_TOP, w, h)


func ground_to_screen(ground: Vector2) -> Vector2:
	var stage: Rect2 = get_stage_rect()
	var nx: float = clampf(ground.x / ARENA.x, 0.0, 1.0)
	var ny: float = clampf(ground.y / ARENA.y, 0.0, 1.0)
	return Vector2(stage.position.x + nx * stage.size.x, stage.position.y + ny * stage.size.y)


func screen_to_ground(screen_pos: Vector2) -> Vector2:
	var stage: Rect2 = get_stage_rect()
	var nx: float = clampf((screen_pos.x - stage.position.x) / stage.size.x, 0.0, 1.0)
	var ny: float = clampf((screen_pos.y - stage.position.y) / stage.size.y, 0.0, 1.0)
	return Vector2(nx * ARENA.x, ny * ARENA.y)


func get_combat_snapshot() -> Dictionary:
	if controller == null:
		return {}
	if controller.has_method("get_combat_snapshot"):
		var snap: Variant = controller.get_combat_snapshot()
		if snap is Dictionary:
			return snap
	if controller.combat != null and controller.combat.has_method("get_snapshot"):
		var raw: Variant = controller.combat.get_snapshot()
		if raw is Dictionary:
			return raw
	return {}


func _resolve_hero_id() -> String:
	var snap: Dictionary = get_combat_snapshot()
	var units: Array = snap.get("units", []) if snap.get("units", []) is Array else []
	# Keep the current selection if that hero is still standing.
	if _selected_hero_id != "":
		for unit in units:
			if unit is Dictionary and str(unit.get("hero_id", "")) == _selected_hero_id and bool(unit.get("alive", true)):
				return _selected_hero_id
	for unit in units:
		if unit is Dictionary and str(unit.get("team", "")) == "hero" and bool(unit.get("alive", true)) and not bool(unit.get("is_structure", false)):
			return str(unit.get("hero_id", ""))
	return _selected_hero_id


# --- Gesture arbitration ----------------------------------------------------

func simulate_gesture(press_pos: Vector2, release_pos: Vector2, hold_seconds: float) -> Dictionary:
	## Deterministic, headless-testable twin of the pointer handler. Performs the same
	## tap vs hold/drag arbitration and calls the controller.
	if controller == null:
		controller = GameState.get_controller()
	if controller == null:
		return {"ok": false, "reason": "No master linked.", "gesture": "none"}
	_flash_timer = 0.0
	_flash_text = ""
	var drift: float = press_pos.distance_to(release_pos)
	var is_tap: bool = hold_seconds < TAP_MAX_SECONDS and drift < DRAG_DRIFT_PX
	if is_tap:
		var ground: Vector2 = screen_to_ground(release_pos)
		var raw: Variant = controller.drop_rally_flare(ground)
		var result: Dictionary = (raw as Dictionary).duplicate() if raw is Dictionary else {"ok": false, "reason": "rally command unavailable"}
		result["gesture"] = "rally"
		result["ground"] = ground
		_set_flash(result, "RALLY")
		gesture_committed.emit(result, "rally", ground)
		return result
	var slow_started: bool = false
	var slow_raw: Variant = controller.set_slow_mo(true)
	if slow_raw is Dictionary and bool((slow_raw as Dictionary).get("ok", false)):
		slow_started = true
	var hero_id: String = _resolve_hero_id()
	var target: Vector2 = screen_to_ground(release_pos)
	var result: Dictionary = {"ok": false, "reason": "No living hero available for the arrow.", "refused": false, "tag": ""}
	if hero_id != "":
		var arrow_raw: Variant = controller.issue_tactical_arrow(hero_id, target)
		if arrow_raw is Dictionary:
			result = (arrow_raw as Dictionary).duplicate()
	if slow_started:
		controller.set_slow_mo(false)
	result["gesture"] = "arrow"
	result["ground"] = target
	result["hero_id"] = hero_id
	_set_flash(result, "ARROW")
	gesture_committed.emit(result, "arrow", target)
	return result


func _set_flash(result: Dictionary, prefix: String) -> void:
	_flash_timer = 2.4
	if bool(result.get("ok", false)):
		_flash_tone = UiKit.CYAN if prefix == "ARROW" else UiKit.EMERALD
		_flash_text = ("ARROW ORDER ACCEPTED" if prefix == "ARROW" else "RALLY FLARE DEPLOYED") + "  ·  ground (%.1f, %.1f)" % [float(result.get("ground", Vector2.ZERO).x), float(result.get("ground", Vector2.ZERO).y)]
	elif bool(result.get("refused", false)):
		_flash_tone = UiKit.CRIMSON
		_flash_text = "ORDER REFUSED  %s  ·  %s" % [str(result.get("tag", "")), str(result.get("reason", ""))]
	else:
		_flash_tone = UiKit.GOLD
		_flash_text = "ORDER FAILED  ·  %s" % str(result.get("reason", "not enough Command Energy"))
	queue_redraw()


func _begin_drag_mode() -> void:
	_dragging = true
	if controller == null:
		controller = GameState.get_controller()
	if controller == null or _slow_mo_started:
		return
	var raw: Variant = controller.set_slow_mo(true)
	if raw is Dictionary and bool((raw as Dictionary).get("ok", false)):
		_slow_mo_started = true


func _cancel_gesture() -> void:
	if _slow_mo_started and controller != null:
		controller.set_slow_mo(false)
	_slow_mo_started = false
	_pressing = false
	_dragging = false
	_hold_elapsed = 0.0


func _on_pointer_pressed(pos: Vector2) -> void:
	if not _enabled:
		return
	_pressing = true
	_dragging = false
	_press_pos = pos
	_current_pos = pos
	_hold_elapsed = 0.0
	_slow_mo_started = false
	queue_redraw()


func _on_pointer_moved(pos: Vector2) -> void:
	if not _pressing:
		return
	_current_pos = pos
	if not _dragging and _press_pos.distance_to(pos) >= DRAG_DRIFT_PX:
		_begin_drag_mode()
	queue_redraw()


func _on_pointer_released(pos: Vector2) -> void:
	if not _pressing:
		return
	_current_pos = pos
	var was_dragging: bool = _dragging
	var hold: float = _hold_elapsed
	_pressing = false
	_dragging = false
	_hold_elapsed = 0.0
	if controller == null:
		controller = GameState.get_controller()
	if controller == null:
		_slow_mo_started = false
		return
	if was_dragging or hold >= TAP_MAX_SECONDS:
		var hero_id: String = _resolve_hero_id()
		var target: Vector2 = screen_to_ground(pos)
		var raw: Variant = controller.issue_tactical_arrow(hero_id, target)
		var result: Dictionary = (raw as Dictionary).duplicate() if raw is Dictionary else {"ok": false, "reason": "arrow command unavailable"}
		if _slow_mo_started:
			controller.set_slow_mo(false)
		_slow_mo_started = false
		result["gesture"] = "arrow"
		result["ground"] = target
		result["hero_id"] = hero_id
		_set_flash(result, "ARROW")
		gesture_committed.emit(result, "arrow", target)
	else:
		var ground: Vector2 = screen_to_ground(pos)
		var raw: Variant = controller.drop_rally_flare(ground)
		var result: Dictionary = (raw as Dictionary).duplicate() if raw is Dictionary else {"ok": false, "reason": "rally command unavailable"}
		result["gesture"] = "rally"
		result["ground"] = ground
		_set_flash(result, "RALLY")
		gesture_committed.emit(result, "rally", ground)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not _enabled:
		return
	if _use_touch_events:
		if event is InputEventScreenTouch:
			var touch: InputEventScreenTouch = event
			if touch.pressed:
				_active_touches[touch.index] = true
				if _active_touches.size() > 1:
					_cancel_gesture()
					accept_event()
					return
				if touch.index == 0:
					_on_pointer_pressed(touch.position)
			else:
				_active_touches.erase(touch.index)
				if touch.index == 0:
					_on_pointer_released(touch.position)
			accept_event()
		elif event is InputEventScreenDrag:
			var drag: InputEventScreenDrag = event
			if drag.index == 0 and _active_touches.size() <= 1:
				_on_pointer_moved(drag.position)
			accept_event()
		return
	if event is InputEventMouseButton:
		var button_event: InputEventMouseButton = event
		if button_event.button_index == MOUSE_BUTTON_LEFT:
			if button_event.pressed:
				_on_pointer_pressed(button_event.position)
			else:
				_on_pointer_released(button_event.position)
			accept_event()
	elif event is InputEventMouseMotion and _pressing:
		var motion: InputEventMouseMotion = event
		_on_pointer_moved(motion.position)
		accept_event()


func _process(delta: float) -> void:
	if not _enabled:
		return
	if _pressing:
		_hold_elapsed += delta
		if _use_touch_events and _active_touches.size() > 1:
			_cancel_gesture()
		elif not _dragging and _hold_elapsed >= TAP_MAX_SECONDS:
			_current_pos = get_local_mouse_position()
			_begin_drag_mode()
		elif _use_touch_events:
			_current_pos = get_local_mouse_position()
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
	_redraw_accum += delta
	if _redraw_accum >= 0.033:
		_redraw_accum = 0.0
		_snapshot = get_combat_snapshot()
		queue_redraw()


# --- Drawing ----------------------------------------------------------------

func _draw() -> void:
	if not _enabled:
		return
	draw_count += 1
	var stage: Rect2 = get_stage_rect()
	var font: Font = ThemeDB.fallback_font
	# Arena plate.
	draw_rect(stage, Color(UiKit.OBSIDIAN, 0.88), true)
	draw_rect(stage, Color(UiKit.HAIRLINE, 0.9), false, 2.0)
	var cols: int = 16
	var rows: int = 9
	for i in range(1, cols):
		var gx: float = stage.position.x + stage.size.x * float(i) / float(cols)
		draw_line(Vector2(gx, stage.position.y), Vector2(gx, stage.end.y), Color(UiKit.HAIRLINE, 0.35), 1.0)
	for j in range(1, rows):
		var gy: float = stage.position.y + stage.size.y * float(j) / float(rows)
		draw_line(Vector2(stage.position.x, gy), Vector2(stage.end.x, gy), Color(UiKit.HAIRLINE, 0.35), 1.0)
	if _snapshot.is_empty():
		_snapshot = get_combat_snapshot()
	var snap: Dictionary = _snapshot
	var units: Array = snap.get("units", []) if snap.get("units", []) is Array else []
	# Rally flare ring.
	var rally: Dictionary = snap.get("rally", {}) if snap.get("rally", {}) is Dictionary else {}
	if not rally.is_empty():
		var rpos: Vector2 = rally.get("pos", Vector2.ZERO)
		var rc: Vector2 = ground_to_screen(rpos)
		var radius_px: float = RALLY_RADIUS_M / ARENA.x * stage.size.x
		draw_circle(rc, radius_px, Color(UiKit.CYAN, 0.12))
		draw_arc(rc, radius_px, 0.0, TAU, 48, UiKit.CYAN, 3.0, true)
		draw_arc(rc, radius_px * 0.55, 0.0, TAU, 32, Color(UiKit.CYAN, 0.6), 2.0, true)
	# Evacuation portal.
	var portal: Dictionary = snap.get("portal", {}) if snap.get("portal", {}) is Dictionary else {}
	if not portal.is_empty():
		var ppos: Vector2 = portal.get("pos", Vector2(2.5, 9.0))
		var pc: Vector2 = ground_to_screen(ppos)
		var pr: float = 1.4 / ARENA.x * stage.size.x
		draw_circle(pc, pr, Color(UiKit.EMERALD, 0.25))
		draw_arc(pc, pr, 0.0, TAU, 36, UiKit.EMERALD, 3.0, true)
		draw_string(font, pc + Vector2(-40.0, -pr - 8.0), "PORTAL", HORIZONTAL_ALIGNMENT_CENTER, 80.0, 13, UiKit.EMERALD)
	# Units.
	var selected_pos: Vector2 = Vector2.ZERO
	var has_selected_pos: bool = false
	for unit in units:
		if not (unit is Dictionary):
			continue
		var u: Dictionary = unit
		var upos: Vector2 = ground_to_screen(u.get("pos", Vector2.ZERO))
		var team: String = str(u.get("team", "enemy"))
		var alive: bool = bool(u.get("alive", true)) and float(u.get("hp", 0.0)) > 0.0
		var is_boss: bool = bool(u.get("is_boss", false))
		var is_structure: bool = bool(u.get("is_structure", false))
		var hero_id: String = str(u.get("hero_id", ""))
		if team == "hero" and hero_id != "" and hero_id == _selected_hero_id and alive:
			selected_pos = upos
			has_selected_pos = true
		if not alive and not is_structure:
			draw_line(upos + Vector2(-7.0, -7.0), upos + Vector2(7.0, 7.0), Color(UiKit.MUTED, 0.55), 2.0)
			draw_line(upos + Vector2(7.0, -7.0), upos + Vector2(-7.0, 7.0), Color(UiKit.MUTED, 0.55), 2.0)
			continue
		var base_color: Color = UiKit.CYAN if team == "hero" else UiKit.CRIMSON
		if is_structure:
			var kind: String = str(u.get("structure_kind", ""))
			var size_vec: Vector2 = Vector2(14.0, 34.0) if kind == "gate" else Vector2(26.0, 20.0)
			draw_rect(Rect2(upos - size_vec * 0.5, size_vec), UiKit.GOLD if alive else Color(UiKit.MUTED, 0.6), true)
			draw_rect(Rect2(upos - size_vec * 0.5, size_vec), UiKit.OBSIDIAN, false, 2.0)
			draw_string(font, upos + Vector2(-24.0, -size_vec.y * 0.5 - 6.0), kind.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 48.0, 11, UiKit.GOLD)
			continue
		var radius: float = 18.0 if is_boss else (10.0 if team == "hero" else 8.0)
		draw_circle(upos, radius + 2.0, Color(UiKit.OBSIDIAN, 0.9))
		draw_circle(upos, radius, base_color.darkened(0.25 if team == "enemy" else 0.1))
		draw_arc(upos, radius, 0.0, TAU, 24, base_color.lightened(0.3), 2.0, true)
		if team == "hero" and hero_id == _selected_hero_id:
			draw_arc(upos, radius + 6.0, 0.0, TAU, 28, UiKit.GOLD, 2.5, true)
		if is_boss:
			draw_arc(upos, radius + 10.0, 0.0, TAU, 32, Color(UiKit.CRIMSON, 0.55), 2.0, true)
		# HP bar + name.
		var ratio: float = clampf(float(u.get("hp", 0.0)) / maxf(float(u.get("max_hp", 1.0)), 1.0), 0.0, 1.0)
		var bar_w: float = 44.0 if is_boss else 30.0
		var bar_pos: Vector2 = upos + Vector2(-bar_w * 0.5, -radius - 12.0)
		draw_rect(Rect2(bar_pos, Vector2(bar_w, 4.0)), Color(UiKit.OBSIDIAN, 0.9), true)
		draw_rect(Rect2(bar_pos, Vector2(bar_w * ratio, 4.0)), UiKit.tone_for_hp(ratio), true)
		var display_name: String = str(u.get("name", ""))
		if not is_boss and display_name.length() > 12:
			display_name = display_name.substr(0, 12)
		draw_string(font, upos + Vector2(-60.0, -radius - 16.0), display_name, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 11, Color(UiKit.TEXT, 0.9))
		var tag: String = str(u.get("refusal_tag", ""))
		if tag == "" and str(u.get("status_tag", "")) != "":
			tag = str(u.get("status_tag", ""))
		if tag != "":
			draw_string(font, upos + Vector2(-60.0, radius + 16.0), tag, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 11, UiKit.CRIMSON)
	# Ghost directional arrow while holding.
	if _pressing and _dragging:
		var origin: Vector2 = selected_pos if has_selected_pos else _press_pos
		var target_screen: Vector2 = _current_pos
		_draw_arrow(origin, target_screen)
		var label_pos: Vector2 = target_screen + Vector2(12.0, -8.0)
		draw_string(font, label_pos, "ARROW −25 CE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiKit.CYAN)
		if _slow_mo_started:
			draw_string(font, label_pos + Vector2(0.0, 16.0), "SLOW-MO 0.25×", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiKit.EMERALD)
	# Slow-mo scanlines.
	var slow_active: bool = bool(snap.get("slow_mo", false)) or (_dragging and _slow_mo_started)
	if slow_active:
		var y: float = stage.position.y
		while y < stage.end.y:
			draw_line(Vector2(stage.position.x, y), Vector2(stage.end.x, y), Color(UiKit.CYAN, 0.07), 2.0)
			y += 10.0
		draw_rect(stage, Color(UiKit.CYAN, 0.8), false, 2.5)
		draw_string(font, stage.position + Vector2(14.0, 24.0), "TACTICAL SLOW-MO 0.25×", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiKit.CYAN)
	# Feedback flash.
	if _flash_timer > 0.0 and _flash_text != "":
		var text_size: Vector2 = font.get_string_size(_flash_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		var plate: Rect2 = Rect2(stage.position.x + (stage.size.x - text_size.x) * 0.5 - 14.0, stage.end.y - 40.0, text_size.x + 28.0, 28.0)
		draw_rect(plate, Color(UiKit.OBSIDIAN, 0.9), true)
		draw_rect(plate, _flash_tone, false, 1.5)
		draw_string(font, Vector2(plate.position.x + 14.0, plate.position.y + 20.0), _flash_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, _flash_tone)


func _draw_arrow(from_pos: Vector2, to_pos: Vector2) -> void:
	var delta: Vector2 = to_pos - from_pos
	var length: float = delta.length()
	if length < 4.0:
		return
	var dir: Vector2 = delta / length
	var start: Vector2 = from_pos + dir * 18.0
	var end: Vector2 = to_pos
	if start.distance_to(end) < 8.0:
		return
	draw_line(start, end, Color(UiKit.OBSIDIAN, 0.8), 8.0, true)
	draw_line(start, end, UiKit.CYAN, 3.5, true)
	var head: float = 16.0
	var normal: Vector2 = Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([end + dir * 4.0, end - dir * head + normal * head * 0.6, end - dir * head - normal * head * 0.6]), UiKit.CYAN)
	draw_arc(from_pos, 20.0, 0.0, TAU, 24, Color(UiKit.CYAN, 0.7), 2.0, true)
