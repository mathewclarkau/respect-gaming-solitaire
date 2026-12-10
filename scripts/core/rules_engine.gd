class_name RulesEngine extends RefCounted

# Klondike state machine. Pure logic: no scene tree, no input, no rendering.
# The view drives it through play(move) / undo() / the relic_* helpers and reacts to
# the MoveResult dictionaries it gets back.

enum Zone { TABLEAU, FOUNDATION, STOCK, WASTE }

var tableau: Array = []
var foundations: Array = []
var stock: Array = []
var waste: Array = []
var draw_count := 1
var redeal_count := 0
var move_count := 0
var xp := 0
var mods: Modifiers
var seance_top: Card = null
var rng := RandomNumberGenerator.new()

var _cards: Dictionary = {}
var _undo_stack: Array = []


func setup(p_seed: int, p_draw_count: int, p_mods: Modifiers) -> void:
	rng = RandomNumberGenerator.new()
	rng.seed = p_seed
	mods = p_mods if p_mods != null else Modifiers.new()
	var cfg := mods.deal_config()
	mods.reset_deal()
	mods.apply_deal_config(cfg)
	draw_count = p_draw_count
	redeal_count = 0
	move_count = 0
	xp = 0
	seance_top = null
	_undo_stack = []
	_cards = {}
	tableau = []
	foundations = []
	stock = []
	waste = []
	for c in 7:
		tableau.append([])
	for p in 4:
		foundations.append([])
	var deck := Deck.with_seed(p_seed)
	var idx := 0
	for r in 7:
		for c in range(r, 7):
			var card: Card = deck[idx]
			_cards[card.id] = card
			tableau[c].append(card)
			idx += 1
	for c in 7:
		var top: Card = tableau[c][c]
		top.face_up = true
	while idx < deck.size():
		var card: Card = deck[idx]
		_cards[card.id] = card
		card.face_up = false
		stock.append(card)
		idx += 1


func can_draw() -> bool:
	if not stock.is_empty():
		return true
	if waste.is_empty():
		return false
	if _redeal_limited():
		return redeal_count < mods.cursed_limit
	return true


func draw() -> Dictionary:
	return play({"kind": "draw"})


func can_move_tableau(from_col: int, from_index: int, to_col: int) -> bool:
	if from_col < 0 or from_col > 6 or to_col < 0 or to_col > 6:
		return false
	if from_col == to_col or from_index < 0 or from_index >= tableau[from_col].size():
		return false
	var card: Card = tableau[from_col][from_index]
	if not card.face_up:
		return false
	if not _is_valid_run(from_col, from_index):
		return false
	return _can_place_tableau(card, to_col)


func can_move_waste_to_tableau(to_col: int) -> bool:
	if waste.is_empty():
		return false
	return _can_place_tableau(waste.back(), to_col)


func can_move_to_foundation(zone: int, col: int) -> bool:
	var card := _zone_card(zone, col)
	if card == null:
		return false
	return _can_place_foundation(card, card.suit)


