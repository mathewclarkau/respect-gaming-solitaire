extends SceneTree
# Headless scene-tree regression test: table layout, face reconciliation, overlays and the
# run machine's edge cases. Run:
#   godot --headless --script tests/view_smoke.gd --path .
# Prints FAIL lines and exits 0 only when every check passed. The operator's save files
# (user://saves/runs.json, user://settings.json) are backed up and restored around the run.

const RUNS_PATH := "user://saves/runs.json"
const SETTINGS_PATH := "user://settings.json"
const DEAL_WAIT := 2.6
const SETTLE := 0.5

var _fails := 0
var _runs_text := ""
var _runs_existed := false
var _settings_text := ""
var _settings_existed := false


func _init() -> void:
	_backup_user_files()
	await _run()
	_restore_user_files()
	_finish()


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails += 1
		print("FAIL: " + msg)


func _finish() -> void:
	if _fails == 0:
		print("VIEW SMOKE OK")
		quit(0)
		return
	print("VIEW SMOKE FAILED: %d" % _fails)
	quit(1)


func _run() -> void:
	var scene = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(scene)
	await process_frame
	var app: App = scene
	_check_boot_menu(app)
	app.start_classic()
	await create_timer(DEAL_WAIT).timeout
	var table: TableScreen = app.table
	_check(table.engine != null, "a classic deal is running")
	_check_deal_positions(table)
	await _check_draw_face(table)
	_check_has_any_move()
	await _check_draw_mode(table, app)
	await _check_seance(table)
	await _check_fast_flips(table)
	_check_dusk_chip(table)
	await _check_relic_fly(table)
	await _check_abandon(table, app)
	await _check_dusk_after_win(table, app)
	await _check_escape_paths(table)
	await _check_auto_complete_lock(table, app)
	await _check_win_panel_escape(table)


func _check_boot_menu(app: App) -> void:
	# Boot state: the title screen is up, nothing is open over it, and the menu's overlay already
	# holds the app settings (the table's overlay is handed them the same way). The settings
	# panel has exactly one opener on the menu: its SETTINGS button.
	var overlay: Overlay = app.menu.overlay
	_check(app.menu.visible and not app.table.visible, "the menu is the screen shown at boot")
	_check(not overlay.visible, "the menu overlay is closed at boot")
	_check(not overlay.is_blocking(), "the menu overlay does not block the menu at boot")
	_check(overlay.settings == app.settings, "the menu overlay was handed the app settings")
	app._on_menu_settings()
	_check(overlay.visible and overlay.settings == app.settings,
		"the menu SETTINGS button is what opens the settings panel")
	overlay._on_back()
	_check(not overlay.visible, "BACK closes the menu settings panel")


func _check_deal_positions(table: TableScreen) -> void:
	var checked := 0
	for c in 7:
		for i in table.engine.tableau[c].size():
			var card: Card = table.engine.tableau[c][i]
			var view: CardView = table.card_layer.views.get(card.id)
			if view == null:
				_check(false, "card %d has a view" % card.id)
				continue
			var target: Vector2 = table.card_layer.position_of(card)
			_check(view.position.distance_to(target) < 0.5,
				"card %d rests on its slot (col %d idx %d: %s vs %s)"
					% [card.id, c, i, view.position, target])
			checked += 1
	_check(checked == 28, "all 28 dealt tableau cards were checked")


func _check_draw_face(table: TableScreen) -> void:
	var before: int = table.engine.waste.size()
	table._do_draw()
	await create_timer(SETTLE).timeout
	_check(table.engine.waste.size() > before, "the draw puts cards on the waste")
	var card: Card = table.engine.waste.back()
	var view: CardView = table.card_layer.views.get(card.id)
	_check(view != null and view.face.visible, "the drawn card shows its face")
	_check(view != null and not view.back.visible, "the drawn card hides its back")
	if not table.engine.stock.is_empty():
		var stock_word: Card = table.engine.stock.back()
		var stock_view: CardView = table.card_layer.views.get(stock_word.id)
		_check(stock_view != null and not stock_view.face.visible,
			"stock cards keep their backs")


