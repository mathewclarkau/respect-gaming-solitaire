class_name Scoring extends RefCounted

const XP_FOUNDATION := 10
const XP_FLIP := 5
const XP_WASTE_TO_TABLEAU := 5
const XP_FOUNDATION_TO_TABLEAU := -15
const XP_STACK_COMPLETE := 100
const UNDO_COST := 10
const VAMPIRE_DRAIN := 5


static func mul(xp: int, mods: Modifiers) -> int:
	if mods != null and mods.blood_moon:
		return int(round(xp * 1.5))
	return xp


static func stack_complete(mods: Modifiers) -> int:
	var base := XP_STACK_COMPLETE
	if mods != null and mods.has_relic("coffin_double"):
		base *= 2
	return mul(base, mods)


static func floor_clear(floor: int, mods: Modifiers) -> int:
	return mul(XP_STACK_COMPLETE * floor, mods)
