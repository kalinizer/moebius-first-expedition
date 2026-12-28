class_name SummonOverlay
extends MoebiusOverlay
## Summoning Plaza: Normal Banner (1,000 gold) and Advanced Banner (500 gems).
## Every pull is delegated to GameController.pull(banner); no cloning in the UI.

const NORMAL_GOLD: int = 1000
const ADVANCED_GEMS: int = 500
const FALLBACK_RATES: Array[float] = [0.84, 0.149, 0.01, 0.001]

var _balance_label: Label = null
var _normal_rates_label: Label = null
var _advanced_rates_label: Label = null
var _normal_button: Button = null
var _advanced_button: Button = null
var _result_title: Label = null
var _result_body: Label = null
var _result_bio: Label = null
var _result_meta: Label = null
var _last_banner: String = ""
var _last_hero: HeroData = null


func _frame_size() -> Vector2:
	return Vector2(1040.0, 630.0)


func _on_build(body: VBoxContainer) -> void:
	_balance_label = UiKit.make_label("", 15, UiKit.MUTED)
	balance_label_setup(body)
	var banners := HBoxContainer.new()
	banners.name = "Banners"
	banners.add_theme_constant_override("separation", 12)
	banners.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(banners)

	var normal_card: VBoxContainer = _make_card("NORMAL BANNER", UiKit.CYAN, 14)
	_card_panel_of(normal_card).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	banners.add_child(_card_panel_of(normal_card))
	normal_card.add_child(UiKit.make_label("1,000 GOLD", 30, UiKit.GOLD))
	normal_card.add_child(UiKit.make_label("Rookies, artisans and the occasional hidden prodigy. Recruits materialise on the Summoning Plaza rune ring as unique living people.", 14, UiKit.TEXT, true))
	_normal_rates_label = UiKit.make_label("", 14, UiKit.CYAN)
	normal_card.add_child(_normal_rates_label)
	normal_card.add_child(UiKit.make_label("Zero clones · one free emergency levy if the roster falls below three.", 13, UiKit.MUTED, true))
	_normal_button = UiKit.make_button("NORMAL SUMMON · 1,000 GOLD", UiKit.CYAN, Vector2(240.0, 56.0), 16)
	_normal_button.name = "NormalPullButton"
	_normal_button.pressed.connect(_on_pull.bind("normal"))
	normal_card.add_child(_normal_button)

	var advanced_card: VBoxContainer = _make_card("ADVANCED BANNER", UiKit.GOLD, 14)
	_card_panel_of(advanced_card).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	banners.add_child(_card_panel_of(advanced_card))
	advanced_card.add_child(UiKit.make_label("500 GEMS", 30, UiKit.GOLD))
	advanced_card.add_child(UiKit.make_label("Higher star floors for veterans and future vanguard officers. Costs Gems, never gold.", 14, UiKit.TEXT, true))
	_advanced_rates_label = UiKit.make_label("", 14, UiKit.CYAN)
	advanced_card.add_child(_advanced_rates_label)
	advanced_card.add_child(UiKit.make_label("Gems come from tower milestones and Memorial duties.", 13, UiKit.MUTED, true))
	_advanced_button = UiKit.make_button("ADVANCED SUMMON · 500 GEMS", UiKit.GOLD, Vector2(240.0, 56.0), 16)
	_advanced_button.name = "AdvancedPullButton"
	_advanced_button.pressed.connect(_on_pull.bind("advanced"))
	advanced_card.add_child(_advanced_button)

	var result_card: VBoxContainer = _make_card("IDENTIFICATION CARD", UiKit.EMERALD, 14)
	result_card.name = "ResultCard"
	_card_panel_of(result_card).size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_card_panel_of(result_card))
	_result_title = UiKit.make_label("No recruit has stepped through the portal yet.", 20, UiKit.TEXT)
	result_card.add_child(_result_title)
	_result_meta = UiKit.make_label("", 15, UiKit.CYAN)
	result_card.add_child(_result_meta)
	_result_body = UiKit.make_label("", 15, UiKit.TEXT, true)
	result_card.add_child(_result_body)
	_result_bio = UiKit.make_label("", 14, UiKit.MUTED, true)
	result_card.add_child(_result_bio)


