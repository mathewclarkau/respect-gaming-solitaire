extends SceneTree
# Headless rules-engine smoke. Run: godot --headless --script tests/smoke.gd --path .
# Prints FAIL lines and exits 0 only when every check passed. No scene/view dependencies.

var _fails := 0


func _init() -> void:
	_test_deck_and_setup()
	_test_draw_and_redeal()
	_test_tableau_rules()
	_test_foundation_and_win()
	_test_non_uncovering_moves()
	_test_undo()
	_test_relics()
	_test_floor_rules()
	_test_run_state()
	_test_persistence()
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


func _test_non_uncovering_moves() -> void:
	# 9♠ is buried under 8♥ beside a free 9♣ with ♠ at 8 on the foundation. Nothing frees a
	# column or uncovers a card, yet 8♥→9♣ sets up 9♠ for the foundation.
	var nine_s := _card_id(Card.Suit.SPADE, 9)
	var eight_h := _card_id(Card.Suit.HEART, 8)
	var nine_c := _card_id(Card.Suit.CLUB, 9)
	var cols := _empty_cols()
	cols[0] = [nine_s, eight_h]
	cols[1] = [nine_c]
	var piles := _empty_piles()
	for rank in range(1, 9):
		piles[Card.Suit.SPADE].append(_card_id(Card.Suit.SPADE, rank))
	var engine := _engine(cols, piles, [], [], Modifiers.new())
	_check(not engine.can_draw(), "the buried-nine position has no draw")
	_check(engine.has_any_move(), "a non-uncovering tableau move keeps the deal alive")
	var hint := HintFinder.find(engine)
	_check(_is_shift(hint, 0, 1, 1), "the hint offers 8♥→9♣ (got %s)" % [hint])
	_check(not engine.play(hint).is_empty(), "the hinted shift is accepted")
	var to_foundation := {"kind": "tableau_to_foundation", "from_col": 0,
		"to_pile": Card.Suit.SPADE}
	_check(not engine.play(to_foundation).is_empty(),
		"the shift uncovers 9♠ for the foundation")
	_check(engine.foundations[Card.Suit.SPADE].size() == 9, "9♠ reaches the foundation")
	# An uncovering move still outranks a shift in the move list and the hint.
	var seven_d := _card_id(Card.Suit.DIAMOND, 7)
	var six_s := _card_id(Card.Suit.SPADE, 6)
	var seven_c := _card_id(Card.Suit.CLUB, 7)
	var ranked_cols := _empty_cols()
	ranked_cols[0] = [nine_s, eight_h]
	ranked_cols[1] = [nine_c]
	ranked_cols[2] = [seven_c, six_s]
	ranked_cols[3] = [seven_d]
	var ranked := _engine(ranked_cols, _empty_piles(), [], [], Modifiers.new(),
		{seven_c: false})
	var moves := ranked.all_legal_moves()
	var uncover := _shift_index(moves, 2, 1, 3)
	var shift := _shift_index(moves, 0, 1, 1)
	_check(uncover >= 0 and shift > uncover,
		"an uncovering move is listed before a shift (uncover %d shift %d)" % [uncover, shift])
	_check(moves.size() == 2, "each tableau move is listed once (%s)" % [moves])
	_check(_is_shift(HintFinder.find(ranked), 2, 1, 3),
		"the hint still prefers the uncovering move")
	var king_cols := _empty_cols()
	king_cols[0] = [_card_id(Card.Suit.SPADE, 13)]
	var dead := _engine(king_cols, _empty_piles(), [], [], Modifiers.new())
	_check(not dead.has_any_move(), "a lone king beside an empty column is still a dead deal")


func _is_shift(move: Dictionary, from_col: int, from_index: int, to_col: int) -> bool:
	if move.get("kind", "") != "tableau_to_tableau":
		return false
	return int(move.get("from_col", -1)) == from_col \
		and int(move.get("from_index", -1)) == from_index \
		and int(move.get("to_col", -1)) == to_col


func _shift_index(moves: Array, from_col: int, from_index: int, to_col: int) -> int:
	for i in moves.size():
		if _is_shift(moves[i], from_col, from_index, to_col):
			return i
	return -1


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


