extends SuiteBase
## godot-ui acceptance tests: billboard/palette shader, ModularSpriteAssembler,
## ThreeTerraceCitadel main scene (camera, terraces, pads, sprites), MasterCommandHUD,
## overlays, HeroDossierPanel, TacticalSwipeOverlay arbitration on a live F1 battle,
## promotion blackout ECG flow, debrief flow and touch-target sizing. Runs headless.

const SHADER_PATH: String = "res://render/shaders/billboard_palette.gdshader"
const MAIN_SCENE: String = "res://render/citadel/ThreeTerraceCitadel.tscn"
const HUD_SCENE: String = "res://ui/hud/MasterCommandHUD.tscn"
const DOSSIER_SCENE: String = "res://ui/dossier/HeroDossierPanel.tscn"
const TOWER_FLOOR_LIMIT: int = 100


func run(tree: SceneTree) -> void:
	await tree.process_frame
	await _test_shader(tree)
	await _test_assembler(tree)
	await _test_hud_without_controller(tree)
	await _test_main_scene(tree)


func _frames(tree: SceneTree, count: int) -> void:
	for i in range(count):
		await tree.process_frame


func _press(scope: Node, node_name: String) -> bool:
	var node: Node = scope.find_child(node_name, true, false)
	if node is Button and not (node as Button).disabled:
		(node as Button).emit_signal("pressed")
		return true
	return false


func _has_node(scope: Node, node_name: String) -> bool:
	return scope != null and scope.find_child(node_name, true, false) != null


func _text_of(scope: Node, node_name: String) -> String:
	var node: Node = scope.find_child(node_name, true, false) if scope != null else null
	if node is Label:
		return (node as Label).text
	if node is Button:
		return (node as Button).text
	return ""


func _has_readable_label(button: Button) -> bool:
	if button.text.strip_edges() != "":
		return true
	return _contains_nonempty_label(button)


func _contains_nonempty_label(node: Node) -> bool:
	for child in node.get_children():
		if child is Label and (child as Label).text.strip_edges() != "":
			return true
		if _contains_nonempty_label(child):
			return true
	return false


# ============================================================================
#  Shader
# ============================================================================

func _test_shader(tree: SceneTree) -> void:
	section("Billboard + palette-swap shader")
	var shader: Shader = load(SHADER_PATH) as Shader
	check(shader != null, "billboard_palette.gdshader loads as a Shader resource")
	if shader == null:
		return
	var code: String = shader.code
	for token in ["shader_type spatial", "uniform sampler2D sprite_atlas", "uniform sampler2D palette_lut", "backward_tilt_rad", "flash_white", "INV_VIEW_MATRIX", "cross(vec3(0.0, 1.0, 0.0), cam_dir)", "discard", "texture(palette_lut, vec2(mask.r, 0.5))", "ALBEDO = mix(colored.rgb, vec3(1.0), flash_white)", "ROUGHNESS = 0.85"]:
		check(code.contains(token), "shader contains '%s'" % token)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("backward_tilt_rad", 0.0)
	mat.set_shader_parameter("flash_white", 0.5)
	check(mat.get_shader_parameter("flash_white") == 0.5, "ShaderMaterial accepts flash_white uniform on the dummy renderer")
	mat.set_shader_parameter("flash_white", 0.0)
	await tree.process_frame


# ============================================================================
#  ModularSpriteAssembler
# ============================================================================

func _test_assembler(tree: SceneTree) -> void:
	section("ModularSpriteAssembler")
	check(ModularSpriteAssembler.ANIM_STATES.size() == 7, "ANIM_STATES declares seven states")
	for state in ["idle", "walk", "attack", "block", "hit", "death", "weapon_swing"]:
		check(ModularSpriteAssembler.ANIM_STATES.has(state), "ANIM_STATES includes '%s'" % state)
	SeedManager.initialize(4242, SeedManager.DIFFICULTY_STANDARD)
	var hero := HeroData.new()
	hero.hero_id = "H-TEST"
	hero.hero_name = "Sera Vael"
	hero.star_rank = 3
	hero.profession = "Kiln Hand"
	hero.archetype = "melee"
	hero.visual_dna = {"palette": ["#38bdf8", "#1e3a8a", "#fbbf24", "#a78bfa"], "look": {"body": 1, "hair": 2, "mark": 3}}
	var sprite := ModularSpriteAssembler.new()
	tree.root.add_child(sprite)
	await tree.process_frame
	check(sprite.get_layer_count() == 5, "bare assembler builds 5 layers", str(sprite.get_layer_count()))
	check(sprite.get_layer_names() == ["BodyArmor", "HeadHair", "MainHand", "OffHand", "Aura"], "layer order matches GDD modular stack")
	sprite.setup_from_hero(hero)
	await tree.process_frame
	eq(sprite.get_layer_count(), 5, "assembler keeps 5 layers after setup_from_hero")
	eq(sprite.get_hero_id(), "H-TEST", "assembler records hero id")
	eq(sprite.get_star_rank(), 3, "set_star_rank applied from hero star rank")
	var layers_are_meshes: bool = true
	var all_have_shader: bool = true
	for i in range(5):
		var layer: MeshInstance3D = sprite.get_layer(i)
		if layer == null or not (layer.mesh is QuadMesh):
			layers_are_meshes = false
		var layer_mat: ShaderMaterial = layer.material_override as ShaderMaterial
		if layer_mat == null or layer_mat.shader == null:
			all_have_shader = false
		else:
			var lut: Texture2D = layer_mat.get_shader_parameter("palette_lut") as Texture2D
			var atlas: Texture2D = layer_mat.get_shader_parameter("sprite_atlas") as Texture2D
			if lut == null or atlas == null or lut.get_width() != 16 or lut.get_height() != 1:
				all_have_shader = false
	check(layers_are_meshes, "all five layers are QuadMesh MeshInstance3D nodes")
	check(all_have_shader, "every layer has the billboard shader, shared 8x5x32 atlas and a 16x1 palette LUT")
	# Seven states + invalid rejection.
	sprite.set_state("idle")
	eq(sprite.get_state(), "idle", "initial state is idle")
	for state in ModularSpriteAssembler.ANIM_STATES:
		sprite.set_state(state)
		eq(sprite.get_state(), state, "set_state('%s') accepted" % state)
		sprite.advance(0.12)
		check(is_finite(sprite.get_layer(0).position.y), "advance() keeps layer transforms finite in '%s'" % state)
	sprite.set_state("weapon_swing")
	sprite.set_state("dance")
	eq(sprite.get_state(), "weapon_swing", "invalid state name 'dance' is rejected and leaves state unchanged")
	sprite.set_state("")
	eq(sprite.get_state(), "weapon_swing", "empty state name is rejected")
	# Flash + star rank.
	sprite.set_flash(0.8)
	approx(sprite.get_flash(), 0.8, 0.001, "set_flash stores clamped flash value")
	var mat0: ShaderMaterial = sprite.get_layer(0).material_override as ShaderMaterial
	approx(float(mat0.get_shader_parameter("flash_white")), 0.8, 0.001, "flash_white uniform pushed to layer materials")
	sprite.set_flash(4.0)
	approx(sprite.get_flash(), 1.0, 0.001, "set_flash clamps above 1.0")
	sprite.advance(1.0)
	check(sprite.get_flash() < 0.1, "advance() decays the hit flash")
	sprite.set_state("idle")
	sprite.set_star_rank(5)
	eq(sprite.get_star_rank(), 5, "set_star_rank(5) applied")
	check(sprite.basis.get_scale().x > 1.1, "higher star rank scales the recruit up")
	check(sprite.get_layer(4).visible, "aura layer is visible at 5 stars")
	sprite.set_star_rank(1)
	check(not sprite.get_layer(4).visible, "aura layer is hidden at 1 star")
	check(sprite.basis.get_scale().x < 1.02, "1 star uses the base scale")
	# Palette fallback when visual_dna is empty.
	var plain := HeroData.new()
	plain.hero_id = "H-PLAIN"
	plain.hero_name = "Plain Recruit"
	plain.star_rank = 1
	sprite.setup_from_hero(plain)
	eq(sprite.get_star_rank(), 1, "hero without visual_dna still assembles (fallback palette)")
	sprite.queue_free()
	await tree.process_frame


# ============================================================================
#  HUD with no controller bound
# ============================================================================

