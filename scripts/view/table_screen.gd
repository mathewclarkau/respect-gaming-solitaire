class_name TableScreen extends Control

# The game screen: owns the world (background, slots, cards), the HUD and the overlay,
# and translates engine results into animation + audio.

signal exit_requested
signal run_ended(run: RunState)
signal run_progressed(run: RunState)

var engine: RulesEngine
var run: RunState
var is_roguelike := false
var settings: Settings
var audio: GameAudio
var world: Node2D
var card_layer: CardLayer
var hud: Hud
var overlay: Overlay

var _background: Sprite2D
var _slots: Node2D
var _busy := false
var _paused := false
var _run_over := false
var _draw_mode := 1


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_tree()
	_connect_overlay()


func start_classic(draw_mode: int) -> void:
	run = null
	is_roguelike = false
	_draw_mode = draw_mode
	_run_over = false
	_start_deal()


func start_run(p_run: RunState) -> void:
	run = p_run
	is_roguelike = true
	_draw_mode = p_run.draw_mode
	_run_over = false
	_start_deal()


func _build_tree() -> void:
	world = Node2D.new()
	world.name = "World"
	add_child(world)
	_background = Sprite2D.new()
	_background.name = "Background"
	_background.centered = false
	_background.texture = CardTextures.ui("bg_classic")
	world.add_child(_background)
	_slots = Node2D.new()
	_slots.name = "Slots"
	world.add_child(_slots)
	_add_slot(Layout.STOCK)
	_add_slot(Layout.WASTE)
	for i in 4:
		_add_slot(Vector2(float(Layout.FOUND_X0 + i * Layout.COL_DX), 8.0))
	for i in 7:
		_add_slot(Vector2(float(Layout.TAB_X0 + i * Layout.COL_DX), float(Layout.TAB_Y)))
	card_layer = CardLayer.new()
	card_layer.name = "CardLayer"
	world.add_child(card_layer)
	card_layer.dealt.connect(_on_dealt)
	card_layer.draw_requested.connect(_do_draw)
	card_layer.move_requested.connect(_on_table_move)
	card_layer.card_clicked.connect(_on_card_clicked)
	card_layer.move_rejected.connect(_on_move_rejected)
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.undo_pressed.connect(_do_undo)
	hud.menu_pressed.connect(_on_menu_pressed)
	overlay = Overlay.new()
	overlay.name = "Overlay"
	add_child(overlay)


func _connect_overlay() -> void:
	overlay.resume_requested.connect(_on_resume)
	overlay.restart_requested.connect(_restart_deal)
	overlay.exit_requested.connect(_on_overlay_exit)
	overlay.confirm_yes.connect(_restart_deal)
	overlay.win_new_deal.connect(_restart_deal)
	overlay.win_exit.connect(_on_win_exit)
	overlay.undo_requested.connect(_do_undo)
	overlay.banner_done.connect(_start_deal)
	overlay.floor_intro_done.connect(_start_deal)


func _start_deal() -> void:
	var mods := Modifiers.new()
	var deal_seed := randi()
	if run != null:
		mods = run.deal_mods()
		deal_seed = run.deal_seed()
	engine = RulesEngine.new()
	engine.setup(deal_seed, _draw_mode, mods)
	if is_roguelike:
		_background.texture = CardTextures.ui("bg_midnight")
	else:
		_background.texture = CardTextures.ui("bg_classic")
	card_layer.setup(engine, is_roguelike)
	hud.setup(is_roguelike)
	hud.update(engine, run)
	overlay.hide_overlay()
	_busy = true
	audio.play("shuffle")
	card_layer.deal_in()


func _on_dealt() -> void:
	_busy = false
	hud.update(engine, run)
	_after_move()


func _on_table_move(move: Dictionary) -> void:
	if _busy or _paused:
		return
	_on_move(engine.play(move))


func _on_move(result: Dictionary) -> void:
	if result.is_empty():
		audio.play("error")
		card_layer.sync({}, true)
		return
	card_layer.sync(result, true)
	hud.update(engine, run)
	_after_move()


func _after_move() -> void:
	if engine == null:
		return
	if run != null:
		run.fanged_ace_used = engine.mods.uses_of("fanged_ace") > 0
	if engine.is_won():
		_on_win()
		return
	if not engine.has_any_move():
		if is_roguelike:
			_on_lost("NO MORE MOVES")
		else:
			overlay.show_no_moves()
		return
	hud.update(engine, run)


