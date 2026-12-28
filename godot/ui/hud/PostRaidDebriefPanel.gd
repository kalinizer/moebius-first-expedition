class_name PostRaidDebriefPanel
extends VBoxContainer
## Five-second post-raid after-action debrief. Reveals the decisive timeline
## progressively across REVEAL_SECONDS real seconds, then waits for "Return to citadel".

signal return_requested

const REVEAL_SECONDS: float = 5.0
const MIN_STEP_SECONDS: float = 0.25

var _controller: Variant = null
var _debrief: Dictionary = {}
var _status_label: Label = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _metric_labels: Dictionary = {}
var _reveal_label: Label = null
var _timeline_box: VBoxContainer = null
var _timeline: Array = []
var _reveal_timer: float = 0.0
var _reveal_index: int = 0
var _step_interval: float = MIN_STEP_SECONDS
var _deaths_label: Label = null
var _injuries_label: Label = null
var _fusions_label: Label = null
var _drops_label: Label = null
var _highlights_label: Label = null
var _skip_button: Button = null
var _return_button: Button = null


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)
	set_process(false)
	_build()


func _build() -> void:
	if _status_label != null:
		return
	var top_card: VBoxContainer = _card("", UiKit.CYAN, 10)
	top_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_card_panel(top_card))
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_card.add_child(top_row)
	_status_label = UiKit.make_label("RESOLUTION", 26, UiKit.EMERALD)
	_status_label.name = "StatusLabel"
	top_row.add_child(_status_label)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 0)
	top_row.add_child(title_box)
	_title_label = UiKit.make_label("", 20, UiKit.TEXT)
	_title_label.name = "DebriefTitle"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_title_label.clip_text = true
	title_box.add_child(_title_label)
	_subtitle_label = UiKit.make_label("", 14, UiKit.MUTED)
	_subtitle_label.name = "DebriefSubtitle"
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	title_box.add_child(_subtitle_label)

	var metrics := HBoxContainer.new()
	metrics.name = "MetricsRow"
	metrics.add_theme_constant_override("separation", 10)
	add_child(metrics)
	for spec in [
		["gold", "GOLD", UiKit.GOLD],
		["xp", "EXPERIENCE", UiKit.CYAN],
		["gems", "GEMS", UiKit.CYAN],
		["renown", "RENOWN", UiKit.EMERALD],
		["kills", "KILLS", UiKit.TEXT],
	]:
		var cell: VBoxContainer = _card("", UiKit.HAIRLINE, 8)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		metrics.add_child(_card_panel(cell))
		cell.add_child(UiKit.make_label(str(spec[1]), 12, UiKit.MUTED))
		var value_label: Label = UiKit.make_label("+0", 24, spec[2])
		value_label.name = "Metric_%s" % str(spec[0])
		cell.add_child(value_label)
		_metric_labels[str(spec[0])] = value_label

	var middle := HBoxContainer.new()
	middle.name = "MiddleRow"
	middle.add_theme_constant_override("separation", 10)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(middle)
	var timeline_card: VBoxContainer = _card("DECISIVE TIMELINE · 5-SECOND REPLAY", UiKit.CYAN, 10)
	_card_panel(timeline_card).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_panel(timeline_card).size_flags_stretch_ratio = 1.55
	middle.add_child(_card_panel(timeline_card))
	var timeline_head := HBoxContainer.new()
	timeline_card.add_child(timeline_head)
	var spacer := UiKit.make_spacer()
	timeline_head.add_child(spacer)
	_reveal_label = UiKit.make_label("0 / 0", 14, UiKit.CYAN)
	_reveal_label.name = "RevealLabel"
	timeline_head.add_child(_reveal_label)
	var timeline_scroll: ScrollContainer = UiKit.make_scroll()
	timeline_card.add_child(timeline_scroll)
	_timeline_box = VBoxContainer.new()
	_timeline_box.name = "TimelineBox"
	_timeline_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline_box.add_theme_constant_override("separation", 4)
	timeline_scroll.add_child(_timeline_box)

	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 8)
	middle.add_child(side)
	var fallen_card: VBoxContainer = _card("FALLEN · RECOVERED RELICS", UiKit.CRIMSON, 10)
	fallen_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_child(_card_panel(fallen_card))
	_deaths_label = UiKit.make_label("", 14, UiKit.TEXT, true)
	_deaths_label.name = "DeathsLabel"
	fallen_card.add_child(_deaths_label)
	var injuries_card: VBoxContainer = _card("INJURIES", UiKit.GOLD, 10)
	injuries_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_child(_card_panel(injuries_card))
	_injuries_label = UiKit.make_label("", 14, UiKit.TEXT, true)
	_injuries_label.name = "InjuriesLabel"
	injuries_card.add_child(_injuries_label)
	var gains_card: VBoxContainer = _card("FUSIONS · DROPS · SURVIVORS", UiKit.VIOLET, 10)
	gains_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gains_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_card_panel(gains_card))
	_fusions_label = UiKit.make_label("", 14, UiKit.TEXT, true)
	_fusions_label.name = "FusionsLabel"
	gains_card.add_child(_fusions_label)
	_drops_label = UiKit.make_label("", 14, UiKit.MUTED, true)
	_drops_label.name = "DropsLabel"
	gains_card.add_child(_drops_label)

	var highlights_card: VBoxContainer = _card("MASTER'S SUMMARY", UiKit.GOLD, 8)
	highlights_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_card_panel(highlights_card))
	_highlights_label = UiKit.make_label("", 14, UiKit.TEXT, true)
	_highlights_label.name = "HighlightsLabel"
	highlights_card.add_child(_highlights_label)

	var footer := HBoxContainer.new()
	footer.name = "Footer"
	footer.add_theme_constant_override("separation", 10)
	add_child(footer)
	_skip_button = UiKit.make_button("SKIP TIMELINE", UiKit.MUTED, Vector2(180.0, 52.0), 15)
	_skip_button.name = "SkipButton"
	_skip_button.pressed.connect(skip_reveal)
	footer.add_child(_skip_button)
	footer.add_child(UiKit.make_spacer())
	_return_button = UiKit.make_button("RETURN TO CITADEL", UiKit.EMERALD, Vector2(260.0, 56.0), 17)
	_return_button.name = "ReturnButton"
	_return_button.pressed.connect(_on_return)
	footer.add_child(_return_button)


