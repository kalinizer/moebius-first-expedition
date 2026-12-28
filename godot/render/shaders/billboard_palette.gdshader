shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Moebius 2.5D hero billboard + palette-swap shader (GDD Part XIV.1).
// The atlas stores palette indices in its red channel; palette_lut holds the
// 16 recolourable colours, so every recruit reuses one shared pixel atlas.
uniform sampler2D sprite_atlas : source_color, filter_nearest, repeat_disable;
uniform sampler2D palette_lut : source_color, filter_nearest, repeat_disable;
uniform float backward_tilt_rad = 0.0; // Default upright billboard; adjust only after profiling
uniform float flash_white : hint_range(0.0, 1.0) = 0.0;

// Additive controls used by ModularSpriteAssembler (one material per layer).
uniform vec4 uv_rect = vec4(0.0, 0.0, 1.0, 1.0); // Atlas cell: xy = origin, zw = size (UV space).
uniform float glow : hint_range(0.0, 2.0) = 0.0; // Star-rank / aura emission strength.
uniform float layer_alpha : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	// Cylindrical Y-billboard keeps the sprite upright while facing the camera yaw.
	vec3 cam_dir = normalize(vec3(INV_VIEW_MATRIX[2].x, 0.0, INV_VIEW_MATRIX[2].z));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), cam_dir));
	float c = cos(backward_tilt_rad);
	float s = sin(backward_tilt_rad);
	vec3 tilted_up = vec3(0.0, c, 0.0) + cam_dir * s;
	VERTEX = right * VERTEX.x + tilted_up * VERTEX.y;
	NORMAL = cam_dir;
}

void fragment() {
	vec2 cell_uv = uv_rect.xy + UV * uv_rect.zw;
	vec4 mask = texture(sprite_atlas, cell_uv);
	if (mask.a < 0.5) {
		discard;
	}
	vec4 colored = texture(palette_lut, vec2(mask.r, 0.5));
	ALBEDO = mix(colored.rgb, vec3(1.0), flash_white);
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	EMISSION = colored.rgb * glow;
	ALPHA = layer_alpha;
}
