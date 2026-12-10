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
	_check_paint_order(table)
	_check_drag_cancelled_on_pause(table)
	await _check_draw_face(table)
	_check_has_any_move()
	await _check_draw_mode(table, app)
	await _check_seance(table)
	await _check_fast_flips(table)
	_check_every_modal_cancels(table)
	_check_dusk_chip(table)
	await _check_relic_fly(table)
	await _check_run_pause_paint(table, app)
	await _check_abandon(table, app)
	await _check_dusk_after_win(table, app)
	await _check_escape_paths(table)
	await _check_auto_complete_lock(table, app)
	await _check_win_panel_escape(table)
	await _check_ui_hidden_on_menu(table, app)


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
	_check(table.cascade._trail.size() > 0,
		"the cascade keeps its card backdrop behind the win panel")
	table._start_deal()
	await create_timer(DEAL_WAIT).timeout
	_check(table.cascade._trail.is_empty(),
		"a new deal clears the cascade trail (victory cards do not bleed into the next run)")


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
	# Column 3's top in hand: the plan's last move, so it is still held when the cascade
	# takes every card. Parked where the headless pointer sits, so the follow step stays out
	# of the way here (it is checked by _check_drag_cancelled_on_pause).
	table.card_layer.press_at(_card_center(table, engine.tableau[3].back()))
	table.card_layer.drag_to(Vector2.ZERO)
	table._do_auto_complete()
	await create_timer(0.9).timeout
	_check(engine.is_won(), "auto-complete wins the deal")
	_check(not table.overlay.visible, "the win panel waits for the cascade")
	_check(table._busy, "_busy stays set after an auto-complete win")
	if table.card_layer.views.is_empty():
		_check(table.card_layer._dragging.is_empty(),
			"no card stays in hand once the cascade has taken the cards")
	table._do_undo()
	_check(engine.is_won(), "undo is refused while the win cascade runs")
	var waited := 0.0
	while not table.overlay.visible and waited < 8.0:
		await create_timer(0.1).timeout
		waited += 0.1
	_check(table.overlay.visible, "the classic win panel opens after the cascade")
	_check(table._busy, "the table stays locked behind the win panel")
	_check(table.card_layer._dragging.is_empty(), "the win panel opens with no card in hand")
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


func _check_paint_order(table: TableScreen) -> void:
	# The HUD and the modals paint above the board on a dealt classic table. The checks replay
	# Godot's paint order on the live tree (see _paint_items) in the frame each state is made,
	# before any tween or timer can move a card under the probe.
	_check(table.get_global_transform() == Transform2D(),
		"the table sits at the canvas origin (its UI layer shares those coordinates)")
	var items := _paint_items(table)
	for child in table.hud.get_children():
		if child is PixelButton and child.visible:
			_check_topmost(items, table.hud, child.get_global_rect().get_center(),
				"HUD %s button at rest" % child.label_text)
	var presses := [0]
	var count := func() -> void:
		presses[0] += 1
	table.hud.menu_pressed.connect(count)
	var on_menu: Vector2 = _hud_button(table, "MENU").get_global_rect().get_center()
	_click_at(on_menu)
	_check(presses[0] == 1 and table.overlay.visible,
		"a click on the HUD MENU button opens the pause panel")
	var panel: Rect2 = table.overlay._panel.get_global_rect()
	_check_modal_topmost(table, table.overlay, panel, "pause")
	_check_world_below_ui(table, "pause open")
	_click_at(on_menu)
	_check(presses[0] == 1, "the pause dim swallows a click meant for the HUD underneath")
	table.hud.menu_pressed.disconnect(count)
	table.overlay.hide_overlay()
	# Worst case: a card picked up (z_index 1000) parked on a HUD button ...
	var top: Card = table.engine.tableau[6].back()
	var picked: Vector2 = Layout.card_rect(table.card_layer.position_of(top)).get_center()
	table.card_layer.press_at(picked)
	table.card_layer.drag_to(on_menu)
	_check_topmost(_paint_items(table), table.hud, on_menu,
		"the HUD MENU button under a picked-up card")
	# ... then on the panel. Opening the panel takes a card out of the hand now (see
	# _check_drag_cancelled_on_pause), so the panel is opened first and the card is put in
	# hand behind it straight on the layer: a state the table cannot reach by itself,
	# forced here so that the worst case is still painted.
	table._on_menu_pressed()
	table.card_layer.press_at(picked)
	table.card_layer.drag_to(panel.get_center())
	_check_topmost(_paint_items(table), table.overlay, panel.get_center(),
		"the pause panel over a picked-up card")
	_unhold(table)
	table.overlay.hide_overlay()
	var relic_held := _hold_at(table, _card_center(table, top))
	table.relic_choice.open(["bat_wings", "seance", "rat_king"])
	_check_card_let_go(table, relic_held, "the relic choice with a card in hand")
	var relic_panel: Rect2 = table.relic_choice._panel.get_global_rect()
	_check_modal_topmost(table, table.relic_choice, relic_panel, "relic choice")
	_check_world_below_ui(table, "relic choice open")
	# Closed in the same frame it opened, so the slot reveals never get under way.
	table.relic_choice.visible = false
	table.relic_choice._clear()
	_unhold(table)


