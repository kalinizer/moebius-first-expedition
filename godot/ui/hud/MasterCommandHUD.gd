extends CanvasLayer
## The diegetic "Moebius Client" HUD (GDD Part VI.4 / Part XVII). One CanvasLayer that
## hosts the citadel telemetry bar, thumb cluster, roster strip, live combat HUD, boot
## panel and every overlay. All simulation actions are delegated to GameController via
## GameState.get_controller(); nothing here mutates simulation state directly.

const HUD_LAYER: int = 20
const COMBAT_RALLY_COST: float = 40.0
const COMBAT_EVAC_COST: float = 80.0
const REFRESH_INTERVAL: float = 0.1
const POLL_INTERVAL: float = 0.25
const DIFFICULTY_CYCLE: Array[String] = ["Standard", "Hardcore", "Unmeasurable"]
const OVERLAY_ALIASES: Dictionary = {
	"summon": "summon", "summonoverlay": "summon", "summoning": "summon", "summoningplaza": "summon",
	"synthesis": "synthesis", "synthesisoverlay": "synthesis", "synthesischamber": "synthesis",
	"tower": "tower", "toweroverlay": "tower", "towerpanel": "tower", "towerexpedition": "tower",
	"memorial": "memorial", "memorialoverlay": "memorial", "archive": "memorial", "memorialarchive": "memorial",
	"promotion": "promotion", "promotionoverlay": "promotion", "promotionchamber": "promotion",
	"debrief": "debrief", "debriefoverlay": "debrief", "postraidebrief": "debrief", "postraidebriefpanel": "debrief",
	"workshop": "workshop", "workshopoverlay": "workshop", "forge": "workshop", "forgeoverlay": "workshop", "craft": "workshop",
	"iselle": "iselle", "iselleoverlay": "iselle", "guide": "iselle",
	"dossier": "dossier", "herodossier": "dossier", "herodossierpanel": "dossier", "roster": "dossier",
}
const OVERLAY_NODE_NAMES: Dictionary = {
	"summon": "SummonOverlay",
	"synthesis": "SynthesisOverlay",
	"tower": "TowerOverlay",
	"memorial": "MemorialOverlay",
	"promotion": "PromotionOverlay",
	"debrief": "DebriefOverlay",
	"workshop": "WorkshopOverlay",
	"iselle": "IselleOverlay",
}

var controller: Variant = null
var _built: bool = false
var _root: Control = null
var _citadel_mode: Control = null
var _telemetry_bar: PanelContainer = null
var _master_label: Label = null
var _clock_label: Label = null
var _gold_label: Label = null
var _gems_label: Label = null
var _stones_label: Label = null
var _housing_label: Label = null
var _stress_label: Label = null
var _floor_label: Label = null
var _roster_scroll: ScrollContainer = null
var _roster_strip: HBoxContainer = null
var _toast_label: Label = null
var _toast_timer: float = 0.0
var _tower_button: Button = null
var _summon_button: Button = null
var _shift_button: Button = null
var _craft_button: Button = null
var _roster_button: Button = null
var _iselle_button: Button = null
var _archive_button: Button = null
# Combat HUD.
var _combat_hud: Control = null
var _combat_title_label: Label = null
var _combat_zone_label: Label = null
var _combat_timer_label: Label = null
var _combat_objective_label: Label = null
var _boss_row: HBoxContainer = null
var _boss_name_label: Label = null
var _boss_bar: ProgressBar = null
var _boss_hp_label: Label = null
var _squad_strip: HBoxContainer = null
var _squad_cards: Dictionary = {}
var _squad_sig: String = ""
var _ce_label: Label = null
var _ce_bar: ProgressBar = null
var _slow_label: Label = null
var _rally_button: Button = null
var _tonic_button: Button = null
var _evac_button: Button = null
var _combat_feedback_label: Label = null
var _combat_feedback: String = ""
var _combat_feedback_tone: Color = UiKit.MUTED
var _combat_mode: bool = false
var _selected_hero_id: String = ""
# Overlays + dossier + tactical overlay.
var _overlays_root: Control = null
var _overlays: Dictionary = {}
var _active_overlay_key: String = ""
var _dossier: Variant = null
var _tactical: TacticalSwipeOverlay = null
# Boot panel.
var _boot_panel: Control = null
var _boot_seed_edit: LineEdit = null
var _boot_difficulty_button: Button = null
var _boot_status_label: Label = null
var _boot_seed: int = 0
var _boot_difficulty_index: int = 0
# Timers + signatures.
var _refresh_accum: float = 0.0
var _poll_accum: float = 0.0
var _roster_sig: String = ""
var _dismissed_debrief_sig: String = ""


func _ready() -> void:
	layer = HUD_LAYER
	_ensure_built()
	if controller == null:
		controller = GameState.get_controller()
	_bind_all()
	_ensure_dossier()
	refresh()


func _process(delta: float) -> void:
	if not _built:
		return
	if controller == null:
		var registered: Variant = GameState.get_controller()
		if registered != null:
			setup(registered)
		else:
			_refresh_accum += delta
			if _refresh_accum >= 0.5:
				_refresh_accum = 0.0
				_update_boot_panel()
			return
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0 and _toast_label != null:
			_toast_label.text = ""
	_refresh_accum += delta
	_poll_accum += delta
	var live: bool = _combat_is_live()
	if live:
		if not _combat_mode:
			_enter_combat()
		controller.tick_combat(delta)
		if _refresh_accum >= REFRESH_INTERVAL:
			_refresh_accum = 0.0
			_poll_accum = 0.0
			_update_combat_hud()
			_refresh_active_overlay()
		return
	if _combat_mode:
		_exit_combat()
	# Promotion trial ticks independently of which overlay is visible.
	var promo: Dictionary = _promotion_snapshot()
	if bool(promo.get("active", false)) and not bool(promo.get("resolved", false)):
		controller.tick_promotion(delta)
		if _refresh_accum >= REFRESH_INTERVAL:
			_refresh_accum = 0.0
			_refresh_active_overlay()
	# Auto-open the debrief once a battle has resolved with a debrief to show.
	if _active_overlay_key == "" or _active_overlay_key != "debrief":
		_maybe_open_debrief()
	if _poll_accum >= POLL_INTERVAL:
		_poll_accum = 0.0
		_sync_roster_strip(false)
	if _refresh_accum >= REFRESH_INTERVAL:
		_refresh_accum = 0.0
		_update_telemetry()
		_update_thumb_buttons()
		_refresh_active_overlay()


# --- Public API (CONTRACTS.md) ---------------------------------------------

func setup(bound_controller: Variant) -> void:
	_ensure_built()
	if controller != bound_controller and _active_overlay_key != "":
		close_overlay()
	controller = bound_controller
	if controller == null:
		controller = GameState.get_controller()
	_roster_sig = ""
	_squad_sig = ""
	_dismissed_debrief_sig = ""
	_combat_feedback = ""
	_combat_mode = false
	_combat_hud.visible = false
	_bind_all()
	refresh()


