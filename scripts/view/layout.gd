class_name Layout extends RefCounted

# All pixel coordinates for the table. 640x360 canvas, 40x56 cards, origin top-left.

const CARD_W := 40
const CARD_H := 56
const STOCK := Vector2(8, 8)
const WASTE := Vector2(56, 8)
const WASTE_FAN := 20
const FOUND_X0 := 448
const TAB_X0 := 156
const TAB_Y := 72
const COL_DX := 48
const DY_UP := 14
const DY_DOWN := 6
const HUD_RECT := Rect2(152, 8, 288, 56)


static func position_for(loc: Dictionary) -> Vector2:
	var zone := int(loc.get("zone", -1))
	var col := int(loc.get("col", -1))
	var index := int(loc.get("index", 0))
	if zone == RulesEngine.Zone.STOCK:
		return STOCK
	if zone == RulesEngine.Zone.WASTE:
		return waste_position(index, int(loc.get("count", index + 1)))
	if zone == RulesEngine.Zone.FOUNDATION:
		return Vector2(float(FOUND_X0 + col * COL_DX), 8.0)
	if zone == RulesEngine.Zone.TABLEAU:
		var down := int(loc.get("down", 0))
		return tableau_position(col, index, down)
	return STOCK


static func tableau_position(col: int, index: int, down: int) -> Vector2:
	var x := float(TAB_X0 + col * COL_DX)
	var y := float(TAB_Y + down * DY_DOWN + (index - down) * DY_UP)
	return Vector2(x, y)


static func waste_position(k: int, n: int) -> Vector2:
	var fan_from := n - 3
	if k < fan_from:
		return WASTE
	return WASTE + Vector2(float(WASTE_FAN * (k - fan_from)), 0.0)


static func column_at(pos: Vector2) -> int:
	if pos.y < float(TAB_Y - 4):
		return -1
	for i in 7:
		var x0 := float(TAB_X0 + i * COL_DX) - 4.0
		if pos.x >= x0 and pos.x <= x0 + float(CARD_W + 8):
			return i
	return -1


static func foundation_at(pos: Vector2) -> int:
	if pos.y < 4.0 or pos.y > 64.0:
		return -1
	for i in 4:
		var x0 := float(FOUND_X0 + i * COL_DX)
		if pos.x >= x0 and pos.x <= x0 + float(CARD_W):
			return i
	return -1


static func stock_rect() -> Rect2:
	return Rect2(STOCK, Vector2(CARD_W, CARD_H))


static func waste_rect() -> Rect2:
	return Rect2(WASTE, Vector2(80, CARD_H))


static func card_rect(pos: Vector2) -> Rect2:
	return Rect2(pos, Vector2(CARD_W, CARD_H))