func _check_drag_cancelled_on_pause(table: TableScreen) -> void:
	# Esc with a card in hand. The pause panel takes the card back in the frame it opens,
	# nothing follows the pointer while it is up or after RESUME, and the next click neither
	# drops nor plays anything. The R key's confirm and the HUD MENU button take it the same
	# way. Every state is read in the frame it is made.
	var layer: CardLayer = table.card_layer
	var engine: RulesEngine = table.engine
	var at: Vector2 = _card_center(table, engine.tableau[6].back())
	var move_count: int = engine.move_count
	var held := _hold_at(table, at, true)
	var view: CardView = held["views"][0]
	_check(held["views"].size() == 1, "a press through the viewport picks the card up")
	_check(view.position != held["rest"][0][0], "the card is in hand, mid-air")
	_press_key(KEY_ESCAPE)
	_check(table.overlay.visible and table.overlay.is_blocking(), "Esc opens the pause panel")
	_check_card_let_go(table, held, "Esc with a card in hand")
	_check(_pointer_moves(table, Vector2(120, 320)) == 0,
		"no card follows the pointer while the pause panel is open")
	_check(not _handler_takes_a_card(table),
		"a press meant for the table picks nothing up under the pause panel")
	_click_at(_overlay_button(table.overlay, "RESUME").get_global_rect().get_center())
	_check(not table.overlay.visible, "RESUME closes the pause panel")
	_check_card_let_go(table, held, "after RESUME")
	_check(_pointer_moves(table, Vector2(100, 300)) == 0,
		"no card follows a motion event after RESUME")
	_click_at(Vector2(320, 330))
	_check_card_let_go(table, held, "after the next click")
	_check(engine.move_count == move_count,
		"the next click plays nothing (move_count %d, was %d)" % [engine.move_count, move_count])
	get_root().push_input(_left_press(at), true)
	_check(layer._dragging == [view], "a press after RESUME picks the card up again")
	_unhold(table)
	held = _hold_at(table, at)
	_press_key(KEY_R)
	_check(table.overlay.visible and table.overlay._confirm_action.is_valid(),
		"R opens the restart confirm")
	_check_card_let_go(table, held, "R with a card in hand")
	table.overlay._on_confirm_no()
	_check(not table.overlay.visible, "NO closes the restart confirm")
	held = _hold_at(table, at)
	_click_at(_hud_button(table, "MENU").get_global_rect().get_center())
	_check(table.overlay.visible and table.overlay.is_blocking(),
		"a click on MENU opens the pause panel")
	_check_card_let_go(table, held, "the MENU click with a card in hand")
	table.overlay.hide_overlay()
	_unhold(table)


