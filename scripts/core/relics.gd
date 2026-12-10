class_name Relics extends RefCounted

# The ten v1 relics (SPEC §2.1). Hooks live in RulesEngine; this file is the data +
# the choice roll. Names/descriptions are UPPER CASE: the 5x7 font has no lowercase.

const ALL := [
	"fanged_ace",
	"third_eye",
	"bat_wings",
	"garlic_ward",
	"coffin_double",
	"blood_moon",
	"seance",
	"mirror_deck",
	"grave_deal",
	"rat_king",
]

const DEFS := {
	"fanged_ace": {
		"name": "FANGED ACE",
		"desc": "ONCE PER RUN: AN ACE MAY SIT ON ANY CARD",
	},
	"third_eye": {
		"name": "THIRD EYE",
		"desc": "ONCE PER DEAL: PEEK THE NEXT 3 STOCK CARDS",
	},
	"bat_wings": {
		"name": "BAT WINGS",
		"desc": "THE FIRST UNDO EACH DEAL IS FREE",
	},
	"garlic_ward": {
		"name": "GARLIC WARD",
		"desc": "THE FIRST LOSS EACH RUN IS FORGIVEN",
	},
	"coffin_double": {
		"name": "COFFIN DOUBLE",
		"desc": "COMPLETED FOUNDATIONS SCORE DOUBLE",
	},
	"blood_moon": {
		"name": "BLOOD MOON",
		"desc": "+50% XP. THE FLOOR DECK ADDS ONE EXTRA RULE",
	},
	"seance": {
		"name": "SEANCE",
		"desc": "AFTER EACH REDEAL THE STOCK TOP IS SHOWN",
	},
	"mirror_deck": {
		"name": "MIRROR DECK",
		"desc": "ONCE PER DEAL: FLIP ANY FACE-DOWN TABLEAU CARD",
	},
	"grave_deal": {
		"name": "GRAVE DEAL",
		"desc": "ONCE PER DEAL: RETURN A WASTE CARD TO THE STOCK",
	},
	"rat_king": {
		"name": "RAT KING",
		"desc": "ONCE PER DEAL: A KING MAY STACK ON A KING",
	},
}


static func roll_choices(owned: Array, rng: RandomNumberGenerator, n: int) -> Array:
	var pool: Array = []
	for id in ALL:
		if not owned.has(id):
			pool.append(id)
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	return pool.slice(0, mini(n, pool.size()))
