class_name PixelLabel extends Control

# Draws text with the generated 5x7 font sheet (assets/ui/font.png + font.json).
# One glyph per 6x8 cell, integer scaling only, optional 1px shadow.

const CELL_W := 6
const CELL_H := 8
const GLYPH_W := 5
const GLYPH_H := 7
const SHEET_COLUMNS := 16

static var _sheet: Texture2D = null
static var _glyphs: Dictionary = {}
static var _cell_w := CELL_W
static var _cell_h := CELL_H

var text := ""
var color := Color("#FFF4D6")
var shadow_color := Color("#1B1026")
var font_scale := 1
var align := HORIZONTAL_ALIGNMENT_LEFT


func _ready() -> void:
	_ensure_sheet()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	update_minimum_size()


func set_text(p_text: String) -> void:
	text = p_text
	update_minimum_size()
	queue_redraw()


func set_color(p_color: Color) -> void:
	color = p_color
	queue_redraw()


func _get_minimum_size() -> Vector2:
	return Vector2(_width(), GLYPH_H * _scale())


func _draw() -> void:
	_ensure_sheet()
	if _sheet == null:
		return
	var scale := _scale()
	var lines := text.split("\n")
	for index in lines.size():
		_draw_line(lines[index], index * (_cell_h * scale + scale), scale)


func _draw_line(line: String, y: float, scale: int) -> void:
	var x := _line_x(line)
	for i in line.length():
		var ch := line.substr(i, 1).to_upper()
		var glyph: int = int(_glyphs.get(ch, _glyphs.get(" ", 0)))
		var col := glyph % SHEET_COLUMNS
		var row := int(glyph / float(SHEET_COLUMNS))
		var region := Rect2(col * _cell_w, row * _cell_h, GLYPH_W, GLYPH_H)
		if shadow_color.a > 0.0:
			var shadow_pos := Rect2(x + scale, y + scale, GLYPH_W * scale, GLYPH_H * scale)
			draw_texture_rect_region(_sheet, shadow_pos, region, shadow_color)
		var glyph_pos := Rect2(x, y, GLYPH_W * scale, GLYPH_H * scale)
		draw_texture_rect_region(_sheet, glyph_pos, region, color)
		x += _cell_w * scale


func _line_x(line: String) -> float:
	var line_width := line.length() * _cell_w * _scale()
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		return (size.x - line_width) * 0.5
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		return size.x - line_width
	return 0.0


func _width() -> int:
	var widest := 0
	for line in text.split("\n"):
		widest = maxi(widest, line.length())
	return widest * _cell_w * _scale()


func _scale() -> int:
	return maxi(1, font_scale)


static func _ensure_sheet() -> void:
	if _sheet != null:
		return
	_sheet = load("res://assets/ui/font.png")
	var file := FileAccess.open("res://assets/ui/font.json", FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		return
	_cell_w = int(parsed.get("cell_w", CELL_W))
	_cell_h = int(parsed.get("cell_h", CELL_H))
	var chars := str(parsed.get("chars", ""))
	for i in chars.length():
		_glyphs[chars.substr(i, 1)] = i