func refresh() -> void:
	if not _built:
		return
	if controller == null:
		var registered: Variant = GameState.get_controller()
		if registered != null:
			controller = registered
			_bind_all()
	_update_telemetry()
	_update_boot_panel()
	_update_thumb_buttons()
	_sync_roster_strip(false)
	if _dossier != null and _dossier.visible:
		_dossier.refresh()
	if _active_overlay_key != "" and _overlays.has(_active_overlay_key):
		(_overlays[_active_overlay_key] as MoebiusOverlay).refresh()
	if _combat_mode:
		_update_combat_hud()


func open_overlay(name: String) -> void:
	_ensure_built()
	var key: String = _normalize_overlay_key(name)
	if key == "dossier":
		_on_roster_pressed()
		return
	if not _overlays.has(key):
		return
	if _dossier != null and _dossier.visible:
		_dossier.close_panel()
	if _active_overlay_key != "" and _active_overlay_key != key and _overlays.has(_active_overlay_key):
		(_overlays[_active_overlay_key] as MoebiusOverlay).close_overlay()
	_active_overlay_key = key
	var overlay: MoebiusOverlay = _overlays[key]
	overlay.bind(controller)
	overlay.open_overlay()


func close_overlay() -> void:
	if _active_overlay_key != "" and _overlays.has(_active_overlay_key):
		var overlay: MoebiusOverlay = _overlays[_active_overlay_key]
		_active_overlay_key = ""
		if overlay.is_open():
			overlay.close_overlay()
	if _dossier != null and _dossier.visible:
		_dossier.close_panel()


func get_button(name: String) -> Button:
	if not _built:
		return null
	var node: Node = find_child(name, true, false)
	if node is Button:
		return node as Button
	return null


func get_min_touch_target_size() -> Vector2:
	var buttons: Array[Button] = get_all_buttons()
	if buttons.is_empty():
		return Vector2.ZERO
	var min_size: Vector2 = Vector2(INF, INF)
	for button in buttons:
		min_size.x = minf(min_size.x, button.custom_minimum_size.x)
		min_size.y = minf(min_size.y, button.custom_minimum_size.y)
	return min_size


func get_all_buttons() -> Array[Button]:
	var out: Array[Button] = []
	if _built:
		_collect_buttons(self, out)
	return out


func get_telemetry_text() -> String:
	if not _built:
		return ""
	return "%s | %s | %s | %s | %s | %s | %s | %s" % [
		_master_label.text, _clock_label.text, _gold_label.text, _gems_label.text,
		_stones_label.text, _housing_label.text, _stress_label.text, _floor_label.text,
	]


func get_overlay(key: String) -> MoebiusOverlay:
	var normalized: String = _normalize_overlay_key(key)
	if _overlays.has(normalized):
		return _overlays[normalized] as MoebiusOverlay
	return null


func get_active_overlay_name() -> String:
	return _active_overlay_key


func is_combat_mode() -> bool:
	return _combat_mode


func get_selected_hero_id() -> String:
	return _selected_hero_id


func attach_dossier(panel: Control) -> void:
	_ensure_built()
	if panel == null:
		return
	if _dossier != null and _dossier != panel and is_instance_valid(_dossier):
		_dossier.queue_free()
	_dossier = panel
	if _dossier.has_signal("promotion_requested") and not _dossier.is_connected("promotion_requested", Callable(self, "_on_dossier_promotion_requested")):
		_dossier.connect("promotion_requested", Callable(self, "_on_dossier_promotion_requested"))
	_dossier.controller = controller


func attach_tactical_overlay(overlay: TacticalSwipeOverlay) -> void:
	_tactical = overlay
	if _tactical != null:
		_tactical.setup(controller)


func open_dossier(hero_ref: Variant) -> void:
	if controller == null or controller.citadel == null:
		return
	var hero: HeroData = _resolve_hero(hero_ref)
	if hero == null:
		return
	if _active_overlay_key != "":
		close_overlay()
	_ensure_dossier()
	if _dossier == null:
		return
	_selected_hero_id = hero.hero_id
	_dossier.bind_hero(hero, controller)


# --- Construction -------------------------------------------------------------

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_boot_seed = (int(Time.get_unix_time_from_system()) % 899999) + 1000
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_citadel_mode()
	_build_combat_hud()
	_build_overlays()
	_build_boot_panel()


