class_name WorkshopOverlay
extends MoebiusOverlay
## Citadel Workshop (Craft button): Composition Altar stone fusion, Smithy heat-zone
## forging minigame (tap the golden sweet spot at 0.72) and Infirmary care / gifts.

const SWEET_SPOT: float = 0.72
const FORGE_COST: int = 200
const FUSE_GOLD_COST: int = 300
const HEAL_COST: int = 40

var _selected_hero_id: String = ""
var _roster_signature: String = ""
var _hero_list: HBoxContainer = null
var _hero_buttons: Dictionary = {}
var _altar_label: Label = null
var _altar_result: Label = null
var _fuse_button: Button = null
var _forge_status: Label = null
var _heat_bar: ProgressBar = null
var _heat_label: Label = null
var _forge_info: Label = null
var _forge_result: Label = null
var _start_button: Button = null
var _strike_button: Button = null
var _commit_button: Button = null
var _care_label: Label = null
var _heal_button: Button = null
var _gift_buttons: Array[Button] = []
var _forge_time: float = 0.0
var _forge_pos: float = 0.0
var _last_result: String = ""


func _frame_size() -> Vector2:
	return Vector2(1100.0, 640.0)


func _on_build(body: VBoxContainer) -> void:
	var columns := HBoxContainer.new()
	columns.name = "Columns"
	columns.add_theme_constant_override("separation", 10)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(columns)

	# --- Composition Altar ---
	var altar_card: VBoxContainer = _make_card("COMPOSITION ALTAR", UiKit.CYAN, 12)
	_card_panel_of(altar_card).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(_card_panel_of(altar_card))
	altar_card.add_child(UiKit.make_label("Fuse Lower Fire + Water + Wind stones into one Attribute Stone for promotion trials.", 14, UiKit.TEXT, true))
	_altar_label = UiKit.make_label("", 15, UiKit.CYAN, true)
	_altar_label.name = "AltarLabel"
	altar_card.add_child(_altar_label)
	_fuse_button = UiKit.make_button("FUSE STONES · 300 GOLD", UiKit.CYAN, Vector2(260.0, 56.0), 15)
	_fuse_button.name = "FuseButton"
	_fuse_button.pressed.connect(_on_fuse)
	altar_card.add_child(_fuse_button)
	_altar_result = UiKit.make_label("", 14, UiKit.MUTED, true)
	_altar_result.name = "AltarResult"
	altar_card.add_child(_altar_result)

	# --- Smithy ---
	var forge_card: VBoxContainer = _make_card("SMITHY · HEAT-ZONE FORGE", UiKit.GOLD, 12)
	_card_panel_of(forge_card).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_panel_of(forge_card).size_flags_stretch_ratio = 1.25
	columns.add_child(_card_panel_of(forge_card))
	_forge_status = UiKit.make_label("", 15, UiKit.TEXT, true)
	_forge_status.name = "ForgeStatus"
	forge_card.add_child(_forge_status)
	_heat_bar = UiKit.make_meter(UiKit.GOLD, 22.0)
	_heat_bar.name = "HeatBar"
	_heat_bar.max_value = 100.0
	forge_card.add_child(_heat_bar)
	_heat_label = UiKit.make_label("SWEET SPOT 72", 14, UiKit.GOLD)
	_heat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	forge_card.add_child(_heat_label)
	var forge_buttons := HBoxContainer.new()
	forge_buttons.add_theme_constant_override("separation", 8)
	forge_card.add_child(forge_buttons)
	_start_button = UiKit.make_button("START FORGE · 200 GOLD", UiKit.GOLD, Vector2(160.0, 52.0), 14)
	_start_button.name = "ForgeStartButton"
	_start_button.pressed.connect(_on_forge_start)
	forge_buttons.add_child(_start_button)
	_strike_button = UiKit.make_button("STRIKE", UiKit.GOLD, Vector2(110.0, 52.0), 15)
	_strike_button.name = "ForgeStrikeButton"
	_strike_button.pressed.connect(_on_forge_strike)
	forge_buttons.add_child(_strike_button)
	_commit_button = UiKit.make_button("COMMIT", UiKit.EMERALD, Vector2(110.0, 52.0), 15)
	_commit_button.name = "ForgeCommitButton"
	_commit_button.pressed.connect(_on_forge_commit)
	forge_buttons.add_child(_commit_button)
	forge_card.add_child(UiKit.make_label("Up to three taps. Accuracy = 1 − |position − 0.72| × 2. Average above 0.66 earns a Masterwork prefix.", 13, UiKit.MUTED, true))
	_forge_info = UiKit.make_label("", 14, UiKit.TEXT, true)
	_forge_info.name = "ForgeInfo"
	forge_card.add_child(_forge_info)
	_forge_result = UiKit.make_label("", 14, UiKit.EMERALD, true)
	_forge_result.name = "ForgeResult"
	forge_card.add_child(_forge_result)

	# --- Care & Gifts ---
	var care_card: VBoxContainer = _make_card("INFIRMARY & GIFTS", UiKit.EMERALD, 12)
	_card_panel_of(care_card).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(_card_panel_of(care_card))
	_care_label = UiKit.make_label("Select a recruit to treat, gift or forge for.", 15, UiKit.TEXT, true)
	_care_label.name = "CareLabel"
	care_card.add_child(_care_label)
	_heal_button = UiKit.make_button("TREAT INJURY · 40 GOLD", UiKit.EMERALD, Vector2(240.0, 52.0), 15)
	_heal_button.name = "HealButton"
	_heal_button.pressed.connect(_on_heal)
	care_card.add_child(_heal_button)
	var gift_row := HBoxContainer.new()
	gift_row.add_theme_constant_override("separation", 8)
	care_card.add_child(gift_row)
	for gift in [["ration_cask", "RATION CASK · 200G"], ["drill_oil", "DRILL OIL · 450G"], ["field_clasp", "FIELD CLASP · 80 GEMS"]]:
		var gift_button: Button = UiKit.make_button(str(gift[1]), UiKit.GOLD, Vector2(130.0, 52.0), 13)
		gift_button.name = "Gift_%s" % str(gift[0])
		gift_button.pressed.connect(_on_gift.bind(str(gift[0])))
		gift_row.add_child(gift_button)
		_gift_buttons.append(gift_button)
	care_card.add_child(UiKit.make_label("Gifts raise loyalty and ease stress. The Gifting Pavilion multiplies the loyalty gained.", 13, UiKit.MUTED, true))

	# --- Recruit selector (shared by forge, heal, gift) ---
	var selector_card: VBoxContainer = _make_card("RECRUIT", UiKit.VIOLET, 8)
	_card_panel_of(selector_card).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_card_panel_of(selector_card))
	var scroll: ScrollContainer = UiKit.make_scroll()
	scroll.custom_minimum_size = Vector2(0.0, 62.0)
	selector_card.add_child(scroll)
	_hero_list = HBoxContainer.new()
	_hero_list.name = "WorkshopHeroList"
	_hero_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_hero_list)


