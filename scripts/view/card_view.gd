class_name CardView extends Node2D

# One card on the table: face sprite + back sprite sharing the same top-left origin.

const OUTLINE_COLOR := Color("#F2B134")
const OUTLINE_RECT := Rect2(-1, -1, 42, 58)

var card: Card
var face: Sprite2D
var back: Sprite2D
var outline := false


func setup(p_card: Card, midnight: bool) -> void:
	card = p_card
	face = Sprite2D.new()
	face.centered = false
	face.texture = CardTextures.face(card.suit, card.rank)
	add_child(face)
	back = Sprite2D.new()
	back.centered = false
	back.texture = CardTextures.back(midnight)
	add_child(back)
	refresh()


func set_face_up(flag: bool, animate: bool) -> Tween:
	if not animate:
		card.face_up = flag
		refresh()
		return null
	return TweenKit.flip(self, flag)


func refresh() -> void:
	if face != null:
		face.visible = card.face_up
	if back != null:
		back.visible = not card.face_up
	queue_redraw()


func set_outline(on: bool) -> void:
	outline = on
	queue_redraw()


func _draw() -> void:
	if outline:
		draw_rect(OUTLINE_RECT, OUTLINE_COLOR, false, 1.0)
