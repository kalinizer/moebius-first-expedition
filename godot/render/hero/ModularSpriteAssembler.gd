class_name ModularSpriteAssembler
extends Node3D
## Builds one 2.5D recruit from five stacked billboard layers (Body/Armor, Head/Hair,
## Main-Hand, Off-Hand, Aura). Every layer is a QuadMesh sharing the palette-swap
## billboard shader; the pixel atlas is generated once in code and recoloured per hero
## through a 16x1 palette LUT built from HeroData.visual_dna.

const ANIM_STATES: Array[String] = ["idle", "walk", "attack", "block", "hit", "death", "weapon_swing"]
const LAYER_NAMES: Array[String] = ["BodyArmor", "HeadHair", "MainHand", "OffHand", "Aura"]
const LAYER_COUNT: int = 5
const SHADER_PATH: String = "res://render/shaders/billboard_palette.gdshader"

const CELL_SIZE: int = 32
const ATLAS_COLS: int = 8
const ATLAS_ROWS: int = 5
const QUAD_SIZE: float = 1.36
const QUAD_CENTER_Y: float = 0.68

# Palette indices stored in the atlas red channel.
const IDX_OUTLINE: int = 1
const IDX_SKIN: int = 2
const IDX_SKIN_SHADOW: int = 3
const IDX_HAIR: int = 4
const IDX_HAIR_SHADOW: int = 5
const IDX_CLOTH: int = 6
const IDX_CLOTH_2: int = 7
const IDX_METAL: int = 8
const IDX_METAL_DARK: int = 9
const IDX_LEATHER: int = 10
const IDX_GOLD: int = 11
const IDX_ACCENT: int = 12
const IDX_EYE: int = 13
const IDX_AURA: int = 14
const IDX_HIGHLIGHT: int = 15

# Layer depth offsets (towards the camera side, +Z) prevent coplanar z-fighting.
# Order: Body/Armor, Head/Hair, Main-Hand, Off-Hand, Aura (furthest back).
const LAYER_Z_BY_INDEX: Array[float] = [0.012, 0.024, 0.036, 0.048, 0.0]

const SKIN_TONES: Array[Color] = [Color("f1c7a3"), Color("d9a066"), Color("a8714a"), Color("7a4b32"), Color("f5d6c0")]
const HAIR_TONES: Array[Color] = [Color("3b2a20"), Color("1c1c22"), Color("d9a441"), Color("b33a3a"), Color("cfd6e0"), Color("7c5cbf")]

static var _atlas_cache: ImageTexture = null
static var _shader_cache: Shader = null

var _layers: Array[MeshInstance3D] = []
var _materials: Array[ShaderMaterial] = []
var _built: bool = false
var _state: String = "idle"
var _anim_time: float = 0.0
var _flash: float = 0.0
var _star_rank: int = 1
var _hero_id: String = ""
var _body_variant: int = 0
var _hair_variant: int = 0
var _weapon_variant: int = 0
var _offhand_variant: int = 0
var _aura_variant: int = 0


func _ready() -> void:
	_ensure_built()
	_apply_pose()


## Configures palette, look variants and star rank from a HeroData record.
func setup_from_hero(hero: HeroData) -> void:
	_ensure_built()
	if hero == null:
		return
	_hero_id = hero.hero_id
	_state = "idle"
	_anim_time = 0.0
	_flash = 0.0
	var dna: Dictionary = hero.visual_dna if hero.visual_dna is Dictionary else {}
	var look: Dictionary = dna.get("look", {}) if dna.get("look", {}) is Dictionary else {}
	var seed_int: int = absi(hash(hero.hero_id + hero.hero_name))
	_body_variant = _variant_or(look.get("body", -1), seed_int, 0, 5)
	_hair_variant = _variant_or(look.get("hair", -1), seed_int, 1, 5)
	_aura_variant = _variant_or(look.get("mark", -1), seed_int, 2, 5)
	_offhand_variant = _variant_or(look.get("mark", -1), seed_int + 3, 3, 5)
	match hero.archetype:
		"ranged":
			_weapon_variant = 1
		"magic":
			_weapon_variant = 2
		"support":
			_weapon_variant = 3
		_:
			_weapon_variant = 4 if hero.star_rank >= 4 else 0
	var lut: ImageTexture = _make_palette_texture(hero, seed_int)
	var atlas: ImageTexture = _get_shared_atlas()
	for i in range(_layers.size()):
		var mat: ShaderMaterial = _materials[i]
		mat.set_shader_parameter("sprite_atlas", atlas)
		mat.set_shader_parameter("palette_lut", lut)
		mat.set_shader_parameter("backward_tilt_rad", 0.0)
		mat.set_shader_parameter("flash_white", 0.0)
		mat.set_shader_parameter("uv_rect", _cell_rect(i))
	set_star_rank(hero.star_rank)
	_apply_pose()


