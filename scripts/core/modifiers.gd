class_name Modifiers extends RefCounted

# Per-deal state: owned relics, relic uses, active floor rules and their counters.

const PER_DEAL_RELICS := ["third_eye", "bat_wings", "mirror_deck", "grave_deal", "rat_king"]

var relics: Dictionary = {}
var uses: Dictionary = {}
var rules: Array = []
var hexed_suit := -1
var cursed_limit := -1
var cursed_used := 0
var dusk_limit := -1.0
var dusk_elapsed := 0.0
var dusk_expired := false
var blood_moon := false
var bat_wings_free_used := false


func has_relic(id: String) -> bool:
	return relics.get(id, false) == true


func has_rule(id: String) -> bool:
	return rules.has(id)


func use_relic(id: String) -> void:
	uses[id] = uses_of(id) + 1


func uses_of(id: String) -> int:
	return int(uses.get(id, 0))


func reset_deal() -> void:
	rules = []
	hexed_suit = -1
	cursed_limit = -1
	cursed_used = 0
	dusk_limit = -1.0
	dusk_elapsed = 0.0
	dusk_expired = false
	bat_wings_free_used = false
	for id in PER_DEAL_RELICS:
		uses.erase(id)


func deal_config() -> Dictionary:
	return {
		"rules": rules.duplicate(),
		"hexed_suit": hexed_suit,
		"cursed_limit": cursed_limit,
		"dusk_limit": dusk_limit,
	}


func apply_deal_config(d: Dictionary) -> void:
	rules = (d.get("rules", []) as Array).duplicate()
	hexed_suit = int(d.get("hexed_suit", -1))
	cursed_limit = int(d.get("cursed_limit", -1))
	dusk_limit = float(d.get("dusk_limit", -1.0))


func to_dict() -> Dictionary:
	return {
		"relics": relics.keys(),
		"uses": uses.duplicate(),
		"rules": rules.duplicate(),
		"hexed_suit": hexed_suit,
		"cursed_limit": cursed_limit,
		"cursed_used": cursed_used,
		"dusk_limit": dusk_limit,
		"dusk_elapsed": dusk_elapsed,
		"dusk_expired": dusk_expired,
		"blood_moon": blood_moon,
		"bat_wings_free_used": bat_wings_free_used,
	}


static func from_dict(d: Dictionary) -> Modifiers:
	var m := Modifiers.new()
	var owned = d.get("relics", [])
	if owned is Dictionary:
		for id in owned.keys():
			m.relics[str(id)] = true
	else:
		for id in owned:
			m.relics[str(id)] = true
	var stored_uses = d.get("uses", {})
	if stored_uses is Dictionary:
		for id in stored_uses.keys():
			m.uses[str(id)] = int(stored_uses[id])
	m.rules = (d.get("rules", []) as Array).duplicate()
	m.hexed_suit = int(d.get("hexed_suit", -1))
	m.cursed_limit = int(d.get("cursed_limit", -1))
	m.cursed_used = int(d.get("cursed_used", 0))
	m.dusk_limit = float(d.get("dusk_limit", -1.0))
	m.dusk_elapsed = float(d.get("dusk_elapsed", 0.0))
	m.dusk_expired = bool(d.get("dusk_expired", false))
	m.blood_moon = bool(d.get("blood_moon", false))
	m.bat_wings_free_used = bool(d.get("bat_wings_free_used", false))
	return m
