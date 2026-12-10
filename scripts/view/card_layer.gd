class_name CardLayer extends Node2D

# Card views + the input grammar: click (smart move), drag (manual move), stock draw.
# The layer never mutates the engine; it asks, and the table screen plays the result.

signal move_requested(move: Dictionary)
signal draw_requested
signal card_clicked(card_id: int)
signal face_down_clicked(col: int, index: int)
signal move_rejected
signal dealt

const MOVE_THRESHOLD := 4.0
const MOON_COLOR := Color("#FFF4D6")
const GOLD_COLOR := Color("#FFD166")

var engine: RulesEngine
var views: Dictionary = {}
var input_enabled := true
var midnight := false
var mirror_mode := false

var _dragging: Array = []
var _drag_origins: Array = []
var _drag_mouse := Vector2.ZERO
var _press_pos := Vector2.ZERO
var _drag_moved := false
var _seance_view: CardView = null


func setup(p_engine: RulesEngine, p_midnight: bool) -> void:
	engine = p_engine
	midnight = p_midnight
	_seance_view = null
	# Every view is about to be rebuilt: a drag in hand belonged to the old cards.
	_drop_drag()
	for view in views.values():
		view.queue_free()
	views = {}
	for card in engine.stock:
		var view := CardView.new()
		view.setup(card, midnight)
		view.position = Layout.STOCK
		view.z_index = engine.stock.find(card)
		add_child(view)
		views[card.id] = view
	for card in _all_cards():
		if views.has(card.id):
			continue
		var view := CardView.new()
		view.setup(card, midnight)
		view.position = Layout.STOCK
		add_child(view)
		views[card.id] = view
	_apply_z()


func deal_in() -> void:
	for r in 7:
		for c in range(r, 7):
			var card: Card = engine.tableau[c][r]
			var view: CardView = views[card.id]
			view.position = Layout.STOCK
			view.z_index = 500
			view.rotation = deg_to_rad(randf_range(-6.0, 6.0))
			TweenKit.arc_to(view, _tableau_target(c, r), 0.18, 30.0)
			var spin := create_tween()
			spin.tween_property(view, "rotation", 0.0, 0.22)
			await get_tree().create_timer(0.035).timeout
	for c in 7:
		var top: Card = engine.tableau[c][c]
		views[top.id].set_face_up(true, true)
	await get_tree().create_timer(0.32).timeout
	_apply_z()
	dealt.emit()


func sync(result: Dictionary, animate: bool) -> void:
	if views.is_empty():
		return
	var faced := {}
	for card in result.get("moved", []):
		var view: CardView = views.get(card.id)
		if view == null:
			continue
		faced[card.id] = true
		_sync_face(card, animate)
		view.z_index = 1000
		var target := _target_for(card)
		if animate:
			TweenKit.arc_to(view, target, 0.22, 26.0)
		else:
			view.position = target
	for card in result.get("flipped", []):
		faced[card.id] = true
		_sync_face(card, animate)
	for card in result.get("hidden", []):
		faced[card.id] = true
		_sync_face(card, animate)
	for card in result.get("fogged", []):
		var view: CardView = views.get(card.id)
		if view == null:
			continue
		var target := _target_for(card)
		if animate:
			view.create_tween().tween_property(view, "position", target, 0.15)
		else:
			view.position = target
	for id in views:
		var view: CardView = views[id]
		var target := _target_for(view.card)
		if view.position.distance_to(target) >= 0.5:
			if animate:
				view.create_tween().tween_property(view, "position", target, 0.15)
			else:
				view.position = target
		if not faced.has(id):
			_sync_face(view.card, animate)
	_update_seance()
	if animate:
		var settle := create_tween()
		settle.tween_interval(0.26)
		settle.tween_callback(_apply_z)
	else:
		_apply_z()


func show_hint(move: Dictionary) -> void:
	for card in _hint_cards(move):
		var view: CardView = views.get(card.id)
		if view == null:
			continue
		var tween := view.create_tween()
		tween.set_loops(2)
		tween.tween_property(view, "modulate", MOON_COLOR, 0.25)
		tween.tween_property(view, "modulate", GOLD_COLOR, 0.25)
		tween.tween_callback(_clear_modulate.bind(view))


func position_of(card: Card) -> Vector2:
	return _target_for(card)


func set_mirror_mode(on: bool) -> void:
	mirror_mode = on
	for c in 7:
		for card in engine.tableau[c]:
			views[card.id].set_outline(on and not card.face_up)


func take_all_for_cascade() -> Array:
	var out: Array = []
	var tops := {}
	for p in 4:
		if engine.foundations[p].is_empty():
			continue
		var top: Card = engine.foundations[p].back()
		tops[top.id] = true
		out.append(_view_snapshot(top))
	for id in views:
		if tops.has(id):
			continue
		out.append(_view_snapshot_id(id))
	for id in views:
		views[id].queue_free()
	views = {}
	_seance_view = null
	_drop_drag()
	return out


