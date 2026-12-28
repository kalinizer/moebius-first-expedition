class_name PromotionOverlay
extends MoebiusOverlay
## Promotion Chamber. Selection view lists every living recruit with level vs star cap,
## Attribute Stone cost and the blocking reason (PromotionEngine.can_attempt rules).
## Trial view is the diegetic blackout monitor: [CAMERA SIGNAL BLOCKED], live ECG canvas
## fed by trial telemetry, heart/mana numbers, elapsed bar and scrolling chamber logs.

const FALLBACK_STONE_COST: Dictionary = {1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6}
const OUTCOME_SUCCESS: String = "Doors open. A higher star walks out."
const OUTCOME_DEATH: String = "The room is empty."

var _mode: String = "select"
var _select_root: VBoxContainer = null
var _list: VBoxContainer = null
var _select_hint: Label = null
var _trial_root: VBoxContainer = null
var _trial_hero_label: Label = null
var _blackout_label: Label = null
var _ecg: ECGCanvas = null
var _heart_label: Label = null
var _mana_label: Label = null
var _elapsed_label: Label = null
var _elapsed_bar: ProgressBar = null
var _log_box: VBoxContainer = null
var _outcome_panel: PanelContainer = null
var _outcome_title: Label = null
var _outcome_body: Label = null
var _outcome_button: Button = null
var _last_snap: Dictionary = {}
var _roster_signature: String = ""
var _log_signature: String = ""


func _frame_size() -> Vector2:
	return Vector2(1100.0, 650.0)


func _on_build(body: VBoxContainer) -> void:
	if not EventBus.trial_telemetry.is_connected(_on_trial_telemetry):
		EventBus.trial_telemetry.connect(_on_trial_telemetry)
	_select_root = VBoxContainer.new()
	_select_root.name = "SelectionView"
	_select_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_select_root.add_theme_constant_override("separation", 10)
	body.add_child(_select_root)
	_select_hint = UiKit.make_label("The blast doors seal for 8.5 seconds and the camera feed is cut. Survivors gain a star, +0.4 origin memory and an awakened engraving. Failure is permanent — the room is empty.", 14, UiKit.MUTED, true)
	_select_hint.name = "SelectHint"
	_select_root.add_child(_select_hint)
	var scroll: ScrollContainer = UiKit.make_scroll()
	_select_root.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "CandidateList"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	_trial_root = VBoxContainer.new()
	_trial_root.name = "TrialView"
	_trial_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_trial_root.add_theme_constant_override("separation", 8)
	_trial_root.visible = false
	body.add_child(_trial_root)
	_build_trial_view()


