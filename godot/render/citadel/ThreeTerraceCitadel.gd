extends Node3D
## Main scene: the stepped three-terrace citadel seen through the Master's Eye
## (tilted bird's-eye camera, 50° pitch, 32° FOV, GDD Part V.3). Everything is built
## procedurally in code: terraces, stairs, pixel-textured facility pads with Label3D
## names, lights, WorldEnvironment, one ModularSpriteAssembler per living recruit, the
## Moebius Client HUD, the Hero Dossier and the Tactical Swipe overlay.

const TERRACE_Y: Array[float] = [0.0, 1.4, 2.8]
const TERRACE_NAMES: Array[String] = ["Lower Courtyard", "Middle Terrace", "High Keep"]
const TERRACE_WIDTHS: Array[float] = [23.0, 22.0, 18.0]
const TERRACE_DEPTHS: Array[float] = [7.0, 6.5, 7.0]
const TERRACE_CENTERS_Z: Array[float] = [7.5, 0.75, -6.0]
const PAD_SLOT_Z: Array[float] = [8.6, 1.3, -6.2]
const HERO_LINE_Z: Array[float] = [6.85, 3.05, -3.9]
const PAD_X_RANGES: Array[Vector2] = [Vector2(-8.0, 8.0), Vector2(-8.4, 8.4), Vector2(-6.8, 6.8)]
const TERRACE_TINTS: Array[Color] = [Color("6b5a4a"), Color("5a6478"), Color("6e7c96")]
const CAMERA_TARGET: Vector3 = Vector3(0.0, 1.6, 0.3)
const CAMERA_PITCH_DEG: float = 50.0
const CAMERA_FOV_DEG: float = 32.0
const CAMERA_DISTANCE: float = 30.0
const POLL_INTERVAL: float = 0.25

var _controller: Variant = null
var _camera: Camera3D = null
var _sun: DirectionalLight3D = null
var _world_env: WorldEnvironment = null
var _hero_root: Node3D = null
var _hero_sprites: Dictionary = {}
var _hero_sig: String = ""
var _terraces: Array[Node3D] = []
var _pads: Dictionary = {}
var _facility_order: Array[String] = []
var _pad_levels_sig: String = ""
var _hud: Variant = null
var _dossier: Variant = null
var _tactical: TacticalSwipeOverlay = null
var _dossier_layer: CanvasLayer = null
var _poll_accum: float = 0.0
var _hero_advance_accum: float = 0.0


func _ready() -> void:
	_build_environment()
	_build_camera()
	_build_terraces()
	_build_facility_pads()
	_hero_root = Node3D.new()
	_hero_root.name = "HeroSprites"
	add_child(_hero_root)
	_build_hud_nodes()
	_sync_from_controller(true)


func _process(delta: float) -> void:
	# Idle / walk style procedural animation for every living recruit.
	var step: float = minf(delta, 0.05)
	for sprite in _hero_sprites.values():
		if is_instance_valid(sprite):
			(sprite as ModularSpriteAssembler).advance(step)
	_poll_accum += delta
	if _poll_accum >= POLL_INTERVAL:
		_poll_accum = 0.0
		_sync_from_controller(false)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_ESCAPE:
		if _hud != null:
			# The blast doors stay sealed for the full 8.5 s trial.
			var trial: Variant = _controller.trial if _controller != null else null
			if _hud.get_active_overlay_name() == "promotion" and trial != null and bool(trial.active) and not bool(trial.resolved):
				return
			_hud.close_overlay()
		return
	if key_event.keycode >= KEY_1 and key_event.keycode <= KEY_9:
		if _hud == null or _controller == null or _controller.citadel == null:
			return
		var index: int = int(key_event.keycode - KEY_1)
		var roster: Variant = _controller.get_roster() if _controller.has_method("get_roster") else _controller.citadel.roster
		if roster is Array and index < (roster as Array).size():
			_hud.open_dossier(roster[index])


# --- Public inspection API (tests + tooling) ---------------------------------