func _check_has_any_move() -> void:
	var cols := [[], [], [], [], [], [], []]
	cols[0] = [_card_id(Card.Suit.HEART, 2)]
	var face := {}
	face[_card_id(Card.Suit.HEART, 2)] = true
	face[_card_id(Card.Suit.SPADE, 1)] = true
	var state := {
		"draw_count": 1,
		"mods": Modifiers.new().to_dict(),
		"tableau": cols,
		"foundations": [[_card_id(Card.Suit.SPADE, 1)], [], [], []],
		"stock": [],
		"waste": [],
		"face_up": face,
	}
	var engine := RulesEngine.from_state(state)
	_check(engine.has_any_move(), "a foundation exit counts as a move")
	_check(HintFinder.find(engine).get("kind", "") == "foundation_to_tableau",
		"the hint falls back to the foundation exit")
	var move := {"kind": "foundation_to_tableau", "from_pile": 0, "to_col": 0}
	_check(not engine.play(move).is_empty(), "the foundation exit is accepted")
	var grave_mods := Modifiers.new()
	grave_mods.relics["grave_deal"] = true
	var grave_state := {
		"draw_count": 1,
		"mods": grave_mods.to_dict(),
		"tableau": [[], [], [], [], [], [], []],
		"foundations": [[], [], [], []],
		"stock": [],
		"waste": [_card_id(Card.Suit.CLUB, 5)],
		"face_up": {},
	}
	var grave_engine := RulesEngine.from_state(grave_state)
	grave_engine.mods.rules = ["cursed_stock"]
	grave_engine.mods.cursed_limit = 0
	_check(grave_engine.has_any_move(), "an unused Grave Deal counts as a move")
	_check(HintFinder.find(grave_engine).get("kind", "") == "relic",
		"the hint falls back to the relic action")


func _check_draw_mode(table: TableScreen, app: App) -> void:
	app.settings.draw_mode = 3
	table.start_classic(1)
	await create_timer(DEAL_WAIT).timeout
	_check(table.engine.draw_count == 3, "a restart honours the current draw mode")
	app.settings.draw_mode = 1


func _check_seance(table: TableScreen) -> void:
	var mods := Modifiers.new()
	mods.relics["seance"] = true
	var engine := RulesEngine.new()
	engine.setup(42, 1, mods)
	table.engine = engine
	table.card_layer.setup(engine, false)
	# Every draw goes through the view at a click cadence, so the flip tweens are in
	# play exactly as in real play (drawing straight on the engine hides the bug).
	for i in 24:
		table._do_draw()
		await create_timer(0.04).timeout
	table._do_draw()
	# Sample inside the 90 ms window, before a stale flip callback could hide the reveal
	# or write a face back into the engine.
	await create_timer(0.04).timeout
	_check(engine.seance_top != null, "the redeal sets the seance top")
	if engine.seance_top == null:
		return
	var view: CardView = table.card_layer.views.get(engine.seance_top.id)
	_check(not engine.seance_top.face_up, "the reveal never writes the engine's face_up")
	_check(_face_up_in_stock(engine) == 0, "the engine keeps every stock card face down")
	await create_timer(SETTLE).timeout
	_check(view != null and view.face.visible, "the seance top is revealed face-up")
	_check(view != null and not view.back.visible, "the seance top hides its back")
	_check(_faces_in_stock(table, [engine.seance_top.id]) == 0,
		"only the seance top shows a face in the stock")
	_check(not engine.seance_top.face_up,
		"the settled stock top is still face down in the engine")
	_check(_face_up_in_stock(engine) == 0,
		"the settled stock is face down in the engine")
	table._do_draw()
	await create_timer(SETTLE).timeout
	_check(engine.seance_top == null, "drawing clears the seance marker")
	_check(view != null and view.face.visible, "the seance card stays face-up on the waste")
	_check(view != null and not view.back.visible, "the drawn seance card hides its back")