func _build_trial_view() -> void:
	var blackout_panel: PanelContainer = UiKit.make_panel(Color(0.02, 0.027, 0.035, 1.0), Color(UiKit.CRIMSON, 0.7), 2, 8, 10)
	blackout_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trial_root.add_child(blackout_panel)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	blackout_panel.add_child(top_row)
	_blackout_label = UiKit.make_label("[CAMERA SIGNAL BLOCKED]", 30, UiKit.CRIMSON)
	_blackout_label.name = "BlackoutLabel"
	_blackout_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(_blackout_label)
	_trial_hero_label = UiKit.make_label("", 18, UiKit.TEXT)
	_trial_hero_label.name = "TrialHeroLabel"
	_trial_hero_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_row.add_child(_trial_hero_label)

	var vitals_row := HBoxContainer.new()
	vitals_row.name = "VitalsRow"
	vitals_row.add_theme_constant_override("separation", 16)
	_trial_root.add_child(vitals_row)
	_heart_label = UiKit.make_label("HEART RATE  —", 26, UiKit.EMERALD)
	_heart_label.name = "HeartLabel"
	vitals_row.add_child(_heart_label)
	_mana_label = UiKit.make_label("MANA DENSITY  —", 22, UiKit.VIOLET)
	_mana_label.name = "ManaLabel"
	_mana_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vitals_row.add_child(_mana_label)
	_elapsed_label = UiKit.make_label("T+0.0 s", 20, UiKit.CYAN)
	_elapsed_label.name = "ElapsedLabel"
	_elapsed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vitals_row.add_child(_elapsed_label)

	_ecg = ECGCanvas.new()
	_ecg.name = "ECGCanvas"
	_ecg.custom_minimum_size = Vector2(0.0, 180.0)
	_ecg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trial_root.add_child(_ecg)

	_elapsed_bar = UiKit.make_meter(UiKit.CRIMSON, 10.0)
	_elapsed_bar.name = "ElapsedBar"
	_elapsed_bar.max_value = 100.0
	_trial_root.add_child(_elapsed_bar)

	_outcome_panel = UiKit.make_panel(Color(UiKit.OBSIDIAN, 0.92), UiKit.EMERALD, 2, 8, 12)
	_outcome_panel.name = "OutcomePanel"
	_outcome_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outcome_panel.visible = false
	_trial_root.add_child(_outcome_panel)
	var outcome_row := HBoxContainer.new()
	outcome_row.add_theme_constant_override("separation", 14)
	_outcome_panel.add_child(outcome_row)
	var outcome_text := VBoxContainer.new()
	outcome_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outcome_text.add_theme_constant_override("separation", 2)
	outcome_row.add_child(outcome_text)
	_outcome_title = UiKit.make_label("", 22, UiKit.EMERALD)
	_outcome_title.name = "OutcomeTitle"
	outcome_text.add_child(_outcome_title)
	_outcome_body = UiKit.make_label("", 15, UiKit.TEXT, true)
	_outcome_body.name = "OutcomeBody"
	outcome_text.add_child(_outcome_body)
	_outcome_button = UiKit.make_button("CLOSE CHAMBER", UiKit.EMERALD, Vector2(190.0, 54.0), 16)
	_outcome_button.name = "OutcomeButton"
	_outcome_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_outcome_button.pressed.connect(_finish_close)
	outcome_row.add_child(_outcome_button)

	_log_box = VBoxContainer.new()
	_log_box.name = "LogBox"
	_log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_box.add_theme_constant_override("separation", 2)
	_trial_root.add_child(_log_box)


func _on_open() -> void:
	if controller == null:
		controller = GameState.get_controller()
	_roster_signature = ""
	_log_signature = ""
	var snap: Dictionary = _snapshot()
	if bool(snap.get("active", false)):
		_mode = "trial"
	else:
		_mode = "select"
	_apply_mode()


func _on_close() -> void:
	if _mode == "trial":
		var snap: Dictionary = _snapshot()
		if bool(snap.get("resolved", false)) and controller != null and controller.has_method("close_promotion"):
			controller.close_promotion()
	_mode = "select"
	_log_signature = ""
	_roster_signature = ""
	if _close_button != null:
		_close_button.disabled = false


func _apply_mode() -> void:
	var trial: bool = _mode == "trial"
	_select_root.visible = not trial
	_trial_root.visible = trial
	if _close_button != null:
		_close_button.disabled = trial and not bool(_snapshot().get("resolved", false))


func _snapshot() -> Dictionary:
	if controller == null:
		return {}
	if controller.has_method("get_promotion_snapshot"):
		var snap: Variant = controller.get_promotion_snapshot()
		if snap is Dictionary and not (snap as Dictionary).is_empty():
			return snap
	if controller.trial != null and controller.trial.has_method("get_snapshot"):
		var raw: Variant = controller.trial.get_snapshot()
		if raw is Dictionary:
			return raw
	return {}


func _eligibility(hero: HeroData) -> Dictionary:
	if controller != null and controller.trial != null and controller.trial.has_method("can_attempt"):
		var res: Variant = controller.trial.can_attempt(controller.citadel, hero.hero_id)
		if res is Dictionary:
			return res
	# Mirror of PromotionEngine.can_attempt for degraded / standalone use.
	if not hero.alive:
		return {"ok": false, "reason": "The dead do not return."}
	if hero.star_rank >= 6:
		return {"ok": false, "reason": "Peak star rank reached (6★)."}
	var cap: int = HeroData.level_cap_for_star(hero.star_rank)
	if hero.level < cap:
		return {"ok": false, "reason": "Requires Lv %d (currently Lv %d)." % [cap, hero.level]}
	var stones: int = int(controller.citadel.attribute_stones) if controller != null and controller.citadel != null else 0
	var cost: int = int(FALLBACK_STONE_COST.get(hero.star_rank, hero.star_rank))
	if stones < cost:
		return {"ok": false, "reason": "Requires %d Attribute Stones (have %d)." % [cost, stones]}
	return {"ok": true, "reason": ""}