func _build_citadel_mode() -> void:
	_citadel_mode = Control.new()
	_citadel_mode.name = "CitadelMode"
	_citadel_mode.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_citadel_mode.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_citadel_mode)

	# Top telemetry bar.
	_telemetry_bar = PanelContainer.new()
	_telemetry_bar.name = "TelemetryBar"
	_telemetry_bar.anchor_left = 0.0
	_telemetry_bar.anchor_right = 1.0
	_telemetry_bar.anchor_top = 0.0
	_telemetry_bar.anchor_bottom = 0.0
	_telemetry_bar.offset_left = 8.0
	_telemetry_bar.offset_right = -8.0
	_telemetry_bar.offset_top = 6.0
	_telemetry_bar.offset_bottom = 46.0
	_telemetry_bar.add_theme_stylebox_override("panel", UiKit.stylebox(Color(UiKit.ELEVATED, 0.94), Color(UiKit.CYAN, 0.35), 1, 6, 6))
	_citadel_mode.add_child(_telemetry_bar)
	var row := HBoxContainer.new()
	row.name = "TelemetryRow"
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_telemetry_bar.add_child(row)
	_master_label = _telemetry_label(row, "MasterLabel", UiKit.CYAN, 14)
	_clock_label = _telemetry_label(row, "ClockLabel", UiKit.TEXT, 14)
	row.add_child(UiKit.make_spacer())
	_gold_label = _telemetry_label(row, "GoldLabel", UiKit.GOLD, 14)
	_gems_label = _telemetry_label(row, "GemsLabel", UiKit.CYAN, 14)
	_stones_label = _telemetry_label(row, "StonesLabel", UiKit.VIOLET, 14)
	_housing_label = _telemetry_label(row, "HousingLabel", UiKit.TEXT, 14)
	_stress_label = _telemetry_label(row, "StressLabel", UiKit.EMERALD, 14)
	_floor_label = _telemetry_label(row, "FloorLabel", UiKit.CYAN, 14)

	# Left edge dock: Iselle + Archive.
	var dock := VBoxContainer.new()
	dock.name = "LeftDock"
	dock.anchor_left = 0.0
	dock.anchor_right = 0.0
	dock.anchor_top = 0.0
	dock.anchor_bottom = 0.0
	dock.offset_left = 8.0
	dock.offset_right = 130.0
	dock.offset_top = 56.0
	dock.offset_bottom = 180.0
	dock.add_theme_constant_override("separation", 6)
	_citadel_mode.add_child(dock)
	_iselle_button = UiKit.make_button("ISELLE", UiKit.CYAN, Vector2(122.0, 54.0), 15)
	_iselle_button.name = "IselleButton"
	_iselle_button.tooltip_text = "Guide Fairy Iselle — sequential onboarding"
	_iselle_button.pressed.connect(func() -> void: open_overlay("iselle"))
	dock.add_child(_iselle_button)
	_archive_button = UiKit.make_button("ARCHIVE", UiKit.VIOLET, Vector2(122.0, 54.0), 15)
	_archive_button.name = "ArchiveButton"
	_archive_button.tooltip_text = "Memorial Archive — relics of the fallen"
	_archive_button.pressed.connect(func() -> void: open_overlay("memorial"))
	dock.add_child(_archive_button)

	# Bottom-left roster strip (tap a recruit -> dossier), horizontally scrollable when
	# the barracks grow past eight recruits so it never collides with the thumb cluster.
	_roster_scroll = ScrollContainer.new()
	_roster_scroll.name = "RosterScroll"
	_roster_scroll.anchor_left = 0.0
	_roster_scroll.anchor_right = 0.0
	_roster_scroll.anchor_top = 1.0
	_roster_scroll.anchor_bottom = 1.0
	_roster_scroll.offset_left = 10.0
	_roster_scroll.offset_right = 852.0
	_roster_scroll.offset_top = -76.0
	_roster_scroll.offset_bottom = -8.0
	_roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_roster_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_citadel_mode.add_child(_roster_scroll)
	_roster_strip = HBoxContainer.new()
	_roster_strip.name = "RosterStrip"
	_roster_strip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_roster_strip.add_theme_constant_override("separation", 6)
	_roster_scroll.add_child(_roster_strip)

	# Bottom-right thumb cluster.
	var cluster := VBoxContainer.new()
	cluster.name = "ThumbCluster"
	cluster.anchor_left = 1.0
	cluster.anchor_right = 1.0
	cluster.anchor_top = 1.0
	cluster.anchor_bottom = 1.0
	cluster.offset_left = -420.0
	cluster.offset_right = -8.0
	cluster.offset_top = -152.0
	cluster.offset_bottom = -8.0
	cluster.alignment = BoxContainer.ALIGNMENT_END
	cluster.add_theme_constant_override("separation", 6)
	_citadel_mode.add_child(cluster)
	_toast_label = UiKit.make_label("", 13, UiKit.MUTED)
	_toast_label.name = "ToastLabel"
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_toast_label.clip_text = true
	cluster.add_child(_toast_label)
	_tower_button = UiKit.make_button("TOWER EXPEDITION", UiKit.CYAN, Vector2(400.0, 66.0), 21)
	_tower_button.name = "TowerButton"
	_tower_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tower_button.pressed.connect(func() -> void: open_overlay("tower"))
	cluster.add_child(_tower_button)
	var quick_row := HBoxContainer.new()
	quick_row.name = "QuickRow"
	quick_row.add_theme_constant_override("separation", 6)
	cluster.add_child(quick_row)
	_summon_button = UiKit.make_button("SUMMON", UiKit.GOLD, Vector2(98.0, 52.0), 15)
	_summon_button.name = "SummonButton"
	_summon_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summon_button.pressed.connect(func() -> void: open_overlay("summon"))
	quick_row.add_child(_summon_button)
	_shift_button = UiKit.make_button("ADVANCE SHIFT", UiKit.EMERALD, Vector2(98.0, 52.0), 14)
	_shift_button.name = "ShiftButton"
	_shift_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shift_button.tooltip_text = "Resolve one 8-hour shift (rations, training, crafting)"
	_shift_button.pressed.connect(_on_shift_pressed)
	quick_row.add_child(_shift_button)
	_craft_button = UiKit.make_button("WORKSHOP", UiKit.VIOLET, Vector2(98.0, 52.0), 14)
	_craft_button.name = "CraftButton"
	_craft_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_craft_button.pressed.connect(func() -> void: open_overlay("workshop"))
	quick_row.add_child(_craft_button)
	_roster_button = UiKit.make_button("ROSTER", UiKit.MUTED, Vector2(98.0, 52.0), 14)
	_roster_button.name = "RosterButton"
	_roster_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_button.pressed.connect(_on_roster_pressed)
	quick_row.add_child(_roster_button)


func _telemetry_label(parent: HBoxContainer, node_name: String, tone: Color, font_size: int) -> Label:
	var label: Label = UiKit.make_label("—", font_size, tone)
	label.name = node_name
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.clip_text = true
	parent.add_child(label)
	return label