func balance_label_setup(parent: VBoxContainer) -> void:
	_balance_label.name = "BalanceLabel"
	parent.add_child(_balance_label)


func _on_open() -> void:
	if controller == null:
		controller = GameState.get_controller()
	_last_banner = ""
	_last_hero = null


func _on_pull(banner: String) -> void:
	if controller == null:
		_show_message("No master linked.", "Start a new game first.", UiKit.CRIMSON)
		return
	var result: Dictionary = controller.pull(banner)
	_last_banner = banner
	if bool(result.get("ok", false)) and result.get("hero") != null:
		var hero: HeroData = result.get("hero")
		_last_hero = hero
		_show_hero(hero)
	else:
		_last_hero = null
		_show_message("Summon failed", str(result.get("reason", "The portal stays dark.")), UiKit.CRIMSON)
	refresh()


func _show_message(title_text: String, body_text: String, tone: Color) -> void:
	_result_title.text = title_text
	_result_title.add_theme_color_override("font_color", tone)
	_result_meta.text = ""
	_result_body.text = body_text
	_result_bio.text = ""


func _show_hero(hero: HeroData) -> void:
	_result_title.text = "%s  %s" % [hero.hero_name, UiKit.star_text(hero.star_rank)]
	_result_title.add_theme_color_override("font_color", UiKit.GOLD)
	_result_meta.text = "%s · %s · %s  |  %s  |  World #%d (%s %s)" % [
		hero.profession,
		hero.archetype.capitalize(),
		hero.hero_class.capitalize(),
		UiKit.station_label(hero.station),
		hero.home_dimension_id,
		hero.home_world_name,
		"· Anomaly" if hero.is_anomaly else "",
	]
	_result_body.text = "Kit: %s (maker: %s)  ·  Lv %d/%d  ·  Growth ceiling %d★\nTraits: %s%s" % [
		hero.equipped_weapon,
		hero.weapon_maker,
		hero.level,
		hero.level_cap(),
		hero.growth_ceiling,
		", ".join(hero.personality_traits) if not hero.personality_traits.is_empty() else "None",
		("\nEpithet: " + hero.epithet) if hero.epithet != "" else "",
	]
	_result_bio.text = hero.bio


func refresh() -> void:
	if not _built:
		return
	if controller == null:
		controller = GameState.get_controller()
	if controller == null or controller.citadel == null:
		_balance_label.text = "No master linked — start a new game to open the Summoning Plaza."
		_normal_rates_label.text = _format_rates("normal")
		_advanced_rates_label.text = _format_rates("advanced")
		_normal_button.disabled = true
		_advanced_button.disabled = true
		return
	var cit: Variant = controller.citadel
	var living: int = int(cit.living_count()) if cit.has_method("living_count") else cit.roster.size()
	var cap: int = int(cit.housing_cap())
	_balance_label.text = "Gold %s   ·   Gems %s   ·   Housing %d/%d   ·   Difficulty %s" % [
		UiKit.fmt_int(int(cit.gold)), UiKit.fmt_int(int(cit.gems)), living, cap, str(cit.difficulty)
	]
	_normal_rates_label.text = _format_rates("normal")
	_advanced_rates_label.text = _format_rates("advanced")
	var housing_full: bool = living >= cap
	_normal_button.disabled = int(cit.gold) < NORMAL_GOLD or housing_full
	_advanced_button.disabled = int(cit.gems) < ADVANCED_GEMS or housing_full
	if housing_full:
		_balance_label.text += "   ·   BARRACKS FULL"


func _rates_for(banner: String) -> Array[float]:
	var rates: Array[float] = FALLBACK_RATES.duplicate()
	if controller != null and controller.summoner != null and controller.summoner.has_method("get_rates"):
		var raw: Variant = controller.summoner.get_rates(banner)
		if raw is Array and (raw as Array).size() >= 4:
			rates = []
			for v in raw:
				rates.append(float(v))
	return rates


func _format_rates(banner: String) -> String:
	var rates: Array[float] = _rates_for(banner)
	var parts: Array[String] = []
	for i in range(mini(rates.size(), 4)):
		parts.append("%d★ %.1f%%" % [i + 1, rates[i] * 100.0])
	return "   ".join(parts)