func _living_roster() -> Array[HeroData]:
	var out: Array[HeroData] = []
	if controller == null or controller.citadel == null:
		return out
	for h in controller.citadel.roster:
		if h is HeroData and (h as HeroData).alive:
			out.append(h as HeroData)
	return out


func _rebuild_candidates() -> void:
	var roster: Array[HeroData] = _living_roster()
	var stones: int = int(controller.citadel.attribute_stones) if controller != null and controller.citadel != null else 0
	var signature_parts: Array[String] = ["stones:%d" % stones]
	for h in roster:
		signature_parts.append("%s:%d:%d" % [h.hero_id, h.star_rank, h.level])
	var signature: String = "|".join(signature_parts)
	if signature == _roster_signature:
		return
	_roster_signature = signature
	_clear_children(_list)
	if controller == null or controller.citadel == null:
		_list.add_child(UiKit.make_label("No master linked — start a new game to open the Promotion Chamber.", 16, UiKit.MUTED, true))
		return
	if roster.is_empty():
		_list.add_child(UiKit.make_label("No living recruits. The chamber stays dark.", 16, UiKit.CRIMSON, true))
		return
	for h in roster:
		_list.add_child(_make_candidate_row(h, stones))


func _make_candidate_row(hero: HeroData, stones_owned: int) -> PanelContainer:
	var verdict: Dictionary = _eligibility(hero)
	var ok: bool = bool(verdict.get("ok", false))
	var cost: int = int(FALLBACK_STONE_COST.get(hero.star_rank, hero.star_rank))
	var cap: int = HeroData.level_cap_for_star(hero.star_rank)
	var panel: PanelContainer = UiKit.make_panel(Color(UiKit.OBSIDIAN, 0.85), Color(UiKit.EMERALD, 0.6) if ok else UiKit.HAIRLINE, 1, 8, 10)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.name = "Candidate_%s" % hero.hero_id
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)
	var title_text: String = "%s  %s  ·  %s  ·  Lv %d / %d cap" % [
		hero.hero_name, UiKit.star_text(hero.star_rank), hero.profession, hero.level, cap
	]
	info.add_child(UiKit.make_label(title_text, 18, UiKit.TEXT))
	var detail: String = "Stones: %d owned · trial costs %d   ·   Composure %.0f · Sanity %.0f · Loyalty %.0f" % [
		stones_owned, cost, hero.composure, hero.sanity, hero.loyalty
	]
	info.add_child(UiKit.make_label(detail, 14, UiKit.MUTED))
	if ok:
		info.add_child(UiKit.make_label("Eligible — the blast doors will seal behind them.", 14, UiKit.EMERALD))
	else:
		info.add_child(UiKit.make_label("Blocked: %s" % str(verdict.get("reason", "Not eligible.")), 14, UiKit.CRIMSON))
	var button: Button = UiKit.make_button("ENTER TRIAL" if ok else "BLOCKED", UiKit.CRIMSON if ok else UiKit.MUTED, Vector2(170.0, 54.0), 16)
	button.name = "StartTrial_%s" % hero.hero_id
	button.disabled = not ok
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(_on_start_trial.bind(hero.hero_id))
	row.add_child(button)
	return panel


func _on_start_trial(hero_id: String) -> void:
	if controller == null:
		return
	var result: Dictionary = controller.start_promotion(hero_id)
	if bool(result.get("ok", false)):
		_mode = "trial"
		_log_signature = ""
		_roster_signature = ""
		_select_hint.text = ""
		_apply_mode()
		refresh()
	else:
		_select_hint.text = "Refused: %s" % str(result.get("reason", "not eligible."))
		_select_hint.add_theme_color_override("font_color", UiKit.CRIMSON)
		_roster_signature = ""
		refresh()


func _finish_close() -> void:
	if controller != null and controller.has_method("close_promotion"):
		var snap: Dictionary = _snapshot()
		if bool(snap.get("resolved", false)) or not bool(snap.get("active", false)):
			controller.close_promotion()
	close_overlay()