func _build_combat_hud() -> void:
	_combat_hud = Control.new()
	_combat_hud.name = "CombatHUD"
	_combat_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_combat_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_hud.visible = false
	_root.add_child(_combat_hud)

	var top_bar := PanelContainer.new()
	top_bar.name = "CombatTopBar"
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_left = 8.0
	top_bar.offset_right = -8.0
	top_bar.offset_top = 6.0
	top_bar.offset_bottom = 106.0
	top_bar.add_theme_stylebox_override("panel", UiKit.stylebox(Color(UiKit.ELEVATED, 0.94), Color(UiKit.CRIMSON, 0.45), 1, 6, 8))
	_combat_hud.add_child(top_bar)
	var top_box := VBoxContainer.new()
	top_box.add_theme_constant_override("separation", 2)
	top_bar.add_child(top_box)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 12)
	top_box.add_child(title_row)
	_combat_title_label = UiKit.make_label("FLOOR —", 20, UiKit.TEXT)
	_combat_title_label.name = "CombatFloorLabel"
	_combat_title_label.clip_text = true
	title_row.add_child(_combat_title_label)
	_combat_zone_label = UiKit.make_label("", 14, UiKit.MUTED)
	_combat_zone_label.name = "CombatZoneLabel"
	_combat_zone_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_row.add_child(_combat_zone_label)
	title_row.add_child(UiKit.make_spacer())
	_combat_timer_label = UiKit.make_label("0:00", 24, UiKit.CYAN)
	_combat_timer_label.name = "CombatTimerLabel"
	_combat_timer_label.custom_minimum_size = Vector2(96.0, 0.0)
	_combat_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	title_row.add_child(_combat_timer_label)
	_combat_objective_label = UiKit.make_label("OBJECTIVE", 15, UiKit.GOLD)
	_combat_objective_label.name = "ObjectiveLabel"
	_combat_objective_label.clip_text = true
	top_box.add_child(_combat_objective_label)
	_boss_row = HBoxContainer.new()
	_boss_row.name = "BossRow"
	_boss_row.add_theme_constant_override("separation", 10)
	_boss_row.visible = false
	top_box.add_child(_boss_row)
	_boss_name_label = UiKit.make_label("BOSS", 15, UiKit.CRIMSON)
	_boss_name_label.name = "BossNameLabel"
	_boss_name_label.custom_minimum_size = Vector2(260.0, 0.0)
	_boss_name_label.clip_text = true
	_boss_row.add_child(_boss_name_label)
	_boss_bar = UiKit.make_meter(UiKit.CRIMSON, 14.0)
	_boss_bar.name = "BossBar"
	_boss_bar.max_value = 100.0
	_boss_row.add_child(_boss_bar)
	_boss_hp_label = UiKit.make_label("", 14, UiKit.TEXT)
	_boss_hp_label.name = "BossHpLabel"
	_boss_hp_label.custom_minimum_size = Vector2(150.0, 0.0)
	_boss_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_boss_row.add_child(_boss_hp_label)

	var hint: Label = UiKit.make_label("TAP ground: Rally Flare (40 CE)   ·   HOLD + DRAG: 0.25× Slow-Mo + directional arrow (25 CE)   ·   Tap a squad card to pick the arrow's hero", 13, UiKit.CYAN)
	hint.name = "CombatHint"
	hint.anchor_left = 0.0
	hint.anchor_right = 1.0
	hint.anchor_top = 0.0
	hint.anchor_bottom = 0.0
	hint.offset_left = 24.0
	hint.offset_right = -24.0
	hint.offset_top = 112.0
	hint.offset_bottom = 138.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.clip_text = true
	hint.add_theme_stylebox_override("normal", UiKit.stylebox(Color(UiKit.OBSIDIAN, 0.72), Color(UiKit.CYAN, 0.3), 1, 4, 2))
	_combat_hud.add_child(hint)

	_squad_strip = HBoxContainer.new()
	_squad_strip.name = "SquadStrip"
	_squad_strip.anchor_left = 0.0
	_squad_strip.anchor_right = 0.0
	_squad_strip.anchor_top = 1.0
	_squad_strip.anchor_bottom = 1.0
	_squad_strip.offset_left = 10.0
	_squad_strip.offset_right = 900.0
	_squad_strip.offset_top = -84.0
	_squad_strip.offset_bottom = -10.0
	_squad_strip.add_theme_constant_override("separation", 6)
	_combat_hud.add_child(_squad_strip)

	var right := VBoxContainer.new()
	right.name = "CombatRight"
	right.anchor_left = 1.0
	right.anchor_right = 1.0
	right.anchor_top = 1.0
	right.anchor_bottom = 1.0
	right.offset_left = -432.0
	right.offset_right = -8.0
	right.offset_top = -156.0
	right.offset_bottom = -8.0
	right.alignment = BoxContainer.ALIGNMENT_END
	right.add_theme_constant_override("separation", 6)
	_combat_hud.add_child(right)
	var ce_card: PanelContainer = UiKit.make_panel(Color(UiKit.ELEVATED, 0.94), Color(UiKit.CYAN, 0.4), 1, 6, 8)
	ce_card.name = "CECard"
	right.add_child(ce_card)
	var ce_box := VBoxContainer.new()
	ce_box.add_theme_constant_override("separation", 4)
	ce_card.add_child(ce_box)
	var ce_row := HBoxContainer.new()
	ce_row.add_theme_constant_override("separation", 8)
	ce_box.add_child(ce_row)
	_ce_label = UiKit.make_label("CE 0 / 100", 16, UiKit.CYAN)
	_ce_label.name = "CELabel"
	_ce_label.custom_minimum_size = Vector2(126.0, 0.0)
	ce_row.add_child(_ce_label)
	_ce_bar = UiKit.make_meter(UiKit.CYAN, 14.0)
	_ce_bar.name = "CEBar"
	ce_row.add_child(_ce_bar)
	_slow_label = UiKit.make_label("TACTICAL SLOW-MO READY", 13, UiKit.MUTED)
	_slow_label.name = "SlowMoLabel"
	ce_box.add_child(_slow_label)
	var action_row := HBoxContainer.new()
	action_row.name = "CombatActions"
	action_row.add_theme_constant_override("separation", 6)
	right.add_child(action_row)
	_rally_button = UiKit.make_button("RALLY 40 CE", UiKit.CYAN, Vector2(138.0, 54.0), 15)
	_rally_button.name = "RallyButton"
	_rally_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rally_button.pressed.connect(_on_rally_pressed)
	action_row.add_child(_rally_button)
	_tonic_button = UiKit.make_button("TONIC", UiKit.EMERALD, Vector2(104.0, 54.0), 15)
	_tonic_button.name = "TonicButton"
	_tonic_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tonic_button.pressed.connect(_on_tonic_pressed)
	action_row.add_child(_tonic_button)
	_evac_button = UiKit.make_button("EVACUATE 80 CE", UiKit.CRIMSON, Vector2(142.0, 54.0), 15)
	_evac_button.name = "EvacButton"
	_evac_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_evac_button.pressed.connect(_on_evac_pressed)
	action_row.add_child(_evac_button)
	_combat_feedback_label = UiKit.make_label("", 13, UiKit.MUTED)
	_combat_feedback_label.name = "CombatFeedbackLabel"
	_combat_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combat_feedback_label.clip_text = true
	right.add_child(_combat_feedback_label)


func _build_overlays() -> void:
	_overlays_root = Control.new()
	_overlays_root.name = "Overlays"
	_overlays_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlays_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_overlays_root)
	var overlay_list: Array[MoebiusOverlay] = [
		SummonOverlay.new(), SynthesisOverlay.new(), TowerOverlay.new(), MemorialOverlay.new(),
		PromotionOverlay.new(), DebriefOverlay.new(), WorkshopOverlay.new(), IselleOverlay.new(),
	]
	var keys: Array[String] = ["summon", "synthesis", "tower", "memorial", "promotion", "debrief", "workshop", "iselle"]
	for i in range(overlay_list.size()):
		var key: String = keys[i]
		var overlay: MoebiusOverlay = overlay_list[i]
		overlay.name = str(OVERLAY_NODE_NAMES[key])
		_overlays_root.add_child(overlay)
		overlay.visible = false
		overlay.closed.connect(_on_overlay_closed.bind(key))
		_overlays[key] = overlay
		if overlay is TowerOverlay:
			(overlay as TowerOverlay).deployment_started.connect(_on_deployment_started)
		if overlay is DebriefOverlay:
			(overlay as DebriefOverlay).returned_to_citadel.connect(_on_returned_to_citadel)
		overlay.bind(controller)


func _build_boot_panel() -> void:
	_boot_panel = CenterContainer.new()
	_boot_panel.name = "BootPanel"
	_boot_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boot_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_boot_panel)
	var frame: PanelContainer = UiKit.make_panel(Color(UiKit.ELEVATED, 0.98), Color(UiKit.CYAN, 0.5), 1, 12, 24)
	frame.name = "BootFrame"
	frame.custom_minimum_size = Vector2(760.0, 0.0)
	_boot_panel.add_child(frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	frame.add_child(box)
	box.add_child(UiKit.make_label("MOEBIUS: FIRST EXPEDITION", 34, UiKit.CYAN))
	box.add_child(UiKit.make_label("Master-POV colony autobattler  ·  Prototype 0.1  ·  Ironman", 15, UiKit.MUTED))
	box.add_child(UiKit.make_rule(Color(UiKit.CYAN, 0.4)))
	box.add_child(UiKit.make_label("No Moebius client is linked yet. Establish a new ironman save: five free recruits, three stepped terraces, and the Goblin Frontier waiting above. The dead stay dead.", 16, UiKit.TEXT, true))
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 10)
	box.add_child(seed_row)
	var seed_label: Label = UiKit.make_label("ACCOUNT SEED", 14, UiKit.MUTED)
	seed_label.custom_minimum_size = Vector2(130.0, 0.0)
	seed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	seed_row.add_child(seed_label)
	_boot_seed_edit = LineEdit.new()
	_boot_seed_edit.name = "SeedInput"
	_boot_seed_edit.text = str(_boot_seed)
	_boot_seed_edit.custom_minimum_size = Vector2(180.0, 50.0)
	_boot_seed_edit.add_theme_font_size_override("font_size", 17)
	_boot_seed_edit.add_theme_color_override("font_color", UiKit.GOLD)
	_boot_seed_edit.add_theme_stylebox_override("normal", UiKit.stylebox(UiKit.OBSIDIAN, UiKit.HAIRLINE, 1, 6, 10))
	_boot_seed_edit.add_theme_stylebox_override("focus", UiKit.stylebox(UiKit.OBSIDIAN, UiKit.CYAN, 2, 6, 10))
	seed_row.add_child(_boot_seed_edit)
	var reroll: Button = UiKit.make_button("REROLL SEED", UiKit.MUTED, Vector2(150.0, 50.0), 14)
	reroll.name = "RerollSeedButton"
	reroll.pressed.connect(_on_reroll_seed)
	seed_row.add_child(reroll)
	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 10)
	box.add_child(diff_row)
	var diff_label: Label = UiKit.make_label("DIFFICULTY", 14, UiKit.MUTED)
	diff_label.custom_minimum_size = Vector2(130.0, 0.0)
	diff_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	diff_row.add_child(diff_label)
	_boot_difficulty_button = UiKit.make_button("STANDARD", UiKit.EMERALD, Vector2(200.0, 50.0), 15)
	_boot_difficulty_button.name = "DifficultyButton"
	_boot_difficulty_button.pressed.connect(_on_cycle_difficulty)
	diff_row.add_child(_boot_difficulty_button)
	diff_row.add_child(UiKit.make_label("Standard · Hardcore · Unmeasurable (first pull is the anomaly)", 13, UiKit.MUTED))
	_boot_status_label = UiKit.make_label("", 14, UiKit.CRIMSON, true)
	_boot_status_label.name = "BootStatusLabel"
	box.add_child(_boot_status_label)
	var begin_button: Button = UiKit.make_button("BEGIN EXPEDITION", UiKit.EMERALD, Vector2(340.0, 64.0), 22)
	begin_button.name = "BeginButton"
	begin_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	begin_button.pressed.connect(_on_boot_press)
	box.add_child(begin_button)


