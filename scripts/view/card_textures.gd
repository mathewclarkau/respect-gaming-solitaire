class_name CardTextures extends RefCounted

# One cached load() per asset path. Everything is a committed generated PNG.

static var _cache: Dictionary = {}


static func face(suit: int, rank: int) -> Texture2D:
	var key := "face_%d_%d" % [suit, rank]
	if _cache.has(key):
		return _cache[key]
	var texture: Texture2D = load("res://assets/cards/%s_%02d.png" % [
		Card.SUIT_NAMES[suit], rank
	])
	_cache[key] = texture
	return texture


static func back(midnight: bool) -> Texture2D:
	var key := "back_midnight" if midnight else "back_classic"
	if _cache.has(key):
		return _cache[key]
	var texture: Texture2D = load("res://assets/cards/%s.png" % key)
	_cache[key] = texture
	return texture


static func relic(id: String) -> Texture2D:
	var key := "relic_" + id
	if _cache.has(key):
		return _cache[key]
	var texture: Texture2D = load("res://assets/relics/relic_%s.png" % id)
	_cache[key] = texture
	return texture


static func ui(p_name: String) -> Texture2D:
	var key := "ui_" + p_name
	if _cache.has(key):
		return _cache[key]
	var texture: Texture2D = load("res://assets/ui/%s.png" % p_name)
	_cache[key] = texture
	return texture