func set_state(state: String) -> void:
	if not ANIM_STATES.has(state):
		return
	_state = state
	_anim_time = 0.0
	_apply_pose()


func advance(delta: float) -> void:
	var step: float = maxf(delta, 0.0)
	_anim_time += step
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - step * 3.5)
		_push_flash()
	_apply_pose()


func get_state() -> String:
	return _state


func get_layer_count() -> int:
	_ensure_built()
	return _layers.size()


func get_hero_id() -> String:
	return _hero_id


func get_star_rank() -> int:
	return _star_rank


func get_flash() -> float:
	return _flash


func get_layer(index: int) -> MeshInstance3D:
	_ensure_built()
	if index < 0 or index >= _layers.size():
		return null
	return _layers[index]


func get_layer_names() -> Array[String]:
	return LAYER_NAMES.duplicate()


## 0..1 white hit-flash driven by the shader's flash_white uniform.
func set_flash(value: float) -> void:
	_ensure_built()
	_flash = clampf(value, 0.0, 1.0)
	_push_flash()


## Adds glow, scale and the aura layer as star rank rises (1..7).
func set_star_rank(star: int) -> void:
	_ensure_built()
	_star_rank = clampi(star, 1, 7)
	var scale_value: float = 1.0 + 0.045 * float(_star_rank - 1)
	basis = Basis.IDENTITY.scaled(Vector3.ONE * scale_value)
	var glow: float = 0.10 * float(_star_rank - 1)
	for i in range(_materials.size()):
		var layer_glow: float = glow + (0.35 if i == 4 else 0.0) + (0.12 if _star_rank >= 4 and i == 2 else 0.0)
		_materials[i].set_shader_parameter("glow", layer_glow)
	if _layers.size() >= 5:
		_layers[4].visible = _star_rank >= 2


func _push_flash() -> void:
	for mat in _materials:
		mat.set_shader_parameter("flash_white", _flash)


func _variant_or(raw: Variant, seed_int: int, salt: int, modulus: int) -> int:
	var parsed: int = -1
	if raw is int or raw is float:
		parsed = int(raw)
	if parsed < 0:
		parsed = int(floor(float(seed_int) / pow(7.0, float(salt)))) % modulus
	return absi(parsed) % modulus


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	if _shader_cache == null:
		_shader_cache = load(SHADER_PATH) as Shader
	var atlas: ImageTexture = _get_shared_atlas()
	var fallback_lut: ImageTexture = _make_fallback_palette()
	for i in range(LAYER_COUNT):
		var mat := ShaderMaterial.new()
		mat.shader = _shader_cache
		mat.set_shader_parameter("sprite_atlas", atlas)
		mat.set_shader_parameter("palette_lut", fallback_lut)
		mat.set_shader_parameter("backward_tilt_rad", 0.0)
		mat.set_shader_parameter("flash_white", 0.0)
		mat.set_shader_parameter("glow", 0.0)
		mat.set_shader_parameter("layer_alpha", 1.0)
		mat.set_shader_parameter("uv_rect", _cell_rect(i))
		var quad := QuadMesh.new()
		quad.size = Vector2(QUAD_SIZE, QUAD_SIZE)
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.name = "Layer_%s" % LAYER_NAMES[i]
		mesh_instance.mesh = quad
		mesh_instance.material_override = mat
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh_instance.position = Vector3(0.0, QUAD_CENTER_Y, LAYER_Z_BY_INDEX[i])
		add_child(mesh_instance)
		_layers.append(mesh_instance)
		_materials.append(mat)
	if _layers.size() >= 5:
		_layers[4].visible = _star_rank >= 2


func _cell_rect(layer_index: int) -> Vector4:
	var col: int = 0
	var row: int = 0
	match layer_index:
		0:
			col = _body_variant
			row = 0
		1:
			col = _hair_variant
			row = 1
		2:
			col = _weapon_variant
			row = 2
		3:
			col = _offhand_variant
			row = 3
		_:
			col = _aura_variant
			row = 4
	return Vector4(float(col) / float(ATLAS_COLS), float(row) / float(ATLAS_ROWS), 1.0 / float(ATLAS_COLS), 1.0 / float(ATLAS_ROWS))


