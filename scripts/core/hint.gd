class_name HintFinder extends RefCounted

# Hint priority and the auto-complete plan. Pure logic: a hint is a move dict the view
# can hand straight back to RulesEngine.play().

static func find(engine: RulesEngine) -> Dictionary:
	if engine == null:
		return {}
	if not engine.waste.is_empty() and engine.can_move_to_foundation(
			RulesEngine.Zone.WASTE, 0):
		return {"kind": "waste_to_foundation", "to_pile": engine.waste.back().suit}
	for c in 7:
		if engine.tableau[c].is_empty():
			continue
		if engine.can_move_to_foundation(RulesEngine.Zone.TABLEAU, c):
			return {"kind": "tableau_to_foundation", "from_col": c,
				"to_pile": engine.tableau[c].back().suit}
	for c in 7:
		var column: Array = engine.tableau[c]
		for i in column.size():
			var card: Card = column[i]
			if not card.face_up:
				continue
			var frees: bool = i == 0
			var uncovers: bool = i > 0 and not column[i - 1].face_up
			if not frees and not uncovers:
				continue
			for t in 7:
				if t == c:
					continue
				if frees and card.rank == 13 and engine.tableau[t].is_empty():
					continue
				if engine.can_move_tableau(c, i, t):
					return {"kind": "tableau_to_tableau", "from_col": c,
						"from_index": i, "to_col": t}
	if not engine.waste.is_empty():
		for t in 7:
			if engine.can_move_waste_to_tableau(t):
				return {"kind": "waste_to_tableau", "to_col": t}
	if engine.can_draw():
		return {"kind": "draw"}
	for move in engine.all_legal_moves():
		if str(move.get("kind", "")) == "foundation_to_tableau":
			return move
	return _relic_hint(engine)


static func _relic_hint(engine: RulesEngine) -> Dictionary:
	if engine.mods.has_relic("grave_deal") and engine.mods.uses_of("grave_deal") == 0 \
			and not engine.waste.is_empty():
		return {"kind": "relic", "relic": "grave_deal"}
	if engine.mods.has_relic("mirror_deck") and engine.mods.uses_of("mirror_deck") == 0:
		for c in 7:
			for card in engine.tableau[c]:
				if not card.face_up:
					return {"kind": "relic", "relic": "mirror_deck"}
	return {}


static func auto_plan(engine: RulesEngine) -> Array:
	var sim := RulesEngine.from_state(engine.to_state())
	var plan: Array = []
	for step in 200:
		var move := _next_foundation_move(sim)
		if move.is_empty() or sim.is_won():
			break
		sim.play(move)
		plan.append(move)
	return plan


static func _next_foundation_move(engine: RulesEngine) -> Dictionary:
	if not engine.waste.is_empty() and engine.can_move_to_foundation(
			RulesEngine.Zone.WASTE, 0):
		return {"kind": "waste_to_foundation", "to_pile": engine.waste.back().suit}
	for c in 7:
		if engine.tableau[c].is_empty():
			continue
		if engine.can_move_to_foundation(RulesEngine.Zone.TABLEAU, c):
			return {"kind": "tableau_to_foundation", "from_col": c,
				"to_pile": engine.tableau[c].back().suit}
	return {}
