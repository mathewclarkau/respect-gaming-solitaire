class_name PixelButton extends TextureButton

# TextureButton with the generated chrome and a centered PixelLabel.

const LABEL_COLOR := Color("#FFF4D6")
const LABEL_HOVER := Color("#FFD166")
const LABEL_DIM := Color("#7A6A8A")

var label_text := ""
var label: PixelLabel
var support_style := false

var _enabled_visual := true


func _ready() -> void:
	ignore_texture_size = true
	stretch_mode = TextureButton.STRETCH_SCALE
	if not support_style:
		texture_normal = load("res://assets/ui/button_normal.png")
		texture_hover = load("res://assets/ui/button_hover.png")
		texture_pressed = load("res://assets/ui/button_pressed.png")
	label = PixelLabel.new()
	label.name = "Label"
	label.align = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	resized.connect(_on_resized)
	mouse_entered.connect(_on_hover_changed.bind(true))
	mouse_exited.connect(_on_hover_changed.bind(false))
	_refresh()


func set_label(p_text: String) -> void:
	label_text = p_text
	_refresh()


func set_enabled(on: bool) -> void:
	_enabled_visual = on
	disabled = not on
	_refresh()


func _refresh() -> void:
	if label == null:
		return
	label.text = label_text
	label.color = LABEL_COLOR if _enabled_visual else LABEL_DIM
	label.size = size
	label.position = Vector2(0, floorf((size.y - 7.0 * label.font_scale) * 0.5))
	label.queue_redraw()


func _on_resized() -> void:
	_refresh()


func _on_hover_changed(hovering: bool) -> void:
	if label == null:
		return
	if support_style:
		label.set_color(LABEL_HOVER if hovering else LABEL_DIM)
	elif hovering and _enabled_visual:
		label.set_color(LABEL_HOVER)
	else:
		label.set_color(LABEL_COLOR if _enabled_visual else LABEL_DIM)