func present(controller: Variant, debrief: Dictionary) -> void:
	_build()
	_controller = controller
	_debrief = debrief if debrief is Dictionary else {}
	_status_label.text = ""
	_title_label.text = str(_debrief.get("title", "Tower Raid"))
	var floor_num: int = int(_debrief.get("floor", 0))
	if _debrief.is_empty():
		_status_label.text = "NO DEBRIEF"
		_subtitle_label.text = "No tower run has been resolved yet."
	else:
		var status: String = str(_debrief.get("status", "defeat"))
		var victory: bool = bool(_debrief.get("victory", false))
		var extracted: bool = bool(_debrief.get("extracted", false))
		if extracted:
			_status_label.text = "EXTRACTED"
			_status_label.add_theme_color_override("font_color", UiKit.GOLD)
		elif victory:
			_status_label.text = "VICTORY"
			_status_label.add_theme_color_override("font_color", UiKit.EMERALD)
		else:
			_status_label.text = "DEFEATED"
			_status_label.add_theme_color_override("font_color", UiKit.CRIMSON)
		_title_label.text = "Floor %d — %s · %s" % [floor_num, str(_debrief.get("title", "Unknown")), str(_debrief.get("zone", ""))]
		_subtitle_label.text = "Status: %s   ·   Elapsed %s   ·   Kills %d   ·   CE left %d" % [
			status.capitalize(), UiKit.fmt_time(float(_debrief.get("elapsed", 0.0))), int(_debrief.get("kills", 0)), int(round(float(_debrief.get("ce_left", 0.0))))
		]
	(_metric_labels["gold"] as Label).text = "+%s" % UiKit.fmt_int(int(_debrief.get("gold", 0)))
	(_metric_labels["xp"] as Label).text = "+%s" % UiKit.fmt_int(int(_debrief.get("xp", 0)))
	(_metric_labels["gems"] as Label).text = "+%s" % UiKit.fmt_int(int(_debrief.get("gems", 0)))
	(_metric_labels["renown"] as Label).text = "+%s" % UiKit.fmt_int(int(_debrief.get("renown", 0)))
	(_metric_labels["kills"] as Label).text = str(int(_debrief.get("kills", 0)))
	_fill_rosters()
	# Timeline replay.
	_timeline = _debrief.get("timeline", []) if _debrief.get("timeline", []) is Array else []
	_reveal_index = 0
	_reveal_timer = 0.0
	_step_interval = maxf(MIN_STEP_SECONDS, REVEAL_SECONDS / float(maxi(_timeline.size(), 1)))
	_clear_timeline()
	_update_reveal_ui()
	if _timeline.is_empty():
		_timeline_box.add_child(UiKit.make_label("No decisive moments were logged.", 14, UiKit.MUTED))
		set_process(false)
	else:
		set_process(true)


func refresh(controller: Variant, debrief: Dictionary) -> void:
	present(controller, debrief)