func _check_every_modal_cancels(table: TableScreen) -> void:
	# Every panel the table can put up takes the cards in hand back in the frame it opens,
	# whichever widget owns it, and lets the table's handler pick nothing up while it is up.
	# The table is the one _check_fast_flips left: column 0 is a run of two face-up cards and
	# the waste holds one, so a run, the waste top and a single tableau card each take turns.
	var overlay: Overlay = table.overlay
	var choice: RelicChoice = table.relic_choice
	var engine: RulesEngine = table.engine
	var run := RunState.new(3, 1)
	var top: Card = engine.tableau[0].back()
	var under: Card = engine.tableau[0][0]
	var run_at: Vector2 = Layout.card_rect(table.card_layer.position_of(under)).position \
		+ Vector2(20, 5)
	var waste_at: Vector2 = _card_center(table, engine.waste.back())
	var openers := {
		"pause": func() -> void: overlay.show_pause(table.settings),
		"run pause": func() -> void: overlay.show_run_pause(run),
		"settings": func() -> void: overlay.show_settings(table.settings),
		"confirm": func() -> void: overlay.show_confirm("RESTART THIS DEAL?"),
		"win": func() -> void: overlay.show_win_classic(120),
		"no moves": func() -> void: overlay.show_no_moves(),
		"run over": func() -> void: overlay.show_run_over(run),
		"floor intro": func() -> void: overlay.show_floor_intro(2, ["fog"]),
		"relic peek": func() -> void: overlay.show_peek([top, top, top]),
		"grave picker": func() -> void: overlay.show_grave_picker([top]),
		"banner": func() -> void: overlay.show_banner("TEST"),
		"relic choice": func() -> void: choice.open(["bat_wings", "seance", "rat_king"]),
	}
	var sources := {"pause": [run_at, 2], "run pause": [waste_at, 1], "win": [run_at, 2],
		"run over": [waste_at, 1], "relic choice": [run_at, 2]}
	for label in openers:
		var source: Array = sources.get(label, [_card_center(table, top), 1])
		var held := _hold_at(table, source[0])
		var opener: Callable = openers[label]
		opener.call()
		_check(held["views"].size() == source[1], "%s: %d card(s) in hand" % [label, source[1]])
		var open: bool = choice.visible if label == "relic choice" else overlay.is_blocking()
		_check(open, "%s: the modal is open" % label)
		_check_card_let_go(table, held, label)
		_check(not _handler_takes_a_card(table), "%s: the handler picks nothing up" % label)
		overlay.hide_overlay()
		choice.visible = false
		choice._clear()
		_unhold(table)
	# A new deal rebuilds every view: nothing of the old hand may survive it.
	_hold_at(table, _card_center(table, top))
	table.card_layer.setup(engine, false)
	_check(table.card_layer._dragging.is_empty(), "a new deal leaves nothing in hand")
	_unhold(table)


func _check_run_pause_paint(table: TableScreen, app: App) -> void:
	# The same guarantee on a Midnight Deck table, opened with Esc - here with a card in
	# hand, which the run pause panel has to take back like the classic one.
	app.start_run(RunState.new(3, 1))
	await create_timer(DEAL_WAIT).timeout
	var top: Card = table.engine.tableau[6].back()
	var held := _hold_at(table, _card_center(table, top))
	_press_table_escape(table)
	_check(table.overlay.visible and table.run != null,
		"Esc on a run opens the run pause panel")
	_check_card_let_go(table, held, "Esc on a run with a card in hand")
	_check_modal_topmost(table, table.overlay, table.overlay._panel.get_global_rect(),
		"run pause")
	_check_world_below_ui(table, "run pause open")
	table.overlay.hide_overlay()
	_unhold(table)


func _check_ui_hidden_on_menu(table: TableScreen, app: App) -> void:
	# The UI lives on its own canvas layer, which does not follow its parent's visibility by
	# itself: leaving the table with the pause panel open has to take the HUD and the panel
	# along, or both would hang over the title screen.
	table._on_menu_pressed()
	app.show_menu()
	_check(app.menu.visible and not table.visible,
		"MENU leaves the table for the title screen")
	_check(table.overlay.visible, "the pause panel is still open underneath (its own flag)")
	_check(not table.hud.is_visible_in_tree(), "the HUD is not shown on the title screen")
	_check(not table.overlay.is_visible_in_tree(),
		"the open pause panel is not shown on the title screen")
	_check(_paint_items(table).is_empty(),
		"nothing under the table is painted on the title screen")
	app.start_classic()
	await create_timer(DEAL_WAIT).timeout
	_check(table.hud.is_visible_in_tree() and not table._busy,
		"back on the table, the HUD is shown again")