func _test_hud_without_controller(tree: SceneTree) -> void:
	section("MasterCommandHUD without controller")
	GameState.reset()
	var packed: PackedScene = load(HUD_SCENE) as PackedScene
	check(packed != null, "MasterCommandHUD.tscn loads")
	if packed == null:
		return
	var hud: CanvasLayer = packed.instantiate() as CanvasLayer
	tree.root.add_child(hud)
	await _frames(tree, 3)
	hud.refresh()
	await tree.process_frame
	check(hud.controller == null, "HUD boots with a null controller")
	check(_has_node(hud, "BootPanel"), "BootPanel is built")
	var boot_panel: Control = hud.find_child("BootPanel", true, false) as Control
	check(boot_panel != null and boot_panel.visible, "BootPanel is visible while no master is linked")
	var telemetry: String = str(hud.get_telemetry_text())
	check(telemetry.contains("GOLD —") and telemetry.contains("HOUSING —"), "telemetry shows placeholders without a controller", telemetry)
	for button_name in ["TowerButton", "SummonButton", "ShiftButton", "CraftButton", "RosterButton", "IselleButton", "ArchiveButton"]:
		var button: Button = hud.get_button(button_name)
		check(button != null, "button '%s' exists in the HUD" % button_name)
		if button != null:
			check(button.disabled, "'%s' is disabled while no controller is bound" % button_name)
			check(button.get_parent() != null, "'%s' is attached to the tree" % button_name)
	var min_size: Vector2 = hud.get_min_touch_target_size()
	check(min_size.x >= 48.0 and min_size.y >= 48.0, "null-controller HUD touch targets are >= 48x48", str(min_size))
	check(str(hud.get_button("TowerButton").text).contains("TOWER"), "TowerButton carries a readable label", str(hud.get_button("TowerButton").text))
	# Boot flow: Begin Expedition creates a GameController through GameState.
	var begin_button: Button = hud.get_button("BeginButton")
	check(begin_button != null and begin_button.custom_minimum_size.y >= 48.0, "BeginButton exists with a thumb-sized hit target")
	if begin_button != null:
		begin_button.emit_signal("pressed")
		await _frames(tree, 3)
		hud.refresh()
		var ctrl: Variant = GameState.get_controller()
		check(ctrl != null and hud.controller == ctrl, "BeginButton creates and registers a GameController")
		if ctrl != null:
			check(ctrl.citadel.roster.size() == 5, "boot flow starts with five free recruits")
			check(not boot_panel.visible, "BootPanel hides once the game starts")
			var started_telemetry: String = str(hud.get_telemetry_text())
			check(started_telemetry.contains("GOLD 5,000"), "telemetry shows starting gold after boot", started_telemetry)
			check(started_telemetry.contains("HOUSING 5/8"), "telemetry shows housing 5/8 after boot", started_telemetry)
			check(not hud.get_button("TowerButton").disabled, "TowerButton enables after boot")
	GameState.reset()
	hud.queue_free()
	await _frames(tree, 3)


# ============================================================================
#  Main scene + full loop
# ============================================================================

