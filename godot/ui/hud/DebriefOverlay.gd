class_name DebriefOverlay
extends MoebiusOverlay
## Post-raid debrief overlay. Hosts a PostRaidDebriefPanel; "Return to citadel"
## dismisses the debrief through GameController.finish_expedition().

signal returned_to_citadel

var _panel: PostRaidDebriefPanel = null
var _debrief: Dictionary = {}


func _frame_size() -> Vector2:
	return Vector2(1140.0, 660.0)


func _on_build(body: VBoxContainer) -> void:
	_panel = PostRaidDebriefPanel.new()
	_panel.name = "PostRaidDebriefPanel"
	body.add_child(_panel)
	_panel.return_requested.connect(_on_return_requested)


func _on_open() -> void:
	if controller == null:
		controller = GameState.get_controller()
	_debrief = _read_debrief()
	_set_title(_build_title(_debrief), _status_tone(_debrief))
	_panel.present(controller, _debrief)


func _on_close() -> void:
	pass


func refresh() -> void:
	if not _built or not visible:
		return
	# Only re-read while the replay is still running so a finished timeline is not reset.
	_debrief = _read_debrief()
	if _panel.get_timeline_count() == 0 and not _debrief.is_empty():
		_set_title(_build_title(_debrief), _status_tone(_debrief))
		_panel.present(controller, _debrief)


func present_debrief(debrief: Dictionary) -> void:
	## Test/standalone hook: show a supplied debrief dictionary without a controller.
	_debrief = debrief if debrief is Dictionary else {}
	_set_title(_build_title(_debrief), _status_tone(_debrief))
	_panel.present(controller, _debrief)


func _read_debrief() -> Dictionary:
	if controller == null:
		return {}
	if controller.has_method("get_combat_debrief"):
		var raw: Variant = controller.get_combat_debrief()
		if raw is Dictionary:
			return raw
	return {}


func _status_tone(debrief: Dictionary) -> Color:
	if bool(debrief.get("extracted", false)):
		return UiKit.GOLD
	if bool(debrief.get("victory", false)):
		return UiKit.EMERALD
	if debrief.is_empty():
		return UiKit.CYAN
	return UiKit.CRIMSON


func _build_title(debrief: Dictionary) -> String:
	if debrief.is_empty():
		return "AFTER-ACTION DEBRIEF"
	var kind: String = "EXTRACTED" if bool(debrief.get("extracted", false)) else ("VICTORY" if bool(debrief.get("victory", false)) else "DEFEAT")
	return "AFTER-ACTION DEBRIEF — %s · FLOOR %d" % [kind, int(debrief.get("floor", 0))]


func _on_return_requested() -> void:
	if controller != null and controller.has_method("finish_expedition"):
		controller.finish_expedition()
	returned_to_citadel.emit()
	close_overlay()


func get_panel() -> PostRaidDebriefPanel:
	return _panel