func _check_fast_flips(table: TableScreen) -> void:
	# A flip lasts 180 ms; a normal fast double-click lands inside it. Whatever the engine
	# did last must win, and the view must never write a face back into the engine.
	var a := _card_id(Card.Suit.CLUB, 2)
	var b := _card_id(Card.Suit.CLUB, 3)
	# draw -> redeal, 40 ms apart: both drawn cards are mid-flip when the redeal lands.
	var engine := _flip_engine([a, b], [])
	table.engine = engine
	table.card_layer.setup(engine, false)
	table._do_draw()
	await create_timer(0.04).timeout
	table._do_draw()
	await create_timer(0.04).timeout
	table._do_draw()
	await create_timer(SETTLE).timeout
	_check(engine.stock.size() == 2 and engine.waste.is_empty(),
		"the fast redeal rebuilds the stock")
	_check(_face_up_in_stock(engine) == 0,
		"a fast draw->redeal leaves no face-up card in the engine's stock")
	_check(_faces_in_stock(table, []) == 0,
		"every stock view shows its back after a fast draw->redeal")
	# draw -> undo, 40 ms apart: the card is mid-flip when the undo puts it back.
	engine = _flip_engine([a, b], [])
	table.engine = engine
	table.card_layer.setup(engine, false)
	table._do_draw()
	await create_timer(0.04).timeout
	table._do_undo()
	await create_timer(SETTLE).timeout
	_check(engine.stock.back().id == b, "undo puts the drawn card back on the stock")
	_check(not engine.stock.back().face_up,
		"a fast draw->undo leaves the engine's stock card face down")
	_check(_faces_in_stock(table, []) == 0,
		"every stock view shows its back after a fast draw->undo")
	# redeal -> draw, 40 ms apart: the card is mid-flip to its back when it is drawn.
	engine = _flip_engine([a, b], [])
	table.engine = engine
	table.card_layer.setup(engine, false)
	table._do_draw()
	table._do_draw()
	await create_timer(SETTLE).timeout
	table._do_draw()
	await create_timer(0.04).timeout
	table._do_draw()
	await create_timer(SETTLE).timeout
	var top: Card = engine.waste.back()
	var view: CardView = table.card_layer.views.get(top.id)
	_check(top.id == b and top.face_up,
		"a card drawn during the redeal flip lands face-up in the engine")
	_check(view != null and view.face.visible,
		"a card drawn during the redeal flip shows its face")
	_check(view != null and not view.back.visible,
		"a card drawn during the redeal flip hides its back")
	_check(engine.stock.size() == 1 and engine.stock.back().id == a,
		"only the other card is left in the stock")
	_check(_face_up_in_stock(engine) == 0,
		"the rest of the stock stays face down in the engine")
	_check(_faces_in_stock(table, []) == 0, "the rest of the stock shows its back")


func _flip_engine(stock: Array, waste: Array) -> RulesEngine:
	var cols := [[], [], [], [], [], [], []]
	cols[0] = [_card_id(Card.Suit.SPADE, 9), _card_id(Card.Suit.HEART, 8)]
	var state := {
		"draw_count": 1,
		"mods": Modifiers.new().to_dict(),
		"tableau": cols,
		"foundations": [[], [], [], []],
		"stock": stock,
		"waste": waste,
		"face_up": {_card_id(Card.Suit.SPADE, 9): true, _card_id(Card.Suit.HEART, 8): true},
	}
	return RulesEngine.from_state(state)


func _face_up_in_stock(engine: RulesEngine) -> int:
	var count := 0
	for card in engine.stock:
		if card.face_up:
			count += 1
	return count


func _faces_in_stock(table: TableScreen, skip: Array) -> int:
	var count := 0
	for card in table.engine.stock:
		if skip.has(card.id):
			continue
		var view: CardView = table.card_layer.views.get(card.id)
		if view != null and view.face.visible:
			count += 1
	return count