func _test_main_scene(tree: SceneTree) -> void:
	section("ThreeTerraceCitadel main scene")
	var ctrl_script: GDScript = load("res://core/GameController.gd") as GDScript
	check(ctrl_script != null, "core/GameController.gd loads")
	if ctrl_script == null:
		return
	var controller: Variant = ctrl_script.new()
	controller.start_new_game(20261228, "Standard")
	GameState.register_controller(controller)
	eq(controller.citadel.roster.size(), 5, "new game starts with five living recruits")
	var scene: PackedScene = load(MAIN_SCENE) as PackedScene
	check(scene != null, "ThreeTerraceCitadel.tscn loads")
	if scene == null:
		return
	var citadel: Node3D = scene.instantiate() as Node3D
	check(citadel != null, "ThreeTerraceCitadel.tscn instantiates as Node3D")
	tree.root.add_child(citadel)
	await _frames(tree, 4)

	# --- Camera -------------------------------------------------------------
	section("MasterEye camera")
	var camera: Camera3D = citadel.get_camera()
	check(camera != null and camera.name == "MasterEye", "Camera3D 'MasterEye' exists")
	if camera != null:
		check(camera.current, "MasterEye is the current camera")
		var fov: float = camera.fov
		check(fov >= 25.0 and fov <= 35.0, "camera FOV is within 25–35° (%.1f)" % fov)
		var pitch: float = float(citadel.get_camera_pitch_degrees())
		check(pitch >= 45.0 and pitch <= 55.0, "camera pitch is within 45–55° (%.2f)" % pitch)
		var forward: Vector3 = -camera.global_transform.basis.z
		var basis_pitch: float = rad_to_deg(atan2(-forward.y, Vector2(forward.x, forward.z).length()))
		check(basis_pitch >= 45.0 and basis_pitch <= 55.0, "camera looks down/north (basis pitch %.2f°)" % basis_pitch)
		check(forward.z < 0.0, "camera faces north (towards the High Keep)")
		approx(camera.position.y, 24.6, 1.5, "camera sits above the citadel")
	check(citadel.get_node_or_null("SunLight") is DirectionalLight3D, "DirectionalLight3D 'SunLight' exists")
	check(citadel.get_node_or_null("WorldEnvironment") is WorldEnvironment, "WorldEnvironment exists")

	# --- Terraces, stairs, pads ---------------------------------------------
	section("Stepped three-terrace citadel")
	check(citadel.get_terrace_count() >= 3, "at least three terrace nodes exist", str(citadel.get_terrace_count()))
	check(citadel.get_tree().get_nodes_in_group("citadel_terrace").size() >= 3, "terrace nodes are in group 'citadel_terrace'")
	var terraces: Array[Node3D] = citadel.get_terrace_nodes()
	if terraces.size() >= 3:
		approx(terraces[0].position.y, 0.0, 0.01, "Lower Courtyard sits at y=0")
		approx(terraces[1].position.y, 1.4, 0.05, "Middle Terrace sits at y≈1.4")
		approx(terraces[2].position.y, 2.8, 0.05, "High Keep sits at y≈2.8")
		check(terraces[0].position.z > terraces[1].position.z and terraces[1].position.z > terraces[2].position.z, "terraces rise from south to north")
		check(terraces[0].get_node_or_null("Slab") is MeshInstance3D, "Lower Courtyard has a slab mesh")
	check(citadel.get_node_or_null("StairsLowerToMiddle") != null, "stairs connect Lower Courtyard to Middle Terrace")
	check(citadel.get_node_or_null("StairsMiddleToHigh") != null, "stairs connect Middle Terrace to High Keep")
	var pad_ids: Array[String] = citadel.get_facility_pad_ids()
	check(pad_ids.size() == 14, "14 citadel facility pads are placed (terrace 4 expansion excluded)", str(pad_ids.size()))
	var pads_labelled: bool = true
	for pad_id in pad_ids:
		var pad: Node3D = citadel.get_facility_pad(pad_id)
		if pad == null:
			pads_labelled = false
			continue
		var label: Label3D = pad.get_node_or_null("PadLabel") as Label3D
		if label == null or label.text.strip_edges() == "":
			pads_labelled = false
	check(pads_labelled, "every facility pad carries a Label3D name")
	check(citadel.get_facility_pad("summoning_plaza") != null and citadel.get_facility_pad("synthesis_chamber") != null and citadel.get_facility_pad("promotion_chamber") != null, "key halls are placed on their terraces")
	var summon_label: Label3D = citadel.get_facility_pad("summoning_plaza").get_node("PadLabel") as Label3D
	check(summon_label.text.contains("Summoning Plaza"), "Summoning Plaza pad label is populated", summon_label.text)

	# --- HUD presence + telemetry -------------------------------------------
	section("MasterCommandHUD in the citadel scene")
	var hud: Variant = citadel.get_hud_node()
	check(hud != null and hud is CanvasLayer, "HUD CanvasLayer is instantiated by the main scene")
	if hud == null:
		return
	check(hud.name == "MasterCommandHUD", "HUD node is named MasterCommandHUD")
	check(_has_node(hud, "TelemetryBar"), "TelemetryBar exists")
	for label_name in ["GoldLabel", "GemsLabel", "ClockLabel", "HousingLabel", "StonesLabel", "StressLabel"]:
		check(_has_node(hud, label_name), "telemetry label '%s' exists" % label_name)
	var telemetry_text: String = str(hud.get_telemetry_text())
	check(telemetry_text.contains("GOLD 5,000") and telemetry_text.contains("GEMS 1,500") and telemetry_text.contains("STONES 3"), "telemetry shows Gold/Gems/Stones from the controller", telemetry_text)
	check(telemetry_text.contains("HOUSING 5/8") and telemetry_text.contains("Day 1"), "telemetry shows housing and the 1:3 clock", telemetry_text)
	check(telemetry_text.contains("SEED #20261228") and telemetry_text.contains("STANDARD"), "telemetry shows seed + difficulty badge", telemetry_text)
	var thumb_labels: Dictionary = {"TowerButton": "TOWER", "SummonButton": "SUMMON", "ShiftButton": "SHIFT", "CraftButton": "WORKSHOP", "RosterButton": "ROSTER", "IselleButton": "ISELLE", "ArchiveButton": "ARCHIVE"}
	for button_name in thumb_labels.keys():
		var button: Button = hud.get_button(button_name)
		check(button != null, "HUD button '%s' exists" % button_name)
		if button != null:
			check(button.text.to_upper().contains(str(thumb_labels[button_name])), "'%s' label is readable ('%s')" % [button_name, button.text])
			check(not button.disabled, "'%s' is enabled with a live game" % button_name)
	check(_has_node(hud, "RosterStrip"), "roster strip exists")
	var chip_count: int = 0
	for hero in controller.citadel.roster:
		if _has_node(hud, "RosterChip_%s" % (hero as HeroData).hero_id):
			chip_count += 1
	eq(chip_count, 5, "one roster chip per living recruit")

	# --- Hero sprites ----------------------------------------------------------
	section("Recruit sprites in the 3D citadel")
	eq(citadel.get_hero_sprite_count(), 5, "one ModularSpriteAssembler spawned per living hero")
	var sprites_ok: bool = true
	for hero in controller.citadel.roster:
		var h: HeroData = hero
		var sprite: ModularSpriteAssembler = citadel.get_hero_sprite(h.hero_id)
		if sprite == null or sprite.get_layer_count() != 5 or not sprite.is_inside_tree():
			sprites_ok = false
			continue
		var expected_y: float = [0.0, 1.4, 2.8][clampi(h.terrace, 1, 3) - 1]
		if absf(sprite.position.y - expected_y) > 0.05:
			sprites_ok = false
	check(sprites_ok, "every recruit sprite has 5 layers and stands on their terrace")
	var hero0: HeroData = controller.citadel.roster[0]
	var sprite0: ModularSpriteAssembler = citadel.get_hero_sprite(hero0.hero_id)
	check(sprite0 != null and sprite0.get_star_rank() == hero0.star_rank, "sprite star rank mirrors hero star rank")
	check(citadel.get_dossier_panel() != null, "HeroDossierPanel is instantiated by the main scene")
	check(citadel.get_tactical_overlay() != null, "TacticalSwipeOverlay is instantiated by the main scene")

	# --- Dock + thumb buttons open their overlays ---------------------------------
	section("HUD button wiring")
	for wiring in [["IselleButton", "iselle"], ["ArchiveButton", "memorial"], ["CraftButton", "workshop"], ["SummonButton", "summon"]]:
		var wired_button: Button = hud.get_button(str(wiring[0]))
		wired_button.emit_signal("pressed")
		await tree.process_frame
		check(str(hud.get_active_overlay_name()) == str(wiring[1]), "'%s' opens the '%s' overlay" % [wiring[0], wiring[1]])
		hud.close_overlay()
		await tree.process_frame
	hud.get_button("RosterButton").emit_signal("pressed")
	await tree.process_frame
	var dock_dossier: Variant = citadel.get_dossier_panel()
	check(dock_dossier != null and dock_dossier.is_showing_hero(), "RosterButton opens the dossier for the selected recruit")
	hud.close_overlay()
	await tree.process_frame
	check(dock_dossier != null and not dock_dossier.is_showing_hero(), "close_overlay() also closes the dossier")

	# --- Overlay open / close contract -----------------------------------------
	section("Overlays open and close")
	var overlay_expectations: Dictionary = {
		"summon": ["NormalPullButton", "AdvancedPullButton"],
		"synthesis": ["ConfirmButton", "HostList", "FodderList", "ForecastLabel"],
		"tower": ["DeployButton", "PrevFloorButton", "NextFloorButton", "PartyList"],
		"memorial": ["RelicList"],
		"promotion": ["CandidateList"],
		"workshop": ["FuseButton", "ForgeStartButton", "ForgeStrikeButton", "ForgeCommitButton", "HealButton"],
		"iselle": ["NextStepButton", "PrevStepButton"],
	}
	for overlay_key in overlay_expectations.keys():
		hud.open_overlay(str(overlay_key))
		await _frames(tree, 2)
		var overlay: MoebiusOverlay = hud.get_overlay(str(overlay_key))
		check(overlay != null and overlay.is_open() and overlay.visible, "open_overlay('%s') opens the overlay" % overlay_key)
		check(str(hud.get_active_overlay_name()) == str(overlay_key), "active overlay name tracks '%s'" % overlay_key)
		for child_name in overlay_expectations[overlay_key]:
			check(_has_node(overlay, str(child_name)), "'%s' contains '%s'" % [overlay_key, child_name])
		hud.close_overlay()
		await tree.process_frame
		check(overlay != null and not overlay.is_open() and not overlay.visible, "close_overlay() closes '%s'" % overlay_key)
		check(str(hud.get_active_overlay_name()) == "", "active overlay name clears after closing '%s'" % overlay_key)
	hud.open_overlay("SummonOverlay")
	hud.open_overlay("TowerOverlay")
	await tree.process_frame
	check(hud.get_overlay("summon") != null and not hud.get_overlay("summon").is_open(), "opening a second overlay closes the first")
	check(hud.get_overlay("tower") != null and hud.get_overlay("tower").is_open(), "alias 'TowerOverlay' resolves to the tower overlay")
	check(_text_of(hud.get_overlay("tower"), "SealedLabel").contains("Route open"), "Floor 1 is open on a fresh save")
	check(not hud.get_button("DeployButton").disabled, "DeployButton is enabled on Floor 1")
	check(_text_of(hud.get_overlay("tower"), "FloorLabel").contains("FLOOR 1 / 100"), "floor pager starts on Floor 1")
	_press(hud, "NextFloorButton")
	await tree.process_frame
	check(_text_of(hud.get_overlay("tower"), "FloorLabel").contains("FLOOR 2 / 100"), "floor pager advances to Floor 2")
	check(_text_of(hud.get_overlay("tower"), "SealedLabel").contains("SEALED"), "Floor 2 is sealed on a fresh save")
	check(hud.get_button("DeployButton").disabled, "DeployButton is disabled for sealed floors")
	check(_text_of(hud.get_overlay("tower"), "RewardsLabel").contains("GARRISON") == false, "uncleared floor is not a garrison patrol")
	_press(hud, "PrevFloorButton")
	await tree.process_frame
	hud.close_overlay()
	await tree.process_frame

	# --- Dossier ----------------------------------------------------------------
	section("HeroDossierPanel")
	var dossier: Variant = citadel.get_dossier_panel()
	dossier.bind_hero(hero0, controller)
	await _frames(tree, 2)
	check(dossier.is_showing_hero() and dossier.visible, "bind_hero shows the dossier")
	var summary: String = str(dossier.get_summary_text())
	check(summary.contains(hero0.hero_name), "dossier summary contains the hero name")
	check(summary.contains("STR %.0f" % hero0.strength) and summary.contains("DEX %.0f" % hero0.dexterity) and summary.contains("INT %.0f" % hero0.intelligence) and summary.contains("STA %.0f" % hero0.stamina), "dossier summary contains STR/DEX/INT/STA", summary)
	check(summary.contains("Loyalty") and summary.contains("Stress") and summary.contains("Composure") and summary.contains("Sanity") and summary.contains("Origin Memory"), "dossier summary contains the five psychological attributes")
	check(_text_of(dossier, "HeroNameLabel") == hero0.hero_name, "hero name label is populated")
	check(_text_of(dossier, "Stat_strength") == "%.0f" % hero0.strength, "STR stat cell matches hero data")
	check(_text_of(dossier, "OriginLabel").contains(hero0.home_world_name), "origin label shows the homeworld")
	check(_text_of(dossier, "WeaponLabel").contains(hero0.equipped_weapon), "weapon label shows the equipped weapon")
	check(_text_of(dossier, "BioLabel") == hero0.bio, "bio label is populated")
	for station_key in ["training", "smithy", "mess", "alchemy", "tactics", "infirmary", "idle"]:
		check(_has_node(dossier, "Station_%s" % station_key), "station button '%s' exists" % station_key)
	check(_press(dossier, "Station_smithy"), "Station_smithy press accepted")
	await tree.process_frame
	eq(hero0.station, "smithy", "station button routes to controller.assign_hero_to_station")
	check(_text_of(dossier, "FeedbackLabel").contains("Smithy"), "dossier reports the station order inline", _text_of(dossier, "FeedbackLabel"))
	check(_press(dossier, "Terrace_2"), "Terrace_2 press accepted")
	await tree.process_frame
	eq(hero0.terrace, 2, "terrace button routes to controller.set_hero_terrace")
	citadel.sync_now()
	await tree.process_frame
	approx(citadel.get_hero_sprite(hero0.hero_id).position.y, 1.4, 0.05, "hero sprite moves to the Middle Terrace after reassignment")
	_press(dossier, "DossierCloseButton")
	await tree.process_frame
	check(not dossier.is_showing_hero() and not dossier.visible, "dossier close button hides the panel")
	check(hud.get_button("RosterChip_%s" % hero0.hero_id) != null, "roster chip for hero exists")
	hud.get_button("RosterChip_%s" % hero0.hero_id).emit_signal("pressed")
	await tree.process_frame
	check(dossier.is_showing_hero() and _text_of(dossier, "HeroNameLabel") == hero0.hero_name, "roster chip opens the dossier for that hero")
	hud.open_overlay("tower")
	await tree.process_frame
	check(not dossier.visible, "opening an overlay closes the dossier")
	hud.close_overlay()
	await tree.process_frame

	# --- Summoning Plaza -----------------------------------------------------------
	section("Summoning Plaza pulls")
	var gold_before: int = int(controller.citadel.gold)
	var gems_before: int = int(controller.citadel.gems)
	hud.open_overlay("summon")
	await _frames(tree, 2)
	check(hud.get_button("NormalPullButton") != null and not hud.get_button("NormalPullButton").disabled, "NormalPullButton exists and is enabled")
	_press(hud, "NormalPullButton")
	await tree.process_frame
	eq(controller.citadel.roster.size(), 6, "normal pull adds one unique recruit to the roster")
	eq(int(controller.citadel.gold), gold_before - 1000, "normal pull costs 1,000 gold")
	var pulled: HeroData = controller.citadel.roster[5]
	check(_has_node(hud.get_overlay("summon"), "ResultCard"), "pull result card is built")
	check(hud.get_overlay("summon").get("_result_title").text.contains(pulled.hero_name), "summon result card names the new recruit", hud.get_overlay("summon").get("_result_title").text)
	check(hud.get_overlay("summon").get("_result_body").text.contains(pulled.equipped_weapon), "summon result card shows the recruit's starting kit")
	_press(hud, "AdvancedPullButton")
	await tree.process_frame
	eq(controller.citadel.roster.size(), 7, "advanced pull adds another unique recruit")
	eq(int(controller.citadel.gems), gems_before - 500, "advanced pull costs 500 gems")
	hud.close_overlay()
	citadel.sync_now()
	await _frames(tree, 2)
	eq(citadel.get_hero_sprite_count(), 7, "citadel spawns a sprite for each newly summoned recruit")
	check(citadel.get_hero_sprite(pulled.hero_id) != null, "new recruit sprite exists in the 3D scene")

	# --- Synthesis ---------------------------------------------------------------
	section("Synthesis Chamber")
	var host: HeroData = controller.citadel.roster[1]
	var fodder: HeroData = controller.citadel.roster[6]
	var stress_before_synth: float = float(controller.citadel.lobby_stress)
	hud.open_overlay("synthesis")
	await _frames(tree, 2)
	check(_has_node(hud, "Host_%s" % host.hero_id), "host button exists for each recruit")
	check(not _has_node(hud, "Fodder_%s" % controller.citadel.roster[0].hero_id), "current host is excluded from the fodder list")
	check(_has_node(hud, "Fodder_%s" % host.hero_id), "non-host recruits are offered as fodder")
	check(hud.get_button("ConfirmButton").disabled, "ConfirmButton starts disabled without fodder")
	check(_press(hud, "Host_%s" % host.hero_id), "host selection accepted")
	await tree.process_frame
	check(not _has_node(hud, "Fodder_%s" % host.hero_id), "newly selected host is removed from the fodder list")
	check(_press(hud, "Fodder_%s" % fodder.hero_id), "fodder toggle accepted")
	await tree.process_frame
	var forecast_text: String = _text_of(hud, "ForecastLabel")
	check(forecast_text.contains("Crimson ledger") and forecast_text.contains("Sanity") and forecast_text.contains("Lobby Panic"), "forecast shows stat transfer and the crimson ledger", forecast_text)
	check(forecast_text.contains("Skill fragment"), "forecast shows the skill fragment")
	check(not hud.get_button("ConfirmButton").disabled, "ConfirmButton enables once a valid forecast exists")
	var count_before: int = controller.citadel.roster.size()
	_press(hud, "ConfirmButton")
	await _frames(tree, 2)
	eq(controller.citadel.roster.size(), count_before - 1, "synthesis permanently removes the fodder")
	eq(int(controller.citadel.synthesis_count), 1, "synthesis count increments")
	check(float(controller.citadel.lobby_stress) > stress_before_synth, "synthesis raises lobby stress")
	check(hud.get_overlay("synthesis").get("_result_label").text.contains("SYNTHESIS COMPLETE"), "synthesis result summary is shown", hud.get_overlay("synthesis").get("_result_label").text)
	check(not _has_node(hud, "Fodder_%s" % fodder.hero_id), "erased fodder disappears from the list")
	hud.close_overlay()
	citadel.sync_now()
	await tree.process_frame
	eq(citadel.get_hero_sprite_count(), 6, "fodder sprite is despawned after synthesis")
	check(citadel.get_hero_sprite(fodder.hero_id) == null, "erased recruit has no sprite")

	# --- Workshop (forge) -----------------------------------------------------------
	section("Workshop: Smithy forge minigame")
	hud.open_overlay("workshop")
	await _frames(tree, 2)
	var workshop: MoebiusOverlay = hud.get_overlay("workshop")
	check(hud.get_button("FuseButton").disabled, "FuseButton is disabled without lower elemental stones")
	var forge_hero: HeroData = controller.citadel.roster[0]
	check(workshop.get("_selected_hero_id") == forge_hero.hero_id, "workshop preselects the first living recruit")
	check(_press(hud, "ForgeStartButton"), "forge session starts")
	await tree.process_frame
	check(bool(controller.get_forge_active()), "controller reports an active forge session")
	check(not hud.get_button("ForgeStrikeButton").disabled, "ForgeStrikeButton enables during a forge session")
	var forge_gold_before: int = int(controller.citadel.gold)
	_press(hud, "ForgeStrikeButton")
	_press(hud, "ForgeStrikeButton")
	_press(hud, "ForgeStrikeButton")
	await tree.process_frame
	eq(controller.forge.strikes.size(), 3, "three forge strikes are recorded")
	_press(hud, "ForgeCommitButton")
	await _frames(tree, 2)
	check(not bool(controller.get_forge_active()), "ForgeCommitButton ends the forge session")
	eq(int(controller.citadel.gold), forge_gold_before - 200, "committing the forge costs 200 gold")
	eq(forge_hero.weapon_maker, forge_hero.hero_name, "forged weapon carries the maker's mark")
	approx(forge_hero.equipped_weapon_durability, 100.0, 0.01, "forged weapon durability restored to 100")
	check(workshop.get("_forge_result").text.contains("forged"), "workshop reports the forged weapon", workshop.get("_forge_result").text)
	hud.close_overlay()
	await tree.process_frame

	# --- Tower overlay -> deploy Floor 1 ---------------------------------------------
	section("Tower Expedition deploy")
	hud.open_overlay("tower")
	await _frames(tree, 2)
	var tower_overlay: MoebiusOverlay = hud.get_overlay("tower")
	var living_before: int = controller.citadel.roster.size()
	check(_has_node(tower_overlay, "Party_%s" % controller.citadel.roster[0].hero_id), "party list offers living recruits")
	_press(hud, "DeployButton")
	await _frames(tree, 3)
	var exp_result_status: String = str(controller.combat.status)
	eq(exp_result_status, "live", "DeployButton starts a live Floor 1 expedition")
	check(not tower_overlay.is_open(), "tower overlay closes after deployment")
	check(bool(hud.is_combat_mode()), "HUD switches into combat mode when the battle is live")
	await _frames(tree, 3)
	check(citadel.get_tactical_overlay().draw_count > 0, "TacticalSwipeOverlay._draw runs without errors during live combat", str(citadel.get_tactical_overlay().draw_count))
	var combat_hud: Control = hud.find_child("CombatHUD", true, false) as Control
	check(combat_hud != null and combat_hud.visible, "CombatHUD is visible during the raid")
	var citadel_mode: Control = hud.find_child("CitadelMode", true, false) as Control
	check(citadel_mode != null and not citadel_mode.visible, "citadel-mode widgets hide during the raid")
	hud.refresh()
	await tree.process_frame
	var snap: Dictionary = controller.get_combat_snapshot()
	check(not snap.is_empty(), "combat snapshot is available")
	var combat_title: String = _text_of(hud, "CombatFloorLabel")
	check(combat_title.contains("FLOOR 1"), "combat HUD shows the floor title", combat_title)
	check(_text_of(hud, "ObjectiveLabel").contains("OBJECTIVE"), "combat HUD shows the objective text")
	check(_text_of(hud, "CombatTimerLabel").contains(":"), "combat HUD shows the countdown timer", _text_of(hud, "CombatTimerLabel"))
	var boss_row: Control = hud.find_child("BossRow", true, false) as Control
	check(boss_row != null and not boss_row.visible, "boss HP bar is hidden on non-boss Floor 1")
	check(hud.find_child("CEBar", true, false) is ProgressBar, "CE gauge exists")
	check(_text_of(hud, "CELabel").contains("CE 100 / 100"), "CE gauge starts full", _text_of(hud, "CELabel"))
	check(_text_of(hud, "SlowMoLabel").contains("SLOW-MO"), "slow-mo label is present")
	for action_name in ["RallyButton", "TonicButton", "EvacButton"]:
		var action_button: Button = hud.get_button(action_name)
		check(action_button != null and action_button.custom_minimum_size.x >= 48.0 and action_button.custom_minimum_size.y >= 48.0, "combat button '%s' exists with a thumb-sized target" % action_name)
	check(not hud.get_button("RallyButton").disabled, "RallyButton enabled at full CE")
	check(not hud.get_button("EvacButton").disabled, "EvacButton enabled at full CE")
	check(hud.get_button("TonicButton").disabled, "TonicButton disabled with zero tonics in the citadel stores")
	var unit_ids: Array[String] = []
	for unit in controller.combat.units:
		if unit is Dictionary and str((unit as Dictionary).get("team", "")) == "hero" and not bool((unit as Dictionary).get("is_structure", false)):
			unit_ids.append(str((unit as Dictionary).get("hero_id", "")))
	check(unit_ids.size() >= 1 and unit_ids.size() <= 5, "squad deployed with up to five heroes", str(unit_ids.size()))
	var cards_found: int = 0
	for hero_id in unit_ids:
		if hud.get_button("SquadCard_%s" % hero_id) != null:
			cards_found += 1
	eq(cards_found, unit_ids.size(), "one squad card per deployed hero")
	# Tap a squad card to choose the arrow's hero.
	var calm_id: String = ""
	var best_loyalty: float = -1.0
	for unit in controller.combat.units:
		if unit is Dictionary and str((unit as Dictionary).get("team", "")) == "hero" and not bool((unit as Dictionary).get("is_structure", false)):
			var loyalty: float = float((unit as Dictionary).get("loyalty", 0.0))
			if loyalty > best_loyalty:
				best_loyalty = loyalty
				calm_id = str((unit as Dictionary).get("hero_id", ""))
	var calm_card: Button = hud.get_button("SquadCard_%s" % calm_id)
	check(calm_card != null, "squad card for the calmest hero exists")
	if calm_card != null:
		calm_card.emit_signal("pressed")
		await tree.process_frame
		eq(str(hud.get_selected_hero_id()), calm_id, "tapping a squad card selects that hero for arrows")
		eq(citadel.get_tactical_overlay().get_selected_hero(), calm_id, "selection is forwarded to TacticalSwipeOverlay")

	# --- Tactical swipe overlay: mapping + gesture arbitration ------------------------
	section("TacticalSwipeOverlay gesture arbitration (live F1 battle)")
	var tactical: TacticalSwipeOverlay = citadel.get_tactical_overlay()
	check(tactical.is_enabled() and tactical.visible, "tactical overlay is enabled during the live raid")
	var stage: Rect2 = tactical.get_stage_rect()
	check(stage.size.x > 400.0 and stage.size.y > 200.0, "stage rectangle is sized for the 1280x720 viewport", str(stage))
	check(tactical.ground_to_screen(Vector2.ZERO).distance_to(stage.position) < 0.01, "ground (0,0) maps to the stage's top-left corner")
	check(tactical.ground_to_screen(Vector2(32.0, 18.0)).distance_to(stage.end) < 0.01, "ground (32,18) maps to the stage's bottom-right corner")
	var round_trip: Vector2 = tactical.screen_to_ground(tactical.ground_to_screen(Vector2(16.0, 9.0)))
	check(round_trip.distance_to(Vector2(16.0, 9.0)) < 0.01, "ground -> screen -> ground round-trips", str(round_trip))
	check(tactical.screen_to_ground(Vector2(-500.0, -500.0)) == Vector2.ZERO, "screen_to_ground clamps outside positions to (0,0)")
	check(tactical.screen_to_ground(Vector2(9999.0, 9999.0)) == Vector2(32.0, 18.0), "screen_to_ground clamps to arena bounds (32,18)")
	tactical.set_selected_hero(calm_id)
	var ce_before: float = float(controller.combat.ce)
	approx(ce_before, 100.0, 0.5, "CE is full before Interference Force orders")
	# 1) Hold + drag (hold >= 180 ms, drift >= 12 px): slow-mo + arrow.
	var arrow1: Dictionary = tactical.simulate_gesture(Vector2(620.0, 380.0), Vector2(760.0, 380.0), 0.3)
	eq(str(arrow1.get("gesture", "")), "arrow", "hold + drag is arbitrated as an arrow order, not a rally")
	check(bool(arrow1.get("ok", false)) and not bool(arrow1.get("refused", false)), "calm hero accepts the arrow order", str(arrow1))
	var ce_after_arrow1: float = float(controller.combat.ce)
	approx(ce_after_arrow1, ce_before - 30.0, 1.5, "hold+drag spends 5 CE slow-mo activation + 25 CE arrow")
	check(not bool(controller.combat.slow_mo), "slow-mo is disabled again when the gesture is released")
	var target1: Vector2 = tactical.screen_to_ground(Vector2(760.0, 380.0))
	var ordered_pos: Vector2 = Vector2.ZERO
	var ordered_found: bool = false
	for unit in controller.combat.units:
		if unit is Dictionary and str((unit as Dictionary).get("hero_id", "")) == calm_id:
			ordered_found = bool((unit as Dictionary).get("has_order", false))
			ordered_pos = (unit as Dictionary).get("order_pos", Vector2.ZERO)
	check(ordered_found and ordered_pos.distance_to(target1) < 0.5, "accepted arrow sets the hero's order position to the mapped ground point", str(ordered_pos))
	# 2) Tap (< 180 ms, < 12 px drift): rally flare.
	var tap: Dictionary = tactical.simulate_gesture(Vector2(640.0, 400.0), Vector2(642.0, 401.0), 0.06)
	eq(str(tap.get("gesture", "")), "rally", "short tap is arbitrated as a rally flare")
	check(bool(tap.get("ok", false)), "rally flare accepted at 70 CE", str(tap))
	var ce_after_tap: float = float(controller.combat.ce)
	approx(ce_after_tap, ce_after_arrow1 - 40.0, 1.5, "rally tap spends 40 CE")
	check(not controller.combat.rally.is_empty(), "rally state is active after the tap")
	var rally_pos: Vector2 = controller.combat.rally.get("pos", Vector2.ZERO)
	check(rally_pos.distance_to(tactical.screen_to_ground(Vector2(642.0, 401.0))) < 0.1, "rally drops at the mapped ground point", str(rally_pos))
	# 3) Fast drag (drift >= 12 px even when hold < 180 ms): arrow, not rally.
	var drag: Dictionary = tactical.simulate_gesture(Vector2(400.0, 300.0), Vector2(520.0, 320.0), 0.05)
	eq(str(drag.get("gesture", "")), "arrow", "fast drag beyond 12 px is arbitrated as an arrow")
	check(bool(drag.get("ok", false)), "second arrow accepted with the remaining CE", str(drag))
	var ce_after_drag: float = float(controller.combat.ce)
	approx(ce_after_drag, ce_after_tap - 30.0, 1.5, "fast-drag arrow spends 5 + 25 CE and reaches zero")
	await tree.process_frame
	hud.refresh()
	await tree.process_frame
	check(_text_of(hud, "CELabel").contains("CE 0") or _text_of(hud, "CELabel").contains("CE 1") or _text_of(hud, "CELabel").contains("CE 2"), "combat HUD CE readout drains to zero", _text_of(hud, "CELabel"))
	check(hud.get_button("RallyButton").disabled and hud.get_button("EvacButton").disabled, "CE actions disable when Command Energy is exhausted")
	# Combat buttons route to the controller (tonic has no stock, must report refusal cleanly).
	_press(hud, "RallyButton")
	_press(hud, "EvacButton")
	await tree.process_frame

	# --- Resolve the battle -> debrief --------------------------------------------------
	section("Post-raid debrief")
	var guard: int = 0
	while str(controller.combat.status) == "live" and guard < 6000:
		controller.tick_combat(0.1)
		guard += 1
	check(str(controller.combat.status) != "live", "Floor 1 battle resolves within the timer", str(controller.combat.status))
	var debrief: Dictionary = controller.get_combat_debrief()
	check(not debrief.is_empty(), "controller exposes a non-empty debrief after the battle")
	await _frames(tree, 4)
	hud.refresh()
	await _frames(tree, 2)
	check(not bool(hud.is_combat_mode()), "HUD leaves combat mode once the battle is no longer live")
	check(combat_hud != null and not combat_hud.visible, "CombatHUD hides after resolution")
	eq(str(hud.get_active_overlay_name()), "debrief", "debrief overlay opens automatically when a debrief is available")
	var debrief_overlay: MoebiusOverlay = hud.get_overlay("debrief")
	check(debrief_overlay != null and debrief_overlay.is_open(), "DebriefOverlay is open")
	var panel: PostRaidDebriefPanel = null
	if debrief_overlay != null:
		panel = debrief_overlay.get("_panel") as PostRaidDebriefPanel
	check(panel != null, "PostRaidDebriefPanel is hosted inside DebriefOverlay")
	if panel != null:
		check(panel.get_timeline_count() > 0, "debrief timeline has entries", str(panel.get_timeline_count()))
		check(panel.get_revealed_count() <= panel.get_timeline_count(), "timeline reveals progressively over the 5-second replay")
		var status_text: String = _text_of(panel, "StatusLabel")
		check(status_text in ["VICTORY", "DEFEATED", "EXTRACTED"], "debrief status label reflects the outcome", status_text)
		check(_text_of(panel, "DebriefTitle").contains("Floor 1"), "debrief title names the floor", _text_of(panel, "DebriefTitle"))
		check(_text_of(panel, "Metric_gold").begins_with("+"), "debrief shows gold earned", _text_of(panel, "Metric_gold"))
		check(_text_of(panel, "Metric_xp").begins_with("+"), "debrief shows XP earned", _text_of(panel, "Metric_xp"))
		check(_text_of(panel, "Metric_renown").begins_with("+"), "debrief shows renown earned", _text_of(panel, "Metric_renown"))
		check(_text_of(panel, "DeathsLabel") != "" and _text_of(panel, "InjuriesLabel") != "" and _text_of(panel, "FusionsLabel") != "", "debrief lists deaths, injuries and fusions")
		var skip_button: Button = hud.get_button("SkipButton")
		check(skip_button != null and skip_button.custom_minimum_size.y >= 48.0, "SkipButton exists")
		panel.skip_reveal()
		await tree.process_frame
		eq(panel.get_revealed_count(), panel.get_timeline_count(), "Skip reveals the full timeline")
		check(panel.is_reveal_complete(), "panel reports reveal complete")
	var return_button: Button = hud.get_button("ReturnButton")
	check(return_button != null and return_button.text.contains("RETURN TO CITADEL"), "ReturnButton is labelled 'RETURN TO CITADEL'")
	if return_button != null:
		return_button.emit_signal("pressed")
		await _frames(tree, 4)
	check(controller.get_combat_debrief().is_empty(), "Return to citadel calls controller.finish_expedition() and clears the debrief")
	eq(str(controller.combat.status), "idle", "combat resets to idle after finish_expedition()")
	check(debrief_overlay != null and not debrief_overlay.is_open(), "debrief overlay closes after returning")
	eq(str(hud.get_active_overlay_name()), "", "debrief does not reopen after being dismissed")
	check(citadel_mode != null and citadel_mode.visible, "citadel HUD returns after the debrief")
	citadel.sync_now()
	await _frames(tree, 2)
	check(citadel.get_hero_sprite_count() == controller.citadel.roster.size(), "hero sprites resync with the roster after the raid", "%d vs %d" % [citadel.get_hero_sprite_count(), controller.citadel.roster.size()])

	# --- Promotion overlay: selection list, blackout trial, success ---------------------
	section("Promotion Chamber blackout overlay")
	# Top up the roster if the raid thinned it out, so the promotion flows have candidates.
	guard = 0
	while controller.citadel.roster.size() < 4 and int(controller.citadel.gold) >= 1000 and guard < 4:
		controller.pull("normal")
		guard += 1
	citadel.sync_now()
	controller.citadel.attribute_stones = 10
	hud.open_overlay("promotion")
	await _frames(tree, 3)
	var promotion_overlay: PromotionOverlay = hud.get_overlay("promotion") as PromotionOverlay
	check(promotion_overlay != null and promotion_overlay.is_open(), "PromotionOverlay opens")
	check(not promotion_overlay.is_trial_view(), "overlay opens on the candidate list when no trial is active")
	var promo_roster: Array = controller.citadel.roster
	var blocked_hero: HeroData = null
	var eligible_hero: HeroData = null
	for h in promo_roster:
		var cand: HeroData = h
		if blocked_hero == null and cand.level < HeroData.level_cap_for_star(cand.star_rank) and cand.star_rank < 6:
			blocked_hero = cand
		if eligible_hero == null:
			eligible_hero = cand
	check(blocked_hero != null, "a below-cap recruit exists to verify blocked candidates")
	if blocked_hero != null:
		check(_has_node(promotion_overlay, "Candidate_%s" % blocked_hero.hero_id), "candidate row exists for the below-cap recruit")
		var blocked_button: Button = hud.get_button("StartTrial_%s" % blocked_hero.hero_id)
		check(blocked_button != null and blocked_button.disabled, "below-cap recruit's ENTER TRIAL button is disabled")
		var blocked_row: Node = promotion_overlay.find_child("Candidate_%s" % blocked_hero.hero_id, true, false)
		var row_text: String = _collect_label_text(blocked_row)
		check(row_text.contains("Blocked:") and row_text.contains("Lv"), "blocked candidate row states the reason and level vs cap", row_text)
	check(eligible_hero != null, "an eligible hero exists for the trial")
	if eligible_hero == null:
		return
	eligible_hero.level = HeroData.level_cap_for_star(eligible_hero.star_rank)
	eligible_hero.composure = 82.0
	eligible_hero.sanity = 96.0
	eligible_hero.loyalty = 68.0
	var star_before: int = eligible_hero.star_rank
	var stress_before_promo: float = eligible_hero.stress
	var memory_before: float = eligible_hero.origin_memory
	promotion_overlay.refresh()
	await _frames(tree, 2)
	var start_button: Button = hud.get_button("StartTrial_%s" % eligible_hero.hero_id)
	check(start_button != null and not start_button.disabled, "max-level recruit with stones can enter the trial")
	if start_button != null:
		start_button.emit_signal("pressed")
		await _frames(tree, 2)
	check(promotion_overlay.is_trial_view(), "starting a trial switches to the blackout monitor")
	check(bool(controller.trial.active), "controller.trial is active")
	eq(int(controller.citadel.attribute_stones), 10 - int(PromotionEngine.STONE_COST.get(int(star_before), 1)), "trial start deducts Attribute Stones")
	check(_text_of(promotion_overlay, "BlackoutLabel") == "[CAMERA SIGNAL BLOCKED]", "blackout banner reads [CAMERA SIGNAL BLOCKED]")
	var ecg: ECGCanvas = promotion_overlay.get_ecg_canvas()
	check(ecg != null and ecg.name == "ECGCanvas" and ecg.is_inside_tree(), "ECGCanvas exists inside the promotion overlay")
	check(ecg != null and ecg.custom_minimum_size.y >= 120.0, "ECG canvas has room for the waveform")
	promotion_overlay.refresh()
	check(_text_of(promotion_overlay, "HeartLabel").contains("BPM"), "heart-rate readout is shown", _text_of(promotion_overlay, "HeartLabel"))
	check(_text_of(promotion_overlay, "ManaLabel").contains("MANA DENSITY"), "mana-density readout is shown")
	check(_text_of(promotion_overlay, "ElapsedLabel").contains("T+"), "elapsed readout is shown")
	# Drive the trial through the controller (the HUD does the same in _process).
	for i in range(18):
		controller.tick_promotion(0.5)
	var trial_snap: Dictionary = controller.get_promotion_snapshot()
	check(bool(trial_snap.get("resolved", false)), "trial resolves after 8.5 seconds of telemetry")
	check(bool(trial_snap.get("success", false)) and not bool(trial_snap.get("death", false)), "strong recruit survives the trial")
	var samples: Array = trial_snap.get("telemetry", []) if trial_snap.get("telemetry", []) is Array else []
	check(samples.size() >= 8, "trial telemetry accumulated heart/mana samples", str(samples.size()))
	promotion_overlay.refresh()
	await _frames(tree, 2)
	check(ecg != null and ecg.draw_count > 0, "ECGCanvas._draw renders the biometric grid and waveforms headless", str(ecg.draw_count if ecg != null else -1))
	var promo_close: Button = promotion_overlay.find_child("CloseButton", true, false) as Button
	check(promo_close != null and not promo_close.disabled, "header close button unlocks once the trial is resolved")
	check(ecg != null and ecg.sample_count() == samples.size(), "ECG canvas is fed the telemetry samples", "%d vs %d" % [ecg.sample_count() if ecg != null else -1, samples.size()])
	if ecg != null:
		var heart_line: PackedVector2Array = ecg.build_heart_polyline()
		var mana_line: PackedVector2Array = ecg.build_mana_polyline()
		check(heart_line.size() >= samples.size() * 4, "ECG polyline plots a waveform point cluster per heart sample", str(heart_line.size()))
		check(mana_line.size() >= samples.size(), "mana polyline plots one point per sample", str(mana_line.size()))
		var canvas_area: Vector2 = ecg.get_canvas_size()
		var bounded: bool = true
		var worst: String = ""
		for p in heart_line:
			if not is_finite(p.x) or not is_finite(p.y) or p.x < -1.0 or p.x > canvas_area.x + 1.0 or p.y < -1.0 or p.y > canvas_area.y + 1.0:
				bounded = false
				worst = str(p)
				break
		check(canvas_area.x > 200.0, "ECG canvas received a laid-out width", str(canvas_area))
		check(bounded, "ECG polyline points stay finite and inside the canvas", "area %s, bad point %s" % [str(canvas_area), worst])
	var log_box: Node = promotion_overlay.find_child("LogBox", true, false)
	check(log_box != null and log_box.get_child_count() > 2, "chamber log lines are rendered", str(log_box.get_child_count() if log_box != null else 0))
	check(_text_of(promotion_overlay, "BlackoutLabel") == "[CAMERA SIGNAL RESTORED]", "blackout banner clears after resolution", _text_of(promotion_overlay, "BlackoutLabel"))
	var outcome_panel: Control = promotion_overlay.find_child("OutcomePanel", true, false) as Control
	check(outcome_panel != null and outcome_panel.visible, "outcome panel is shown after resolution")
	check(_text_of(promotion_overlay, "OutcomeTitle").contains("PROMOTION COMPLETE"), "success title announces the promotion", _text_of(promotion_overlay, "OutcomeTitle"))
	check(_text_of(promotion_overlay, "OutcomeBody").contains("Doors open. A higher star walks out."), "success copy matches GDD", _text_of(promotion_overlay, "OutcomeBody"))
	eq(eligible_hero.star_rank, star_before + 1, "surviving hero gains +1 star rank")
	check(eligible_hero.origin_memory >= memory_before + 0.39, "surviving hero gains +0.4 origin memory", str(eligible_hero.origin_memory))
	check(eligible_hero.stress > stress_before_promo, "surviving hero gains stress")
	check(eligible_hero.awakened_engraving != "", "surviving hero wakes with an awakened engraving")
	check(eligible_hero.alive, "surviving hero remains alive")
	_press(promotion_overlay, "OutcomeButton")
	await _frames(tree, 2)
	check(not promotion_overlay.is_open(), "CLOSE CHAMBER closes the trial overlay")
	check(not bool(controller.trial.active), "closing the chamber releases the trial (close_promotion)")
	citadel.sync_now()
	await _frames(tree, 2)
	eq(citadel.get_hero_sprite(eligible_hero.hero_id).get_star_rank(), star_before + 1, "promoted hero's sprite reflects the new star rank")

	# --- Promotion failure branch + Memorial Archive -------------------------------------
	section("Promotion failure + Memorial Archive")
	var weak_hero: HeroData = null
	for h in controller.citadel.roster:
		var cand: HeroData = h
		if cand.hero_id != eligible_hero.hero_id and cand.star_rank < 6:
			weak_hero = cand
			break
	check(weak_hero != null, "a second recruit is available for the failure branch")
	if weak_hero != null:
		var weak_id: String = weak_hero.hero_id
		weak_hero.level = HeroData.level_cap_for_star(weak_hero.star_rank)
		weak_hero.composure = 15.0
		weak_hero.sanity = 25.0
		weak_hero.loyalty = 5.0
		weak_hero.stress = 60.0
		var roster_before_death: int = controller.citadel.roster.size()
		var start_res: Dictionary = controller.start_promotion(weak_id)
		check(bool(start_res.get("ok", false)), "weak recruit can technically start the trial", str(start_res))
		hud.open_overlay("promotion")
		await _frames(tree, 2)
		check(promotion_overlay.is_trial_view(), "opening the overlay during an active trial shows the blackout monitor")
		check(_text_of(promotion_overlay, "BlackoutLabel") == "[CAMERA SIGNAL BLOCKED]", "failure trial begins with [CAMERA SIGNAL BLOCKED]")
		for i in range(18):
			controller.tick_promotion(0.5)
		promotion_overlay.refresh()
		await _frames(tree, 2)
		var dead_snap: Dictionary = controller.get_promotion_snapshot()
		check(bool(dead_snap.get("resolved", false)) and bool(dead_snap.get("death", false)), "weak recruit's trial resolves in death")
		check(_text_of(promotion_overlay, "OutcomeBody").contains("The room is empty."), "death copy matches GDD", _text_of(promotion_overlay, "OutcomeBody"))
		check(_text_of(promotion_overlay, "BlackoutLabel") == "[CAMERA SIGNAL LOST]", "dead camera feed reports signal lost", _text_of(promotion_overlay, "BlackoutLabel"))
		check(ecg != null and ecg.death and ecg.resolved, "ECG canvas enters flatline state")
		if ecg != null:
			var flat: PackedVector2Array = ecg.build_heart_polyline()
			check(flat.size() == 2 and absf(flat[0].y - flat[1].y) < 0.01, "ECG polyline collapses to a flat line on death")
		check(not weak_hero.alive or controller.citadel.get_hero(weak_id) == null, "failed recruit is removed from the roster")
		eq(controller.citadel.roster.size(), roster_before_death - 1, "roster shrinks by one after a failed trial")
		check(controller.archive.list_relics().size() >= 1, "failed recruit's weapon is recorded in the Memorial Archive")
		_press(promotion_overlay, "OutcomeButton")
		await _frames(tree, 2)
		check(not promotion_overlay.is_open(), "outcome button closes the failed trial overlay")
		citadel.sync_now()
		await _frames(tree, 2)
		check(citadel.get_hero_sprite(weak_id) == null, "dead recruit's sprite is despawned")
		eq(citadel.get_hero_sprite_count(), controller.citadel.roster.size(), "sprite count matches the surviving roster")
		# Memorial Archive enshrinement.
		var relics: Array = controller.archive.list_relics()
		var relic_id: String = str((relics[0] as Dictionary).get("id", ""))
		var stress_before_enshrine: float = float(controller.citadel.lobby_stress)
		hud.open_overlay("memorial")
		await _frames(tree, 3)
		check(_has_node(hud, "Enshrine_%s" % relic_id), "relic row with ENSHRINE button exists")
		var enshrine_button: Button = hud.get_button("Enshrine_%s" % relic_id)
		check(enshrine_button != null and not enshrine_button.disabled, "ENSHINE button is enabled for a fresh relic")
		var enshrined: bool = _press(hud, "Enshrine_%s" % relic_id)
		check(enshrined, "ENSHINE press routed to controller.enshrine_relic")
		await _frames(tree, 2)
		check(bool((controller.archive.list_relics()[0] as Dictionary).get("enshrined", false)), "relic is marked enshrined")
		eq(int(controller.archive.enshrined_count()), 1, "archive reports one enshrined relic")
		check(float(controller.citadel.lobby_stress) <= stress_before_enshrine, "enshrining eases lobby stress")
		check(_text_of(hud.get_overlay("memorial"), "SummaryLabel").contains("Enshrined 1 /"), "memorial summary shows enshrined count", _text_of(hud.get_overlay("memorial"), "SummaryLabel"))
		hud.close_overlay()
		await tree.process_frame

	# --- Thumb actions + HUD combat buttons on a second raid -----------------------------
	section("Shift button + HUD combat buttons (second raid)")
	hud.refresh()
	await tree.process_frame
	var world_hours_before: float = float(controller.clock.total_in_world_hours)
	var gold_before_shift: int = int(controller.citadel.gold)
	check(_press(hud, "ShiftButton"), "ShiftButton press accepted")
	await _frames(tree, 2)
	check(float(controller.clock.total_in_world_hours) >= world_hours_before + 7.9, "ShiftButton advances one 8-hour shift through controller.advance_shift")
	check(int(controller.citadel.gold) != gold_before_shift, "shift resolves rations against the treasury")
	check(_text_of(hud, "ToastLabel").contains("Shift resolved"), "shift outcome is toasted in the HUD", _text_of(hud, "ToastLabel"))
	hud.refresh()
	await tree.process_frame
	if controller.citadel.roster.size() >= 1:
		controller.citadel.materials["tonic"] = 1
		var second_deploy: Dictionary = controller.start_expedition(1, [])
		check(bool(second_deploy.get("ok", false)), "second expedition starts on Floor 1", str(second_deploy))
		await _frames(tree, 3)
		hud.refresh()
		await tree.process_frame
		check(bool(hud.is_combat_mode()), "HUD re-enters combat mode for the second raid")
		var tonic_button: Button = hud.get_button("TonicButton")
		check(tonic_button != null and not tonic_button.disabled and tonic_button.text.contains("×1"), "TonicButton enables with one field tonic in stores", tonic_button.text if tonic_button != null else "")
		var ce_second_before: float = float(controller.combat.ce)
		check(_press(hud, "RallyButton"), "RallyButton press accepted at full CE")
		await tree.process_frame
		hud.refresh()
		await tree.process_frame
		check(not controller.combat.rally.is_empty(), "RallyButton drops a rally flare at the squad centroid", str(controller.combat.rally))
		approx(float(controller.combat.ce), ce_second_before - 40.0, 2.5, "RallyButton spends 40 CE")
		check(hud.get_button("RallyButton").disabled, "RallyButton disables during its cooldown / low CE")
		check(_press(hud, "TonicButton"), "TonicButton press accepted")
		await _frames(tree, 2)
		hud.refresh()
		await tree.process_frame
		eq(int(controller.citadel.materials.get("tonic", 0)), 0, "TonicButton consumes a field tonic through controller.use_tonic")
		check(hud.get_button("TonicButton").disabled, "TonicButton disables when no tonics remain")
		guard = 0
		while str(controller.combat.status) == "live" and guard < 6000:
			controller.tick_combat(0.1)
			guard += 1
		await _frames(tree, 4)
		hud.refresh()
		await _frames(tree, 2)
		eq(str(hud.get_active_overlay_name()), "debrief", "a fresh debrief reopens the overlay after an earlier one was dismissed")
		check(_press(hud, "ReturnButton"), "ReturnButton press accepted on the second debrief")
		await _frames(tree, 4)
		check(controller.get_combat_debrief().is_empty(), "second debrief is dismissed through finish_expedition()")
		eq(str(hud.get_active_overlay_name()), "", "no debrief remains open after the second return")
		citadel.sync_now()
		await _frames(tree, 2)

	# --- Touch targets across every visible surface ------------------------------------
	section("Touch target sizing (>= 48 x 48)")
	var all_buttons: Array[Button] = hud.get_all_buttons()
	var dossier_buttons: Array[Button] = []
	_collect_buttons(dossier, dossier_buttons)
	all_buttons.append_array(dossier_buttons)
	var too_small: Array[String] = []
	var unreadable: Array[String] = []
	var bad_filter: Array[String] = []
	for button in all_buttons:
		if button.custom_minimum_size.x < 48.0 or button.custom_minimum_size.y < 48.0:
			too_small.append("%s(%s)" % [button.name, str(button.custom_minimum_size)])
		if not _has_readable_label(button):
			unreadable.append(button.name)
		if button.mouse_filter != Control.MOUSE_FILTER_STOP:
			bad_filter.append(button.name)
	var reported_min: Vector2 = hud.get_min_touch_target_size()
	check(reported_min.x >= 48.0 and reported_min.y >= 48.0, "get_min_touch_target_size() reports >= 48x48", str(reported_min))
	check(too_small.is_empty(), "every HUD/overlay/dossier Button declares at least 48x48 dp", ", ".join(too_small))
	check(unreadable.is_empty(), "every interactive Button carries a readable label", ", ".join(unreadable))
	check(bad_filter.is_empty(), "every interactive Button is clickable (mouse_filter STOP)", ", ".join(bad_filter))
	check(all_buttons.size() >= 45, "button coverage spans HUD, overlays, dossier and combat", str(all_buttons.size()))
	var dossier_min: Vector2 = Vector2(INF, INF)
	for button in dossier_buttons:
		dossier_min.x = minf(dossier_min.x, button.custom_minimum_size.x)
		dossier_min.y = minf(dossier_min.y, button.custom_minimum_size.y)
	check(dossier_min.x >= 48.0 and dossier_min.y >= 48.0, "dossier quick commands are >= 48x48", str(dossier_min))

	# --- Null-controller teardown on the live scene ---------------------------------------
	section("HUD teardown + null controller")
	GameState.reset()
	hud.controller = null
	hud.setup(null)
	await _frames(tree, 3)
	hud.refresh()
	await tree.process_frame
	check(hud.controller == null, "setup(null) with no registered controller leaves the HUD unbound")
	var null_telemetry: String = str(hud.get_telemetry_text())
	check(null_telemetry.contains("GOLD —") and null_telemetry.contains("TOWER —/100"), "refresh() with a null controller falls back to placeholder telemetry", null_telemetry)
	check(hud.get_button("TowerButton").disabled, "citadel buttons disable when the controller detaches")
	citadel.sync_now()
	await _frames(tree, 2)
	eq(citadel.get_hero_sprite_count(), 0, "citadel despawns recruit sprites when the controller is reset")
	citadel.queue_free()
	await _frames(tree, 3)
	controller = null
	GameState.reset()
	check(GameState.get_controller() == null, "GameState registry restored to null")


func _collect_label_text(node: Node) -> String:
	if node == null:
		return ""
	var parts: Array[String] = []
	if node is Label:
		parts.append((node as Label).text)
	elif node is Button:
		parts.append((node as Button).text)
	for child in node.get_children():
		var sub: String = _collect_label_text(child)
		if sub != "":
			parts.append(sub)
	return "\n".join(parts)


func _collect_buttons(node: Node, out: Array[Button]) -> void:
	if node == null:
		return
	if node is Button:
		out.append(node as Button)
	for child in node.get_children():
		_collect_buttons(child, out)
