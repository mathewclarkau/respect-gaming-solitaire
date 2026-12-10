class_name Overlay extends Control

# Every modal in the game: pause, settings, confirm, results, floor intro, the relic
# peek/grave pickers, banners and toasts. One panel widget, built on demand.

signal resume_requested
signal restart_requested
signal exit_requested
signal confirm_yes
signal confirm_no
signal win_new_deal
signal win_exit
signal settings_changed
signal floor_intro_done
signal grave_picked(index: int)
signal banner_done
signal auto_requested
signal undo_requested
signal opened

const PANEL_TEXTURE := "res://assets/ui/panel.png"
const GOLD := Color("#F2B134")
const CREAM := Color("#F4E4C1")
const DIM := Color("#7A6A8A")

var settings: Settings

var _dim: ColorRect
var _panel: NinePatchRect
var _content: Control
var _cards_root: Control
var _toast: PixelLabel
var _blocking := false
var _token := 0
var _advance_action: Callable = Callable()
var _confirm_action: Callable = Callable()
var _exit_on_cancel := false
var _new_deal_on_cancel := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_dim = ColorRect.new()
	_dim.color = Color(0.07, 0.04, 0.12, 0.78)
	_dim.size = Vector2(640, 360)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.gui_input.connect(_on_dim_input)
	add_child(_dim)
	_panel = NinePatchRect.new()
	_panel.texture = load(PANEL_TEXTURE)
	_panel.patch_margin_left = 4
	_panel.patch_margin_right = 4
	_panel.patch_margin_top = 4
	_panel.patch_margin_bottom = 4
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	_cards_root = Control.new()
	_cards_root.size = Vector2(640, 360)
	_cards_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cards_root)
	_toast = PixelLabel.new()
	_toast.align = HORIZONTAL_ALIGNMENT_CENTER
	_toast.size = Vector2(640, 10)
	_toast.position = Vector2(0, 330)
	_toast.visible = false
	add_child(_toast)


func show_pause(p_settings: Settings) -> void:
	settings = p_settings
	_open(320, 200, "PAUSED")
	_row_button("RESUME", 0, 2, 44, _emit_resume)
	_row_button("RESTART DEAL", 1, 2, 44, _on_restart)
	_row_button("SETTINGS", 0, 2, 72, _on_settings)
	_row_button("MENU", 1, 2, 72, _on_exit)
	_hint("ESC TO RESUME")


func show_run_pause(run: RunState) -> void:
	_open(320, 200, "RUN - FLOOR %d" % run.floor)
	_row_button("RESUME", 0, 2, 44, _emit_resume)
	_row_button("SETTINGS", 1, 2, 44, _on_settings_late)
	_row_button("ABANDON RUN", 0, 1, 78, _on_abandon)
	_hint("ABANDONING COUNTS AS A LOSS")


func show_settings(p_settings: Settings) -> void:
	settings = p_settings
	_open(360, 230, "SETTINGS")
	_settings_row(0, "SCALE", "%dX" % settings.scale, 34)
	_settings_row(1, "DRAW", "%d" % settings.draw_mode, 60)
	_settings_row(2, "SOUND", "OFF" if settings.muted else "ON", 86)
	_settings_row(3, "FULLSCREEN", "ON" if settings.fullscreen else "OFF", 112)
	_row_button("BACK", 0, 1, 158, _on_back)


func show_confirm(text: String, action := Callable()) -> void:
	_confirm_action = action
	_open(340, 150, "ARE YOU SURE?")
	var label := _text_label(text, Vector2(0, 40), 324)
	label.align = HORIZONTAL_ALIGNMENT_CENTER
	_row_button("YES", 0, 2, 86, _on_confirm_yes)
	_row_button("NO", 1, 2, 86, _on_confirm_no)


func show_win_classic(xp: int) -> void:
	_open(340, 190, "YOU WIN")
	var score := _text_label("SCORE %d" % xp, Vector2(0, 44), 324)
	score.align = HORIZONTAL_ALIGNMENT_CENTER
	score.font_scale = 2
	score.set_color(GOLD)
	_row_button("NEW DEAL", 0, 2, 110, _on_win_new_deal)
	_row_button("MENU", 1, 2, 110, _on_win_exit)
	# Esc is NEW DEAL: the cascade has already taken every card view, so there is no
	# table to go back to.
	_new_deal_on_cancel = true


func show_no_moves() -> void:
	_open(340, 190, "NO MOVES LEFT")
	var label := _text_label("UNDO A MOVE OR START A NEW DEAL", Vector2(0, 40), 324)
	label.align = HORIZONTAL_ALIGNMENT_CENTER
	_row_button("UNDO", 0, 3, 110, _on_undo)
	_row_button("NEW DEAL", 1, 3, 110, _on_win_new_deal)
	_row_button("MENU", 2, 3, 110, _on_win_exit)