func _check_dusk_chip(table: TableScreen) -> void:
	var mods := Modifiers.new()
	mods.rules = ["dusk"]
	mods.dusk_limit = 600.0
	var state := {
		"draw_count": 1,
		"mods": mods.to_dict(),
		"tableau": [[], [], [], [], [], [], []],
		"foundations": [[], [], [], []],
		"stock": [],
		"waste": [],
		"face_up": {},
	}
	var engine := RulesEngine.from_state(state)
	table.hud.setup(true)
	var text: String = table.hud._chip_text("dusk", engine)
	_check(text == "DUSK 10:00", "the dusk chip shows the real clock before the first tick (%s)"
		% text)


func _check_relic_fly(table: TableScreen) -> void:
	var choice: RelicChoice = table.relic_choice
	if choice == null:
		_check(false, "the relic choice overlay exists")
		return
	choice.set_fly_target(Vector2(160, 32))
	choice.open(["bat_wings", "seance", "rat_king"])
	await create_timer(2.4).timeout
	_check(choice.visible, "the relic reveal is open")
	_check(choice._slots.size() == 3, "three relic slots were built")
	if choice._slots.size() != 3:
		return
	var sprite: Sprite2D = choice._slots[0]["sprite"]
	choice._pick(0)
	await create_timer(0.52).timeout
	if is_instance_valid(sprite):
		_check(sprite.global_position.distance_to(Vector2(160, 32)) < 1.0,
			"the chosen relic lands on the HUD slot (%s)" % sprite.global_position)
	else:
		_check(false, "the chosen relic sprite was freed before it could be checked")
	await create_timer(0.3).timeout


func _check_abandon(table: TableScreen, app: App) -> void:
	app.start_run(RunState.new(5, 1))
	await create_timer(DEAL_WAIT).timeout
	_check(table.run != null, "a Midnight Deck run is active")
	var engine_before: RulesEngine = table.engine
	var exits := [0]
	table.overlay.exit_requested.connect(func() -> void: exits[0] += 1)
	table.overlay._on_abandon()
	await process_frame
	table.overlay._on_confirm_yes()
	await create_timer(0.6).timeout
	_check(exits[0] == 1, "YES on the abandon confirm exits the run once")
	_check(table.engine == engine_before, "abandoning does not deal a new game")


func _check_dusk_after_win(table: TableScreen, app: App) -> void:
	app.start_run(RunState.new(9, 1))
	await create_timer(DEAL_WAIT).timeout
	var mods := Modifiers.new()
	mods.rules = ["dusk"]
	mods.dusk_limit = 0.2
	var state := _near_win_state(mods)
	var engine := RulesEngine.from_state(state)
	table.engine = engine
	table.card_layer.setup(engine, true)
	await process_frame
	for suit in 4:
		var win_move := {"kind": "tableau_to_foundation", "from_col": suit,
			"to_pile": suit}
		table._on_move(engine.play(win_move))
	await create_timer(1.0).timeout
	_check(engine.is_won(), "the deal was won")
	_check(not table._run_over, "a won deal is not lost to the clock during the cascade")
	if table.run != null:
		_check(table.run.phase != RunState.Phase.RUN_OVER, "the run survives the win")
	await create_timer(6.4).timeout
	table.relic_choice.visible = false
	table.overlay.hide_overlay()


func _check_escape_paths(table: TableScreen) -> void:
	var overlay: Overlay = table.overlay
	if overlay.floor_intro_done.is_connected(table._start_deal):
		overlay.floor_intro_done.disconnect(table._start_deal)
	if overlay.banner_done.is_connected(table._start_deal):
		overlay.banner_done.disconnect(table._start_deal)
	var intro := [0]
	overlay.floor_intro_done.connect(func() -> void: intro[0] += 1)
	overlay.show_floor_intro(2, ["fog"])
	await process_frame
	_press_escape(overlay)
	await process_frame
	_check(intro[0] == 1, "Esc on the floor intro emits floor_intro_done")
	_check(not overlay.visible, "the floor intro closes on Esc")
	var banner := [0]
	overlay.banner_done.connect(func() -> void: banner[0] += 1)
	overlay.show_banner("TEST")
	await process_frame
	_press_escape(overlay)
	await process_frame
	_check(banner[0] == 1, "Esc on the garlic banner emits banner_done")
	var exits := [0]
	overlay.exit_requested.connect(func() -> void: exits[0] += 1)
	overlay.show_run_over(RunState.new(1, 1))
	await process_frame
	_press_escape(overlay)
	await process_frame
	_check(exits[0] == 1, "Esc on the run-over panel exits the run")