func press_at(pos: Vector2) -> void:
	if engine == null or views.is_empty() or not input_enabled:
		return
	if not _dragging.is_empty():
		return
	if Layout.stock_rect().has_point(pos):
		draw_requested.emit()
		return
	var hit := _card_at(pos)
	if hit.is_empty():
		return
	if mirror_mode and hit["zone"] == RulesEngine.Zone.TABLEAU and not hit["card"].face_up:
		face_down_clicked.emit(hit["col"], hit["index"])
		return
	if not hit["card"].face_up:
		return
	_dragging = []
	if hit["zone"] == RulesEngine.Zone.TABLEAU:
		for i in range(hit["index"], engine.tableau[hit["col"]].size()):
			_dragging.append(views[engine.tableau[hit["col"]][i].id])
	else:
		_dragging.append(views[hit["card"].id])
	_press_pos = pos
	_drag_mouse = pos
	_drag_moved = false
	_drag_origins = []
	for view in _dragging:
		_drag_origins.append(view.position)
		view.z_index = 1000


func drag_to(pos: Vector2) -> void:
	if _dragging.is_empty():
		return
	var delta := pos - _drag_mouse
	_drag_mouse = pos
	for view in _dragging:
		view.position += delta
	if pos.distance_to(_press_pos) > MOVE_THRESHOLD:
		_drag_moved = true


func release_at(pos: Vector2) -> void:
	if _dragging.is_empty():
		return
	var dragged := _dragging
	_dragging = []
	_drag_mouse = pos
	if not _drag_moved:
		card_clicked.emit(dragged[0].card.id)
		_apply_z()
		return
	var move := _build_move(pos, dragged)
	if move.is_empty():
		for i in dragged.size():
			var view: CardView = dragged[i]
			TweenKit.arc_to(view, _drag_origins[i], 0.15, 12.0)
		_apply_z()
		move_rejected.emit()
		return
	move_requested.emit(move)


func cancel_drag() -> void:
	# Runs the moment anything opens over the table (TableScreen wires every modal to it).
	# The cards in hand go straight back to where the engine has them - the move is never
	# played - and no follow state is left for the pointer to pick up again.
	var held := _dragging
	_drop_drag()
	if held.is_empty():
		return
	for entry in held:
		if not is_instance_valid(entry):
			continue
		var view: CardView = entry
		view.position = _target_for(view.card)
	_apply_z()


func _drop_drag() -> void:
	# Forgets the drag in flight without touching a card; press_at sets every field again.
	_dragging = []
	_drag_origins = []
	_drag_mouse = Vector2.ZERO
	_press_pos = Vector2.ZERO
	_drag_moved = false


func _process(_delta: float) -> void:
	if _dragging.is_empty():
		return
	var mouse := get_global_mouse_position()
	if mouse == _drag_mouse:
		return
	drag_to(mouse)


func _build_move(pos: Vector2, dragged: Array) -> Dictionary:
	var card: Card = dragged[0].card
	var loc := engine.locate(card.id)
	if loc.is_empty():
		return {}
	var zone := int(loc["zone"])
	var pile := Layout.foundation_at(pos)
	if pile >= 0 and dragged.size() == 1:
		return _foundation_move(zone, loc, pile)
	var column := Layout.column_at(pos)
	if column < 0:
		return {}
	return _column_move(zone, loc, column)


func _foundation_move(zone: int, loc: Dictionary, pile: int) -> Dictionary:
	if zone == RulesEngine.Zone.TABLEAU:
		return {"kind": "tableau_to_foundation", "from_col": loc["col"],
			"to_pile": pile}
	if zone == RulesEngine.Zone.WASTE:
		return {"kind": "waste_to_foundation", "to_pile": pile}
	return {}


func _column_move(zone: int, loc: Dictionary, column: int) -> Dictionary:
	if zone == RulesEngine.Zone.TABLEAU:
		return {"kind": "tableau_to_tableau", "from_col": loc["col"],
			"from_index": loc["index"], "to_col": column}
	if zone == RulesEngine.Zone.WASTE:
		return {"kind": "waste_to_tableau", "to_col": column}
	if zone == RulesEngine.Zone.FOUNDATION:
		return {"kind": "foundation_to_tableau", "from_pile": loc["col"],
			"to_col": column}
	return {}


