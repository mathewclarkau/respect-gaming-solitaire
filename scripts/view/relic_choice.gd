class_name RelicChoice extends Control

# Slot-machine relic reveal: three card backs spin in, land on real relic icons and the
# chosen one flies to the HUD.

signal relic_picked(id: String)
signal opened

const SLOT_X0 := 140.0
const SLOT_Y := 84.0
const SLOT_DX := 120.0
const SLOT_W := 80.0
const SLOT_H := 112.0
const PANEL_RECT := Rect2(60, 50, 520, 270)
const GOLD := Color("#F2B134")
const GOLD_LIGHT := Color("#FFD166")
const DESC_WIDTH := 18

var audio: GameAudio

var _choices: Array = []
var _slots: Array = []
var _fly_target := Vector2(320, 32)
var _chosen := false
var _hover := -1
var _dim: ColorRect
var _panel: NinePatchRect
var _fx: FxLayer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_dim = ColorRect.new()
	_dim.color = Color(0.07, 0.04, 0.12, 200.0 / 255.0)
	_dim.size = Vector2(640, 360)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	_panel = NinePatchRect.new()
	_panel.texture = load("res://assets/ui/panel.png")
	_panel.patch_margin_left = 4
	_panel.patch_margin_right = 4
	_panel.patch_margin_top = 4
	_panel.patch_margin_bottom = 4
	_panel.position = PANEL_RECT.position
	_panel.size = PANEL_RECT.size
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	var title := PixelLabel.new()
	title.position = Vector2(PANEL_RECT.position.x, 60)
	title.size = Vector2(PANEL_RECT.size.x, 14)
	title.align = HORIZONTAL_ALIGNMENT_CENTER
	title.font_scale = 2
	title.set_color(GOLD)
	title.set_text("CHOOSE A RELIC")
	add_child(title)
	_fx = FxLayer.new()
	add_child(_fx)


func set_fly_target(pos: Vector2) -> void:
	_fly_target = pos


func open(choices: Array) -> void:
	_choices = choices
	_chosen = false
	_hover = -1
	_clear()
	visible = true
	for i in _choices.size():
		_build_slot(i, str(_choices[i]))
	for i in _choices.size():
		_reveal_slot(i)
	# TableScreen answers by taking any cards in hand back.
	opened.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or _chosen:
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_1:
		_pick(0)
	elif event.keycode == KEY_2:
		_pick(1)
	elif event.keycode == KEY_3:
		_pick(2)


func _draw() -> void:
	if _hover < 0:
		return
	var rect := Rect2(SLOT_X0 + float(_hover) * SLOT_DX - 2.0, SLOT_Y - 2.0,
		SLOT_W + 4.0, SLOT_H + 4.0)
	draw_rect(rect, GOLD, false, 1.0)


func _build_slot(index: int, id: String) -> void:
	var origin := Vector2(SLOT_X0 + float(index) * SLOT_DX, SLOT_Y)
	var slot := Control.new()
	slot.position = origin
	slot.size = Vector2(SLOT_W, SLOT_H)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(slot)
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.texture = CardTextures.back(true)
	sprite.scale = Vector2(2.0, 2.0)
	slot.add_child(sprite)
	var button := Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.size = Vector2(SLOT_W, SLOT_H)
	button.pressed.connect(_on_slot_pressed.bind(index))
	button.mouse_entered.connect(_on_hover.bind(index))
	button.mouse_exited.connect(_on_hover_out.bind(index))
	slot.add_child(button)
	var definition: Dictionary = Relics.DEFS.get(id, {})
	var name_label := _make_label(str(definition.get("name", id)), origin.y + 120.0,
		HORIZONTAL_ALIGNMENT_CENTER, GOLD_LIGHT)
	var desc := _wrap(str(definition.get("desc", "")), DESC_WIDTH)
	var desc_label := _make_label(desc, origin.y + 134.0, HORIZONTAL_ALIGNMENT_CENTER,
		Color("#F4E4C1"))
	name_label.visible = false
	desc_label.visible = false
	_slots.append({
		"sprite": sprite,
		"name": name_label,
		"desc": desc_label,
		"revealed": false,
	})


