class_name UiKit
extends RefCounted
## Shared "Moebius Client" visual language (GDD Part XVII): obsidian slate surfaces,
## 1 px hairline borders, semantic telemetry accents, monospaced-feeling numbers and
## touch targets that never drop below 48 dp.

const OBSIDIAN := Color("0e1218")
const ELEVATED := Color("161c26")
const ELEVATED_HI := Color("1d2633")
const HAIRLINE := Color("2b3544")
const TEXT := Color("e8eef6")
const MUTED := Color("8b9bb0")
const CYAN := Color("38bdf8")
const GOLD := Color("fbbf24")
const EMERALD := Color("34d399")
const CRIMSON := Color("f43f5e")
const VIOLET := Color("a78bfa")

const MIN_TOUCH: float = 48.0
const PRIMARY_TOUCH: float = 56.0

const STATION_LABELS: Dictionary = {
	"training": "Training",
	"smithy": "Smithy",
	"mess": "Mess",
	"alchemy": "Alchemy",
	"tactics": "Tactics",
	"infirmary": "Infirmary",
	"idle": "Idle",
}

const FACILITY_TONES: Dictionary = {
	"summoning_plaza": Color("38bdf8"),
	"rookie_barracks": Color("8b9bb0"),
	"training_yard": Color("34d399"),
	"memorial_archive": Color("a78bfa"),
	"mess_hall": Color("fbbf24"),
	"smithy": Color("f97316"),
	"woodworking_alchemy": Color("34d399"),
	"composition_altar": Color("38bdf8"),
	"synthesis_chamber": Color("a78bfa"),
	"vanguard_quarters": Color("fbbf24"),
	"sparring_arena": Color("f43f5e"),
	"tactical_post": Color("38bdf8"),
	"promotion_chamber": Color("f43f5e"),
	"gifting_pavilion": Color("fbbf24"),
}


static func stylebox(bg: Color, border: Color = HAIRLINE, border_width: int = 1, radius: int = 6, pad: int = 10) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.content_margin_left = float(pad)
	box.content_margin_right = float(pad)
	box.content_margin_top = float(pad)
	box.content_margin_bottom = float(pad)
	box.anti_aliasing = false
	return box


static func make_label(text: String, size: int = 16, color: Color = TEXT, wrap: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


static func make_button(text: String, tone: Color = CYAN, min_size: Vector2 = Vector2(120.0, 52.0), font_size: int = 16) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(maxf(min_size.x, MIN_TOUCH), maxf(min_size.y, MIN_TOUCH))
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_focus_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(MUTED, 0.7))
	button.add_theme_stylebox_override("normal", stylebox(OBSIDIAN.lerp(tone, 0.14), Color(tone, 0.65), 1, 6, 8))
	button.add_theme_stylebox_override("hover", stylebox(OBSIDIAN.lerp(tone, 0.26), tone, 2, 6, 8))
	button.add_theme_stylebox_override("pressed", stylebox(OBSIDIAN.lerp(tone, 0.38), tone, 2, 6, 8))
	button.add_theme_stylebox_override("disabled", stylebox(ELEVATED, HAIRLINE, 1, 6, 8))
	button.add_theme_stylebox_override("focus", stylebox(Color(tone, 0.0), Color(tone, 0.85), 2, 6, 8))
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.clip_text = true
	return button


static func restyle_button(button: Button, tone: Color, active: bool = false) -> void:
	## Re-tints an existing button (used for selection toggles / affordability).
	var weight: float = 0.30 if active else 0.14
	button.add_theme_stylebox_override("normal", stylebox(OBSIDIAN.lerp(tone, weight), tone if active else Color(tone, 0.65), 2 if active else 1, 6, 8))
	button.add_theme_stylebox_override("hover", stylebox(OBSIDIAN.lerp(tone, maxf(weight, 0.22) + 0.06), tone, 2, 6, 8))
	button.add_theme_stylebox_override("pressed", stylebox(OBSIDIAN.lerp(tone, 0.38), tone, 2, 6, 8))
	button.add_theme_color_override("font_color", Color.WHITE if active else TEXT)


