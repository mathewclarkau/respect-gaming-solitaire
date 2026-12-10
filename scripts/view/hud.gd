class_name Hud extends Control

# Score / XP line, floor-rule chips, relic icons, the four action buttons and the
# dusk timer.

signal undo_pressed
signal hint_pressed
signal auto_pressed
signal menu_pressed
signal relic_pressed(id: String)

const LINE_COLOR := Color("#FFF4D6")
const GOLD := Color("#F2B134")
const GOLD_LIGHT := Color("#FFD166")
const CRIMSON := Color("#C8102E")
const DIM := Color("#7A6A8A")
const SUIT_GLYPHS := ["\u2660", "\u2665", "\u2666", "\u2663"]
const CHIP_HEIGHT := 9.0
const ICON_PITCH := 14.0

var _line: PixelLabel
var _chips_root: Control
var _relics_root: Control
var _undo: PixelButton
var _hint: PixelButton
var _auto: PixelButton
var _menu: PixelButton
var _dusk_label: PixelLabel
var _dusk_left := -1.0
var _blink := false
var _time := 0.0
var _running := false
var _roguelike := false
var _relic_buttons: Dictionary = {}


func _ready() -> void:
	position = Layout.HUD_RECT.position
	size = Layout.HUD_RECT.size
	_line = PixelLabel.new()
	_line.position = Vector2(8, 2)
	_line.size = Vector2(272, 10)
	_line.set_color(LINE_COLOR)
	add_child(_line)
	_chips_root = Control.new()
	_chips_root.position = Vector2(8, 12)
	_chips_root.size = Vector2(272, CHIP_HEIGHT)
	_chips_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_chips_root)
	_relics_root = Control.new()
	_relics_root.position = Vector2(8, 24)
	_relics_root.size = Vector2(272, 12)
	_relics_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_relics_root)
	_undo = _make_button("UNDO", Vector2(8, 36), 56, undo_pressed)
	_hint = _make_button("HINT", Vector2(68, 36), 56, hint_pressed)
	_auto = _make_button("AUTO", Vector2(128, 36), 56, auto_pressed)
	_menu = _make_button("MENU", Vector2(188, 36), 48, menu_pressed)


func setup(roguelike: bool) -> void:
	_roguelike = roguelike
	_running = true
	_time = 0.0
	_dusk_left = -1.0
	_dusk_label = null
	_line.set_text("")
	_clear_children(_chips_root)
	_clear_children(_relics_root)
	_relic_buttons = {}


func update(engine: RulesEngine, run: RunState) -> void:
	if engine == null:
		return
	if _roguelike and run != null:
		_line.set_text("XP %04d  FLOOR %d  DEALS %d" % [engine.xp, run.floor,
			run.deals_won])
		_build_chips(engine, run)
		_build_relics(engine, run)
	else:
		_line.set_text("SCORE %04d  TIME %s  DRAW %d" % [engine.xp, _clock(_time),
			engine.draw_count])
	_auto.visible = engine.is_auto_completable()
	_undo.set_enabled(engine.can_undo())


func pop_xp() -> void:
	TweenKit.pop(_line, 1.2, 0.2)


func set_timer(seconds_left: float) -> void:
	_dusk_left = seconds_left
	if _dusk_label == null:
		return
	_dusk_label.set_text("DUSK %s" % _clock(maxf(0.0, seconds_left)))
	if seconds_left < 60.0 and _blink:
		_dusk_label.set_color(CRIMSON)
	else:
		_dusk_label.set_color(Color("#FFF4D6"))


func relic_slot_position(index: int) -> Vector2:
	return _relics_root.global_position + Vector2(float(index) * ICON_PITCH, 0.0)


func relic_rect(id: String) -> Rect2:
	if not _relic_buttons.has(id):
		return Rect2(_relics_root.global_position, Vector2(12, 12))
	var button: TextureButton = _relic_buttons[id]
	return Rect2(button.global_position, button.size)


func _process(delta: float) -> void:
	if not _running or not is_visible_in_tree():
		return
	_time += delta
	if _dusk_left < 60.0 and _dusk_left >= 0.0:
		_blink = int(_time * 2.0) % 2 == 0


