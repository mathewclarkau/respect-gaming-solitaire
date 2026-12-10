class_name CardView extends Node2D

# One card on the table: face sprite + back sprite sharing the same top-left origin.
# The view owns the face it shows. Card.face_up is engine state: it is read here once,
# in setup(), and never written. CardLayer keeps the two in step through set_face_up().

const OUTLINE_COLOR := Color("#F2B134")
const OUTLINE_RECT := Rect2(-1, -1, 42, 58)

var card: Card
var face: Sprite2D
var back: Sprite2D
var outline := false
var face_up := false
var _flip: Tween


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
	set_face_up(card.face_up, false)


func set_face_up(flag: bool, animate: bool) -> Tween:
	# A new face always supersedes a flip in flight, so the view can never land on a stale
	# face after the engine has moved on (a fast draw -> redeal or draw -> undo).
	if _flip != null and _flip.is_valid():
		_flip.kill()
		if not animate:
			scale = Vector2.ONE
	_flip = null
	face_up = flag
	if not animate:
		refresh()
		return null
	_flip = TweenKit.flip(self)
	return _flip


func refresh() -> void:
	if face != null:
		face.visible = face_up
	if back != null:
		back.visible = not face_up
	queue_redraw()


func set_outline(on: bool) -> void:
	outline = on
	queue_redraw()


func _draw() -> void:
	if outline:
		draw_rect(OUTLINE_RECT, OUTLINE_COLOR, false, 1.0)