func _test_relics() -> void:
	var king_s := _card_id(Card.Suit.SPADE, 13)
	var king_h := _card_id(Card.Suit.HEART, 13)
	var ace_d := _card_id(Card.Suit.DIAMOND, 1)
	var five_c := _card_id(Card.Suit.CLUB, 5)
	var king_cols := _empty_cols()
	king_cols[0] = [king_s]
	king_cols[1] = [king_h]
	var king_move := {"kind": "tableau_to_tableau", "from_col": 0, "from_index": 0,
		"to_col": 1}
	var plain := _engine(king_cols, _empty_piles(), [], [], Modifiers.new())
	_check(plain.play(king_move).is_empty(), "king-on-king needs the Rat King relic")
	var rat_mods := Modifiers.new()
	rat_mods.relics["rat_king"] = true
	var rat := _engine(king_cols, _empty_piles(), [], [], rat_mods)
	var rat_result := rat.play(king_move)
	_check(rat_result["events"].has("rat_power"), "Rat King allows one king-on-king")
	_check(rat.mods.uses_of("rat_king") == 1, "the Rat King use is counted")
	var spent_mods := Modifiers.new()
	spent_mods.relics["rat_king"] = true
	spent_mods.uses["rat_king"] = 1
	var spent := _engine(king_cols, _empty_piles(), [], [], spent_mods)
	_check(spent.play(king_move).is_empty(), "a spent Rat King is refused")
	var ace_cols := _empty_cols()
	ace_cols[0] = [ace_d]
	ace_cols[1] = [five_c]
	var ace_move := {"kind": "tableau_to_tableau", "from_col": 0, "from_index": 0,
		"to_col": 1}
	var plain_ace := _engine(ace_cols, _empty_piles(), [], [], Modifiers.new())
	_check(plain_ace.play(ace_move).is_empty(), "an Ace on a 5 needs Fanged Ace")
	var fang_mods := Modifiers.new()
	fang_mods.relics["fanged_ace"] = true
	var fang := _engine(ace_cols, _empty_piles(), [], [], fang_mods)
	var ace_result := fang.play(ace_move)
	_check(ace_result["events"].has("ace_power"), "Fanged Ace fires its event")
	_check(fang.mods.uses_of("fanged_ace") == 1, "Fanged Ace use is counted")
	fang.mods.reset_deal()
	_check(fang.mods.uses_of("fanged_ace") == 1, "Fanged Ace survives reset_deal")
	var coffin_mods := Modifiers.new()
	coffin_mods.relics["coffin_double"] = true
	var coffin := _prepare_win(coffin_mods)
	var coffin_last := {}
	for suit in 4:
		coffin_last = coffin.play({"kind": "tableau_to_foundation", "from_col": suit,
			"to_pile": suit})
	_check(int(coffin_last["xp_delta"]) == 210, "Coffin Double pays 200 for a stack")
	var moon_mods := Modifiers.new()
	moon_mods.blood_moon = true
	var moon_piles := _empty_piles()
	moon_piles[0] = [_card_id(Card.Suit.SPADE, 1)]
	var moon_cols := _empty_cols()
	moon_cols[0] = [_card_id(Card.Suit.SPADE, 2)]
	var moon := _engine(moon_cols, moon_piles, [], [], moon_mods)
	var moon_result := moon.play({"kind": "tableau_to_foundation", "from_col": 0,
		"to_pile": 0})
	_check(int(moon_result["xp_delta"]) == 15, "Blood Moon pays 15 for a foundation card")
	var eye_mods := Modifiers.new()
	eye_mods.relics["third_eye"] = true
	var eye := RulesEngine.new()
	eye.setup(42, 1, eye_mods)
	var expected := [eye.stock[eye.stock.size() - 1], eye.stock[eye.stock.size() - 2],
		eye.stock[eye.stock.size() - 3]]
	var peeked := eye.relic_peek_stock()
	_check(peeked == expected, "Third Eye peeks the next three stock cards")
	_check(eye.relic_peek_stock().is_empty(), "Third Eye is once per deal")
	var mirror_mods := Modifiers.new()
	mirror_mods.relics["mirror_deck"] = true
	var seven_d := _card_id(Card.Suit.DIAMOND, 7)
	var mirror_cols := _empty_cols()
	mirror_cols[0] = [seven_d]
	var mirror := _engine(mirror_cols, _empty_piles(), [], [], mirror_mods, {seven_d: false})
	var flip := mirror.relic_flip_face_down(0, 0)
	_check(int(flip.get("xp_delta", 0)) == 5, "Mirror Deck pays 5 XP for the flip")
	_check(mirror.tableau[0][0].face_up, "Mirror Deck flips the card face up")
	_check(mirror.relic_flip_face_down(0, 0).is_empty(), "Mirror Deck is once per deal")
	var grave_mods := Modifiers.new()
	grave_mods.relics["grave_deal"] = true
	var grave := RulesEngine.new()
	grave.setup(42, 1, grave_mods)
	grave.draw()
	var drawn: Card = grave.waste.back()
	var grave_result := grave.relic_grave_deal(-1)
	_check(grave.stock.back() == drawn, "Grave Deal returns the waste top to the stock")
	_check(grave_result["events"].has("grave"), "Grave Deal fires its event")
	_check(grave.relic_grave_deal(-1).is_empty(), "Grave Deal is once per deal")
	var seance_mods := Modifiers.new()
	seance_mods.relics["seance"] = true
	var seance := RulesEngine.new()
	seance.setup(42, 1, seance_mods)
	for i in 24:
		seance.draw()
	seance.draw()
	_check(seance.seance_top == seance.stock.back(), "Seance reveals the stock top on redeal")
	var no_seance := RulesEngine.new()
	no_seance.setup(42, 1, Modifiers.new())
	for i in 24:
		no_seance.draw()
	no_seance.draw()
	_check(no_seance.seance_top == null, "no Seance means no reveal")
	var bat_mods := Modifiers.new()
	bat_mods.relics["bat_wings"] = true
	var bat := RulesEngine.new()
	bat.setup(7, 1, bat_mods)
	for i in 2:
		var moves := bat.all_legal_moves()
		if moves.is_empty():
			break
		bat.play(moves[0])
	var first_undo := bat.undo()
	_check(int(first_undo.get("xp_delta", -1)) == 0, "the first Bat Wings undo is free")
	var second_undo := bat.undo()
	_check(int(second_undo.get("xp_delta", 0)) == -10, "the second undo costs 10 XP")