func _build_chips(engine: RulesEngine, run: RunState) -> void:
	_clear_children(_chips_root)
	_dusk_label = null
	var x := 0.0
	for rule_id in run.rules:
		var text := _chip_text(str(rule_id), engine)
		if text.is_empty():
			continue
		var chip := _make_chip(text, x)
		chip.position.x = x
		x += chip.size.x + 4.0


func _chip_text(rule_id: String, engine: RulesEngine) -> String:
	if rule_id == "fog":
		return "FOG"
	if rule_id == "cursed_stock":
		return "CURSED %d/%d" % [engine.redeal_count, maxi(0, engine.mods.cursed_limit)]
	if rule_id == "hexed_suits" and engine.mods.hexed_suit >= 0:
		return "HEXED %s" % SUIT_GLYPHS[engine.mods.hexed_suit]
	if rule_id == "dusk":
		var left := _dusk_left
		if left < 0.0:
			left = engine.mods.dusk_limit - engine.mods.dusk_elapsed
		return "DUSK %s" % _clock(maxf(0.0, left))
	if rule_id == "vampire":
		return "VAMPIRE"
	return ""


func _make_chip(text: String, x: float) -> NinePatchRect:
	var chip := NinePatchRect.new()
	chip.texture = CardTextures.ui("chip")
	chip.patch_margin_left = 2
	chip.patch_margin_right = 2
	chip.patch_margin_top = 2
	chip.patch_margin_bottom = 2
	chip.size = Vector2(8.0 + PixelLabel.CELL_W * text.length(), CHIP_HEIGHT)
	chip.position = Vector2(x, 0)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chips_root.add_child(chip)
	var label := PixelLabel.new()
	label.position = Vector2(4, 1)
	label.set_text(text)
	_chips_root.add_child(label)
	label.position = Vector2(x + 4.0, 1.0)
	if text.begins_with("DUSK"):
		_dusk_label = label
	return chip


func _build_relics(engine: RulesEngine, run: RunState) -> void:
	_clear_children(_relics_root)
	_relic_buttons = {}
	for i in run.relics.size():
		var id := str(run.relics[i])
		var button := TextureButton.new()
		button.texture_normal = CardTextures.relic(id)
		button.ignore_texture_size = true
		button.stretch_mode = TextureButton.STRETCH_SCALE
		button.position = Vector2(float(i) * ICON_PITCH, 0.0)
		button.size = Vector2(12, 12)
		button.modulate = GOLD_LIGHT if _usable(id, engine) else DIM
		button.pressed.connect(_on_relic_pressed.bind(id))
		_relics_root.add_child(button)
		_relic_buttons[id] = button


func _usable(id: String, engine: RulesEngine) -> bool:
	if id == "third_eye":
		return engine.mods.uses_of(id) == 0 and not engine.stock.is_empty()
	if id == "mirror_deck":
		return engine.mods.uses_of(id) == 0 and _has_face_down(engine)
	if id == "grave_deal":
		return engine.mods.uses_of(id) == 0 and not engine.waste.is_empty()
	if id == "bat_wings":
		return not engine.mods.bat_wings_free_used
	if id == "rat_king":
		return engine.mods.uses_of(id) == 0
	return true


func _has_face_down(engine: RulesEngine) -> bool:
	for c in 7:
		for card in engine.tableau[c]:
			if not card.face_up:
				return true
	return false


func _on_relic_pressed(id: String) -> void:
	relic_pressed.emit(id)


func _clock(seconds: float) -> String:
	var total := maxi(0, int(seconds))
	return "%02d:%02d" % [int(total / 60.0), total % 60]


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _make_button(text: String, pos: Vector2, width: float, sig: Signal) -> PixelButton:
	var button := PixelButton.new()
	button.label_text = text
	button.position = pos
	button.size = Vector2(width, 16)
	add_child(button)
	button.pressed.connect(_emit_signal.bind(sig))
	return button


func _emit_signal(sig: Signal) -> void:
	sig.emit()
