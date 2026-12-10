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
var ui_layer: CanvasLayer
var card_layer: CardLayer
var hud: Hud
var overlay: Overlay
var fx: FxLayer
var cascade: Cascade
var relic_choice: RelicChoice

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
	card_layer.face_down_clicked.connect(_on_face_down_clicked)
	fx = FxLayer.new()
	fx.name = "FxLayer"
	world.add_child(fx)
	cascade = Cascade.new()
	cascade.name = "Cascade"
	world.add_child(cascade)
	# Everything so far lives in the default canvas (layer 0). Card views stack with z_index
	# 0..1000 among themselves (see CardLayer), and z_index only orders items inside one
	# canvas layer, so lifting the UI by z_index was always a race against those numbers.
	# The UI gets a canvas layer of its own instead: nothing in the world can paint over it.
	ui_layer = CanvasLayer.new()
	ui_layer.name = "UiLayer"
	ui_layer.layer = 1
	# A CanvasLayer does not follow its parent's visibility, and App hides this whole screen
	# with `table.visible = false` before it even enters the tree: the layer mirrors it.
	ui_layer.visible = visible
	visibility_changed.connect(func() -> void: ui_layer.visible = visible)
	add_child(ui_layer)
	hud = Hud.new()
	hud.name = "Hud"
	ui_layer.add_child(hud)
	hud.undo_pressed.connect(_do_undo)
	hud.hint_pressed.connect(_do_hint)
	hud.auto_pressed.connect(_do_auto_complete)
	hud.menu_pressed.connect(_on_menu_pressed)
	hud.relic_pressed.connect(_on_relic_action)
	overlay = Overlay.new()
	overlay.name = "Overlay"
	ui_layer.add_child(overlay)
	relic_choice = RelicChoice.new()
	relic_choice.name = "RelicChoice"
	relic_choice.audio = audio
	ui_layer.add_child(relic_choice)


func _connect_overlay() -> void:
	overlay.resume_requested.connect(_on_resume)
	overlay.restart_requested.connect(_restart_deal)
	overlay.exit_requested.connect(_on_overlay_exit)
	overlay.win_new_deal.connect(_restart_deal)
	overlay.win_exit.connect(_on_win_exit)
	overlay.undo_requested.connect(_do_undo)
	overlay.banner_done.connect(_start_deal)
	overlay.floor_intro_done.connect(_start_deal)
	overlay.grave_picked.connect(_on_grave_picked)
	relic_choice.relic_picked.connect(_on_relic_chosen)
	# Whatever opens over the table takes the cards in hand back first. Each widget reports
	# it from the one place it builds a modal, so no opener can forget.
	overlay.opened.connect(card_layer.cancel_drag)
	relic_choice.opened.connect(card_layer.cancel_drag)


func _start_deal() -> void:
	if not is_roguelike and settings != null:
		_draw_mode = settings.draw_mode
	var mods := Modifiers.new()
	var deal_seed := randi()
	if run != null:
		mods = run.deal_mods()
		deal_seed = run.deal_seed()
	engine = RulesEngine.new()
	engine.setup(deal_seed, _draw_mode, mods)
	if is_roguelike:
		_background.texture = CardTextures.ui("bg_midnight")
		audio.play_music("midnight")
	else:
		_background.texture = CardTextures.ui("bg_classic")
		audio.play_music("classic")
	card_layer.setup(engine, is_roguelike)
	hud.setup(is_roguelike)
	hud.update(engine, run)
	overlay.hide_overlay()
	_busy = true
	cascade.reset()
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
	_play_events(result)
	hud.update(engine, run)
	_after_move()


func _play_events(result: Dictionary) -> void:
	var events: Array = result.get("events", [])
	var landing := _landing(result.get("moved", []))
	if str(result.get("kind", "")) == "undo":
		audio.play("undo")
		fx.flash(Color("#120A1F"), 0.2)
	if events.has("draw") or events.has("flip"):
		audio.play("flip")
	if events.has("redeal"):
		audio.play("shuffle")
		fx.flash(Color("#4A2C6A"), 0.25)
	if events.has("move"):
		audio.play("move")
	if events.has("foundation"):
		audio.play("foundation")
		fx.burst(landing)
	if events.has("stack_complete"):
		fx.shower(landing)
		TweenKit.shake(world, 3.0, 0.25)
		fx.float_text(landing, str(result.get("xp_text", "")), Color("#FFD166"))
		hud.pop_xp()
		audio.play("foundation")
	if events.has("vampire_drain"):
		fx.flash(Color("#C8102E"), 0.3)
		fx.float_text(Vector2(296, 22), "-5", Color("#C8102E"))
		audio.play("drain")
	if events.has("fog"):
		fx.flash(Color("#4A2C6A"), 0.3)
		audio.play("shuffle")
	if events.has("seance"):
		audio.play("reveal")
	if events.has("grave") or events.has("mirror"):
		fx.burst(landing, Color("#FFD166"))
		audio.play("reveal")
	if events.has("ace_power") or events.has("rat_power"):
		fx.burst(landing, Color("#FFD166"))
		audio.play("reveal")
	if events.has("cursed_empty"):
		fx.flash(Color("#C8102E"), 0.2)
		audio.play("error")
	if events.has("dusk_timeout"):
		fx.flash(Color("#C8102E"), 0.5)
		audio.play("drain")