func _check_modal_topmost(table: TableScreen, modal: Control, area: Rect2,
		label: String) -> void:
	# With `modal` open, look at every tableau column's top card and at the middle and two
	# corners of its panel: wherever the board lies under `area`, the modal must be the last
	# thing painted there.
	var items := _paint_items(table)
	var points: Array[Vector2] = [area.get_center(), area.position + Vector2(3, 3),
		area.end - Vector2(3, 3)]
	for c in 7:
		var top: Card = table.engine.tableau[c].back()
		points.append(Layout.card_rect(table.card_layer.position_of(top)).get_center())
	var on_board := 0
	for point in points:
		if not area.has_point(point):
			continue
		if _card_under(items, point):
			on_board += 1
		var topmost := _topmost_at(items, point)
		if topmost != null and (topmost == modal or modal.is_ancestor_of(topmost)):
			continue
		_check(false, "%s: painted on top at %s is %s, not %s"
			% [label, point, _describe(items, topmost), _describe(items, modal)])
	_check(on_board >= 7, "%s: only %d of the probe points had the board underneath"
		% [label, on_board])


func _check_world_below_ui(table: TableScreen, state: String) -> void:
	# Nothing in the world may paint after any part of the UI: the board, its FX and the
	# cascade all stay under the HUD and the modals, whatever z_index a card carries.
	var items := _paint_items(table)
	var last_world := -1
	var first_ui := -1
	for i in items.size():
		var node: CanvasItem = items[i]["node"]
		if node == table.world or table.world.is_ancestor_of(node):
			last_world = i
		elif node != table and first_ui < 0:
			first_ui = i
	if last_world < first_ui:
		return
	_check(false, "%s: a world item paints after the UI has started - %s, then %s"
		% [state, _describe(items, items[last_world]["node"]),
			_describe(items, items[first_ui]["node"])])


func _check_topmost(items: Array, owner: CanvasItem, point: Vector2, label: String) -> void:
	var topmost := _topmost_at(items, point)
	if topmost != null and (topmost == owner or owner.is_ancestor_of(topmost)):
		return
	_check(false, "%s: painted on top at %s is %s, not %s"
		% [label, point, _describe(items, topmost), _describe(items, owner)])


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


# --- paint order ----------------------------------------------------------------------
# Godot paints CanvasItems one canvas layer (CanvasLayer.layer) after another, and inside a
# layer by effective z_index - the item's own z plus its CanvasItem ancestors' z while
# z_as_relative holds - with ties going to tree order. A headless run paints nothing, so the
# checks above replay that order on the live tree and report what would be topmost.

func _paint_items(under: Node) -> Array:
	var items: Array = []
	_walk_paint(under, [0], 0, items)
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["key"] < b["key"])
	return items


func _walk_paint(node: Node, next: Array, layer: int, out: Array) -> void:
	# Depth-first in tree order; next[0] is the rank handed down the walk.
	if node is CanvasLayer:
		layer = node.layer
	if node is CanvasItem:
		var item: CanvasItem = node
		if item.is_visible_in_tree():
			out.append({"node": item, "key": Vector3i(layer, _effective_z(item), next[0]),
				"rect": item.get_global_transform() * _local_rect(item)})
	next[0] += 1
	for child in node.get_children():
		_walk_paint(child, next, layer, out)


func _effective_z(item: CanvasItem) -> int:
	var z := 0
	var node: Node = item
	while node is CanvasItem:
		var ancestor: CanvasItem = node
		z += ancestor.z_index
		if not ancestor.z_as_relative:
			break
		node = ancestor.get_parent()
	return z


func _local_rect(item: CanvasItem) -> Rect2:
	# Controls have a rect and sprites their texture's; anything else here paints without
	# one (particles, the cascade) and only takes part in the ordering.
	if item is Control:
		return Rect2(Vector2.ZERO, item.size)
	if item is Sprite2D:
		var sprite: Sprite2D = item
		return sprite.get_rect()
	return Rect2()


func _topmost_at(items: Array, point: Vector2) -> CanvasItem:
	var topmost: CanvasItem = null
	for entry in items:
		var rect: Rect2 = entry["rect"]
		if rect.has_point(point):
			topmost = entry["node"]
	return topmost


func _card_under(items: Array, point: Vector2) -> bool:
	for entry in items:
		var node: CanvasItem = entry["node"]
		var rect: Rect2 = entry["rect"]
		if node.get_parent() is CardView and rect.has_point(point):
			return true
	return false


func _describe(items: Array, node: CanvasItem) -> String:
	if node == null:
		return "nothing"
	var what := "a card" if node.get_parent() is CardView else str(node.name)
	for entry in items:
		if entry["node"] == node:
			var key: Vector3i = entry["key"]
			return "%s (layer %d, z %d)" % [what, key.x, key.y]
	return "%s (not painted)" % what


