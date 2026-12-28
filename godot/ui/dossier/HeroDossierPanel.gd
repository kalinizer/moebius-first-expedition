extends Control
## Slide-out Hero Dossier (GDD Part XVII): identity, star rank, class, level vs cap,
## homeworld, attributes, five-attribute psychological telemetry, injuries, weapon and
## maker's mark, skills (via SkillFusionGraph.skill_name), engraving and quick orders.
## Every quick command delegates to GameController and reports the result inline.

signal promotion_requested(hero_id: String)
signal closed

const STATION_ORDER: Array[String] = ["training", "smithy", "mess", "alchemy", "tactics", "infirmary", "idle"]
const STATION_TONES: Dictionary = {
	"training": UiKit.EMERALD,
	"smithy": UiKit.GOLD,
	"mess": UiKit.GOLD,
	"alchemy": UiKit.VIOLET,
	"tactics": UiKit.CYAN,
	"infirmary": UiKit.EMERALD,
	"idle": UiKit.MUTED,
}

var controller: Variant = null
var _hero: HeroData = null
var _built: bool = false
var _panel: PanelContainer = null
var _name_label: Label = null
var _subtitle_label: Label = null
var _origin_label: Label = null
var _post_label: Label = null
var _stat_labels: Dictionary = {}
var _psych_bars: Dictionary = {}
var _psych_values: Dictionary = {}
var _injuries_label: Label = null
var _weapon_label: Label = null
var _durability_bar: ProgressBar = null
var _durability_label: Label = null
var _skills_label: Label = null
var _engraving_label: Label = null
var _traits_label: Label = null
var _bio_label: Label = null
var _station_buttons: Dictionary = {}
var _terrace_buttons: Dictionary = {}
var _promote_button: Button = null
var _gift_button: Button = null
var _heal_button: Button = null
var _close_button: Button = null
var _feedback_label: Label = null
var _content_scroll: ScrollContainer = null


func _ready() -> void:
	_apply_dock_layout()
	_ensure_built()
	visible = false


func _apply_dock_layout() -> void:
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 1.0
	offset_left = -492.0
	offset_right = -8.0
	offset_top = 56.0
	offset_bottom = -8.0
	mouse_filter = Control.MOUSE_FILTER_STOP


func bind_hero(hero: HeroData, controller_ref: Variant = null) -> void:
	_ensure_built()
	if controller_ref != null:
		controller = controller_ref
	if controller == null:
		controller = GameState.get_controller()
	_hero = hero
	_feedback_label.text = ""
	if _hero != null:
		visible = true
	_update_values()


func close_panel() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_showing_hero() -> bool:
	return _hero != null and visible


func get_hero() -> HeroData:
	return _hero


func get_skill_names() -> Array[String]:
	var names: Array[String] = []
	if _hero == null:
		return names
	for skill_id in _sorted_skill_ids():
		names.append(UiKit.skill_name(skill_id))
	return names


func get_summary_text() -> String:
	if _hero == null:
		return ""
	var h: HeroData = _hero
	var lines: Array[String] = []
	lines.append("%s %s" % [h.hero_name, UiKit.star_text(h.star_rank)])
	lines.append("%s · %s · %s · Lv %d/%d" % [h.profession, h.archetype.capitalize(), h.hero_class.capitalize(), h.level, h.level_cap()])
	lines.append("Home: %s (#%d) · Faction: %s" % [h.home_world_name, h.home_dimension_id, h.faction_polarity])
	lines.append("STR %.0f · DEX %.0f · INT %.0f · STA %.0f" % [h.strength, h.dexterity, h.intelligence, h.stamina])
	lines.append("Loyalty %.0f · Stress %.0f · Composure %.0f · Sanity %.0f · Origin Memory %d%%" % [h.loyalty, h.stress, h.composure, h.sanity, int(round(h.origin_memory * 100.0))])
	lines.append("Station: %s · Terrace %d" % [UiKit.station_label(h.station), h.terrace])
	lines.append("Weapon: %s (maker %s, durability %d%%)" % [h.equipped_weapon, h.weapon_maker, int(round(h.equipped_weapon_durability))])
	lines.append("Injuries: %s" % (", ".join(h.persistent_injuries) if not h.persistent_injuries.is_empty() else "none"))
	lines.append("Skills: %s" % (", ".join(get_skill_names()) if not get_skill_names().is_empty() else "none"))
	lines.append("Engraving: %s" % _engraving_summary())
	lines.append("Status: %s" % ("Alive" if h.alive else "Fallen"))
	return "\n".join(lines)