static func make_panel(bg: Color = ELEVATED, border: Color = HAIRLINE, border_width: int = 1, radius: int = 8, pad: int = 12) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", stylebox(bg, border, border_width, radius, pad))
	return panel


static func make_meter(tone: Color = CYAN, height: float = 12.0) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(60.0, height)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", stylebox(OBSIDIAN, HAIRLINE, 1, 3, 0))
	bar.add_theme_stylebox_override("fill", stylebox(tone, tone, 0, 3, 0))
	return bar


static func set_meter_tone(bar: ProgressBar, tone: Color) -> void:
	bar.add_theme_stylebox_override("fill", stylebox(tone, tone, 0, 3, 0))


static func make_scroll() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	return scroll


static func make_rule(color: Color = HAIRLINE, thickness: float = 1.0) -> ColorRect:
	var rule := ColorRect.new()
	rule.color = color
	rule.custom_minimum_size = Vector2(0.0, thickness)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rule


static func make_spacer() -> Control:
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


static func fmt_int(value: int) -> String:
	var digits: String = str(absi(value))
	var out: String = ""
	var count: int = 0
	for i in range(digits.length() - 1, -1, -1):
		out = digits[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return ("-" + out) if value < 0 else out


static func fmt_time(seconds: float) -> String:
	var total: int = maxi(0, int(ceil(seconds)))
	return "%d:%02d" % [total / 60, total % 60]


static func star_text(stars: int) -> String:
	var s: int = clampi(stars, 1, 7)
	var text: String = ""
	for i in range(s):
		text += "★"
	return text


static func tone_for_stress(stress: float) -> Color:
	if stress >= 60.0:
		return CRIMSON
	if stress >= 35.0:
		return GOLD
	return EMERALD


static func tone_for_loyalty(loyalty: float) -> Color:
	if loyalty < 32.0:
		return CRIMSON
	if loyalty < 50.0:
		return GOLD
	return EMERALD


static func tone_for_hp(ratio: float) -> Color:
	if ratio < 0.15:
		return CRIMSON
	if ratio < 0.35:
		return GOLD
	return EMERALD


static func parse_hex(raw: Variant, fallback: Color) -> Color:
	var text: String = str(raw).strip_edges()
	if text == "":
		return fallback
	if not text.begins_with("#"):
		text = "#" + text
	if Color.html_is_valid(text):
		return Color.html(text)
	return fallback


static func skill_name(skill_id: String) -> String:
	if skill_id == "":
		return "—"
	var path: String = "res://core/combat/SkillFusionGraph.gd"
	if ResourceLoader.exists(path):
		var script: Variant = load(path)
		if script != null:
			return str(script.skill_name(skill_id))
	return _prettify(skill_id)


static func engraving_name(engraving_id: String) -> String:
	if engraving_id == "":
		return "—"
	var path: String = "res://core/hero/EngravingData.gd"
	if ResourceLoader.exists(path):
		var script: Variant = load(path)
		if script != null:
			return str(script.name_of(engraving_id))
	return _prettify(engraving_id)


static func _prettify(raw: String) -> String:
	var text: String = raw.replace("_", " ").strip_edges()
	if text == "":
		return "—"
	var words: PackedStringArray = text.split(" ", false)
	var parts: Array[String] = []
	for word in words:
		parts.append(word.substr(0, 1).to_upper() + word.substr(1))
	return " ".join(parts)


static func facility_tone(facility_id: String) -> Color:
	return FACILITY_TONES.get(facility_id, CYAN)


static func station_label(station: String) -> String:
	return str(STATION_LABELS.get(station, station.capitalize()))


## Applies nearest-neighbour filtering recursively to a subtree of CanvasItems.
static func force_nearest_filter(node: Node) -> void:
	if node is CanvasItem:
		(node as CanvasItem).texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for child in node.get_children():
		force_nearest_filter(child)