func _on_open() -> void:
	_roster_signature = ""
	_forge_result.text = ""
	_altar_result.text = ""
	_forge_time = 0.0
	refresh()


func _on_close() -> void:
	_roster_signature = ""


func _process(delta: float) -> void:
	if not visible:
		return
	# Heat-zone marker oscillates while the forge session is active.
	_forge_time += delta
	_forge_pos = 0.5 - 0.5 * cos(_forge_time * 2.6)
	if _heat_bar != null:
		_heat_bar.value = clampf(_forge_pos * 100.0, 0.0, 100.0)
		var accuracy: float = clampf(1.0 - absf(_forge_pos - SWEET_SPOT) * 2.0, 0.0, 1.0)
		_heat_label.text = "POSITION %d   ·   SWEET SPOT 72   ·   ACCURACY %d%%" % [int(round(_forge_pos * 100.0)), int(round(accuracy * 100.0))]
		if accuracy >= 0.9:
			_heat_label.add_theme_color_override("font_color", UiKit.EMERALD)
		elif accuracy >= 0.6:
			_heat_label.add_theme_color_override("font_color", UiKit.GOLD)
		else:
			_heat_label.add_theme_color_override("font_color", UiKit.MUTED)


func _living_roster() -> Array[HeroData]:
	var out: Array[HeroData] = []
	if controller == null or controller.citadel == null:
		return out
	for h in controller.citadel.roster:
		if h is HeroData and (h as HeroData).alive:
			out.append(h as HeroData)
	return out


func _find_hero(hero_id: String) -> HeroData:
	for h in _living_roster():
		if h.hero_id == hero_id:
			return h
	return null


func _sync_heroes(force: bool = false) -> void:
	var roster: Array[HeroData] = _living_roster()
	var parts: Array[String] = []
	for h in roster:
		parts.append("%s:%s:%s" % [h.hero_id, ",".join(h.persistent_injuries), h.equipped_weapon])
	var signature: String = "|".join(parts)
	if not force and signature == _roster_signature:
		return
	_roster_signature = signature
	if _find_hero(_selected_hero_id) == null:
		_selected_hero_id = roster[0].hero_id if not roster.is_empty() else ""
	_clear_children(_hero_list)
	_hero_buttons.clear()
	if roster.is_empty():
		_hero_list.add_child(UiKit.make_label("No living recruits.", 15, UiKit.MUTED))
		return
	for h in roster:
		var selected: bool = h.hero_id == _selected_hero_id
		var button: Button = UiKit.make_button("%s%s %s" % ["ON · " if selected else "", h.hero_name, UiKit.star_text(h.star_rank)], UiKit.VIOLET, Vector2(150.0, 50.0), 14)
		button.name = "Hero_%s" % h.hero_id
		UiKit.restyle_button(button, UiKit.VIOLET, selected)
		button.pressed.connect(_on_pick_hero.bind(h.hero_id))
		_hero_list.add_child(button)
		_hero_buttons[h.hero_id] = button