func _engraving_summary() -> String:
	if _hero == null:
		return "None"
	if _hero.awakened_engraving != "":
		return "%s (AWAKENED)" % UiKit.engraving_name(_hero.awakened_engraving)
	if _hero.dormant_engraving != "":
		return "%s (DORMANT)" % UiKit.engraving_name(_hero.dormant_engraving)
	return "None"


func _sorted_skill_ids() -> Array[String]:
	var ids: Array[String] = []
	if _hero == null:
		return ids
	for key in _hero.skill_levels.keys():
		if int(_hero.skill_levels[key]) > 0:
			ids.append(str(key))
	ids.sort()
	return ids


# --- Build ------------------------------------------------------------------

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.add_theme_stylebox_override("panel", UiKit.stylebox(Color(UiKit.ELEVATED, 0.98), Color(UiKit.CYAN, 0.45), 1, 10, 12))
	add_child(_panel)
	var root := VBoxContainer.new()
	root.name = "Root"
	root.add_theme_constant_override("separation", 6)
	_panel.add_child(root)

	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 8)
	root.add_child(header)
	_name_label = UiKit.make_label("No recruit selected", 23, UiKit.TEXT)
	_name_label.name = "HeroNameLabel"
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.clip_text = true
	header.add_child(_name_label)
	_close_button = UiKit.make_button("CLOSE", UiKit.MUTED, Vector2(92.0, 48.0), 14)
	_close_button.name = "DossierCloseButton"
	_close_button.pressed.connect(close_panel)
	header.add_child(_close_button)
	_subtitle_label = UiKit.make_label("", 14, UiKit.GOLD)
	_subtitle_label.name = "SubtitleLabel"
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_subtitle_label)
	root.add_child(UiKit.make_rule())

	_content_scroll = UiKit.make_scroll()
	root.add_child(_content_scroll)
	var content := VBoxContainer.new()
	content.name = "Content"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	_content_scroll.add_child(content)

	# Identity + station.
	var identity: VBoxContainer = _dossier_card("IDENTITY", UiKit.CYAN)
	content.add_child(_dossier_card_panel(identity))
	_origin_label = UiKit.make_label("", 14, UiKit.TEXT, true)
	_origin_label.name = "OriginLabel"
	identity.add_child(_origin_label)
	_post_label = UiKit.make_label("", 14, UiKit.EMERALD, true)
	_post_label.name = "PostLabel"
	identity.add_child(_post_label)

	# Attributes.
	var stats_box := HBoxContainer.new()
	stats_box.name = "StatsRow"
	stats_box.add_theme_constant_override("separation", 6)
	content.add_child(stats_box)
	for spec in [["strength", "STR", UiKit.CRIMSON], ["dexterity", "DEX", UiKit.EMERALD], ["intelligence", "INT", UiKit.CYAN], ["stamina", "STA", UiKit.GOLD]]:
		var cell: VBoxContainer = _dossier_card("", spec[2])
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		stats_box.add_child(_dossier_card_panel(cell))
		var key_label: Label = UiKit.make_label(str(spec[1]), 12, UiKit.MUTED)
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(key_label)
		var value_label: Label = UiKit.make_label("0", 22, spec[2])
		value_label.name = "Stat_%s" % str(spec[0])
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(value_label)
		_stat_labels[str(spec[0])] = value_label

	# Psychology telemetry.
	var psych: VBoxContainer = _dossier_card("PSYCHOLOGICAL TELEMETRY", UiKit.VIOLET)
	content.add_child(_dossier_card_panel(psych))
	for spec in [["loyalty", "Loyalty", UiKit.EMERALD, 100.0], ["stress", "Stress", UiKit.CRIMSON, 100.0], ["composure", "Composure", UiKit.CYAN, 100.0], ["sanity", "Sanity", UiKit.VIOLET, 100.0], ["origin_memory", "Origin Memory", UiKit.GOLD, 1.0]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		psych.add_child(row)
		var name_label: Label = UiKit.make_label(str(spec[1]), 13, UiKit.MUTED)
		name_label.custom_minimum_size = Vector2(112.0, 0.0)
		row.add_child(name_label)
		var bar: ProgressBar = UiKit.make_meter(spec[2], 12.0)
		bar.name = "Bar_%s" % str(spec[0])
		if float(spec[3]) > 1.0:
			bar.max_value = float(spec[3])
		else:
			bar.max_value = 1.0
		row.add_child(bar)
		var value_label: Label = UiKit.make_label("0", 13, UiKit.TEXT)
		value_label.name = "Value_%s" % str(spec[0])
		value_label.custom_minimum_size = Vector2(48.0, 0.0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value_label)
		_psych_bars[str(spec[0])] = bar
		_psych_values[str(spec[0])] = value_label

	# Weapon + injuries.
	var gear_row := HBoxContainer.new()
	gear_row.name = "GearRow"
	gear_row.add_theme_constant_override("separation", 6)
	content.add_child(gear_row)
	var weapon: VBoxContainer = _dossier_card("EQUIPPED WEAPON", UiKit.GOLD)
	weapon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weapon.size_flags_stretch_ratio = 1.3
	gear_row.add_child(_dossier_card_panel(weapon))
	_weapon_label = UiKit.make_label("", 14, UiKit.TEXT, true)
	_weapon_label.name = "WeaponLabel"
	weapon.add_child(_weapon_label)
	var durability_row := HBoxContainer.new()
	durability_row.add_theme_constant_override("separation", 6)
	weapon.add_child(durability_row)
	durability_row.add_child(UiKit.make_label("DUR", 12, UiKit.MUTED))
	_durability_bar = UiKit.make_meter(UiKit.GOLD, 10.0)
	durability_row.add_child(_durability_bar)
	_durability_label = UiKit.make_label("100%", 13, UiKit.TEXT)
	durability_row.add_child(_durability_label)
	var injuries: VBoxContainer = _dossier_card("INJURIES", UiKit.CRIMSON)
	injuries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gear_row.add_child(_dossier_card_panel(injuries))
	_injuries_label = UiKit.make_label("None", 14, UiKit.TEXT, true)
	_injuries_label.name = "InjuriesLabel"
	injuries.add_child(_injuries_label)

	# Engraving + skills.
	var soul_row := HBoxContainer.new()
	soul_row.name = "SoulRow"
	soul_row.add_theme_constant_override("separation", 6)
	content.add_child(soul_row)
	var engraving: VBoxContainer = _dossier_card("ENGRAVING", UiKit.GOLD)
	engraving.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	soul_row.add_child(_dossier_card_panel(engraving))
	_engraving_label = UiKit.make_label("None", 14, UiKit.TEXT, true)
	_engraving_label.name = "EngravingLabel"
	engraving.add_child(_engraving_label)
	var skills: VBoxContainer = _dossier_card("SKILLS", UiKit.CYAN)
	skills.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skills.size_flags_stretch_ratio = 1.2
	soul_row.add_child(_dossier_card_panel(skills))
	_skills_label = UiKit.make_label("None", 14, UiKit.TEXT, true)
	_skills_label.name = "SkillsLabel"
	skills.add_child(_skills_label)

	# Traits + bio.
	var lore: VBoxContainer = _dossier_card("TRAITS & BACKGROUND", UiKit.VIOLET)
	content.add_child(_dossier_card_panel(lore))
	_traits_label = UiKit.make_label("", 14, UiKit.GOLD, true)
	_traits_label.name = "TraitsLabel"
	lore.add_child(_traits_label)
	_bio_label = UiKit.make_label("", 14, UiKit.MUTED, true)
	_bio_label.name = "BioLabel"
	lore.add_child(_bio_label)

	# Footer commands.
	root.add_child(UiKit.make_rule())
	_feedback_label = UiKit.make_label("", 13, UiKit.MUTED, true)
	_feedback_label.name = "FeedbackLabel"
	_feedback_label.custom_minimum_size = Vector2(0.0, 18.0)
	root.add_child(_feedback_label)
	var station_title: Label = UiKit.make_label("ASSIGN STATION", 12, UiKit.MUTED)
	root.add_child(station_title)
	var station_grid := GridContainer.new()
	station_grid.name = "StationGrid"
	station_grid.columns = 4
	station_grid.add_theme_constant_override("h_separation", 6)
	station_grid.add_theme_constant_override("v_separation", 6)
	root.add_child(station_grid)
	for station in STATION_ORDER:
		var button: Button = UiKit.make_button(UiKit.station_label(station).to_upper(), STATION_TONES.get(station, UiKit.CYAN), Vector2(102.0, 48.0), 13)
		button.name = "Station_%s" % station
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_assign_station.bind(station))
		station_grid.add_child(button)
		_station_buttons[station] = button
	# Eighth cell: a spacer label hint.
	var hint: Label = UiKit.make_label("Station orders apply at the next shift.", 12, UiKit.MUTED, true)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	station_grid.add_child(hint)

	var terrace_row := HBoxContainer.new()
	terrace_row.name = "TerraceRow"
	terrace_row.add_theme_constant_override("separation", 6)
	root.add_child(terrace_row)
	var terrace_title: Label = UiKit.make_label("TERRACE", 12, UiKit.MUTED)
	terrace_title.custom_minimum_size = Vector2(62.0, 0.0)
	terrace_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	terrace_row.add_child(terrace_title)
	for t in [1, 2, 3]:
		var names: Array[String] = ["1 · LOWER", "2 · MIDDLE", "3 · HIGH"]
		var t_button: Button = UiKit.make_button(names[t - 1], UiKit.EMERALD, Vector2(118.0, 48.0), 13)
		t_button.name = "Terrace_%d" % t
		t_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t_button.pressed.connect(_on_set_terrace.bind(t))
		terrace_row.add_child(t_button)
		_terrace_buttons[t] = t_button

	var care_row := HBoxContainer.new()
	care_row.name = "CareRow"
	care_row.add_theme_constant_override("separation", 6)
	root.add_child(care_row)
	_gift_button = UiKit.make_button("GIFT · RATION CASK (200G)", UiKit.GOLD, Vector2(150.0, 48.0), 13)
	_gift_button.name = "GiftButton"
	_gift_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gift_button.pressed.connect(_on_gift)
	care_row.add_child(_gift_button)
	_heal_button = UiKit.make_button("TREAT INJURY (40G)", UiKit.EMERALD, Vector2(150.0, 48.0), 13)
	_heal_button.name = "HealButton"
	_heal_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heal_button.pressed.connect(_on_heal)
	care_row.add_child(_heal_button)
	_promote_button = UiKit.make_button("PROMOTION CHAMBER", UiKit.CRIMSON, Vector2(200.0, 52.0), 16)
	_promote_button.name = "PromotionButton"
	_promote_button.pressed.connect(_on_promote)
	root.add_child(_promote_button)