func get_camera() -> Camera3D:
	return _camera


func get_camera_pitch_degrees() -> float:
	if _camera == null:
		return 0.0
	var basis_ref: Basis = _camera.global_transform.basis if _camera.is_inside_tree() else _camera.transform.basis
	var forward: Vector3 = -basis_ref.z
	return rad_to_deg(atan2(-forward.y, Vector2(forward.x, forward.z).length()))


func get_terrace_count() -> int:
	return _terraces.size()


func get_terrace_nodes() -> Array[Node3D]:
	return _terraces.duplicate()


func get_hud_node() -> Variant:
	return _hud


func get_dossier_panel() -> Variant:
	return _dossier


func get_tactical_overlay() -> TacticalSwipeOverlay:
	return _tactical


func get_hero_sprite(hero_id: String) -> ModularSpriteAssembler:
	if _hero_sprites.has(hero_id):
		return _hero_sprites[hero_id] as ModularSpriteAssembler
	return null


func get_hero_sprite_count() -> int:
	return _hero_sprites.size()


func get_facility_pad(facility_id: String) -> Node3D:
	if _pads.has(facility_id):
		return (_pads[facility_id] as Dictionary).get("node") as Node3D
	return null


func get_facility_pad_ids() -> Array[String]:
	return _facility_order.duplicate()


func sync_now() -> void:
	_sync_from_controller(true)


# --- Camera + environment ------------------------------------------------------

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0a0f16")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("93a7c6")
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"
	_world_env.environment = env
	add_child(_world_env)

	_sun = DirectionalLight3D.new()
	_sun.name = "SunLight"
	_sun.rotation_degrees = Vector3(-52.0, -34.0, 0.0)
	_sun.light_color = Color("ffe4bd")
	_sun.light_energy = 1.25
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 70.0
	add_child(_sun)

	_add_omni_light("LightSummoningPlaza", Vector3(-8.0, 1.0, 8.6), Color("38bdf8"), 1.4, 7.0)
	_add_omni_light("LightSynthesisChamber", Vector3(0.0, 1.2, 1.3), Color("a78bfa"), 1.5, 7.5)
	_add_omni_light("LightPromotionChamber", Vector3(0.0, 1.2, -6.2), Color("f43f5e"), 1.2, 7.0)
	_add_omni_light("LightCourtyardFire", Vector3(2.8, 0.4, 6.6), Color("fbbf24"), 1.0, 6.5)


func _add_omni_light(node_name: String, pos: Vector3, color: Color, energy: float, light_range: float) -> void:
	var light := OmniLight3D.new()
	light.name = node_name
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.omni_attenuation = 1.4
	add_child(light)


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "MasterEye"
	_camera.fov = CAMERA_FOV_DEG
	_camera.near = 0.5
	_camera.far = 220.0
	add_child(_camera)
	var pitch_rad: float = deg_to_rad(CAMERA_PITCH_DEG)
	var offset: Vector3 = Vector3(0.0, sin(pitch_rad), cos(pitch_rad)) * CAMERA_DISTANCE
	_camera.position = CAMERA_TARGET + offset
	_camera.look_at(CAMERA_TARGET, Vector3.UP)
	_camera.current = true


# --- Terraces + stairs ---------------------------------------------------------

