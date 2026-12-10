class_name Card extends RefCounted

enum Suit { SPADE, HEART, DIAMOND, CLUB }

const SUIT_NAMES := ["spade", "heart", "diamond", "club"]
const RANK_LABELS := ["", "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]

var suit: int
var rank: int
var face_up := false
var id := 0


func _init(p_suit: int, p_rank: int, p_face_up: bool = false) -> void:
	suit = p_suit
	rank = p_rank
	face_up = p_face_up
	id = p_suit * 13 + p_rank - 1


func is_red() -> bool:
	return suit == Suit.HEART or suit == Suit.DIAMOND


func label() -> String:
	return RANK_LABELS[rank]


func asset_name() -> String:
	return "%s_%02d" % [SUIT_NAMES[suit], rank]