func _apply_pose() -> void:
	if _layers.size() < 5:
		return
	var t: float = _anim_time
	var body_offset: Vector2 = Vector2.ZERO
	var head_offset: Vector2 = Vector2.ZERO
	var main_offset: Vector2 = Vector2.ZERO
	var off_offset: Vector2 = Vector2.ZERO
	var aura_offset: Vector2 = Vector2.ZERO
	var y_scale: float = 1.0
	var aura_alpha: float = 1.0
	match _state:
		"idle":
			body_offset.y = sin(t * 2.4) * 0.03
			head_offset.y = sin(t * 2.4 + 0.35) * 0.035
			aura_offset.y = body_offset.y * 0.5
		"walk":
			var stride: float = sin(t * 9.5)
			body_offset = Vector2(stride * 0.04, absf(stride) * 0.085)
			head_offset = Vector2(stride * 0.03, body_offset.y + 0.01)
			main_offset = Vector2(stride * 0.08, -absf(stride) * 0.03)
			off_offset = Vector2(-stride * 0.07, absf(stride) * 0.02)
		"attack":
			var attack_k: float = clampf(t / 0.28, 0.0, 1.0)
			var thrust: float = sin(attack_k * PI)
			body_offset = Vector2(thrust * 0.12, -thrust * 0.02)
			head_offset = Vector2(thrust * 0.10, 0.0)
			main_offset = Vector2(thrust * 0.24, thrust * 0.10)
			off_offset = Vector2(-thrust * 0.06, 0.0)
		"block":
			body_offset = Vector2(-0.04, -0.03)
			head_offset = Vector2(-0.03, -0.03)
			off_offset = Vector2(0.20, 0.10)
			main_offset = Vector2(-0.05, -0.02)
		"hit":
			var jitter: float = sin(t * 52.0) * 0.075 * maxf(0.0, 1.0 - t * 2.4)
			body_offset = Vector2(-0.09 * maxf(0.0, 1.0 - t * 3.0) + jitter, 0.0)
			head_offset = Vector2(body_offset.x * 1.2, jitter * 0.6)
			main_offset = Vector2(jitter * 1.4, 0.0)
			off_offset = Vector2(jitter * 1.4, 0.0)
		"death":
			var fall_k: float = clampf(t / 0.45, 0.0, 1.0)
			y_scale = 1.0 - fall_k * 0.82
			body_offset = Vector2(fall_k * 0.10, 0.0)
			head_offset = Vector2(fall_k * 0.16, 0.0)
			main_offset = Vector2(fall_k * 0.22, -fall_k * 0.04)
			off_offset = Vector2(-fall_k * 0.12, 0.0)
			aura_alpha = 1.0 - fall_k
		"weapon_swing":
			var swing_k: float = clampf(t / 0.34, 0.0, 1.0)
			var arc: float = sin(swing_k * TAU)
			body_offset = Vector2(arc * 0.08, 0.0)
			head_offset = Vector2(arc * 0.06, 0.0)
			main_offset = Vector2(arc * 0.30, sin(swing_k * PI) * 0.22 - 0.05)
			off_offset = Vector2(-arc * 0.05, 0.0)
	var offsets: Array[Vector2] = [body_offset, head_offset, main_offset, off_offset, aura_offset]
	for i in range(5):
		_layers[i].position = Vector3(offsets[i].x, QUAD_CENTER_Y + offsets[i].y, LAYER_Z_BY_INDEX[i])
		_layers[i].scale = Vector3(1.0, y_scale, 1.0)
	_materials[4].set_shader_parameter("layer_alpha", clampf(aura_alpha, 0.0, 1.0))


# --- Palette + atlas generation ---------------------------------------------

func _make_fallback_palette() -> ImageTexture:
	var colors: Array[Color] = _palette_from_seed(0, false)
	return _palette_texture(colors)


func _make_palette_texture(hero: HeroData, seed_int: int) -> ImageTexture:
	var dna: Dictionary = hero.visual_dna if hero.visual_dna is Dictionary else {}
	var raw: Variant = dna.get("palette", [])
	var colors: Array[Color] = _palette_from_seed(seed_int, true)
	if raw is Array and raw.size() >= 1:
		var primary: Color = UiKit.parse_hex(raw[0], colors[IDX_CLOTH])
		var secondary: Color = UiKit.parse_hex(raw[1], primary.darkened(0.35)) if raw.size() >= 2 else primary.darkened(0.35)
		var accent: Color = UiKit.parse_hex(raw[2], Color("38bdf8")) if raw.size() >= 3 else Color("38bdf8")
		var aura: Color = UiKit.parse_hex(raw[3], Color("fbbf24")) if raw.size() >= 4 else Color("fbbf24")
		colors[IDX_CLOTH] = primary
		colors[IDX_CLOTH_2] = secondary
		colors[IDX_ACCENT] = accent
		colors[IDX_AURA] = aura
	return _palette_texture(colors)


