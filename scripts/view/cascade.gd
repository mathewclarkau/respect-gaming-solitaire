class_name Cascade extends Node2D

# The classic win cascade: every card becomes a physics particle with a motion trail.

signal finished

const FLOOR_Y := 304.0
const GRAVITY := 600.0
const BOUNCE := 0.78
const TRAIL_CAP := 6000
const MAX_TIME := 6.0

var _cards: Array = []
var _trail: Array = []
var _time := 0.0
var _running := false


func reset() -> void:
	# The last _draw stays painted on a CanvasItem until a new draw is queued;
	# a finished cascade must not leave its frozen card trail over a new deal.
	_running = false
	_cards.clear()
	_trail.clear()
	_time = 0.0
	queue_redraw()


func start(cards: Array) -> void:
	_cards = []
	_trail = []
	_time = 0.0
	for entry in cards:
		var vx := randf_range(-160.0, 160.0)
		if absf(vx) < 60.0:
			vx = 60.0 if vx >= 0.0 else -60.0
		_cards.append({
			"tex": entry["tex"],
			"pos": entry["pos"],
			"vel": Vector2(vx, -randf_range(80.0, 200.0)),
		})
	_running = true


func _process(delta: float) -> void:
	if not _running:
		return
	_time += delta
	var alive: Array = []
	for card in _cards:
		var velocity: Vector2 = card["vel"]
		velocity.y += GRAVITY * delta
		var pos: Vector2 = card["pos"] + velocity * delta
		if pos.y >= FLOOR_Y and velocity.y > 0.0:
			pos.y = FLOOR_Y
			velocity.y = -absf(velocity.y) * BOUNCE
			if absf(velocity.y) < 40.0:
				velocity.y = 0.0
		card["vel"] = velocity
		card["pos"] = pos
		if pos.x < -40.0 or pos.x > 680.0:
			continue
		alive.append(card)
		_trail.append({"tex": card["tex"], "pos": pos})
	while _trail.size() > TRAIL_CAP:
		_trail.pop_front()
	_cards = alive
	queue_redraw()
	if _cards.is_empty() or _time > MAX_TIME:
		_running = false
		finished.emit()


func _draw() -> void:
	for entry in _trail:
		draw_texture(entry["tex"], entry["pos"])
	for card in _cards:
		draw_texture(card["tex"], card["pos"])
