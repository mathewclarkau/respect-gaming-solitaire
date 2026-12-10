class_name FloorRules extends RefCounted

# The five v1 floor rules (SPEC §2.1). Names/descriptions are UPPER CASE: the 5x7 font
# has no lowercase. Rules accumulate across floors, capped at all five.

const ALL := ["fog", "cursed_stock", "hexed_suits", "dusk", "vampire"]

const DEFS := {
	"fog": {
		"name": "FOG",
		"desc": "FACE-DOWN CARDS CYCLE ON EACH REDEAL",
	},
	"cursed_stock": {
		"name": "CURSED STOCK",
		"desc": "REDEALS ARE LIMITED",
	},
	"hexed_suits": {
		"name": "HEXED SUITS",
		"desc": "ONE SUIT WON'T STACK ON THE TABLEAU",
	},
	"dusk": {
		"name": "DUSK",
		"desc": "CLEAR THE FLOOR BEFORE THE TIMER ENDS",
	},
	"vampire": {
		"name": "VAMPIRE",
		"desc": "EVERY 3RD MOVE DRAINS 5 XP",
	},
}


static func roll(floor: int, previous: Array, rng: RandomNumberGenerator,
		blood_moon: bool) -> Array:
	var result: Array = previous.duplicate()
	if floor <= 1:
		return result
	var count := 2
	if blood_moon:
		count += 1
	var pool: Array = []
	for id in ALL:
		if not result.has(id):
			pool.append(id)
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	for k in mini(count, pool.size()):
		result.append(pool[k])
	return result


static func dusk_seconds(floor: int) -> int:
	if floor <= 4:
		return 600
	return maxi(240, 600 - 60 * (floor - 4))


static func cursed_redeals(floor: int) -> int:
	if floor < 5:
		return 3
	if floor < 7:
		return 2
	return 1