func play(move: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if move.is_empty():
		return result
	var kind := str(move.get("kind", ""))
	if kind == "draw":
		result = _apply_draw()
	elif kind == "tableau_to_tableau":
		result = _play_tableau_to_tableau(move)
	elif kind == "waste_to_tableau":
		result = _play_waste_to_tableau(move)
	elif kind == "tableau_to_foundation":
		result = _apply_foundation(Zone.TABLEAU, int(move.get("from_col", -1)),
			int(move.get("to_pile", -1)), move)
	elif kind == "waste_to_foundation":
		result = _apply_foundation(Zone.WASTE, -1, int(move.get("to_pile", -1)), move)
	elif kind == "foundation_to_tableau":
		result = _play_foundation_to_tableau(move)
	return result


func undo() -> Dictionary:
	if _undo_stack.is_empty():
		return {}
	var snap: Dictionary = _undo_stack.pop_back()
	var result := _new_result("undo", {})
	_restore(snap, result)
	var free_undo: bool = mods.has_relic("bat_wings") and not mods.bat_wings_free_used
	if free_undo:
		mods.bat_wings_free_used = true
		result["xp_text"] = "+0 FREE UNDO"
		return result
	_add_xp(result, -Scoring.UNDO_COST, "UNDO")
	return result


func can_undo() -> bool:
	return not _undo_stack.is_empty()


func all_legal_moves() -> Array:
	var moves: Array = []
	_collect_foundation_moves(moves)
	_collect_tableau_moves(moves)
	_collect_waste_moves(moves)
	if can_draw():
		moves.append({"kind": "draw"})
	_collect_foundation_exits(moves)
	_collect_tableau_shifts(moves)
	return moves


func has_any_move() -> bool:
	if not all_legal_moves().is_empty():
		return true
	return _has_relic_action()


func is_won() -> bool:
	for p in 4:
		if foundations[p].size() != 13:
			return false
	return true


func is_auto_completable() -> bool:
	if is_won() or not stock.is_empty() or not waste.is_empty():
		return false
	for c in 7:
		for card in tableau[c]:
			if not card.face_up:
				return false
	return true


func locate(card_id: int) -> Dictionary:
	for c in tableau.size():
		for i in tableau[c].size():
			if tableau[c][i].id == card_id:
				return {"zone": Zone.TABLEAU, "col": c, "index": i}
	for p in foundations.size():
		for i in foundations[p].size():
			if foundations[p][i].id == card_id:
				return {"zone": Zone.FOUNDATION, "col": p, "index": i}
	for i in stock.size():
		if stock[i].id == card_id:
			return {"zone": Zone.STOCK, "col": -1, "index": i}
	for i in waste.size():
		if waste[i].id == card_id:
			return {"zone": Zone.WASTE, "col": -1, "index": i}
	return {}


func tick(delta: float) -> Dictionary:
	if not mods.has_rule("dusk") or mods.dusk_limit <= 0.0 or mods.dusk_expired:
		return {}
	if is_won():
		return {}
	mods.dusk_elapsed += delta
	if mods.dusk_elapsed < mods.dusk_limit:
		return {}
	mods.dusk_expired = true
	return {
		"kind": "dusk",
		"move": {},
		"moved": [],
		"flipped": [],
		"hidden": [],
		"fogged": [],
		"xp_delta": 0,
		"xp_text": "",
		"events": ["dusk_timeout"],
	}


func to_state() -> Dictionary:
	return {
		"draw_count": draw_count,
		"mods": mods.to_dict(),
		"tableau": _id_lists(tableau),
		"foundations": _id_lists(foundations),
		"stock": _id_list(stock),
		"waste": _id_list(waste),
		"face_up": _face_up_map(),
	}


static func from_state(d: Dictionary) -> RulesEngine:
	var e := RulesEngine.new()
	e.draw_count = int(d.get("draw_count", 1))
	e.mods = Modifiers.from_dict(d.get("mods", {}))
	e._cards = {}
	var face_up: Dictionary = d.get("face_up", {})
	for suit in 4:
		for rank in range(1, 14):
			var id := suit * 13 + rank - 1
			e._cards[id] = Card.new(suit, rank, bool(face_up.get(id, false)))
	e.tableau = []
	var cols: Array = d.get("tableau", [])
	for c in 7:
		if c < cols.size():
			e.tableau.append(e._cards_from_list(cols[c]))
		else:
			e.tableau.append([])
	e.foundations = []
	var piles: Array = d.get("foundations", [])
	for p in 4:
		if p < piles.size():
			e.foundations.append(e._cards_from_list(piles[p]))
		else:
			e.foundations.append([])
	e.stock = e._cards_from_list(d.get("stock", []))
	e.waste = e._cards_from_list(d.get("waste", []))
	return e


func relic_peek_stock() -> Array:
	if not mods.has_relic("third_eye") or mods.uses_of("third_eye") > 0:
		return []
	if stock.is_empty():
		return []
	var out: Array = []
	for i in range(stock.size() - 1, max(-1, stock.size() - 4), -1):
		out.append(stock[i])
	if out.is_empty():
		return []
	mods.use_relic("third_eye")
	return out


func relic_flip_face_down(col: int, index: int) -> Dictionary:
	if not mods.has_relic("mirror_deck") or mods.uses_of("mirror_deck") > 0:
		return {}
	if col < 0 or col > 6 or index < 0 or index >= tableau[col].size():
		return {}
	var card: Card = tableau[col][index]
	if card.face_up:
		return {}
	_snapshot()
	mods.use_relic("mirror_deck")
	var result := _new_result("relic", {"kind": "mirror_deck"})
	card.face_up = true
	result["flipped"].append(card)
	_add_xp(result, Scoring.mul(Scoring.XP_FLIP, mods), "FLIP")
	result["events"].append("mirror")
	return result


func relic_grave_deal(waste_index: int) -> Dictionary:
	if not mods.has_relic("grave_deal") or mods.uses_of("grave_deal") > 0:
		return {}
	if waste.is_empty():
		return {}
	var idx := waste_index
	if idx < 0:
		idx = waste.size() - 1
	if idx >= waste.size():
		return {}
	_snapshot()
	mods.use_relic("grave_deal")
	var card: Card = waste[idx]
	waste.remove_at(idx)
	card.face_up = false
	stock.append(card)
	var result := _new_result("relic", {"kind": "grave_deal"})
	result["moved"].append(card)
	result["events"].append("grave")
	return result


func _apply_draw() -> Dictionary:
	if not stock.is_empty():
		return _draw_from_stock()
	if waste.is_empty():
		return {}
	if not can_draw():
		var blocked := _new_result("draw", {"kind": "draw"})
		blocked["events"].append("cursed_empty")
		return blocked
	return _redeal()


func _draw_from_stock() -> Dictionary:
	_snapshot()
	var result := _new_result("draw", {"kind": "draw"})
	var count: int = mini(draw_count, stock.size())
	for i in count:
		var card: Card = stock.pop_back()
		card.face_up = true
		waste.append(card)
		result["moved"].append(card)
	seance_top = null
	move_count += 1
	result["events"].append("draw")
	_finish_move(result)
	return result


func _redeal() -> Dictionary:
	_snapshot()
	var result := _new_result("redeal", {"kind": "draw"})
	stock = []
	for i in range(waste.size() - 1, -1, -1):
		var card: Card = waste[i]
		card.face_up = false
		stock.append(card)
	waste = []
	redeal_count += 1
	mods.cursed_used = redeal_count
	result["events"].append("redeal")
	if mods.has_relic("seance") and not stock.is_empty():
		seance_top = stock.back()
		result["events"].append("seance")
	if mods.has_rule("fog"):
		_fog_tableau(result)
	if _redeal_limited() and redeal_count >= mods.cursed_limit:
		result["events"].append("cursed_empty")
	return result


func _play_tableau_to_tableau(move: Dictionary) -> Dictionary:
	var from_col := int(move.get("from_col", -1))
	var from_index := int(move.get("from_index", -1))
	var to_col := int(move.get("to_col", -1))
	if not can_move_tableau(from_col, from_index, to_col):
		return {}
	_snapshot()
	var result := _new_result("move", move)
	var run: Array = tableau[from_col].slice(from_index)
	for card in run:
		tableau[from_col].erase(card)
	tableau[to_col].append_array(run)
	result["moved"] = run
	move_count += 1
	_after_source_change(from_col, result)
	_resolve_powers(run[0], to_col, result)
	result["events"].append("move")
	_finish_move(result)
	return result


func _play_waste_to_tableau(move: Dictionary) -> Dictionary:
	var to_col := int(move.get("to_col", -1))
	if to_col < 0 or to_col > 6 or not can_move_waste_to_tableau(to_col):
		return {}
	_snapshot()
	var result := _new_result("move", move)
	var card: Card = waste.pop_back()
	tableau[to_col].append(card)
	result["moved"].append(card)
	move_count += 1
	_add_xp(result, Scoring.mul(Scoring.XP_WASTE_TO_TABLEAU, mods), "WASTE")
	_resolve_powers(card, to_col, result)
	result["events"].append("move")
	_finish_move(result)
	return result


func _apply_foundation(zone: int, col: int, pile: int, move: Dictionary) -> Dictionary:
	var card := _foundation_card(zone, col, pile)
	if card == null:
		return {}
	_snapshot()
	var result := _new_result("move", move)
	if zone == Zone.TABLEAU:
		tableau[col].pop_back()
	else:
		waste.pop_back()
	foundations[pile].append(card)
	result["moved"].append(card)
	move_count += 1
	if zone == Zone.TABLEAU:
		_after_source_change(col, result)
	_add_xp(result, Scoring.mul(Scoring.XP_FOUNDATION, mods), "")
	result["events"].append("foundation")
	if foundations[pile].size() == 13:
		_add_xp(result, Scoring.stack_complete(mods), "STACK")
		result["events"].append("stack_complete")
		if is_won():
			result["events"].append("win")
	_finish_move(result)
	return result


func _play_foundation_to_tableau(move: Dictionary) -> Dictionary:
	var from_pile := int(move.get("from_pile", -1))
	var to_col := int(move.get("to_col", -1))
	if from_pile < 0 or from_pile > 3 or to_col < 0 or to_col > 6:
		return {}
	if foundations[from_pile].is_empty():
		return {}
	var card: Card = foundations[from_pile].back()
	if not _can_place_tableau(card, to_col):
		return {}
	_snapshot()
	var result := _new_result("move", move)
	foundations[from_pile].pop_back()
	tableau[to_col].append(card)
	result["moved"].append(card)
	move_count += 1
	_add_xp(result, Scoring.XP_FOUNDATION_TO_TABLEAU, "")
	result["events"].append("move")
	_finish_move(result)
	return result


func _collect_foundation_moves(moves: Array) -> void:
	if not waste.is_empty():
		var top: Card = waste.back()
		if _can_place_foundation(top, top.suit):
			moves.append({"kind": "waste_to_foundation", "to_pile": top.suit})
	for c in 7:
		if tableau[c].is_empty():
			continue
		var card: Card = tableau[c].back()
		if card.face_up and _can_place_foundation(card, card.suit):
			moves.append({"kind": "tableau_to_foundation", "from_col": c,
				"to_pile": card.suit})


func _collect_tableau_moves(moves: Array) -> void:
	for c in 7:
		var col: Array = tableau[c]
		for i in col.size():
			var card: Card = col[i]
			if not card.face_up:
				continue
			var frees: bool = i == 0
			var uncovers: bool = i > 0 and not col[i - 1].face_up
			if not frees and not uncovers:
				continue
			if not _is_valid_run(c, i):
				continue
			for t in 7:
				if t == c:
					continue
				if frees and card.rank == 13 and tableau[t].is_empty():
					continue
				if can_move_tableau(c, i, t):
					moves.append({"kind": "tableau_to_tableau", "from_col": c,
						"from_index": i, "to_col": t})


func _collect_tableau_shifts(moves: Array) -> void:
	# A face-up run lifted off a face-up card frees nothing and uncovers nothing, so
	# _collect_tableau_moves() leaves it out. It is still a legal move and can set up a
	# foundation play, so a deal is only dead once these are gone too.
	for c in 7:
		var col: Array = tableau[c]
		for i in range(1, col.size()):
			if not col[i].face_up or not col[i - 1].face_up:
				continue
			if not _is_valid_run(c, i):
				continue
			for t in 7:
				if t != c and can_move_tableau(c, i, t):
					moves.append({"kind": "tableau_to_tableau", "from_col": c,
						"from_index": i, "to_col": t})


func _collect_waste_moves(moves: Array) -> void:
	if waste.is_empty():
		return
	for t in 7:
		if _can_place_tableau(waste.back(), t):
			moves.append({"kind": "waste_to_tableau", "to_col": t})


func _collect_foundation_exits(moves: Array) -> void:
	for p in 4:
		if foundations[p].is_empty():
			continue
		var card: Card = foundations[p].back()
		for t in 7:
			if _can_place_tableau(card, t):
				moves.append({"kind": "foundation_to_tableau", "from_pile": p,
					"to_col": t})


func _has_relic_action() -> bool:
	if mods.has_relic("grave_deal") and mods.uses_of("grave_deal") == 0 \
			and not waste.is_empty():
		return true
	if mods.has_relic("mirror_deck") and mods.uses_of("mirror_deck") == 0:
		return _has_face_down()
	return false


func _has_face_down() -> bool:
	for c in 7:
		for card in tableau[c]:
			if not card.face_up:
				return true
	return false


func _can_place_tableau(card: Card, to_col: int) -> bool:
	if to_col < 0 or to_col > 6:
		return false
	if mods.hexed_suit >= 0 and card.suit == mods.hexed_suit:
		return false
	if tableau[to_col].is_empty():
		return card.rank == 13
	var dst: Card = tableau[to_col].back()
	if not dst.face_up:
		return false
	return _placement_allowed(card, dst)


func _placement_allowed(card: Card, dst: Card) -> bool:
	if card.rank == dst.rank - 1 and card.is_red() != dst.is_red():
		return true
	if card.rank == 13 and dst.rank == 13 and mods.uses_of("rat_king") == 0:
		return mods.has_relic("rat_king")
	if card.rank == 1 and mods.uses_of("fanged_ace") == 0:
		return mods.has_relic("fanged_ace")
	return false


func _can_place_foundation(card: Card, pile: int) -> bool:
	if pile < 0 or pile > 3 or card == null:
		return false
	if card.suit != pile:
		return false
	if foundations[pile].is_empty():
		return card.rank == 1
	var top: Card = foundations[pile].back()
	return card.rank == top.rank + 1


func _is_valid_run(col: int, index: int) -> bool:
	var col_cards: Array = tableau[col]
	for i in range(index + 1, col_cards.size()):
		var prev: Card = col_cards[i - 1]
		var cur: Card = col_cards[i]
		if not cur.face_up or cur.rank != prev.rank - 1:
			return false
		if cur.is_red() == prev.is_red():
			return false
	return true


func _foundation_card(zone: int, col: int, pile: int) -> Card:
	if pile < 0 or pile > 3:
		return null
	var card := _zone_card(zone, col)
	if card == null or card.suit != pile:
		return null
	return card if _can_place_foundation(card, pile) else null


func _zone_card(zone: int, col: int) -> Card:
	if zone == Zone.TABLEAU:
		if col < 0 or col > 6 or tableau[col].is_empty():
			return null
		var card: Card = tableau[col].back()
		return card if card.face_up else null
	if zone == Zone.WASTE and not waste.is_empty():
		return waste.back()
	return null


func _after_source_change(col: int, result: Dictionary) -> void:
	if col < 0 or col > 6 or tableau[col].is_empty():
		return
	var top: Card = tableau[col].back()
	if top.face_up:
		return
	top.face_up = true
	result["flipped"].append(top)
	_add_xp(result, Scoring.mul(Scoring.XP_FLIP, mods), "FLIP")
	result["events"].append("flip")


func _resolve_powers(card: Card, to_col: int, result: Dictionary) -> void:
	var dst_list: Array = tableau[to_col]
	if dst_list.size() < 2:
		return
	var dst: Card = dst_list[dst_list.size() - 2]
	if card.rank == dst.rank - 1 and card.is_red() != dst.is_red():
		return
	if card.rank == 13 and mods.has_relic("rat_king") and mods.uses_of("rat_king") == 0:
		mods.use_relic("rat_king")
		result["events"].append("rat_power")
		return
	if card.rank == 1 and mods.has_relic("fanged_ace") and mods.uses_of("fanged_ace") == 0:
		mods.use_relic("fanged_ace")
		result["events"].append("ace_power")


func _finish_move(result: Dictionary) -> void:
	if mods.has_rule("vampire") and move_count % 3 == 0:
		_add_xp(result, -Scoring.VAMPIRE_DRAIN, "VAMPIRE")
		result["events"].append("vampire_drain")


func _fog_tableau(result: Dictionary) -> void:
	var slots: Array = []
	var cards: Array = []
	for c in 7:
		for i in tableau[c].size():
			if not tableau[c][i].face_up:
				slots.append({"col": c, "index": i})
				cards.append(tableau[c][i])
	if cards.is_empty():
		return
	_shuffle(cards)
	for k in slots.size():
		var slot: Dictionary = slots[k]
		tableau[slot["col"]][slot["index"]] = cards[k]
		result["fogged"].append(cards[k])
	result["events"].append("fog")


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _redeal_limited() -> bool:
	return mods.has_rule("cursed_stock") and mods.cursed_limit >= 0


func _new_result(kind: String, move: Dictionary) -> Dictionary:
	return {
		"kind": kind,
		"move": move,
		"moved": [],
		"flipped": [],
		"hidden": [],
		"fogged": [],
		"xp_delta": 0,
		"xp_text": "",
		"events": [],
	}


func _add_xp(result: Dictionary, amount: int, label: String) -> void:
	result["xp_delta"] += amount
	xp = maxi(0, xp + amount)
	var part := "%+d" % amount
	if not label.is_empty():
		part += " " + label
	var text: String = result["xp_text"]
	result["xp_text"] = part if text.is_empty() else text + " " + part


func _snapshot() -> void:
	_undo_stack.append({
		"tableau": _id_lists(tableau),
		"foundations": _id_lists(foundations),
		"stock": _id_list(stock),
		"waste": _id_list(waste),
		"face_up": _face_up_map(),
		"xp": xp,
		"redeal_count": redeal_count,
		"move_count": move_count,
		"seance_top": seance_top.id if seance_top != null else -1,
	})


func _restore(snap: Dictionary, result: Dictionary) -> void:
	tableau = _cards_from_lists(snap["tableau"])
	foundations = _cards_from_lists(snap["foundations"])
	stock = _cards_from_list(snap["stock"])
	waste = _cards_from_list(snap["waste"])
	var face_up: Dictionary = snap["face_up"]
	for id in _cards:
		var card: Card = _cards[id]
		var was_up := bool(face_up.get(id, false))
		if card.face_up and not was_up:
			result["hidden"].append(card)
		card.face_up = was_up
	xp = int(snap["xp"])
	redeal_count = int(snap["redeal_count"])
	move_count = int(snap["move_count"])
	mods.cursed_used = redeal_count
	var sid := int(snap["seance_top"])
	seance_top = _cards[sid] if sid >= 0 and _cards.has(sid) else null


func _id_list(cards: Array) -> Array:
	var out: Array = []
	for card in cards:
		out.append(card.id)
	return out


func _id_lists(lists: Array) -> Array:
	var out: Array = []
	for list in lists:
		out.append(_id_list(list))
	return out


func _cards_from_list(ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		var key := int(id)
		if _cards.has(key):
			out.append(_cards[key])
	return out


func _cards_from_lists(lists: Array) -> Array:
	var out: Array = []
	for list in lists:
		out.append(_cards_from_list(list))
	return out


func _face_up_map() -> Dictionary:
	var out: Dictionary = {}
	for id in _cards:
		out[id] = _cards[id].face_up
	return out