func _palette_from_seed(seed_int: int, vary_skin: bool) -> Array[Color]:
	var hue: float = float(seed_int % 360) / 360.0
	var primary: Color = Color.from_hsv(hue, 0.52, 0.82)
	var secondary: Color = Color.from_hsv(fmod(hue + 0.08, 1.0), 0.58, 0.48)
	var skin: Color = SKIN_TONES[seed_int % SKIN_TONES.size()] if vary_skin else SKIN_TONES[0]
	var hair: Color = HAIR_TONES[int(floor(float(seed_int) / 5.0)) % HAIR_TONES.size()] if vary_skin else HAIR_TONES[0]
	var colors: Array[Color] = []
	colors.resize(16)
	colors[0] = Color(0.0, 0.0, 0.0, 1.0)
	colors[IDX_OUTLINE] = Color("0e1218")
	colors[IDX_SKIN] = skin
	colors[IDX_SKIN_SHADOW] = skin.darkened(0.3)
	colors[IDX_HAIR] = hair
	colors[IDX_HAIR_SHADOW] = hair.darkened(0.38)
	colors[IDX_CLOTH] = primary
	colors[IDX_CLOTH_2] = secondary
	colors[IDX_METAL] = Color("cbd5e1")
	colors[IDX_METAL_DARK] = Color("64748b")
	colors[IDX_LEATHER] = Color("8b5e3c")
	colors[IDX_GOLD] = Color("fbbf24")
	colors[IDX_ACCENT] = Color("38bdf8")
	colors[IDX_EYE] = Color("11161f")
	colors[IDX_AURA] = Color("fbbf24")
	colors[IDX_HIGHLIGHT] = Color("f8fafc")
	return colors


func _palette_texture(colors: Array[Color]) -> ImageTexture:
	var img := Image.create(16, 1, false, Image.FORMAT_RGBA8)
	for i in range(16):
		img.set_pixel(i, 0, colors[i] if i < colors.size() else Color.BLACK)
	return ImageTexture.create_from_image(img)


static func _mask_value(index: int) -> float:
	## `sprite_atlas` is declared `source_color`, so sampling decodes sRGB -> linear.
	## Pre-encode the linear palette coordinate (index + 0.5) / 16 so that after
	## decoding `mask.r` lands exactly on texel `index` of the 16x1 palette LUT.
	var linear: float = (float(index) + 0.5) / 16.0
	var encoded: float = linear * 12.92 if linear <= 0.0031308 else 1.055 * pow(linear, 1.0 / 2.4) - 0.055
	return clampf(encoded, 0.0, 1.0)