func _prepare_win(mods: Modifiers) -> RulesEngine:
	var piles := _empty_piles()
	var cols := _empty_cols()
	for suit in 4:
		for rank in range(1, 13):
			piles[suit].append(_card_id(suit, rank))
		cols[suit] = [_card_id(suit, 13)]
	return _engine(cols, piles, [], [], mods)


func _test_floor_rules() -> void:
	var cursed_mods := Modifiers.new()
	cursed_mods.rules = ["cursed_stock"]
	cursed_mods.cursed_limit = 3
	var cursed := RulesEngine.new()
	cursed.setup(42, 1, cursed_mods)
	_check(cursed.mods.cursed_limit == 3, "cursed_stock sets the redeal limit")
	for i in 24:
		cursed.draw()
	var last := {}
	for i in 3:
		last = cursed.draw()
		for j in 24:
			cursed.draw()
	_check(cursed.redeal_count == 3, "cursed_stock allows exactly three redeals")
	_check(last["events"].has("cursed_empty"), "the last redeal reports cursed_empty")
	_check(not cursed.can_draw(), "a cursed stock with no redeal left cannot draw")
	_check(cursed.draw()["events"].has("cursed_empty"),
		"a blocked draw still reports cursed_empty")
	var hex_mods := Modifiers.new()
	hex_mods.rules = ["hexed_suits"]
	hex_mods.hexed_suit = Card.Suit.HEART
	var seven_h := _card_id(Card.Suit.HEART, 7)
	var eight_s := _card_id(Card.Suit.SPADE, 8)
	var hex_cols := _empty_cols()
	hex_cols[0] = [seven_h]
	hex_cols[1] = [eight_s]
	var hex_piles := _empty_piles()
	for rank in range(1, 7):
		hex_piles[Card.Suit.HEART].append(_card_id(Card.Suit.HEART, rank))
	var hexed := _engine(hex_cols, hex_piles, [], [], hex_mods)
	_check(not hexed.can_move_tableau(0, 0, 1),
		"a hexed suit will not stack on the tableau")
	_check(not hexed.can_move_tableau(0, 0, 2),
		"a hexed suit will not fill an empty column")
	_check(hexed.can_move_to_foundation(RulesEngine.Zone.TABLEAU, 0),
		"a hexed suit still reaches its foundation")
	var dusk_mods := Modifiers.new()
	dusk_mods.rules = ["dusk"]
	dusk_mods.dusk_limit = 600.0
	var dusk := RulesEngine.new()
	dusk.setup(42, 1, dusk_mods)
	_check(dusk.tick(599.0).is_empty(), "dusk does not fire early")
	var dusk_result := dusk.tick(2.0)
	_check(dusk_result["events"].has("dusk_timeout"), "dusk fires when the clock runs out")
	_check(dusk.mods.dusk_expired, "the expired flag sticks")
	var vamp_mods := Modifiers.new()
	vamp_mods.rules = ["vampire"]
	var vamp_moves := _vampire_moves()
	var vamp := _vampire_engine(vamp_mods)
	var plain := _vampire_engine(Modifiers.new())
	var vamp_last := {}
	var plain_last := {}
	for i in 3:
		vamp_last = vamp.play(vamp_moves[i])
		plain_last = plain.play(vamp_moves[i])
	_check(vamp_last["events"].has("vampire_drain"), "the third move triggers the vampire")
	_check(int(vamp_last["xp_delta"]) == int(plain_last["xp_delta"]) - 5,
		"the vampire drains exactly 5 XP")
	var fog_mods := Modifiers.new()
	fog_mods.rules = ["fog"]
	var hidden := []
	for i in 6:
		hidden.append(_card_id(Card.Suit.CLUB, i + 2))
	var fog_cols := _empty_cols()
	fog_cols[0] = [hidden[0], hidden[1]]
	fog_cols[1] = [hidden[2], hidden[3]]
	fog_cols[2] = [hidden[4], hidden[5]]
	fog_cols[3] = [_card_id(Card.Suit.SPADE, 12)]
	var fog_face := {}
	for id in hidden:
		fog_face[id] = false
	var fog_waste := [_card_id(Card.Suit.HEART, 9), _card_id(Card.Suit.DIAMOND, 4)]
	var fog := _engine(fog_cols, _empty_piles(), [], fog_waste, fog_mods, fog_face)
	var before := _face_down_ids(fog)
	var fog_result := fog.draw()
	_check(fog_result["events"].has("fog"), "Fog fires on a redeal")
	_check(fog_result["fogged"].size() == 6, "Fog relocates all six face-down cards")
	_check(_face_down_ids(fog) == before, "the fogged multiset is unchanged")