func _build_terraces() -> void:
	for i in range(3):
		var terrace := Node3D.new()
		terrace.name = "Terrace_%d_%s" % [i + 1, TERRACE_NAMES[i].replace(" ", "")]
		terrace.position = Vector3(0.0, TERRACE_Y[i], TERRACE_CENTERS_Z[i])
		terrace.add_to_group("citadel_terrace")
		terrace.set_meta("terrace_index", i + 1)
		terrace.set_meta("terrace_name", TERRACE_NAMES[i])
		add_child(terrace)
		_terraces.append(terrace)
		var thickness: float = TERRACE_Y[i] + 1.0
		var width: float = TERRACE_WIDTHS[i]
		var depth: float = TERRACE_DEPTHS[i]
		# Raised stone slab whose top face sits exactly at TERRACE_Y[i].
		var slab := MeshInstance3D.new()
		slab.name = "Slab"
		var slab_mesh := BoxMesh.new()
		slab_mesh.size = Vector3(width, thickness, depth)
		slab.mesh = slab_mesh
		slab.position = Vector3(0.0, -thickness * 0.5, 0.0)
		var slab_mat := StandardMaterial3D.new()
		slab_mat.albedo_texture = _make_pixel_texture(TERRACE_TINTS[i], 32, 11 + i * 7)
		slab_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		slab_mat.uv1_scale = Vector3(width / 2.0, depth / 2.0, 1.0)
		slab_mat.roughness = 0.95
		slab_mat.metallic = 0.0
		slab.material_override = slab_mat
		terrace.add_child(slab)
		# Low rim trim so each terrace tier reads at a glance.
		var trim_color: Color = TERRACE_TINTS[i].lightened(0.28)
		_add_box(terrace, "RimNorth", Vector3(width + 0.3, 0.18, 0.22), Vector3(0.0, 0.09, -depth * 0.5), trim_color)
		_add_box(terrace, "RimSouthL", Vector3(width * 0.5 - 2.2, 0.18, 0.22), Vector3(-(width * 0.25 + 1.1), 0.09, depth * 0.5), trim_color)
		_add_box(terrace, "RimSouthR", Vector3(width * 0.5 - 2.2, 0.18, 0.22), Vector3(width * 0.25 + 1.1, 0.09, depth * 0.5), trim_color)
		_add_box(terrace, "RimWest", Vector3(0.22, 0.18, depth), Vector3(-width * 0.5, 0.09, 0.0), trim_color)
		_add_box(terrace, "RimEast", Vector3(0.22, 0.18, depth), Vector3(width * 0.5, 0.09, 0.0), trim_color)
		# Corner pillars (low-poly pixel-textured props).
		for corner in [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0)]:
			var pillar: MeshInstance3D = _add_box(terrace, "Pillar", Vector3(0.42, 1.15, 0.42), Vector3(corner.x * (width * 0.5 - 0.45), 0.575, corner.y * (depth * 0.5 - 0.45)), TERRACE_TINTS[i].lightened(0.12))
			pillar.rotation_degrees.y = 45.0
	# Stairs: Lower Courtyard -> Middle Terrace, Middle Terrace -> High Keep.
	_build_stairs("StairsLowerToMiddle", 0.0, TERRACE_Y[1], TERRACE_CENTERS_Z[1] + TERRACE_DEPTHS[1] * 0.5)
	_build_stairs("StairsMiddleToHigh", TERRACE_Y[1], TERRACE_Y[2], TERRACE_CENTERS_Z[2] + TERRACE_DEPTHS[2] * 0.5)


func _build_stairs(node_name: String, from_y: float, to_y: float, front_z: float) -> void:
	var stairs := Node3D.new()
	stairs.name = node_name
	add_child(stairs)
	var steps: int = 5
	var rise: float = (to_y - from_y) / float(steps)
	var run: float = 0.42
	var step_color: Color = Color("7d8aa1")
	for i in range(steps):
		var top_y: float = to_y - rise * float(i)
		var height: float = top_y - from_y
		if height <= 0.0:
			continue
		var step: MeshInstance3D = _add_box(stairs, "Step_%d" % i, Vector3(4.2, height, run), Vector3(0.0, from_y + height * 0.5, front_z + run * (float(i) + 0.5)), step_color.darkened(0.04 * float(i)), true, 21 + i)
		step.set_meta("step_index", i)


func _add_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, color: Color, with_texture: bool = false, seed_offset: int = 0) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	mesh_instance.position = pos
	var mat := StandardMaterial3D.new()
	if with_texture:
		mat.albedo_texture = _make_pixel_texture(color, 32, seed_offset)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		mat.uv1_scale = Vector3(maxf(1.0, size.x / 1.5), maxf(1.0, size.z / 1.5), 1.0)
	else:
		mat.albedo_color = color
	mat.roughness = 0.92
	mesh_instance.material_override = mat
	parent.add_child(mesh_instance)
	return mesh_instance


