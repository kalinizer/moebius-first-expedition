class_name MemorialOverlay
extends MoebiusOverlay
## Memorial Archive: relics of the fallen, enshrinement slots and lobby grief relief.
## The dead stay dead; only their weapons and epitaphs remain here.

var _summary_label: Label = null
var _message_label: Label = null
var _list: VBoxContainer = null
var _signature: String = ""
var _message: String = ""


func _frame_size() -> Vector2:
	return Vector2(1040.0, 630.0)


func _on_build(body: VBoxContainer) -> void:
	_summary_label = UiKit.make_label("", 16, UiKit.VIOLET, true)
	_summary_label.name = "SummaryLabel"
	body.add_child(_summary_label)
	_message_label = UiKit.make_label("", 15, UiKit.EMERALD, true)
	body.add_child(_message_label)
	var scroll: ScrollContainer = UiKit.make_scroll()
	body.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "RelicList"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)


func _on_open() -> void:
	_message = ""
	_signature = ""


func _relics() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if controller == null or controller.archive == null or not controller.archive.has_method("list_relics"):
		return out
	var raw: Variant = controller.archive.list_relics()
	if raw is Array:
		for item in raw:
			if item is Dictionary:
				out.append(item)
	return out


func _slots() -> int:
	var archive_level: int = 1
	if controller != null and controller.citadel != null and controller.citadel.has_method("facility_level"):
		archive_level = maxi(1, int(controller.citadel.facility_level("memorial_archive")))
	return 5 + archive_level - 1


func _enshrined_count(relics: Array[Dictionary]) -> int:
	var count: int = 0
	for relic in relics:
		if bool(relic.get("enshrined", false)):
			count += 1
	return count


func _on_enshrine(relic_id: String) -> void:
	if controller == null:
		return
	var result: Dictionary = controller.enshrine_relic(relic_id)
	if bool(result.get("ok", false)):
		var relic: Dictionary = result.get("relic") if result.get("relic") is Dictionary else {}
		_message = "%s enshrined. The lobby exhales — grief relief deepens." % str(relic.get("hero_name", "Relic"))
		_message_label.add_theme_color_override("font_color", UiKit.EMERALD)
	else:
		_message = "Refused: %s" % str(result.get("reason", "no free plinth."))
		_message_label.add_theme_color_override("font_color", UiKit.CRIMSON)
	_signature = ""
	refresh()


func refresh() -> void:
	if not _built:
		return
	if controller == null:
		controller = GameState.get_controller()
	_message_label.text = _message
	var relics: Array[Dictionary] = _relics()
	var slots: int = _slots()
	var enshrined: int = _enshrined_count(relics)
	var relief: float = 1.0
	if controller != null and controller.archive != null and controller.archive.has_method("grief_relief_multiplier"):
		relief = float(controller.archive.grief_relief_multiplier())
	var stress: float = float(controller.citadel.lobby_stress) if controller != null and controller.citadel != null else 0.0
	if controller == null or controller.citadel == null:
		_summary_label.text = "No master linked — the Archive waits for names to remember."
	else:
		_summary_label.text = "Enshrined %d / %d plinths   ·   Grief relief ×%.2f   ·   Lobby stress %.0f   ·   The dead stay dead; only their weapons remain." % [
			enshrined, slots, relief, stress
		]
	var parts: Array[String] = ["%d:%d" % [slots, relics.size()]]
	for relic in relics:
		parts.append("%s:%s" % [str(relic.get("id", "")), str(relic.get("enshrined", false))])
	var signature: String = "|".join(parts)
	if signature == _signature:
		return
	_signature = signature
	_clear_children(_list)
	if relics.is_empty():
		var empty: Label = UiKit.make_label("No relics yet. Every fallen vanguard's weapon is recovered from the tower and recorded here.", 16, UiKit.MUTED, true)
		empty.name = "EmptyLabel"
		_list.add_child(empty)
		return
	var slots_full: bool = enshrined >= slots
	for relic in relics:
		_list.add_child(_make_relic_row(relic, slots_full))


func _make_relic_row(relic: Dictionary, slots_full: bool) -> PanelContainer:
	var is_enshrined: bool = bool(relic.get("enshrined", false))
	var panel: PanelContainer = UiKit.make_panel(Color(UiKit.OBSIDIAN, 0.85), UiKit.VIOLET if is_enshrined else UiKit.HAIRLINE, 1, 8, 10)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_theme_constant_override("separation", 2)
	row.add_child(text_box)
	var title_text: String = "%s  ·  %s" % [str(relic.get("hero_name", "Unknown")), str(relic.get("weapon", "Unknown weapon"))]
	text_box.add_child(UiKit.make_label(title_text, 18, UiKit.TEXT if not is_enshrined else UiKit.VIOLET.lightened(0.25)))
	var floor_num: int = int(relic.get("floor", 0))
	var place: String = "Promotion Chamber" if floor_num <= 0 else ("Floor %d" % floor_num)
	text_box.add_child(UiKit.make_label("Maker: %s   ·   Homeworld: %s   ·   Fell: %s   ·   Killer: %s" % [
		str(relic.get("maker", "Unknown")), str(relic.get("home_world", "—")), place, str(relic.get("killer", "Unknown"))
	], 14, UiKit.MUTED))
	var epitaph: String = str(relic.get("epitaph", ""))
	if epitaph != "":
		text_box.add_child(UiKit.make_label("“%s”" % epitaph, 14, Color(UiKit.MUTED, 0.9), true))
	var button: Button = UiKit.make_button("ENSHRINED" if is_enshrined else ("NO PLINTH" if slots_full else "ENSHRINE"), UiKit.VIOLET, Vector2(150.0, 52.0), 15)
	button.name = "Enshrine_%s" % str(relic.get("id", "relic"))
	button.disabled = is_enshrined or slots_full
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(_on_enshrine.bind(str(relic.get("id", ""))))
	row.add_child(button)
	return panel