func _on_win() -> void:
	audio.stop_music()
	audio.play("win")
	hud.update(engine, run)
	if not is_roguelike or run == null:
		overlay.show_win_classic(engine.xp)
		return
	var bonus := Scoring.floor_clear(run.floor, engine.mods)
	var choices := run.on_deal_won(engine.xp, bonus)
	if not choices.is_empty():
		run.skip_relic()
	run_progressed.emit(run)
	_start_deal()


func _on_lost(_reason: String) -> void:
	if run == null:
		return
	if run.on_deal_lost():
		run_progressed.emit(run)
		overlay.show_banner("GARLIC WARD. THE FIRST LOSS IS FORGIVEN.")
		return
	_run_over = true
	overlay.show_run_over(run)


func _on_win_exit() -> void:
	exit_requested.emit()


func _on_menu_pressed() -> void:
	if is_roguelike and run != null:
		overlay.show_run_pause(run)
		return
	overlay.show_pause(settings)


func _on_overlay_exit() -> void:
	if _run_over:
		_run_over = false
		run_ended.emit(run)
		return
	if run != null:
		run.abandon()
		run_ended.emit(run)
		return
	exit_requested.emit()


func _on_resume() -> void:
	_paused = false


func _restart_deal() -> void:
	if overlay.is_blocking():
		overlay.hide_overlay()
	_start_deal()


func _on_move_rejected() -> void:
	audio.play("error")


func _on_card_clicked(card_id: int) -> void:
	if _busy or _paused or engine == null:
		return
	var view: CardView = card_layer.views.get(card_id)
	if view == null:
		return
	var move := _smart_move(card_id)
	if move.is_empty():
		audio.play("error")
		TweenKit.shake(view, 1.5, 0.15)
		return
	_on_move(engine.play(move))


func _smart_move(card_id: int) -> Dictionary:
	var loc := engine.locate(card_id)
	if loc.is_empty():
		return {}
	var zone := int(loc["zone"])
	if zone == RulesEngine.Zone.TABLEAU:
		var col := int(loc["col"])
		if engine.can_move_to_foundation(RulesEngine.Zone.TABLEAU, col):
			return {"kind": "tableau_to_foundation", "from_col": col,
				"to_pile": engine.tableau[col].back().suit}
		return _tableau_move(col, int(loc["index"]))
	if zone == RulesEngine.Zone.WASTE:
		if engine.can_move_to_foundation(RulesEngine.Zone.WASTE, 0):
			return {"kind": "waste_to_foundation",
				"to_pile": engine.waste.back().suit}
		return _waste_move()
	return {}


func _tableau_move(col: int, index: int) -> Dictionary:
	for t in 7:
		if t == col or engine.tableau[t].is_empty():
			continue
		if engine.can_move_tableau(col, index, t):
			return {"kind": "tableau_to_tableau", "from_col": col,
				"from_index": index, "to_col": t}
	for t in 7:
		if engine.tableau[t].is_empty() and engine.can_move_tableau(col, index, t):
			return {"kind": "tableau_to_tableau", "from_col": col,
				"from_index": index, "to_col": t}
	return {}


func _waste_move() -> Dictionary:
	for t in 7:
		if engine.tableau[t].is_empty():
			continue
		if engine.can_move_waste_to_tableau(t):
			return {"kind": "waste_to_tableau", "to_col": t}
	for t in 7:
		if engine.tableau[t].is_empty() and engine.can_move_waste_to_tableau(t):
			return {"kind": "waste_to_tableau", "to_col": t}
	return {}


func _do_draw() -> void:
	if _busy or _paused or engine == null:
		return
	_on_move(engine.draw())


func _do_undo() -> void:
	if _busy or _paused or engine == null:
		return
	_on_move(engine.undo())


func _process(_delta: float) -> void:
	_paused = overlay.is_blocking()


func _unhandled_input(event: InputEvent) -> void:
	if _busy or _paused or engine == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			card_layer.press_at(event.position)
		else:
			card_layer.release_at(event.position)
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(
			MOUSE_BUTTON_LEFT):
		card_layer.drag_to(event.position)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if _paused or _busy or engine == null:
		return
	if event.keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		_do_draw()
	elif event.keycode == KEY_U:
		get_viewport().set_input_as_handled()
		_do_undo()
	elif event.keycode == KEY_R and not is_roguelike:
		get_viewport().set_input_as_handled()
		overlay.show_confirm("RESTART THIS DEAL?")
	elif event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_on_menu_pressed()


func _add_slot(at: Vector2) -> void:
	var slot := Sprite2D.new()
	slot.texture = CardTextures.ui("slot")
	slot.centered = false
	slot.position = at
	slot.modulate = Color(1, 1, 1, 0.55)
	_slots.add_child(slot)