func _hud_button(table: TableScreen, text: String) -> PixelButton:
	for child in table.hud.get_children():
		if child is PixelButton and child.label_text == text:
			return child
	return null


func _click_at(pos: Vector2) -> void:
	# A press and a release in canvas coordinates, through the viewport's real input path.
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = pos
		get_root().push_input(event, true)


func _left_press(pos: Vector2) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = pos
	return event


func _motion_event(pos: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.global_position = pos
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	return event


func _press_key(keycode: Key) -> void:
	# A key press through the viewport's real input path, down to the unhandled-key handlers.
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	get_root().push_input(event, true)


# --- cards in hand -----------------------------------------------------------------------
# Helpers that put cards in hand and read what a modal made of them. They end a hold the
# way this suite always has (_dragging = [], sync), so the file also runs to its end unfixed.

func _hold_at(table: TableScreen, at: Vector2, through_viewport := false) -> Dictionary:
	# Picks up what lies under `at` - a card, or the run under a column's top - and drags it
	# mid-air, through the viewport's input path or straight on the card layer. Records each
	# card in hand as it rested: its view, position, z and place in the engine.
	var layer: CardLayer = table.card_layer
	var resting_z := {}
	for id in layer.views:
		resting_z[id] = layer.views[id].z_index
	if through_viewport:
		get_root().push_input(_left_press(at), true)
	else:
		layer.press_at(at)
	var held := {"views": [], "rest": []}
	for view in layer._dragging:
		held["views"].append(view)
		held["rest"].append([view.position, resting_z[view.card.id],
			table.engine.locate(view.card.id)])
	layer.drag_to(Vector2(320, 250))
	return held


func _unhold(table: TableScreen) -> void:
	table.card_layer._dragging = []
	table.card_layer.sync({}, false)


func _card_center(table: TableScreen, card: Card) -> Vector2:
	return Layout.card_rect(table.card_layer.position_of(card)).get_center()


func _overlay_button(overlay: Overlay, text: String) -> PixelButton:
	for child in overlay._content.get_children():
		if child is PixelButton and child.label_text == text:
			return child
	return null


func _check_card_let_go(table: TableScreen, held: Dictionary, label: String) -> void:
	# What a modal has to leave behind, read in the frame it opened: nothing in hand, and
	# every held card exactly where it was - its place in the engine, its position, its z.
	var back := 0
	for i in held["views"].size():
		var view: CardView = held["views"][i]
		var rest: Array = held["rest"][i]
		if table.engine.locate(view.card.id) == rest[2] and view.position == rest[0] \
				and view.z_index == rest[1]:
			back += 1
	var count: int = held["views"].size()
	_check(count > 0, "%s: cards were in hand" % label)
	_check(table.card_layer._dragging.is_empty(), "%s: no card is left in hand" % label)
	_check(back == count, "%s: every held card is back where it was (%d of %d)"
		% [label, back, count])


func _pointer_moves(table: TableScreen, pos: Vector2) -> int:
	# Offers `pos` to every path the pointer has - the viewport (a motion event), the table's
	# handler, the card layer's follow step and drag_to - and returns how many card views
	# moved. A headless run holds no button and its polled pointer stays at the origin, so
	# the pushed event alone could not tell a held card from a free one.
	var layer: CardLayer = table.card_layer
	var before := {}
	for id in layer.views:
		before[id] = layer.views[id].position
	var motion := _motion_event(pos)
	get_root().push_input(motion, true)
	table._unhandled_input(motion)
	layer._process(0.0)
	layer.drag_to(pos)
	var moved := 0
	for id in before:
		moved += 1 if layer.views[id].position != before[id] else 0
	return moved


func _handler_takes_a_card(table: TableScreen) -> bool:
	# Hands TableScreen's own _unhandled_input a press on column 0's top card - the way an
	# event queued behind the one that opened a modal would reach it - and reports whether
	# that press took a card. Cards already in hand stay there: press_at ignores the press.
	var before: int = table.card_layer._dragging.size()
	table._unhandled_input(_left_press(_card_center(table, table.engine.tableau[0].back())))
	var taken := table.card_layer._dragging.size() > before
	if before == 0:
		_unhold(table)
	return taken


func _press_table_escape(table: TableScreen) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	table._unhandled_key_input(event)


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