func _dossier_card(title_text: String, accent: Color) -> VBoxContainer:
	var panel: PanelContainer = UiKit.make_panel(Color(UiKit.OBSIDIAN, 0.82), accent if accent != UiKit.HAIRLINE else UiKit.HAIRLINE, 1, 7, 8)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	panel.add_child(box)
	if title_text != "":
		box.add_child(UiKit.make_label(title_text, 12, accent.lightened(0.25)))
	return box


func _dossier_card_panel(card_body: VBoxContainer) -> PanelContainer:
	return card_body.get_parent() as PanelContainer


# --- Refresh ----------------------------------------------------------------

func refresh() -> void:
	if not _built:
		return
	if controller == null:
		controller = GameState.get_controller()
	_update_values()


func _update_values() -> void:
	if not _built:
		return
	var alive: bool = _hero != null and _hero.alive
	if _hero == null:
		_name_label.text = "No recruit selected"
		_subtitle_label.text = "Tap a recruit in the citadel or the roster strip."
		_origin_label.text = ""
		_post_label.text = ""
		return
	var h: HeroData = _hero
	_name_label.text = h.hero_name
	_name_label.add_theme_color_override("font_color", UiKit.GOLD if h.is_anomaly else UiKit.TEXT)
	var status_suffix: String = "" if h.alive else "   ·   FALLEN"
	_subtitle_label.text = "%s  ·  %s  ·  %s  ·  %s  ·  Lv %d / %d cap%s" % [
		UiKit.star_text(h.star_rank), h.profession, h.archetype.capitalize(), h.hero_class.capitalize(), h.level, h.level_cap(), status_suffix
	]
	_subtitle_label.add_theme_color_override("font_color", UiKit.GOLD if h.alive else UiKit.CRIMSON)
	var anomaly: String = "   ·   SELF-AWARE ANOMALY" if h.is_anomaly else ""
	_origin_label.text = "Homeworld: %s  (Dimension #%d)  ·  Faction: %s%s%s" % [
		h.home_world_name, h.home_dimension_id, h.faction_polarity, anomaly,
		("\nEpithet: " + h.epithet) if h.epithet != "" else ""
	]
	_post_label.text = "Station: %s  ·  Terrace %d (%s)  ·  Growth ceiling %d★  ·  XP %d / %d" % [
		UiKit.station_label(h.station), h.terrace, _terrace_name(h.terrace), h.growth_ceiling, h.experience, h.xp_to_next()
	]
	(_stat_labels["strength"] as Label).text = "%.0f" % h.strength
	(_stat_labels["dexterity"] as Label).text = "%.0f" % h.dexterity
	(_stat_labels["intelligence"] as Label).text = "%.0f" % h.intelligence
	(_stat_labels["stamina"] as Label).text = "%.0f" % h.stamina
	_set_psych("loyalty", h.loyalty, 100.0, UiKit.tone_for_loyalty(h.loyalty), "%d")
	_set_psych("stress", h.stress, 100.0, UiKit.tone_for_stress(h.stress), "%d")
	_set_psych("composure", h.composure, 100.0, UiKit.CYAN, "%d")
	_set_psych("sanity", h.sanity, 100.0, UiKit.VIOLET, "%d")
	_set_psych("origin_memory", h.origin_memory, 1.0, UiKit.GOLD, "%d%%")
	_injuries_label.text = ("\n".join(h.persistent_injuries) if not h.persistent_injuries.is_empty() else "None — fit for duty.") + ("\nHP penalty −%.0f per injury" % h.injury_hp_penalty() if not h.persistent_injuries.is_empty() else "")
	_injuries_label.add_theme_color_override("font_color", UiKit.CRIMSON if not h.persistent_injuries.is_empty() else UiKit.MUTED)
	_weapon_label.text = "%s\nMaker: %s%s" % [
		h.equipped_weapon, h.weapon_maker, ("   ·   Forge bonus +%.0f%%" % (h.weapon_forge_bonus * 100.0)) if h.weapon_forge_bonus > 0.0 else ""
	]
	_durability_bar.value = clampf(h.equipped_weapon_durability, 0.0, 100.0)
	_durability_label.text = "%d%%%s" % [int(round(h.equipped_weapon_durability)), " BROKEN" if h.is_weapon_broken() else ""]
	UiKit.set_meter_tone(_durability_bar, UiKit.CRIMSON if h.is_weapon_broken() else UiKit.tone_for_hp(h.equipped_weapon_durability / 100.0))
	var skill_lines: Array[String] = []
	for skill_id in _sorted_skill_ids():
		skill_lines.append("%s  ·  Lv %d" % [UiKit.skill_name(skill_id), h.get_skill_level(skill_id)])
	_skills_label.text = "\n".join(skill_lines) if not skill_lines.is_empty() else "No skills recorded yet."
	var engraving_color: Color = UiKit.GOLD if h.awakened_engraving != "" else UiKit.MUTED
	_engraving_label.text = _engraving_summary() + ("\nAwakened engravings glow on the sprite and bend combat odds." if h.awakened_engraving != "" else "\nDormant — awakens near death in the tower or through promotion.")
	_engraving_label.add_theme_color_override("font_color", engraving_color)
	_traits_label.text = "Traits: %s%s%s" % [
		", ".join(h.personality_traits) if not h.personality_traits.is_empty() else "None",
		("   ·   Bonded with: %s" % h.bonded_with) if h.bonded_with != "" else "",
		("   ·   Sworn enemy: %s" % h.sworn_enemy) if h.sworn_enemy != "" else "",
	]
	_bio_label.text = h.bio
	# Quick-command eligibility + selection highlights.
	for station in STATION_ORDER:
		var s_button: Button = _station_buttons[station]
		UiKit.restyle_button(s_button, STATION_TONES.get(station, UiKit.CYAN), h.station == station and alive)
		s_button.disabled = not alive or controller == null or not controller.has_method("assign_hero_to_station")
	for t in _terrace_buttons.keys():
		var t_button: Button = _terrace_buttons[t]
		UiKit.restyle_button(t_button, UiKit.EMERALD, h.terrace == int(t) and alive)
		t_button.disabled = not alive or controller == null or not controller.has_method("set_hero_terrace")
	var can_promote: bool = alive and controller != null and controller.has_method("start_promotion")
	if can_promote:
		var verdict: Dictionary = _promotion_verdict(h)
		can_promote = bool(verdict.get("ok", false))
		_promote_button.text = "PROMOTION CHAMBER" if can_promote else "PROMOTION — %s" % str(verdict.get("reason", "locked")).to_upper()
	_promote_button.disabled = not can_promote
	UiKit.restyle_button(_promote_button, UiKit.CRIMSON, can_promote)
	_gift_button.disabled = not alive or controller == null or not controller.has_method("gift_hero")
	_heal_button.disabled = not alive or controller == null or not controller.has_method("heal_hero")
	_close_button.disabled = false