func _fill_rosters() -> void:
	var deaths: Array = _debrief.get("deaths", []) if _debrief.get("deaths", []) is Array else []
	var death_lines: Array[String] = []
	for entry in deaths:
		if entry is Dictionary:
			death_lines.append("%s — %s recovered for the Memorial Archive" % [str(entry.get("name", "Unknown")), str(entry.get("weapon", "weapon"))])
	_deaths_label.text = "\n".join(death_lines) if not death_lines.is_empty() else "None. Everyone who marched in walked out."
	_deaths_label.add_theme_color_override("font_color", UiKit.CRIMSON if not death_lines.is_empty() else UiKit.MUTED)
	var injuries: Array = _debrief.get("injuries", []) if _debrief.get("injuries", []) is Array else []
	var injury_lines: Array[String] = []
	for entry in injuries:
		if entry is Dictionary:
			injury_lines.append("%s — %s" % [str(entry.get("name", "Unknown")), str(entry.get("injury", "Injury"))])
	_injuries_label.text = "\n".join(injury_lines) if not injury_lines.is_empty() else "No new injuries."
	_injuries_label.add_theme_color_override("font_color", UiKit.GOLD if not injury_lines.is_empty() else UiKit.MUTED)
	var fusions: Array = _debrief.get("fusions", []) if _debrief.get("fusions", []) is Array else []
	var fusion_lines: Array[String] = []
	for fused in fusions:
		fusion_lines.append("Skill fusion: %s" % UiKit.skill_name(str(fused)))
	var drops: Dictionary = _debrief.get("drops", {}) if _debrief.get("drops", {}) is Dictionary else {}
	var drop_lines: Array[String] = []
	for key in drops.keys():
		drop_lines.append("%s ×%d" % [str(key).replace("_", " ").capitalize(), int(drops[key])])
	var survivors: Array = _debrief.get("survivors", []) if _debrief.get("survivors", []) is Array else []
	var survivor_names: Array[String] = []
	for s in survivors:
		survivor_names.append(str(s))
	var lines: Array[String] = []
	if fusion_lines.is_empty():
		lines.append("No new skill fusions.")
	else:
		lines.append_array(fusion_lines)
	lines.append("Drops: %s" % (", ".join(drop_lines) if not drop_lines.is_empty() else "nothing"))
	lines.append("Survivors: %s" % (", ".join(survivor_names) if not survivor_names.is_empty() else "none"))
	_fusions_label.text = "\n".join(lines)
	_drops_label.text = ""
	var highlights: Array = _debrief.get("highlights", []) if _debrief.get("highlights", []) is Array else []
	var highlight_lines: Array[String] = []
	for line in highlights:
		highlight_lines.append("· %s" % str(line))
	_highlights_label.text = "\n".join(highlight_lines) if not highlight_lines.is_empty() else "No highlights recorded."


func _clear_timeline() -> void:
	for child in _timeline_box.get_children():
		_timeline_box.remove_child(child)
		child.queue_free()


func _tone_color(tone: String) -> Color:
	match tone:
		"good":
			return UiKit.EMERALD
		"bad":
			return UiKit.CRIMSON
		"gold":
			return UiKit.GOLD
		"violet":
			return UiKit.VIOLET
		_:
			return UiKit.CYAN


func _reveal_next() -> void:
	if _reveal_index >= _timeline.size():
		return
	var entry: Dictionary = _timeline[_reveal_index] if _timeline[_reveal_index] is Dictionary else {}
	var row := HBoxContainer.new()
	row.name = "TimelineEntry_%d" % _reveal_index
	row.add_theme_constant_override("separation", 8)
	var tone: Color = _tone_color(str(entry.get("tone", "info")))
	var stamp: Label = UiKit.make_label("T+%05.1f" % float(entry.get("t", 0.0)), 14, UiKit.MUTED)
	stamp.custom_minimum_size = Vector2(74.0, 0.0)
	row.add_child(stamp)
	var marker: ColorRect = ColorRect.new()
	marker.color = tone
	marker.custom_minimum_size = Vector2(4.0, 0.0)
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(marker)
	var text_label: Label = UiKit.make_label(str(entry.get("text", "")), 15, tone.lightened(0.35) if tone != UiKit.CYAN else UiKit.TEXT, true)
	text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text_label)
	_timeline_box.add_child(row)
	_reveal_index += 1


func _update_reveal_ui() -> void:
	_reveal_label.text = "%d / %d" % [_reveal_index, _timeline.size()]
	var done: bool = _reveal_index >= _timeline.size()
	_skip_button.disabled = done
	if _skip_button.is_inside_tree():
		_skip_button.visible = not done


func _process(delta: float) -> void:
	if _reveal_index >= _timeline.size():
		set_process(false)
		return
	_reveal_timer += delta
	while _reveal_timer >= _step_interval and _reveal_index < _timeline.size():
		_reveal_timer -= _step_interval
		_reveal_next()
	_update_reveal_ui()
	if _reveal_index >= _timeline.size():
		set_process(false)


func skip_reveal() -> void:
	while _reveal_index < _timeline.size():
		_reveal_next()
	_update_reveal_ui()
	set_process(false)


func is_reveal_complete() -> bool:
	return _reveal_index >= _timeline.size()


func get_revealed_count() -> int:
	return _reveal_index


func get_timeline_count() -> int:
	return _timeline.size()


func _on_return() -> void:
	return_requested.emit()


func _card(title_text: String, accent: Color, pad: int) -> VBoxContainer:
	var panel: PanelContainer = UiKit.make_panel(Color(UiKit.OBSIDIAN, 0.85), accent, 1, 8, pad)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	if title_text != "":
		box.add_child(UiKit.make_label(title_text, 13, UiKit.MUTED if accent == UiKit.HAIRLINE else accent.lightened(0.25)))
	return box


func _card_panel(card_body: VBoxContainer) -> PanelContainer:
	return card_body.get_parent() as PanelContainer