func _vampire_moves() -> Array:
	return [
		{"kind": "tableau_to_tableau", "from_col": 0, "from_index": 0, "to_col": 1},
		{"kind": "tableau_to_tableau", "from_col": 1, "from_index": 0, "to_col": 2},
		{"kind": "tableau_to_tableau", "from_col": 2, "from_index": 0, "to_col": 3},
	]


func _vampire_engine(mods: Modifiers) -> RulesEngine:
	var cols := _empty_cols()
	cols[0] = [_card_id(Card.Suit.DIAMOND, 7)]
	cols[1] = [_card_id(Card.Suit.SPADE, 8)]
	cols[2] = [_card_id(Card.Suit.HEART, 9)]
	cols[3] = [_card_id(Card.Suit.SPADE, 10)]
	return _engine(cols, _empty_piles(), [], [], mods)


func _face_down_ids(engine: RulesEngine) -> Array:
	var out := []
	for c in 7:
		for card in engine.tableau[c]:
			if not card.face_up:
				out.append(card.id)
	out.sort()
	return out


func _test_run_state() -> void:
	var run := RunState.new(7, 1)
	_check(run.floor == 1, "a new run starts on floor 1")
	_check(run.deal_mods().rules.is_empty(), "floor 1 has no floor rules")
	var choices := run.on_deal_won(100, 100)
	_check(run.phase == RunState.Phase.RELIC_CHOICES, "a win opens the relic choice")
	_check(run.xp_run == 200, "the win banks deal XP plus the floor bonus")
	_check(choices.size() == 3, "three relics are offered")
	var unique := {}
	for id in choices:
		unique[id] = true
		_check(not run.relics.has(id), "an owned relic is never offered again")
	_check(unique.size() == 3, "the offered relics are distinct")
	run.pick_relic(choices[0])
	_check(run.floor == 2, "picking a relic advances the floor")
	_check(run.rules.size() == 2, "floor 2 adds two floor rules")
	_check(run.phase == RunState.Phase.DEAL, "picking a relic deals the next floor")
	var loss := RunState.new(7, 1)
	_check(not loss.on_deal_lost(), "a loss without Garlic Ward ends the run")
	_check(loss.phase == RunState.Phase.RUN_OVER, "the run is over after a loss")
	var garlic := RunState.new(7, 1)
	garlic.relics = ["garlic_ward"]
	_check(garlic.on_deal_lost(), "Garlic Ward forgives the first loss")
	_check(garlic.floor == 1, "the forgiven loss keeps the floor")
	_check(garlic.deal_attempt == 1, "the forgiven loss bumps the deal attempt")
	_check(not garlic.on_deal_lost(), "Garlic Ward only works once")
	var copy := RunState.from_dict(run.to_dict())
	_check(copy.floor == run.floor, "run floor round-trips")
	_check(copy.xp_run == run.xp_run, "run XP round-trips")
	_check(copy.relics == run.relics, "run relics round-trip")
	_check(copy.rules == run.rules, "run rules round-trip")
	_check(copy.phase == run.phase, "run phase round-trips")


