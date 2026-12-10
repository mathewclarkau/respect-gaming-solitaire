class_name Hud extends Control

# Score / XP line plus the four action buttons. Chips, relic icons and the dusk timer
# are added by the roguelike task; this file owns the frame they live in.

signal undo_pressed
signal hint_pressed
signal auto_pressed
signal menu_pressed
signal relic_pressed(id: String)

const LINE_COLOR := Color("#FFF4D6")

var _line: PixelLabel
var _undo: PixelButton
var _hint: PixelButton
var _auto: PixelButton
var _menu: PixelButton
var _time := 0.0
var _running := false
var _roguelike := false


func _ready() -> void:
	position = Layout.HUD_RECT.position
	size = Layout.HUD_RECT.size
	_line = PixelLabel.new()
	_line.position = Vector2(8, 2)
	_line.size = Vector2(272, 10)
	_line.set_color(LINE_COLOR)
	add_child(_line)
	_undo = _make_button("UNDO", Vector2(8, 36), 56, undo_pressed)
	_hint = _make_button("HINT", Vector2(68, 36), 56, hint_pressed)
	_auto = _make_button("AUTO", Vector2(128, 36), 56, auto_pressed)
	_menu = _make_button("MENU", Vector2(188, 36), 48, menu_pressed)


func setup(roguelike: bool) -> void:
	_roguelike = roguelike
	_running = true
	_time = 0.0
	_line.set_text("")


func update(engine: RulesEngine, run: RunState) -> void:
	if engine == null:
		return
	if _roguelike and run != null:
		_line.set_text("XP %04d  FLOOR %d  DEALS %d" % [engine.xp, run.floor,
			run.deals_won])
	else:
		_line.set_text("SCORE %04d  TIME %s  DRAW %d" % [engine.xp, _clock(),
			engine.draw_count])
	_auto.visible = engine.is_auto_completable()
	_undo.set_enabled(engine.can_undo())


func pop_xp() -> void:
	TweenKit.pop(_line, 1.2, 0.2)


func _process(delta: float) -> void:
	if not _running or not is_visible_in_tree():
		return
	_time += delta


func _clock() -> String:
	var total := int(_time)
	return "%02d:%02d" % [int(total / 60.0), total % 60]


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
