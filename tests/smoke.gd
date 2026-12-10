extends SceneTree
# Headless rules-engine smoke. Run: godot --headless --script tests/smoke.gd --path .
# Prints FAIL lines and exits 0 only when every check passed. No scene/view dependencies.

var _fails := 0


func _init() -> void:
	_test_deck_and_setup()
	_test_draw_and_redeal()
	_test_tableau_rules()
	_test_foundation_and_win()
	_test_undo()
	_finish()


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails += 1
		print("FAIL: " + msg)


func _finish() -> void:
	if _fails == 0:
		print("SMOKE OK")
		quit(0)
		return
	print("SMOKE FAILED: %d" % _fails)
	quit(1)


# --- helpers ------------------------------------------------------------------

func _card_id(suit: int, rank: int) -> int:
	return suit * 13 + rank - 1


func _engine(tableau: Array, foundations: Array, stock: Array, waste: Array,
		mods: Modifiers, face_override: Dictionary = {}, p_draw_count: int = 1) -> RulesEngine:
	var face := {}
	for col in tableau:
		for id in col:
			face[id] = true
	for pile in foundations:
		for id in pile:
			face[id] = true
	for id in face_override:
		face[id] = face_override[id]
	var state := {
		"draw_count": p_draw_count,
		"mods": mods.to_dict(),
		"tableau": tableau,
		"foundations": foundations,
		"stock": stock,
		"waste": waste,
		"face_up": face,
	}
	return RulesEngine.from_state(state)


func _empty_cols() -> Array:
	return [[], [], [], [], [], [], []]


func _empty_piles() -> Array:
	return [[], [], [], []]


func _all_ids_unique(engine: RulesEngine) -> bool:
	var seen := {}
	for id in range(52):
		var loc := engine.locate(id)
		if loc.is_empty():
			return false
		seen[id] = true
	return seen.size() == 52


# --- sections -----------------------------------------------------------------

func _test_deck_and_setup() -> void:
	var deck := Deck.build_52()
	_check(deck.size() == 52, "deck holds 52 cards")
	var ids := {}
	for card in deck:
		ids[card.id] = true
	_check(ids.size() == 52, "deck ids are unique")
	var engine := RulesEngine.new()
	engine.setup(42, 1, Modifiers.new())
	for c in 7:
		_check(engine.tableau[c].size() == c + 1, "column %d holds %d cards" % [c, c + 1])
		for i in engine.tableau[c].size():
			var card: Card = engine.tableau[c][i]
			var is_top: bool = i == engine.tableau[c].size() - 1
			_check(card.face_up == is_top, "column %d only top face up" % c)
	_check(engine.stock.size() == 24, "stock holds 24 cards")
	_check(engine.waste.is_empty(), "waste starts empty")
	_check(engine.locate(0).get("zone", -1) >= 0, "locate returns a zone for card 0")
	_check(_all_ids_unique(engine), "every card is locatable exactly once")


func _test_draw_and_redeal() -> void:
	var engine := RulesEngine.new()
	engine.setup(42, 1, Modifiers.new())
	var first_drawn: Card = engine.stock.back()
	var ok := true
	for i in 24:
		var before: Card = engine.stock.back()
		var result := engine.draw()
		if result.get("kind", "") != "draw" or result["moved"].size() != 1:
			ok = false
		if engine.waste.back() != before:
			ok = false
	_check(ok, "draw-1 moves one card to the waste, 24 times")
	_check(engine.stock.is_empty(), "24 draw-1 moves empty the stock")
	var redeal := engine.draw()
	_check(redeal.get("kind", "") == "redeal", "draw on an empty stock redeals")
	_check(engine.waste.is_empty(), "redeal empties the waste")
	_check(engine.stock.size() == 24, "redeal refills the stock")
	_check(engine.redeal_count == 1, "redeal count increments")
	_check(engine.stock.back() == first_drawn, "the first card drawn becomes the stock top")
	var draw3 := RulesEngine.new()
	draw3.setup(42, 3, Modifiers.new())
	var sizes_ok := true
	for i in 8:
		var expected: int = mini(3, draw3.stock.size())
		var result := draw3.draw()
		if result["moved"].size() != expected:
			sizes_ok = false
	_check(sizes_ok, "draw-3 moves min(3, stock) cards")
	_check(draw3.stock.is_empty(), "8 draw-3 moves empty the stock")
	var last: Card = draw3.waste.back()
	_check(last.face_up, "the last card moved is face up on the waste")


