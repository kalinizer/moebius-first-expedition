class_name IselleOverlay
extends MoebiusOverlay
## Guide Fairy Iselle: sequential first-ten-minutes onboarding cards.
## Pure copy + navigation; no simulation state is mutated.

const GUIDE_STEPS: Array[Dictionary] = [
	{"title": "01 · THE MOEBIUS CLIENT", "body": "Master, the Moebius client is linked. You see the citadel through my eyes: three stepped terraces, a living roster, and one rule that outranks all others — the dead stay dead.\n\nTop bar telemetry tracks Gold, Gems, Attribute Stones, Housing, Lobby Stress and your highest Tower floor."},
	{"title": "02 · FIRST SKIRMISH", "body": "Open TOWER EXPEDITION and deploy up to five recruits on Floor 1. Battles run themselves; your job is the Interference Force.\n\nIn combat, drag across the arena to trigger 0.25× Tactical Slow-Mo and loose a directional arrow (25 CE). Tap the ground to drop a Rally Flare (40 CE). Emergency Evacuate costs 80 CE and opens a 4-second portal."},
	{"title": "03 · THE SUMMONING PLAZA", "body": "Normal pulls cost 1,000 gold; Advanced pulls cost 500 gems. Every pull is a unique living person — no clones, no duplicates of name and homeworld.\n\nBunk space is limited by the Rookie Barracks. When the barracks are full, the Plaza refuses new arrivals."},
	{"title": "04 · SYNTHESIS IS FOREVER", "body": "In the Synthesis Chamber you may feed a recruit to another. The host gains 45% of the fodder's stats and one skill fragment. The fodder is erased permanently, the host loses sanity, and the whole lobby panics.\n\nUse it when you are stuck — and live with the ledger."},
	{"title": "05 · PROMOTION OR THE EMPTY ROOM", "body": "A recruit at their star level cap can enter the Promotion Chamber with Attribute Stones. The camera blacks out for 8.5 seconds. Survive and they walk out with a higher star, +0.4 origin memory and an awakened engraving. Fail and the room is empty.\n\nTap any recruit to open their dossier and issue station, terrace and promotion orders. I will be here when you need me."},
]

var _step: int = 0
var _card_title: Label = null
var _card_body: Label = null
var _step_label: Label = null
var _back_button: Button = null
var _next_button: Button = null


func _frame_size() -> Vector2:
	return Vector2(900.0, 560.0)


func _on_build(body: VBoxContainer) -> void:
	var card: VBoxContainer = _make_card("", UiKit.CYAN, 16)
	_card_panel_of(card).size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_card_panel_of(card))
	_card_title = UiKit.make_label("", 22, UiKit.CYAN)
	card.add_child(_card_title)
	_card_body = UiKit.make_label("", 17, UiKit.TEXT, true)
	_card_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_child(_card_body)
	var nav := HBoxContainer.new()
	nav.name = "GuideNav"
	nav.add_theme_constant_override("separation", 10)
	body.add_child(nav)
	_back_button = UiKit.make_button("< BACK", UiKit.MUTED, Vector2(140.0, 54.0), 16)
	_back_button.name = "PrevStepButton"
	_back_button.pressed.connect(_on_step.bind(-1))
	nav.add_child(_back_button)
	_step_label = UiKit.make_label("", 15, UiKit.MUTED)
	_step_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_step_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(_step_label)
	_next_button = UiKit.make_button("NEXT >", UiKit.CYAN, Vector2(160.0, 54.0), 16)
	_next_button.name = "NextStepButton"
	_next_button.pressed.connect(_on_step.bind(1))
	nav.add_child(_next_button)


func _on_open() -> void:
	_step = clampi(_step, 0, GUIDE_STEPS.size() - 1)
	_apply_step()


func _on_step(direction: int) -> void:
	_step = clampi(_step + direction, 0, GUIDE_STEPS.size() - 1)
	_apply_step()


func _apply_step() -> void:
	var entry: Dictionary = GUIDE_STEPS[_step]
	_card_title.text = str(entry.get("title", ""))
	_card_body.text = str(entry.get("body", ""))
	_step_label.text = "%d / %d" % [_step + 1, GUIDE_STEPS.size()]
	_back_button.disabled = _step <= 0
	_next_button.text = "DONE" if _step >= GUIDE_STEPS.size() - 1 else "NEXT >"


func refresh() -> void:
	if not _built:
		return
	_apply_step()