func _card_at(pos: Vector2) -> Dictionary:
	for c in 7:
		var column: Array = engine.tableau[c]
		for i in range(column.size() - 1, -1, -1):
			var card: Card = column[i]
			var at := _target_for(card)
			if Layout.card_rect(at).has_point(pos):
				return {"card": card, "zone": RulesEngine.Zone.TABLEAU, "col": c,
					"index": i}
	if not engine.waste.is_empty():
		var top: Card = engine.waste.back()
		if Layout.card_rect(_target_for(top)).has_point(pos):
			return {"card": top, "zone": RulesEngine.Zone.WASTE, "col": -1,
				"index": engine.waste.size() - 1}
	for p in 4:
		if engine.foundations[p].is_empty():
			continue
		var top: Card = engine.foundations[p].back()
		if Layout.card_rect(_target_for(top)).has_point(pos):
			return {"card": top, "zone": RulesEngine.Zone.FOUNDATION, "col": p,
				"index": engine.foundations[p].size() - 1}
	return {}


func _hint_cards(move: Dictionary) -> Array:
	var out: Array = []
	var kind := str(move.get("kind", ""))
	if kind == "tableau_to_tableau":
		var col: Array = engine.tableau[int(move.get("from_col", 0))]
		for i in range(int(move.get("from_index", 0)), col.size()):
			out.append(col[i])
		_append_top(out, int(move.get("to_col", -1)))
	if kind == "waste_to_tableau" and not engine.waste.is_empty():
		out.append(engine.waste.back())
		_append_top(out, int(move.get("to_col", -1)))
	if kind == "tableau_to_foundation":
		var col: Array = engine.tableau[int(move.get("from_col", 0))]
		if not col.is_empty():
			out.append(col.back())
	if kind == "waste_to_foundation" and not engine.waste.is_empty():
		out.append(engine.waste.back())
	if kind == "foundation_to_tableau":
		var pile: Array = engine.foundations[int(move.get("from_pile", 0))]
		if not pile.is_empty():
			out.append(pile.back())
	return out


func _append_top(out: Array, col: int) -> void:
	if col < 0 or col > 6 or engine.tableau[col].is_empty():
		return
	out.append(engine.tableau[col].back())


func _all_cards() -> Array:
	var out: Array = []
	for c in 7:
		out.append_array(engine.tableau[c])
	for p in 4:
		out.append_array(engine.foundations[p])
	out.append_array(engine.waste)
	return out


func _update_seance() -> void:
	if engine == null or engine.seance_top == null:
		_seance_view = null
		return
	if not views.has(engine.seance_top.id):
		_seance_view = null
		return
	_seance_view = views[engine.seance_top.id]
	_seance_view.set_face_up(true, false)
	_seance_view.z_index = 400


func _sync_face(card: Card, animate: bool) -> void:
	var view: CardView = views.get(card.id)
	if view == null or view.face == null:
		return
	# The stock top is shown face-up by Seance while the engine keeps it face down.
	var want: bool = card.face_up or card == engine.seance_top
	# Compare against the face the view is heading for, not the one it shows yet: a flip
	# in flight still counts as its target.
	if view.face_up == want:
		return
	view.set_face_up(want, animate)


func _tableau_target(col: int, index: int) -> Vector2:
	return Layout.tableau_position(col, index, _down_count(col, index))


func _target_for(card: Card) -> Vector2:
	var loc := engine.locate(card.id)
	if loc.is_empty():
		return Layout.STOCK
	var zone := int(loc["zone"])
	if zone == RulesEngine.Zone.TABLEAU:
		loc["down"] = _down_count(int(loc["col"]), int(loc["index"]))
	if zone == RulesEngine.Zone.WASTE:
		loc["count"] = engine.waste.size()
	return Layout.position_for(loc)


func _down_count(col: int, index: int) -> int:
	var down := 0
	for i in index:
		if not engine.tableau[col][i].face_up:
			down += 1
	return down


func _apply_z() -> void:
	if engine == null or views.is_empty():
		return
	for card in engine.stock:
		views[card.id].z_index = engine.stock.find(card)
	for card in engine.waste:
		views[card.id].z_index = 100 + engine.waste.find(card)
	for p in 4:
		for i in engine.foundations[p].size():
			views[engine.foundations[p][i].id].z_index = 200 + p * 13 + i
	for c in 7:
		for i in engine.tableau[c].size():
			views[engine.tableau[c][i].id].z_index = 300 + c * 14 + i
	if _seance_view != null and is_instance_valid(_seance_view):
		_seance_view.z_index = 400


func _clear_modulate(view: CardView) -> void:
	view.modulate = Color(1, 1, 1, 1)


func _view_snapshot(card: Card) -> Dictionary:
	return {"tex": CardTextures.face(card.suit, card.rank), "pos": views[card.id].position}


func _view_snapshot_id(id: int) -> Dictionary:
	return _view_snapshot(views[id].card)