# --- Binding + state updates ----------------------------------------------------

func _bind_all() -> void:
	for key in _overlays.keys():
		(_overlays[key] as MoebiusOverlay).bind(controller)
	if _tactical != null:
		_tactical.setup(controller)
	if _dossier != null:
		_dossier.controller = controller


func _ensure_dossier() -> void:
	if _dossier != null and is_instance_valid(_dossier):
		return
	var path: String = "res://ui/dossier/HeroDossierPanel.tscn"
	if not ResourceLoader.exists(path):
		return
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		return
	var panel: Control = packed.instantiate() as Control
	if panel == null:
		return
	panel.name = "DossierPanel"
	_root.add_child(panel)
	attach_dossier(panel)


func _update_boot_panel() -> void:
	if _boot_panel == null:
		return
	var has_controller: bool = controller != null and controller.citadel != null
	_boot_panel.visible = not has_controller
	if not _combat_mode:
		_citadel_mode.visible = has_controller
	if _boot_difficulty_button != null:
		var diff: String = DIFFICULTY_CYCLE[_boot_difficulty_index]
		_boot_difficulty_button.text = diff.to_upper()
		var tone: Color = UiKit.EMERALD if diff == "Standard" else (UiKit.GOLD if diff == "Hardcore" else UiKit.CRIMSON)
		UiKit.restyle_button(_boot_difficulty_button, tone, true)


func _update_telemetry() -> void:
	if _telemetry_bar == null:
		return
	if controller == null or controller.citadel == null:
		_master_label.text = "MASTER —  ·  SEED —"
		_clock_label.text = "Day — · --:--"
		_gold_label.text = "GOLD —"
		_gems_label.text = "GEMS —"
		_stones_label.text = "STONES —"
		_housing_label.text = "HOUSING —"
		_stress_label.text = "STRESS —"
		_floor_label.text = "TOWER —/100"
		return
	var cit: Variant = controller.citadel
	var living: int = _living_count(cit)
	var cap: int = int(cit.housing_cap()) if cit.has_method("housing_cap") else 8
	var seed_value: int = int(SeedManager.account_seed) if SeedManager.account_seed != 0 else int(GameState.account_seed)
	var difficulty: String = str(cit.difficulty) if str(cit.difficulty) != "" else str(GameState.difficulty)
	_master_label.text = "MASTER Lv %d  ·  SEED #%d  ·  %s" % [int(cit.master_level), seed_value, difficulty.to_upper()]
	_master_label.add_theme_color_override("font_color", UiKit.CRIMSON if difficulty == "Unmeasurable" else (UiKit.GOLD if difficulty == "Hardcore" else UiKit.CYAN))
	var clock_text: String = ""
	if controller.clock != null and controller.clock.has_method("get_clock_label"):
		clock_text = str(controller.clock.get_clock_label())
	if clock_text == "":
		clock_text = "Day %d · %02d:00" % [int(cit.day), int(cit.hour)]
	_clock_label.text = clock_text
	_gold_label.text = "GOLD %s" % UiKit.fmt_int(int(cit.gold))
	_gems_label.text = "GEMS %s" % UiKit.fmt_int(int(cit.gems))
	_stones_label.text = "STONES %d" % int(cit.attribute_stones)
	_housing_label.text = "HOUSING %d/%d" % [living, cap]
	_housing_label.add_theme_color_override("font_color", UiKit.CRIMSON if living > cap else (UiKit.GOLD if living >= cap else UiKit.TEXT))
	_stress_label.text = "STRESS %d" % int(round(float(cit.lobby_stress)))
	_stress_label.add_theme_color_override("font_color", UiKit.tone_for_stress(float(cit.lobby_stress)))
	_floor_label.text = "TOWER %d/100  ·  RENOWN %d" % [int(cit.highest_floor), int(cit.renown)]


func _living_count(cit: Variant) -> int:
	if cit == null:
		return 0
	if cit.has_method("living_count"):
		return int(cit.living_count())
	var count: int = 0
	for h in cit.roster:
		if h is HeroData and (h as HeroData).alive:
			count += 1
	return count


func _update_thumb_buttons() -> void:
	if _tower_button == null:
		return
	var has_controller: bool = controller != null and controller.citadel != null
	for button in [_tower_button, _summon_button, _shift_button, _craft_button, _roster_button, _iselle_button, _archive_button]:
		(button as Button).disabled = not has_controller
	if not has_controller:
		return
	var cit: Variant = controller.citadel
	var living: int = _living_count(cit)
	var cap: int = int(cit.housing_cap()) if cit.has_method("housing_cap") else 8
	_summon_button.disabled = living >= cap
	_roster_button.disabled = living <= 0
	_tower_button.text = "TOWER EXPEDITION" if int(cit.highest_floor) < 1 else "TOWER EXPEDITION · NEXT F%d" % (int(cit.highest_floor) + 1)


func _toast(text: String, tone: Color = UiKit.MUTED) -> void:
	if _toast_label == null:
		return
	_toast_label.text = text
	_toast_label.add_theme_color_override("font_color", tone.lightened(0.15))
	_toast_timer = 4.5