static func _make_pixel_texture(base: Color, tex_size: int, seed_offset: int) -> ImageTexture:
	## 32x32 nearest-filtered pixel stone: 2x2 tile bricks with deterministic per-pixel grain.
	var img := Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	for y in range(tex_size):
		for x in range(tex_size):
			var tile_x: int = x / 16
			var tile_y: int = y / 16
			var local_y: int = y % 16
			var local_x: int = (x + tile_y * 8) % 16
			var hash_value: int = (x * 73 + y * 151 + seed_offset * 19 + tile_x * 7 + tile_y * 13) % 23
			var shade: float = 0.86 + float(hash_value) / 23.0 * 0.26
			if local_y == 0 or local_x == 0:
				shade *= 0.66
			elif local_y == 1 or local_x == 1:
				shade *= 1.12
			img.set_pixel(x, y, Color(clampf(base.r * shade, 0.0, 1.0), clampf(base.g * shade, 0.0, 1.0), clampf(base.b * shade, 0.0, 1.0), 1.0))
	return ImageTexture.create_from_image(img)


# --- Facility pads ---------------------------------------------------------------

func _load_facilities() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var path: String = "res://data/facilities.json"
	if not FileAccess.file_exists(path):
		return out
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return out
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return out
	var raw: Variant = (parsed as Dictionary).get("facilities", [])
	if raw is Array:
		for entry in raw:
			if entry is Dictionary:
				out.append(entry)
	return out


func _build_facility_pads() -> void:
	var facilities: Array[Dictionary] = _load_facilities()
	var pads_root := Node3D.new()
	pads_root.name = "FacilityPads"
	add_child(pads_root)
	for terrace_index in range(1, 4):
		var terrace_facilities: Array[Dictionary] = []
		for entry in facilities:
			if int(entry.get("terrace", 0)) == terrace_index and not bool(entry.get("expansion_only", false)):
				terrace_facilities.append(entry)
		var count: int = terrace_facilities.size()
		if count == 0:
			continue
		var x_range: Vector2 = PAD_X_RANGES[terrace_index - 1]
		for i in range(count):
			var entry: Dictionary = terrace_facilities[i]
			var facility_id: String = str(entry.get("id", "facility_%d" % i))
			var display_name: String = str(entry.get("name", UiKit._prettify(facility_id)))
			var t: float = 0.5 if count == 1 else float(i) / float(count - 1)
			var x: float = lerpf(x_range.x, x_range.y, t)
			var pad_pos := Vector3(x, TERRACE_Y[terrace_index - 1], PAD_SLOT_Z[terrace_index - 1])
			_create_pad(pads_root, facility_id, display_name, pad_pos, UiKit.facility_tone(facility_id))
			_facility_order.append(facility_id)