func show_run_over(run: RunState) -> void:
	_open(340, 220, "RUN OVER")
	var lines := "XP THIS RUN    %d\nFLOOR REACHED  %d\nDEALS WON      %d" % [
		run.xp_run, run.floor, run.deals_won
	]
	var body := _text_label(lines, Vector2(0, 44), 324)
	body.set_color(CREAM)
	_exit_on_cancel = true
	_row_button("CONTINUE", 0, 1, 144, _on_exit)


func show_floor_intro(floor_number: int, new_rules: Array) -> void:
	_open(400, 210, "FLOOR %d" % floor_number)
	var y := 40.0
	var header := _text_label("NEW FLOOR RULES", Vector2(0, y), 384)
	header.set_color(DIM)
	y += 14.0
	for rule_id in new_rules:
		var definition: Dictionary = FloorRules.DEFS.get(str(rule_id), {})
		var name_label := _text_label(str(definition.get("name", str(rule_id))),
			Vector2(0, y), 384)
		name_label.set_color(GOLD)
		y += 12.0
		var desc_label := _text_label(str(definition.get("desc", "")), Vector2(8, y), 376)
		desc_label.set_color(CREAM)
		y += 18.0
	_click_or_timer(floor_intro_done)


func show_peek(cards: Array) -> void:
	_prepare(0.35)
	_panel.visible = false
	var title := _root_label("THIRD EYE - NEXT %d" % cards.size(), Vector2(0, 70),
		Vector2(640, 14), 2)
	title.set_color(GOLD)
	for i in cards.size():
		var card: Card = cards[i]
		var rect := TextureRect.new()
		rect.texture = _face_texture(card)
		rect.position = Vector2(8.0 + float(i) * 48.0, 96.0)
		rect.size = Vector2(40, 56)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cards_root.add_child(rect)
	_advance_action = _noop
	_auto_hide(2.5)


func show_grave_picker(waste: Array) -> void:
	_prepare(0.55)
	_panel.visible = false
	var title := _root_label("GRAVE DEAL - PICK A CARD", Vector2(0, 26),
		Vector2(640, 14), 2)
	title.set_color(GOLD)
	var limit: int = mini(waste.size(), 42)
	for i in limit:
		var card: Card = waste[i]
		var rect := TextureRect.new()
		rect.texture = _face_texture(card)
		rect.position = Vector2(20.0 + float(i % 14) * 44.0,
			60.0 + floorf(i / 14.0) * 64.0)
		rect.size = Vector2(40, 56)
		rect.mouse_filter = Control.MOUSE_FILTER_STOP
		rect.gui_input.connect(_on_card_input.bind(i))
		_cards_root.add_child(rect)


func show_banner(text: String) -> void:
	_open(440, 52, "")
	var label := _text_label(text, Vector2(0, 21), 424)
	label.align = HORIZONTAL_ALIGNMENT_CENTER
	label.set_color(GOLD)
	_click_or_timer(banner_done)


func toast(text: String) -> void:
	_token += 1
	var token := _token
	_toast.set_text(text)
	_toast.visible = true
	await get_tree().create_timer(1.2).timeout
	if token == _token:
		_toast.visible = false


func is_blocking() -> bool:
	return visible and _blocking


func hide_overlay() -> void:
	_token += 1
	visible = false
	_blocking = false
	_exit_on_cancel = false
	_new_deal_on_cancel = false
	_advance_action = Callable()
	_confirm_action = Callable()
	_clear()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not _blocking:
		return
	if not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if _advance_action.is_valid():
		var advance := _advance_action
		hide_overlay()
		advance.call()
		return
	if _confirm_action.is_valid():
		hide_overlay()
		confirm_no.emit()
		return
	if _exit_on_cancel:
		hide_overlay()
		exit_requested.emit()
		return
	if _new_deal_on_cancel:
		_on_win_new_deal()
		return
	hide_overlay()


func _open(width: float, height: float, title: String) -> void:
	_prepare(0.78)
	_panel.visible = true
	_panel.position = Vector2(floorf((640.0 - width) * 0.5), floorf((360.0 - height) * 0.5))
	_panel.size = Vector2(width, height)
	_content.position = _panel.position + Vector2(8, 8)
	_content.size = Vector2(width - 16.0, height - 16.0)
	if title.is_empty():
		return
	var label := _make_label(title, Vector2(0, 8), Vector2(width - 16.0, 14),
		HORIZONTAL_ALIGNMENT_CENTER, 2)
	label.set_color(GOLD)


func _prepare(alpha: float) -> void:
	_clear()
	visible = true
	_blocking = true
	_exit_on_cancel = false
	_new_deal_on_cancel = false
	_dim.color = Color(0.07, 0.04, 0.12, alpha)
	_dim.size = Vector2(640, 360)
	# Every panel goes through here, so this is the one place that reports a modal opening.
	# TableScreen answers by taking any cards in hand back.
	opened.emit()