func _sync_roster_strip(force: bool = false) -> void:
	if _roster_strip == null:
		return
	var roster: Array[HeroData] = _living_roster()
	var parts: Array[String] = []
	for h in roster:
		parts.append("%s:%d:%d:%s:%d" % [h.hero_id, h.star_rank, h.level, h.station, h.terrace])
	var signature: String = "|".join(parts)
	if not force and signature == _roster_sig:
		return
	_roster_sig = signature
	_clear_children(_roster_strip)
	if roster.is_empty():
		var empty: Label = UiKit.make_label("No living recruits — advance a shift or open the Summoning Plaza." if controller != null else "", 14, UiKit.MUTED)
		empty.name = "RosterEmptyLabel"
		_roster_strip.add_child(empty)
		return
	for h in roster:
		var chip_text: String = "%s\n★%d · Lv %d · T%d" % [h.hero_name, h.star_rank, h.level, h.terrace]
		var chip: Button = UiKit.make_button(chip_text, UiKit.CYAN, Vector2(96.0, 58.0), 12)
		chip.name = "RosterChip_%s" % h.hero_id
		chip.tooltip_text = "%s %s — %s · %s" % [h.hero_name, UiKit.star_text(h.star_rank), h.profession, UiKit.station_label(h.station)]
		chip.pressed.connect(open_dossier.bind(h.hero_id))
		if h.hero_id == _selected_hero_id:
			UiKit.restyle_button(chip, UiKit.GOLD, true)
		if h.is_anomaly:
			UiKit.restyle_button(chip, UiKit.VIOLET, h.hero_id == _selected_hero_id)
		_roster_strip.add_child(chip)


func _refresh_active_overlay() -> void:
	if _active_overlay_key != "" and _overlays.has(_active_overlay_key):
		(_overlays[_active_overlay_key] as MoebiusOverlay).refresh()
	if _dossier != null and _dossier.visible:
		_dossier.refresh()


func _living_roster() -> Array[HeroData]:
	var out: Array[HeroData] = []
	if controller == null or controller.citadel == null:
		return out
	for h in controller.citadel.roster:
		if h is HeroData and (h as HeroData).alive:
			out.append(h as HeroData)
	return out


func _resolve_hero(hero_ref: Variant) -> HeroData:
	if hero_ref is HeroData:
		return hero_ref as HeroData
	if hero_ref is String and controller != null and controller.citadel != null:
		var hero_id: String = str(hero_ref)
		if controller.citadel.has_method("get_hero"):
			var found: Variant = controller.citadel.get_hero(hero_id)
			if found is HeroData:
				return found as HeroData
		for h in controller.citadel.roster:
			if h is HeroData and (h as HeroData).hero_id == hero_id:
				return h as HeroData
	return null


func _normalize_overlay_key(raw: String) -> String:
	var key: String = raw.strip_edges().to_lower().replace("_", "").replace(" ", "").replace("-", "")
	if OVERLAY_ALIASES.has(key):
		return str(OVERLAY_ALIASES[key])
	return key


func _collect_buttons(node: Node, out: Array[Button]) -> void:
	if node is Button:
		out.append(node as Button)
	for child in node.get_children():
		_collect_buttons(child, out)


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _on_overlay_closed(key: String) -> void:
	if _active_overlay_key == key:
		_active_overlay_key = ""
	if key == "debrief" and controller != null and controller.has_method("get_combat_debrief"):
		var debrief: Variant = controller.get_combat_debrief()
		if debrief is Dictionary and not (debrief as Dictionary).is_empty():
			_dismissed_debrief_sig = _debrief_signature(debrief)
			if controller.has_method("finish_expedition"):
				controller.finish_expedition()
			refresh()


func _on_returned_to_citadel() -> void:
	_dismissed_debrief_sig = ""


func _on_dossier_promotion_requested(_hero_id: String) -> void:
	open_overlay("promotion")


func _on_deployment_started(_floor_number: int) -> void:
	_dismissed_debrief_sig = ""
	_combat_feedback = ""
	if _combat_is_live():
		_enter_combat()


func _on_roster_pressed() -> void:
	if controller == null or controller.citadel == null:
		return
	var roster: Array[HeroData] = _living_roster()
	if roster.is_empty():
		_toast("No living recruits to inspect.", UiKit.CRIMSON)
		return
	var target: HeroData = null
	for h in roster:
		if h.hero_id == _selected_hero_id:
			target = h
			break
	if target == null:
		target = roster[0]
	open_dossier(target)


func _on_shift_pressed() -> void:
	if controller == null or not controller.has_method("advance_shift"):
		return
	var result: Variant = controller.advance_shift()
	if not (result is Dictionary):
		_toast("Shift could not be resolved.", UiKit.CRIMSON)
		return
	var res: Dictionary = result
	if bool(res.get("ok", true)):
		var message: String = "Shift resolved — rations %s gold" % UiKit.fmt_int(int(res.get("rations_cost", 0)))
		var tone: Color = UiKit.EMERALD
		if bool(res.get("hungry", false)):
			message = "Shift resolved — HUNGRY: the larder is empty"
			tone = UiKit.CRIMSON
		var events: Array = res.get("events", []) if res.get("events") is Array else []
		if not events.is_empty():
			message += "  ·  %s" % str(events[0])
		if res.get("levied_hero") != null:
			message += "  ·  Emergency levy arrived"
		_toast(message, tone)
	else:
		_toast("Shift failed: %s" % str(res.get("reason", "unknown")), UiKit.CRIMSON)
	refresh()


func _on_boot_press() -> void:
	var ctrl: Variant = GameState.get_controller()
	if ctrl == null:
		var path: String = "res://core/GameController.gd"
		if not ResourceLoader.exists(path):
			_boot_status_label.text = "Simulation core unavailable."
			return
		var script: Variant = load(path)
		if script == null:
			_boot_status_label.text = "Simulation core unavailable."
			return
		ctrl = script.new()
	var parsed: int = int(_boot_seed_edit.text.strip_edges()) if _boot_seed_edit != null else _boot_seed
	if parsed <= 0:
		parsed = _boot_seed
	var difficulty: String = DIFFICULTY_CYCLE[_boot_difficulty_index]
	if ctrl.has_method("start_new_game"):
		ctrl.start_new_game(parsed, difficulty)
	GameState.register_controller(ctrl)
	_boot_status_label.text = ""
	setup(ctrl)


func _on_reroll_seed() -> void:
	_boot_seed = (int(Time.get_unix_time_from_system() * 13.0) % 899999) + 1000
	if _boot_seed_edit != null:
		_boot_seed_edit.text = str(_boot_seed)


func _on_cycle_difficulty() -> void:
	_boot_difficulty_index = (_boot_difficulty_index + 1) % DIFFICULTY_CYCLE.size()
	_update_boot_panel()


# --- Combat HUD -----------------------------------------------------------------

func _combat_is_live() -> bool:
	return controller != null and controller.combat != null and str(controller.combat.status) == "live"


func _combat_snapshot() -> Dictionary:
	if controller == null or controller.combat == null:
		return {}
	if controller.has_method("get_combat_snapshot"):
		var snap: Variant = controller.get_combat_snapshot()
		if snap is Dictionary:
			return snap
	if controller.combat.has_method("get_snapshot"):
		var raw: Variant = controller.combat.get_snapshot()
		if raw is Dictionary:
			return raw
	return {}


func _promotion_snapshot() -> Dictionary:
	if controller == null:
		return {}
	if controller.has_method("get_promotion_snapshot"):
		var snap: Variant = controller.get_promotion_snapshot()
		if snap is Dictionary:
			return snap
	if controller.trial != null and controller.trial.has_method("get_snapshot"):
		var raw: Variant = controller.trial.get_snapshot()
		if raw is Dictionary:
			return raw
	return {}