func _create_pad(parent: Node3D, facility_id: String, display_name: String, pad_pos: Vector3, tone: Color) -> void:
	var pad := Node3D.new()
	pad.name = "Pad_%s" % facility_id
	pad.position = pad_pos
	pad.add_to_group("facility_pad")
	pad.set_meta("facility_id", facility_id)
	parent.add_child(pad)
	# Platform + hall + roof + beacon are boxes; materials are re-tinted from the live level.
	var platform: MeshInstance3D = _add_box(pad, "Platform", Vector3(2.5, 0.14, 1.9), Vector3(0.0, 0.07, 0.0), tone.darkened(0.7))
	var hall: MeshInstance3D = _add_box(pad, "Hall", Vector3(1.75, 1.0, 1.3), Vector3(0.0, 0.57, 0.0), tone.darkened(0.55))
	var roof: MeshInstance3D = _add_box(pad, "Roof", Vector3(2.0, 0.14, 1.55), Vector3(0.0, 1.14, 0.0), tone.darkened(0.3))
	var beacon: MeshInstance3D = _add_box(pad, "Beacon", Vector3(0.34, 0.44, 0.34), Vector3(0.0, 1.43, 0.0), tone.lightened(0.2))
	var beacon_mat: StandardMaterial3D = beacon.material_override as StandardMaterial3D
	if beacon_mat != null:
		beacon_mat.emission_enabled = true
		beacon_mat.emission = tone
		beacon_mat.emission_energy_multiplier = 1.6
	var label := Label3D.new()
	label.name = "PadLabel"
	label.text = display_name
	label.font_size = 56
	label.pixel_size = 0.0064
	label.position = Vector3(0.0, 2.15, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	label.outline_size = 10
	label.outline_modulate = Color(UiKit.OBSIDIAN, 0.95)
	label.modulate = tone.lightened(0.3)
	label.no_depth_test = true
	pad.add_child(label)
	_pads[facility_id] = {
		"node": pad,
		"platform_mat": platform.material_override,
		"hall_mat": hall.material_override,
		"roof_mat": roof.material_override,
		"beacon": beacon,
		"label": label,
		"name": display_name,
		"tone": tone,
	}


func _update_pad_levels(facilities: Dictionary) -> void:
	var parts: Array[String] = []
	for facility_id in _facility_order:
		parts.append("%s:%d" % [facility_id, int(facilities.get(facility_id, 0))])
	var signature: String = "|".join(parts)
	if signature == _pad_levels_sig:
		return
	_pad_levels_sig = signature
	for facility_id in _facility_order:
		var pad: Dictionary = _pads[facility_id]
		var level: int = int(facilities.get(facility_id, 0))
		var built: bool = level > 0
		var tone: Color = pad["tone"]
		(pad["platform_mat"] as StandardMaterial3D).albedo_color = tone.darkened(0.72) if built else Color("20262f")
		(pad["hall_mat"] as StandardMaterial3D).albedo_color = tone.darkened(0.52) if built else Color("2a313c")
		(pad["roof_mat"] as StandardMaterial3D).albedo_color = tone.darkened(0.28) if built else Color("323a47")
		(pad["beacon"] as MeshInstance3D).visible = built
		var label: Label3D = pad["label"]
		label.text = str(pad["name"])
		if built:
			# Higher hall levels glow brighter so upgrades read from the bird's-eye view.
			label.modulate = tone.lightened(0.28 + 0.05 * float(mini(level, 5)))
		else:
			label.modulate = Color(0.46, 0.52, 0.6)


# --- HUD + dossier + tactical overlay ------------------------------------------------

func _build_hud_nodes() -> void:
	var hud_path: String = "res://ui/hud/MasterCommandHUD.tscn"
	if ResourceLoader.exists(hud_path):
		var packed: PackedScene = load(hud_path) as PackedScene
		if packed != null:
			_hud = packed.instantiate()
			_hud.name = "MasterCommandHUD"
			add_child(_hud)
	# Tactical swipe layer sits above the 3D scene but below the HUD.
	var tactical_layer := CanvasLayer.new()
	tactical_layer.name = "TacticalLayer"
	tactical_layer.layer = 10
	add_child(tactical_layer)
	_tactical = TacticalSwipeOverlay.new()
	_tactical.name = "TacticalSwipeOverlay"
	tactical_layer.add_child(_tactical)
	# Dossier layer sits just above the HUD layer so the slide-out card wins focus.
	_dossier_layer = CanvasLayer.new()
	_dossier_layer.name = "DossierLayer"
	_dossier_layer.layer = 21
	add_child(_dossier_layer)
	var dossier_path: String = "res://ui/dossier/HeroDossierPanel.tscn"
	if ResourceLoader.exists(dossier_path):
		var dossier_packed: PackedScene = load(dossier_path) as PackedScene
		if dossier_packed != null:
			_dossier = dossier_packed.instantiate()
			_dossier.name = "DossierPanel"
			_dossier_layer.add_child(_dossier)
	if _hud != null:
		if _dossier != null:
			_hud.attach_dossier(_dossier)
		_hud.attach_tactical_overlay(_tactical)
		_hud.setup(_controller)


func _sync_from_controller(force: bool) -> void:
	var registered: Variant = GameState.get_controller()
	if registered != _controller:
		_controller = registered
		force = true
		if _tactical != null:
			_tactical.setup(_controller)
		if _dossier != null:
			_dossier.controller = _controller
		if _hud != null:
			_hud.setup(_controller)
	if _controller == null or _controller.citadel == null:
		if force or not _hero_sprites.is_empty():
			_clear_hero_sprites()
			_hero_sig = ""
			_update_pad_levels({})
		return
	var cit: Variant = _controller.citadel
	var roster: Array[HeroData] = []
	for h in cit.roster:
		if h is HeroData and (h as HeroData).alive:
			roster.append(h as HeroData)
	_sync_hero_sprites(roster, force)
	var facilities: Dictionary = cit.facilities if cit.facilities is Dictionary else {}
	_update_pad_levels(facilities)


func _hero_signature(roster: Array[HeroData]) -> String:
	var parts: Array[String] = []
	for h in roster:
		parts.append("%s:%d:%d:%d" % [h.hero_id, h.star_rank, h.terrace, h.level])
	return "|".join(parts)


func _sync_hero_sprites(roster: Array[HeroData], force: bool) -> void:
	var signature: String = _hero_signature(roster)
	if not force and signature == _hero_sig:
		return
	_hero_sig = signature
	var living_ids: Array[String] = []
	for h in roster:
		living_ids.append(h.hero_id)
	# Despawn sprites of heroes who died, were synthesized or were dispatched.
	for hero_id in _hero_sprites.keys():
		if not living_ids.has(str(hero_id)):
			var dead_sprite: ModularSpriteAssembler = _hero_sprites[hero_id]
			_hero_sprites.erase(hero_id)
			if is_instance_valid(dead_sprite):
				dead_sprite.queue_free()
	# Group by terrace to spread sprites in front of that terrace's facility pads.
	var by_terrace: Dictionary = {1: [], 2: [], 3: []}
	for h in roster:
		var terrace: int = clampi(h.terrace, 1, 3)
		(by_terrace[terrace] as Array).append(h)
	for terrace in [1, 2, 3]:
		var group: Array = by_terrace[terrace]
		var count: int = group.size()
		for i in range(count):
			var hero: HeroData = group[i]
			var sprite: ModularSpriteAssembler = _hero_sprites.get(hero.hero_id) as ModularSpriteAssembler
			if sprite == null or not is_instance_valid(sprite):
				sprite = ModularSpriteAssembler.new()
				sprite.name = "HeroSprite_%s" % hero.hero_id
				sprite.add_to_group("hero_sprite")
				sprite.set_meta("hero_id", hero.hero_id)
				_hero_root.add_child(sprite)
				sprite.setup_from_hero(hero)
				_hero_sprites[hero.hero_id] = sprite
			else:
				sprite.set_star_rank(hero.star_rank)
				if sprite.get_hero_id() != hero.hero_id:
					sprite.setup_from_hero(hero)
			var spacing: float = 2.3
			var x: float = (float(i) - float(count - 1) * 0.5) * spacing
			var half_width: float = TERRACE_WIDTHS[terrace - 1] * 0.5 - 1.2
			x = clampf(x, -half_width, half_width)
			sprite.position = Vector3(x, TERRACE_Y[terrace - 1], HERO_LINE_Z[terrace - 1] - float(i % 2) * 0.35)
			sprite.set_state("idle")


func _clear_hero_sprites() -> void:
	for hero_id in _hero_sprites.keys():
		var sprite: ModularSpriteAssembler = _hero_sprites[hero_id]
		if is_instance_valid(sprite):
			sprite.queue_free()
	_hero_sprites.clear()
