class_name MoebiusOverlay
extends Control
## Base class for every Moebius Client overlay: dimmed scrim + centred dark-slate frame
## with a titled header and a 48 dp close button. Subclasses override the hooks below.

signal closed

var controller: Variant = null
var _frame: PanelContainer = null
var _content: VBoxContainer = null
var _title_label: Label = null
var _close_button: Button = null
var _accent: Color = UiKit.CYAN
var _built: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not _built:
		_build_shell()


func bind(c: Variant) -> void:
	controller = c
	if _built:
		_on_bound()


func open_overlay() -> void:
	if not _built:
		_build_shell()
	if controller == null:
		controller = GameState.get_controller()
	visible = true
	_on_open()
	refresh()


func close_overlay() -> void:
	if not visible:
		return
	_on_close()
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func get_title() -> String:
	return _title_label.text if _title_label != null else ""


# --- Subclass hooks ---------------------------------------------------------

func _on_build(_body: VBoxContainer) -> void:
	pass


func _on_bound() -> void:
	pass


func _on_open() -> void:
	pass


func _on_close() -> void:
	pass


func refresh() -> void:
	pass


# --- Frame ------------------------------------------------------------------

func _frame_size() -> Vector2:
	return Vector2(1040.0, 620.0)


func _build_shell() -> void:
	_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var scrim := ColorRect.new()
	scrim.name = "Scrim"
	scrim.color = Color(0.035, 0.047, 0.063, 0.86)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_frame = PanelContainer.new()
	_frame.name = "Frame"
	_frame.custom_minimum_size = _frame_size()
	_frame.add_theme_stylebox_override("panel", UiKit.stylebox(Color(UiKit.ELEVATED, 0.98), UiKit.HAIRLINE, 1, 10, 16))
	center.add_child(_frame)
	_content = VBoxContainer.new()
	_content.name = "Content"
	_content.add_theme_constant_override("separation", 10)
	_frame.add_child(_content)
	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 10)
	_content.add_child(header)
	_title_label = UiKit.make_label("", 24, UiKit.CYAN)
	_title_label.name = "TitleLabel"
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.clip_text = true
	header.add_child(_title_label)
	_close_button = UiKit.make_button("CLOSE", UiKit.MUTED, Vector2(108.0, 48.0), 15)
	_close_button.name = "CloseButton"
	_close_button.pressed.connect(close_overlay)
	header.add_child(_close_button)
	_content.add_child(UiKit.make_rule(Color(UiKit.CYAN, 0.35)))
	var body := VBoxContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	_content.add_child(body)
	_on_build(body)


func _set_title(text: String, accent: Color = UiKit.CYAN) -> void:
	_accent = accent
	if _title_label != null:
		_title_label.text = text
		_title_label.add_theme_color_override("font_color", accent.lightened(0.25))


## Small helper for overlays: a bordered section card with a vertical body.
func _make_card(title_text: String, accent: Color = UiKit.HAIRLINE, pad: int = 12) -> VBoxContainer:
	var panel: PanelContainer = UiKit.make_panel(Color(UiKit.OBSIDIAN, 0.85), accent, 1, 8, pad)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	if title_text != "":
		box.add_child(UiKit.make_label(title_text, 14, Color(accent.lightened(0.25), 1.0) if accent != UiKit.HAIRLINE else UiKit.MUTED))
	panel.set_meta("card_body", box)
	return box


## Finds the PanelContainer wrapper of a card body (so callers can hide whole cards).
func _card_panel_of(card_body: VBoxContainer) -> PanelContainer:
	return card_body.get_parent() as PanelContainer


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