func _debrief_signature(debrief: Dictionary) -> String:
	return "%d|%s|%s|%.2f|%d" % [
		int(debrief.get("floor", 0)), str(debrief.get("status", "")), str(debrief.get("title", "")),
		float(debrief.get("elapsed", 0.0)), int(debrief.get("gold", 0))
	]


func _maybe_open_debrief() -> void:
	if controller == null or not controller.has_method("get_combat_debrief"):
		return
	if _combat_is_live():
		return
	var raw: Variant = controller.get_combat_debrief()
	if not (raw is Dictionary):
		return
	var debrief: Dictionary = raw
	if debrief.is_empty():
		return
	if _debrief_signature(debrief) == _dismissed_debrief_sig:
		return
	if _active_overlay_key == "debrief":
		return
	open_overlay("debrief")


func _enter_combat() -> void:
	_combat_mode = true
	if _active_overlay_key != "":
		close_overlay()
	if _dossier != null and _dossier.visible:
		_dossier.close_panel()
	_citadel_mode.visible = false
	_combat_hud.visible = true
	_squad_sig = ""
	_combat_feedback = ""
	_combat_feedback_label.text = ""
	if _tactical != null:
		_tactical.setup(controller)
		_tactical.set_enabled(true)
	_update_combat_hud()


func _exit_combat() -> void:
	_combat_mode = false
	_combat_hud.visible = false
	_squad_sig = ""
	if _tactical != null:
		_tactical.set_enabled(false)
	refresh()
	_maybe_open_debrief()


func _update_combat_hud() -> void:
	if not _combat_mode:
		return
	var snap: Dictionary = _combat_snapshot()
	if snap.is_empty():
		return
	var floor_num: int = int(snap.get("floor", 0))
	var title: String = str(snap.get("title", ""))
	var zone: String = ""
	if controller.combat != null and controller.combat.blueprint != null:
		zone = str(controller.combat.blueprint.zone_name)
	_combat_title_label.text = "FLOOR %d — %s" % [floor_num, title]
	_combat_zone_label.text = ("%s  ·  %s" % [zone, str(snap.get("mission_mode", ""))]) if zone != "" else str(snap.get("mission_mode", ""))
	_combat_objective_label.text = "OBJECTIVE  ·  %s" % str(snap.get("objective_text", ""))
	var time_left: float = float(snap.get("time_left", 0.0))
	_combat_timer_label.text = UiKit.fmt_time(time_left)
	_combat_timer_label.add_theme_color_override("font_color", UiKit.CRIMSON if time_left <= 10.0 else (UiKit.GOLD if time_left <= 30.0 else UiKit.CYAN))
	var units: Array = snap.get("units", []) if snap.get("units", []) is Array else []
	var boss: Dictionary = {}
	for unit in units:
		if unit is Dictionary and bool((unit as Dictionary).get("is_boss", false)):
			boss = unit
			break
	_boss_row.visible = not boss.is_empty()
	if not boss.is_empty():
		var hp: float = maxf(0.0, float(boss.get("hp", 0.0)))
		var max_hp: float = maxf(1.0, float(boss.get("max_hp", 1.0)))
		var boss_name: String = str(boss.get("name", snap.get("boss_name", "Boss")))
		_boss_name_label.text = "BOSS  ·  %s" % boss_name
		_boss_bar.value = clampf(hp / max_hp * 100.0, 0.0, 100.0)
		_boss_hp_label.text = "%d / %d HP%s" % [int(ceil(hp)), int(ceil(max_hp)), "  ·  SLAIN" if hp <= 0.0 else ""]
	var ce: float = float(snap.get("ce", 0.0))
	_ce_label.text = "CE %d / 100" % int(round(ce))
	_ce_bar.value = clampf(ce, 0.0, 100.0)
	var slow: bool = bool(snap.get("slow_mo", false))
	_slow_label.text = "SLOW-MO 0.25× ACTIVE  ·  draining 8 CE/s" if slow else "TACTICAL SLOW-MO READY  ·  drag to aim"
	_slow_label.add_theme_color_override("font_color", UiKit.CRIMSON if slow else UiKit.MUTED)
	var cooldown: float = float(snap.get("rally_cooldown", 0.0))
	if not snap.has("rally_cooldown") and controller.combat != null and controller.combat.interference != null:
		cooldown = float(controller.combat.interference.rally_cooldown)
	_rally_button.disabled = ce < COMBAT_RALLY_COST or cooldown > 0.0
	_rally_button.text = "RALLY 40 CE" if cooldown <= 0.0 else "RALLY %ds" % int(ceil(cooldown))
	_evac_button.disabled = ce < COMBAT_EVAC_COST
	var tonics: int = 0
	if controller.citadel != null and controller.citadel.materials is Dictionary:
		tonics = int(controller.citadel.materials.get("tonic", 0))
	_tonic_button.disabled = tonics < 1
	_tonic_button.text = "TONIC ×%d" % tonics
	_combat_feedback_label.text = _combat_feedback
	_combat_feedback_label.add_theme_color_override("font_color", _combat_feedback_tone)
	_update_squad_cards(units)


func _update_squad_cards(units: Array) -> void:
	var hero_units: Array[Dictionary] = []
	var ids: Array[String] = []
	for unit in units:
		if not (unit is Dictionary):
			continue
		var u: Dictionary = unit
		if str(u.get("team", "")) == "hero" and str(u.get("hero_id", "")) != "" and not bool(u.get("is_structure", false)):
			hero_units.append(u)
			ids.append(str(u.get("hero_id", "")))
	var signature: String = "|".join(ids)
	if signature != _squad_sig:
		_squad_sig = signature
		_rebuild_squad_cards(hero_units, ids)
	var selected_present: bool = false
	for hero_id in ids:
		if hero_id == _selected_hero_id:
			selected_present = true
	if not selected_present:
		for u in hero_units:
			if bool(u.get("alive", true)):
				_selected_hero_id = str(u.get("hero_id", ""))
				break
	_sync_tactical_selection()
	for u in hero_units:
		var hero_id: String = str(u.get("hero_id", ""))
		if not _squad_cards.has(hero_id):
			continue
		var card: Dictionary = _squad_cards[hero_id]
		var alive: bool = bool(u.get("alive", true))
		var hp: float = maxf(0.0, float(u.get("hp", 0.0)))
		var max_hp: float = maxf(1.0, float(u.get("max_hp", 1.0)))
		var ratio: float = clampf(hp / max_hp, 0.0, 1.0)
		var stress: float = float(u.get("stress", 0.0))
		var durability: float = float(u.get("durability", 100.0))
		var refusal: String = str(u.get("refusal_tag", ""))
		var status_tag: String = str(u.get("status_tag", ""))
		var selected: bool = hero_id == _selected_hero_id
		var name_text: String = str(u.get("name", hero_id))
		if not alive:
			name_text = "%s — FALLEN" % name_text
		elif refusal != "":
			name_text = "%s %s" % [name_text, refusal]
		elif status_tag != "":
			name_text = "%s %s" % [name_text, status_tag]
		elif selected:
			name_text = "%s  ◂ ARROW" % name_text
		var name_label: Label = card["name"]
		name_label.text = name_text
		name_label.add_theme_color_override("font_color", UiKit.MUTED if not alive else (UiKit.CRIMSON if refusal != "" else (UiKit.GOLD if selected else UiKit.TEXT)))
		var bar: ProgressBar = card["hp"]
		bar.value = ratio * 100.0
		UiKit.set_meter_tone(bar, UiKit.tone_for_hp(ratio))
		var stress_label: Label = card["stress"]
		stress_label.text = "STRESS %d" % int(round(stress))
		stress_label.add_theme_color_override("font_color", UiKit.tone_for_stress(stress))
		var dur_label: Label = card["dur"]
		dur_label.text = "DUR %d%%" % int(round(clampf(durability, 0.0, 100.0)))
		dur_label.add_theme_color_override("font_color", UiKit.CRIMSON if durability <= 0.0 else UiKit.MUTED)
		var button: Button = card["button"]
		button.tooltip_text = "%s — HP %d/%d · Stress %d · Durability %d%%" % [str(u.get("name", "")), int(ceil(hp)), int(ceil(max_hp)), int(round(stress)), int(round(durability))]
		var border: Color = UiKit.GOLD if selected else (UiKit.CRIMSON if refusal != "" else (UiKit.CYAN if alive else UiKit.HAIRLINE))
		button.add_theme_stylebox_override("normal", UiKit.stylebox(Color(UiKit.OBSIDIAN, 0.9), Color(border, 0.85), 2 if selected else 1, 6, 4))
		button.add_theme_stylebox_override("hover", UiKit.stylebox(Color(UiKit.OBSIDIAN, 0.95), UiKit.GOLD, 2, 6, 4))
		button.add_theme_stylebox_override("pressed", UiKit.stylebox(UiKit.ELEVATED_HI, UiKit.GOLD, 2, 6, 4))
		button.add_theme_stylebox_override("focus", UiKit.stylebox(Color(0, 0, 0, 0), Color(UiKit.GOLD, 0.8), 2, 6, 4))


