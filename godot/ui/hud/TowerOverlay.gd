class_name TowerOverlay
extends MoebiusOverlay
## Tower Expedition launcher: floor pager (1..100), floor intel from TowerGenerator,
## party selection (up to five) and a Deploy button that delegates to
## GameController.start_expedition(floor, squad_ids).

signal deployment_started(floor_number: int)

var selected_floor: int = 1
var _floor_label: Label = null
var _mode_label: Label = null
var _prev_button: Button = null
var _next_button: Button = null
var _info_title: Label = null
var _info_meta: Label = null
var _info_body: Label = null
var _rewards_label: Label = null
var _drops_label: Label = null
var _sealed_label: Label = null
var _party_list: VBoxContainer = null
var _deploy_button: Button = null
var _result_label: Label = null
var _squad_ids: Array[String] = []
var _last_roster_signature: String = ""


func _frame_size() -> Vector2:
	return Vector2(1080.0, 640.0)


func _on_build(body: VBoxContainer) -> void:
	var pager := HBoxContainer.new()
	pager.name = "FloorPager"
	pager.add_theme_constant_override("separation", 10)
	body.add_child(pager)
	_prev_button = UiKit.make_button("< PREV", UiKit.CYAN, Vector2(112.0, 50.0), 15)
	_prev_button.name = "PrevFloorButton"
	_prev_button.pressed.connect(_on_step_floor.bind(-1))
	pager.add_child(_prev_button)
	_floor_label = UiKit.make_label("FLOOR 1 / 100", 24, UiKit.TEXT)
	_floor_label.name = "FloorLabel"
	_floor_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_floor_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pager.add_child(_floor_label)
	_mode_label = UiKit.make_label("", 15, UiKit.CYAN)
	pager.add_child(_mode_label)
	_next_button = UiKit.make_button("NEXT >", UiKit.CYAN, Vector2(112.0, 50.0), 15)
	_next_button.name = "NextFloorButton"
	_next_button.pressed.connect(_on_step_floor.bind(1))
	pager.add_child(_next_button)

	var columns := HBoxContainer.new()
	columns.name = "Columns"
	columns.add_theme_constant_override("separation", 12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(columns)

	var intel_card: VBoxContainer = _make_card("FLOOR INTEL", UiKit.CYAN, 12)
	_card_panel_of(intel_card).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_panel_of(intel_card).size_flags_stretch_ratio = 1.45
	columns.add_child(_card_panel_of(intel_card))
	_info_title = UiKit.make_label("", 22, UiKit.TEXT)
	_info_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intel_card.add_child(_info_title)
	_info_meta = UiKit.make_label("", 15, UiKit.CYAN)
	_info_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intel_card.add_child(_info_meta)
	_info_body = UiKit.make_label("", 14, UiKit.TEXT, true)
	intel_card.add_child(_info_body)
	_sealed_label = UiKit.make_label("", 15, UiKit.GOLD, true)
	_sealed_label.name = "SealedLabel"
	intel_card.add_child(_sealed_label)
	intel_card.add_child(UiKit.make_rule())
	_rewards_label = UiKit.make_label("", 15, UiKit.GOLD, true)
	_rewards_label.name = "RewardsLabel"
	intel_card.add_child(_rewards_label)
	_drops_label = UiKit.make_label("", 14, UiKit.MUTED, true)
	intel_card.add_child(_drops_label)

	var party_card: VBoxContainer = _make_card("STRIKE PARTY (MAX 5)", UiKit.GOLD, 12)
	_card_panel_of(party_card).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(_card_panel_of(party_card))
	party_card.add_child(UiKit.make_label("Tap to toggle. Five or fewer march; with none selected the five strongest deploy.", 13, UiKit.MUTED, true))
	var party_scroll: ScrollContainer = UiKit.make_scroll()
	party_card.add_child(party_scroll)
	_party_list = VBoxContainer.new()
	_party_list.name = "PartyList"
	_party_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_party_list.add_theme_constant_override("separation", 6)
	party_scroll.add_child(_party_list)
	_result_label = UiKit.make_label("", 14, UiKit.CRIMSON, true)
	party_card.add_child(_result_label)
	_deploy_button = UiKit.make_button("DEPLOY SQUAD", UiKit.EMERALD, Vector2(260.0, 58.0), 18)
	_deploy_button.name = "DeployButton"
	_deploy_button.pressed.connect(_on_deploy)
	party_card.add_child(_deploy_button)


func _on_open() -> void:
	_result_label.text = ""
	_last_roster_signature = ""
	_squad_ids.clear()
	selected_floor = 1
	if controller != null and controller.citadel != null:
		selected_floor = clampi(int(controller.citadel.highest_floor) + 1, 1, 100)


func _on_close() -> void:
	_last_roster_signature = ""


func _on_step_floor(direction: int) -> void:
	selected_floor = clampi(selected_floor + direction, 1, 100)
	_result_label.text = ""
	refresh()


func _living_roster() -> Array[HeroData]:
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
		parts.append("%s:%d:%d" % [h.hero_id, h.star_rank, h.level])
	return "|".join(parts)


func _sync_party(force: bool = false) -> void:
	var roster: Array[HeroData] = _living_roster()
	var signature: String = _roster_signature(roster)
	if not force and signature == _last_roster_signature:
		return
	_last_roster_signature = signature
	var kept: Array[String] = []
	for id in _squad_ids:
		for h in roster:
			if h.hero_id == id and not kept.has(id):
				kept.append(id)
	_squad_ids = kept
	_clear_children(_party_list)
	if roster.is_empty():
		_party_list.add_child(UiKit.make_label("No living recruits to deploy.", 15, UiKit.CRIMSON))
		return
	for h in roster:
		var selected: bool = _squad_ids.has(h.hero_id)
		var label_text: String = "%s%s  %s · Lv %d · STR %.0f STA %.0f" % [
			"ON · " if selected else "", h.hero_name, UiKit.star_text(h.star_rank), h.level, h.strength, h.stamina
		]
		var button: Button = UiKit.make_button(label_text, UiKit.GOLD, Vector2(250.0, 50.0), 14)
		button.name = "Party_%s" % h.hero_id
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiKit.restyle_button(button, UiKit.GOLD, selected)
		if not selected and _squad_ids.size() >= 5:
			button.disabled = false
		button.pressed.connect(_on_toggle_party.bind(h.hero_id))
		_party_list.add_child(button)


func _on_toggle_party(hero_id: String) -> void:
	if _squad_ids.has(hero_id):
		_squad_ids.erase(hero_id)
	elif _squad_ids.size() < 5:
		_squad_ids.append(hero_id)
	_result_label.text = ""
	_last_roster_signature = ""
	refresh()


func _on_deploy() -> void:
	if controller == null or controller.citadel == null:
		_result_label.text = "No master linked."
		return
	var result: Dictionary = controller.start_expedition(selected_floor, _squad_ids.duplicate())
	if bool(result.get("ok", false)):
		_result_label.text = ""
		deployment_started.emit(selected_floor)
		close_overlay()
	else:
		_result_label.text = "Cannot deploy: %s" % str(result.get("reason", "the tower refuses."))


func refresh() -> void:
	if not _built:
		return
	if controller == null:
		controller = GameState.get_controller()
	_sync_party(false)
	if controller == null or controller.citadel == null or controller.tower == null:
		_floor_label.text = "FLOOR — / 100"
		_info_title.text = "No master linked."
		_info_meta.text = ""
		_info_body.text = "Start a new game to survey the Goblin Frontier."
		_sealed_label.text = ""
		_rewards_label.text = ""
		_drops_label.text = ""
		_deploy_button.disabled = true
		_mode_label.text = ""
		return
	selected_floor = clampi(selected_floor, 1, 100)
	var highest: int = int(controller.citadel.highest_floor)
	var blueprint: Variant = controller.tower.get_floor(selected_floor)
	_floor_label.text = "FLOOR %d / 100" % selected_floor
	_prev_button.disabled = selected_floor <= 1
	_next_button.disabled = selected_floor >= 100
	var sealed: bool = selected_floor > highest + 1
	if blueprint == null:
		_info_title.text = "Floor %d" % selected_floor
		_info_meta.text = ""
		_info_body.text = "Tower records unavailable."
		_rewards_label.text = ""
		_drops_label.text = ""
		_sealed_label.text = ""
		_deploy_button.disabled = true
		_mode_label.text = ""
		return
	var mode_text: String = str(blueprint.mission_mode)
	_info_title.text = "FLOOR %d — %s" % [selected_floor, str(blueprint.floor_title)]
	_info_meta.text = "%s · Zone %d · %s · Room count %d · Time limit %s" % [
		str(blueprint.zone_name), int(blueprint.zone_index), mode_text, int(blueprint.room_count), UiKit.fmt_time(float(blueprint.time_limit_sec))
	]
	var hazard: String = str(blueprint.hazard_tag).replace("_", " ")
	if hazard == "":
		hazard = "none"
	var enemies: Array[String] = []
	var has_boss_entry: bool = false
	for entry in blueprint.enemy_squad_definitions:
		if entry is Dictionary:
			var template: String = str(entry.get("template", "unknown")).replace("_", " ").capitalize()
			var count: int = int(entry.get("count", 1))
			var suffix: String = " (BOSS)" if bool(entry.get("is_boss", false)) else ""
			if suffix != "":
				has_boss_entry = true
			enemies.append("%s ×%d%s" % [template, count, suffix])
	var boss_def: Dictionary = blueprint.boss_definition if blueprint.boss_definition is Dictionary else {}
	if str(boss_def.get("name", "")) != "" and not has_boss_entry:
		enemies.append("%s (BOSS)" % str(boss_def.get("name", "Boss")))
	var boss_line: String = ""
	if blueprint.is_boss_floor:
		boss_line = "\nBoss floor: expect a multi-phase commander with cleaving attacks."
	_info_body.text = "Biome: %s\nHazard: %s%s\nHostiles: %s" % [
		str(blueprint.biome_type), hazard.capitalize(), boss_line, ", ".join(enemies) if not enemies.is_empty() else "None scouted"
	]
	var rewards: Dictionary = blueprint.rewards if blueprint.rewards is Dictionary else {}
	var garrison: bool = selected_floor <= highest
	_rewards_label.text = "Rewards: %s gold · %s XP · %s gems%s" % [
		UiKit.fmt_int(int(rewards.get("gold", 0))),
		UiKit.fmt_int(int(rewards.get("xp", 0))),
		UiKit.fmt_int(int(rewards.get("gems", 0))),
		"   ·   GARRISON PATROL: half gold, no gems, no floor progress" if garrison else "",
	]
	var drops: Array[String] = []
	for drop in blueprint.drops:
		if drop is Dictionary:
			drops.append("%s %d%%" % [str(drop.get("item", "?")).replace("_", " ").capitalize(), int(round(float(drop.get("chance", 0.0)) * (100.0 if float(drop.get("chance", 0.0)) <= 1.0 else 1.0)))])
	_drops_label.text = "Drops: %s" % (", ".join(drops) if not drops.is_empty() else "—")
	if sealed:
		_sealed_label.text = "SEALED — clear Floor %d before Floor %d opens." % [highest + 1, selected_floor]
		_sealed_label.add_theme_color_override("font_color", UiKit.CRIMSON)
	else:
		_sealed_label.text = "Route open. Press DEPLOY SQUAD to begin the raid." if not garrison else "Route open — cleared floors pay only a garrison stipend."
		_sealed_label.add_theme_color_override("font_color", UiKit.EMERALD)
	_mode_label.text = "%s · %s" % [mode_text.to_upper(), "BOSS" if blueprint.is_boss_floor else str(blueprint.difficulty_tag).to_upper()]
	var has_heroes: bool = not _living_roster().is_empty()
	_deploy_button.disabled = sealed or not has_heroes