func _on_trial_telemetry(tick: Dictionary) -> void:
	if not visible or _mode != "trial":
		return
	if tick.has("hero_name") or not tick.has("t"):
		# Full snapshot shape.
		_last_snap = tick
		_apply_trial_snapshot(tick)
		return
	# Live telemetry pulse (PromotionEngine emits one sample per tick): fold it into the
	# current snapshot so the monitor redraws immediately instead of waiting for the
	# next throttled poll, without clobbering hero_name / logs / resolved.
	var samples: Array = _last_snap.get("telemetry", []) if _last_snap.get("telemetry", []) is Array else []
	if samples.is_empty() or samples[samples.size() - 1] != tick:
		samples.append(tick)
	_last_snap["telemetry"] = samples
	_last_snap["heart_rate"] = float(tick.get("heart_rate", _last_snap.get("heart_rate", 0.0)))
	_last_snap["mana_density"] = float(tick.get("mana_density", _last_snap.get("mana_density", 0.0)))
	_last_snap["elapsed"] = float(tick.get("t", _last_snap.get("elapsed", 0.0)))
	var log_text: String = str(tick.get("log", ""))
	if log_text != "" and _last_snap.get("logs") is Array:
		var log_list: Array = _last_snap["logs"]
		var last_text: String = ""
		if not log_list.is_empty() and log_list[log_list.size() - 1] is Dictionary:
			last_text = str((log_list[log_list.size() - 1] as Dictionary).get("text", ""))
		if last_text != log_text:
			log_list.append({"t": float(tick.get("t", 0.0)), "text": log_text})
	_apply_trial_snapshot(_last_snap)


func refresh() -> void:
	if not _built:
		return
	if controller == null:
		controller = GameState.get_controller()
	var snap: Dictionary = _snapshot()
	if _mode == "select" and bool(snap.get("active", false)):
		_mode = "trial"
		_log_signature = ""
	_apply_mode()
	if _mode == "trial":
		_last_snap = snap
		_apply_trial_snapshot(snap)
	else:
		_rebuild_candidates()


func _apply_trial_snapshot(snap: Dictionary) -> void:
	var elapsed: float = float(snap.get("elapsed", 0.0))
	var duration: float = maxf(float(snap.get("duration", 8.5)), 0.1)
	var heart: float = float(snap.get("heart_rate", 0.0))
	var mana: float = float(snap.get("mana_density", 0.0))
	var resolved: bool = bool(snap.get("resolved", false))
	var success: bool = bool(snap.get("success", false))
	var death: bool = bool(snap.get("death", false))
	var new_star: int = int(snap.get("new_star_rank", 0))
	var hero_name: String = str(snap.get("hero_name", "Unknown recruit"))
	if hero_name == "":
		hero_name = "Unknown recruit"
	_trial_hero_label.text = "%s  ·  subject of the sealed trial" % hero_name
	_heart_label.text = "HEART RATE  %d BPM" % int(round(heart))
	_mana_label.text = "MANA DENSITY  %d / 100" % int(round(mana))
	_elapsed_label.text = "T+%.1f s / %.1f s" % [minf(elapsed, duration), duration]
	_elapsed_bar.value = clampf(elapsed / duration * 100.0, 0.0, 100.0)
	UiKit.set_meter_tone(_elapsed_bar, UiKit.CRIMSON if death else (UiKit.EMERALD if resolved else UiKit.CYAN))
	_heart_label.add_theme_color_override("font_color", UiKit.CRIMSON if (death or heart >= 150.0) else UiKit.EMERALD)
	var samples: Array = snap.get("telemetry", []) if snap.get("telemetry", []) is Array else []
	_ecg.set_duration(duration)
	_ecg.set_telemetry(samples, heart, mana, resolved, death)
	if resolved:
		if death:
			_blackout_label.text = "[CAMERA SIGNAL LOST]"
			_blackout_label.add_theme_color_override("font_color", UiKit.CRIMSON)
		elif success:
			_blackout_label.text = "[CAMERA SIGNAL RESTORED]"
			_blackout_label.add_theme_color_override("font_color", UiKit.EMERALD)
		else:
			_blackout_label.text = "[CAMERA SIGNAL RESTORED]"
			_blackout_label.add_theme_color_override("font_color", UiKit.GOLD)
	else:
		_blackout_label.text = "[CAMERA SIGNAL BLOCKED]"
		_blackout_label.add_theme_color_override("font_color", UiKit.CRIMSON)
	_apply_outcome(resolved, success, death, hero_name, new_star)
	_apply_logs(snap.get("logs", []) if snap.get("logs", []) is Array else [], elapsed)
	if _close_button != null:
		_close_button.disabled = not resolved


