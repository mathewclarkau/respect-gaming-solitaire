class_name Deck extends RefCounted


static func build_52() -> Array:
	var out: Array = []
	for suit in 4:
		for rank in range(1, 14):
			out.append(Card.new(suit, rank))
	return out


static func with_seed(p_seed: int) -> Array:
	var deck := build_52()
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed
	for i in range(deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = deck[i]
		deck[i] = deck[j]
		deck[j] = tmp
	return deck