func _on_pick_hero(hero_id: String) -> void:
	_selected_hero_id = hero_id
	_forge_result.text = ""
	_roster_signature = ""
	refresh()


func _forge_active() -> bool:
	return controller != null and controller.has_method("get_forge_active") and bool(controller.get_forge_active())


func _on_fuse() -> void:
	if controller == null:
		return
	var result: Dictionary = controller.fuse_stones()
	var chance: int = int(round(float(result.get("chance", 0.0)) * 100.0))
	if bool(result.get("success", false)):
		_altar_result.text = "SUCCESS (%d%% chance) — one Attribute Stone condenses on the altar." % chance
		_altar_result.add_theme_color_override("font_color", UiKit.EMERALD)
	elif chance > 0:
		_altar_result.text = "FAILED (%d%% chance) — the stones shatter. %s" % [chance, str(result.get("reason", ""))]
		_altar_result.add_theme_color_override("font_color", UiKit.CRIMSON)
	else:
		_altar_result.text = "Refused: %s" % str(result.get("reason", "the altar is not ready."))
		_altar_result.add_theme_color_override("font_color", UiKit.CRIMSON)
	refresh()


func _on_forge_start() -> void:
	if controller == null or _selected_hero_id == "":
		return
	_forge_result.text = ""
	var result: Dictionary = controller.start_forge(_selected_hero_id)
	if not bool(result.get("ok", false)):
		_forge_result.text = "Refused: %s" % str(result.get("reason", "the smithy cannot take the order."))
		_forge_result.add_theme_color_override("font_color", UiKit.CRIMSON)
	_forge_time = 0.0
	refresh()


func _on_forge_strike() -> void:
	if controller == null or not _forge_active():
		return
	var result: Dictionary = controller.forge_strike(_forge_pos)
	if bool(result.get("ok", false)):
		var strikes: Array = result.get("strikes", []) if result.get("strikes", []) is Array else []
		var avg: float = 0.0
		for s in strikes:
			avg += float(s)
		avg = avg / float(maxi(strikes.size(), 1))
		_forge_result.text = "Strike %d / 3 — accuracy %d%% · session quality %d%%" % [strikes.size(), int(round(float(result.get("accuracy", 0.0)) * 100.0)), int(round(avg * 100.0))]
		_forge_result.add_theme_color_override("font_color", UiKit.GOLD)
	refresh()


func _on_forge_commit() -> void:
	if controller == null:
		return
	var result: Dictionary = controller.forge_commit()
	if bool(result.get("ok", false)):
		_forge_result.text = "%s forged for %s (quality %d%%). Durability restored to 100." % [
			str(result.get("weapon", "Weapon")), str(result.get("hero_name", "the recruit")), int(round(float(result.get("quality", 0.0)) * 100.0))
		]
		_forge_result.add_theme_color_override("font_color", UiKit.EMERALD)
	else:
		_forge_result.text = "Refused: %s" % str(result.get("reason", "nothing to commit."))
		_forge_result.add_theme_color_override("font_color", UiKit.CRIMSON)
	_roster_signature = ""
	refresh()


func _on_heal() -> void:
	if controller == null or _selected_hero_id == "":
		return
	var result: Dictionary = controller.heal_hero(_selected_hero_id)
	if bool(result.get("ok", false)):
		_forge_result.text = "%s treated in the infirmary." % _hero_label(_selected_hero_id)
		_forge_result.add_theme_color_override("font_color", UiKit.EMERALD)
	else:
		_forge_result.text = "Refused: %s" % str(result.get("reason", "no treatment available."))
		_forge_result.add_theme_color_override("font_color", UiKit.CRIMSON)
	_roster_signature = ""
	refresh()


func _on_gift(gift_id: String) -> void:
	if controller == null or _selected_hero_id == "":
		return
	var result: Dictionary = controller.gift_hero(_selected_hero_id, gift_id)
	if bool(result.get("ok", false)):
		_forge_result.text = "%s accepted the %s." % [_hero_label(_selected_hero_id), gift_id.replace("_", " ")]
		_forge_result.add_theme_color_override("font_color", UiKit.GOLD)
	else:
		_forge_result.text = "Refused: %s" % str(result.get("reason", "the gift is declined."))
		_forge_result.add_theme_color_override("font_color", UiKit.CRIMSON)
	_roster_signature = ""
	refresh()


