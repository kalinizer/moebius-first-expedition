class_name SynthesisOverlay
extends MoebiusOverlay
## Synthesis Chamber crucible: pick one host, toggle fodder, read the live forecast,
## then commit the irreversible transfer through GameController.commit_synthesis.

var _host_list: VBoxContainer = null
var _fodder_list: VBoxContainer = null
var _forecast_title: Label = null
var _forecast_label: Label = null
var _confirm_button: Button = null
var _result_label: Label = null
var _host_id: String = ""
var _fodder_ids: Array[String] = []
var _last_roster_signature: String = ""
var _last_forecast: Dictionary = {}


func _frame_size() -> Vector2:
	return Vector2(1080.0, 640.0)


func _on_build(body: VBoxContainer) -> void:
	body.add_child(UiKit.make_label("Transfer 45% of each fodder's stats and one skill fragment to the host. The fodder is erased forever; sanity erodes and the whole lobby panics.", 14, UiKit.MUTED, true))
	var columns := HBoxContainer.new()
	columns.name = "Columns"
	columns.add_theme_constant_override("separation", 12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(columns)

	var host_card: VBoxContainer = _make_card("1 · HOST (RECEIVES)", UiKit.CYAN, 10)
	_card_panel_of(host_card).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_panel_of(host_card).size_flags_stretch_ratio = 1.0
	columns.add_child(_card_panel_of(host_card))
	var host_scroll: ScrollContainer = UiKit.make_scroll()
	host_card.add_child(host_scroll)
	_host_list = VBoxContainer.new()
	_host_list.name = "HostList"
	_host_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_list.add_theme_constant_override("separation", 6)
	host_scroll.add_child(_host_list)

	var fodder_card: VBoxContainer = _make_card("2 · FODDER (ERASED FOREVER)", UiKit.CRIMSON, 10)
	_card_panel_of(fodder_card).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(_card_panel_of(fodder_card))
	var fodder_scroll: ScrollContainer = UiKit.make_scroll()
	fodder_card.add_child(fodder_scroll)
	_fodder_list = VBoxContainer.new()
	_fodder_list.name = "FodderList"
	_fodder_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fodder_list.add_theme_constant_override("separation", 6)
	fodder_scroll.add_child(_fodder_list)

	var forecast_card: VBoxContainer = _make_card("3 · FORECAST", UiKit.VIOLET, 12)
	_card_panel_of(forecast_card).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(_card_panel_of(forecast_card))
	_forecast_title = UiKit.make_label("Select a host.", 18, UiKit.TEXT)
	forecast_card.add_child(_forecast_title)
	_forecast_label = UiKit.make_label("", 15, UiKit.TEXT, true)
	_forecast_label.name = "ForecastLabel"
	_forecast_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	forecast_card.add_child(_forecast_label)
	_result_label = UiKit.make_label("", 14, UiKit.MUTED, true)
	_result_label.name = "ResultLabel"
	forecast_card.add_child(_result_label)
	_confirm_button = UiKit.make_button("COMMIT SYNTHESIS", UiKit.CRIMSON, Vector2(240.0, 56.0), 16)
	_confirm_button.name = "ConfirmButton"
	_confirm_button.pressed.connect(_on_confirm)
	forecast_card.add_child(_confirm_button)


func _on_open() -> void:
	_last_forecast = {}
	if _result_label != null:
		_result_label.text = ""
	_reconcile_roster(true)


func _on_close() -> void:
	_last_roster_signature = ""


func _roster() -> Array[HeroData]:
	var out: Array[HeroData] = []
	if controller == null or controller.citadel == null:
		return out
	for h in controller.citadel.roster:
		if h is HeroData and (h as HeroData).alive:
			out.append(h as HeroData)
	return out


func _roster_signature(roster: Array[HeroData]) -> String:
	var parts: Array[String] = []
	for h in roster:
		parts.append("%s:%d:%d:%s" % [h.hero_id, h.star_rank, h.level, h.hero_name])
	return "|".join(parts)


func _reconcile_roster(force: bool = false) -> void:
	var roster: Array[HeroData] = _roster()
	var signature: String = _roster_signature(roster)
	if not force and signature == _last_roster_signature:
		return
	_last_roster_signature = signature
	if not _host_id_in(roster, _host_id):
		_host_id = roster[0].hero_id if not roster.is_empty() else ""
	var kept: Array[String] = []
	for id in _fodder_ids:
		if id != _host_id and _host_id_in(roster, id) and not kept.has(id):
			kept.append(id)
	_fodder_ids = kept
	_rebuild_lists(roster)


func _host_id_in(roster: Array[HeroData], hero_id: String) -> bool:
	if hero_id == "":
		return false
	for h in roster:
		if h.hero_id == hero_id:
			return true
	return false


func _find_hero(roster: Array[HeroData], hero_id: String) -> HeroData:
	for h in roster:
		if h.hero_id == hero_id:
			return h
	return null


func _hero_button_text(h: HeroData) -> String:
	return "%s  %s  ·  Lv %d  ·  %s" % [h.hero_name, UiKit.star_text(h.star_rank), h.level, h.profession]


func _rebuild_lists(roster: Array[HeroData]) -> void:
	_clear_children(_host_list)
	_clear_children(_fodder_list)
	if roster.is_empty():
		_host_list.add_child(UiKit.make_label("No living recruits.", 15, UiKit.MUTED))
		_fodder_list.add_child(UiKit.make_label("Nothing to sacrifice.", 15, UiKit.MUTED))
		return
	for h in roster:
		var host_button: Button = UiKit.make_button(_hero_button_text(h), UiKit.CYAN, Vector2(250.0, 50.0), 14)
		host_button.name = "Host_%s" % h.hero_id
		host_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		host_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiKit.restyle_button(host_button, UiKit.CYAN, h.hero_id == _host_id)
		host_button.pressed.connect(_on_pick_host.bind(h.hero_id))
		_host_list.add_child(host_button)
	for h in roster:
		if h.hero_id == _host_id:
			continue
		var selected: bool = _fodder_ids.has(h.hero_id)
		var fodder_button: Button = UiKit.make_button(("SELECTED · " if selected else "") + _hero_button_text(h), UiKit.CRIMSON, Vector2(250.0, 50.0), 14)
		fodder_button.name = "Fodder_%s" % h.hero_id
		fodder_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		fodder_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiKit.restyle_button(fodder_button, UiKit.CRIMSON, selected)
		fodder_button.pressed.connect(_on_toggle_fodder.bind(h.hero_id))
		_fodder_list.add_child(fodder_button)


func _on_pick_host(hero_id: String) -> void:
	if hero_id == _host_id:
		return
	_host_id = hero_id
	_fodder_ids.erase(hero_id)
	_result_label.text = ""
	_last_roster_signature = ""
	refresh()


func _on_toggle_fodder(hero_id: String) -> void:
	if _fodder_ids.has(hero_id):
		_fodder_ids.erase(hero_id)
	else:
		_fodder_ids.append(hero_id)
	_result_label.text = ""
	_last_roster_signature = ""
	refresh()


func _on_confirm() -> void:
	if controller == null or _host_id == "" or _fodder_ids.is_empty():
		return
	var result: Dictionary = controller.commit_synthesis(_host_id, _fodder_ids.duplicate())
	if bool(result.get("ok", false)):
		var host: HeroData = result.get("host") if result.get("host") is HeroData else null
		_result_label.text = "SYNTHESIS COMPLETE — %s" % str(result.get("summary", "The chamber falls silent."))
		_result_label.add_theme_color_override("font_color", UiKit.VIOLET)
		_fodder_ids.clear()
		_last_roster_signature = ""
		if host != null:
			_host_id = host.hero_id
	else:
		_result_label.text = "Refused: %s" % str(result.get("reason", "The chamber rejects the offering."))
		_result_label.add_theme_color_override("font_color", UiKit.CRIMSON)
	refresh()


func refresh() -> void:
	if not _built:
		return
	if controller == null:
		controller = GameState.get_controller()
	_reconcile_roster(false)
	if controller == null or controller.citadel == null:
		_forecast_title.text = "No master linked."
		_forecast_label.text = "Start a new game to open the Synthesis Chamber."
		_confirm_button.disabled = true
		return
	var roster: Array[HeroData] = _roster()
	if _host_id == "" or _fodder_ids.is_empty():
		_forecast_title.text = "Select a host and at least one fodder." if _host_id != "" else "Select a host."
		_forecast_label.text = "Fodder heroes are permanently erased. Their stats, skill fragment and XP flow to the host; the whole lobby remembers."
		_confirm_button.disabled = true
		return
	var forecast: Dictionary = controller.forecast_synthesis(_host_id, _fodder_ids.duplicate())
	_last_forecast = forecast
	var host: HeroData = _find_hero(roster, _host_id)
	_forecast_title.text = "%s ← %d fodder" % [host.hero_name if host != null else _host_id, _fodder_ids.size()]
	if not bool(forecast.get("ok", false)):
		_forecast_label.text = str(forecast.get("reason", "Forecast unavailable."))
		_confirm_button.disabled = true
		return
	var gains: Dictionary = forecast.get("stat_gain", {}) if forecast.get("stat_gain", {}) is Dictionary else {}
	var names: Array = forecast.get("fodder_names", []) if forecast.get("fodder_names", []) is Array else []
	_forecast_label.text = "Fodder: %s\n\nStat transfer (+45%%):\n  STR +%.1f   DEX +%.1f\n  INT +%.1f   STA +%.1f\nXP gain: +%d\nSkill fragment: %s\n\nCrimson ledger:\n  Host Sanity −%.0f   (now %.0f)\n  Lobby Panic +%.0f%%   (stress %.0f)\n  Other heroes loyalty −3" % [
		", ".join(names) if not names.is_empty() else str(_fodder_ids.size()),
		float(gains.get("strength", 0.0)),
		float(gains.get("dexterity", 0.0)),
		float(gains.get("intelligence", 0.0)),
		float(gains.get("stamina", 0.0)),
		int(forecast.get("xp_gain", 0)),
		UiKit.skill_name(str(forecast.get("skill_fragment", ""))),
		float(forecast.get("sanity_loss", 0.0)),
		host.sanity if host != null else 0.0,
		float(forecast.get("lobby_panic", 0.0)),
		float(controller.citadel.lobby_stress),
	]
	_confirm_button.disabled = false