func _test_tableau_rules() -> void:
	var mods := Modifiers.new()
	var seven_d := _card_id(Card.Suit.DIAMOND, 7)
	var eight_s := _card_id(Card.Suit.SPADE, 8)
	var eight_h := _card_id(Card.Suit.HEART, 8)
	var king_c := _card_id(Card.Suit.CLUB, 13)
	var cols := _empty_cols()
	cols[0] = [seven_d]
	cols[1] = [eight_s]
	var engine := _engine(cols, _empty_piles(), [], [], mods)
	_check(engine.can_move_tableau(0, 0, 1), "7D stacks on 8S")
	_check(not engine.can_move_tableau(1, 0, 0), "8S does not stack on 7D")
	cols[1] = [eight_h]
	var same_color := _engine(cols, _empty_piles(), [], [], mods)
	_check(not same_color.can_move_tableau(0, 0, 1), "7D refuses 8H (same colour)")
	_check(not engine.can_move_tableau(0, 0, 2), "7D refuses an empty column")
	var cols2 := _empty_cols()
	cols2[0] = [king_c]
	var king_engine := _engine(cols2, _empty_piles(), [], [], mods)
	_check(king_engine.can_move_tableau(0, 0, 2), "a King fills an empty column")
	cols[0] = [king_c]
	var king_on_eight := _engine(cols, _empty_piles(), [], [], mods)
	_check(not king_on_eight.can_move_tableau(0, 0, 1), "a King refuses an 8")
	var run_cols := _empty_cols()
	run_cols[4] = [eight_s, seven_d]
	run_cols[5] = [_card_id(Card.Suit.HEART, 9)]
	var run_engine := _engine(run_cols, _empty_piles(), [], [], mods)
	var move := {"kind": "tableau_to_tableau", "from_col": 4, "from_index": 0, "to_col": 5}
	var result := run_engine.play(move)
	_check(result.get("kind", "") == "move", "a 2-card run is a legal move")
	_check(result["moved"].size() == 2, "moving the run start moves both cards")


func _test_foundation_and_win() -> void:
	var mods := Modifiers.new()
	var piles := _empty_piles()
	var cols := _empty_cols()
	for suit in 4:
		for rank in range(1, 13):
			piles[suit].append(_card_id(suit, rank))
		cols[suit] = [_card_id(suit, 13)]
	var engine := _engine(cols, piles, [], [], mods)
	for suit in 4:
		_check(engine.can_move_to_foundation(RulesEngine.Zone.TABLEAU, suit),
			"King of suit %d can go to its foundation" % suit)
	var last := {}
	for suit in 4:
		last = engine.play({"kind": "tableau_to_foundation", "from_col": suit,
			"to_pile": suit})
	_check(engine.is_won(), "four completed foundations win the deal")
	_check(last["events"].has("stack_complete"), "the 13th card completes the stack")
	_check(last["events"].has("win"), "the final foundation card wins the deal")
	var scripted := RulesEngine.new()
	scripted.setup(7, 1, Modifiers.new())
	for i in 60:
		var moves := scripted.all_legal_moves()
		if moves.is_empty():
			break
		scripted.play(moves[0])
	_check(_all_ids_unique(scripted), "60 scripted moves keep every card locatable")
	_check(scripted.play({"kind": "waste_to_tableau", "to_col": 0}).is_empty(),
		"waste-to-tableau on an empty waste is rejected")


func _test_undo() -> void:
	var engine := RulesEngine.new()
	engine.setup(7, 1, Modifiers.new())
	var moves := engine.all_legal_moves()
	_check(not moves.is_empty(), "the opening deal has a legal move")
	var before := engine.to_state()
	var pre_xp := engine.xp
	var played := engine.play(moves[0])
	_check(not played.is_empty(), "the opening move is accepted")
	_check(engine.can_undo(), "undo is available after a move")
	var undone := engine.undo()
	_check(undone.get("kind", "") == "undo", "undo reports its kind")
	var after := engine.to_state()
	_check(after["tableau"] == before["tableau"], "undo restores the tableau")
	_check(after["stock"] == before["stock"], "undo restores the stock")
	_check(after["waste"] == before["waste"], "undo restores the waste")
	_check(after["face_up"] == before["face_up"], "undo restores the face-up map")
	_check(engine.xp == maxi(0, pre_xp - 10), "undo costs 10 XP")
	_check(engine.undo().is_empty(), "undo on an empty stack is rejected")