func _make_label(text: String, y: float, p_align: int, color: Color) -> PixelLabel:
	var label := PixelLabel.new()
	label.position = Vector2(SLOT_X0 - 30.0, y)
	label.size = Vector2(SLOT_DX + 20.0, 10)
	label.align = p_align
	label.set_color(color)
	label.set_text(text)
	add_child(label)
	return label


func _reveal_slot(index: int) -> void:
	await get_tree().create_timer(float(index) * 0.4).timeout
	if not visible or _chosen:
		return
	var slot: Dictionary = _slots[index]
	var sprite: Sprite2D = slot["sprite"]
	var squash := sprite.create_tween()
	squash.tween_property(sprite, "scale:x", 0.0, 0.15)
	await squash.finished
	if not visible or _chosen:
		return
	for spin in 3:
		sprite.texture = CardTextures.relic(_random_relic())
		sprite.scale.x = 0.25
		await get_tree().create_timer(0.08).timeout
		if not visible:
			return
	sprite.texture = CardTextures.relic(str(_choices[index]))
	var grow := sprite.create_tween()
	grow.tween_property(sprite, "scale:x", 2.15, 0.12)
	grow.tween_property(sprite, "scale:x", 2.0, 0.06)
	await grow.finished
	slot["revealed"] = true
	(slot["name"] as PixelLabel).visible = true
	(slot["desc"] as PixelLabel).visible = true
	var center := Vector2(SLOT_X0 + float(index) * SLOT_DX + SLOT_W * 0.5,
		SLOT_Y + SLOT_H * 0.5)
	_fx.burst(center, GOLD_LIGHT)
	if audio != null:
		audio.play("reveal")


func _on_hover(index: int) -> void:
	if index >= _slots.size() or not _slots[index]["revealed"]:
		return
	_hover = index
	var sprite: Sprite2D = _slots[index]["sprite"]
	sprite.scale = Vector2(2.2, 2.2)
	queue_redraw()


func _on_hover_out(_index: int) -> void:
	if _hover < 0:
		return
	var sprite: Sprite2D = _slots[_hover]["sprite"]
	if sprite != null and is_instance_valid(sprite):
		sprite.scale = Vector2(2.0, 2.0)
	_hover = -1
	queue_redraw()


func _on_slot_pressed(index: int) -> void:
	_pick(index)


func _pick(index: int) -> void:
	if _chosen or index < 0 or index >= _slots.size():
		return
	if not _slots[index]["revealed"]:
		return
	_chosen = true
	_hover = -1
	queue_redraw()
	var sprite: Sprite2D = _slots[index]["sprite"]
	var parent_position: Vector2 = sprite.get_parent().global_position
	var travel := _fly_target - parent_position
	var tween := sprite.create_tween()
	tween.set_parallel(true)
	tween.tween_property(sprite, "position", travel, 0.5)
	tween.tween_property(sprite, "scale", Vector2(0.6, 0.6), 0.5)
	for i in _slots.size():
		if i == index:
			continue
		var other: Sprite2D = _slots[i]["sprite"]
		other.create_tween().tween_property(other, "modulate:a", 0.0, 0.3)
	await get_tree().create_timer(0.55).timeout
	visible = false
	_clear()
	relic_picked.emit(str(_choices[index]))


func _random_relic() -> String:
	var index := randi() % Relics.ALL.size()
	return str(Relics.ALL[index])


func _wrap(text: String, width: int) -> String:
	var words := text.split(" ")
	var lines: Array = []
	var line := ""
	for word in words:
		var candidate := str(word) if line.is_empty() else line + " " + str(word)
		if candidate.length() > width and not line.is_empty():
			lines.append(line)
			line = str(word)
		else:
			line = candidate
	if not line.is_empty():
		lines.append(line)
	return "\n".join(lines)


func _clear() -> void:
	for slot in _slots:
		var name_label = slot["name"]
		var desc_label = slot["desc"]
		if name_label != null and is_instance_valid(name_label):
			name_label.queue_free()
		if desc_label != null and is_instance_valid(desc_label):
			desc_label.queue_free()
		var sprite: Sprite2D = slot["sprite"]
		if sprite != null and is_instance_valid(sprite):
			sprite.get_parent().queue_free()
	_slots = []