func _promotion_verdict(hero: HeroData) -> Dictionary:
	if controller != null and controller.trial != null and controller.trial.has_method("can_attempt"):
		var res: Variant = controller.trial.can_attempt(controller.citadel, hero.hero_id)
		if res is Dictionary:
			return res
	if hero.star_rank >= 6:
		return {"ok": false, "reason": "max star"}
	var cap: int = HeroData.level_cap_for_star(hero.star_rank)
	if hero.level < cap:
		return {"ok": false, "reason": "needs Lv %d" % cap}
	var stones: int = int(controller.citadel.attribute_stones) if controller != null and controller.citadel != null else 0
	if stones < hero.star_rank:
		return {"ok": false, "reason": "needs %d stones" % hero.star_rank}
	return {"ok": true, "reason": ""}


func _set_psych(key: String, value: float, max_value: float, tone: Color, fmt: String) -> void:
	var bar: ProgressBar = _psych_bars[key]
	bar.max_value = max_value
	bar.value = clampf(value, 0.0, max_value)
	UiKit.set_meter_tone(bar, tone)
	var label: Label = _psych_values[key]
	label.text = fmt % (int(round(value * 100.0)) if fmt.contains("%%") else int(round(value)))
	label.add_theme_color_override("font_color", tone.lightened(0.2))