func _rebuild_squad_cards(hero_units: Array[Dictionary], ids: Array[String]) -> void:
	_clear_children(_squad_strip)
	_squad_cards.clear()
	for hero_id in ids:
		var card: Dictionary = _create_squad_card(hero_id)
		_squad_cards[hero_id] = card
		_squad_strip.add_child(card["button"])


func _create_squad_card(hero_id: String) -> Dictionary:
	var button := Button.new()
	button.name = "SquadCard_%s" % hero_id
	button.text = ""
	button.custom_minimum_size = Vector2(132.0, 68.0)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.add_theme_stylebox_override("normal", UiKit.stylebox(Color(UiKit.OBSIDIAN, 0.9), UiKit.CYAN, 1, 6, 4))
	button.add_theme_stylebox_override("hover", UiKit.stylebox(Color(UiKit.OBSIDIAN, 0.95), UiKit.GOLD, 2, 6, 4))
	button.add_theme_stylebox_override("pressed", UiKit.stylebox(UiKit.ELEVATED_HI, UiKit.GOLD, 2, 6, 4))
	button.add_theme_stylebox_override("focus", UiKit.stylebox(Color(0, 0, 0, 0), Color(UiKit.GOLD, 0.8), 2, 6, 4))
	button.pressed.connect(_on_squad_card_pressed.bind(hero_id))
	var box := VBoxContainer.new()
	box.name = "CardContent"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 6.0
	box.offset_right = -6.0
	box.offset_top = 5.0
	box.offset_bottom = -5.0
	button.add_child(box)
	var name_label: Label = UiKit.make_label(hero_id, 13, UiKit.TEXT)
	name_label.name = "Name"
	name_label.clip_text = true
	box.add_child(name_label)
	var hp_bar: ProgressBar = UiKit.make_meter(UiKit.EMERALD, 9.0)
	hp_bar.name = "HPBar"
	hp_bar.max_value = 100.0
	box.add_child(hp_bar)
	var mini_row := HBoxContainer.new()
	mini_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini_row.add_theme_constant_override("separation", 4)
	box.add_child(mini_row)
	var stress_label: Label = UiKit.make_label("STRESS 0", 11, UiKit.MUTED)
	stress_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stress_label.clip_text = true
	mini_row.add_child(stress_label)
	var dur_label: Label = UiKit.make_label("DUR 100%", 11, UiKit.MUTED)
	dur_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mini_row.add_child(dur_label)
	return {"button": button, "name": name_label, "hp": hp_bar, "stress": stress_label, "dur": dur_label}


func _sync_tactical_selection() -> void:
	if _tactical != null:
		_tactical.set_selected_hero(_selected_hero_id)


func _on_squad_card_pressed(hero_id: String) -> void:
	_selected_hero_id = hero_id
	_sync_tactical_selection()
	_set_combat_feedback("Arrow orders now follow %s." % hero_id, UiKit.CYAN)
	var snap: Dictionary = _combat_snapshot()
	if not snap.is_empty():
		var units: Array = snap.get("units", []) if snap.get("units", []) is Array else []
		_update_squad_cards(units)


func _set_combat_feedback(text: String, tone: Color) -> void:
	_combat_feedback = text
	_combat_feedback_tone = tone
	if _combat_feedback_label != null:
		_combat_feedback_label.text = text
		_combat_feedback_label.add_theme_color_override("font_color", tone)


func _apply_combat_result(raw: Variant, label: String) -> void:
	if not (raw is Dictionary):
		_set_combat_feedback("%s failed." % label, UiKit.CRIMSON)
		return
	var result: Dictionary = raw
	if bool(result.get("ok", false)):
		_set_combat_feedback("%s deployed." % label, UiKit.EMERALD)
	elif bool(result.get("refused", false)):
		_set_combat_feedback("%s refused %s — %s" % [label, str(result.get("tag", "")), str(result.get("reason", ""))], UiKit.CRIMSON)
	else:
		_set_combat_feedback("%s failed — %s" % [label, str(result.get("reason", "not enough Command Energy"))], UiKit.GOLD)
	_update_combat_hud()


func _hero_centroid() -> Vector2:
	var snap: Dictionary = _combat_snapshot()
	var units: Array = snap.get("units", []) if snap.get("units", []) is Array else []
	var sum: Vector2 = Vector2.ZERO
	var count: int = 0
	for unit in units:
		if unit is Dictionary:
			var u: Dictionary = unit
			if str(u.get("team", "")) == "hero" and bool(u.get("alive", true)) and not bool(u.get("is_structure", false)) and str(u.get("hero_id", "")) != "":
				sum += u.get("pos", Vector2.ZERO)
				count += 1
	if count == 0:
		return Vector2(16.0, 9.0)
	return sum / float(count)


func _on_rally_pressed() -> void:
	if controller == null or not _combat_is_live():
		return
	_apply_combat_result(controller.drop_rally_flare(_hero_centroid()), "Rally flare")


func _on_tonic_pressed() -> void:
	if controller == null or not _combat_is_live():
		return
	_apply_combat_result(controller.use_tonic(), "Tonic")


func _on_evac_pressed() -> void:
	if controller == null or not _combat_is_live():
		return
	_apply_combat_result(controller.emergency_evacuate(), "Evacuation")