func _check_auto_complete_lock(table: TableScreen, app: App) -> void:
	# A classic win reached through auto-complete: the table must stay locked through the
	# cascade and behind the panel, exactly as it is after a win by hand.
	app.start_classic()
	await create_timer(DEAL_WAIT).timeout
	var engine := RulesEngine.from_state(_near_win_state(Modifiers.new()))
	table.engine = engine
	table.card_layer.setup(engine, false)
	await process_frame
	table._do_auto_complete()
	await create_timer(0.9).timeout
	_check(engine.is_won(), "auto-complete wins the deal")
	_check(not table.overlay.visible, "the win panel waits for the cascade")
	_check(table._busy, "_busy stays set after an auto-complete win")
	table._do_undo()
	_check(engine.is_won(), "undo is refused while the win cascade runs")
	var waited := 0.0
	while not table.overlay.visible and waited < 8.0:
		await create_timer(0.1).timeout
		waited += 0.1
	_check(table.overlay.visible, "the classic win panel opens after the cascade")
	_check(table._busy, "the table stays locked behind the win panel")
	# Leave the panel open for _check_win_panel_escape().


func _check_win_panel_escape(table: TableScreen) -> void:
	# The classic YOU WIN panel is open (see _check_auto_complete_lock). The cascade has
	# taken every card view, so the only usable way out is a new deal.
	var won: RulesEngine = table.engine
	var deals := [0]
	table.overlay.win_new_deal.connect(func() -> void: deals[0] += 1)
	_press_escape(table.overlay)
	await process_frame
	_check(deals[0] == 1, "Esc on the YOU WIN panel asks for a new deal")
	_check(not table.overlay.visible, "the YOU WIN panel closes on Esc")
	await create_timer(DEAL_WAIT).timeout
	_check(table.engine != won and not table.engine.is_won(),
		"a fresh deal replaced the won one")
	_check(not table._busy, "the table is playable again after Esc on the win panel")
	_check(table.card_layer.views.size() == 52, "the fresh deal dealt all 52 cards")


func _press_escape(overlay: Overlay) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	overlay._unhandled_key_input(event)


func _near_win_state(mods: Modifiers) -> Dictionary:
	var piles := [[], [], [], []]
	var cols := [[], [], [], [], [], [], []]
	var face := {}
	for suit in 4:
		for rank in range(1, 13):
			piles[suit].append(_card_id(suit, rank))
			face[_card_id(suit, rank)] = true
		cols[suit] = [_card_id(suit, 13)]
		face[_card_id(suit, 13)] = true
	return {
		"draw_count": 1,
		"mods": mods.to_dict(),
		"tableau": cols,
		"foundations": piles,
		"stock": [],
		"waste": [],
		"face_up": face,
	}


func _card_id(suit: int, rank: int) -> int:
	return suit * 13 + rank - 1


func _backup_user_files() -> void:
	_runs_existed = FileAccess.file_exists(RUNS_PATH)
	if _runs_existed:
		_runs_text = _read_text(RUNS_PATH)
	_settings_existed = FileAccess.file_exists(SETTINGS_PATH)
	if _settings_existed:
		_settings_text = _read_text(SETTINGS_PATH)


func _restore_user_files() -> void:
	_restore_file(RUNS_PATH, _runs_text, _runs_existed)
	_restore_file(SETTINGS_PATH, _settings_text, _settings_existed)


func _restore_file(path: String, text: String, existed: bool) -> void:
	if not existed:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(text)
	file.close()


func _read_text(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text
