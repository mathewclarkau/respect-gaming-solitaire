class_name RunState extends RefCounted

# Midnight Deck run state machine: one run = a chain of deals. Phases are DEAL ->
# (win) RELIC_CHOICES -> DEAL, or -> RUN_OVER on a lost deal / abandon.

enum Phase { DEAL, RELIC_CHOICES, RUN_OVER }

var phase := Phase.DEAL
var floor := 1
var xp_run := 0
var relics: Array = []
var fanged_ace_used := false
var rules: Array = []
var seed := 0
var draw_mode := 1
var garlic_used := false
var deal_attempt := 0
var deals_won := 0

var _rng: RandomNumberGenerator


func _init(p_seed: int, p_draw_mode: int) -> void:
	seed = p_seed
	draw_mode = p_draw_mode
	_rng = RandomNumberGenerator.new()
	_rng.seed = p_seed


func deal_seed() -> int:
	return seed + floor * 7919 + deal_attempt * 104729


func deal_mods() -> Modifiers:
	var m := Modifiers.new()
	for id in relics:
		m.relics[str(id)] = true
	m.rules = rules.duplicate()
	m.uses["fanged_ace"] = 1 if fanged_ace_used else 0
	m.blood_moon = has_relic("blood_moon")
	if m.has_rule("hexed_suits"):
		var hex_rng := RandomNumberGenerator.new()
		hex_rng.seed = deal_seed() + 7
		m.hexed_suit = hex_rng.randi_range(0, 3)
	if m.has_rule("cursed_stock"):
		m.cursed_limit = FloorRules.cursed_redeals(floor)
	if m.has_rule("dusk"):
		m.dusk_limit = float(FloorRules.dusk_seconds(floor))
	return m


func on_deal_won(xp_deal: int, bonus: int) -> Array:
	xp_run += xp_deal + bonus
	deals_won += 1
	phase = Phase.RELIC_CHOICES
	return Relics.roll_choices(relics, _rng, 3)


func pick_relic(id: String) -> void:
	relics.append(id)
	floor += 1
	_reroll_rules()
	phase = Phase.DEAL


func skip_relic() -> void:
	floor += 1
	_reroll_rules()
	phase = Phase.DEAL


func on_deal_lost() -> bool:
	if has_relic("garlic_ward") and not garlic_used:
		garlic_used = true
		deal_attempt += 1
		return true
	phase = Phase.RUN_OVER
	return false


func abandon() -> void:
	phase = Phase.RUN_OVER


func has_relic(id: String) -> bool:
	return relics.has(id)


func to_dict() -> Dictionary:
	return {
		"phase": phase,
		"floor": floor,
		"xp_run": xp_run,
		"relics": relics.duplicate(),
		"fanged_ace_used": fanged_ace_used,
		"rules": rules.duplicate(),
		"seed": seed,
		"draw_mode": draw_mode,
		"garlic_used": garlic_used,
		"deal_attempt": deal_attempt,
		"deals_won": deals_won,
	}


static func from_dict(d: Dictionary) -> RunState:
	var r := RunState.new(int(d.get("seed", 0)), int(d.get("draw_mode", 1)))
	r.phase = int(d.get("phase", Phase.DEAL))
	r.floor = int(d.get("floor", 1))
	r.xp_run = int(d.get("xp_run", 0))
	r.relics = (d.get("relics", []) as Array).duplicate()
	r.fanged_ace_used = bool(d.get("fanged_ace_used", false))
	r.rules = (d.get("rules", []) as Array).duplicate()
	r.garlic_used = bool(d.get("garlic_used", false))
	r.deal_attempt = int(d.get("deal_attempt", 0))
	r.deals_won = int(d.get("deals_won", 0))
	return r


func _reroll_rules() -> void:
	rules = FloorRules.roll(floor, rules, _rng, has_relic("blood_moon"))