func _terrace_name(terrace: int) -> String:
	match terrace:
		1:
			return "Lower Courtyard"
		2:
			return "Middle Terrace"
		3:
			return "High Keep"
		_:
			return "Apex Spire"


# --- Commands ---------------------------------------------------------------

func _report(result: Dictionary, success_text: String) -> void:
	if bool(result.get("ok", false)):
		_feedback_label.text = success_text
		_feedback_label.add_theme_color_override("font_color", UiKit.EMERALD)
	else:
		_feedback_label.text = "Refused: %s" % str(result.get("reason", "not possible right now."))
		_feedback_label.add_theme_color_override("font_color", UiKit.CRIMSON)


func _on_assign_station(station: String) -> void:
	if _hero == null or controller == null or not controller.has_method("assign_hero_to_station"):
		return
	var result: Dictionary = controller.assign_hero_to_station(_hero.hero_id, station)
	_report(result, "%s assigned to %s." % [_hero.hero_name, UiKit.station_label(station)])
	_update_values()


func _on_set_terrace(terrace: int) -> void:
	if _hero == null or controller == null or not controller.has_method("set_hero_terrace"):
		return
	var result: Dictionary = controller.set_hero_terrace(_hero.hero_id, terrace)
	_report(result, "%s moved to %s (Terrace %d)." % [_hero.hero_name, _terrace_name(terrace), terrace])
	_update_values()


func _on_gift() -> void:
	if _hero == null or controller == null or not controller.has_method("gift_hero"):
		return
	var result: Dictionary = controller.gift_hero(_hero.hero_id, "ration_cask")
	_report(result, "%s accepts the ration cask — loyalty rises, stress eases." % _hero.hero_name)
	_update_values()


func _on_heal() -> void:
	if _hero == null or controller == null or not controller.has_method("heal_hero"):
		return
	var result: Dictionary = controller.heal_hero(_hero.hero_id)
	_report(result, "%s treated in the infirmary." % _hero.hero_name)
	_update_values()


func _on_promote() -> void:
	if _hero == null or controller == null or not controller.has_method("start_promotion"):
		return
	var hero_id: String = _hero.hero_id
	var result: Dictionary = controller.start_promotion(hero_id)
	if bool(result.get("ok", false)):
		_feedback_label.text = "The blast doors seal behind %s." % _hero.hero_name
		_feedback_label.add_theme_color_override("font_color", UiKit.CRIMSON)
		promotion_requested.emit(hero_id)
	else:
		_report(result, "")
	_update_values()