func _landing(moved: Array) -> Vector2:
	if moved.is_empty():
		return Vector2(320, 180)
	var card: Card = moved[moved.size() - 1]
	return card_layer.position_of(card) + Vector2(20, 28)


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
	_busy = true
	audio.stop_music()
	audio.play("win")
	hud.update(engine, run)
	var won_cards := card_layer.take_all_for_cascade()
	if not is_roguelike or run == null:
		cascade.start(won_cards)
		await cascade.finished
		overlay.show_win_classic(engine.xp)
		return
	var bonus := Scoring.floor_clear(run.floor, engine.mods)
	fx.float_text(Vector2(288, 40), "FLOOR CLEAR +%d" % bonus, Color("#FFD166"))
	cascade.start(won_cards)
	await cascade.finished
	var choices := run.on_deal_won(engine.xp, bonus)
	if choices.is_empty():
		run.skip_relic()
		run_progressed.emit(run)
		_floor_intro()
		return
	relic_choice.set_fly_target(hud.relic_slot_position(run.relics.size()))
	relic_choice.open(choices)


func _on_lost(reason: String) -> void:
	if run == null:
		return
	audio.stop_music()
	if reason.begins_with("DUSK"):
		fx.flash(Color("#C8102E"), 0.5)
		audio.play("drain")
	if run.on_deal_lost():
		run_progressed.emit(run)
		overlay.show_banner("GARLIC WARD. THE FIRST LOSS IS FORGIVEN.")
		return
	_run_over = true
	overlay.show_run_over(run)


func _on_win_exit() -> void:
	exit_requested.emit()


func _on_menu_pressed() -> void:
	audio.play("click")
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


func _on_relic_action(id: String) -> void:
	if _busy or _paused or engine == null:
		return
	if id == "third_eye":
		var cards := engine.relic_peek_stock()
		if cards.is_empty():
			audio.play("error")
			return
		audio.play("reveal")
		overlay.show_peek(cards)
		hud.update(engine, run)
	elif id == "mirror_deck":
		card_layer.set_mirror_mode(true)
		overlay.toast("PICK A FACE-DOWN CARD")
	elif id == "grave_deal":
		if engine.waste.size() > 1:
			overlay.show_grave_picker(engine.waste)
		else:
			_on_move(engine.relic_grave_deal(-1))


func _on_face_down_clicked(col: int, index: int) -> void:
	if _busy or _paused or engine == null:
		return
	card_layer.set_mirror_mode(false)
	_on_move(engine.relic_flip_face_down(col, index))
	hud.update(engine, run)


func _on_grave_picked(index: int) -> void:
	if engine == null:
		return
	_on_move(engine.relic_grave_deal(index))
	hud.update(engine, run)


func _on_relic_chosen(id: String) -> void:
	if run == null:
		return
	run.pick_relic(id)
	run_progressed.emit(run)
	_floor_intro()


func _floor_intro() -> void:
	var known: Array = []
	if engine != null:
		known = engine.mods.rules.duplicate()
	var fresh: Array = []
	for id in run.rules:
		if not known.has(id):
			fresh.append(id)
	overlay.show_floor_intro(run.floor, fresh)


func _do_hint() -> void:
	if _busy or _paused or engine == null:
		return
	var move := HintFinder.find(engine)
	if move.is_empty():
		audio.play("error")
		overlay.toast("NO MOVES FOUND")
		return
	if str(move.get("kind", "")) == "relic":
		overlay.toast("USE YOUR RELIC")
		audio.play("hint")
		return
	card_layer.show_hint(move)
	audio.play("hint")


func _do_auto_complete() -> void:
	if _busy or _paused or engine == null:
		return
	var plan := HintFinder.auto_plan(engine)
	if plan.is_empty():
		audio.play("error")
		return
	_busy = true
	for move in plan:
		_on_move(engine.play(move))
		await get_tree().create_timer(0.12).timeout
		# _on_win() has locked the table and owns it until the panel or the next deal.
		if engine.is_won():
			return
	_busy = false
	_after_move()


func _process(delta: float) -> void:
	_paused = overlay.is_blocking()
	if engine == null or _busy or _paused or run == null:
		return
	if not engine.mods.has_rule("dusk") or engine.mods.dusk_limit <= 0.0:
		return
	if engine.is_won():
		return
	var result := engine.tick(delta)
	hud.set_timer(engine.mods.dusk_limit - engine.mods.dusk_elapsed)
	if not result.is_empty():
		_on_lost("DUSK. TIME IS UP.")


func _unhandled_input(event: InputEvent) -> void:
	if _busy or _paused or engine == null:
		return
	# A modal is asked live, not through _paused (which _process refreshes once a frame):
	# in the frame one opens, this handler already meets it closed.
	if overlay.is_blocking() or relic_choice.visible:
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
	elif event.keycode == KEY_H:
		get_viewport().set_input_as_handled()
		_do_hint()
	elif event.keycode == KEY_A:
		get_viewport().set_input_as_handled()
		_do_auto_complete()
	elif event.keycode == KEY_R and not is_roguelike:
		get_viewport().set_input_as_handled()
		overlay.show_confirm("RESTART THIS DEAL?", _restart_deal)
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