func _hero_label(hero_id: String) -> String:
	var hero: HeroData = _find_hero(hero_id)
	return hero.hero_name if hero != null else "The recruit"


func refresh() -> void:
	if not _built:
		return
	if controller == null:
		controller = GameState.get_controller()
	_sync_heroes(false)
	if controller == null or controller.citadel == null:
		_altar_label.text = "No master linked."
		_fuse_button.disabled = true
		_start_button.disabled = true
		_strike_button.disabled = true
		_commit_button.disabled = true
		_heal_button.disabled = true
		for gb in _gift_buttons:
			gb.disabled = true
		_forge_status.text = "Start a new game to open the citadel workshop."
		_forge_info.text = ""
		_care_label.text = "No master linked."
		return
	var cit: Variant = controller.citadel
	var mats: Dictionary = cit.materials if cit.materials is Dictionary else {}
	var fire: int = int(mats.get("lower_fire_stone", 0))
	var water: int = int(mats.get("lower_water_stone", 0))
	var wind: int = int(mats.get("lower_wind_stone", 0))
	var altar_level: int = int(cit.facility_level("composition_altar")) if cit.has_method("facility_level") else 0
	var best_int: float = 0.0
	for h in _living_roster():
		best_int = maxf(best_int, h.intelligence)
	var chance: float = clampf(0.87 + 0.01 * float(altar_level - 1) + 0.005 * maxf(0.0, best_int - 20.0), 0.0, 0.99) if altar_level > 0 else 0.0
	_altar_label.text = "Lower Fire ×%d   ·   Water ×%d   ·   Wind ×%d   ·   Attribute Stones %d\nAltar Lv %d   ·   Success chance %d%%%s" % [
		fire, water, wind, int(cit.attribute_stones), altar_level, int(round(chance * 100.0)),
		"" if altar_level > 0 else "\nComposition Altar is unbuilt — upgrade it from the citadel."
	]
	_fuse_button.disabled = altar_level <= 0 or fire < 1 or water < 1 or wind < 1 or int(cit.gold) < FUSE_GOLD_COST

	var selected: HeroData = _find_hero(_selected_hero_id)
	var smithy_level: int = int(cit.facility_level("smithy")) if cit.has_method("facility_level") else 0
	var active: bool = _forge_active()
	_start_button.visible = not active
	_start_button.disabled = selected == null or smithy_level <= 0 or int(cit.gold) < FORGE_COST
	_strike_button.disabled = not active
	_commit_button.disabled = not active
	if active:
		_forge_status.text = "FORGING FOR %s — %s" % [selected.hero_name if selected != null else "?", selected.equipped_weapon if selected != null else "weapon"]
		var strikes: Array = []
		if controller.forge != null:
			var raw_strikes: Variant = controller.forge.strikes
			if raw_strikes is Array:
				strikes = raw_strikes
		var pips: Array[String] = []
		for i in range(3):
			if i < strikes.size():
				pips.append("%d%%" % int(round(clampf(1.0 - absf(float(strikes[i]) - SWEET_SPOT) * 2.0, 0.0, 1.0) * 100.0)))
			else:
				pips.append("—")
		_forge_info.text = "Strikes: %s%s" % [" · ".join(pips), "   ·   All three strikes spent — commit the blade." if strikes.size() >= 3 else ""]
	else:
		_forge_status.text = "Smithy Lv %d   ·   Gold %s   ·   Selected: %s" % [
			smithy_level, UiKit.fmt_int(int(cit.gold)), selected.hero_name if selected != null else "none"
		]
		_forge_info.text = ("Next weapon: %s (durability %d%%, maker %s)" % [selected.equipped_weapon, int(round(selected.equipped_weapon_durability)), selected.weapon_maker]) if selected != null else ""
		if smithy_level <= 0:
			_forge_info.text += "\nSmithy is unbuilt — upgrade it from the citadel first."

	if selected != null:
		_care_label.text = "%s  %s\nLoyalty %.0f · Stress %.0f · Injuries: %s" % [
			selected.hero_name, UiKit.star_text(selected.star_rank), selected.loyalty, selected.stress,
			", ".join(selected.persistent_injuries) if not selected.persistent_injuries.is_empty() else "none"
		]
		_heal_button.disabled = selected.persistent_injuries.is_empty() or int(cit.gold) < HEAL_COST
		for gb in _gift_buttons:
			gb.disabled = false
	else:
		_care_label.text = "No living recruit selected."
		_heal_button.disabled = true
		for gb in _gift_buttons:
			gb.disabled = true