func _clear() -> void:
	for child in _content.get_children():
		child.queue_free()
	for child in _cards_root.get_children():
		child.queue_free()


func _make_label(text: String, pos: Vector2, box: Vector2, p_align: int,
		scale: int) -> PixelLabel:
	var label := PixelLabel.new()
	label.position = pos
	label.size = box
	label.align = p_align
	label.font_scale = scale
	_content.add_child(label)
	label.set_text(text)
	return label


func _root_label(text: String, pos: Vector2, box: Vector2, scale: int) -> PixelLabel:
	var label := PixelLabel.new()
	label.position = pos
	label.size = box
	label.align = HORIZONTAL_ALIGNMENT_CENTER
	label.font_scale = scale
	_cards_root.add_child(label)
	label.set_text(text)
	return label


func _text_label(text: String, pos: Vector2, width: float) -> PixelLabel:
	return _make_label(text, pos, Vector2(width, 10), HORIZONTAL_ALIGNMENT_LEFT, 1)


func _new_button(text: String, pos: Vector2, box: Vector2, callback: Callable) -> PixelButton:
	var button := PixelButton.new()
	button.label_text = text
	button.position = pos
	button.size = box
	_content.add_child(button)
	button.pressed.connect(callback)
	return button


func _row_button(text: String, index: int, total: int, y: float,
		callback: Callable) -> void:
	var gap := 8.0
	var available: float = _content.size.x - gap * float(total - 1)
	var width: float = minf(120.0, available / float(total))
	var span: float = width * float(total) + gap * float(total - 1)
	var start: float = (_content.size.x - span) * 0.5
	_new_button(text, Vector2(start + float(index) * (width + gap), y),
		Vector2(width, 16), callback)


func _hint(text: String) -> void:
	var label := _text_label(text, Vector2(0, _content.size.y - 12.0), _content.size.x)
	label.align = HORIZONTAL_ALIGNMENT_CENTER
	label.set_color(DIM)
	label.shadow_color = Color(0, 0, 0, 0)


func _settings_row(index: int, label_text: String, value_text: String, y: float) -> void:
	_text_label(label_text, Vector2(4, y + 4), 160)
	_new_button(value_text, Vector2(200, y), Vector2(96, 16),
		_on_settings_cycle.bind(index))


func _noop() -> void:
	return


func _auto_hide(seconds: float) -> void:
	var token := _token
	await get_tree().create_timer(seconds).timeout
	if token != _token or not visible:
		return
	hide_overlay()


func _click_or_timer(sig: Signal) -> void:
	var action := func() -> void: sig.emit()
	_advance_action = action
	var token := _token
	await get_tree().create_timer(2.4).timeout
	if token != _token or not visible:
		return
	hide_overlay()
	action.call()


func _face_texture(card: Card) -> Texture2D:
	return load("res://assets/cards/%s_%02d.png" % [Card.SUIT_NAMES[card.suit], card.rank])


func _on_dim_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	if not _advance_action.is_valid():
		return
	var action := _advance_action
	_advance_action = Callable()
	hide_overlay()
	action.call()


func _on_card_input(event: InputEvent, index: int) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	get_viewport().set_input_as_handled()
	hide_overlay()
	grave_picked.emit(index)


func _on_settings_cycle(index: int) -> void:
	if settings == null:
		return
	match index:
		0:
			settings.scale = settings.scale % 4 + 1
		1:
			settings.draw_mode = 3 if settings.draw_mode == 1 else 1
		2:
			settings.muted = not settings.muted
		_:
			settings.fullscreen = not settings.fullscreen
	settings_changed.emit()
	if _panel.visible:
		show_settings(settings)


func _emit_resume() -> void:
	hide_overlay()
	resume_requested.emit()


func _on_restart() -> void:
	hide_overlay()
	restart_requested.emit()


func _on_exit() -> void:
	hide_overlay()
	exit_requested.emit()


func _on_settings() -> void:
	show_settings(settings)


func _on_settings_late() -> void:
	if settings == null:
		settings = Settings.new()
		settings.load()
	show_settings(settings)


func _on_back() -> void:
	hide_overlay()


func _on_abandon() -> void:
	show_confirm("LEAVE RUN? IT COUNTS AS A LOSS.", _on_abandon_confirm)


func _on_abandon_confirm() -> void:
	exit_requested.emit()


func _on_confirm_yes() -> void:
	var action := _confirm_action
	hide_overlay()
	confirm_yes.emit()
	if action.is_valid():
		action.call()


func _on_confirm_no() -> void:
	hide_overlay()
	confirm_no.emit()


func _on_win_new_deal() -> void:
	hide_overlay()
	win_new_deal.emit()


func _on_win_exit() -> void:
	hide_overlay()
	win_exit.emit()


func _on_undo() -> void:
	hide_overlay()
	undo_requested.emit()
