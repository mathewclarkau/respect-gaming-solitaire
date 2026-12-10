class_name MenuScreen extends Control

# Title screen: shimmering title, drifting bats, bobbing cards, and the only
# outbound hand-off in the whole game (the voluntary support link).

signal classic_requested
signal run_requested
signal resume_requested
signal settings_requested

const SUPPORT_URL := "https://www.patreon.com/respectgaming"
const BAT_COUNT := 5
const BAT_FRAME_TIME := 0.08
const FOOTER_TEXT := "NO ADS. NO TRACKING. YOUR SAVES ARE YOURS."

var overlay: Overlay
var audio: GameAudio

var _time := 0.0
var _frame_acc := 0.0
var _bat_frame := 0
var _bat_textures: Array = []
var _bats: Array = []
var _bat_speeds: Array = []
var _bat_bases: Array = []
var _idle: Array = []
var _idle_bases: Array = []
var _title_material: ShaderMaterial
var _best_label: PixelLabel
var _resume_button: PixelButton
var _settings_button: PixelButton
var _resume_floor := 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_title()
	_build_bats()
	_build_idle_cards()
	_build_labels()
	_build_buttons()
	_start_loops()
	overlay = Overlay.new()
	overlay.name = "Overlay"
	add_child(overlay)


func set_resume_floor(floor_number: int) -> void:
	_resume_floor = floor_number
	if _resume_button == null:
		return
	_resume_button.visible = floor_number > 0
	_resume_button.set_label("RESUME FLOOR %d" % floor_number)
	_settings_button.position.y = 210.0 if floor_number > 0 else 240.0


func set_best(best_xp: int, total_xp: int) -> void:
	if _best_label == null:
		return
	_best_label.set_text("BEST RUN %d XP   TOTAL %d XP" % [best_xp, total_xp])


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_animate_bats(delta)
	_animate_idle()


func _build_background() -> void:
	var background := Sprite2D.new()
	background.texture = load("res://assets/ui/bg_midnight.png")
	background.centered = false
	background.position = Vector2.ZERO
	add_child(background)
	var moon := Sprite2D.new()
	moon.texture = load("res://assets/ui/moon.png")
	moon.centered = false
	moon.position = Vector2(560, 296)
	moon.modulate = Color(1, 1, 1, 0.85)
	add_child(moon)
	var pulse := create_tween()
	pulse.set_loops()
	pulse.tween_property(moon, "modulate:a", 1.0, 1.0)
	pulse.tween_property(moon, "modulate:a", 0.85, 1.0)


func _build_title() -> void:
	var title := Sprite2D.new()
	title.texture = load("res://assets/ui/title.png")
	title.centered = false
	title.position = Vector2(204, 34)
	_title_material = ShaderMaterial.new()
	_title_material.shader = load("res://assets/ui/title_shimmer.gdshader")
	_title_material.set_shader_parameter("phase", -0.2)
	title.material = _title_material
	add_child(title)


func _build_bats() -> void:
	for i in 4:
		_bat_textures.append(load("res://assets/ui/bat_%d.png" % i))
	for i in BAT_COUNT:
		var bat := Sprite2D.new()
		bat.texture = _bat_textures[0]
		bat.centered = false
		var base := 46.0 + float(i) * 34.0
		_bat_bases.append(base)
		_bat_speeds.append(30.0 + float(i) * 7.0)
		bat.position = Vector2(24.0 + float(i) * 132.0, base)
		add_child(bat)
		_bats.append(bat)


func _build_idle_cards() -> void:
	var spots := [Vector2(40, 250), Vector2(72, 262), Vector2(104, 250)]
	for i in spots.size():
		var card := Sprite2D.new()
		card.texture = load("res://assets/cards/back_midnight.png")
		card.centered = false
		card.position = spots[i]
		_idle_bases.append(spots[i])
		add_child(card)
		_idle.append(card)


func _build_labels() -> void:
	_best_label = _make_label(Vector2(0, 118), Vector2(640, 10), HORIZONTAL_ALIGNMENT_CENTER)
	var footer := _make_label(Vector2(0, 342), Vector2(632, 10), HORIZONTAL_ALIGNMENT_RIGHT)
	footer.set_text(FOOTER_TEXT)
	footer.shadow_color = Color(0, 0, 0, 0)
	footer.set_color(Color("#7A6A8A"))


func _build_buttons() -> void:
	var classic := _make_button("CLASSIC", Vector2(272, 150), Vector2(96, 16))
	classic.pressed.connect(_on_classic_pressed)
	var midnight := _make_button("MIDNIGHT DECK", Vector2(272, 180), Vector2(96, 16))
	midnight.pressed.connect(_on_midnight_pressed)
	_resume_button = _make_button("RESUME", Vector2(272, 210), Vector2(96, 16))
	_resume_button.visible = false
	_resume_button.pressed.connect(_on_resume_pressed)
	_settings_button = _make_button("SETTINGS", Vector2(272, 240), Vector2(96, 16))
	_settings_button.pressed.connect(_on_settings_pressed)
	var support := PixelButton.new()
	support.support_style = true
	support.position = Vector2(8, 342)
	support.size = Vector2(80, 12)
	support.set_label("SUPPORT US")
	add_child(support)
	support.set_enabled(true)
	support.pressed.connect(_on_support_pressed)


func _start_loops() -> void:
	var shimmer := create_tween()
	shimmer.set_loops()
	shimmer.tween_method(_set_shimmer, -0.2, 1.2, 2.5)
	shimmer.tween_interval(1.2)


func _set_shimmer(value: float) -> void:
	if _title_material != null:
		_title_material.set_shader_parameter("phase", value)


func _animate_bats(delta: float) -> void:
	_frame_acc += delta
	if _frame_acc >= BAT_FRAME_TIME:
		_frame_acc = 0.0
		_bat_frame = (_bat_frame + 1) % _bat_textures.size()
		for bat in _bats:
			bat.texture = _bat_textures[_bat_frame]
	for i in _bats.size():
		var bat: Sprite2D = _bats[i]
		bat.position.x += _bat_speeds[i] * delta
		if bat.position.x > 672.0:
			bat.position.x = -32.0
		bat.position.y = _bat_bases[i] + 18.0 * sin(_time * 2.0 + float(i))


func _animate_idle() -> void:
	for i in _idle.size():
		var card: Sprite2D = _idle[i]
		var phase := float(i) * 0.5
		card.position.y = _idle_bases[i].y + 4.0 * sin(_time * 2.0 + phase)
		card.rotation = deg_to_rad(3.0) * sin(_time * 1.3 + phase)


func _make_label(pos: Vector2, box: Vector2, p_align: int) -> PixelLabel:
	var label := PixelLabel.new()
	label.position = pos
	label.size = box
	label.align = p_align
	add_child(label)
	return label


func _make_button(p_text: String, pos: Vector2, box: Vector2) -> PixelButton:
	var button := PixelButton.new()
	button.label_text = p_text
	button.position = pos
	button.size = box
	add_child(button)
	return button


func _on_classic_pressed() -> void:
	_play_click()
	classic_requested.emit()


func _on_midnight_pressed() -> void:
	_play_click()
	run_requested.emit()


func _on_resume_pressed() -> void:
	_play_click()
	resume_requested.emit()


func _on_settings_pressed() -> void:
	_play_click()
	settings_requested.emit()


func _on_support_pressed() -> void:
	_play_click()
	OS.shell_open(SUPPORT_URL)


func _play_click() -> void:
	if audio != null:
		audio.play("click")