func _apply_outcome(resolved: bool, success: bool, death: bool, hero_name: String, new_star: int) -> void:
	_outcome_panel.visible = resolved
	if not resolved:
		return
	if death:
		_outcome_panel.add_theme_stylebox_override("panel", UiKit.stylebox(Color(UiKit.OBSIDIAN, 0.94), UiKit.CRIMSON, 2, 8, 12))
		_outcome_title.text = "PROMOTION FAILED — %s" % hero_name.to_upper()
		_outcome_title.add_theme_color_override("font_color", UiKit.CRIMSON)
		_outcome_body.text = "%s\n%s did not walk out of the chamber. The weapon is recovered for the Memorial Archive." % [OUTCOME_DEATH, hero_name]
		_outcome_button.add_theme_color_override("font_color", UiKit.CRIMSON)
		UiKit.restyle_button(_outcome_button, UiKit.CRIMSON, true)
	elif success:
		_outcome_panel.add_theme_stylebox_override("panel", UiKit.stylebox(Color(UiKit.OBSIDIAN, 0.94), UiKit.EMERALD, 2, 8, 12))
		_outcome_title.text = "PROMOTION COMPLETE — %s IS NOW %d★" % [hero_name.to_upper(), new_star]
		_outcome_title.add_theme_color_override("font_color", UiKit.EMERALD)
		_outcome_body.text = "%s\n%s rises to %d★. Origin memory +0.4. Their engraving awakens." % [OUTCOME_SUCCESS, hero_name, new_star]
		_outcome_button.add_theme_color_override("font_color", UiKit.EMERALD)
		UiKit.restyle_button(_outcome_button, UiKit.EMERALD, true)
	else:
		_outcome_panel.add_theme_stylebox_override("panel", UiKit.stylebox(Color(UiKit.OBSIDIAN, 0.94), UiKit.GOLD, 2, 8, 12))
		_outcome_title.text = "TRIAL RESOLVED — %s" % hero_name.to_upper()
		_outcome_title.add_theme_color_override("font_color", UiKit.GOLD)
		_outcome_body.text = "The blast doors unseal. The chamber logs have been closed."
		UiKit.restyle_button(_outcome_button, UiKit.GOLD, true)


func _apply_logs(logs: Array, _elapsed: float) -> void:
	var count: int = logs.size()
	var last_text: String = ""
	if count > 0 and logs[count - 1] is Dictionary:
		last_text = str((logs[count - 1] as Dictionary).get("text", ""))
	var signature: String = "%d|%s" % [count, last_text]
	if signature == _log_signature:
		return
	_log_signature = signature
	_clear_children(_log_box)
	_log_box.add_child(UiKit.make_label("CHAMBER LOG", 13, UiKit.MUTED))
	if count == 0:
		_log_box.add_child(UiKit.make_label("Awaiting the first telemetry bucket…", 15, UiKit.MUTED))
		return
	var first: int = maxi(0, count - 6)
	for i in range(first, count):
		var entry: Dictionary = logs[i] if logs[i] is Dictionary else {}
		var is_latest: bool = i == count - 1
		var text: String = "T+%04.1f  %s" % [float(entry.get("t", 0.0)), str(entry.get("text", ""))]
		var label: Label = UiKit.make_label(text, 15, UiKit.TEXT if is_latest else Color(UiKit.MUTED, 0.55 + 0.45 * float(i - first) / float(maxi(count - first - 1, 1))), true)
		label.name = "LogLine_%d" % i
		_log_box.add_child(label)


func is_trial_view() -> bool:
	return _mode == "trial"


func get_ecg_canvas() -> ECGCanvas:
	return _ecg


func get_snapshot() -> Dictionary:
	return _last_snap