func _test_persistence() -> void:
	var path := "user://saves/smoke_test.json"
	_check(Persist.save_json(path, {"a": 1}), "save_json writes to user://saves")
	var loaded := Persist.load_json(path)
	_check(loaded.get("a", 0) == 1, "load_json returns the stored payload")
	_check(int(loaded.get("save_version", 0)) == 1, "the save carries the version")
	var stale := FileAccess.open(path, FileAccess.WRITE)
	stale.store_string("{\"save_version\": 99, \"a\": 1}")
	stale.close()
	_check(Persist.load_json(path).is_empty(), "a future save version is rejected")
	DirAccess.remove_absolute(path)
	_check(not FileAccess.file_exists(path), "the smoke save file is cleaned up")
	var run_data := Persist.load_run_data()
	_check(run_data.has("best_run"), "run data has best_run")
	_check(run_data.has("total_xp"), "run data has total_xp")
	_check(run_data.has("run"), "run data has run")
	var backup := ""
	var had_settings := FileAccess.file_exists(Persist.SETTINGS_PATH)
	if had_settings:
		var existing := FileAccess.open(Persist.SETTINGS_PATH, FileAccess.READ)
		if existing != null:
			backup = existing.get_as_text()
			existing.close()
	var settings := Settings.new()
	settings.scale = 3
	settings.draw_mode = 3
	settings.muted = true
	settings.fullscreen = true
	settings.save()
	var reloaded := Settings.new()
	reloaded.load()
	_check(reloaded.scale == 3, "settings scale persists")
	_check(reloaded.draw_mode == 3, "settings draw mode persists")
	_check(reloaded.muted, "settings mute persists")
	_check(reloaded.fullscreen, "settings fullscreen persists")
	if had_settings:
		var restore := FileAccess.open(Persist.SETTINGS_PATH, FileAccess.WRITE)
		if restore != null:
			restore.store_string(backup)
			restore.close()
	else:
		DirAccess.remove_absolute(Persist.SETTINGS_PATH)