static func _get_shared_atlas() -> ImageTexture:
	if _atlas_cache != null:
		return _atlas_cache
	var img := Image.create(CELL_SIZE * ATLAS_COLS, CELL_SIZE * ATLAS_ROWS, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for variant in range(ATLAS_ROWS):
		_draw_body(img, variant, variant)
		_draw_head(img, variant, variant)
		_draw_weapon(img, variant, variant)
		_draw_offhand(img, variant, variant)
		_draw_aura(img, variant, variant)
	_atlas_cache = ImageTexture.create_from_image(img)
	return _atlas_cache


static func _plot(img: Image, cell_col: int, cell_row: int, x: int, y: int, index: int) -> void:
	if x < 0 or y < 0 or x >= CELL_SIZE or y >= CELL_SIZE:
		return
	var v: float = _mask_value(index)
	img.set_pixel(cell_col * CELL_SIZE + x, cell_row * CELL_SIZE + y, Color(v, v, v, 1.0))


static func _fill(img: Image, cell_col: int, cell_row: int, x: int, y: int, w: int, h: int, index: int) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			_plot(img, cell_col, cell_row, xx, yy, index)


static func _draw_body(img: Image, col: int, variant: int) -> void:
	var row: int = 0
	# Legs + boots shared by every variant.
	for leg_x in [11, 17]:
		_fill(img, col, row, leg_x, 21, 4, 8, IDX_CLOTH_2)
		_plot(img, col, row, leg_x - 1, 22, IDX_OUTLINE)
		_plot(img, col, row, leg_x - 1, 26, IDX_OUTLINE)
		_plot(img, col, row, leg_x + 4, 22, IDX_OUTLINE)
		_plot(img, col, row, leg_x + 4, 26, IDX_OUTLINE)
		_fill(img, col, row, leg_x - 1, 29, 6, 2, IDX_LEATHER)
		_fill(img, col, row, leg_x - 1, 31, 6, 1, IDX_OUTLINE)
	_fill(img, col, row, 11, 27, 4, 2, IDX_METAL_DARK)
	_fill(img, col, row, 17, 27, 4, 2, IDX_METAL_DARK)
	match variant:
		0:
			# Padded tunic + light cuirass.
			_fill(img, col, row, 10, 12, 12, 9, IDX_CLOTH)
			_fill(img, col, row, 12, 13, 8, 6, IDX_METAL)
			_fill(img, col, row, 15, 13, 2, 6, IDX_METAL_DARK)
			_fill(img, col, row, 8, 12, 4, 3, IDX_METAL)
			_fill(img, col, row, 20, 12, 4, 3, IDX_METAL)
			_plot(img, col, row, 8, 15, IDX_OUTLINE)
			_plot(img, col, row, 23, 15, IDX_OUTLINE)
			_fill(img, col, row, 10, 20, 12, 2, IDX_GOLD)
			_fill(img, col, row, 9, 12, 1, 9, IDX_OUTLINE)
			_fill(img, col, row, 22, 12, 1, 9, IDX_OUTLINE)
		1:
			# Heavy plate with oversized pauldrons.
			_fill(img, col, row, 10, 11, 12, 10, IDX_METAL)
			_fill(img, col, row, 13, 12, 6, 8, IDX_METAL_DARK)
			_fill(img, col, row, 7, 10, 6, 4, IDX_METAL)
			_fill(img, col, row, 19, 10, 6, 4, IDX_METAL)
			_fill(img, col, row, 7, 13, 6, 1, IDX_METAL_DARK)
			_fill(img, col, row, 19, 13, 6, 1, IDX_METAL_DARK)
			_fill(img, col, row, 10, 15, 12, 1, IDX_GOLD)
			_fill(img, col, row, 9, 21, 5, 4, IDX_CLOTH)
			_fill(img, col, row, 18, 21, 5, 4, IDX_CLOTH)
			_fill(img, col, row, 10, 20, 12, 1, IDX_OUTLINE)
			_fill(img, col, row, 9, 11, 1, 10, IDX_OUTLINE)
			_fill(img, col, row, 22, 11, 1, 10, IDX_OUTLINE)
		2:
			# Long robe with a gilded stole.
			_fill(img, col, row, 10, 11, 12, 17, IDX_CLOTH)
			_fill(img, col, row, 8, 20, 16, 8, IDX_CLOTH)
			_fill(img, col, row, 8, 28, 16, 1, IDX_OUTLINE)
			_fill(img, col, row, 15, 11, 2, 17, IDX_GOLD)
			_fill(img, col, row, 8, 23, 16, 1, IDX_GOLD)
			_fill(img, col, row, 7, 11, 4, 3, IDX_CLOTH_2)
			_fill(img, col, row, 21, 11, 4, 3, IDX_CLOTH_2)
			_fill(img, col, row, 14, 15, 4, 4, IDX_ACCENT)
			_fill(img, col, row, 9, 12, 1, 10, IDX_OUTLINE)
			_fill(img, col, row, 22, 12, 1, 10, IDX_OUTLINE)
		3:
			# Ranger cloak and leather harness.
			_fill(img, col, row, 10, 12, 12, 13, IDX_CLOTH_2)
			_fill(img, col, row, 8, 11, 3, 15, IDX_CLOTH)
			_fill(img, col, row, 21, 11, 3, 15, IDX_CLOTH)
			for step in range(8):
				_plot(img, col, row, 11 + step, 13 + step, IDX_LEATHER)
				_plot(img, col, row, 20 - step, 13 + step, IDX_LEATHER)
			_fill(img, col, row, 10, 20, 12, 2, IDX_LEATHER)
			_fill(img, col, row, 15, 20, 2, 2, IDX_GOLD)
			_fill(img, col, row, 9, 12, 1, 12, IDX_OUTLINE)
			_fill(img, col, row, 22, 12, 1, 12, IDX_OUTLINE)
		_:
			# Anomaly greatcoat: dark weave, gold piping, cyan core.
			_fill(img, col, row, 9, 11, 14, 14, IDX_CLOTH_2)
			_fill(img, col, row, 9, 25, 14, 4, IDX_CLOTH_2)
			_fill(img, col, row, 10, 10, 4, 2, IDX_GOLD)
			_fill(img, col, row, 18, 10, 4, 2, IDX_GOLD)
			_fill(img, col, row, 15, 12, 2, 16, IDX_GOLD)
			_fill(img, col, row, 13, 14, 6, 6, IDX_ACCENT)
			_fill(img, col, row, 15, 15, 2, 4, IDX_HIGHLIGHT)
			_fill(img, col, row, 8, 12, 1, 16, IDX_OUTLINE)
			_fill(img, col, row, 23, 12, 1, 16, IDX_OUTLINE)
			_fill(img, col, row, 9, 28, 14, 1, IDX_OUTLINE)


static func _draw_head(img: Image, col: int, variant: int) -> void:
	var row: int = 1
	# Neck + face.
	_fill(img, col, row, 14, 14, 4, 2, IDX_SKIN_SHADOW)
	_fill(img, col, row, 12, 6, 8, 8, IDX_SKIN)
	_fill(img, col, row, 13, 13, 6, 1, IDX_SKIN_SHADOW)
	_plot(img, col, row, 14, 10, IDX_EYE)
	_plot(img, col, row, 17, 10, IDX_EYE)
	_plot(img, col, row, 15, 12, IDX_SKIN_SHADOW)
	_plot(img, col, row, 16, 12, IDX_SKIN_SHADOW)
	_plot(img, col, row, 11, 8, IDX_OUTLINE)
	_plot(img, col, row, 20, 8, IDX_OUTLINE)
	match variant:
		0:
			# Short crop.
			_fill(img, col, row, 11, 2, 10, 4, IDX_HAIR)
			_fill(img, col, row, 12, 3, 2, 3, IDX_HAIR_SHADOW)
			_fill(img, col, row, 11, 6, 2, 4, IDX_HAIR)
			_fill(img, col, row, 19, 6, 2, 4, IDX_HAIR)
			_plot(img, col, row, 16, 3, IDX_HIGHLIGHT)
		1:
			# Long hair.
			_fill(img, col, row, 11, 2, 10, 4, IDX_HAIR)
			_fill(img, col, row, 9, 5, 3, 18, IDX_HAIR)
			_fill(img, col, row, 20, 5, 3, 18, IDX_HAIR)
			_fill(img, col, row, 10, 14, 2, 9, IDX_HAIR_SHADOW)
			_fill(img, col, row, 20, 14, 2, 9, IDX_HAIR_SHADOW)
			_fill(img, col, row, 13, 14, 6, 1, IDX_HAIR)
			_plot(img, col, row, 14, 3, IDX_HIGHLIGHT)
		2:
			# Hood.
			_fill(img, col, row, 10, 2, 12, 5, IDX_CLOTH_2)
			_fill(img, col, row, 9, 5, 3, 10, IDX_CLOTH_2)
			_fill(img, col, row, 20, 5, 3, 10, IDX_CLOTH_2)
			_fill(img, col, row, 10, 15, 4, 2, IDX_CLOTH_2)
			_fill(img, col, row, 18, 15, 4, 2, IDX_CLOTH_2)
			_fill(img, col, row, 11, 6, 2, 2, IDX_HAIR)
			_fill(img, col, row, 19, 6, 2, 2, IDX_HAIR)
			_fill(img, col, row, 12, 5, 8, 1, IDX_GOLD)
			_plot(img, col, row, 16, 2, IDX_ACCENT)
		3:
			# Open-faced helm.
			_fill(img, col, row, 10, 2, 12, 5, IDX_METAL)
			_fill(img, col, row, 9, 6, 14, 2, IDX_METAL_DARK)
			_fill(img, col, row, 10, 8, 2, 6, IDX_METAL)
			_fill(img, col, row, 20, 8, 2, 6, IDX_METAL)
			_fill(img, col, row, 15, 7, 2, 7, IDX_METAL_DARK)
			_fill(img, col, row, 12, 4, 8, 1, IDX_GOLD)
			_plot(img, col, row, 16, 1, IDX_ACCENT)
			_plot(img, col, row, 15, 1, IDX_ACCENT)
			_plot(img, col, row, 17, 1, IDX_ACCENT)
		_:
			# Topknot with shaved sides.
			_fill(img, col, row, 11, 3, 10, 4, IDX_SKIN_SHADOW)
			_fill(img, col, row, 13, 1, 6, 4, IDX_HAIR)
			_fill(img, col, row, 14, 0, 4, 2, IDX_HAIR)
			_fill(img, col, row, 12, 5, 8, 1, IDX_GOLD)
			_plot(img, col, row, 16, 0, IDX_HIGHLIGHT)


static func _draw_weapon(img: Image, col: int, variant: int) -> void:
	var row: int = 2
	# Right hand (figure's weapon arm).
	_fill(img, col, row, 22, 20, 3, 3, IDX_SKIN)
	match variant:
		0:
			# Arming sword.
			_fill(img, col, row, 26, 5, 3, 16, IDX_METAL)
			_fill(img, col, row, 26, 5, 1, 15, IDX_HIGHLIGHT)
			_fill(img, col, row, 27, 3, 1, 2, IDX_METAL)
			_fill(img, col, row, 23, 21, 9, 1, IDX_GOLD)
			_fill(img, col, row, 26, 22, 3, 6, IDX_LEATHER)
			_fill(img, col, row, 26, 28, 3, 2, IDX_GOLD)
			_plot(img, col, row, 29, 20, IDX_METAL_DARK)
		1:
			# Longbow and nocked arrow.
			for y in range(5, 29):
				var bow_x: int = 24 + int(round(sin(float(y - 5) / 24.0 * PI) * 6.0))
				_plot(img, col, row, bow_x, y, IDX_LEATHER)
				_plot(img, col, row, bow_x + 1, y, IDX_LEATHER)
			for y in range(6, 28):
				_plot(img, col, row, 24, y, IDX_HIGHLIGHT)
			_fill(img, col, row, 23, 16, 3, 3, IDX_LEATHER)
			_fill(img, col, row, 21, 17, 10, 1, IDX_HIGHLIGHT)
			_fill(img, col, row, 31, 16, 1, 3, IDX_METAL)
			_plot(img, col, row, 30, 16, IDX_GOLD)
			_plot(img, col, row, 30, 18, IDX_GOLD)
		2:
			# Arcane staff with a luminous orb.
			_fill(img, col, row, 26, 9, 2, 23, IDX_LEATHER)
			_fill(img, col, row, 25, 12, 4, 1, IDX_GOLD)
			_fill(img, col, row, 25, 25, 4, 1, IDX_GOLD)
			_fill(img, col, row, 24, 3, 6, 4, IDX_ACCENT)
			_fill(img, col, row, 25, 2, 4, 1, IDX_ACCENT)
			_fill(img, col, row, 25, 7, 4, 1, IDX_ACCENT)
			_plot(img, col, row, 26, 4, IDX_HIGHLIGHT)
			_plot(img, col, row, 27, 3, IDX_HIGHLIGHT)
			_fill(img, col, row, 25, 8, 4, 1, IDX_GOLD)
		3:
			# Banner mace.
			_fill(img, col, row, 25, 9, 2, 23, IDX_LEATHER)
			_fill(img, col, row, 23, 3, 6, 6, IDX_GOLD)
			_fill(img, col, row, 25, 5, 2, 2, IDX_ACCENT)
			_fill(img, col, row, 28, 8, 3, 6, IDX_ACCENT)
			_fill(img, col, row, 28, 14, 2, 2, IDX_CLOTH)
			_fill(img, col, row, 24, 9, 4, 1, IDX_GOLD)
		_:
			# Greatsword.
			_fill(img, col, row, 24, 3, 6, 17, IDX_METAL)
			_fill(img, col, row, 24, 3, 2, 17, IDX_HIGHLIGHT)
			_fill(img, col, row, 29, 4, 1, 16, IDX_METAL_DARK)
			_fill(img, col, row, 26, 1, 2, 2, IDX_METAL)
			_fill(img, col, row, 21, 20, 11, 1, IDX_GOLD)
			_fill(img, col, row, 25, 21, 3, 7, IDX_LEATHER)
			_fill(img, col, row, 25, 28, 3, 2, IDX_GOLD)
			_fill(img, col, row, 26, 30, 1, 1, IDX_ACCENT)


static func _draw_offhand(img: Image, col: int, variant: int) -> void:
	var row: int = 3
	# Left hand.
	_fill(img, col, row, 8, 19, 3, 3, IDX_SKIN)
	match variant:
		0:
			# Kite shield.
			_fill(img, col, row, 2, 13, 8, 12, IDX_METAL)
			_fill(img, col, row, 3, 25, 6, 2, IDX_METAL)
			_fill(img, col, row, 4, 27, 4, 1, IDX_METAL)
			_fill(img, col, row, 4, 15, 4, 8, IDX_CLOTH_2)
			_fill(img, col, row, 2, 13, 8, 1, IDX_GOLD)
			_fill(img, col, row, 5, 18, 2, 2, IDX_GOLD)
			_fill(img, col, row, 1, 14, 1, 11, IDX_OUTLINE)
			_fill(img, col, row, 10, 14, 1, 11, IDX_OUTLINE)
		1:
			# Parrying dagger.
			_fill(img, col, row, 3, 9, 2, 12, IDX_METAL)
			_fill(img, col, row, 3, 9, 1, 11, IDX_HIGHLIGHT)
			_fill(img, col, row, 1, 21, 6, 1, IDX_GOLD)
			_fill(img, col, row, 3, 22, 2, 5, IDX_LEATHER)
			_fill(img, col, row, 3, 27, 2, 1, IDX_GOLD)
		2:
			# Tome.
			_fill(img, col, row, 1, 12, 8, 9, IDX_CLOTH_2)
			_fill(img, col, row, 7, 13, 2, 8, IDX_HIGHLIGHT)
			_fill(img, col, row, 2, 12, 1, 9, IDX_GOLD)
			_fill(img, col, row, 4, 15, 2, 3, IDX_ACCENT)
			_fill(img, col, row, 1, 12, 8, 1, IDX_OUTLINE)
			_fill(img, col, row, 1, 21, 8, 1, IDX_OUTLINE)
		3:
			# Floating focus orb on a golden cradle.
			_fill(img, col, row, 3, 12, 5, 5, IDX_ACCENT)
			_fill(img, col, row, 4, 11, 3, 1, IDX_ACCENT)
			_fill(img, col, row, 4, 17, 3, 1, IDX_ACCENT)
			_plot(img, col, row, 4, 13, IDX_HIGHLIGHT)
			_plot(img, col, row, 5, 13, IDX_HIGHLIGHT)
			_fill(img, col, row, 2, 19, 7, 1, IDX_GOLD)
			_fill(img, col, row, 3, 20, 5, 1, IDX_LEATHER)
		_:
			# Buckler.
			_fill(img, col, row, 3, 16, 5, 5, IDX_METAL)
			_fill(img, col, row, 4, 15, 3, 1, IDX_METAL)
			_fill(img, col, row, 4, 21, 3, 1, IDX_METAL)
			_fill(img, col, row, 5, 18, 1, 2, IDX_GOLD)
			_fill(img, col, row, 2, 17, 1, 4, IDX_OUTLINE)
			_fill(img, col, row, 8, 17, 1, 4, IDX_OUTLINE)


static func _draw_aura(img: Image, col: int, variant: int) -> void:
	var row: int = 4
	var ring_color: int = IDX_AURA if variant != 4 else IDX_ACCENT
	# Ground ring shared by every variant.
	for step in range(24):
		var angle: float = TAU * float(step) / 24.0
		var rx: int = 16 + int(round(cos(angle) * 12.0))
		var ry: int = 29 + int(round(sin(angle) * 2.0))
		if step % 2 == 0:
			_plot(img, col, row, rx, ry, ring_color)
			_plot(img, col, row, rx, ry + 1, ring_color if step % 4 == 0 else IDX_OUTLINE)
	match variant:
		0:
			# Starlight motes.
			for p in [Vector2i(5, 5), Vector2i(27, 8), Vector2i(7, 19), Vector2i(25, 23), Vector2i(16, 1)]:
				_plot(img, col, row, p.x, p.y, IDX_AURA)
				_plot(img, col, row, p.x - 1, p.y, IDX_ACCENT)
				_plot(img, col, row, p.x + 1, p.y, IDX_ACCENT)
				_plot(img, col, row, p.x, p.y - 1, IDX_ACCENT)
				_plot(img, col, row, p.x, p.y + 1, IDX_ACCENT)
		1:
			# Ember wisps.
			for y in range(16, 28):
				var wave: int = int(round(sin(float(y) * 0.9) * 1.5))
				_plot(img, col, row, 4 + wave, y, IDX_AURA)
				_plot(img, col, row, 27 - wave, y, IDX_AURA)
				if y % 3 == 0:
					_plot(img, col, row, 3 + wave, y, IDX_ACCENT)
					_plot(img, col, row, 28 - wave, y, IDX_ACCENT)
			_plot(img, col, row, 5, 12, IDX_ACCENT)
			_plot(img, col, row, 26, 10, IDX_ACCENT)
		2:
			# Frost shards.
			for p in [Vector2i(4, 6), Vector2i(27, 5), Vector2i(3, 21), Vector2i(28, 20), Vector2i(16, 2)]:
				_plot(img, col, row, p.x, p.y, IDX_HIGHLIGHT)
				_plot(img, col, row, p.x, p.y - 1, IDX_AURA)
				_plot(img, col, row, p.x, p.y + 1, IDX_AURA)
				_plot(img, col, row, p.x - 1, p.y, IDX_AURA)
				_plot(img, col, row, p.x + 1, p.y, IDX_AURA)
		3:
			# Rune glyph arcs.
			for x in range(6, 27, 4):
				_plot(img, col, row, x, 26, IDX_AURA)
				_plot(img, col, row, x + 1, 27, IDX_ACCENT)
				_plot(img, col, row, x + 2, 26, IDX_AURA)
			_plot(img, col, row, 16, 3, IDX_AURA)
			_plot(img, col, row, 15, 4, IDX_ACCENT)
			_plot(img, col, row, 17, 4, IDX_ACCENT)
		4:
			# Void fracture eye.
			_fill(img, col, row, 13, 3, 7, 3, IDX_AURA)
			_fill(img, col, row, 15, 4, 3, 1, IDX_EYE)
			_plot(img, col, row, 16, 4, IDX_HIGHLIGHT)
			for p in [Vector2i(4, 9), Vector2i(28, 11), Vector2i(3, 17), Vector2i(29, 19)]:
				_plot(img, col, row, p.x, p.y, IDX_AURA)
				_plot(img, col, row, p.x, p.y + 1, IDX_AURA)
